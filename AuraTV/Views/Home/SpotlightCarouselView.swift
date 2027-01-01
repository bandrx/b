import SwiftUI
import Combine
import UIKit

// MARK: - Home Hero Mode

enum HomeHeroStyle: String {
    case ambient = "Ambient"
    case spotlight = "Spotlight"

    init(settingValue: String) {
        switch settingValue.lowercased() {
        case "spotlight": self = .spotlight
        default: self = .ambient
        }
    }
}

struct AuraHeroNavDestination: Identifiable, Hashable {
    let id = UUID()
    let tmdbId: Int
    let mediaType: String
    let title: String
    let overview: String?
    let posterPath: String?
    let backdropPath: String?
    let logoPath: String?
    let releaseYear: String?
    let voteAverage: Double?
}

// MARK: - Home Hero Carousel (Ambient Edge-to-Edge & Spotlight Card Modes)

struct SpotlightCarouselView: View {
    let items: [TMDBMovie]
    var style: HomeHeroStyle = .ambient
    var logos: [Int: String] = [:]
    var runtimes: [Int: Int] = [:]
    var certifications: [Int: String] = [:]
    var ratings: [Int: Double] = [:]
    var customBackdrops: [Int: String] = [:]
    var showLogos: Bool = true
    var autoPlayTrailersOnFocus: Bool = false
    var scrollProgress: CGFloat = 0
    var ambientHeroHeight: CGFloat = 1080
    var zoomNamespace: Namespace.ID? = nil
    var allowsFocus: Bool = true
    var shouldPauseAutoRotation: (() -> Bool)? = nil
    var embedArtworkProbe: Bool = true
    var focusedItem: FocusState<String?>.Binding
    var onHeroFocusChanged: ((Bool) -> Void)? = nil
    var onMoveDownFromHero: (() -> Void)? = nil
    var onResolvedHeroArtworkState: ((AuraArtworkResolvedState?) -> Void)? = nil
    var onSelectHeroDestination: ((AuraHeroNavDestination) -> Void)? = nil
    var onPlayItem: ((TMDBMovie, Bool) -> Void)? = nil
    var onPlayPreview: ((HomeFocusedTrailerPreview, Bool) -> Void)? = nil

    @State private var currentIndex: Int = 0
    @State private var heroControlFocused: Bool = false
    @State private var metadataVisible: Bool = true
    @State private var metadataRevealTask: Task<Void, Never>? = nil
    @State private var heroNavigationTarget: AuraHeroNavDestination? = nil
    @State private var previewStore = HeroTrailerPreviewStore.shared
    @State private var themeCoordinator = AppThemeCoordinator.shared
    @State private var navMemory = AuraNavigationMemory.shared
    @State private var resolvedHeroState: AuraArtworkResolvedState? = nil
    @State private var rotationTimer = Timer.publish(every: 18, on: .main, in: .common).autoconnect()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.auraZoomNamespace) private var envZoomNamespace

    private var resolvedZoomNamespace: Namespace.ID? {
        zoomNamespace ?? envZoomNamespace
    }

    private var clampedScrollProgress: CGFloat {
        min(max(scrollProgress, 0), 1)
    }

    private static let stableAmbientHeroZoomID = "zoom_home_ambient_hero"

    private var activeHeroZoomID: String {
        if style == .ambient {
            return Self.stableAmbientHeroZoomID
        }
        if let preview = trailerPreview {
            return AuraZoomTransitionID.hero(mediaType: preview.mediaType, tmdbId: preview.tmdbId)
        }
        guard !items.isEmpty else { return "zoom_hero_empty" }
        return AuraZoomTransitionID.hero(mediaType: "movie", tmdbId: currentItem.id)
    }

    private var activeHeroAccessibilityTitle: String {
        if let preview = trailerPreview {
            return preview.title
        }
        return items.isEmpty ? "Featured" : currentItem.title
    }

    private var localizedScrimTint: Color {
        guard !reduceTransparency else { return .black }
        let extracted = themeCoordinator.focusedGlowColor
        return AuraArtworkColorHarmony.resolve(
            from: extracted == .clear ? nil : extracted,
            reduceTransparency: reduceTransparency
        ).ambientWash
    }

    private var isHeroFocused: Bool {
        heroControlFocused || focusedItem.wrappedValue == "home_hero"
    }

    private var trailerPreview: HomeFocusedTrailerPreview? {
        autoPlayTrailersOnFocus ? previewStore.heroTrailerPreview : nil
    }

    var body: some View {
        if items.isEmpty && trailerPreview == nil {
            heroPlaceholder
        } else {
            ZStack(alignment: .topLeading) {
                Group {
                    switch style {
                    case .ambient:
                        ambientHero
                    case .spotlight:
                        spotlightHero
                    }
                }
                if embedArtworkProbe {
                    AuraUITestArtworkProbeView(
                        identifier: "hero-artwork-probe-home",
                        state: resolvedHeroState
                    )
                }
            }
            .navigationDestination(item: $heroNavigationTarget) { target in
                if target.mediaType == "series" {
                    SeriesDetailView(
                        tmdbId: target.tmdbId,
                        initialTitle: target.title,
                        initialOverview: target.overview,
                        initialPosterPath: target.posterPath,
                        initialBackdropPath: target.backdropPath,
                        initialYear: target.releaseYear,
                        initialVoteAverage: target.voteAverage,
                        zoomSourceID: activeHeroZoomID
                    )
                } else {
                    MovieDetailView(
                        tmdbId: target.tmdbId,
                        initialTitle: target.title,
                        initialOverview: target.overview,
                        initialPosterPath: target.posterPath,
                        initialBackdropPath: target.backdropPath,
                        initialLogoPath: target.logoPath,
                        initialYear: target.releaseYear,
                        initialVoteAverage: target.voteAverage,
                        zoomSourceID: activeHeroZoomID
                    )
                }
            }
            .onReceive(rotationTimer) { _ in
                let recentlyInteracted = (CFAbsoluteTimeGetCurrent() - AuraNavigationMemory.shared.lastFocusMoveTime) < 10.0
                guard trailerPreview == nil,
                      items.count > 1,
                      !isHeroFocused,
                      !recentlyInteracted,
                      !(shouldPauseAutoRotation?() ?? false),
                      !navMemory.hasActiveDetail,
                      navMemory.activeTabKey == "Home",
                      heroNavigationTarget == nil else {
                    return
                }
                advanceHeroSlide(by: 1, userInitiated: false)
            }
            .onAppear {
                resetAutoRotationTimer()
                prefetchUpcomingSlides(from: currentIndex)
                if !items.isEmpty {
                    updateHeroAmbientTheme(for: currentItem)
                }
            }
            .onDisappear {
                metadataRevealTask?.cancel()
            }
            .onChange(of: currentIndex) { _, _ in
                metadataRevealTask?.cancel()
                if reduceMotion {
                    metadataVisible = true
                    return
                }
                metadataVisible = false
                metadataRevealTask = Task { @MainActor in
                    await Task.yield()
                    guard !Task.isCancelled else { return }
                    withAnimation(.easeOut(duration: 0.30)) {
                        metadataVisible = true
                    }
                }
            }
        }
    }

    private func resetAutoRotationTimer() {
        rotationTimer = Timer.publish(every: 18, on: .main, in: .common).autoconnect()
    }

    private func advanceHeroSlide(by delta: Int, userInitiated: Bool) {
        guard items.count > 1 else { return }
        let count = items.count
        let normalizedCurrent = currentIndex % count
        let nextIdx = (normalizedCurrent + delta + count) % count
        guard nextIdx != normalizedCurrent else { return }
        // Mutate currentIndex without wrapping in withAnimation so SwiftUI never animates
        // button/container bounds; AuraCachedImage handles smooth opacity crossfade internally.
        currentIndex = nextIdx
        prefetchUpcomingSlides(from: nextIdx)
        updateHeroAmbientTheme(for: items[nextIdx])
        if userInitiated {
            resetAutoRotationTimer()
        }
    }

    private func handleHeroMoveCommand(_ direction: MoveCommandDirection) {
        guard isHeroFocused else { return }
        if direction == .down {
            AuraNavigationMemory.shared.noteRealFocusMovement()
            onMoveDownFromHero?()
            return
        }
        guard trailerPreview == nil else { return }
        guard items.count > 1 else {
            return
        }
        let normalizedCurrent = currentIndex % items.count
        switch direction {
        case .right:
            AuraNavigationMemory.shared.noteRealFocusMovement()
            advanceHeroSlide(by: 1, userInitiated: true)
        case .left:
            // On slide > 0, step back cleanly; on slide 0, let native TabView(.sidebarAdaptable) open the sidebar.
            if normalizedCurrent > 0 {
                AuraNavigationMemory.shared.noteRealFocusMovement()
                advanceHeroSlide(by: -1, userInitiated: true)
            }
        default:
            break
        }
    }

    private func updateHeroAmbientTheme(for item: TMDBMovie) {
        AppThemeCoordinator.shared.updateFocusedArtwork(
            posterPath: item.posterPath,
            backdropPath: customBackdrops[item.id] ?? item.backdropPath
        )
    }

    private func handlePlayAction(forcePicker: Bool) {
        if let preview = trailerPreview, let onPlayPreview {
            onPlayPreview(preview, forcePicker)
        } else if !items.isEmpty {
            onPlayItem?(currentItem, forcePicker)
        }
    }

    private func prefetchUpcomingSlides(from index: Int) {
        guard items.count > 1 else { return }
        let upcomingIndices = [1, 2].map { (index + $0) % items.count }
        let urls: [URL] = upcomingIndices.compactMap { idx in
            let item = items[idx]
            let path = customBackdrops[item.id] ?? item.backdropPath ?? item.posterPath
            return AuraArtworkURLBuilder.primaryURL(path: path, role: .homeBackdrop)
        }
        AuraImageCache.shared.prefetch(
            urls: urls,
            role: .homeBackdrop,
            logicalSize: CGSize(width: 1920, height: 1080),
            limit: 2
        )
    }

    private var currentItem: TMDBMovie {
        items[currentIndex % items.count]
    }

    private var nextItem: TMDBMovie {
        items[(currentIndex + 1) % items.count]
    }

    // MARK: - Style A: Full-Bleed Ambient Hero (Clean Title Logo Only + Localized Color-Matched Scrim)

    private var ambientHero: some View {
        let scroll = clampedScrollProgress
        let titleScrollOpacity = max(0.0, 1.0 - (scroll * 1.35))
        let slideTitles: [String] = trailerPreview.map { [$0.title] } ?? items.map(\.title)
        let activeSlideIndex = slideTitles.isEmpty ? 0 : (currentIndex % slideTitles.count)

        return GeometryReader { geometry in
            let resolvedWidth = max(geometry.size.width + geometry.safeAreaInsets.leading + geometry.safeAreaInsets.trailing, 1920)
            let resolvedHeight: CGFloat = ambientHeroHeight

            ZStack(alignment: .bottomLeading) {
                AuraColorSystem.charcoalCanvas

                // Full-bleed 100% edge-to-edge 1920x1080 Apple TV style hero artwork locked with aspectFill
                heroBackdropLayer(width: resolvedWidth, height: max(resolvedHeight, 1080))
                    .frame(width: resolvedWidth, height: max(resolvedHeight, 1080), alignment: .center)
                    .clipped()
                    .overlay {
                        // Permanently mounted fold-transition dim layer: animate opacity only (zero black flash)
                        AuraColorSystem.charcoalCanvas
                            .opacity(reduceMotion ? (scroll > 0.05 ? 0.62 : 0.0) : scroll * 0.85)
                            .animation(reduceMotion ? nil : .easeOut(duration: 0.22), value: scroll)
                    }
                    .overlay(localizedColorMatchedHeroScrim)
                    .allowsHitTesting(false)

                // Lower-Left Hero Identity: ClearLogo + Metadata Row (Year · Rating/10 · Genre) + 2-Line Overview + Pagination Dots
                VStack(alignment: .leading, spacing: 14) {
                    activeTitleView(maxWidth: 560, maxHeight: 118, fallbackSize: 54)
                        .scaleEffect(isHeroFocused && !reduceMotion ? 1.025 : 1.0, anchor: .bottomLeading)
                        .shadow(
                            color: isHeroFocused ? Color.white.opacity(0.16) : Color.black.opacity(0.48),
                            radius: isHeroFocused ? 14 : 6,
                            y: 2
                        )
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.22), value: isHeroFocused)

                    if let metadataLine = activeHeroMetadataLine {
                        Text(metadataLine)
                            .font(.callout.weight(.semibold).monospacedDigit())
                            .foregroundStyle(Color.white.opacity(0.84))
                            .lineLimit(1)
                            .shadow(color: Color.black.opacity(0.70), radius: 6, y: 1)
                    }

                    if let overview = activeHeroOverview {
                        Text(overview)
                            .font(.caption.weight(.regular))
                            .foregroundStyle(Color.white.opacity(0.78))
                            .lineLimit(2)
                            .lineSpacing(3)
                            .frame(maxWidth: 720, alignment: .leading)
                            .shadow(color: Color.black.opacity(0.72), radius: 6, y: 1)
                    }

                    if trailerPreview == nil && slideTitles.count > 1 {
                        HStack(spacing: 8) {
                            ForEach(0..<slideTitles.count, id: \.self) { idx in
                                Capsule(style: .continuous)
                                    .fill(idx == activeSlideIndex ? Color.white : Color.white.opacity(0.32))
                                    .frame(width: idx == activeSlideIndex ? 24 : 7, height: 7)
                                    .animation(reduceMotion ? nil : .easeOut(duration: 0.22), value: activeSlideIndex)
                            }
                        }
                        .padding(.top, 4)
                        .accessibilityHidden(true)
                    }
                }
                .opacity(metadataVisible ? titleScrollOpacity : 0.0)
                .offset(y: metadataVisible ? 0 : 8)
                .padding(.horizontal, AuraDesignMetrics.screenHorizontalInset)
                .padding(.bottom, 76)
                .allowsHitTesting(false)

                AuraHeroCarouselControlView(
                    slideTitles: slideTitles,
                    activeIndex: activeSlideIndex,
                    slideSize: CGSize(width: resolvedWidth, height: resolvedHeight),
                    allowsFocus: allowsFocus,
                    onSelectSlide: { index in
                        if index != currentIndex && items.indices.contains(index) {
                            currentIndex = index
                        }
                        let dest = makeHeroNavDestination()
                        if let onSelectHeroDestination {
                            onSelectHeroDestination(dest)
                        } else {
                            heroNavigationTarget = dest
                        }
                    },
                    onSlideFocused: { index in
                        heroControlFocused = true
                        onHeroFocusChanged?(true)
                        if trailerPreview == nil, items.indices.contains(index), index != currentIndex {
                            AuraNavigationMemory.shared.noteRealFocusMovement()
                            currentIndex = index
                            prefetchUpcomingSlides(from: index)
                            updateHeroAmbientTheme(for: items[index])
                            resetAutoRotationTimer()
                        } else if !items.isEmpty {
                            updateHeroAmbientTheme(for: currentItem)
                        }
                        AuraNavigationMemory.shared.recordFocus(tab: "Home", itemId: "home_hero", scrollId: "home_top_anchor")
                    },
                    onHeroBlurred: {
                        heroControlFocused = false
                        onHeroFocusChanged?(false)
                    },
                    onPlayPause: {
                        handlePlayAction(forcePicker: false)
                    },
                    onMoveDownFallback: {
                        AuraNavigationMemory.shared.noteRealFocusMovement()
                        onMoveDownFromHero?()
                    },
                    onContextMenuActions: {
                        [
                            AuraCardMenuAction(title: "Play Best Stream", systemImage: "play.fill") {
                                handlePlayAction(forcePicker: false)
                            },
                            AuraCardMenuAction(title: "Choose Stream Source...", systemImage: "list.bullet.rectangle") {
                                handlePlayAction(forcePicker: true)
                            },
                            AuraCardMenuAction(title: "Refresh Library", systemImage: "arrow.clockwise") {
                                AuraLibraryRefreshCoordinator.shared.requestRefresh()
                            }
                        ]
                    }
                )
                .frame(width: resolvedWidth, height: resolvedHeight)
            }
            .frame(width: resolvedWidth, height: resolvedHeight)
            .contentShape(Rectangle())
            .clipped()
        }
        .frame(maxWidth: .infinity, minHeight: ambientHeroHeight, maxHeight: ambientHeroHeight)
        .auraMatchedZoomSource(id: activeHeroZoomID, in: resolvedZoomNamespace)
    }

    private var activeHeroMetadataLine: String? {
        switch activePresentation {
        case .preview(let preview):
            var parts: [String] = []
            if let year = preview.releaseYear, !year.isEmpty {
                parts.append(year)
            }
            if let rating = preview.voteAverage, rating > 0 {
                parts.append(String(format: "★ %.1f", rating))
            }
            parts.append(preview.mediaType == "series" ? "Series" : "Movie")
            return parts.isEmpty ? nil : parts.joined(separator: " · ")

        case .spotlight(let movie):
            var parts: [String] = []
            if let release = movie.releaseDate, release.count >= 4 {
                parts.append(String(release.prefix(4)))
            }
            let tenScaleRating = ratings[movie.id]
                ?? MDBListService.shared.cachedTenScaleMovieRating(tmdbId: movie.id, fallbackVoteAverage: movie.voteAverage)
                ?? movie.voteAverage
            if let score = tenScaleRating, score > 0 {
                parts.append(String(format: "★ %.1f", score))
            }
            if let genre = TMDBGenres.movieGenreNames(for: movie.genreIds).first, !genre.isEmpty {
                parts.append(genre)
            }
            return parts.isEmpty ? nil : parts.joined(separator: " · ")
        }
    }

    private var activeHeroOverview: String? {
        let raw: String?
        switch activePresentation {
        case .preview(let preview):
            raw = preview.overview
        case .spotlight(let movie):
            raw = movie.overview
        }
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    private var localizedColorMatchedHeroScrim: some View {
        ZStack(alignment: .bottomLeading) {
            // Strictly neutral #08080A bottom gradient scrim (zero blue/navy cast) keeping upper 50% artwork unobstructed
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.0),
                    .init(color: .clear, location: 0.48),
                    .init(color: AuraColorSystem.charcoalCanvas.opacity(0.42), location: 0.68),
                    .init(color: AuraColorSystem.charcoalCanvas.opacity(0.84), location: 0.88),
                    .init(color: AuraColorSystem.charcoalCanvas, location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            // Neutral lower-left radial vignette behind ClearLogo, metadata, and 2-line overview
            RadialGradient(
                stops: [
                    .init(color: AuraColorSystem.charcoalCanvas.opacity(0.76), location: 0.0),
                    .init(color: AuraColorSystem.charcoalCanvas.opacity(0.40), location: 0.42),
                    .init(color: .clear, location: 0.82)
                ],
                center: .bottomLeading,
                startRadius: 20,
                endRadius: 760
            )
        }
        .allowsHitTesting(false)
    }

    // MARK: - Style B: Spotlight Rounded Carousel (Clean Title Logo Only, Zero Pagination Dots)

    private var spotlightHero: some View {
        let scroll = clampedScrollProgress
        let backdropBlur: CGFloat = reduceMotion ? 0 : scroll * 18

        return GeometryReader { geometry in
            let cardWidth = max(geometry.size.width - 200, 960)
            let cardHeight: CGFloat = 490

            HStack(spacing: 28) {
                // Main Active Hero Card
                Button {
                    let dest = makeHeroNavDestination()
                    if let onSelectHeroDestination {
                        onSelectHeroDestination(dest)
                    } else {
                        heroNavigationTarget = dest
                    }
                } label: {
                    ZStack(alignment: .bottomLeading) {
                        heroBackdropLayer(width: cardWidth, height: cardHeight)
                            .blur(radius: backdropBlur)
                            .overlay(Color.black.opacity(scroll * 0.45))

                        localizedColorMatchedHeroScrim

                        VStack(alignment: .leading, spacing: 10) {
                            activeTitleView(maxWidth: 520, maxHeight: 110, fallbackSize: 50)
                            if let metadataLine = activeHeroMetadataLine {
                                Text(metadataLine)
                                    .font(.callout.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(Color.white.opacity(0.84))
                                    .lineLimit(1)
                            }
                            if let overview = activeHeroOverview {
                                Text(overview)
                                    .font(.caption.weight(.regular))
                                    .foregroundStyle(Color.white.opacity(0.78))
                                    .lineLimit(2)
                                    .frame(maxWidth: 640, alignment: .leading)
                            }
                        }
                        .opacity(metadataVisible ? 1.0 : 0.0)
                        .offset(y: metadataVisible ? 0 : 8)
                        .padding(.horizontal, 52)
                        .padding(.bottom, 34)
                    }
                    .frame(width: cardWidth, height: cardHeight)
                    .auraNativeArtworkFocusShape(cornerRadius: 22)
                }
                .buttonStyle(.borderless)
                .focused(focusedItem, equals: "home_hero")
                .auraMatchedZoomSource(id: activeHeroZoomID, in: resolvedZoomNamespace)
                .accessibilityLabel(activeHeroAccessibilityTitle)
                .onMoveCommand { direction in
                    handleHeroMoveCommand(direction)
                }
                .onPlayPauseCommand {
                    handlePlayAction(forcePicker: false)
                }
                .modifier(MediaPosterContextMenuModifier(
                    tmdbId: trailerPreview?.tmdbId ?? currentItem.id,
                    mediaType: trailerPreview?.mediaType ?? "movie",
                    title: trailerPreview?.title ?? currentItem.title,
                    posterPath: trailerPreview?.posterPath ?? currentItem.posterPath,
                    backdropPath: trailerPreview?.backdropPath ?? currentItem.backdropPath
                ))

                // Next Peeking Card on the right edge
                if items.count > 1 {
                    ZStack(alignment: .bottomLeading) {
                        backdropImage(for: nextItem, width: cardWidth, height: cardHeight)

                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: .clear, location: 0.52),
                                .init(color: Color.black.opacity(0.84), location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )

                        heroTitleView(for: nextItem, maxWidth: 360, maxHeight: 80, fallbackSize: 36)
                            .padding(.leading, 36)
                            .padding(.bottom, 36)
                    }
                    .frame(width: cardWidth, height: cardHeight)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .opacity(0.78)
                }
            }
            .padding(.leading, 80)
            .padding(.vertical, 14)
        }
        .scrollClipDisabled()
        .frame(height: 518)
    }

    // MARK: - Subviews

    private func makeHeroNavDestination() -> AuraHeroNavDestination {
        if let preview = trailerPreview {
            return AuraHeroNavDestination(
                tmdbId: preview.tmdbId,
                mediaType: preview.mediaType,
                title: preview.title,
                overview: preview.overview,
                posterPath: preview.posterPath,
                backdropPath: preview.backdropPath,
                logoPath: (preview.mediaType != "series" && showLogos) ? logos[preview.tmdbId] : nil,
                releaseYear: preview.releaseYear,
                voteAverage: preview.voteAverage
            )
        }
        return AuraHeroNavDestination(
            tmdbId: currentItem.id,
            mediaType: "movie",
            title: currentItem.title,
            overview: currentItem.overview,
            posterPath: currentItem.posterPath,
            backdropPath: customBackdrops[currentItem.id] ?? currentItem.backdropPath,
            logoPath: showLogos ? logos[currentItem.id] : nil,
            releaseYear: currentItem.releaseDate.flatMap { $0.count >= 4 ? String($0.prefix(4)) : nil },
            voteAverage: currentItem.voteAverage
        )
    }

    @ViewBuilder
    private var activeHeroDestination: some View {
        if let preview = trailerPreview {
            if preview.mediaType == "series" {
                SeriesDetailView(
                    tmdbId: preview.tmdbId,
                    initialTitle: preview.title,
                    initialOverview: preview.overview,
                    initialPosterPath: preview.posterPath,
                    initialBackdropPath: preview.backdropPath,
                    initialYear: preview.releaseYear,
                    initialVoteAverage: preview.voteAverage
                )
            } else {
                MovieDetailView(
                    tmdbId: preview.tmdbId,
                    initialTitle: preview.title,
                    initialOverview: preview.overview,
                    initialPosterPath: preview.posterPath,
                    initialBackdropPath: preview.backdropPath,
                    initialLogoPath: showLogos ? logos[preview.tmdbId] : nil,
                    initialYear: preview.releaseYear,
                    initialVoteAverage: preview.voteAverage
                )
            }
        } else {
            MovieDetailView(
                tmdbId: currentItem.id,
                initialTitle: currentItem.title,
                initialOverview: currentItem.overview,
                initialPosterPath: currentItem.posterPath,
                initialBackdropPath: customBackdrops[currentItem.id] ?? currentItem.backdropPath,
                initialLogoPath: showLogos ? logos[currentItem.id] : nil,
                initialYear: currentItem.releaseDate.flatMap { $0.count >= 4 ? String($0.prefix(4)) : nil },
                initialVoteAverage: currentItem.voteAverage
            )
        }
    }

    private enum ActiveHeroPresentation {
        case preview(HomeFocusedTrailerPreview)
        case spotlight(TMDBMovie)

        var presentationIdentity: String {
            switch self {
            case .preview(let preview):
                let asset = preview.backdropPath ?? preview.posterPath ?? "none"
                return "preview:\(preview.mediaType.lowercased()):\(preview.tmdbId):\(asset)"
            case .spotlight(let movie):
                return "spotlight:movie:\(movie.id)"
            }
        }
    }

    private var activePresentation: ActiveHeroPresentation {
        if let preview = trailerPreview {
            return .preview(preview)
        }
        return .spotlight(currentItem)
    }

    @ViewBuilder
    private func activeTitleView(maxWidth: CGFloat, maxHeight: CGFloat, fallbackSize: CGFloat) -> some View {
        switch activePresentation {
        case .preview(let preview):
            TitleLogoView(
                title: preview.title,
                mediaType: preview.mediaType == "series" ? "tv" : "movie",
                tmdbId: preview.tmdbId,
                preloadedLogoPath: showLogos && preview.mediaType == "movie" ? logos[preview.tmdbId] : nil,
                maxWidth: maxWidth,
                maxHeight: maxHeight,
                fallbackFontSize: fallbackSize,
                alignment: .leading
            )
        case .spotlight(let movie):
            heroTitleView(for: movie, maxWidth: maxWidth, maxHeight: maxHeight, fallbackSize: fallbackSize)
        }
    }

    @ViewBuilder
    private func heroBackdropLayer(width: CGFloat?, height: CGFloat) -> some View {
        switch activePresentation {
        case .preview(let preview):
            // Strictly scope preview backdrop candidates to the focused preview title ONLY —
            // NEVER mix `currentItem` (e.g. Skyfall) into another title's fallback list.
            let previewPaths = [preview.backdropPath, preview.posterPath].compactMap { $0 }
            let previewIdentity = activePresentation.presentationIdentity
            ZStack {
                backdropPathImage(
                    paths: previewPaths,
                    presentationIdentity: previewIdentity,
                    width: width,
                    height: height
                )

                if let streamURL = preview.trailerStreamURL {
                    AuraMutedTrailerVideoView(url: streamURL)
                        .frame(maxWidth: width ?? .infinity, minHeight: height, maxHeight: height)
                        .clipped()
                }
            }
        case .spotlight(let movie):
            backdropImage(for: movie, width: width, height: height)
        }
    }

    @ViewBuilder
    private func heroTitleView(for item: TMDBMovie, maxWidth: CGFloat, maxHeight: CGFloat, fallbackSize: CGFloat) -> some View {
        TitleLogoView(
            title: item.title,
            mediaType: "movie",
            tmdbId: item.id,
            preloadedLogoPath: showLogos ? logos[item.id] : nil,
            maxWidth: maxWidth,
            maxHeight: maxHeight,
            fallbackFontSize: fallbackSize,
            alignment: .leading
        )
    }

    @ViewBuilder
    private func backdropImage(for item: TMDBMovie, width: CGFloat?, height: CGFloat) -> some View {
        // Strictly scope spotlight backdrop candidates to `item` ONLY (override -> backdrop -> poster).
        let primaryPath = customBackdrops[item.id] ?? item.backdropPath ?? item.posterPath
        let sameTitlePaths = [customBackdrops[item.id], item.backdropPath, item.posterPath].compactMap { $0 }
        let identity = "spotlight:movie:\(item.id):\(primaryPath ?? "none")"
        backdropPathImage(
            paths: sameTitlePaths,
            presentationIdentity: identity,
            width: width,
            height: height
        )
    }

    @ViewBuilder
    private func backdropPathImage(
        paths: [String],
        presentationIdentity: String,
        width: CGFloat?,
        height: CGFloat
    ) -> some View {
        let resolvedWidth = max(width ?? 1920, 1)
        let candidateURLs = AuraArtworkURLBuilder.candidateURLs(
            paths: paths.map { Optional($0) },
            role: .homeBackdrop
        )
        if let url = candidateURLs.first {
            AuraCachedImage(
                url: url,
                role: .homeBackdrop,
                targetSize: CGSize(width: resolvedWidth, height: height),
                keepPreviousWhileLoading: true,
                crossfadeDuration: 0.28,
                fallbackURLs: Array(candidateURLs.dropFirst()),
                presentationIdentity: presentationIdentity,
                onPresentationResolved: { state in
                    if resolvedHeroState != state {
                        resolvedHeroState = state
                        onResolvedHeroArtworkState?(state)
                    }
                }
            ) { image in
                // Lock every slide strictly to full-bleed resolvedWidth × height via Color.clear.overlay so differing aspect ratios never show black bars.
                Color.clear
                    .frame(width: resolvedWidth, height: height)
                    .overlay {
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    }
                    .clipped()
            } placeholder: {
                backdropPlaceholder(width: resolvedWidth, height: height)
            }
            .frame(width: resolvedWidth, height: height)
            .clipped()
        } else {
            backdropPlaceholder(width: resolvedWidth, height: height)
                .onAppear {
                    let exhausted = AuraArtworkResolvedState(
                        presentationIdentity: presentationIdentity,
                        resolvedURL: nil,
                        candidateIndex: nil,
                        isProvisional: false,
                        isFinal: true,
                        isExhausted: true
                    )
                    resolvedHeroState = exhausted
                    onResolvedHeroArtworkState?(exhausted)
                }
        }
    }

    @ViewBuilder
    private func backdropPlaceholder(width: CGFloat?, height: CGFloat) -> some View {
        AuraShimmerPlaceholderView(cornerRadius: 0, iconName: "film")
            .frame(maxWidth: width ?? .infinity, minHeight: height, maxHeight: height)
    }

    private var heroPlaceholder: some View {
        Rectangle()
            .fill(AuraColorSystem.charcoalCanvas)
            .frame(maxWidth: .infinity)
            .frame(height: style == .ambient ? 1080 : 500)
            .overlay {
                ProgressView()
                    .tint(.white.opacity(0.5))
            }
    }
}

// MARK: - Native UIKit Horizontal UICollectionView Hero Carousel (Genuine tvOS Slide Focus)

private struct AuraHeroCarouselControlView: UIViewRepresentable {
    let slideTitles: [String]
    let activeIndex: Int
    let slideSize: CGSize
    let allowsFocus: Bool
    let onSelectSlide: (Int) -> Void
    let onSlideFocused: (Int) -> Void
    let onHeroBlurred: () -> Void
    let onPlayPause: () -> Void
    let onMoveDownFallback: () -> Void
    let onContextMenuActions: () -> [AuraCardMenuAction]

    @MainActor
    final class HeroSlideButton: UIButton {
        var allowsFocus: Bool = true
        var slideIndex: Int = 0
        var onSelect: (() -> Void)?
        var onFocusChanged: ((Bool) -> Void)?
        var onPlayPause: (() -> Void)?
        var onMoveDownFallback: (() -> Void)?
        var onContextMenuActions: (() -> [AuraCardMenuAction])?
        private var pendingMoveDownFallback: DispatchWorkItem?

        override var canBecomeFocused: Bool {
            allowsFocus && !AuraNavigationMemory.shared.shouldYieldInitialFocus(tab: "Home", currentItemId: "home_hero")
        }

        override init(frame: CGRect) {
            super.init(frame: frame)
            backgroundColor = .clear
            accessibilityTraits = .button
            addTarget(self, action: #selector(handleSelect), for: .primaryActionTriggered)
            addInteraction(UIContextMenuInteraction(delegate: self))
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        @objc private func handleSelect() {
            onSelect?()
        }

        override func didUpdateFocus(
            in context: UIFocusUpdateContext,
            with coordinator: UIFocusAnimationCoordinator
        ) {
            super.didUpdateFocus(in: context, with: coordinator)
            if !isFocused {
                pendingMoveDownFallback?.cancel()
                pendingMoveDownFallback = nil
            }
            onFocusChanged?(isFocused)
        }

        override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            if presses.contains(where: { $0.type == .playPause }) {
                onPlayPause?()
                return
            }
            let pressedDown = presses.contains(where: { $0.type == .downArrow })
            let pressedLeftAtLeadingEdge = isFocused && slideIndex == 0 && presses.contains(where: { $0.type == .leftArrow })
            let startGeneration = pressedLeftAtLeadingEdge ? AuraNavigationMemory.shared.focusMoveGeneration : 0
            super.pressesBegan(presses, with: event)
            if pressedDown {
                pendingMoveDownFallback?.cancel()
                let workItem = DispatchWorkItem { [weak self] in
                    guard let self, self.isFocused, self.window != nil else { return }
                    self.pendingMoveDownFallback = nil
                    self.onMoveDownFallback?()
                }
                pendingMoveDownFallback = workItem
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: workItem)
            } else if pressedLeftAtLeadingEdge {
                DispatchQueue.main.async { [weak self] in
                    guard let self,
                          self.isFocused,
                          self.slideIndex == 0,
                          self.window != nil,
                          AuraNavigationMemory.shared.focusMoveGeneration == startGeneration else {
                        return
                    }
                    AuraNavigationMemory.shared.requestOpenSidebar()
                }
            }
        }

        override func contextMenuInteraction(
            _ interaction: UIContextMenuInteraction,
            configurationForMenuAtLocation location: CGPoint
        ) -> UIContextMenuConfiguration? {
            guard let actions = onContextMenuActions?(), !actions.isEmpty else { return nil }
            return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { _ in
                let uiActions = actions.map { action in
                    UIAction(
                        title: action.title,
                        image: UIImage(systemName: action.systemImage),
                        attributes: action.isDestructive ? .destructive : []
                    ) { _ in
                        action.handler()
                    }
                }
                return UIMenu(title: "", children: uiActions)
            }
        }
    }

    @MainActor
    final class HeroSlideCell: UICollectionViewCell {
        static let reuseId = "AuraHeroSlideCell"
        let slideButton = HeroSlideButton(frame: .zero)

        override var preferredFocusEnvironments: [UIFocusEnvironment] {
            slideButton.allowsFocus ? [slideButton] : []
        }

        override init(frame: CGRect) {
            super.init(frame: frame)
            backgroundColor = .clear
            contentView.backgroundColor = .clear
            isAccessibilityElement = false
            slideButton.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(slideButton)
            NSLayoutConstraint.activate([
                slideButton.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
                slideButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
                slideButton.topAnchor.constraint(equalTo: contentView.topAnchor),
                slideButton.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)
            ])
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }
    }

    @MainActor
    final class Coordinator: NSObject, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
        var slideTitles: [String] = []
        var activeIndex: Int = 0
        var slideSize: CGSize = CGSize(width: 1920, height: 1080)
        var allowsFocus: Bool = true
        var onSelectSlide: (Int) -> Void = { _ in }
        var onSlideFocused: (Int) -> Void = { _ in }
        var onHeroBlurred: () -> Void = {}
        var onPlayPause: () -> Void = {}
        var onMoveDownFallback: () -> Void = {}
        var onContextMenuActions: () -> [AuraCardMenuAction] = { [] }
        var focusedSlideIndex: Int? = nil

        func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
            max(slideTitles.count, 1)
        }

        func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
            guard let cell = collectionView.dequeueReusableCell(
                withReuseIdentifier: HeroSlideCell.reuseId,
                for: indexPath
            ) as? HeroSlideCell else {
                return UICollectionViewCell()
            }
            configure(cell: cell, at: indexPath.item, in: collectionView)
            return cell
        }

        func configure(cell: HeroSlideCell, at index: Int, in collectionView: UICollectionView) {
            let title = slideTitles.indices.contains(index) ? slideTitles[index] : "Featured"
            let isActive = (index == activeIndex)
            let btn = cell.slideButton
            btn.allowsFocus = allowsFocus
            btn.slideIndex = index
            btn.isAccessibilityElement = isActive
            btn.accessibilityIdentifier = isActive ? "home-ambient-hero" : "home-ambient-hero-slide-\(index)"
            btn.accessibilityLabel = title
            btn.accessibilityHint = "Opens featured title details"
            btn.onSelect = { [weak self] in
                self?.onSelectSlide(index)
            }
            btn.onPlayPause = { [weak self] in
                self?.onPlayPause()
            }
            btn.onMoveDownFallback = { [weak self] in
                self?.onMoveDownFallback()
            }
            btn.onContextMenuActions = { [weak self] in
                self?.onContextMenuActions() ?? []
            }
            btn.onFocusChanged = { [weak self, weak collectionView] focused in
                guard let self else { return }
                if focused {
                    self.focusedSlideIndex = index
                    self.activeIndex = index
                    if let cv = collectionView {
                        for visible in cv.visibleCells {
                            if let slideCell = visible as? HeroSlideCell, let ip = cv.indexPath(for: slideCell) {
                                let cellActive = (ip.item == index)
                                slideCell.slideButton.isAccessibilityElement = cellActive
                                slideCell.slideButton.accessibilityIdentifier = cellActive
                                    ? "home-ambient-hero"
                                    : "home-ambient-hero-slide-\(ip.item)"
                            }
                        }
                    }
                    self.onSlideFocused(index)
                } else if self.focusedSlideIndex == index {
                    self.focusedSlideIndex = nil
                    DispatchQueue.main.async { [weak self] in
                        if self?.focusedSlideIndex == nil {
                            self?.onHeroBlurred()
                        }
                    }
                }
            }
        }

        func collectionView(_ collectionView: UICollectionView, canFocusItemAt indexPath: IndexPath) -> Bool {
            false
        }

        func indexPathForPreferredFocusedView(in collectionView: UICollectionView) -> IndexPath? {
            guard allowsFocus else { return nil }
            let clamped = min(max(activeIndex, 0), max(slideTitles.count - 1, 0))
            return IndexPath(item: clamped, section: 0)
        }

        func collectionView(
            _ collectionView: UICollectionView,
            layout collectionViewLayout: UICollectionViewLayout,
            sizeForItemAt indexPath: IndexPath
        ) -> CGSize {
            slideSize
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> UICollectionView {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.minimumLineSpacing = 0
        layout.minimumInteritemSpacing = 0
        layout.sectionInset = .zero
        layout.sectionInsetReference = .fromContentInset
        layout.itemSize = slideSize
        let cv = UICollectionView(frame: CGRect(origin: .zero, size: slideSize), collectionViewLayout: layout)
        cv.backgroundColor = .clear
        cv.showsHorizontalScrollIndicator = false
        cv.showsVerticalScrollIndicator = false
        cv.contentInsetAdjustmentBehavior = .never
        cv.insetsLayoutMarginsFromSafeArea = false
        cv.layoutMargins = .zero
        cv.remembersLastFocusedIndexPath = true
        cv.isUserInteractionEnabled = allowsFocus
        cv.register(HeroSlideCell.self, forCellWithReuseIdentifier: HeroSlideCell.reuseId)
        cv.dataSource = context.coordinator
        cv.delegate = context.coordinator
        return cv
    }

    func updateUIView(_ collectionView: UICollectionView, context: Context) {
        let coord = context.coordinator
        let wasAllowed = coord.allowsFocus
        let countChanged = coord.slideTitles.count != slideTitles.count
        let sizeChanged = coord.slideSize != slideSize
        let indexChanged = coord.activeIndex != activeIndex
        coord.slideTitles = slideTitles
        coord.activeIndex = activeIndex
        coord.slideSize = slideSize
        coord.allowsFocus = allowsFocus
        coord.onSelectSlide = onSelectSlide
        coord.onSlideFocused = onSlideFocused
        coord.onHeroBlurred = onHeroBlurred
        coord.onPlayPause = onPlayPause
        coord.onMoveDownFallback = onMoveDownFallback
        coord.onContextMenuActions = onContextMenuActions
        collectionView.isUserInteractionEnabled = allowsFocus

        if sizeChanged, let flow = collectionView.collectionViewLayout as? UICollectionViewFlowLayout {
            flow.itemSize = slideSize
            flow.invalidateLayout()
        }
        if countChanged {
            collectionView.reloadData()
        } else {
            for visible in collectionView.visibleCells {
                if let slideCell = visible as? HeroSlideCell, let ip = collectionView.indexPath(for: slideCell) {
                    coord.configure(cell: slideCell, at: ip.item, in: collectionView)
                }
            }
        }
        if wasAllowed && !allowsFocus {
            collectionView.setNeedsFocusUpdate()
        }
        if indexChanged && activeIndex < max(slideTitles.count, 1) && coord.focusedSlideIndex != activeIndex {
            let ip = IndexPath(item: activeIndex, section: 0)
            collectionView.scrollToItem(at: ip, at: .centeredHorizontally, animated: false)
        }
    }
}
