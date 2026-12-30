import SwiftUI
import SwiftData

// MARK: - Series View (Shared Image-Only Hero + 4-Column 16:9 Catalog Layout)

struct SeriesView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var historyItems: [WatchHistory]
    @Query private var watchlistItems: [WatchlistItem]
    @Query private var settingsList: [AppSettings]
    @Query private var artworkOverrides: [CustomArtwork]

    let viewModel: SeriesViewModel
    @State private var catalogPrefs = AuraCatalogPreferences.shared
    @State private var selectedSeriesModel: AuraCatalogCardModel?

    init(viewModel: SeriesViewModel) {
        self.viewModel = viewModel
    }

    @MainActor
    init() {
        self.viewModel = SeriesViewModel()
    }

    private var watchedSeriesIds: Set<Int> {
        Set(historyItems.filter { $0.mediaType == "series" && $0.isCompleted }.map(\.tmdbId))
    }

    private var watchlistSeriesIds: Set<Int> {
        Set(watchlistItems.filter { $0.mediaType == "series" }.map(\.tmdbId))
    }

    private func toggleSeriesWatchlist(_ model: AuraCatalogCardModel) {
        let targetId = model.tmdbId
        let descriptor = FetchDescriptor<WatchlistItem>(
            predicate: #Predicate<WatchlistItem> { item in
                item.tmdbId == targetId && item.mediaType == "series"
            }
        )
        if let existing = try? modelContext.fetch(descriptor), !existing.isEmpty {
            for row in existing { modelContext.delete(row) }
        } else {
            modelContext.insert(WatchlistItem(
                tmdbId: model.tmdbId,
                mediaType: "series",
                title: model.title,
                posterPath: model.posterPath,
                backdropPath: model.backdropPath
            ))
        }
        try? modelContext.save()
        NotificationCenter.default.post(name: .auraLibraryStateDidChange, object: nil)
    }

    private func toggleSeriesWatched(_ model: AuraCatalogCardModel) {
        let targetId = model.tmdbId
        let descriptor = FetchDescriptor<WatchHistory>(
            predicate: #Predicate<WatchHistory> { item in
                item.tmdbId == targetId && item.mediaType == "series"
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
                mediaType: "series",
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

    private var backgroundStyle: String {
        settingsList.first?.backgroundStyle ?? "Soft Glow"
    }

    private var customBackdrops: [Int: String] {
        Dictionary(
            artworkOverrides.filter { $0.mediaType == "series" }.compactMap { item in
                item.customBackdropPath.map { (item.tmdbId, $0) }
            },
            uniquingKeysWith: { first, _ in first }
        )
    }

    private var customLogos: [Int: String] {
        Dictionary(
            artworkOverrides.filter { $0.mediaType == "series" }.compactMap { item in
                item.customLogoPath.map { (item.tmdbId, $0) }
            },
            uniquingKeysWith: { first, _ in first }
        )
    }

    private var includeLogos: Bool {
        settingsList.first?.includeLogosInHome ?? true
    }

    private func cardModels(from items: [TMDBSeries]) -> [AuraCatalogCardModel] {
        items.map { series in
            AuraCatalogCardModel(
                id: "series_\(series.id)",
                tmdbId: series.id,
                mediaType: "series",
                title: series.name,
                year: series.firstAirDate.flatMap { $0.count >= 4 ? String($0.prefix(4)) : nil },
                rating: series.voteAverage,
                genre: TMDBGenres.tvGenreNames(for: series.genreIds).first,
                fallbackSubtitle: "TV Series",
                posterPath: series.posterPath,
                backdropPath: customBackdrops[series.id] ?? series.backdropPath,
                logoPath: customLogos[series.id],
                showTitleLogoOverlay: includeLogos,
                accessibilityId: "card-series-\(series.id)",
                isWatched: watchedSeriesIds.contains(series.id) && showWatchedIndicators,
                placeholderIcon: "tv"
            )
        }
    }

    var body: some View {
        let currentSeries = viewModel.series(for: viewModel.selectedCategory)
        let seriesById = Dictionary(currentSeries.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let models = cardModels(from: currentSeries)

        AuraCatalogLayoutView(
            tabKey: "Series",
            accessibilityId: "series-catalog-grid",
            items: models,
            backgroundStyle: backgroundStyle,
            addonCatalogs: viewModel.addonSeriesCatalogs,
            filterMenu: AuraCatalogFilterMenuConfig(
                title: viewModel.selectedCategory.rawValue,
                icon: "line.3.horizontal.decrease",
                options: SeriesCategory.allCases.map { category in
                    AuraCatalogFilterOption(
                        id: category.rawValue,
                        title: category.rawValue,
                        isSelected: viewModel.selectedCategory == category
                    )
                },
                onSelect: { selectedRaw in
                    if let category = SeriesCategory(rawValue: selectedRaw) {
                        viewModel.selectedCategory = category
                    }
                }
            ),
            onSelectItem: { model in
                selectedSeriesModel = model
            },
            onLoadMore: {
                if viewModel.hasMorePages(for: viewModel.selectedCategory) {
                    Task {
                        await viewModel.loadCategory(category: viewModel.selectedCategory)
                    }
                }
            },
            onContextMenuActions: { model in
                let inWatchlist = watchlistSeriesIds.contains(model.tmdbId)
                let isWatched = watchedSeriesIds.contains(model.tmdbId)
                return [
                    AuraCardMenuAction(
                        title: inWatchlist ? "Remove from Watchlist" : "Add to Watchlist",
                        systemImage: inWatchlist ? "bookmark.slash" : "bookmark"
                    ) {
                        toggleSeriesWatchlist(model)
                    },
                    AuraCardMenuAction(
                        title: isWatched ? "Mark as Unwatched" : "Mark as Watched",
                        systemImage: isWatched ? "circle" : "checkmark.circle"
                    ) {
                        toggleSeriesWatched(model)
                    }
                ]
            },
            listBuilder: { _ in EmptyView() },
            extraSectionsBuilder: {
                if !viewModel.addonSeriesCatalogs.isEmpty {
                    VStack(alignment: .leading, spacing: 26) {
                        ForEach(viewModel.addonSeriesCatalogs) { catalog in
                            AddonCatalogShelfView(
                                catalog: catalog,
                                memoryTabKey: "Series"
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
                            viewModel.error != nil ? "Unable to Load Series" : "No Series Available",
                            systemImage: viewModel.error != nil ? "wifi.exclamationmark" : "tv"
                        )
                    } description: {
                        Text(viewModel.error ?? "Check your network connection or TMDB API key in Settings.")
                    } actions: {
                        AuraFocusableButton {
                            Task {
                                await viewModel.loadSeries(force: true)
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
                        .accessibilityIdentifier("series-retry-button")
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        )
        .navigationDestination(item: $selectedSeriesModel) { model in
            let series = seriesById[model.tmdbId]
            SeriesDetailView(
                tmdbId: model.tmdbId,
                initialTitle: model.title,
                initialOverview: series?.overview,
                initialPosterPath: model.posterPath,
                initialBackdropPath: model.backdropPath,
                initialLogoPath: model.logoPath,
                initialYear: model.year,
                initialVoteAverage: model.rating
            )
        }
        .task {
            await viewModel.loadSeries()
        }
        .onChange(of: AIOStreamsService.shared.addonsRevision) { _, _ in
            Task {
                await viewModel.refreshAddonCatalogs(force: true)
            }
        }
        .onChange(of: viewModel.selectedCategory) { _, newCategory in
            if catalogPrefs.seriesCategory != newCategory {
                catalogPrefs.seriesCategory = newCategory
            }
            viewModel.prefetchSeries(
                Array(viewModel.series(for: newCategory).prefix(20)),
                customBackdrops: customBackdrops
            )
        }
        .onChange(of: catalogPrefs.seriesCategory) { _, prefCategory in
            if viewModel.selectedCategory != prefCategory {
                viewModel.selectedCategory = prefCategory
            }
        }
        .onDisappear {
            viewModel.stopPrefetchingCurrent()
        }
    }

    @ViewBuilder
    private var seriesSecondaryMenuContent: some View {
        Menu {
            ForEach(SeriesCategory.allCases) { category in
                Button {
                    viewModel.selectedCategory = category
                    catalogPrefs.seriesCategory = category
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
