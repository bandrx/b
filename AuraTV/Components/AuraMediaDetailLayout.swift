import SwiftUI
import AVKit
import UIKit

// MARK: - Detail Hero Stagger Reveal & Zoom Transition Helpers

private struct AuraDetailHeroRevealStageKey: EnvironmentKey {
    static let defaultValue: Int = 3
}

private struct AuraDetailArtworkHarmonyKey: EnvironmentKey {
    static let defaultValue: AuraArtworkColorHarmony = .midnightDefault
}

extension EnvironmentValues {
    var auraDetailHeroRevealStage: Int {
        get { self[AuraDetailHeroRevealStageKey.self] }
        set { self[AuraDetailHeroRevealStageKey.self] = newValue }
    }

    var auraDetailArtworkHarmony: AuraArtworkColorHarmony {
        get { self[AuraDetailArtworkHarmonyKey.self] }
        set { self[AuraDetailArtworkHarmonyKey.self] = newValue }
    }
}

extension View {
    @ViewBuilder
    func auraZoomNavigationTransition<ID: Hashable>(
        sourceID: ID,
        in namespace: Namespace.ID?,
        reduceMotion: Bool
    ) -> some View {
        if let namespace, !reduceMotion {
            self.navigationTransition(.zoom(sourceID: sourceID, in: namespace))
        } else {
            self
        }
    }
}

// MARK: - Shared Detail Focus Targets

enum AuraDetailFocusButton: Hashable {
    case play
    case watchlist
    case watched
    case more

    static var launchFocusArgument: String? {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let idx = args.firstIndex(of: "-detailFocus"), args.indices.contains(idx + 1) {
            return args[idx + 1].lowercased()
        }
        #endif
        return nil
    }

    static var initialButtonFromLaunchArguments: AuraDetailFocusButton? {
        #if DEBUG
        switch launchFocusArgument {
        case "watchlist": return .watchlist
        case "watched": return .watched
        case "artwork", "rewatch", "more": return .more
        case "season", "episode", "cast": return nil
        default: break
        }
        #endif
        return .play
    }
}

enum AuraDetailHeroLayoutStyle: Equatable, Sendable {
    /// Full-viewport 100% hero with bottom-left anchored identity + 4-button bar; shelves start below the fold.
    case fullViewportBottomAnchored
    /// Lower-third hero positioned above the horizontal season selector and peeking episode shelf.
    case lowerThirdWithPeekingShelf
}

// MARK: - Unified Movie & Series Detail Shell (Approved Golden References)

struct AuraMediaDetailShell<HeroContent: View, SectionsContent: View>: View {
    let title: String
    let mediaType: String
    let tmdbId: Int
    let logoPath: String?
    let yearText: String?
    let rating: Double?
    var ratingScale: AuraRatingScale = .ten
    let backdropPath: String?
    let posterPath: String?
    let ambientGlowColor: Color?
    let backgroundStyle: String
    let detailEntered: Bool
    let reduceMotion: Bool
    var heroLayoutStyle: AuraDetailHeroLayoutStyle = .fullViewportBottomAnchored
    @ViewBuilder var heroContent: () -> HeroContent
    @ViewBuilder var sectionsContent: () -> SectionsContent

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var themeCoordinator = AppThemeCoordinator.shared
    @State private var scrollBackdropProgress: CGFloat = 0
    @State private var resolvedBackdropState: AuraArtworkResolvedState?
    private let initialWarmBackdrop: UIImage?

    init(
        title: String,
        mediaType: String,
        tmdbId: Int,
        logoPath: String?,
        yearText: String?,
        rating: Double?,
        ratingScale: AuraRatingScale = .ten,
        backdropPath: String?,
        posterPath: String?,
        ambientGlowColor: Color?,
        backgroundStyle: String,
        detailEntered: Bool,
        reduceMotion: Bool,
        heroLayoutStyle: AuraDetailHeroLayoutStyle = .fullViewportBottomAnchored,
        @ViewBuilder heroContent: @escaping () -> HeroContent,
        @ViewBuilder sectionsContent: @escaping () -> SectionsContent
    ) {
        self.title = title
        self.mediaType = mediaType
        self.tmdbId = tmdbId
        self.logoPath = logoPath
        self.yearText = yearText
        self.rating = rating
        self.ratingScale = ratingScale
        self.backdropPath = backdropPath
        self.posterPath = posterPath
        self.ambientGlowColor = ambientGlowColor
        self.backgroundStyle = backgroundStyle
        self.detailEntered = detailEntered
        self.reduceMotion = reduceMotion
        self.heroLayoutStyle = heroLayoutStyle
        self.heroContent = heroContent
        self.sectionsContent = sectionsContent
        let warmArtwork = AuraImageCache.shared.warmestCachedUIImage(forPaths: [backdropPath, posterPath])
        self.initialWarmBackdrop = warmArtwork
    }

    private var backdropPresentationIdentity: String {
        "detail:\(mediaType.lowercased()):\(tmdbId):\(backdropPath ?? posterPath ?? "none")"
    }

    private var backdropCandidateURLs: [URL] {
        AuraArtworkURLBuilder.candidateURLs(
            paths: [backdropPath, posterPath],
            role: .detailBackdrop
        )
    }

    private var artworkHarmony: AuraArtworkColorHarmony {
        guard backgroundStyle != "OLED Black" else {
            return AuraArtworkColorHarmony.resolve(from: nil, reduceTransparency: true)
        }
        let source: Color? = {
            if let ambientGlowColor, ambientGlowColor != .clear {
                return ambientGlowColor
            }
            let coordinated = themeCoordinator.focusedGlowColor
            return coordinated == .clear ? nil : coordinated
        }()
        return AuraArtworkColorHarmony.resolve(from: source, reduceTransparency: reduceTransparency)
    }

    private var localizedScrimTint: Color {
        guard !reduceTransparency, backgroundStyle != "OLED Black" else { return .black }
        return artworkHarmony.ambientWash
    }

    var body: some View {
        GeometryReader { geometry in
            let isPeekingSeriesHero = heroLayoutStyle == .lowerThirdWithPeekingShelf
            let heroMinHeight = isPeekingSeriesHero ? (geometry.size.height * 0.805) : geometry.size.height
            // Exact grounded 771cb2c (#357) bottom inset (108pt) — keep title & Play bar low on the 1080pt hero,
            // and push below-the-fold shelves clear of the bottom edge via dedicated below-the-fold spacing.
            let heroBottomInset: CGFloat = isPeekingSeriesHero ? 10 : 108
            let sectionSpacing: CGFloat = isPeekingSeriesHero ? 20 : 44
            let belowFoldTopBuffer: CGFloat = isPeekingSeriesHero ? 0 : 88

            ZStack(alignment: .topLeading) {
                AuraColorSystem.charcoalCanvas.ignoresSafeArea()

                backdropLayer(geometry: geometry)

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: sectionSpacing) {
                        heroContent()
                            .environment(\.auraDetailHeroRevealStage, 3)
                            .padding(.bottom, heroBottomInset)
                            .frame(
                                maxWidth: geometry.size.width * 0.62,
                                minHeight: heroMinHeight,
                                alignment: .bottomLeading
                            )
                            .padding(.leading, AuraDesignMetrics.screenHorizontalInset)
                            .background(
                                AuraDetailHeroScrollPinView(
                                    heroHeight: heroMinHeight,
                                    isEnabled: !isPeekingSeriesHero
                                )
                                .frame(width: 1, height: 1)
                                .allowsHitTesting(false)
                            )
                            .focusSection()

                        VStack(alignment: .leading, spacing: sectionSpacing) {
                            sectionsContent()
                        }
                        .padding(.top, belowFoldTopBuffer)

                        Spacer().frame(height: 60)
                    }
                    .environment(\.auraDetailArtworkHarmony, artworkHarmony)
                }
                .scrollClipDisabled()
                .contentMargins(.all, 0, for: .scrollContent)
                .onScrollGeometryChange(for: CGFloat.self) { scrollGeo in
                    let offset = max(0, scrollGeo.contentOffset.y + scrollGeo.contentInsets.top)
                    // Scroll deadzone keeps the Hero 100% crisp (0 blur) at rest even across
                    // tvOS overscan/focus-margin settles; blur begins only when scrolling down.
                    let scrollDeadzone: CGFloat = 120.0
                    let effectiveOffset = max(0.0, offset - scrollDeadzone)
                    let rawBackdrop = min(max(effectiveOffset / 380.0, 0.0), 1.0)
                    return (rawBackdrop * 60.0).rounded() / 60.0
                } action: { _, progress in
                    scrollBackdropProgress = progress
                }
            }
        }
        .ignoresSafeArea()
        .overlay(alignment: .topLeading) {
            AuraUITestArtworkProbeView(
                identifier: "hero-artwork-probe-detail",
                state: resolvedBackdropState
            )
        }
    }

    @ViewBuilder
    private func backdropLayer(geometry: GeometryProxy) -> some View {
        let width = geometry.size.width
        let fullHeight = geometry.size.height
        let heroHeight = fullHeight
        let scroll = min(max(scrollBackdropProgress, 0), 1)
        let dynamicBlur: CGFloat = reduceMotion ? 0 : scroll * 28
        let scrimTint = localizedScrimTint

        ZStack(alignment: .top) {
            if let primaryURL = backdropCandidateURLs.first {
                AuraCachedImage(
                    url: primaryURL,
                    role: .detailBackdrop,
                    targetSize: CGSize(width: width, height: heroHeight),
                    keepPreviousWhileLoading: true,
                    crossfadeDuration: 0.15,
                    fallbackURLs: Array(backdropCandidateURLs.dropFirst()),
                    presentationIdentity: backdropPresentationIdentity,
                    initialProvisionalImage: initialWarmBackdrop,
                    onPresentationResolved: { state in
                        if resolvedBackdropState != state {
                            resolvedBackdropState = state
                        }
                    }
                ) { image in
                    image
                        .resizable()
                        .scaledToFill()
                        .frame(width: width, height: heroHeight, alignment: .top)
                        .clipped()
                } placeholder: {
                    Rectangle()
                        .fill(Color.auraSurface)
                        .frame(width: width, height: heroHeight)
                }
            } else {
                Rectangle()
                    .fill(Color.auraSurface)
                    .frame(width: width, height: heroHeight)
            }
        }
        .frame(width: width, height: fullHeight, alignment: .top)
        .blur(radius: dynamicBlur)
        .clipped()
        // Scroll-driven transition into a soft color-matched ambient canvas for lower shelves
        .overlay {
            ZStack {
                if backgroundStyle != "OLED Black" {
                    scrimTint.opacity(scroll * 0.42)
                }
                Color.black.opacity(scroll * 0.56)
            }
            .allowsHitTesting(false)
        }
        // Subtle top-edge gradient keeping top-left '< Movies' / '< TV Shows' crisp over bright skies
        .overlay(alignment: .top) {
            LinearGradient(
                stops: [
                    .init(color: Color.black.opacity(0.42), location: 0.0),
                    .init(color: .clear, location: 0.18)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .allowsHitTesting(false)
        }
        // Strengthened localized bottom-leading dark scrim behind Title, metadata, action bar & seasons
        .overlay(alignment: .bottomLeading) {
            RadialGradient(
                stops: [
                    .init(color: Color.black.opacity(0.86), location: 0.0),
                    .init(color: Color.black.opacity(0.64), location: 0.34),
                    .init(color: scrimTint.opacity(0.32), location: 0.54),
                    .init(color: .clear, location: 0.82)
                ],
                center: UnitPoint(x: 0.08, y: 0.90),
                startRadius: 30,
                endRadius: 940
            )
            .allowsHitTesting(false)
        }
        // Smooth multi-stop bottom dark gradient scrim keeping white labels & season tabs legible over bright backdrops
        .overlay(
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.0),
                    .init(color: .clear, location: 0.44),
                    .init(color: Color.black.opacity(0.34), location: 0.60),
                    .init(color: Color.black.opacity(0.66), location: 0.74),
                    .init(color: Color.black.opacity(0.86), location: 0.86),
                    .init(color: Color.black.opacity(0.95), location: 0.94),
                    .init(color: AuraColorSystem.charcoalCanvas, location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .allowsHitTesting(false)
        )
        .ignoresSafeArea()
    }
}

// MARK: - UIKit ScrollView Top-Pin Guard (Prevents tvOS Initial Hero Focus Auto-Scroll)

private struct AuraDetailHeroScrollPinView: UIViewRepresentable {
    let heroHeight: CGFloat
    let isEnabled: Bool

    func makeUIView(context: Context) -> PinProbeView {
        let view = PinProbeView()
        view.heroHeight = heroHeight
        view.isPinEnabled = isEnabled
        return view
    }

    func updateUIView(_ uiView: PinProbeView, context: Context) {
        uiView.heroHeight = heroHeight
        uiView.isPinEnabled = isEnabled
        uiView.attachIfNeeded()
    }

    @MainActor
    final class PinProbeView: UIView {
        var heroHeight: CGFloat = 1080
        var isPinEnabled: Bool = true
        private weak var observedScrollView: UIScrollView?
        private var offsetObservation: NSKeyValueObservation?
        private var isAdjustingOffset: Bool = false
        private var hasScrolledBelowHero: Bool = false

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            backgroundColor = .clear
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil {
                attachIfNeeded()
            } else {
                detachObserver()
            }
        }

        override func willMove(toWindow newWindow: UIWindow?) {
            super.willMove(toWindow: newWindow)
            if newWindow == nil {
                detachObserver()
            }
        }

        func attachIfNeeded() {
            guard isPinEnabled else {
                detachObserver()
                return
            }
            guard observedScrollView == nil else {
                if let sv = observedScrollView {
                    enforceTopPinIfHeroFocused(in: sv)
                }
                return
            }
            var ancestor = superview
            while let current = ancestor {
                if let scrollView = current as? UIScrollView {
                    observedScrollView = scrollView
                    scrollView.contentInsetAdjustmentBehavior = .never
                    if scrollView.contentOffset.y != 0 && !hasScrolledBelowHero {
                        isAdjustingOffset = true
                        scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: 0), animated: false)
                        isAdjustingOffset = false
                    }
                    offsetObservation = scrollView.observe(\.contentOffset, options: [.new]) { [weak self] sv, _ in
                        MainActor.assumeIsolated {
                            self?.enforceTopPinIfHeroFocused(in: sv)
                        }
                    }
                    break
                }
                ancestor = current.superview
            }
        }

        private func detachObserver() {
            offsetObservation?.invalidate()
            offsetObservation = nil
            observedScrollView = nil
        }

        private func isFocusInsideHero(in scrollView: UIScrollView) -> Bool {
            guard let focusedItem = UIFocusSystem.focusSystem(for: scrollView)?.focusedItem else {
                return true
            }
            guard let focusedView = focusedItem as? UIView, focusedView.isDescendant(of: scrollView) else {
                return !hasScrolledBelowHero
            }
            let rectInScroll = focusedView.convert(focusedView.bounds, to: scrollView)
            return rectInScroll.maxY <= heroHeight + 4
        }

        private func enforceTopPinIfHeroFocused(in scrollView: UIScrollView) {
            guard isPinEnabled, !isAdjustingOffset else { return }
            let y = scrollView.contentOffset.y

            if y <= 1.0 {
                hasScrolledBelowHero = false
                return
            }

            let heroFocused = isFocusInsideHero(in: scrollView)
            if !heroFocused {
                if y > 160 {
                    hasScrolledBelowHero = true
                }
                return
            }

            // Focus is on the Hero (or settling on entry): cancel tvOS's automatic ~60-80pt focus-margin
            // scroll so Detail lands strictly at contentOffset.y = 0 with full-bleed 1080pt Hero artwork.
            if !hasScrolledBelowHero || y <= 160 {
                isAdjustingOffset = true
                scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: 0), animated: false)
                isAdjustingOffset = false
                hasScrolledBelowHero = false
            }
        }
    }
}

// MARK: - Unified Hero Identity Column (ClearLogo & Single-Line Metadata Only — Zero Synopsis in Hero)

struct AuraDetailHeroIdentityBlock: View {
    let title: String?
    let tmdbMediaType: String // "movie" or "tv"
    let tmdbId: Int
    let logoPath: String?
    let metadataItems: [String]
    let fallbackYear: String?
    let addonMetaSourceName: String?
    let preferredRating: Double?
    var preferredRatingScale: AuraRatingScale = .ten

    @Environment(\.auraDetailHeroRevealStage) private var revealStage
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var logoVisible: Bool { reduceMotion || revealStage >= 1 }
    private var metadataVisible: Bool { reduceMotion || revealStage >= 2 }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Group {
                if let title, !title.isEmpty {
                    TitleLogoView(
                        title: title,
                        mediaType: tmdbMediaType,
                        tmdbId: tmdbId,
                        preloadedLogoPath: logoPath,
                        maxWidth: 540,
                        maxHeight: 120,
                        fallbackFontSize: 54,
                        alignment: .leading
                    )
                } else {
                    ProgressView()
                        .tint(.white)
                }
            }
            .opacity(logoVisible ? 1.0 : 0.0)
            .offset(y: logoVisible ? 0 : 12)

            let primarySummary: String? = {
                if !metadataItems.isEmpty {
                    return metadataItems.joined(separator: " · ")
                }
                if let fallbackYear, !fallbackYear.isEmpty {
                    return fallbackYear
                }
                return nil
            }()

            if primarySummary != nil || (preferredRating ?? 0) > 0 {
                AuraMediaMetadataLineView(
                    year: primarySummary,
                    rating: preferredRating,
                    ratingScale: preferredRatingScale,
                    genre: nil,
                    placement: .trailing,
                    font: .caption2,
                    starSize: 18,
                    foregroundColor: Color.white.opacity(0.88),
                    starColor: AuraColorSystem.metadataGray,
                    ratingColor: Color.white.opacity(0.92)
                )
                .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("detail-metadata-line")
                .accessibilityLabel(
                    AuraMediaMetadataLineView.accessibleText(
                        year: primarySummary,
                        rating: preferredRating,
                        ratingScale: preferredRatingScale,
                        genre: nil,
                        placement: .trailing
                    )
                )
                .opacity(metadataVisible ? 1.0 : 0.0)
                .offset(y: metadataVisible ? 0 : 10)
            }
        }
    }
}

// MARK: - Below-the-Fold About / Synopsis Section (Keeps Hero Clean While Preserving Synopsis Below Fold)

struct AuraDetailSynopsisSection: View {
    let overview: String?

    @ScaledMetric(relativeTo: .title3) private var headerFontSize: CGFloat = 26
    @ScaledMetric(relativeTo: .body) private var overviewFontSize: CGFloat = 21

    var body: some View {
        if let overview, !overview.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("About")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)

                Text(overview)
                    .font(.caption2)
                    .foregroundStyle(Color.white.opacity(0.80))
                    .lineSpacing(5)
                    .frame(maxWidth: 960, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, AuraDesignMetrics.screenHorizontalInset)
            .accessibilityIdentifier("detail-about-section")
        }
    }
}

// MARK: - Unified 4-Button Detail Action Bar (Play Capsule + Watchlist '+' + Watched '✓' + More '⋯')

struct AuraDetailActionBar<ExtraMenuContent: View>: View {
    let playAccessibilityLabel: String
    let resumeLabel: String?
    let resumeProgress: Double?
    let showRewatch: Bool
    let isWatched: Bool
    let isInWatchlist: Bool
    let focusedButton: FocusState<AuraDetailFocusButton?>.Binding
    let onPlay: (Bool) -> Void
    let onRewatch: () -> Void
    let onToggleWatched: () -> Void
    let onOpenArtwork: () -> Void
    let onToggleWatchlist: () -> Void
    let onWatchTrailer: () -> Void
    let onFocusRecorded: (AuraDetailFocusButton) -> Void
    @ViewBuilder var extraMenuContent: () -> ExtraMenuContent

    @Environment(\.auraDetailHeroRevealStage) private var revealStage
    @Environment(\.auraDetailArtworkHarmony) private var artworkHarmony
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var actionsVisible: Bool { reduceMotion || revealStage >= 3 }

    var body: some View {
        let isResuming = (resumeProgress ?? 0) > 0 && (resumeProgress ?? 0) < 0.90
        let buttonTitle = isResuming ? (resumeLabel ?? playAccessibilityLabel) : playAccessibilityLabel

        // Solid, opaque dark buttons dynamically tinted from the bottom region of the active poster/backdrop.
        // Stay dark on focus (zero glass wash, zero white focus flip).
        let bottomPosterTone = artworkHarmony.cardTint

        HStack(spacing: AuraDesignMetrics.detailActionSpacing) {
            AuraNativePlayCapsuleButton(
                title: buttonTitle,
                progress: isResuming ? resumeProgress : nil,
                iconOnly: !isResuming,
                prominentHeroSize: true,
                opaqueDarkTint: bottomPosterTone,
                isFocusedExternally: focusedButton.wrappedValue == .play,
                onLongPress: {
                    onFocusRecorded(.play)
                    onPlay(true)
                }
            ) {
                onFocusRecorded(.play)
                onPlay(false)
            }
            .focused(focusedButton, equals: .play)
            .accessibilityIdentifier("detail-play-button")

            AuraNativeCircleButton(
                systemImage: isInWatchlist ? "bookmark.fill" : AuraSymbols.add,
                accessibilityTitle: isInWatchlist ? "Remove from Watchlist" : "Add to Watchlist",
                isSelected: isInWatchlist,
                prominentHeroSize: true,
                opaqueDarkTint: bottomPosterTone,
                isFocusedExternally: focusedButton.wrappedValue == .watchlist
            ) {
                onFocusRecorded(.watchlist)
                onToggleWatchlist()
            }
            .focused(focusedButton, equals: .watchlist)
            .accessibilityIdentifier("detail-watchlist-button")

            AuraNativeCircleButton(
                systemImage: isWatched ? AuraSymbols.watchedFill : AuraSymbols.checkmark,
                accessibilityTitle: isWatched ? "Marked as Watched" : "Mark as Watched",
                isSelected: isWatched,
                prominentHeroSize: true,
                opaqueDarkTint: bottomPosterTone,
                isFocusedExternally: focusedButton.wrappedValue == .watched
            ) {
                onFocusRecorded(.watched)
                onToggleWatched()
            }
            .focused(focusedButton, equals: .watched)
            .accessibilityIdentifier("detail-watched-button")

            AuraNativeMoreMenu(
                prominentHeroSize: true,
                opaqueDarkTint: bottomPosterTone,
                isFocusedExternally: focusedButton.wrappedValue == .more
            ) {
                Button {
                    onFocusRecorded(.more)
                    onPlay(true)
                } label: {
                    Label("Choose Stream Source...", systemImage: "list.bullet.rectangle")
                }

                if showRewatch {
                    Button {
                        onFocusRecorded(.more)
                        onRewatch()
                    } label: {
                        Label("Rewatch", systemImage: AuraSymbols.rewatch)
                    }
                }

                Button {
                    onFocusRecorded(.more)
                    onOpenArtwork()
                } label: {
                    Label("Change Artwork...", systemImage: AuraSymbols.artwork)
                }

                Button {
                    onFocusRecorded(.more)
                    onWatchTrailer()
                } label: {
                    Label("Watch Trailer", systemImage: AuraSymbols.trailer)
                }

                extraMenuContent()
            }
            .focused(focusedButton, equals: .more)
            .accessibilityIdentifier("detail-more-menu")
        }
        .padding(.vertical, AuraDesignMetrics.detailActionFocusClearancePadding)
        .scrollClipDisabled()
        // Keep action bar at full opacity from frame 0 so tvOS UIFocusSystem always allows
        // initial .defaultFocus on detail-play-button during the staggered hero reveal.
        .offset(y: actionsVisible ? 0 : 8)
    }
}

// MARK: - Horizontal Season Selector (Approved Clean Pills: White Capsule Focused, Plain Text Unfocused)

enum AuraSeasonDisplayOrdering {
    /// Places numbered seasons (Season 1, 2, 3...) first in ascending order, preserving Specials (0) at the end.
    static func orderedSeasons(from seasons: [TMDBSeason]) -> [TMDBSeason] {
        seasons.sorted { lhs, rhs in
            if lhs.seasonNumber == 0 && rhs.seasonNumber != 0 { return false }
            if rhs.seasonNumber == 0 && lhs.seasonNumber != 0 { return true }
            return lhs.seasonNumber < rhs.seasonNumber
        }
    }

    static func label(for season: TMDBSeason) -> String {
        let trimmed = season.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return trimmed
        }
        return season.seasonNumber == 0 ? "Specials" : "Season \(season.seasonNumber)"
    }
}

struct AuraHorizontalSeasonSelector: View {
    let seasons: [TMDBSeason]
    let selectedSeasonNumber: Int
    var showSpoilerToggle: Bool = false
    var showAllSpoilers: Bool = false
    var focusedSeasonNumber: FocusState<Int?>.Binding
    var isSpoilerToggleFocused: FocusState<Bool>.Binding
    let onSelectSeason: (Int) -> Void
    var onToggleSpoilers: (() -> Void)? = nil

    @Namespace private var seasonFocusNamespace

    @ViewBuilder
    private var seasonScrollBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            ScrollViewReader { proxy in
                // ControlLab A5-3 verbatim: Compact Intrinsic .buttonStyle(.plain) + .capsule (spacing: 22, zero minWidth)
                HStack(spacing: AuraDesignMetrics.detailSeasonSpacing) {
                    ForEach(seasons) { season in
                        AuraSeasonTabButton(
                            title: AuraSeasonDisplayOrdering.label(for: season),
                            seasonNumber: season.seasonNumber,
                            isSelected: season.seasonNumber == selectedSeasonNumber,
                            focusedSeasonNumber: focusedSeasonNumber
                        ) {
                            onSelectSeason(season.seasonNumber)
                        }
                        .id(season.seasonNumber)
                        .prefersDefaultFocus(season.seasonNumber == selectedSeasonNumber, in: seasonFocusNamespace)
                    }
                }
                .padding(.horizontal, AuraDesignMetrics.screenHorizontalInset)
                .padding(.vertical, 10)
                .onChange(of: focusedSeasonNumber.wrappedValue) { oldValue, newValue in
                    // When entering the compact season bar from above/below (e.g. a wide Resume pill),
                    // route initial focus to the currently selected season rather than an adjacent tab.
                    if oldValue == nil,
                       let entered = newValue,
                       entered != selectedSeasonNumber,
                       seasons.contains(where: { $0.seasonNumber == selectedSeasonNumber }) {
                        focusedSeasonNumber.wrappedValue = selectedSeasonNumber
                        return
                    }
                    guard let newValue else { return }
                    withAnimation(.easeInOut(duration: 0.18)) {
                        proxy.scrollTo(newValue, anchor: .center)
                    }
                    // Apple TV Silo behavior: auto-switch episodes immediately when moving focus horizontally across seasons.
                    if oldValue != nil, newValue != selectedSeasonNumber {
                        onSelectSeason(newValue)
                    }
                }
            }
        }
        .scrollClipDisabled()
        .focusScope(seasonFocusNamespace)
        .focusSection()
    }

    var body: some View {
        if showSpoilerToggle, let onToggleSpoilers {
            HStack(alignment: .center, spacing: 18) {
                seasonScrollBar
                    .frame(maxWidth: .infinity)

                AuraNativeCapsuleButton(
                    title: showAllSpoilers ? "Hide Spoilers" : "Reveal Spoilers",
                    systemImage: showAllSpoilers ? "eye.fill" : "eye.slash.fill",
                    isSelected: showAllSpoilers,
                    action: onToggleSpoilers
                )
                .controlSize(.small)
                .focused(isSpoilerToggleFocused)
                .padding(.trailing, AuraDesignMetrics.screenHorizontalInset)
                .accessibilityIdentifier("series-spoiler-toggle")
                .accessibilityHint("Toggles visibility of unwatched episode artwork and descriptions")
            }
        } else {
            seasonScrollBar
        }
    }
}

/// Apple TV `Silo` + ControlLab `A5-3` Season Selector tab:
/// - Compact intrinsic capsule (`padding(.horizontal, 20).padding(.vertical, 9)`, `spacing: 22`, zero `minWidth`, ~`116×40pt`).
/// - ZERO underline under any season.
/// - Focused: sleek solid white capsule (`#FFFFFF`) with crisp `#111318` dark ink and subtle `1.04` lift (platter-free, no bloated balloon).
/// - Unfocused active season (when focus moves to episodes): crisp pure white bold text, no pill box, no underline.
/// - Unfocused other seasons: clean muted gray text (`Color.white.opacity(0.65)`), no pill box, no underline.
private struct AuraSeasonTabButton: View {
    let title: String
    let seasonNumber: Int
    let isSelected: Bool
    var focusedSeasonNumber: FocusState<Int?>.Binding
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isExplicitlyFocused: Bool {
        focusedSeasonNumber.wrappedValue == seasonNumber
    }

    var body: some View {
        let capsuleShape = Capsule(style: .continuous)

        AuraFocusableButton(action: action) { isButtonFocused in
            let isFocused = isExplicitlyFocused || isButtonFocused

            Text(title)
                .font(.system(size: 19, weight: (isFocused || isSelected) ? .bold : .medium))
                .foregroundStyle(
                    isFocused
                        ? AuraColorSystem.focusedDarkInk
                        : (isSelected ? Color.white : Color.white.opacity(0.65))
                )
                .lineLimit(1)
                .padding(.horizontal, 20)
                .padding(.vertical, 9)
                .background {
                    if isFocused {
                        capsuleShape.fill(Color.white)
                    } else {
                        // Preserves identical intrinsic frame bounds across focused/unfocused tabs with zero pill box.
                        capsuleShape.fill(Color.white.opacity(0.001))
                    }
                }
                .contentShape(capsuleShape)
                .scaleEffect(isFocused && !reduceMotion ? 1.04 : 1.0)
                .shadow(
                    color: isFocused ? Color.black.opacity(0.45) : .clear,
                    radius: isFocused ? 12 : 0,
                    x: 0,
                    y: isFocused ? 5 : 0
                )
                .animation(reduceMotion ? nil : AuraMotion.snappyFocusSpring, value: isFocused)
        }
        .focused(focusedSeasonNumber, equals: seasonNumber)
        .accessibilityIdentifier("series-season-pill-\(seasonNumber)")
        .accessibilityLabel(title)
        .accessibilityValue(isSelected ? "Selected" : "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityHint("Selects \(title)")
    }
}

// MARK: - Shared Horizontal Detail Shelf Recommendation Card (Native UIKit 3D Parallax + focusedFrameGuide)

struct AuraDetailShelfRecommendationCard<Destination: View>: View {
    let title: String
    let year: String?
    let rating: Double?
    var ratingScale: AuraRatingScale = .ten
    let genre: String?
    let fallbackSubtitle: String
    let backdropPath: String?
    let posterPath: String?
    var badgeText: String? = nil
    var cardSize: CGSize = AuraDesignMetrics.detailShelfCardSize
    var artworkRole: AuraArtworkRole = .shelfCard
    var isCurrentTitle: Bool = false
    var accessibilityId: String? = nil
    var zoomSourceID: String? = nil
    @ViewBuilder var destination: () -> Destination

    @Environment(\.auraZoomNamespace) private var envZoomNamespace
    @State private var navigateToDestination: Bool = false

    private var candidateURLs: [URL] {
        AuraArtworkURLBuilder.candidateURLs(
            paths: [backdropPath, posterPath],
            role: artworkRole
        )
    }

    private var accessibleSubtitle: String {
        AuraMediaMetadataLineView.accessibleText(
            year: year,
            rating: rating,
            ratingScale: ratingScale,
            genre: genre,
            fallbackText: fallbackSubtitle,
            placement: .afterYear
        )
    }

    var body: some View {
        let cardItem = AuraParallaxCardItem(
            id: accessibilityId ?? "rec_\(title)",
            accessibilityId: accessibilityId ?? "",
            accessibilityLabel: "\(title), \(accessibleSubtitle)",
            accessibilityHint: isCurrentTitle ? "Current title" : "Opens details",
            candidateURLs: candidateURLs,
            role: artworkRole,
            cropAlignment: .top,
            placeholderIcon: "film",
            title: title,
            subtitle: accessibleSubtitle,
            overlaySpec: AuraParallaxCardOverlaySpec(
                topLeadingBadge: badgeText
            )
        )

        AuraUnifiedMediaCardView(
            item: cardItem,
            cardSize: cardSize,
            cornerRadius: AuraDesignMetrics.cardCornerRadius,
            onSelect: {
                if !isCurrentTitle {
                    navigateToDestination = true
                }
            }
        )
        .auraMatchedZoomSource(id: zoomSourceID ?? "", in: zoomSourceID != nil ? envZoomNamespace : nil)
        .navigationDestination(isPresented: $navigateToDestination) {
            destination()
        }
    }
}

// MARK: - Native Full-Screen Trailer Sheet

struct AuraPlayableTrailer: Identifiable, Hashable {
    let id = UUID()
    let title: String
    let streamURL: URL
}

struct AuraTrailerModalView: View {
    let trailer: AuraPlayableTrailer
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let player {
                VideoPlayer(player: player)
                    .ignoresSafeArea()
            } else {
                ProgressView()
                    .tint(.white)
            }
        }
        .onAppear {
            let avPlayer = AVPlayer(url: trailer.streamURL)
            player = avPlayer
            avPlayer.play()
        }
        .onDisappear {
            player?.pause()
            player = nil
        }
        .onExitCommand {
            dismiss()
        }
    }
}
