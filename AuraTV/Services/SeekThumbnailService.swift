import Foundation
import CoreGraphics
import AVFoundation
import UIKit
import os

// MARK: - Smooth Scrub Acceleration (Pure & Deterministic)

struct ScrubAccelerator: Sendable {
    static let minimumStepSeconds: Double = 1.0

    /// Computes instantaneous scrub velocity (seconds of media per real-time second)
    /// while holding Left/Right or repeating move commands across any duration.
    static func holdVelocitySecondsPerSecond(holdElapsed: TimeInterval, totalDuration: Double) -> Double {
        let clampedElapsed = max(0, holdElapsed)
        let safeDuration = max(totalDuration, 60.0)
        let maxTopSpeed = min(max(120.0, safeDuration / 10.0), 360.0)

        if clampedElapsed < 0.45 {
            return 15.0
        } else if clampedElapsed < 1.35 {
            let t = (clampedElapsed - 0.45) / 0.90
            return 15.0 + t * (45.0 - 15.0)
        } else if clampedElapsed < 2.60 {
            let t = (clampedElapsed - 1.35) / 1.25
            return 45.0 + t * (120.0 - 45.0)
        } else {
            let t = min(1.0, (clampedElapsed - 2.60) / 1.40)
            return 120.0 + t * (maxTopSpeed - 120.0)
        }
    }

    /// Computes target seek delta in seconds for a touch-surface horizontal pan gesture.
    static func panSeekDeltaSeconds(
        translationDeltaX: CGFloat,
        velocityX: CGFloat,
        surfaceWidth: CGFloat,
        totalDuration: Double
    ) -> Double {
        guard totalDuration.isFinite, totalDuration > 0, surfaceWidth > 0 else { return 0 }
        let normalizedDelta = Double(translationDeltaX / surfaceWidth)
        let speedMultiplier: Double
        let absVel = abs(velocityX)
        if absVel > 1600 {
            speedMultiplier = 1.65
        } else if absVel > 800 {
            speedMultiplier = 1.25
        } else {
            speedMultiplier = 0.75
        }
        // Full trackpad swipe spans a meaningful window scaling smoothly with total duration
        let spanSeconds = min(totalDuration, max(120.0, totalDuration * 0.35))
        return normalizedDelta * spanSeconds * speedMultiplier
    }
}

// MARK: - Chapter Marker Layout Model

struct AuraChapterMarkerPosition: Identifiable, Equatable, Sendable {
    let id: Int
    let title: String
    let startSeconds: Double
    let normalizedPosition: Double
}

// MARK: - Live Scrub Preview Thumbnail & Chapter Service

/// Generates bounded, quantized 16:9 seek preview frames off the main thread using `AVAssetImageGenerator`
/// with latest-wins cancellation and automatic graceful fallback for non-AVFoundation containers (e.g. MKV).
@MainActor
final class SeekThumbnailService {
    private static let logger = Logger(subsystem: "com.auratv.AuraTV", category: "SeekThumbnailService")

    private var configuredURL: URL?
    private var generator: AVAssetImageGenerator?
    private var externalFrameProvider: (@Sendable (Double) async -> UIImage?)?
    private let cache: NSCache<NSNumber, UIImage>
    private var activeRequestTask: Task<Void, Never>?
    private var lastRequestedBucket: Int?
    private var generation: UInt64 = 0
    private var consecutiveTransientErrors: Int = 0
    private var transientCooldownUntil: Date?
    private var isCurrentAssetUnsupported: Bool = false

    init(cacheLimit: Int = 48) {
        let imageCache = NSCache<NSNumber, UIImage>()
        imageCache.countLimit = max(8, cacheLimit)
        self.cache = imageCache
    }

    // MARK: - Pure Deterministic Helpers (Unit Testable)

    nonisolated static func bucketInterval(for duration: Double) -> Double {
        guard duration.isFinite, duration > 0 else { return 2.0 }
        return max(2.0, min(10.0, (duration / 120.0).rounded()))
    }

    nonisolated static func bucketTime(for seconds: Double, duration: Double) -> Double {
        guard seconds.isFinite else { return 0 }
        let upperBound = (duration.isFinite && duration > 0) ? duration : max(seconds, 0)
        let clamped = max(0, min(seconds, upperBound))
        let step = bucketInterval(for: upperBound)
        let bucket = (clamped / step).rounded() * step
        return max(0, min(bucket, upperBound))
    }

    nonisolated static func chapterMarkers(
        from chapters: [AuraMediaChapter],
        totalDuration: Double
    ) -> [AuraChapterMarkerPosition] {
        guard totalDuration.isFinite, totalDuration > 0, !chapters.isEmpty else { return [] }
        let sorted = chapters.sorted { $0.startSeconds < $1.startSeconds }
        var result: [AuraChapterMarkerPosition] = []
        var lastAcceptedNormalized: Double = -1.0

        for chapter in sorted {
            guard chapter.startSeconds.isFinite, chapter.startSeconds > 0 else { continue }
            let normalized = chapter.startSeconds / totalDuration
            // Omit ticks flush against track endpoints and coalesce sub-1.2% overlaps
            guard normalized > 0.015, normalized < 0.985 else { continue }
            if normalized - lastAcceptedNormalized < 0.012 { continue }
            lastAcceptedNormalized = normalized
            result.append(
                AuraChapterMarkerPosition(
                    id: chapter.id,
                    title: chapter.title,
                    startSeconds: chapter.startSeconds,
                    normalizedPosition: normalized
                )
            )
        }
        return result
    }

    nonisolated static func chapterTitle(
        at seconds: Double,
        in chapters: [AuraMediaChapter]
    ) -> String? {
        guard seconds.isFinite, !chapters.isEmpty else { return nil }
        let sorted = chapters.sorted { $0.startSeconds < $1.startSeconds }
        guard let active = sorted.last(where: { seconds >= $0.startSeconds }) else {
            return nil
        }
        let trimmed = active.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    // MARK: - Stream Lifecycle & Frame Extraction

    func configure(streamURL: URL?) {
        guard configuredURL != streamURL else { return }
        reset()
        configuredURL = streamURL

        guard let url = streamURL else { return }
        let ext = url.pathExtension.lowercased()
        if ext == "mkv" || ext == "avi" || ext == "wmv" || ext == "flv" {
            // Non-AVFoundation containers wait for optional external (AetherEngine) frame provider
            isCurrentAssetUnsupported = true
            return
        }

        installGenerator(for: AVURLAsset(url: url))
    }

    /// Reuses an existing `AVPlayerItem.asset` directly without opening a second network asset.
    func configure(avAsset: AVAsset?) {
        guard let avAsset else { return }
        cancelPendingRequests()
        isCurrentAssetUnsupported = false
        consecutiveTransientErrors = 0
        transientCooldownUntil = nil
        installGenerator(for: avAsset)
    }

    /// Optional engine-supplied async frame extractor (e.g. AetherEngine FFmpeg keyframe decode).
    func configure(externalFrameProvider: (@Sendable (Double) async -> UIImage?)?) {
        self.externalFrameProvider = externalFrameProvider
        if externalFrameProvider != nil {
            isCurrentAssetUnsupported = false
            consecutiveTransientErrors = 0
            transientCooldownUntil = nil
        }
    }

    private func installGenerator(for asset: AVAsset) {
        let imageGenerator = AVAssetImageGenerator(asset: asset)
        imageGenerator.appliesPreferredTrackTransform = true
        imageGenerator.maximumSize = CGSize(width: 320, height: 180)
        imageGenerator.requestedTimeToleranceBefore = CMTime(seconds: 2.0, preferredTimescale: 600)
        imageGenerator.requestedTimeToleranceAfter = CMTime(seconds: 2.0, preferredTimescale: 600)
        self.generator = imageGenerator
    }

    func cachedThumbnail(at seconds: Double, duration: Double) -> UIImage? {
        let bucket = Self.bucketTime(for: seconds, duration: duration)
        let key = NSNumber(value: Int(bucket.rounded()))
        return cache.object(forKey: key)
    }

    func requestThumbnail(
        at seconds: Double,
        duration: Double,
        onReady: @MainActor @escaping (UIImage) -> Void
    ) {
        let bucketSeconds = Self.bucketTime(for: seconds, duration: duration)
        let bucketKey = Int(bucketSeconds.rounded())
        let cacheKey = NSNumber(value: bucketKey)

        if let cached = cache.object(forKey: cacheKey) {
            onReady(cached)
            return
        }

        if let cooldown = transientCooldownUntil, Date() < cooldown {
            return
        }

        let externalProvider = externalFrameProvider
        guard externalProvider != nil || (!isCurrentAssetUnsupported && generator != nil) else { return }
        if lastRequestedBucket == bucketKey && activeRequestTask != nil {
            return
        }

        activeRequestTask?.cancel()
        generator?.cancelAllCGImageGeneration()
        lastRequestedBucket = bucketKey
        let requestGen = generation
        let imageGenerator = generator
        let cmTime = CMTime(seconds: bucketSeconds, preferredTimescale: 600)

        activeRequestTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if self.generation == requestGen && self.lastRequestedBucket == bucketKey {
                    self.activeRequestTask = nil
                }
            }

            if let externalProvider {
                if let frame = await externalProvider(bucketSeconds),
                   !Task.isCancelled,
                   self.generation == requestGen {
                    self.cache.setObject(frame, forKey: cacheKey)
                    self.consecutiveTransientErrors = 0
                    self.transientCooldownUntil = nil
                    onReady(frame)
                    return
                }
            }

            guard let imageGenerator, !self.isCurrentAssetUnsupported else { return }

            do {
                let (cgImage, _) = try await imageGenerator.image(at: cmTime)
                guard !Task.isCancelled, self.generation == requestGen else { return }
                let uiImage = UIImage(cgImage: cgImage)
                self.cache.setObject(uiImage, forKey: cacheKey)
                self.consecutiveTransientErrors = 0
                self.transientCooldownUntil = nil
                onReady(uiImage)
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, self.generation == requestGen else { return }
                if Self.isDefinitiveUnsupportedFormatError(error) {
                    self.isCurrentAssetUnsupported = true
                    Self.logger.debug("Seek thumbnail format unsupported; falling back to artwork.")
                } else {
                    // Transient network/timeout error: apply short 8s cooldown instead of permanently disabling.
                    self.consecutiveTransientErrors += 1
                    if self.consecutiveTransientErrors >= 3 {
                        self.transientCooldownUntil = Date().addingTimeInterval(8.0)
                        self.consecutiveTransientErrors = 0
                    }
                }
            }
        }
    }

    nonisolated static func isDefinitiveUnsupportedFormatError(_ error: Error) -> Bool {
        let nsError = error as NSError
        guard nsError.domain == AVFoundationErrorDomain else { return false }
        switch nsError.code {
        case AVError.fileFormatNotRecognized.rawValue,
             AVError.decoderNotFound.rawValue,
             AVError.contentIsNotAuthorized.rawValue:
            return true
        default:
            return false
        }
    }

    func cancelPendingRequests() {
        activeRequestTask?.cancel()
        activeRequestTask = nil
        lastRequestedBucket = nil
        generator?.cancelAllCGImageGeneration()
    }

    func reset() {
        generation &+= 1
        cancelPendingRequests()
        generator = nil
        externalFrameProvider = nil
        configuredURL = nil
        consecutiveTransientErrors = 0
        transientCooldownUntil = nil
        isCurrentAssetUnsupported = false
        cache.removeAllObjects()
    }
}
