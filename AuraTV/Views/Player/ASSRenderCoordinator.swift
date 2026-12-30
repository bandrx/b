import Foundation
import SwiftUI
import Observation
#if canImport(SwiftAssRenderer)
import SwiftAssRenderer
#endif
#if canImport(AetherEngine)
import AetherEngine
#endif

// MARK: - ASS / SSA Styled Subtitle Coordinator (SwiftAssRenderer + libass)

#if canImport(SwiftAssRenderer)
@MainActor
@Observable
final class ASSRenderCoordinator {
    private(set) var isRenderingASS: Bool = false

    private(set) var renderer: AssSubtitlesRenderer?
    private let fontsDirectory: URL
    private let fontsCacheDirectory: URL
    private var installedAttachmentNames: Set<String> = []
    private var loadedExternalKey: String?
    private var activeEmbeddedTrackKey: String?
    private var lastLoadedScriptHash: Int?
    private var isPreparingRenderer: Bool = false
    private var pendingExternalLoad: (content: String, trackKey: String, currentTime: Double, manualOffset: Double)?
    private var pendingEmbeddedScript: (script: String, hash: Int, sourceTime: Double, manualOffset: Double)?
    @ObservationIgnored private var preparationTask: Task<Void, Never>?
    @ObservationIgnored private var _scriptBuilderStorage: Any?

    init() {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        self.fontsDirectory = caches.appendingPathComponent("AuraASSFonts", isDirectory: true)
        self.fontsCacheDirectory = caches.appendingPathComponent("AuraASSFontsCache", isDirectory: true)
        // Lazy initialization: zero disk I/O, font copying, or libass/FontConfig work until an ASS track is active.
        self.renderer = nil
    }

    private func ensureRendererPrepared(forceRebuild: Bool = false) {
        if renderer != nil && !forceRebuild { return }
        if isPreparingRenderer && !forceRebuild { return }
        isPreparingRenderer = true
        preparationTask?.cancel()

        let fontsDir = self.fontsDirectory
        let fontsCacheDir = self.fontsCacheDirectory
        preparationTask = Task { @MainActor [weak self] in
            let defaultFontPath: String? = await AuraBackgroundWork.runNonThrowing(priority: .userInitiated) {
                Self.prepareFontDirectoriesAndCopyBundledFonts(
                    fontsDir: fontsDir,
                    fontsCacheDir: fontsCacheDir
                )
            }
            guard let self, !Task.isCancelled else { return }
            let config = FontConfig(
                fontsPath: fontsDir,
                fontsCachePath: fontsCacheDir,
                defaultFontName: defaultFontPath,
                defaultFontFamily: "IBM Plex Sans Arabic",
                fontProvider: .fontConfig
            )
            let created = AssSubtitlesRenderer(fontConfig: config)
            self.renderer = created
            self.isPreparingRenderer = false
            self.flushPendingTrackIfNeeded()
        }
    }

    private func flushPendingTrackIfNeeded() {
        guard let renderer else { return }
        if let ext = pendingExternalLoad, loadedExternalKey == ext.trackKey {
            pendingExternalLoad = nil
            lastLoadedScriptHash = ext.content.hashValue
            renderer.loadTrack(content: ext.content)
            isRenderingASS = true
            renderer.setTimeOffset(max(0, ext.currentTime - ext.manualOffset))
        } else if let emb = pendingEmbeddedScript, activeEmbeddedTrackKey != nil {
            pendingEmbeddedScript = nil
            lastLoadedScriptHash = emb.hash
            renderer.loadTrack(content: emb.script)
            isRenderingASS = true
            renderer.setTimeOffset(max(0, emb.sourceTime - emb.manualOffset))
        }
    }

    // MARK: - External ASS / SSA Track Loading

    func loadExternalASS(
        content: String,
        trackKey: String,
        currentTime: Double,
        manualOffset: Double
    ) {
        activeEmbeddedTrackKey = nil
        pendingEmbeddedScript = nil
        _scriptBuilderStorage = nil

        guard let renderer else {
            loadedExternalKey = trackKey
            pendingExternalLoad = (content, trackKey, currentTime, manualOffset)
            isRenderingASS = true
            ensureRendererPrepared()
            return
        }
        if loadedExternalKey != trackKey {
            loadedExternalKey = trackKey
            lastLoadedScriptHash = content.hashValue
            renderer.loadTrack(content: content)
        }
        isRenderingASS = true
        renderer.setTimeOffset(max(0, currentTime - manualOffset))
    }

    func updateExternalTimeOffset(currentTime: Double, manualOffset: Double) {
        guard isRenderingASS, loadedExternalKey != nil else { return }
        if var pending = pendingExternalLoad {
            pending.currentTime = currentTime
            pending.manualOffset = manualOffset
            pendingExternalLoad = pending
            return
        }
        renderer?.setTimeOffset(max(0, currentTime - manualOffset))
    }

    func clearExternalASS() {
        guard loadedExternalKey != nil else { return }
        loadedExternalKey = nil
        pendingExternalLoad = nil
        lastLoadedScriptHash = nil
        renderer?.freeTrack()
        if activeEmbeddedTrackKey == nil {
            isRenderingASS = false
        }
    }

    func clearEmbeddedASS() {
        guard activeEmbeddedTrackKey != nil else { return }
        activeEmbeddedTrackKey = nil
        pendingEmbeddedScript = nil
        lastLoadedScriptHash = nil
        _scriptBuilderStorage = nil
        if loadedExternalKey == nil {
            renderer?.freeTrack()
            isRenderingASS = false
        }
    }

    func clearAll() {
        preparationTask?.cancel()
        preparationTask = nil
        isPreparingRenderer = false
        loadedExternalKey = nil
        activeEmbeddedTrackKey = nil
        pendingExternalLoad = nil
        pendingEmbeddedScript = nil
        lastLoadedScriptHash = nil
        _scriptBuilderStorage = nil
        renderer?.freeTrack()
        isRenderingASS = false
    }

    // MARK: - Helpers

    private nonisolated static func prepareFontDirectoriesAndCopyBundledFonts(
        fontsDir: URL,
        fontsCacheDir: URL
    ) -> String? {
        let fm = FileManager.default
        try? fm.createDirectory(at: fontsDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: fontsCacheDir, withIntermediateDirectories: true)

        var fontURLs: [URL] = []
        if let rootTTF = Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) {
            fontURLs.append(contentsOf: rootTTF)
        }
        if let nestedTTF = Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: "Fonts") {
            fontURLs.append(contentsOf: nestedTTF)
        }
        if let rootOTF = Bundle.main.urls(forResourcesWithExtension: "otf", subdirectory: nil) {
            fontURLs.append(contentsOf: rootOTF)
        }

        for srcURL in fontURLs {
            let destURL = fontsDir.appendingPathComponent(srcURL.lastPathComponent)
            if !fm.fileExists(atPath: destURL.path) {
                try? fm.copyItem(at: srcURL, to: destURL)
            }
        }

        let preferredDefault = fontsDir.appendingPathComponent("IBMPlexSansArabic-Regular.ttf")
        return fm.fileExists(atPath: preferredDefault.path) ? preferredDefault.path : nil
    }
}

#if canImport(AetherEngine)
extension ASSRenderCoordinator {
    private var scriptBuilder: ASSScriptBuilder? {
        get { _scriptBuilderStorage as? ASSScriptBuilder }
        set { _scriptBuilderStorage = newValue }
    }

    func installFontAttachments(_ attachments: [FontAttachment]) {
        let pendingWrites: [(name: String, data: Data)] = attachments.compactMap { attachment in
            let safeName = (attachment.filename as NSString).lastPathComponent
            guard !safeName.isEmpty, !installedAttachmentNames.contains(safeName) else { return nil }
            installedAttachmentNames.insert(safeName)
            return (safeName, attachment.data)
        }
        guard !pendingWrites.isEmpty else { return }

        let fontsDir = self.fontsDirectory
        let shouldRebuildRenderer = (renderer != nil || isRenderingASS || activeEmbeddedTrackKey != nil || loadedExternalKey != nil)
        Task { @MainActor [weak self] in
            let didWrite = await AuraBackgroundWork.runNonThrowing(priority: .utility) {
                let fm = FileManager.default
                try? fm.createDirectory(at: fontsDir, withIntermediateDirectories: true)
                var wroteAny = false
                for entry in pendingWrites {
                    let targetURL = fontsDir.appendingPathComponent(entry.name)
                    if (try? entry.data.write(to: targetURL, options: .atomic)) != nil {
                        wroteAny = true
                    }
                }
                return wroteAny
            }
            guard let self, didWrite, shouldRebuildRenderer else { return }
            self.lastLoadedScriptHash = nil
            self.loadedExternalKey = nil
            self.ensureRendererPrepared(forceRebuild: true)
        }
    }

    @discardableResult
    func syncEmbeddedASS(
        track: TrackInfo?,
        cues: [SubtitleCue],
        sourceTime: Double,
        manualOffset: Double
    ) -> Bool {
        guard let track,
              (track.codec.lowercased() == "ass" || track.codec.lowercased() == "ssa"),
              let header = track.assHeader,
              !header.isEmpty else {
            clearEmbeddedASS()
            return false
        }

        loadedExternalKey = nil
        pendingExternalLoad = nil
        let key = "\(track.id)|\(header.hashValue)"

        if activeEmbeddedTrackKey != key || scriptBuilder == nil {
            activeEmbeddedTrackKey = key
            let builder = ASSScriptBuilder(header: header)
            self.scriptBuilder = builder
            for cue in cues {
                if let rawText = cue.text, !rawText.isEmpty {
                    builder.add(rawEventText: rawText, start: cue.startTime, end: cue.endTime)
                }
            }
            let fullScript = builder.script()
            let hash = fullScript.hashValue
            lastLoadedScriptHash = hash
            if let renderer {
                renderer.loadTrack(content: fullScript)
            } else {
                pendingEmbeddedScript = (fullScript, hash, sourceTime, manualOffset)
                ensureRendererPrepared()
            }
        } else if let builder = scriptBuilder {
            var addedNew = false
            for cue in cues {
                if let rawText = cue.text, !rawText.isEmpty {
                    if builder.add(rawEventText: rawText, start: cue.startTime, end: cue.endTime) {
                        addedNew = true
                    }
                }
            }
            if addedNew || lastLoadedScriptHash == nil {
                let fullScript = builder.script()
                let newHash = fullScript.hashValue
                if newHash != lastLoadedScriptHash {
                    lastLoadedScriptHash = newHash
                    if let renderer {
                        renderer.reloadTrack(content: fullScript)
                    } else {
                        pendingEmbeddedScript = (fullScript, newHash, sourceTime, manualOffset)
                        ensureRendererPrepared()
                    }
                }
            } else if var pending = pendingEmbeddedScript {
                pending.sourceTime = sourceTime
                pending.manualOffset = manualOffset
                pendingEmbeddedScript = pending
            }
        }

        isRenderingASS = true
        renderer?.setTimeOffset(max(0, sourceTime - manualOffset))
        return true
    }
}
#endif

#else

@MainActor
@Observable
final class ASSRenderCoordinator {
    private(set) var isRenderingASS: Bool = false

    func loadExternalASS(content: String, trackKey: String, currentTime: Double, manualOffset: Double) {}
    func updateExternalTimeOffset(currentTime: Double, manualOffset: Double) {}
    func clearExternalASS() {}
    func clearEmbeddedASS() {}
    func clearAll() {}
}

#if canImport(AetherEngine)
extension ASSRenderCoordinator {
    func installFontAttachments(_ attachments: [FontAttachment]) {}
    @discardableResult
    func syncEmbeddedASS(track: TrackInfo?, cues: [SubtitleCue], sourceTime: Double, manualOffset: Double) -> Bool { false }
}
#endif

#endif
