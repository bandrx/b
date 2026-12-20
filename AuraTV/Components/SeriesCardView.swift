import SwiftUI

// MARK: - Series Card View (Native UIKit 3D Parallax + focusedFrameGuide Captions)

struct SeriesCardView: View, Equatable {
    let series: TMDBSeries
    var overrideBackdropPath: String? = nil
    var cardWidth: CGFloat = 400
    var isFirstInRow: Bool = false
    var memoryTabKey: String? = "Series"
    var zoomNamespace: Namespace.ID? = nil

    @State private var navigateToDetail: Bool = false
    @State private var navMemory = AuraNavigationMemory.shared
    @Environment(\.auraZoomNamespace) private var envZoomNamespace

    private var cardHeight: CGFloat { (cardWidth * 9.0 / 16.0).rounded() }
    private var focusId: String { "series_\(series.id)" }

    static func == (lhs: SeriesCardView, rhs: SeriesCardView) -> Bool {
        lhs.series == rhs.series &&
        lhs.overrideBackdropPath == rhs.overrideBackdropPath &&
        lhs.cardWidth == rhs.cardWidth &&
        lhs.isFirstInRow == rhs.isFirstInRow &&
        lhs.memoryTabKey == rhs.memoryTabKey &&
        lhs.zoomNamespace == rhs.zoomNamespace
    }

    private var cardYear: String? {
        series.firstAirDate.flatMap { $0.count >= 4 ? String($0.prefix(4)) : nil }
    }

    private var cardGenre: String? {
        TMDBGenres.tvGenreNames(for: series.genreIds).first
    }

    private var subtitleLine: String {
        AuraMediaMetadataLineView.accessibleText(
            year: cardYear,
            rating: series.voteAverage,
            genre: cardGenre,
            fallbackText: "TV Series",
            placement: .afterYear
        )
    }

    var body: some View {
        let candidateURLs = AuraArtworkURLBuilder.candidateURLs(
            paths: [overrideBackdropPath, series.backdropPath, series.posterPath],
            role: .catalogCard
        )
        let cardItem = AuraParallaxCardItem(
            id: focusId,
            accessibilityId: "card-series-\(series.id)",
            accessibilityLabel: "\(series.name), \(subtitleLine)",
            accessibilityHint: "Opens series details",
            candidateURLs: candidateURLs,
            role: .catalogCard,
            cropAlignment: .top,
            placeholderIcon: "tv",
            title: series.name,
            subtitle: subtitleLine
        )

        AuraFocusableParallaxCardView(
            item: cardItem,
            cardSize: CGSize(width: cardWidth, height: cardHeight),
            cornerRadius: 14,
            requestFocusTick: navMemory.restoreTick(for: memoryTabKey ?? ""),
            shouldFocus: memoryTabKey.map { AuraNavigationMemory.shared.lastFocusedId(for: $0) == focusId } ?? false,
            onSelect: { navigateToDetail = true },
            onFocusChanged: { focused in
                guard focused else { return }
                if let tabKey = memoryTabKey {
                    AuraNavigationMemory.shared.recordFocus(tab: tabKey, itemId: focusId)
                }
                AppThemeCoordinator.shared.updateFocusedArtwork(
                    posterPath: series.posterPath,
                    backdropPath: overrideBackdropPath ?? series.backdropPath
                )
            },
            onContextMenuActions: {
                [
                    AuraCardMenuAction(title: "Play Best Stream", systemImage: "play.fill") {
                        AuraNavigationMemory.shared.pendingContextNavigation = AuraContextNavigationTarget(
                            tmdbId: series.id,
                            mediaType: "series",
                            autoPlay: true,
                            forcePicker: false,
                            title: series.name,
                            posterPath: series.posterPath,
                            backdropPath: overrideBackdropPath ?? series.backdropPath
                        )
                    },
                    AuraCardMenuAction(title: "Choose Stream Source...", systemImage: "list.bullet.rectangle") {
                        AuraNavigationMemory.shared.pendingContextNavigation = AuraContextNavigationTarget(
                            tmdbId: series.id,
                            mediaType: "series",
                            autoPlay: true,
                            forcePicker: true,
                            title: series.name,
                            posterPath: series.posterPath,
                            backdropPath: overrideBackdropPath ?? series.backdropPath
                        )
                    }
                ]
            }
        )
        .auraMatchedZoomSource(
            id: AuraZoomTransitionID.seriesCard(tmdbId: series.id),
            in: zoomNamespace ?? envZoomNamespace
        )
        .navigationDestination(isPresented: $navigateToDetail) {
            SeriesDetailView(
                tmdbId: series.id,
                initialTitle: series.name,
                initialOverview: series.overview,
                initialPosterPath: series.posterPath,
                initialBackdropPath: overrideBackdropPath ?? series.backdropPath,
                initialYear: cardYear,
                initialVoteAverage: series.voteAverage
            )
        }
    }
}
