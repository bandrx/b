import SwiftUI

// MARK: - Continue Watching Row (Native UICollectionView Shelf + UIKit 3D Parallax Cards)

struct ContinueWatchingRow: View {
    let items: [WatchHistory]
    var posterOverrides: [String: String] = [:]
    var backdropOverrides: [String: String] = [:]
    var logoOverrides: [String: String] = [:]
    var includeLogos: Bool = true
    var newEpisodeSeriesIds: Set<Int> = []
    var autoPlayTrailersOnFocus: Bool = false
    var zoomNamespace: Namespace.ID? = nil
    var focusedItem: FocusState<String?>.Binding
    var requestedCardId: String? = nil
    var focusRequestTick: Int = 0
    var isIsolatingFocusForRestore: Bool = false
    var onCardFocused: ((String) -> Void)? = nil
    var onPlayItem: ((WatchHistory, Bool) -> Void)? = nil
    var onRemoveItem: ((WatchHistory) -> Void)? = nil
    var onMarkWatched: ((WatchHistory) -> Void)? = nil

    @Environment(\.auraZoomNamespace) private var envZoomNamespace
    @State private var selectedItem: ContinueWatchingCardSnapshot? = nil
    @State private var navMemory = AuraNavigationMemory.shared
    @ScaledMetric(relativeTo: .title3) private var headerFontSize: CGFloat = 25

    var body: some View {
        let cardSize = AuraDesignMetrics.continueWatchingCardSize
        if !items.isEmpty {
            let snapshots = items.map(ContinueWatchingCardSnapshot.init)
            let historyById = Dictionary(
                items.map { ("cw_\($0.mediaType)_\($0.tmdbId)", $0) },
                uniquingKeysWith: { first, _ in first }
            )
            let snapshotById = Dictionary(
                snapshots.map { ("cw_\($0.mediaType)_\($0.tmdbId)", $0) },
                uniquingKeysWith: { first, _ in first }
            )
            let cardItems: [AuraParallaxCardItem] = snapshots.map { snap in
                let key = CustomArtwork.makeKey(tmdbId: snap.tmdbId, mediaType: snap.mediaType)
                let hasNewEp = snap.mediaType == "series" && newEpisodeSeriesIds.contains(snap.tmdbId)
                // STRICT Artwork Rule: Main series/movie 16:9 landscape backdrop ONLY — NEVER episode stills.
                let candidateURLs = AuraArtworkURLBuilder.candidateURLs(
                    paths: [
                        backdropOverrides[key],
                        snap.backdropPath,
                        posterOverrides[key],
                        snap.posterPath
                    ],
                    role: .shelfCard
                )
                // Series: compact "S1 E2" ONLY (no episode title, no remaining time, no "Next episode").
                // Movies: title only (nil subtitle).
                let seriesEpisodeSubtitle: String? = {
                    guard snap.mediaType == "series",
                          let s = snap.seasonNumber,
                          let e = snap.episodeNumber else {
                        return nil
                    }
                    return "S\(s) E\(e)"
                }()
                let accessibleLabel = seriesEpisodeSubtitle.map { "\(snap.title), \($0)" } ?? snap.title
                return AuraParallaxCardItem(
                    id: "cw_\(snap.mediaType)_\(snap.tmdbId)",
                    accessibilityId: "card-cw-\(snap.mediaType)-\(snap.tmdbId)",
                    accessibilityLabel: accessibleLabel,
                    accessibilityValue: nil,
                    accessibilityHint: "Opens details or resumes playback",
                    candidateURLs: candidateURLs,
                    role: .shelfCard,
                    cropAlignment: .top,
                    placeholderIcon: snap.mediaType == "series" ? "tv" : "film",
                    title: snap.title,
                    subtitle: seriesEpisodeSubtitle,
                    logoPath: includeLogos ? logoOverrides[key] : nil,
                    logoMediaType: includeLogos ? snap.mediaType : nil,
                    logoTmdbId: includeLogos ? snap.tmdbId : nil,
                    showCaptionOnlyWhenFocused: false,
                    overlaySpec: AuraParallaxCardOverlaySpec(
                        insetBottomScrimTitle: nil,
                        progress: nil,
                        topLeadingBadge: hasNewEp ? "New Episode" : nil,
                        isWatched: false,
                        showPlayIconOnFocus: false,
                        spoilerBlurActive: false
                    )
                )
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Continue Watching")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, AuraDesignMetrics.screenHorizontalInset)

                let effectiveTick = focusRequestTick &+ navMemory.restoreTick(for: "Home")
                let targetCWId = requestedCWFocusId(in: cardItems)

                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: AuraDesignMetrics.homeShelfCardSpacing) {
                        ForEach(cardItems) { cardItem in
                            let isTarget = (targetCWId == cardItem.id)
                            AuraUnifiedMediaCardView(
                                item: cardItem,
                                cardSize: cardSize,
                                cornerRadius: AuraDesignMetrics.cardCornerRadius,
                                allowsFocus: !isIsolatingFocusForRestore || isTarget,
                                requestFocusTick: effectiveTick,
                                shouldFocus: isIsolatingFocusForRestore && isTarget,
                                onSelect: {
                                    if let snap = snapshotById[cardItem.id] {
                                        selectedItem = snap
                                    }
                                },
                                onFocusChanged: { focused in
                                    if focused {
                                        onCardFocused?(cardItem.id)
                                        AuraNavigationMemory.shared.recordFocus(tab: "Home", itemId: cardItem.id, scrollId: "home_row_cw")
                                        if let snap = snapshotById[cardItem.id] {
                                            let key = CustomArtwork.makeKey(tmdbId: snap.tmdbId, mediaType: snap.mediaType)
                                            AppThemeCoordinator.shared.onHomeCardFocused(
                                                mediaType: snap.mediaType,
                                                tmdbId: snap.tmdbId,
                                                title: snap.title,
                                                overview: nil,
                                                posterPath: snap.posterPath,
                                                backdropPath: backdropOverrides[key] ?? snap.backdropPath,
                                                releaseYear: nil,
                                                voteAverage: nil,
                                                autoPlayTrailers: autoPlayTrailersOnFocus
                                            )
                                        }
                                    } else if autoPlayTrailersOnFocus, let snap = snapshotById[cardItem.id] {
                                        AppThemeCoordinator.shared.onHomeCardBlurred(mediaType: snap.mediaType, tmdbId: snap.tmdbId)
                                    }
                                },
                                onContextMenuActions: {
                                    guard let history = historyById[cardItem.id] else { return [] }
                                    var actions: [AuraCardMenuAction] = []
                                    if let onPlayItem {
                                        actions.append(AuraCardMenuAction(title: "Play Best Stream", systemImage: "play.fill") {
                                            onPlayItem(history, false)
                                        })
                                        actions.append(AuraCardMenuAction(title: "Choose Stream Source...", systemImage: "list.bullet.rectangle") {
                                            onPlayItem(history, true)
                                        })
                                    }
                                    if let onMarkWatched {
                                        actions.append(AuraCardMenuAction(title: "Mark as Watched", systemImage: "checkmark.circle") {
                                            onMarkWatched(history)
                                        })
                                    }
                                    if let onRemoveItem {
                                        actions.append(AuraCardMenuAction(
                                            title: "Remove from Continue Watching",
                                            systemImage: "trash",
                                            isDestructive: true
                                        ) {
                                            onRemoveItem(history)
                                        })
                                    }
                                    actions.append(AuraCardMenuAction(title: "Refresh Library", systemImage: "arrow.clockwise") {
                                        AuraLibraryRefreshCoordinator.shared.requestRefresh()
                                    })
                                    return actions
                                }
                            )
                            .focused(focusedItem, equals: cardItem.id)
                            .id(cardItem.id)
                        }
                    }
                    .padding(.horizontal, AuraDesignMetrics.screenHorizontalInset)
                    .padding(.top, 20)
                    .padding(.bottom, 24)
                }
                .scrollClipDisabled()
                .onChange(of: cardItems.map(\.id)) { _, validIds in
                    if AuraNavigationMemory.shared.reconcileFocusedItem(tab: "Home", prefix: "cw_", validIds: validIds) {
                        AuraNavigationMemory.shared.requestRestoreFocus(for: "Home")
                    }
                }
            }
            .navigationDestination(item: $selectedItem) { snap in
                let key = CustomArtwork.makeKey(tmdbId: snap.tmdbId, mediaType: snap.mediaType)
                let fallbackBackdrop = backdropOverrides[key] ?? snap.backdropPath
                let initialLogo = logoOverrides[key]
                if snap.mediaType == "series" {
                    SeriesDetailView(
                        tmdbId: snap.tmdbId,
                        initialTitle: snap.title,
                        initialPosterPath: snap.posterPath,
                        initialBackdropPath: fallbackBackdrop,
                        initialLogoPath: initialLogo
                    )
                } else {
                    MovieDetailView(
                        tmdbId: snap.tmdbId,
                        initialTitle: snap.title,
                        initialPosterPath: snap.posterPath,
                        initialBackdropPath: fallbackBackdrop,
                        initialLogoPath: initialLogo
                    )
                }
            }
        }
    }

    private func requestedCWFocusId(in cardItems: [AuraParallaxCardItem]) -> String? {
        if let requestedCardId,
           cardItems.contains(where: { $0.id == requestedCardId }) {
            return requestedCardId
        }
        if let remembered = AuraNavigationMemory.shared.lastFocusedId(for: "Home"),
           cardItems.contains(where: { $0.id == remembered }) {
            return remembered
        }
        return nil
    }
}

// MARK: - Continue Watching Card Snapshot

struct ContinueWatchingCardSnapshot: Identifiable, Hashable, Equatable, Sendable {
    var id: String { "cw_\(mediaType)_\(tmdbId)" }
    let tmdbId: Int
    let mediaType: String
    let title: String
    let posterPath: String?
    let backdropPath: String?
    let currentTime: Double
    let totalDuration: Double
    let progress: Double
    let remainingTimeFormatted: String
    let seasonNumber: Int?
    let episodeNumber: Int?
    let episodeTitle: String?
    let episodeStillPath: String?
    let isCompleted: Bool

    init(
        tmdbId: Int,
        mediaType: String,
        title: String,
        posterPath: String? = nil,
        backdropPath: String? = nil,
        currentTime: Double = 0,
        totalDuration: Double = 0,
        progress: Double = 0,
        remainingTimeFormatted: String = "",
        seasonNumber: Int? = nil,
        episodeNumber: Int? = nil,
        episodeTitle: String? = nil,
        episodeStillPath: String? = nil,
        isCompleted: Bool = false
    ) {
        self.tmdbId = tmdbId
        self.mediaType = mediaType
        self.title = title
        self.posterPath = posterPath
        self.backdropPath = backdropPath
        self.currentTime = currentTime
        self.totalDuration = totalDuration
        self.progress = progress
        self.remainingTimeFormatted = remainingTimeFormatted
        self.seasonNumber = seasonNumber
        self.episodeNumber = episodeNumber
        self.episodeTitle = episodeTitle
        self.episodeStillPath = episodeStillPath
        self.isCompleted = isCompleted
    }

    init(item: WatchHistory) {
        self.init(
            tmdbId: item.tmdbId,
            mediaType: item.mediaType,
            title: item.title,
            posterPath: item.posterPath,
            backdropPath: item.backdropPath,
            currentTime: item.currentTime,
            totalDuration: item.totalDuration,
            progress: item.progress,
            remainingTimeFormatted: item.remainingTimeFormatted,
            seasonNumber: item.seasonNumber,
            episodeNumber: item.episodeNumber,
            episodeTitle: item.episodeTitle,
            episodeStillPath: item.episodeStillPath,
            isCompleted: item.isCompleted
        )
    }
}
