import SwiftUI
import SwiftData
import os

// MARK: - Poster Card View (16:9 Landscape Card + Long-Press Context Menu)

struct PosterCardView: View, Equatable {
    let movie: TMDBMovie
    var overridePosterPath: String? = nil
    var isWatched: Bool = false
    var showWatchedBadge: Bool = true
    var autoPlayTrailersOnFocus: Bool = false
    var isFirstInRow: Bool = false
    var posterWidth: CGFloat = 336
    var memoryTabKey: String? = "Movies"
    var zoomNamespace: Namespace.ID? = nil

    @State private var navigateToDetail: Bool = false
    @State private var navMemory = AuraNavigationMemory.shared
    @State private var ratingsNotifier = MDBListRatingCacheNotifier.shared
    @Environment(\.auraZoomNamespace) private var envZoomNamespace

    private var cardHeight: CGFloat { (posterWidth * 9.0 / 16.0).rounded() }

    static func == (lhs: PosterCardView, rhs: PosterCardView) -> Bool {
        lhs.movie == rhs.movie &&
        lhs.overridePosterPath == rhs.overridePosterPath &&
        lhs.isWatched == rhs.isWatched &&
        lhs.showWatchedBadge == rhs.showWatchedBadge &&
        lhs.autoPlayTrailersOnFocus == rhs.autoPlayTrailersOnFocus &&
        lhs.isFirstInRow == rhs.isFirstInRow && lhs.posterWidth == rhs.posterWidth &&
        lhs.memoryTabKey == rhs.memoryTabKey &&
        lhs.zoomNamespace == rhs.zoomNamespace
    }

    private var focusId: String { "movie_\(movie.id)" }

    private var cardYear: String? {
        movie.releaseDate.flatMap { $0.count >= 4 ? String($0.prefix(4)) : nil }
    }

    private var cardGenre: String? {
        TMDBGenres.movieGenreNames(for: movie.genreIds).first
    }

    private var subtitleLine: String {
        _ = ratingsNotifier.revision
        let resolved = MDBListService.shared.cachedMovieRating(
            tmdbId: movie.id,
            fallbackVoteAverage: movie.voteAverage
        )
        return AuraMediaMetadataLineView.accessibleText(
            year: cardYear,
            rating: resolved?.value,
            ratingScale: resolved?.scale ?? .ten,
            genre: cardGenre,
            fallbackText: "Movie",
            placement: .afterYear
        )
    }

    var body: some View {
        let landscapeURLs = AuraArtworkURLBuilder.candidateURLs(
            paths: [movie.backdropPath, overridePosterPath, movie.posterPath],
            role: .catalogCard
        )
        let cardItem = AuraParallaxCardItem(
            id: focusId,
            accessibilityId: "card-poster-\(movie.id)",
            accessibilityLabel: movie.title,
            accessibilityHint: "Opens movie details",
            candidateURLs: landscapeURLs,
            role: .catalogCard,
            cropAlignment: .top,
            placeholderIcon: "film",
            title: movie.title,
            subtitle: subtitleLine,
            overlaySpec: AuraParallaxCardOverlaySpec(
                isWatched: isWatched && showWatchedBadge
            )
        )

        AuraFocusableParallaxCardView(
            item: cardItem,
            cardSize: CGSize(width: posterWidth, height: cardHeight),
            cornerRadius: 14,
            requestFocusTick: navMemory.restoreTick(for: memoryTabKey ?? ""),
            shouldFocus: memoryTabKey.map { AuraNavigationMemory.shared.lastFocusedId(for: $0) == focusId } ?? false,
            onSelect: { navigateToDetail = true },
            onFocusChanged: { focused in
                if focused {
                    if let tabKey = memoryTabKey {
                        AuraNavigationMemory.shared.recordFocus(tab: tabKey, itemId: focusId)
                    }
                    AppThemeCoordinator.shared.onHomeCardFocused(
                        mediaType: "movie",
                        tmdbId: movie.id,
                        title: movie.title,
                        overview: movie.overview,
                        posterPath: overridePosterPath ?? movie.posterPath,
                        backdropPath: movie.backdropPath,
                        releaseYear: movie.releaseDate.map { String($0.prefix(4)) },
                        voteAverage: movie.voteAverage,
                        autoPlayTrailers: autoPlayTrailersOnFocus
                    )
                } else if autoPlayTrailersOnFocus {
                    AppThemeCoordinator.shared.onHomeCardBlurred(mediaType: "movie", tmdbId: movie.id)
                }
            },
            onContextMenuActions: {
                [
                    AuraCardMenuAction(title: "Play Best Stream", systemImage: "play.fill") {
                        AuraNavigationMemory.shared.pendingContextNavigation = AuraContextNavigationTarget(
                            tmdbId: movie.id,
                            mediaType: "movie",
                            autoPlay: true,
                            forcePicker: false,
                            title: movie.title,
                            posterPath: overridePosterPath ?? movie.posterPath,
                            backdropPath: movie.backdropPath
                        )
                    },
                    AuraCardMenuAction(title: "Choose Stream Source...", systemImage: "list.bullet.rectangle") {
                        AuraNavigationMemory.shared.pendingContextNavigation = AuraContextNavigationTarget(
                            tmdbId: movie.id,
                            mediaType: "movie",
                            autoPlay: true,
                            forcePicker: true,
                            title: movie.title,
                            posterPath: overridePosterPath ?? movie.posterPath,
                            backdropPath: movie.backdropPath
                        )
                    }
                ]
            }
        )
        .auraMatchedZoomSource(
            id: AuraZoomTransitionID.poster(tmdbId: movie.id),
            in: zoomNamespace ?? envZoomNamespace
        )
        .navigationDestination(isPresented: $navigateToDetail) {
            MovieDetailView(
                tmdbId: movie.id,
                initialTitle: movie.title,
                initialOverview: movie.overview,
                initialPosterPath: overridePosterPath ?? movie.posterPath,
                initialBackdropPath: movie.backdropPath,
                initialYear: cardYear,
                initialVoteAverage: movie.voteAverage
            )
        }
    }
}

// MARK: - Shared Poster Long-Press Context Menu Modifier

struct MediaPosterContextMenuModifier<ExtraMenu: View>: ViewModifier {
    let tmdbId: Int
    let mediaType: String // "movie" or "series"
    let title: String
    let posterPath: String?
    let backdropPath: String?
    var initialWatched: Bool = false
    var seasonNumber: Int? = nil
    var episodeNumber: Int? = nil
    var episodeTitle: String? = nil
    var episodeStillPath: String? = nil
    var resumeTime: Double = 0
    @ViewBuilder var extraMenuContent: () -> ExtraMenu

    @Environment(\.modelContext) private var modelContext
    @State private var showChangeArtwork = false
    @State private var isWatchedLocal: Bool?
    @State private var isFavoriteLocal: Bool?

    private var isWatched: Bool {
        isWatchedLocal ?? initialWatched
    }

    private var isFavorite: Bool {
        isFavoriteLocal ?? false
    }

    func body(content: Content) -> some View {
        content
            .contextMenu {
                Button {
                    AuraNavigationMemory.shared.pendingContextNavigation = AuraContextNavigationTarget(
                        tmdbId: tmdbId,
                        mediaType: mediaType,
                        autoPlay: true,
                        forcePicker: false,
                        title: title,
                        posterPath: posterPath,
                        backdropPath: backdropPath,
                        seasonNumber: seasonNumber,
                        episodeNumber: episodeNumber,
                        episodeTitle: episodeTitle,
                        episodeStillPath: episodeStillPath,
                        resumeTime: resumeTime
                    )
                } label: {
                    Label("Play Best Stream", systemImage: "play.fill")
                }

                Button {
                    AuraNavigationMemory.shared.pendingContextNavigation = AuraContextNavigationTarget(
                        tmdbId: tmdbId,
                        mediaType: mediaType,
                        autoPlay: true,
                        forcePicker: true,
                        title: title,
                        posterPath: posterPath,
                        backdropPath: backdropPath,
                        seasonNumber: seasonNumber,
                        episodeNumber: episodeNumber,
                        episodeTitle: episodeTitle,
                        episodeStillPath: episodeStillPath,
                        resumeTime: resumeTime
                    )
                } label: {
                    Label("Choose Stream Source...", systemImage: "list.bullet.rectangle")
                }

                Button {
                    toggleWatched()
                } label: {
                    Label(
                        isWatched ? "Mark as Unwatched" : "Mark as Watched",
                        systemImage: isWatched ? "checkmark.circle.fill" : "checkmark.circle"
                    )
                }

                Button {
                    toggleFavorite()
                } label: {
                    Label(
                        isFavorite ? "Remove from Collection" : "Add to Collection",
                        systemImage: isFavorite ? "bookmark.fill" : "bookmark"
                    )
                }

                Button {
                    AuraNavigationMemory.shared.pendingContextNavigation = AuraContextNavigationTarget(
                        tmdbId: tmdbId,
                        mediaType: mediaType,
                        autoPlay: false
                    )
                } label: {
                    Label("Details", systemImage: "info.circle")
                }

                Button {
                    showChangeArtwork = true
                } label: {
                    Label("Change Artwork", systemImage: "photo.on.rectangle")
                }

                Button {
                    Task { await refreshMetadata() }
                } label: {
                    Label("Refresh Metadata", systemImage: "arrow.clockwise")
                }

                extraMenuContent()
            }
            .fullScreenCover(isPresented: $showChangeArtwork) {
                ChangeArtworkView(
                    tmdbId: tmdbId,
                    mediaType: mediaType,
                    title: title,
                    defaultPosterPath: posterPath,
                    defaultBackdropPath: backdropPath,
                    defaultLogoPath: nil
                )
                .preferredColorScheme(.dark)
            }
            .onAppear {
                refreshLocalFlags()
            }
    }

    @MainActor
    private func refreshLocalFlags() {
        let id = tmdbId
        let type = mediaType
        let watchDesc = FetchDescriptor<WatchHistory>(
            predicate: #Predicate<WatchHistory> { item in
                item.tmdbId == id && item.mediaType == type
            }
        )
        if let found = try? modelContext.fetch(watchDesc).first {
            isWatchedLocal = found.isCompleted
        }

        let favDesc = FetchDescriptor<WatchlistItem>(
            predicate: #Predicate<WatchlistItem> { item in
                item.tmdbId == id && item.mediaType == type
            }
        )
        if let favs = try? modelContext.fetch(favDesc) {
            isFavoriteLocal = !favs.isEmpty
        }
    }

    @MainActor
    private func toggleWatched() {
        let id = tmdbId
        let type = mediaType
        let descriptor = FetchDescriptor<WatchHistory>(
            predicate: #Predicate<WatchHistory> { item in
                item.tmdbId == id && item.mediaType == type
            }
        )
        let previousWatched = isWatchedLocal
        let txContext = ModelContext(modelContext.container)
        txContext.autosaveEnabled = false
        do {
            if let existing = try txContext.fetch(descriptor).first {
                existing.isCompleted.toggle()
                existing.lastWatched = Date()
                isWatchedLocal = existing.isCompleted
            } else {
                let entry = WatchHistory(
                    tmdbId: tmdbId,
                    mediaType: mediaType,
                    title: title,
                    posterPath: posterPath,
                    backdropPath: backdropPath,
                    isCompleted: true
                )
                txContext.insert(entry)
                isWatchedLocal = true
            }
            try txContext.save()
            NotificationCenter.default.post(name: .auraLibraryStateDidChange, object: nil)
        } catch {
            txContext.rollback()
            isWatchedLocal = previousWatched
            Logger(subsystem: "com.auratv.AuraTV", category: "Persistence")
                .error("Failed to persist watched toggle: \(error.localizedDescription, privacy: .public)")
        }
    }

    @MainActor
    private func toggleFavorite() {
        let id = tmdbId
        let type = mediaType
        let descriptor = FetchDescriptor<WatchlistItem>(
            predicate: #Predicate<WatchlistItem> { item in
                item.tmdbId == id && item.mediaType == type
            }
        )
        let previousFavorite = isFavoriteLocal
        let txContext = ModelContext(modelContext.container)
        txContext.autosaveEnabled = false
        do {
            if let existing = try txContext.fetch(descriptor).first {
                txContext.delete(existing)
                isFavoriteLocal = false
            } else {
                let item = WatchlistItem(
                    tmdbId: tmdbId,
                    mediaType: mediaType,
                    title: title,
                    posterPath: posterPath,
                    backdropPath: backdropPath,
                    addedDate: Date()
                )
                txContext.insert(item)
                isFavoriteLocal = true
            }
            try txContext.save()
            NotificationCenter.default.post(name: .auraLibraryStateDidChange, object: nil)
        } catch {
            txContext.rollback()
            isFavoriteLocal = previousFavorite
            Logger(subsystem: "com.auratv.AuraTV", category: "Persistence")
                .error("Failed to persist watchlist toggle: \(error.localizedDescription, privacy: .public)")
        }
    }

    @MainActor
    private func refreshMetadata() async {
        if mediaType == "series" {
            _ = try? await TMDBService.shared.fetchSeriesDetails(id: tmdbId)
        } else {
            _ = try? await TMDBService.shared.fetchMovieDetails(id: tmdbId)
        }
        _ = await TMDBService.shared.fetchBestLogoPath(mediaType: mediaType, id: tmdbId)
    }
}

extension MediaPosterContextMenuModifier where ExtraMenu == EmptyView {
    init(
        tmdbId: Int,
        mediaType: String,
        title: String,
        posterPath: String?,
        backdropPath: String?,
        initialWatched: Bool = false,
        seasonNumber: Int? = nil,
        episodeNumber: Int? = nil,
        episodeTitle: String? = nil,
        episodeStillPath: String? = nil,
        resumeTime: Double = 0
    ) {
        self.init(
            tmdbId: tmdbId,
            mediaType: mediaType,
            title: title,
            posterPath: posterPath,
            backdropPath: backdropPath,
            initialWatched: initialWatched,
            seasonNumber: seasonNumber,
            episodeNumber: episodeNumber,
            episodeTitle: episodeTitle,
            episodeStillPath: episodeStillPath,
            resumeTime: resumeTime,
            extraMenuContent: { EmptyView() }
        )
    }
}
