import SwiftUI

// MARK: - Verified Stream Card Formatting Helper (Zero Fabricated Capabilities)

struct AuraStreamCardPresentation: Equatable, Sendable {
    let headline: String
    let detailLine: String?
    let sourceLine: String?
    let isCached: Bool
}

struct AuraMinimalistStreamLines: Equatable, Sendable {
    let resolutionLine: String
    let detailLine: String?
}

enum AuraStreamPresentationHelper {
    /// Derives concise stream metadata strictly from verified parsed `StremioStream` properties.
    /// Never invents 4K, Dolby Vision, HDR, audio channels, codecs, or cache claims not present on the stream.
    static func cardPresentation(for stream: StremioStream, index: Int) -> AuraStreamCardPresentation {
        let parsed = stream.parsedInfo

        var headlineParts: [String] = []
        if parsed.resolution != .unknown {
            headlineParts.append(parsed.resolution.displayName)
        }
        if let hdr = parsed.hdrType {
            headlineParts.append(hdr.displayName)
        }

        let headline: String
        if !headlineParts.isEmpty {
            headline = headlineParts.joined(separator: " · ")
        } else {
            let fallbackTitle = cleanedTitleLine(from: stream)
            headline = fallbackTitle ?? "Stream \(index + 1)"
        }

        let detailParts = [
            parsed.audioCodec,
            parsed.releaseType,
            parsed.fileSize
        ].compactMap { value -> String? in
            guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
                return nil
            }
            return trimmed
        }
        let detailLine = detailParts.isEmpty ? nil : detailParts.joined(separator: " · ")

        var providerParts: [String] = []
        if let provider = cleanedProviderName(from: parsed.providerName) {
            providerParts.append(provider)
        }
        if parsed.isCached {
            providerParts.append("Cached")
        }
        let sourceLine = providerParts.isEmpty ? nil : providerParts.joined(separator: " · ")

        return AuraStreamCardPresentation(
            headline: headline,
            detailLine: detailLine,
            sourceLine: sourceLine,
            isCached: parsed.isCached
        )
    }

    /// Formats strictly two clean lines for the minimalist cinema shelf card from verified stream metadata:
    /// - Top line: Resolution only (e.g., `4K`, `1080p`).
    /// - Bottom line: `Quality · HDR/DV · Size` (e.g., `BluRay · HDR10+ · 78.1 GB`).
    static func minimalistCardLines(for stream: StremioStream, index: Int) -> AuraMinimalistStreamLines {
        let parsed = stream.parsedInfo

        let resolutionLine: String
        if parsed.resolution != .unknown {
            resolutionLine = parsed.resolution.displayName
        } else if let fallback = cleanedTitleLine(from: stream) {
            resolutionLine = fallback
        } else {
            resolutionLine = "Stream \(index + 1)"
        }

        var bottomParts: [String] = []
        if let releaseType = parsed.releaseType?.trimmingCharacters(in: .whitespacesAndNewlines),
           !releaseType.isEmpty {
            bottomParts.append(releaseType)
        }
        if let hdrDisplay = parsed.hdrType?.displayName.trimmingCharacters(in: .whitespacesAndNewlines),
           !hdrDisplay.isEmpty {
            bottomParts.append(hdrDisplay)
        }
        if let fileSize = parsed.fileSize?.trimmingCharacters(in: .whitespacesAndNewlines),
           !fileSize.isEmpty {
            bottomParts.append(fileSize)
        }

        if bottomParts.isEmpty,
           let audio = parsed.audioCodec?.trimmingCharacters(in: .whitespacesAndNewlines),
           !audio.isEmpty {
            bottomParts.append(audio)
        }

        let detailLine = bottomParts.isEmpty ? nil : bottomParts.joined(separator: " \u{00B7} ")
        return AuraMinimalistStreamLines(resolutionLine: resolutionLine, detailLine: detailLine)
    }

    /// Selects the auto-preferred stream using AuraTV's existing `StreamAutoSelector` without altering ordering.
    static func bestStream(in streams: [StremioStream]) -> StremioStream? {
        StreamAutoSelector.selectBestStream(from: streams)
            ?? streams.first(where: { stream in
                guard let url = stream.url?.trimmingCharacters(in: .whitespacesAndNewlines) else { return false }
                return !url.isEmpty
            })
    }

    static func resolveArtworkURL(pathOrURL: String?, size: String = "w1280") -> URL? {
        guard let raw = pathOrURL?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        if raw.hasPrefix("http://") || raw.hasPrefix("https://") {
            return URL(string: raw)
        }
        return TMDBService.shared.imageURL(path: raw, size: size)
    }

    private static func cleanedTitleLine(from stream: StremioStream) -> String? {
        for raw in [stream.title, stream.description, stream.name] {
            guard let candidate = raw?
                .components(separatedBy: .newlines)
                .first?
                .trimmingCharacters(in: .whitespacesAndNewlines),
                !candidate.isEmpty else {
                continue
            }
            return candidate
        }
        return nil
    }

    private static func cleanedProviderName(from rawProvider: String?) -> String? {
        guard let rawProvider else { return nil }
        let cleaned = rawProvider
            .replacingOccurrences(of: "⚡", with: "")
            .replacingOccurrences(of: "💾", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? nil : cleaned
    }
}

// MARK: - Progressive Stream Identity & Stable Focus Reconciliation

struct AuraIdentifiedStream: Equatable, Identifiable, Sendable {
    let stableId: String
    let index: Int
    let stream: StremioStream

    var id: String { stableId }
}

enum AuraStreamPickerIdentity {
    static func stableBaseKey(for stream: StremioStream) -> String {
        if let url = stream.url?.trimmingCharacters(in: .whitespacesAndNewlines), !url.isEmpty {
            return "url:\(url)"
        }
        if let hash = stream.infoHash?.trimmingCharacters(in: .whitespacesAndNewlines), !hash.isEmpty {
            return "hash:\(hash.lowercased()):\(stream.fileIdx ?? -1)"
        }
        let name = stream.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let title = stream.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let desc = stream.description?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return "meta:\(name)|\(title)|\(desc)"
    }

    static func identify(_ streams: [StremioStream]) -> [AuraIdentifiedStream] {
        var counts: [String: Int] = [:]
        var identified: [AuraIdentifiedStream] = []
        identified.reserveCapacity(streams.count)
        for (idx, stream) in streams.enumerated() {
            let base = stableBaseKey(for: stream)
            let occurrence = (counts[base] ?? 0) + 1
            counts[base] = occurrence
            let uniqueKey = occurrence == 1 ? base : "\(base)#\(occurrence)"
            identified.append(AuraIdentifiedStream(stableId: uniqueKey, index: idx, stream: stream))
        }
        return identified
    }

    static func matchesSelected(_ candidate: StremioStream, selected: StremioStream?) -> Bool {
        guard let selected else { return false }
        return stableBaseKey(for: candidate) == stableBaseKey(for: selected)
    }
}

enum AuraStreamPickerFocusDecision: Equatable, Sendable {
    case stream(String)
    case retry
    case close
    case keepCurrent
}

enum AuraStreamPickerFocusResolver {
    static func initialFocus(
        in items: [AuraIdentifiedStream],
        selectedStream: StremioStream?,
        hasError: Bool,
        canRetry: Bool
    ) -> AuraStreamPickerFocusDecision {
        if let selected = selectedStream,
           let matched = items.first(where: { AuraStreamPickerIdentity.matchesSelected($0.stream, selected: selected) }) {
            return .stream(matched.stableId)
        }
        if let firstPlayable = items.first(where: { !($0.stream.url?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) }) {
            return .stream(firstPlayable.stableId)
        }
        if let first = items.first {
            return .stream(first.stableId)
        }
        if hasError && canRetry {
            return .retry
        }
        return .close
    }

    static func reconcileFocus(
        currentFocusedStreamId: String?,
        previousItems: [AuraIdentifiedStream],
        newItems: [AuraIdentifiedStream],
        selectedStream: StremioStream?,
        hasError: Bool,
        canRetry: Bool
    ) -> AuraStreamPickerFocusDecision {
        if let currentId = currentFocusedStreamId {
            // Focus stays strictly locked on the same stream across insertions and reorderings.
            if newItems.contains(where: { $0.stableId == currentId }) {
                return .stream(currentId)
            }
            // If the previously focused stream disappeared, choose the closest surviving neighbor.
            if !newItems.isEmpty {
                if let oldIndex = previousItems.firstIndex(where: { $0.stableId == currentId }) {
                    let clampedIndex = min(oldIndex, newItems.count - 1)
                    return .stream(newItems[clampedIndex].stableId)
                }
                return initialFocus(in: newItems, selectedStream: selectedStream, hasError: hasError, canRetry: canRetry)
            }
            return (hasError && canRetry) ? .retry : .close
        }

        // First stream(s) arrived from an empty loading state.
        if previousItems.isEmpty && !newItems.isEmpty {
            return initialFocus(in: newItems, selectedStream: selectedStream, hasError: hasError, canRetry: canRetry)
        }
        return .keepCurrent
    }
}

// MARK: - Stream Picker Sheet (Minimalist Bottom Cinema Shelf)

struct StreamPickerSheet: View {
    let title: String
    let streams: [StremioStream]
    var selectedStream: StremioStream? = nil
    var isLoadingMore: Bool = false
    var subtitle: String? = nil
    var mediaType: String = "movie"
    var tmdbId: Int? = nil
    var backdropPath: String? = nil
    var posterPath: String? = nil
    var logoPath: String? = nil
    var metadataText: String? = nil
    var contextBadgeText: String? = nil
    var errorMessage: String? = nil
    var onRetry: (() -> Void)? = nil
    let onSelect: (StremioStream) -> Void
    let onDismiss: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @FocusState private var focusedControl: PickerFocus?
    @State private var themeCoordinator = AppThemeCoordinator.shared
    @State private var extractedArtworkColor: Color? = nil
    @State private var didApplyInitialFocus = false
    @State private var lastIdentifiedStreams: [AuraIdentifiedStream] = []

    enum PickerFocus: Hashable {
        case close
        case retry
        case stream(String)
    }

    private var identifiedStreams: [AuraIdentifiedStream] {
        AuraStreamPickerIdentity.identify(streams)
    }

    private var heroArtworkURLs: [URL] {
        AuraArtworkURLBuilder.candidateURLs(
            paths: [backdropPath, posterPath],
            role: .streamPickerBackdrop
        )
    }

    private var artworkHarmony: AuraArtworkColorHarmony {
        let source = extractedArtworkColor ?? (themeCoordinator.focusedGlowColor == .clear ? nil : themeCoordinator.focusedGlowColor)
        return AuraArtworkColorHarmony.resolve(from: source, reduceTransparency: reduceTransparency)
    }

    private var deepScrimPalette: (scrim: Color, bottomScrim: Color, cardTint: Color) {
        let fallbackScrim = Color(red: 14.0 / 255.0, green: 19.0 / 255.0, blue: 26.0 / 255.0)
        let fallbackBottom = Color(red: 9.0 / 255.0, green: 13.0 / 255.0, blue: 18.0 / 255.0)
        let fallbackCard = Color(red: 24.0 / 255.0, green: 32.0 / 255.0, blue: 44.0 / 255.0)

        guard let source = extractedArtworkColor ?? (themeCoordinator.focusedGlowColor == .clear ? nil : themeCoordinator.focusedGlowColor) else {
            return (fallbackScrim, fallbackBottom, fallbackCard)
        }
        var h: CGFloat = 0
        var s: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        let uiColor = UIColor(source)
        guard uiColor.getHue(&h, saturation: &s, brightness: &b, alpha: &a), s >= 0.08 else {
            return (fallbackScrim, fallbackBottom, fallbackCard)
        }

        let scrimSat = min(max(s * 0.62, 0.28), 0.48)
        let scrimBri = min(max(b * 0.26, 0.10), 0.18)
        let bottomBri = min(max(scrimBri * 0.72, 0.07), 0.13)
        let cardSat = min(max(scrimSat * 0.78, 0.20), 0.36)
        let cardBri = min(max(scrimBri * 1.55, 0.20), 0.28)

        return (
            Color(hue: Double(h), saturation: Double(scrimSat), brightness: Double(scrimBri)),
            Color(hue: Double(h), saturation: Double(scrimSat), brightness: Double(bottomBri)),
            Color(hue: Double(h), saturation: Double(cardSat), brightness: Double(cardBri))
        )
    }

    private var deepBottomCanvasColor: Color {
        deepScrimPalette.bottomScrim
    }

    private var initialFocusTarget: PickerFocus? {
        pickerFocus(from: AuraStreamPickerFocusResolver.initialFocus(
            in: identifiedStreams,
            selectedStream: selectedStream,
            hasError: errorMessage != nil,
            canRetry: onRetry != nil
        ))
    }

    private var focusedStreamStableId: String? {
        if case .stream(let stableId) = focusedControl {
            return stableId
        }
        return nil
    }

    private func pickerFocus(from decision: AuraStreamPickerFocusDecision) -> PickerFocus? {
        switch decision {
        case .stream(let stableId): return .stream(stableId)
        case .retry: return .retry
        case .close: return .close
        case .keepCurrent: return focusedControl
        }
    }

    var body: some View {
        let currentItems = identifiedStreams
        let streamIdentitySignature = currentItems.map(\.stableId)

        ZStack(alignment: .bottomLeading) {
            deepBottomCanvasColor
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ignoresSafeArea()

            upperBackdropLayer
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(alignment: .leading, spacing: 0) {
                topBackButton
                    .padding(.leading, AuraDesignMetrics.screenHorizontalInset)
                    .padding(.top, 52)

                Spacer(minLength: 0)

                bottomCinemaShelf(items: currentItems)
                    .padding(.bottom, 64)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
        .defaultFocus($focusedControl, initialFocusTarget)
        .task(id: heroArtworkURLs.first) {
            guard let url = AuraArtworkURLBuilder.candidateURLs(
                paths: [backdropPath, posterPath],
                role: .catalogCard
            ).first ?? heroArtworkURLs.first else {
                return
            }
            if let extracted = await AuraImageCache.shared.extractGlowColor(for: url), !Task.isCancelled {
                withAnimation(AuraAccessibility.effectiveAnimation(AuraMotion.atmosphericTransition, reduceMotion: reduceMotion)) {
                    extractedArtworkColor = extracted
                }
            }
        }
        .onAppear {
            lastIdentifiedStreams = currentItems
            guard !didApplyInitialFocus, focusedControl == nil else { return }
            didApplyInitialFocus = true
            focusedControl = initialFocusTarget
        }
        .onChange(of: streamIdentitySignature) { _, _ in
            let decision = AuraStreamPickerFocusResolver.reconcileFocus(
                currentFocusedStreamId: focusedStreamStableId,
                previousItems: lastIdentifiedStreams,
                newItems: currentItems,
                selectedStream: selectedStream,
                hasError: errorMessage != nil,
                canRetry: onRetry != nil
            )
            lastIdentifiedStreams = currentItems
            if decision != .keepCurrent, let resolved = pickerFocus(from: decision) {
                if focusedControl != resolved {
                    focusedControl = resolved
                }
                DispatchQueue.main.async {
                    if focusedControl != resolved {
                        focusedControl = resolved
                    }
                }
            }
        }
        .onExitCommand {
            onDismiss()
        }
    }

    // MARK: - Top-Left Minimal Back Label

    private var topBackButton: some View {
        Button(action: onDismiss) {
            HStack(spacing: 10) {
                Image(systemName: "chevron.left")
                    .font(.caption.weight(.medium))
                    .flipsForRightToLeftLayoutDirection(true)
                Text(title)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
            }
            .foregroundStyle(Color.white.opacity(focusedControl == .close ? 0.96 : 0.72))
            .padding(.horizontal, 4)
            .padding(.vertical, 2)
        }
        .buttonStyle(.plain)
        .buttonBorderShape(.capsule)
        .controlSize(.small)
        .focused($focusedControl, equals: .close)
        .accessibilityIdentifier("stream-picker-close")
        .accessibilityLabel("Back to \(title)")
    }

    // MARK: - Unobstructed Upper ~42% Cinematic Backdrop + Velvet Artwork-Derived Midnight Scrim

    private var upperBackdropLayer: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let height = geometry.size.height
            let palette = deepScrimPalette

            ZStack(alignment: .top) {
                Group {
                    if let heroArtworkURL = heroArtworkURLs.first {
                        AuraCachedImage(
                            url: heroArtworkURL,
                            role: .streamPickerBackdrop,
                            targetSize: CGSize(width: 1920, height: 1080),
                            keepPreviousWhileLoading: true,
                            crossfadeDuration: reduceMotion ? 0.0 : 0.25,
                            fallbackURLs: Array(heroArtworkURLs.dropFirst())
                        ) { image in
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: width, height: height, alignment: .top)
                                .clipped()
                        } placeholder: {
                            palette.scrim
                                .frame(width: width, height: height)
                        }
                    } else {
                        LinearGradient(
                            colors: [palette.cardTint, palette.bottomScrim],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(width: width, height: height)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

                // Smooth velvet artwork-derived midnight melt keeping upper ~42% completely crisp
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.00),
                        .init(color: .clear, location: 0.42),
                        .init(color: palette.scrim.opacity(0.32), location: 0.56),
                        .init(color: palette.scrim.opacity(0.72), location: 0.68),
                        .init(color: palette.scrim.opacity(0.94), location: 0.80),
                        .init(color: palette.bottomScrim.opacity(1.00), location: 1.00)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .frame(width: width, height: height, alignment: .top)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: - Minimalist Lower-Left Title + Bottom Horizontal Stream Shelf

    private func bottomCinemaShelf(items: [AuraIdentifiedStream]) -> some View {
        VStack(alignment: .leading, spacing: 36) {
            HStack(alignment: .center, spacing: 16) {
                if let tmdbId, let logoPath, !logoPath.isEmpty {
                    TitleLogoView(
                        title: title.uppercased(),
                        mediaType: mediaType,
                        tmdbId: tmdbId,
                        preloadedLogoPath: logoPath,
                        maxWidth: 520,
                        maxHeight: 62,
                        alignment: .leading
                    )
                } else {
                    Text(title.uppercased())
                        .font(.title2.weight(.bold))
                        .tracking(1.0)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }

                if isLoadingMore && !streams.isEmpty {
                    ProgressView()
                        .controlSize(.small)
                        .tint(.white.opacity(0.75))
                }
            }
            .padding(.horizontal, AuraDesignMetrics.screenHorizontalInset)

            shelfContentRow(items: items)
        }
    }

    @ViewBuilder
    private func shelfContentRow(items: [AuraIdentifiedStream]) -> some View {
        if let errorMessage, streams.isEmpty && !isLoadingMore {
            ContentUnavailableView {
                Label("Unable to Load Streams", systemImage: "exclamationmark.triangle.fill")
            } description: {
                Text(errorMessage)
                    .font(.caption2.weight(.medium))
                    .lineLimit(2)
            } actions: {
                if let onRetry {
                    AuraNativeCapsuleButton(title: "Retry", systemImage: AuraSymbols.rewatch, prominent: true, action: onRetry)
                        .controlSize(.small)
                        .focused($focusedControl, equals: .retry)
                        .accessibilityIdentifier("stream-picker-retry")
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, minHeight: 140, alignment: .center)
            .modifier(StreamShelfStatusSurfaceModifier(harmony: artworkHarmony, reduceTransparency: reduceTransparency))
            .padding(.horizontal, AuraDesignMetrics.screenHorizontalInset)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("stream-picker-error-state")
        } else if streams.isEmpty {
            if isLoadingMore {
                HStack(spacing: 18) {
                    ProgressView()
                        .scaleEffect(1.2)
                        .tint(.white)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Searching Streams...")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                        Text("Checking configured stream providers...")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(Color.white.opacity(0.68))
                    }

                    Spacer()
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 22)
                .frame(maxWidth: .infinity, minHeight: 112, alignment: .leading)
                .modifier(StreamShelfStatusSurfaceModifier(harmony: artworkHarmony, reduceTransparency: reduceTransparency))
                .padding(.horizontal, AuraDesignMetrics.screenHorizontalInset)
                .frame(height: 140, alignment: .center)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("stream-picker-loading-state")
            } else {
                ContentUnavailableView {
                    Label("No Streams Available", systemImage: "play.slash")
                } description: {
                    Text("Configure a valid AIOStreams, Stremio, or Nuvio manifest URL in Settings.")
                        .font(.caption2.weight(.medium))
                        .lineLimit(2)
                } actions: {
                    if let onRetry {
                        AuraNativeCapsuleButton(title: "Retry", systemImage: AuraSymbols.rewatch, action: onRetry)
                            .controlSize(.small)
                            .focused($focusedControl, equals: .retry)
                            .accessibilityIdentifier("stream-picker-retry")
                    }
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity, minHeight: 140, alignment: .center)
                .modifier(StreamShelfStatusSurfaceModifier(harmony: artworkHarmony, reduceTransparency: reduceTransparency))
                .padding(.horizontal, AuraDesignMetrics.screenHorizontalInset)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("stream-picker-empty-state")
            }
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                ScrollViewReader { proxy in
                    LazyHStack(spacing: 32) {
                        ForEach(items, id: \.stableId) { item in
                            let cardFocused = focusedControl == .stream(item.stableId)
                            StreamPickerCardView(
                                index: item.index,
                                stream: item.stream,
                                isActive: AuraStreamPickerIdentity.matchesSelected(item.stream, selected: selectedStream),
                                isFocused: cardFocused,
                                lines: AuraStreamPresentationHelper.minimalistCardLines(for: item.stream, index: item.index),
                                deepCardTint: deepScrimPalette.cardTint,
                                onSelect: { onSelect(item.stream) }
                            )
                            .equatable()
                            .zIndex(cardFocused ? 10 : 0)
                            .focused($focusedControl, equals: .stream(item.stableId))
                            .id(item.stableId)
                        }
                    }
                    .padding(.horizontal, AuraDesignMetrics.screenHorizontalInset)
                    .padding(.vertical, 8)
                    .onChange(of: focusedControl) { _, target in
                        if case .stream(let stableId) = target {
                            withAnimation(AuraAccessibility.effectiveAnimation(.easeInOut(duration: 0.18), reduceMotion: reduceMotion)) {
                                proxy.scrollTo(stableId, anchor: .center)
                            }
                        }
                    }
                    .onChange(of: items.map(\.stableId)) { _, _ in
                        if case .stream(let stableId) = focusedControl {
                            proxy.scrollTo(stableId, anchor: .center)
                        }
                    }
                }
            }
            .scrollClipDisabled()
            .frame(height: 140)
        }
    }
}

// MARK: - Translucent Status Surface Helper

private struct StreamShelfStatusSurfaceModifier: ViewModifier {
    let harmony: AuraArtworkColorHarmony
    let reduceTransparency: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        if reduceTransparency {
            content
                .background(AuraColorSystem.reducedTransparencySurface, in: shape)
                .overlay(shape.strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
        } else {
            content
                .glassEffect(.regular, in: shape)
                .overlay(shape.strokeBorder(harmony.borderTint.opacity(0.28), lineWidth: 1))
        }
    }
}

// MARK: - Minimalist 2-Line Native Liquid Glass & Pearlescent White-Focus Stream Card

private struct AuraPlatterFreeStreamCardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
    }
}

private struct StreamPickerCardView: View, Equatable {
    let index: Int
    let stream: StremioStream
    let isActive: Bool
    let isFocused: Bool
    let lines: AuraMinimalistStreamLines
    let deepCardTint: Color
    let onSelect: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    static func == (lhs: StreamPickerCardView, rhs: StreamPickerCardView) -> Bool {
        lhs.index == rhs.index &&
        lhs.stream == rhs.stream &&
        lhs.isActive == rhs.isActive &&
        lhs.isFocused == rhs.isFocused &&
        lhs.lines == rhs.lines &&
        lhs.deepCardTint == rhs.deepCardTint
    }

    private var cardAccessibilityLabel: String {
        [lines.resolutionLine, lines.detailLine]
            .compactMap { $0 }
            .joined(separator: ", ")
    }

    var body: some View {
        let cardShape = RoundedRectangle(cornerRadius: 24, style: .continuous)

        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 5) {
                Text(lines.resolutionLine)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(isFocused ? Color(red: 10.0 / 255.0, green: 13.0 / 255.0, blue: 18.0 / 255.0) : .white)
                    .lineLimit(1)
                    .truncationMode(.tail)

                if let detailLine = lines.detailLine {
                    Text(detailLine)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(
                            isFocused
                                ? Color(red: 0.16, green: 0.19, blue: 0.24).opacity(0.85)
                                : Color.white.opacity(0.76)
                        )
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .padding(.leading, 26)
            .padding(.trailing, 24)
            .frame(width: 416, height: 124, alignment: .leading)
            .modifier(
                StreamCardSurfaceModifier(
                    shape: cardShape,
                    isFocused: isFocused,
                    deepCardTint: deepCardTint,
                    reduceTransparency: reduceTransparency
                )
            )
            .scaleEffect(isFocused && !reduceMotion ? 1.05 : 1.0)
            .shadow(
                color: isFocused ? Color.white.opacity(0.28) : .clear,
                radius: isFocused ? 18 : 0,
                x: 0,
                y: isFocused ? 2 : 0
            )
            .shadow(
                color: isFocused ? Color(red: 1.0, green: 0.97, blue: 0.90).opacity(0.18) : .clear,
                radius: isFocused ? 34 : 0,
                x: 0,
                y: isFocused ? 8 : 0
            )
            .animation(
                reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.82),
                value: isFocused
            )
        }
        .buttonStyle(AuraPlatterFreeStreamCardButtonStyle())
        .accessibilityIdentifier("stream-card-\(index)")
        .accessibilityLabel(cardAccessibilityLabel)
        .accessibilityValue(isActive ? "Current" : "")
        .accessibilityHint("Starts playback using this stream")
    }
}

private struct StreamCardSurfaceModifier: ViewModifier {
    let shape: RoundedRectangle
    let isFocused: Bool
    let deepCardTint: Color
    let reduceTransparency: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if isFocused {
            content
                .background(
                    LinearGradient(
                        colors: [
                            Color.white,
                            Color(red: 0.949, green: 0.957, blue: 0.969)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    in: shape
                )
                .overlay(
                    shape.strokeBorder(Color.white.opacity(0.95), lineWidth: 1)
                )
        } else if reduceTransparency {
            content
                .background(deepCardTint.opacity(0.92), in: shape)
                .overlay(
                    shape.strokeBorder(Color.white.opacity(0.24), lineWidth: 1)
                )
        } else {
            content
                .glassEffect(.regular.tint(deepCardTint.opacity(0.58)), in: shape)
                .overlay(
                    shape.strokeBorder(Color.white.opacity(0.24), lineWidth: 1)
                )
        }
    }
}
