import SwiftUI
import SwiftData

// MARK: - Movies View (Shared Image-Only Hero + 4-Column 16:9 Catalog Layout)

struct MoviesView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var historyItems: [WatchHistory]
    @Query private var watchlistItems: [WatchlistItem]
    @Query private var settingsList: [AppSettings]
    @Query private var artworkOverrides: [CustomArtwork]

    let viewModel: MoviesViewModel
    @State private var catalogPrefs = AuraCatalogPreferences.shared
    @State private var selectedMovieModel: AuraCatalogCardModel?

    init(viewModel: MoviesViewModel) {
        self.viewModel = viewModel
    }

    @MainActor
    init() {
        self.viewModel = MoviesViewModel()
    }

    private var watchedMovieIds: Set<Int> {
        Set(historyItems.filter { $0.mediaType == "movie" && $0.isCompleted }.map(\.tmdbId))
    }

    private var watchlistMovieIds: Set<Int> {
        Set(watchlistItems.filter { $0.mediaType == "movie" }.map(\.tmdbId))
    }

    private func toggleMovieWatchlist(_ model: AuraCatalogCardModel) {
        let targetId = model.tmdbId
        let descriptor = FetchDescriptor<WatchlistItem>(
            predicate: #Predicate<WatchlistItem> { item in
                item.tmdbId == targetId && item.mediaType == "movie"
            }
        )
        if let existing = try? modelContext.fetch(descriptor), !existing.isEmpty {
            for row in existing { modelContext.delete(row) }
        } else {
            modelContext.insert(WatchlistItem(
                tmdbId: model.tmdbId,
                mediaType: "movie",
                title: model.title,
                posterPath: model.posterPath,
                backdropPath: model.backdropPath
            ))
        }
        try? modelContext.save()
        NotificationCenter.default.post(name: .auraLibraryStateDidChange, object: nil)
    }

    private func toggleMovieWatched(_ model: AuraCatalogCardModel) {
        let targetId = model.tmdbId
        let descriptor = FetchDescriptor<WatchHistory>(
            predicate: #Predicate<WatchHistory> { item in
                item.tmdbId == targetId && item.mediaType == "movie"
            }
        )
        let existing = (try? modelContext.fetch(descriptor)) ?? []
        if existing.contains(where: \.isCompleted) {
            for row in existing {
                row.isCompleted = false
                if row.currentTime == 0 { modelContext.delete(row) }
            }
        } else if let first = existing.first {
            first.isCompleted = true
            first.lastWatched = Date()
        } else {
            modelContext.insert(WatchHistory(
                tmdbId: model.tmdbId,
                mediaType: "movie",
                title: model.title,
                posterPath: model.posterPath,
                backdropPath: model.backdropPath,
                currentTime: 0,
                totalDuration: 0,
                isCompleted: true
            ))
        }
        try? modelContext.save()
        NotificationCenter.default.post(name: .auraLibraryStateDidChange, object: nil)
    }

    private var showWatchedIndicators: Bool {
        settingsList.first?.showWatchedIndicators ?? true
    }

    private var useListLayout: Bool {
        settingsList.first?.moviesLayoutStyle == "List"
    }

    private var backgroundStyle: String {
        settingsList.first?.backgroundStyle ?? "Soft Glow"
    }

    private var customPosters: [Int: String] {
        Dictionary(
            artworkOverrides.filter { $0.mediaType == "movie" }.compactMap { item in
                item.customPosterPath.map { (item.tmdbId, $0) }
            },
            uniquingKeysWith: { first, _ in first }
        )
    }

    private var customBackdrops: [Int: String] {
        Dictionary(
            artworkOverrides.filter { $0.mediaType == "movie" }.compactMap { item in
                item.customBackdropPath.map { (item.tmdbId, $0) }
            },
            uniquingKeysWith: { first, _ in first }
        )
    }

    private var customLogos: [Int: String] {
        Dictionary(
            artworkOverrides.filter { $0.mediaType == "movie" }.compactMap { item in
                item.customLogoPath.map { (item.tmdbId, $0) }
            },
            uniquingKeysWith: { first, _ in first }
        )
    }

    private var includeLogos: Bool {
        settingsList.first?.includeLogosInHome ?? true
    }

    private func cardModels(from movies: [TMDBMovie]) -> [AuraCatalogCardModel] {
        movies.map { movie in
            AuraCatalogCardModel(
                id: "movie_\(movie.id)",
                tmdbId: movie.id,
                mediaType: "movie",
                title: movie.title,
                year: movie.releaseDate.flatMap { $0.count >= 4 ? String($0.prefix(4)) : nil },
                rating: movie.voteAverage,
                genre: TMDBGenres.movieGenreNames(for: movie.genreIds).first,
                fallbackSubtitle: "Movie",
                posterPath: customPosters[movie.id] ?? movie.posterPath,
                backdropPath: customBackdrops[movie.id] ?? movie.backdropPath,
                logoPath: customLogos[movie.id],
                showTitleLogoOverlay: includeLogos,
                accessibilityId: "card-movie-\(movie.id)",
                isWatched: watchedMovieIds.contains(movie.id) && showWatchedIndicators,
                placeholderIcon: "film"
            )
        }
    }

    var body: some View {
        let currentMovies = viewModel.movies(for: viewModel.selectedCategory)
        let moviesById = Dictionary(currentMovies.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let models = cardModels(from: currentMovies)

        AuraCatalogLayoutView(
            tabKey: "Movies",
            accessibilityId: "movies-catalog-grid",
            items: models,
            backgroundStyle: backgroundStyle,
            useListMode: useListLayout,
            addonCatalogs: viewModel.addonMovieCatalogs,
            filterMenu: AuraCatalogFilterMenuConfig(
                title: viewModel.selectedCategory.rawValue,
                icon: "line.3.horizontal.decrease",
                options: MovieCategory.allCases.map { category in
                    AuraCatalogFilterOption(
                        id: category.rawValue,
                        title: category.rawValue,
                        isSelected: viewModel.selectedCategory == category
                    )
                },
                onSelect: { selectedRaw in
                    if let category = MovieCategory(rawValue: selectedRaw) {
                        viewModel.selectedCategory = category
                    }
                }
            ),
            onSelectItem: { model in
                selectedMovieModel = model
            },
            onLoadMore: {
                if viewModel.hasMorePages(for: viewModel.selectedCategory) {
                    Task {
                        await viewModel.loadCategory(category: viewModel.selectedCategory)
                    }
                }
            },
            onContextMenuActions: { model in
                let inWatchlist = watchlistMovieIds.contains(model.tmdbId)
                let isWatched = watchedMovieIds.contains(model.tmdbId)
                return [
                    AuraCardMenuAction(
                        title: inWatchlist ? "Remove from Watchlist" : "Add to Watchlist",
                        systemImage: inWatchlist ? "bookmark.slash" : "bookmark"
                    ) {
                        toggleMovieWatchlist(model)
                    },
                    AuraCardMenuAction(
                        title: isWatched ? "Mark as Unwatched" : "Mark as Watched",
                        systemImage: isWatched ? "circle" : "checkmark.circle"
                    ) {
                        toggleMovieWatched(model)
                    }
                ]
            },
            listBuilder: { focusedBinding in
                LazyVStack(spacing: 18) {
                    ForEach(Array(currentMovies.enumerated()), id: \.element.id) { index, movie in
                        MovieListRowView(
                            movie: movie,
                            overridePosterPath: customPosters[movie.id],
                            overrideBackdropPath: customBackdrops[movie.id],
                            isWatched: watchedMovieIds.contains(movie.id),
                            showWatchedBadge: showWatchedIndicators,
                            focusedItem: focusedBinding,
                            extraMenuContent: { movieSecondaryMenuContent }
                        )
                        .id("movie_\(movie.id)")
                        .onAppear {
                            AuraImageCache.shared.prefetchWindow(
                                items: currentMovies,
                                currentIndex: index,
                                lookahead: 6,
                                role: .listRowPoster,
                                logicalSize: CGSize(width: 96, height: 144)
                            ) { item in
                                let path = customPosters[item.id] ?? item.posterPath ?? item.backdropPath
                                return AuraArtworkURLBuilder.primaryURL(path: path, role: .listRowPoster)
                            }
                        }
                    }
                }
            },
            extraSectionsBuilder: {
                if !viewModel.addonMovieCatalogs.isEmpty {
                    VStack(alignment: .leading, spacing: 26) {
                        ForEach(viewModel.addonMovieCatalogs) { catalog in
                            AddonCatalogShelfView(
                                catalog: catalog,
                                memoryTabKey: "Movies"
                            )
                        }
                    }
                    .padding(.bottom, 60)
                }
            },
            emptyStateBuilder: {
                if viewModel.isLoading {
                    ProgressView()
                        .scaleEffect(1.4)
                        .tint(.white)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ContentUnavailableView {
                        Label(
                            viewModel.error != nil ? "Unable to Load Movies" : "No Movies Available",
                            systemImage: viewModel.error != nil ? "wifi.exclamationmark" : "film"
                        )
                    } description: {
                        Text(viewModel.error ?? "Check your network connection or TMDB API key in Settings.")
                    } actions: {
                        AuraFocusableButton {
                            Task {
                                await viewModel.loadMovies(force: true)
                            }
                        } label: { isFocused in
                            Label("Retry", systemImage: "arrow.clockwise")
                                .font(.callout.weight(.semibold))
                                .foregroundStyle(isFocused ? AuraColorSystem.focusedDarkInk : .white)
                                .padding(.horizontal, 34)
                                .padding(.vertical, 16)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(isFocused ? Color.white : AuraColorSystem.charcoalCardSurface)
                                )
                        }
                        .accessibilityIdentifier("movies-retry-button")
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        )
        .navigationDestination(item: $selectedMovieModel) { model in
            let movie = moviesById[model.tmdbId]
            MovieDetailView(
                tmdbId: model.tmdbId,
                initialTitle: model.title,
                initialOverview: movie?.overview,
                initialPosterPath: model.posterPath,
                initialBackdropPath: model.backdropPath,
                initialLogoPath: model.logoPath,
                initialYear: model.year,
                initialVoteAverage: model.rating
            )
        }
        .task {
            await viewModel.loadMovies()
        }
        .onChange(of: AIOStreamsService.shared.addonsRevision) { _, _ in
            Task {
                await viewModel.refreshAddonCatalogs(force: true)
            }
        }
        .onChange(of: viewModel.selectedCategory) { _, newCategory in
            if catalogPrefs.moviesCategory != newCategory {
                catalogPrefs.moviesCategory = newCategory
            }
            viewModel.prefetchMovies(
                Array(viewModel.movies(for: newCategory).prefix(20)),
                useListMode: useListLayout,
                customPosters: customPosters,
                customBackdrops: customBackdrops
            )
        }
        .onChange(of: useListLayout) { _, isList in
            viewModel.prefetchMovies(
                Array(viewModel.movies(for: viewModel.selectedCategory).prefix(20)),
                useListMode: isList,
                customPosters: customPosters,
                customBackdrops: customBackdrops
            )
        }
        .onChange(of: catalogPrefs.moviesCategory) { _, prefCategory in
            if viewModel.selectedCategory != prefCategory {
                viewModel.selectedCategory = prefCategory
            }
        }
        .onDisappear {
            viewModel.stopPrefetchingCurrent()
        }
    }

    @ViewBuilder
    private var movieSecondaryMenuContent: some View {
        Menu {
            ForEach(MovieCategory.allCases) { category in
                Button {
                    viewModel.selectedCategory = category
                    catalogPrefs.moviesCategory = category
                } label: {
                    if viewModel.selectedCategory == category {
                        Label(category.rawValue, systemImage: "checkmark")
                    } else {
                        Text(category.rawValue)
                    }
                }
            }
        } label: {
            Label("Category: \(viewModel.selectedCategory.rawValue)", systemImage: "line.3.horizontal.decrease.circle")
        }

        Button {
            AuraLibraryRefreshCoordinator.shared.requestRefresh()
        } label: {
            Label("Refresh Library", systemImage: "arrow.clockwise")
        }
    }
}

private struct MovieListRowView<ExtraMenu: View>: View {
    let movie: TMDBMovie
    var overridePosterPath: String?
    var overrideBackdropPath: String? = nil
    let isWatched: Bool
    let showWatchedBadge: Bool
    var focusedItem: FocusState<String?>.Binding
    @ViewBuilder var extraMenuContent: () -> ExtraMenu

    @ScaledMetric(relativeTo: .callout) private var titleFontSize: CGFloat = 20

    private var focusId: String { "movie_\(movie.id)" }

    var body: some View {
        NavigationLink(
            destination: MovieDetailView(
                tmdbId: movie.id,
                initialTitle: movie.title,
                initialOverview: movie.overview,
                initialPosterPath: overridePosterPath ?? movie.posterPath,
                initialBackdropPath: overrideBackdropPath ?? movie.backdropPath,
                initialYear: movie.releaseDate.flatMap { $0.count >= 4 ? String($0.prefix(4)) : nil },
                initialVoteAverage: movie.voteAverage
            )
        ) {
            HStack(spacing: 24) {
                let listPosterURLs = AuraArtworkURLBuilder.candidateURLs(
                    paths: [overridePosterPath ?? movie.posterPath ?? movie.backdropPath],
                    role: .listRowPoster
                )
                if let url = listPosterURLs.first {
                    AuraCachedImage(
                        url: url,
                        role: .listRowPoster,
                        targetSize: CGSize(width: 96, height: 144),
                        fallbackURLs: Array(listPosterURLs.dropFirst())
                    ) { image in
                        image
                            .resizable()
                            .aspectRatio(2 / 3, contentMode: .fill)
                            .frame(width: 96, height: 144)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    } placeholder: {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.auraSurface)
                            .frame(width: 96, height: 144)
                    }
                } else {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.auraSurface)
                        .frame(width: 96, height: 144)
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 12) {
                        Text(movie.title)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)

                        if isWatched && showWatchedBadge {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.caption2)
                                .foregroundStyle(.white)
                        }
                    }

                    AuraMediaMetadataLineView(
                        year: movie.releaseDate.flatMap { $0.count >= 4 ? String($0.prefix(4)) : nil },
                        rating: movie.voteAverage,
                        genre: TMDBGenres.movieGenreNames(for: movie.genreIds).first,
                        fallbackText: "Movie",
                        placement: .afterYear,
                        font: .caption2,
                        foregroundColor: AuraColorSystem.metadataGray,
                        starColor: AuraColorSystem.metadataGray
                    )

                    if let overview = movie.overview, !overview.isEmpty {
                        Text(overview)
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.74))
                            .lineLimit(2)
                    }
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white.opacity(0.5))
            }
            .padding(18)
            .background(Color.auraSurface.opacity(0.65), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.card)
        .buttonBorderShape(.roundedRectangle(radius: 18))
        .focused(focusedItem, equals: focusId)
        .onPlayPauseCommand {
            AuraNavigationMemory.shared.pendingDirectPlayback = AuraDirectPlaybackRequest(
                tmdbId: movie.id,
                mediaType: "movie",
                title: movie.title,
                overview: movie.overview ?? "",
                posterPath: overridePosterPath ?? movie.posterPath,
                backdropPath: overrideBackdropPath ?? movie.backdropPath
            )
        }
        .accessibilityIdentifier("card-movie-\(movie.id)")
        .accessibilityLabel(movie.title)
        .accessibilityHint("Opens movie details")
        .modifier(
            MediaPosterContextMenuModifier(
                tmdbId: movie.id,
                mediaType: "movie",
                title: movie.title,
                posterPath: overridePosterPath ?? movie.posterPath,
                backdropPath: overrideBackdropPath ?? movie.backdropPath,
                initialWatched: isWatched,
                extraMenuContent: extraMenuContent
            )
        )
    }
}
