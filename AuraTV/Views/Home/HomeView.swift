import SwiftUI
import SwiftData

// MARK: - Home View

private struct HomePlaybackRequest: Sendable {
    let tmdbId: Int
    let mediaType: String // "movie" or "series"
    let title: String
    let overview: String
    let posterPath: String?
    let backdropPath: String?
    let logoPath: String?
    let seasonNumber: Int?
    let episodeNumber: Int?
    let episodeTitle: String?
    let episodeStillPath: String?
    let resumeFrom: Double
}

struct HomeView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.auraZoomNamespace) private var envZoomNamespace
    @Query private var settingsList: [AppSettings]
    @Query private var artworkOverrides: [CustomArtwork]
    let viewModel: HomeViewModel
    private let explicitZoomNamespace: Namespace.ID?

    init(viewModel: HomeViewModel, zoomNamespace: Namespace.ID? = nil) {
        self.viewModel = viewModel
        self.explicitZoomNamespace = zoomNamespace
    }

    @MainActor
    init(zoomNamespace: Namespace.ID? = nil) {
        self.viewModel = HomeViewModel()
        self.explicitZoomNamespace = zoomNamespace
    }

    private var resolvedZoomNamespace: Namespace.ID? {
        explicitZoomNamespace ?? envZoomNamespace
    }

    @State private var artworkDate = Date()
    @State private var navMemory = AuraNavigationMemory.shared
    @State private var ratingsNotifier = MDBListRatingCacheNotifier.shared
    @State private var layoutStore = HomeCatalogLayoutStore.shared
    @State private var selectedHomeMovie: TMDBMovie?
    @State private var selectedHomeSeries: TMDBSeries?
    @FocusState private var focusedHomeItem: String?
    @Namespace private var homeFocusNamespace
    @State private var didApplyInitialDebugFocus = false
    @State private var heroScrollProgress: CGFloat = 0
    @State private var suppressHeroFocus: Bool = HomeView.shouldSuppressInitialHeroFocus
    @State private var requestedHomeCardId: String? = HomeView.initialRequestedCardIdFromArguments
    @State private var homeFocusRequestTick: Int = 0
    @State private var activeHomeCardId: String? = nil
    @State private var pendingShelfRestoreTask: Task<Void, Never>? = nil
    @State private var heroFocusFailsafeTask: Task<Void, Never>? = nil

    private static var shouldSuppressInitialHeroFocus: Bool {
        if let remembered = AuraNavigationMemory.shared.lastFocusedId(for: "Home"),
           remembered != "home_hero" {
            return true
        }
        #if DEBUG
        if let arg = debugHomeFocusArgument, (arg == "cw" || arg == "landscape") {
            return true
        }
        #endif
        return false
    }

    private static var initialRequestedCardIdFromArguments: String? {
        if let remembered = AuraNavigationMemory.shared.lastFocusedId(for: "Home"),
           remembered != "home_hero" {
            return remembered
        }
        #if DEBUG
        if debugHomeFocusArgument == "cw" {
            return "cw_movie_37724"
        }
        #endif
        return nil
    }

    private static var debugHomeFocusArgument: String? {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let idx = args.firstIndex(of: "-homeFocus"), args.indices.contains(idx + 1) {
            return args[idx + 1].lowercased()
        }
        #endif
        return nil
    }

    private var resolvedDefaultFocusTarget: String {
        if let remembered = AuraNavigationMemory.shared.lastFocusedId(for: "Home") {
            return remembered
        }
        #if DEBUG
        switch Self.debugHomeFocusArgument {
        case "cw":
            return "cw_movie_37724"
        case "landscape":
            return "home_movie_\(viewModel.trendingMovies.first?.id ?? 37724)"
        default:
            break
        }
        #endif
        return "home_hero"
    }

    @State private var homePlayerViewModel: PlayerViewModel?
    @State private var showHomePlayer = false
    @State private var pendingHomePlayerPresentation = false
    @State private var showHomeStreamPicker = false
    @State private var pendingHomePlaybackRequest: HomePlaybackRequest?
    @State private var homeAvailableStreams: [StremioStream] = []
    @State private var homeSelectedStream: StremioStream?
    @State private var homeResolvedImdbId: String = ""
    @State private var isLoadingHomeStreams = false
    @State private var isLoadingMoreHomeStreams = false
    @State private var homeStreamError: String?
    @State private var homeStreamPickerError: String?
    @State private var homeStreamFetchTask: Task<Void, Never>?

    private var heroStyle: HomeHeroStyle {
        HomeHeroStyle(settingValue: settingsList.first?.homeHeroStyle ?? "Ambient")
    }

    private var shouldRenderHeroCarousel: Bool {
        !viewModel.spotlightItems.isEmpty
            || (autoPlayTrailersOnFocus && HeroTrailerPreviewStore.shared.heroTrailerPreview != nil)
    }

    private var isAmbientHeroAtTop: Bool {
        shouldRenderHeroCarousel && heroStyle == .ambient
    }

    private var backgroundStyle: String {
        settingsList.first?.backgroundStyle ?? "Soft Glow"
    }

    private var autoPlayTrailersOnFocus: Bool {
        settingsList.first?.autoPlayMutedTrailers ?? true
    }

    private var showWatchedIndicators: Bool {
        settingsList.first?.showWatchedIndicators ?? true
    }

    private var includeLogos: Bool {
        settingsList.first?.includeLogosInHome ?? true
    }

    private var autoPlayBestStreamEnabled: Bool {
        settingsList.first?.autoPlayBestStream ?? true
    }

    private var preferredQuality: String {
        settingsList.first?.preferredQuality ?? "4K"
    }

    private var homeFallbackBackdropURL: URL? {
        guard let first = viewModel.spotlightItems.first else { return nil }
        let path = customMovieBackdrops[first.id] ?? first.backdropPath ?? first.posterPath
        return AuraArtworkURLBuilder.primaryURL(path: path, role: .catalogBackdrop)
    }

    private var customContinuePosters: [String: String] {
        guard !artworkOverrides.isEmpty else { return [:] }
        return Dictionary(
            artworkOverrides.compactMap { item in
                item.customPosterPath.map { (item.key, $0) }
            },
            uniquingKeysWith: { first, _ in first }
        )
    }

    private var customMovieBackdrops: [Int: String] {
        guard !artworkOverrides.isEmpty else { return [:] }
        return Dictionary(
            artworkOverrides.filter { $0.mediaType == "movie" }.compactMap { item in
                item.backdrop(at: artworkDate).map { (item.tmdbId, $0) }
            },
            uniquingKeysWith: { first, _ in first }
        )
    }

    private var customSeriesBackdrops: [Int: String] {
        guard !artworkOverrides.isEmpty else { return [:] }
        return Dictionary(
            artworkOverrides.filter { $0.mediaType == "series" }.compactMap { item in
                item.backdrop(at: artworkDate).map { (item.tmdbId, $0) }
            },
            uniquingKeysWith: { first, _ in first }
        )
    }

    private var customMovieLogos: [Int: String] {
        guard !artworkOverrides.isEmpty else { return [:] }
        return Dictionary(
            artworkOverrides.filter { $0.mediaType == "movie" }.compactMap { item in
                item.customLogoPath.map { (item.tmdbId, $0) }
            },
            uniquingKeysWith: { first, _ in first }
        )
    }

    private var customSeriesLogos: [Int: String] {
        guard !artworkOverrides.isEmpty else { return [:] }
        return Dictionary(
            artworkOverrides.filter { $0.mediaType == "series" }.compactMap { item in
                item.customLogoPath.map { (item.tmdbId, $0) }
            },
            uniquingKeysWith: { first, _ in first }
        )
    }

    private var customContinueBackdrops: [String: String] {
        guard !artworkOverrides.isEmpty else { return [:] }
        return Dictionary(
            artworkOverrides.compactMap { item in
                item.backdrop(at: artworkDate).map { (item.key, $0) }
            },
            uniquingKeysWith: { first, _ in first }
        )
    }

    var body: some View {
        ZStack {
            AuraDynamicBackgroundView(
                styleSetting: backgroundStyle,
                fallbackBackdropURL: homeFallbackBackdropURL
            )

            if viewModel.isLoading && !viewModel.hasAnyHomeContent {
                ProgressView()
                    .scaleEffect(1.5)
                    .tint(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .focusable()
            } else {
                ScrollViewReader { scrollProxy in
                    let resolvedLayoutRows = layoutStore.resolvedRows(loadedCatalogs: viewModel.addonCatalogs)
                    let visibleLayoutRows = resolvedLayoutRows.filter(\.isVisible)
                    let catalogsByConfigID = Dictionary(
                        viewModel.addonCatalogs.map { ($0.homeConfigID, $0) },
                        uniquingKeysWith: { first, _ in first }
                    )

                    let activeZoomNamespace = resolvedZoomNamespace

                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(alignment: .leading, spacing: AuraDesignMetrics.homeSectionSpacing) {
                            if shouldRenderHeroCarousel {
                                VStack(spacing: 0) {
                                    // Hero Spotlight / Ambient Banner (zero top spacing offset so Ambient stays full-bleed)
                                    SpotlightCarouselView(
                                        items: viewModel.spotlightItems,
                                        style: heroStyle,
                                        logos: viewModel.spotlightLogos.merging(customMovieLogos) { _, custom in custom },
                                        runtimes: viewModel.spotlightRuntimes,
                                        certifications: viewModel.spotlightCertifications,
                                        ratings: viewModel.spotlightRatings,
                                        customBackdrops: customMovieBackdrops,
                                        showLogos: includeLogos,
                                        autoPlayTrailersOnFocus: autoPlayTrailersOnFocus,
                                        scrollProgress: heroScrollProgress,
                                        zoomNamespace: activeZoomNamespace,
                                        allowsFocus: !suppressHeroFocus && !AuraNavigationMemory.shared.shouldYieldInitialFocus(tab: "Home", currentItemId: "home_hero"),
                                        focusedItem: $focusedHomeItem,
                                        onHeroFocusChanged: { focused in
                                            if focused {
                                                activeHomeCardId = "home_hero"
                                            }
                                        },
                                        onMoveDownFromHero: {
                                            moveFocusDownFromHero(
                                                scrollProxy: scrollProxy,
                                                visibleRows: visibleLayoutRows,
                                                catalogsByConfigID: catalogsByConfigID
                                            )
                                        },
                                        onPlayItem: { movie, forcePicker in
                                            launchPlayback(
                                                HomePlaybackRequest(
                                                    tmdbId: movie.id,
                                                    mediaType: "movie",
                                                    title: movie.title,
                                                    overview: movie.overview ?? "",
                                                    posterPath: movie.posterPath,
                                                    backdropPath: customMovieBackdrops[movie.id] ?? movie.backdropPath,
                                                    logoPath: includeLogos ? (customMovieLogos[movie.id] ?? viewModel.spotlightLogos[movie.id]) : nil,
                                                    seasonNumber: nil,
                                                    episodeNumber: nil,
                                                    episodeTitle: nil,
                                                    episodeStillPath: nil,
                                                    resumeFrom: 0
                                                ),
                                                forcePicker: forcePicker
                                            )
                                        },
                                        onPlayPreview: { preview, forcePicker in
                                            launchPlaybackForPreview(preview, forcePicker: forcePicker)
                                        }
                                    )
                                    .id("home_top_anchor")
                                }
                            } else {
                                Color.clear
                                    .frame(height: 1)
                                    .id("home_top_anchor")
                            }

                            // Continue Watching Row (16:9 landscape matching TV Shows & Movies rows, zero progress bar)
                            let mergedCWLogos: [String: String] = {
                                var map = viewModel.rowLogos
                                for (id, path) in customMovieLogos { map["movie_\(id)"] = path }
                                for (id, path) in customSeriesLogos { map["series_\(id)"] = path }
                                return map
                            }()
                            ContinueWatchingRow(
                                items: viewModel.continueWatching,
                                posterOverrides: customContinuePosters,
                                backdropOverrides: customContinueBackdrops,
                                logoOverrides: mergedCWLogos,
                                includeLogos: includeLogos,
                                newEpisodeSeriesIds: viewModel.newEpisodeSeriesIds,
                                autoPlayTrailersOnFocus: autoPlayTrailersOnFocus,
                                zoomNamespace: activeZoomNamespace,
                                focusedItem: $focusedHomeItem,
                                requestedCardId: requestedHomeCardId,
                                focusRequestTick: homeFocusRequestTick,
                                isIsolatingFocusForRestore: suppressHeroFocus && (requestedHomeCardId?.hasPrefix("cw_") ?? false),
                                onCardFocused: { cardId in
                                    let wasAlreadyCW = activeHomeCardId?.hasPrefix("cw_") ?? false
                                    let wasProgrammaticRestore = suppressHeroFocus
                                    activeHomeCardId = cardId
                                    releaseHeroFocusSuppression()
                                    if !wasAlreadyCW && !wasProgrammaticRestore {
                                        withAnimation(reduceMotion ? nil : AuraMotion.verticalScrollCurve) {
                                            scrollProxy.scrollTo("home_row_cw", anchor: UnitPoint(x: 0.5, y: 0.16))
                                        }
                                    }
                                },
                                onPlayItem: { historyItem, forcePicker in
                                    let artworkKey = CustomArtwork.makeKey(tmdbId: historyItem.tmdbId, mediaType: historyItem.mediaType)
                                    let logoOverride = historyItem.mediaType == "series"
                                        ? (customSeriesLogos[historyItem.tmdbId] ?? viewModel.rowLogos["series_\(historyItem.tmdbId)"])
                                        : (customMovieLogos[historyItem.tmdbId] ?? viewModel.rowLogos["movie_\(historyItem.tmdbId)"])
                                    launchPlayback(
                                        HomePlaybackRequest(
                                            tmdbId: historyItem.tmdbId,
                                            mediaType: historyItem.mediaType,
                                            title: historyItem.title,
                                            overview: "",
                                            posterPath: historyItem.posterPath,
                                            backdropPath: customContinueBackdrops[artworkKey] ?? historyItem.backdropPath,
                                            logoPath: logoOverride,
                                            seasonNumber: historyItem.seasonNumber,
                                            episodeNumber: historyItem.episodeNumber,
                                            episodeTitle: historyItem.episodeTitle,
                                            episodeStillPath: historyItem.episodeStillPath,
                                            resumeFrom: forcePicker ? historyItem.currentTime : historyItem.currentTime
                                        ),
                                        forcePicker: forcePicker
                                    )
                                },
                                onRemoveItem: { historyItem in
                                    viewModel.removeFromContinueWatching(historyItem, context: modelContext)
                                },
                                onMarkWatched: { historyItem in
                                    viewModel.markContinueWatchingAsWatched(historyItem, context: modelContext)
                                }
                            )
                            .id("home_row_cw")

                            // Pre-materialize the first two shelves eagerly (TV Shows & Movies) outside LazyVStack
                            // so the very first downward press from the 1080pt Hero glides smoothly without cold-start layout hitch.
                            let eagerRows = Array(visibleLayoutRows.prefix(2))
                            let eagerRowIDs = Set(eagerRows.map(\.id))
                            ForEach(Array(eagerRows.enumerated()), id: \.element.id) { rowIndex, eagerRow in
                                homeShelfView(for: eagerRow, catalogsByConfigID: catalogsByConfigID, zoomNamespace: activeZoomNamespace)
                                    .id("home_row_\(eagerRow.id)")
                                    .onAppear {
                                        viewModel.prefetchVerticalRowsAhead(
                                            currentRowIndex: rowIndex,
                                            visibleRows: visibleLayoutRows,
                                            catalogsByConfigID: catalogsByConfigID,
                                            customMovieBackdrops: customMovieBackdrops,
                                            customSeriesBackdrops: customSeriesBackdrops
                                        )
                                    }
                            }
                            .disabled(suppressHeroFocus && (requestedHomeCardId?.hasPrefix("cw_") ?? false))

                            // Ordered, Renameable, Hideable Built-In & JSON Addon Shelves
                            LazyVStack(alignment: .leading, spacing: AuraDesignMetrics.homeSectionSpacing) {
                                ForEach(Array(visibleLayoutRows.enumerated()), id: \.element.id) { rowIndex, row in
                                    if !eagerRowIDs.contains(row.id) {
                                        homeShelfView(for: row, catalogsByConfigID: catalogsByConfigID, zoomNamespace: activeZoomNamespace)
                                            .id("home_row_\(row.id)")
                                            .onAppear {
                                                viewModel.prefetchVerticalRowsAhead(
                                                    currentRowIndex: rowIndex,
                                                    visibleRows: visibleLayoutRows,
                                                    catalogsByConfigID: catalogsByConfigID,
                                                    customMovieBackdrops: customMovieBackdrops,
                                                    customSeriesBackdrops: customSeriesBackdrops
                                                )
                                            }
                                    }
                                }
                            }
                            .disabled(suppressHeroFocus && (requestedHomeCardId?.hasPrefix("cw_") ?? false))

                            Spacer().frame(height: AuraDesignMetrics.homeBottomMargin)
                        }
                        .padding(.top, isAmbientHeroAtTop ? 0 : AuraDesignMetrics.catalogHeaderTopPadding)
                    }
                    .scrollClipDisabled()
                    .onScrollGeometryChange(for: CGFloat.self) { geometry in
                        let offset = max(0, geometry.contentOffset.y + geometry.contentInsets.top)
                        let normalized = min(max(offset / 420.0, 0.0), 1.0)
                        return (normalized * 60.0).rounded() / 60.0
                    } action: { _, newProgress in
                        heroScrollProgress = newProgress
                    }
                    .ignoresSafeArea(.container, edges: isAmbientHeroAtTop ? [.top, .bottom, .horizontal] : .horizontal)
                    .focusScope(homeFocusNamespace)
                    .defaultFocus($focusedHomeItem, resolvedDefaultFocusTarget)
                    .task(id: viewModel.continueWatching.first?.tmdbId) {
                        if let remembered = AuraNavigationMemory.shared.lastFocusedId(for: "Home"),
                           remembered != "home_hero",
                           !didApplyInitialDebugFocus {
                            let hasCWMatch = remembered.hasPrefix("cw_") && viewModel.continueWatching.contains(where: { "cw_\($0.mediaType)_\($0.tmdbId)" == remembered })
                            if hasCWMatch || !remembered.hasPrefix("cw_") {
                                didApplyInitialDebugFocus = true
                                let scrollId = rowScrollId(for: remembered)
                                restoreFocusToShelfCard(targetId: remembered, scrollId: scrollId, scrollProxy: scrollProxy)
                                return
                            }
                        }
                        #if DEBUG
                        guard !didApplyInitialDebugFocus,
                              Self.debugHomeFocusArgument == "cw",
                              !viewModel.continueWatching.isEmpty else { return }
                        didApplyInitialDebugFocus = true
                        let targetId = viewModel.continueWatching.contains(where: { "cw_\($0.mediaType)_\($0.tmdbId)" == "cw_movie_37724" })
                            ? "cw_movie_37724"
                            : "cw_\(viewModel.continueWatching[0].mediaType)_\(viewModel.continueWatching[0].tmdbId)"
                        restoreFocusToShelfCard(targetId: targetId, scrollId: "home_row_cw", scrollProxy: scrollProxy)
                        #endif
                    }
                    .task(id: viewModel.trendingMovies.first?.id) {
                        #if DEBUG
                        guard !didApplyInitialDebugFocus,
                              Self.debugHomeFocusArgument == "landscape",
                              !viewModel.trendingMovies.isEmpty else { return }
                        didApplyInitialDebugFocus = true
                        let target = "home_movie_\(viewModel.trendingMovies.first?.id ?? 37724)"
                        restoreFocusToShelfCard(targetId: target, scrollId: "home_row_\(HomeCatalogRowConfig.moviesID)", scrollProxy: scrollProxy)
                        #endif
                    }
                    .onChange(of: navMemory.restoreTick(for: "Home")) { _, _ in
                        guard let focusTarget = AuraNavigationMemory.shared.lastFocusedId(for: "Home") else { return }
                        if focusTarget == "home_hero" {
                            suppressHeroFocus = false
                            withAnimation(reduceMotion ? nil : AuraMotion.verticalScrollCurve) {
                                scrollProxy.scrollTo("home_top_anchor", anchor: .top)
                            }
                        } else {
                            let scrollTarget = rowScrollId(for: focusTarget)
                            restoreFocusToShelfCard(targetId: focusTarget, scrollId: scrollTarget, scrollProxy: scrollProxy)
                        }
                    }
                    .onChange(of: focusedHomeItem) { oldId, newId in
                        handleHomeFocusChange(from: oldId, to: newId)
                    }
                    .background {
                        TvOSPlayLongPressBridge(isEnabled: true) {
                            handleHomeLongPress()
                        }
                    }
                }
            }
        }
        .onAppear {
            if suppressHeroFocus {
                scheduleHeroFocusFailsafe()
            }
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-previewCatalogSeed") {
                if !ProcessInfo.processInfo.arguments.contains("-emptyContinueWatching") {
                    ScreenshotPreviewStoreFactory.seedHomeContinueWatchingIfNeeded(context: modelContext)
                }
                viewModel.applyDebugCatalogPreviewIfEmpty(context: modelContext)
            }
            #endif
            if let settings = settingsList.first,
               !settings.showHomeTVShowsRow || !settings.showHomeMoviesRow || !settings.homeRowOrder.isEmpty {
                layoutStore.applyPreferences(
                    showTVShows: settings.showHomeTVShowsRow,
                    showMovies: settings.showHomeMoviesRow,
                    orderedIds: settings.homeRowOrder,
                    loadedCatalogs: viewModel.addonCatalogs
                )
            }
            viewModel.pruneHiddenBuiltInRows(
                showTVShows: layoutStore.showTVShowsRow,
                showMovies: layoutStore.showMoviesRow
            )
        }
        .task {
            await viewModel.loadAll(context: modelContext)
            _ = layoutStore.sync(with: viewModel.addonCatalogs)
        }
        .onChange(of: layoutStore.revision) { _, _ in
            viewModel.pruneHiddenBuiltInRows(
                showTVShows: layoutStore.showTVShowsRow,
                showMovies: layoutStore.showMoviesRow
            )
            if (layoutStore.showTVShowsRow && viewModel.trendingSeries.isEmpty)
                || (layoutStore.showMoviesRow && viewModel.trendingMovies.isEmpty) {
                Task {
                    await viewModel.loadAll(context: modelContext, force: false)
                }
            }
        }
        .onChange(of: AIOStreamsService.shared.addonsRevision) { _, _ in
            Task {
                await viewModel.refreshAddonCatalogs(force: true)
                _ = layoutStore.sync(with: viewModel.addonCatalogs)
            }
        }
        .onChange(of: viewModel.addonCatalogs) { _, catalogs in
            _ = layoutStore.sync(with: catalogs)
        }
        .task(id: artworkOverrides.contains(where: { $0.multipleArtworkEnabled })) {
            guard artworkOverrides.contains(where: { $0.multipleArtworkEnabled }) else { return }
            while !Task.isCancelled {
                artworkDate = Date()
                do { try await Task.sleep(for: .seconds(5)) } catch { return }
            }
        }
        .refreshable {
            await viewModel.refresh(context: modelContext)
        }
        .onDisappear {
            AppThemeCoordinator.shared.clearHomePreview()
            viewModel.stopPrefetchingHomeImages()
        }
        .fullScreenCover(isPresented: $showHomePlayer) {
            if let playerVM = homePlayerViewModel {
                PlayerView(viewModel: playerVM)
            }
        }
        .onChange(of: showHomePlayer) { _, showing in
            if !showing {
                homeStreamFetchTask?.cancel()
                homePlayerViewModel = nil
                viewModel.loadContinueWatching(context: modelContext)
                viewModel.loadWatchedState(context: modelContext)
            }
        }
        .fullScreenCover(isPresented: $showHomeStreamPicker, onDismiss: {
            if !pendingHomePlayerPresentation {
                homeStreamFetchTask?.cancel()
            } else {
                pendingHomePlayerPresentation = false
                DispatchQueue.main.async {
                    showHomePlayer = true
                }
            }
        }) {
            let req = pendingHomePlaybackRequest
            let episodeBadge = (req?.mediaType == "series" && req?.seasonNumber != nil && req?.episodeNumber != nil)
                ? "S\(req!.seasonNumber!) · E\(req!.episodeNumber!)"
                : nil
            let subtitleText: String? = {
                guard let req else { return nil }
                if req.mediaType == "series", let s = req.seasonNumber, let e = req.episodeNumber {
                    return "\(req.title) · S\(s):E\(e)"
                }
                return req.title
            }()
            StreamPickerSheet(
                title: req?.title ?? "Streams",
                streams: StreamAutoSelector.rankedCandidates(from: homeAvailableStreams, includeIncompatibleDVFallback: true),
                selectedStream: homeSelectedStream,
                isLoadingMore: isLoadingMoreHomeStreams || isLoadingHomeStreams,
                subtitle: subtitleText,
                mediaType: req?.mediaType ?? "movie",
                tmdbId: req?.tmdbId,
                backdropPath: req?.backdropPath ?? req?.episodeStillPath,
                posterPath: req?.posterPath,
                logoPath: req?.logoPath,
                contextBadgeText: episodeBadge,
                errorMessage: homeStreamPickerError,
                onRetry: {
                    if let req {
                        launchPlayback(req, forcePicker: true)
                    }
                },
                onSelect: { stream in
                    homeStreamFetchTask?.cancel()
                    homeStreamPickerError = nil
                    homeSelectedStream = stream
                    guard let request = pendingHomePlaybackRequest,
                          let urlString = stream.url,
                          let url = URL(string: urlString) else { return }
                    startHomePlayerWithResolvedStream(request: request, stream: stream, url: url)
                },
                onDismiss: {
                    homeStreamFetchTask?.cancel()
                    homeStreamPickerError = nil
                    pendingHomePlayerPresentation = false
                    showHomeStreamPicker = false
                }
            )
        }
        .alert("Stream Unavailable", isPresented: .init(
            get: { homeStreamError != nil },
            set: { if !$0 { homeStreamError = nil } }
        )) {
            Button("OK", role: .cancel) { homeStreamError = nil }
        } message: {
            Text(homeStreamError ?? "No streams available.")
        }
    }

    @ViewBuilder
    private func homeShelfView(
        for row: HomeCatalogRowConfig,
        catalogsByConfigID: [String: LoadedAddonCatalog],
        zoomNamespace: Namespace.ID?
    ) -> some View {
        if row.id == HomeCatalogRowConfig.tvShowsID {
            if !viewModel.trendingSeries.isEmpty {
                tvShowsShelf(title: row.effectiveTitle)
            }
        } else if row.id == HomeCatalogRowConfig.moviesID {
            if !viewModel.trendingMovies.isEmpty {
                moviesShelf(title: row.effectiveTitle)
            }
        } else if let catalog = catalogsByConfigID[row.id] {
            AddonCatalogShelfView(
                catalog: catalog,
                titleOverride: row.effectiveTitle,
                memoryTabKey: "Home",
                zoomNamespace: zoomNamespace,
                focusedItem: $focusedHomeItem
            )
        }
    }

    private func firstPopulatedShelfRow(
        in visibleRows: [HomeCatalogRowConfig],
        catalogsByConfigID: [String: LoadedAddonCatalog]
    ) -> HomeCatalogRowConfig? {
        for row in visibleRows {
            if row.id == HomeCatalogRowConfig.tvShowsID, !viewModel.trendingSeries.isEmpty {
                return row
            }
            if row.id == HomeCatalogRowConfig.moviesID, !viewModel.trendingMovies.isEmpty {
                return row
            }
            if let catalog = catalogsByConfigID[row.id], !catalog.items.isEmpty {
                return row
            }
        }
        return nil
    }

    private func moveFocusDownFromHero(
        scrollProxy: ScrollViewProxy,
        visibleRows: [HomeCatalogRowConfig],
        catalogsByConfigID: [String: LoadedAddonCatalog]
    ) {
        let target: (scrollId: String, focusId: String)? = {
            if let firstCW = viewModel.continueWatching.first {
                return ("home_row_cw", "cw_\(firstCW.mediaType)_\(firstCW.tmdbId)")
            }
            guard let firstRow = firstPopulatedShelfRow(in: visibleRows, catalogsByConfigID: catalogsByConfigID) else {
                return nil
            }
            if firstRow.id == HomeCatalogRowConfig.tvShowsID, let firstSeries = viewModel.trendingSeries.first {
                return ("home_row_\(firstRow.id)", "home_series_\(firstSeries.id)")
            }
            if firstRow.id == HomeCatalogRowConfig.moviesID, let firstMovie = viewModel.trendingMovies.first {
                return ("home_row_\(firstRow.id)", "home_movie_\(firstMovie.id)")
            }
            if let catalog = catalogsByConfigID[firstRow.id], let firstItem = catalog.items.first {
                return ("home_row_\(firstRow.id)", "addon_\(catalog.id)_\(firstItem.id)")
            }
            return nil
        }()

        guard let target else { return }
        restoreFocusToShelfCard(targetId: target.focusId, scrollId: target.scrollId, scrollProxy: scrollProxy)
    }

    private func handleHomeFocusChange(from oldId: String?, to newId: String?) {
        if autoPlayTrailersOnFocus, let oldId, oldId != newId {
            if oldId.hasPrefix("cw_movie_"), let tmdbId = Int(oldId.dropFirst("cw_movie_".count)) {
                AppThemeCoordinator.shared.onHomeCardBlurred(mediaType: "movie", tmdbId: tmdbId)
            } else if oldId.hasPrefix("cw_series_"), let tmdbId = Int(oldId.dropFirst("cw_series_".count)) {
                AppThemeCoordinator.shared.onHomeCardBlurred(mediaType: "series", tmdbId: tmdbId)
            } else if oldId.hasPrefix("home_movie_"), let tmdbId = Int(oldId.dropFirst("home_movie_".count)) {
                AppThemeCoordinator.shared.onHomeCardBlurred(mediaType: "movie", tmdbId: tmdbId)
            } else if oldId.hasPrefix("home_series_"), let tmdbId = Int(oldId.dropFirst("home_series_".count)) {
                AppThemeCoordinator.shared.onHomeCardBlurred(mediaType: "series", tmdbId: tmdbId)
            }
        }

        guard let newId else { return }

        if newId == "home_hero",
           AuraNavigationMemory.shared.shouldYieldInitialFocus(tab: "Home", currentItemId: "home_hero"),
           let pendingTarget = AuraNavigationMemory.shared.pendingFocusTarget(for: "Home") {
            focusedHomeItem = pendingTarget
            AuraNavigationMemory.shared.requestRestoreFocus(for: "Home")
            return
        }

        let scrollId = rowScrollId(for: newId)
        AuraNavigationMemory.shared.recordFocus(tab: "Home", itemId: newId, scrollId: scrollId)

        if newId == "home_hero" {
            if let currentHero = viewModel.spotlightItems.first {
                AppThemeCoordinator.shared.updateFocusedArtwork(
                    posterPath: currentHero.posterPath,
                    backdropPath: customMovieBackdrops[currentHero.id] ?? currentHero.backdropPath
                )
            }
        } else if newId.hasPrefix("cw_") {
            if let item = viewModel.continueWatching.first(where: { "cw_\($0.mediaType)_\($0.tmdbId)" == newId }) {
                let artworkKey = CustomArtwork.makeKey(tmdbId: item.tmdbId, mediaType: item.mediaType)
                AppThemeCoordinator.shared.onHomeCardFocused(
                    mediaType: item.mediaType,
                    tmdbId: item.tmdbId,
                    title: item.title,
                    overview: nil,
                    posterPath: item.posterPath,
                    backdropPath: customContinueBackdrops[artworkKey] ?? item.backdropPath ?? item.episodeStillPath,
                    releaseYear: nil,
                    voteAverage: nil,
                    autoPlayTrailers: autoPlayTrailersOnFocus
                )
            }
        } else if newId.hasPrefix("home_movie_"),
                  let tmdbId = Int(newId.dropFirst("home_movie_".count)),
                  let movie = viewModel.trendingMovies.first(where: { $0.id == tmdbId }) {
            AppThemeCoordinator.shared.onHomeCardFocused(
                mediaType: "movie",
                tmdbId: movie.id,
                title: movie.title,
                overview: movie.overview,
                posterPath: movie.posterPath,
                backdropPath: customMovieBackdrops[movie.id] ?? movie.backdropPath,
                releaseYear: movie.releaseDate.map { String($0.prefix(4)) },
                voteAverage: movie.voteAverage,
                autoPlayTrailers: autoPlayTrailersOnFocus
            )
        } else if newId.hasPrefix("home_series_"),
                  let tmdbId = Int(newId.dropFirst("home_series_".count)),
                  let series = viewModel.trendingSeries.first(where: { $0.id == tmdbId }) {
            AppThemeCoordinator.shared.onHomeCardFocused(
                mediaType: "series",
                tmdbId: series.id,
                title: series.name,
                overview: series.overview,
                posterPath: series.posterPath,
                backdropPath: customSeriesBackdrops[series.id] ?? series.backdropPath,
                releaseYear: series.firstAirDate.map { String($0.prefix(4)) },
                voteAverage: series.voteAverage,
                autoPlayTrailers: autoPlayTrailersOnFocus
            )
        }
    }

    private func rowScrollId(for cardId: String) -> String {
        if cardId == "home_hero" { return "home_top_anchor" }
        if cardId.hasPrefix("home_row_") { return cardId }
        if cardId.hasPrefix("cw_") { return "home_row_cw" }
        if cardId.hasPrefix("home_series_") { return "home_row_\(HomeCatalogRowConfig.tvShowsID)" }
        if cardId.hasPrefix("home_movie_") { return "home_row_\(HomeCatalogRowConfig.moviesID)" }
        return "home_row_cw"
    }

    private func releaseHeroFocusSuppression() {
        pendingShelfRestoreTask?.cancel()
        pendingShelfRestoreTask = nil
        heroFocusFailsafeTask?.cancel()
        heroFocusFailsafeTask = nil
        if suppressHeroFocus {
            suppressHeroFocus = false
        }
    }

    private func scheduleHeroFocusFailsafe() {
        heroFocusFailsafeTask?.cancel()
        heroFocusFailsafeTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(2800))
            guard !Task.isCancelled else { return }
            if suppressHeroFocus {
                suppressHeroFocus = false
            }
        }
    }

    private func restoreFocusToShelfCard(targetId: String, scrollId: String, scrollProxy: ScrollViewProxy) {
        pendingShelfRestoreTask?.cancel()
        requestedHomeCardId = targetId
        suppressHeroFocus = true
        scheduleHeroFocusFailsafe()
        pendingShelfRestoreTask = Task { @MainActor in
            // Use non-animated SwiftUI ScrollViewReader transactions so SwiftUI owns the scroll offset
            // and brings the target row cleanly inside 0...1080 before requesting focus. Retry briefly if
            // the row wasn't laid out yet on frame 0; cancelled immediately once onCardFocused fires.
            let retryDelaysMs: [Int] = [0, 120, 180]
            for delayMs in retryDelaysMs {
                if delayMs > 0 {
                    try? await Task.sleep(for: .milliseconds(delayMs))
                }
                guard !Task.isCancelled, suppressHeroFocus else { return }
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    scrollProxy.scrollTo(scrollId, anchor: .center)
                }
                await Task.yield()
                guard !Task.isCancelled, suppressHeroFocus else { return }
                focusedHomeItem = targetId
                homeFocusRequestTick &+= 1
            }
        }
    }

    private func handleHomeLongPress() {
        guard let focusedId = activeHomeCardId ?? focusedHomeItem else { return }
        if focusedId == "home_hero" {
            if autoPlayTrailersOnFocus, let preview = HeroTrailerPreviewStore.shared.heroTrailerPreview {
                launchPlaybackForPreview(preview, forcePicker: true)
            } else if let movie = viewModel.spotlightItems.first {
                launchPlayback(
                    HomePlaybackRequest(
                        tmdbId: movie.id,
                        mediaType: "movie",
                        title: movie.title,
                        overview: movie.overview ?? "",
                        posterPath: movie.posterPath,
                        backdropPath: customMovieBackdrops[movie.id] ?? movie.backdropPath,
                        logoPath: includeLogos ? (customMovieLogos[movie.id] ?? viewModel.spotlightLogos[movie.id]) : nil,
                        seasonNumber: nil,
                        episodeNumber: nil,
                        episodeTitle: nil,
                        episodeStillPath: nil,
                        resumeFrom: 0
                    ),
                    forcePicker: true
                )
            }
        } else if focusedId.hasPrefix("cw_"),
                  let historyItem = viewModel.continueWatching.first(where: { "cw_\($0.mediaType)_\($0.tmdbId)" == focusedId }) {
            let artworkKey = CustomArtwork.makeKey(tmdbId: historyItem.tmdbId, mediaType: historyItem.mediaType)
            let logoOverride = historyItem.mediaType == "series"
                ? (customSeriesLogos[historyItem.tmdbId] ?? viewModel.rowLogos["series_\(historyItem.tmdbId)"])
                : (customMovieLogos[historyItem.tmdbId] ?? viewModel.rowLogos["movie_\(historyItem.tmdbId)"])
            launchPlayback(
                HomePlaybackRequest(
                    tmdbId: historyItem.tmdbId,
                    mediaType: historyItem.mediaType,
                    title: historyItem.title,
                    overview: "",
                    posterPath: historyItem.posterPath,
                    backdropPath: customContinueBackdrops[artworkKey] ?? historyItem.backdropPath,
                    logoPath: includeLogos ? logoOverride : nil,
                    seasonNumber: historyItem.seasonNumber,
                    episodeNumber: historyItem.episodeNumber,
                    episodeTitle: historyItem.episodeTitle,
                    episodeStillPath: historyItem.episodeStillPath,
                    resumeFrom: historyItem.currentTime
                ),
                forcePicker: true
            )
        } else if focusedId.hasPrefix("home_movie_"),
                  let tmdbId = Int(focusedId.dropFirst("home_movie_".count)),
                  let selectedMovie = viewModel.trendingMovies.first(where: { $0.id == tmdbId }) {
            launchPlayback(
                HomePlaybackRequest(
                    tmdbId: selectedMovie.id,
                    mediaType: "movie",
                    title: selectedMovie.title,
                    overview: selectedMovie.overview ?? "",
                    posterPath: selectedMovie.posterPath,
                    backdropPath: customMovieBackdrops[selectedMovie.id] ?? selectedMovie.backdropPath,
                    logoPath: includeLogos ? (customMovieLogos[selectedMovie.id] ?? viewModel.rowLogos["movie_\(selectedMovie.id)"] ?? viewModel.spotlightLogos[selectedMovie.id]) : nil,
                    seasonNumber: nil,
                    episodeNumber: nil,
                    episodeTitle: nil,
                    episodeStillPath: nil,
                    resumeFrom: 0
                ),
                forcePicker: true
            )
        } else if focusedId.hasPrefix("home_series_"),
                  let tmdbId = Int(focusedId.dropFirst("home_series_".count)),
                  let selectedSeries = viewModel.trendingSeries.first(where: { $0.id == tmdbId }) {
            launchPlayback(
                HomePlaybackRequest(
                    tmdbId: selectedSeries.id,
                    mediaType: "series",
                    title: selectedSeries.name,
                    overview: selectedSeries.overview ?? "",
                    posterPath: selectedSeries.posterPath,
                    backdropPath: customSeriesBackdrops[selectedSeries.id] ?? selectedSeries.backdropPath,
                    logoPath: includeLogos ? (customSeriesLogos[selectedSeries.id] ?? viewModel.rowLogos["series_\(selectedSeries.id)"]) : nil,
                    seasonNumber: nil,
                    episodeNumber: nil,
                    episodeTitle: nil,
                    episodeStillPath: nil,
                    resumeFrom: 0
                ),
                forcePicker: true
            )
        }
    }

    private func launchPlaybackForPreview(_ preview: HomeFocusedTrailerPreview, forcePicker: Bool) {
        let historyMatch = viewModel.continueWatching.first(where: {
            $0.tmdbId == preview.tmdbId && $0.mediaType == preview.mediaType
        })
        let artworkKey = CustomArtwork.makeKey(tmdbId: preview.tmdbId, mediaType: preview.mediaType)
        let logoOverride = preview.mediaType == "series"
            ? (customSeriesLogos[preview.tmdbId] ?? viewModel.rowLogos["series_\(preview.tmdbId)"])
            : (customMovieLogos[preview.tmdbId] ?? viewModel.spotlightLogos[preview.tmdbId] ?? viewModel.rowLogos["movie_\(preview.tmdbId)"])

        launchPlayback(
            HomePlaybackRequest(
                tmdbId: preview.tmdbId,
                mediaType: preview.mediaType,
                title: preview.title,
                overview: preview.overview ?? "",
                posterPath: preview.posterPath,
                backdropPath: customContinueBackdrops[artworkKey] ?? preview.backdropPath,
                logoPath: includeLogos ? logoOverride : nil,
                seasonNumber: historyMatch?.seasonNumber,
                episodeNumber: historyMatch?.episodeNumber,
                episodeTitle: historyMatch?.episodeTitle,
                episodeStillPath: historyMatch?.episodeStillPath,
                resumeFrom: historyMatch?.currentTime ?? 0
            ),
            forcePicker: forcePicker
        )
    }

    private func launchPlayback(_ request: HomePlaybackRequest, forcePicker: Bool) {
        let externalName = settingsList.first?.externalPlayer ?? "Built-in AetherEngine"
        let historyMatch = viewModel.continueWatching.first(where: {
            $0.tmdbId == request.tmdbId && $0.mediaType == request.mediaType
        })
        let resolvedSeason = request.mediaType == "series" ? (request.seasonNumber ?? historyMatch?.seasonNumber ?? 1) : nil
        let resolvedEpisode = request.mediaType == "series" ? (request.episodeNumber ?? historyMatch?.episodeNumber ?? 1) : nil
        let resolvedResume = request.resumeFrom > 0 ? request.resumeFrom : (historyMatch?.currentTime ?? 0)
        let resolvedEpisodeTitle = request.episodeTitle ?? historyMatch?.episodeTitle
        let resolvedStillPath = request.episodeStillPath ?? historyMatch?.episodeStillPath

        let normalizedRequest = HomePlaybackRequest(
            tmdbId: request.tmdbId,
            mediaType: request.mediaType,
            title: request.title,
            overview: request.overview,
            posterPath: request.posterPath,
            backdropPath: request.backdropPath,
            logoPath: request.logoPath,
            seasonNumber: resolvedSeason,
            episodeNumber: resolvedEpisode,
            episodeTitle: resolvedEpisodeTitle,
            episodeStillPath: resolvedStillPath,
            resumeFrom: resolvedResume
        )

        if !forcePicker && autoPlayBestStreamEnabled && externalName == "Built-in AetherEngine" {
            let playerVM = PlayerViewModel()
            playerVM.loadSubtitleSettingsFromPreferences(context: modelContext)
            playerVM.configureForBackgroundResolution(
                title: normalizedRequest.title,
                overview: normalizedRequest.overview,
                backdropPath: normalizedRequest.backdropPath,
                posterPath: normalizedRequest.posterPath,
                logoPath: normalizedRequest.logoPath,
                tmdbId: normalizedRequest.tmdbId,
                mediaType: normalizedRequest.mediaType,
                seasonNumber: normalizedRequest.seasonNumber,
                episodeNumber: normalizedRequest.episodeNumber,
                episodeTitle: normalizedRequest.episodeTitle,
                episodeStillPath: normalizedRequest.episodeStillPath,
                resumeFrom: normalizedRequest.resumeFrom,
                onPlayNextEpisode: normalizedRequest.mediaType == "series" ? { ep in
                    showHomePlayer = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        launchPlayback(
                            HomePlaybackRequest(
                                tmdbId: normalizedRequest.tmdbId,
                                mediaType: "series",
                                title: normalizedRequest.title,
                                overview: normalizedRequest.overview,
                                posterPath: normalizedRequest.posterPath,
                                backdropPath: normalizedRequest.backdropPath,
                                logoPath: normalizedRequest.logoPath,
                                seasonNumber: ep.seasonNumber,
                                episodeNumber: ep.episodeNumber,
                                episodeTitle: ep.name,
                                episodeStillPath: ep.stillPath,
                                resumeFrom: 0
                            ),
                            forcePicker: false
                        )
                    }
                } : nil,
                onSelectRecommendedMovie: { rec in
                    showHomePlayer = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        launchPlayback(
                            HomePlaybackRequest(
                                tmdbId: rec.id,
                                mediaType: "movie",
                                title: rec.title,
                                overview: rec.overview ?? "",
                                posterPath: rec.posterPath,
                                backdropPath: customMovieBackdrops[rec.id] ?? rec.backdropPath,
                                logoPath: includeLogos ? (customMovieLogos[rec.id] ?? viewModel.rowLogos["movie_\(rec.id)"]) : nil,
                                seasonNumber: nil,
                                episodeNumber: nil,
                                episodeTitle: nil,
                                episodeStillPath: nil,
                                resumeFrom: 0
                            ),
                            forcePicker: false
                        )
                    }
                }
            )
            homePlayerViewModel = playerVM
            showHomePlayer = true
            playerVM.beginBackgroundStreamResolution(context: modelContext)

            if normalizedRequest.mediaType == "series", let seasonNum = normalizedRequest.seasonNumber, let epNum = normalizedRequest.episodeNumber {
                Task { @MainActor [weak playerVM] in
                    guard let seasonDetail = try? await TMDBService.shared.fetchSeasonDetails(
                        seriesId: normalizedRequest.tmdbId,
                        seasonNumber: seasonNum
                    ), let episodes = seasonDetail.episodes, let playerVM else { return }
                    playerVM.seasonEpisodes = episodes
                    if let matched = episodes.first(where: { $0.episodeNumber == epNum }) {
                        playerVM.episodeTitle = playerVM.episodeTitle ?? matched.name
                        playerVM.episodeStillPath = playerVM.episodeStillPath ?? matched.stillPath
                    }
                    playerVM.nextEpisode = episodes.first(where: {
                        $0.seasonNumber == seasonNum && $0.episodeNumber == epNum + 1
                    })
                }
            }
            return
        }

        // Manual stream picker path (or non-built-in external player)
        pendingHomePlaybackRequest = normalizedRequest
        homeAvailableStreams = []
        homeSelectedStream = nil
        homeResolvedImdbId = ""
        homeStreamError = nil
        homeStreamPickerError = nil
        isLoadingHomeStreams = true
        isLoadingMoreHomeStreams = true

        if forcePicker || !autoPlayBestStreamEnabled {
            showHomeStreamPicker = true
        }

        homeStreamFetchTask?.cancel()
        homeStreamFetchTask = Task { @MainActor in
            do {
                if normalizedRequest.mediaType == "series" {
                    let ext = try? await TMDBService.shared.fetchSeriesExternalIds(id: normalizedRequest.tmdbId)
                    homeResolvedImdbId = ext?.imdbId ?? ""
                    let s = normalizedRequest.seasonNumber ?? 1
                    let e = normalizedRequest.episodeNumber ?? 1
                    let pref = SeriesPlaybackPreferencesStore.load(seriesId: normalizedRequest.tmdbId)
                    let streams = try await AIOStreamsService.shared.fetchStreamsProgressiveForEpisode(
                        tmdbId: normalizedRequest.tmdbId,
                        season: s,
                        episode: e,
                        preferredQuality: pref?.preferredResolution ?? preferredQuality,
                        preferredProvider: pref?.preferredProvider
                    ) { partial, stillLoading in
                        guard !Task.isCancelled else { return }
                        homeAvailableStreams = partial
                        isLoadingHomeStreams = false
                        isLoadingMoreHomeStreams = stillLoading
                    }
                    guard !Task.isCancelled else { return }
                    homeAvailableStreams = streams
                    isLoadingHomeStreams = false
                    isLoadingMoreHomeStreams = false
                    if externalName != "Built-in AetherEngine" && !forcePicker,
                       let winner = StreamAutoSelector.selectBestStream(from: streams),
                       let urlString = winner.url,
                       let url = URL(string: urlString) {
                        startHomePlayerWithResolvedStream(request: normalizedRequest, stream: winner, url: url)
                    } else if streams.isEmpty {
                        if forcePicker {
                            homeStreamPickerError = nil
                        } else {
                            showHomeStreamPicker = false
                            homeStreamError = "No playable streams found for \(normalizedRequest.title)."
                        }
                    }
                } else {
                    let ext = try? await TMDBService.shared.fetchMovieExternalIds(id: normalizedRequest.tmdbId)
                    homeResolvedImdbId = ext?.imdbId ?? ""
                    let streams = try await AIOStreamsService.shared.fetchStreamsProgressiveForMovie(
                        tmdbId: normalizedRequest.tmdbId,
                        preferredQuality: preferredQuality
                    ) { partial, stillLoading in
                        guard !Task.isCancelled else { return }
                        homeAvailableStreams = partial
                        isLoadingHomeStreams = false
                        isLoadingMoreHomeStreams = stillLoading
                    }
                    guard !Task.isCancelled else { return }
                    homeAvailableStreams = streams
                    isLoadingHomeStreams = false
                    isLoadingMoreHomeStreams = false
                    if externalName != "Built-in AetherEngine" && !forcePicker,
                       let winner = StreamAutoSelector.selectBestStream(from: streams),
                       let urlString = winner.url,
                       let url = URL(string: urlString) {
                        startHomePlayerWithResolvedStream(request: normalizedRequest, stream: winner, url: url)
                    } else if streams.isEmpty {
                        if forcePicker {
                            homeStreamPickerError = nil
                        } else {
                            showHomeStreamPicker = false
                            homeStreamError = "No playable streams found for \(normalizedRequest.title)."
                        }
                    }
                }
            } catch is CancellationError {
                isLoadingHomeStreams = false
                isLoadingMoreHomeStreams = false
            } catch {
                isLoadingHomeStreams = false
                isLoadingMoreHomeStreams = false
                if forcePicker && showHomeStreamPicker {
                    homeStreamPickerError = error.localizedDescription
                } else {
                    homeStreamError = error.localizedDescription
                }
            }
        }
    }

    private func startHomePlayerWithResolvedStream(request: HomePlaybackRequest, stream: StremioStream, url: URL) {
        let externalName = settingsList.first?.externalPlayer ?? "Built-in AetherEngine"
        ExternalPlayerService.openExternalPlayerIfConfigured(
            playerName: externalName,
            streamURL: url,
            title: request.title
        ) { openedExternally in
            if openedExternally {
                showHomeStreamPicker = false
                return
            }

            let playerVM = PlayerViewModel()
            playerVM.configure(
                url: url,
                title: request.title,
                overview: request.overview,
                backdropPath: request.backdropPath,
                posterPath: request.posterPath,
                logoPath: request.logoPath,
                tmdbId: request.tmdbId,
                mediaType: request.mediaType,
                seasonNumber: request.seasonNumber,
                episodeNumber: request.episodeNumber,
                episodeTitle: request.episodeTitle,
                episodeStillPath: request.episodeStillPath,
                resumeFrom: request.resumeFrom,
                imdbId: homeResolvedImdbId,
                availableStreams: homeAvailableStreams,
                selectedStream: stream,
                onPlayNextEpisode: request.mediaType == "series" ? { ep in
                    showHomePlayer = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        launchPlayback(
                            HomePlaybackRequest(
                                tmdbId: request.tmdbId,
                                mediaType: "series",
                                title: request.title,
                                overview: request.overview,
                                posterPath: request.posterPath,
                                backdropPath: request.backdropPath,
                                logoPath: request.logoPath,
                                seasonNumber: ep.seasonNumber,
                                episodeNumber: ep.episodeNumber,
                                episodeTitle: ep.name,
                                episodeStillPath: ep.stillPath,
                                resumeFrom: 0
                            ),
                            forcePicker: false
                        )
                    }
                } : nil,
                onSelectRecommendedMovie: { rec in
                    showHomePlayer = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        launchPlayback(
                            HomePlaybackRequest(
                                tmdbId: rec.id,
                                mediaType: "movie",
                                title: rec.title,
                                overview: rec.overview ?? "",
                                posterPath: rec.posterPath,
                                backdropPath: customMovieBackdrops[rec.id] ?? rec.backdropPath,
                                logoPath: includeLogos ? (customMovieLogos[rec.id] ?? viewModel.rowLogos["movie_\(rec.id)"]) : nil,
                                seasonNumber: nil,
                                episodeNumber: nil,
                                episodeTitle: nil,
                                episodeStillPath: nil,
                                resumeFrom: 0
                            ),
                            forcePicker: false
                        )
                    }
                }
            )
            playerVM.loadSubtitleSettingsFromPreferences(context: modelContext)
            if request.mediaType == "series", let seasonNum = request.seasonNumber, let epNum = request.episodeNumber {
                Task { @MainActor [weak playerVM] in
                    guard let seasonDetail = try? await TMDBService.shared.fetchSeasonDetails(
                        seriesId: request.tmdbId,
                        seasonNumber: seasonNum
                    ), let episodes = seasonDetail.episodes, let playerVM else { return }
                    playerVM.seasonEpisodes = episodes
                    playerVM.nextEpisode = episodes.first(where: {
                        $0.seasonNumber == seasonNum && $0.episodeNumber == epNum + 1
                    })
                }
            }
            homePlayerViewModel = playerVM
            if showHomeStreamPicker {
                pendingHomePlayerPresentation = true
                showHomeStreamPicker = false
            } else {
                showHomePlayer = true
            }
        }
    }

    @ViewBuilder
    private func tvShowsShelf(title: String) -> some View {
        let seriesById = Dictionary(
            viewModel.trendingSeries.map { ("home_series_\($0.id)", $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let cardItems: [AuraParallaxCardItem] = viewModel.trendingSeries.map { series in
            let cardYear = series.firstAirDate.flatMap { $0.count >= 4 ? String($0.prefix(4)) : nil }
            let cardGenre = TMDBGenres.tvGenreNames(for: series.genreIds).first
            let subtitle = AuraMediaMetadataLineView.accessibleText(
                year: cardYear,
                rating: series.voteAverage,
                genre: cardGenre,
                fallbackText: "TV Series",
                placement: .afterYear
            )
            let candidateURLs = AuraArtworkURLBuilder.candidateURLs(
                paths: [customSeriesBackdrops[series.id] ?? series.backdropPath, series.posterPath],
                role: .shelfCard
            )
            return AuraParallaxCardItem(
                id: "home_series_\(series.id)",
                accessibilityId: "card-home-series-\(series.id)",
                accessibilityLabel: "\(series.name), \(subtitle)",
                accessibilityHint: "Opens series details",
                candidateURLs: candidateURLs,
                role: .shelfCard,
                cropAlignment: .top,
                placeholderIcon: "tv",
                title: series.name,
                subtitle: subtitle,
                logoPath: includeLogos ? (customSeriesLogos[series.id] ?? viewModel.rowLogos["series_\(series.id)"]) : nil,
                logoMediaType: includeLogos ? "series" : nil,
                logoTmdbId: includeLogos ? series.id : nil,
                overlaySpec: AuraParallaxCardOverlaySpec(
                    isWatched: viewModel.watchedSeriesIds.contains(series.id) && showWatchedIndicators
                )
            )
        }

        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .padding(.horizontal, AuraDesignMetrics.screenHorizontalInset)

            AuraCompositionalShelfView(
                items: cardItems,
                cardSize: AuraDesignMetrics.homeShelfCardSize,
                cornerRadius: AuraDesignMetrics.cardCornerRadius,
                spacing: AuraDesignMetrics.homeShelfCardSpacing,
                horizontalInset: AuraDesignMetrics.screenHorizontalInset,
                topInset: 18,
                bottomInset: 24,
                hasExternalCaption: true,
                preferredFocusItemId: requestedShelfFocusId(in: cardItems),
                focusRequestTick: homeFocusRequestTick &+ navMemory.restoreTick(for: "Home"),
                onSelect: { cardItem in
                    selectedHomeSeries = seriesById[cardItem.id]
                },
                onFocusItem: { cardItem in
                    activeHomeCardId = cardItem.id
                    releaseHeroFocusSuppression()
                    AuraNavigationMemory.shared.recordFocus(tab: "Home", itemId: cardItem.id, scrollId: "home_row_\(HomeCatalogRowConfig.tvShowsID)")
                },
                onContextMenu: { cardItem in
                    guard let selectedSeries = seriesById[cardItem.id] else { return [] }
                    return [
                        AuraCardMenuAction(title: "Play Best Stream", systemImage: "play.fill") {
                            launchPlayback(
                                HomePlaybackRequest(
                                    tmdbId: selectedSeries.id,
                                    mediaType: "series",
                                    title: selectedSeries.name,
                                    overview: selectedSeries.overview ?? "",
                                    posterPath: selectedSeries.posterPath,
                                    backdropPath: customSeriesBackdrops[selectedSeries.id] ?? selectedSeries.backdropPath,
                                    logoPath: includeLogos ? (customSeriesLogos[selectedSeries.id] ?? viewModel.rowLogos["series_\(selectedSeries.id)"]) : nil,
                                    seasonNumber: nil,
                                    episodeNumber: nil,
                                    episodeTitle: nil,
                                    episodeStillPath: nil,
                                    resumeFrom: 0
                                ),
                                forcePicker: false
                            )
                        },
                        AuraCardMenuAction(title: "Choose Stream Source...", systemImage: "list.bullet.rectangle") {
                            launchPlayback(
                                HomePlaybackRequest(
                                    tmdbId: selectedSeries.id,
                                    mediaType: "series",
                                    title: selectedSeries.name,
                                    overview: selectedSeries.overview ?? "",
                                    posterPath: selectedSeries.posterPath,
                                    backdropPath: customSeriesBackdrops[selectedSeries.id] ?? selectedSeries.backdropPath,
                                    logoPath: includeLogos ? (customSeriesLogos[selectedSeries.id] ?? viewModel.rowLogos["series_\(selectedSeries.id)"]) : nil,
                                    seasonNumber: nil,
                                    episodeNumber: nil,
                                    episodeTitle: nil,
                                    episodeStillPath: nil,
                                    resumeFrom: 0
                                ),
                                forcePicker: true
                            )
                        },
                        AuraCardMenuAction(title: "Refresh Library", systemImage: "arrow.clockwise") {
                            AuraLibraryRefreshCoordinator.shared.requestRefresh()
                        }
                    ]
                }
            )
            .focused($focusedHomeItem, equals: requestedShelfFocusId(in: cardItems) ?? cardItems.first?.id ?? "home_shelf_empty_tvshows")
        }
        .navigationDestination(item: $selectedHomeSeries) { series in
            SeriesDetailView(
                tmdbId: series.id,
                initialTitle: series.name,
                initialOverview: series.overview,
                initialPosterPath: series.posterPath,
                initialBackdropPath: customSeriesBackdrops[series.id] ?? series.backdropPath,
                initialLogoPath: includeLogos ? (customSeriesLogos[series.id] ?? viewModel.rowLogos["series_\(series.id)"]) : nil,
                initialYear: series.firstAirDate.flatMap { $0.count >= 4 ? String($0.prefix(4)) : nil },
                initialVoteAverage: series.voteAverage
            )
        }
    }

    @ViewBuilder
    private func moviesShelf(title: String) -> some View {
        let _ = ratingsNotifier.revision
        let movieById = Dictionary(
            viewModel.trendingMovies.map { ("home_movie_\($0.id)", $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let cardItems: [AuraParallaxCardItem] = viewModel.trendingMovies.map { movie in
            let cardYear = movie.releaseDate.flatMap { $0.count >= 4 ? String($0.prefix(4)) : nil }
            let cardGenre = TMDBGenres.movieGenreNames(for: movie.genreIds).first
            let resolvedMovieRating = MDBListService.shared.cachedMovieRating(
                tmdbId: movie.id,
                fallbackVoteAverage: movie.voteAverage
            )
            let subtitle = AuraMediaMetadataLineView.accessibleText(
                year: cardYear,
                rating: resolvedMovieRating?.value,
                ratingScale: resolvedMovieRating?.scale ?? .ten,
                genre: cardGenre,
                fallbackText: "Movie",
                placement: .afterYear
            )
            let candidateURLs = AuraArtworkURLBuilder.candidateURLs(
                paths: [customMovieBackdrops[movie.id] ?? movie.backdropPath, movie.posterPath],
                role: .shelfCard
            )
            return AuraParallaxCardItem(
                id: "home_movie_\(movie.id)",
                accessibilityId: "card-home-movie-\(movie.id)",
                accessibilityLabel: "\(movie.title), \(subtitle)",
                accessibilityHint: "Opens movie details",
                candidateURLs: candidateURLs,
                role: .shelfCard,
                cropAlignment: .top,
                placeholderIcon: "film",
                title: movie.title,
                subtitle: subtitle,
                logoPath: includeLogos ? (customMovieLogos[movie.id] ?? viewModel.rowLogos["movie_\(movie.id)"] ?? viewModel.spotlightLogos[movie.id]) : nil,
                logoMediaType: includeLogos ? "movie" : nil,
                logoTmdbId: includeLogos ? movie.id : nil,
                overlaySpec: AuraParallaxCardOverlaySpec(
                    isWatched: viewModel.watchedMovieIds.contains(movie.id) && showWatchedIndicators
                )
            )
        }

        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .padding(.horizontal, AuraDesignMetrics.screenHorizontalInset)

            AuraCompositionalShelfView(
                items: cardItems,
                cardSize: AuraDesignMetrics.homeShelfCardSize,
                cornerRadius: AuraDesignMetrics.cardCornerRadius,
                spacing: AuraDesignMetrics.homeShelfCardSpacing,
                horizontalInset: AuraDesignMetrics.screenHorizontalInset,
                topInset: 18,
                bottomInset: 24,
                hasExternalCaption: true,
                preferredFocusItemId: requestedShelfFocusId(in: cardItems),
                focusRequestTick: homeFocusRequestTick &+ navMemory.restoreTick(for: "Home"),
                onSelect: { cardItem in
                    selectedHomeMovie = movieById[cardItem.id]
                },
                onFocusItem: { cardItem in
                    activeHomeCardId = cardItem.id
                    releaseHeroFocusSuppression()
                    AuraNavigationMemory.shared.recordFocus(tab: "Home", itemId: cardItem.id, scrollId: "home_row_\(HomeCatalogRowConfig.moviesID)")
                },
                onContextMenu: { cardItem in
                    guard let selectedMovie = movieById[cardItem.id] else { return [] }
                    return [
                        AuraCardMenuAction(title: "Play Best Stream", systemImage: "play.fill") {
                            launchPlayback(
                                HomePlaybackRequest(
                                    tmdbId: selectedMovie.id,
                                    mediaType: "movie",
                                    title: selectedMovie.title,
                                    overview: selectedMovie.overview ?? "",
                                    posterPath: selectedMovie.posterPath,
                                    backdropPath: customMovieBackdrops[selectedMovie.id] ?? selectedMovie.backdropPath,
                                    logoPath: includeLogos ? (customMovieLogos[selectedMovie.id] ?? viewModel.rowLogos["movie_\(selectedMovie.id)"] ?? viewModel.spotlightLogos[selectedMovie.id]) : nil,
                                    seasonNumber: nil,
                                    episodeNumber: nil,
                                    episodeTitle: nil,
                                    episodeStillPath: nil,
                                    resumeFrom: 0
                                ),
                                forcePicker: false
                            )
                        },
                        AuraCardMenuAction(title: "Choose Stream Source...", systemImage: "list.bullet.rectangle") {
                            launchPlayback(
                                HomePlaybackRequest(
                                    tmdbId: selectedMovie.id,
                                    mediaType: "movie",
                                    title: selectedMovie.title,
                                    overview: selectedMovie.overview ?? "",
                                    posterPath: selectedMovie.posterPath,
                                    backdropPath: customMovieBackdrops[selectedMovie.id] ?? selectedMovie.backdropPath,
                                    logoPath: includeLogos ? (customMovieLogos[selectedMovie.id] ?? viewModel.rowLogos["movie_\(selectedMovie.id)"] ?? viewModel.spotlightLogos[selectedMovie.id]) : nil,
                                    seasonNumber: nil,
                                    episodeNumber: nil,
                                    episodeTitle: nil,
                                    episodeStillPath: nil,
                                    resumeFrom: 0
                                ),
                                forcePicker: true
                            )
                        },
                        AuraCardMenuAction(title: "Refresh Library", systemImage: "arrow.clockwise") {
                            AuraLibraryRefreshCoordinator.shared.requestRefresh()
                        }
                    ]
                }
            )
            .focused($focusedHomeItem, equals: requestedShelfFocusId(in: cardItems) ?? cardItems.first?.id ?? "home_shelf_empty_movies")
        }
        .onAppear {
            MDBListService.shared.prefetchMovieRatings(tmdbIds: viewModel.trendingMovies.map(\.id), limit: 12)
        }
        .onChange(of: viewModel.trendingMovies.map(\.id)) { _, ids in
            MDBListService.shared.prefetchMovieRatings(tmdbIds: ids, limit: 12)
        }
        .navigationDestination(item: $selectedHomeMovie) { movie in
            MovieDetailView(
                tmdbId: movie.id,
                initialTitle: movie.title,
                initialOverview: movie.overview,
                initialPosterPath: movie.posterPath,
                initialBackdropPath: customMovieBackdrops[movie.id] ?? movie.backdropPath,
                initialLogoPath: includeLogos ? (customMovieLogos[movie.id] ?? viewModel.rowLogos["movie_\(movie.id)"] ?? viewModel.spotlightLogos[movie.id]) : nil,
                initialYear: movie.releaseDate.flatMap { $0.count >= 4 ? String($0.prefix(4)) : nil },
                initialVoteAverage: movie.voteAverage
            )
        }
    }

    private func requestedShelfFocusId(in cardItems: [AuraParallaxCardItem]) -> String? {
        if let requestedHomeCardId,
           cardItems.contains(where: { $0.id == requestedHomeCardId }) {
            return requestedHomeCardId
        }
        if let remembered = AuraNavigationMemory.shared.lastFocusedId(for: "Home"),
           cardItems.contains(where: { $0.id == remembered }) {
            return remembered
        }
        if let active = focusedHomeItem,
           cardItems.contains(where: { $0.id == active }) {
            return active
        }
        return nil
    }
}

// MARK: - Shared Catalog JSON Addon Shelf & Destination Resolver

struct AddonCatalogShelfView: View {
    let catalog: LoadedAddonCatalog
    var titleOverride: String? = nil
    var memoryTabKey: String = "Home"
    var zoomNamespace: Namespace.ID? = nil
    var focusedItem: FocusState<String?>.Binding? = nil

    @State private var selectedAddonItem: StremioMetaPreview? = nil
    @State private var navMemory = AuraNavigationMemory.shared

    private var shelfCardSize: CGSize {
        memoryTabKey == "Home" ? AuraDesignMetrics.homeShelfCardSize : AuraDesignMetrics.landscapeCardSize
    }

    var body: some View {
        let targetCardSize = shelfCardSize
        let itemById = Dictionary(
            catalog.items.map { ("addon_\(catalog.id)_\($0.id)", $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let cardItems: [AuraParallaxCardItem] = catalog.items.map { item in
            let cardYear = item.releaseInfo ?? item.year
            let cardRating = item.imdbRating.flatMap(Double.init)
            let cardGenre = item.genres?.first
            let typeLabel = item.normalizedMediaType == "series" ? "Series" : "Movie"
            let subtitle = AuraMediaMetadataLineView.accessibleText(
                year: cardYear,
                rating: cardRating,
                genre: cardGenre,
                fallbackText: typeLabel,
                placement: .afterYear
            )
            let addonURLs = AuraArtworkURLBuilder.candidateURLs(
                paths: [item.background, item.poster],
                role: .shelfCard
            )
            return AuraParallaxCardItem(
                id: "addon_\(catalog.id)_\(item.id)",
                accessibilityId: "card-addon-\(catalog.id)-\(item.id)",
                accessibilityLabel: "\(item.displayName), \(subtitle)",
                accessibilityHint: "Opens details",
                candidateURLs: addonURLs,
                role: .shelfCard,
                cropAlignment: .top,
                placeholderIcon: item.normalizedMediaType == "series" ? "tv" : "film",
                title: item.displayName,
                subtitle: subtitle
            )
        }

        VStack(alignment: .leading, spacing: 6) {
            Text(titleOverride ?? catalog.catalogName)
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .padding(.horizontal, AuraDesignMetrics.screenHorizontalInset)

            AuraCompositionalShelfView(
                items: cardItems,
                cardSize: targetCardSize,
                cornerRadius: AuraDesignMetrics.cardCornerRadius,
                spacing: AuraDesignMetrics.homeShelfCardSpacing,
                horizontalInset: AuraDesignMetrics.screenHorizontalInset,
                topInset: 18,
                bottomInset: 24,
                hasExternalCaption: true,
                preferredFocusItemId: AuraNavigationMemory.shared.lastFocusedId(for: memoryTabKey),
                focusRequestTick: navMemory.restoreTick(for: memoryTabKey),
                onSelect: { cardItem in
                    selectedAddonItem = itemById[cardItem.id]
                },
                onFocusItem: { cardItem in
                    focusedItem?.wrappedValue = cardItem.id
                    AuraNavigationMemory.shared.recordFocus(tab: memoryTabKey, itemId: cardItem.id)
                },
                onContextMenu: { cardItem in
                    guard let item = itemById[cardItem.id], let tmdbId = item.tmdbIdIfAvailable else { return [] }
                    return [
                        AuraCardMenuAction(title: "Play Best Stream", systemImage: "play.fill") {
                            AuraNavigationMemory.shared.pendingContextNavigation = AuraContextNavigationTarget(
                                tmdbId: tmdbId,
                                mediaType: item.normalizedMediaType,
                                autoPlay: true,
                                forcePicker: false,
                                title: item.displayName
                            )
                        },
                        AuraCardMenuAction(title: "Choose Stream Source...", systemImage: "list.bullet.rectangle") {
                            AuraNavigationMemory.shared.pendingContextNavigation = AuraContextNavigationTarget(
                                tmdbId: tmdbId,
                                mediaType: item.normalizedMediaType,
                                autoPlay: true,
                                forcePicker: true,
                                title: item.displayName
                            )
                        }
                    ]
                }
            )
        }
        .navigationDestination(item: $selectedAddonItem) { item in
            CatalogItemDestinationView(item: item)
        }
    }
}

struct CatalogItemDestinationView: View {
    let item: StremioMetaPreview

    @State private var resolvedMovieId: Int?
    @State private var resolvedSeriesId: Int?
    @State private var isResolving: Bool = true

    var body: some View {
        let initPoster = item.poster
        let initBackdrop = item.background ?? item.poster
        let initYear = item.releaseInfo ?? item.year
        let initVote = item.imdbRating.flatMap(Double.init)

        Group {
            if let directId = item.tmdbIdIfAvailable {
                if item.normalizedMediaType == "series" {
                    SeriesDetailView(
                        tmdbId: directId,
                        initialTitle: item.displayName,
                        initialOverview: item.description,
                        initialPosterPath: initPoster,
                        initialBackdropPath: initBackdrop,
                        initialYear: initYear,
                        initialVoteAverage: initVote
                    )
                } else {
                    MovieDetailView(
                        tmdbId: directId,
                        initialTitle: item.displayName,
                        initialOverview: item.description,
                        initialPosterPath: initPoster,
                        initialBackdropPath: initBackdrop,
                        initialYear: initYear,
                        initialVoteAverage: initVote
                    )
                }
            } else if let movieId = resolvedMovieId {
                MovieDetailView(
                    tmdbId: movieId,
                    initialTitle: item.displayName,
                    initialOverview: item.description,
                    initialPosterPath: initPoster,
                    initialBackdropPath: initBackdrop,
                    initialYear: initYear,
                    initialVoteAverage: initVote
                )
            } else if let seriesId = resolvedSeriesId {
                SeriesDetailView(
                    tmdbId: seriesId,
                    initialTitle: item.displayName,
                    initialOverview: item.description,
                    initialPosterPath: initPoster,
                    initialBackdropPath: initBackdrop,
                    initialYear: initYear,
                    initialVoteAverage: initVote
                )
            } else if isResolving {
                ZStack {
                    Color.black.ignoresSafeArea()
                    VStack(spacing: 18) {
                        ProgressView().tint(.white)
                        Text("Loading \(item.displayName)...")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(AppPalette.textSecondary)
                    }
                }
            } else {
                AddonCustomMetaDetailView(item: item)
            }
        }
        .task(id: item.id) {
            if item.tmdbIdIfAvailable != nil {
                isResolving = false
                return
            }

            if let imdb = item.imdbIdIfAvailable,
               let found = try? await TMDBService.shared.findByIMDbId(imdb) {
                if item.normalizedMediaType == "series" {
                    if let tvId = found.tvResults?.first?.id {
                        resolvedSeriesId = tvId
                        isResolving = false
                        return
                    }
                    if let mvId = found.movieResults?.first?.id {
                        resolvedMovieId = mvId
                        isResolving = false
                        return
                    }
                } else {
                    if let mvId = found.movieResults?.first?.id {
                        resolvedMovieId = mvId
                        isResolving = false
                        return
                    }
                    if let tvId = found.tvResults?.first?.id {
                        resolvedSeriesId = tvId
                        isResolving = false
                        return
                    }
                }
            }

            if let searchResp = try? await TMDBService.shared.searchMulti(query: item.displayName, page: 1) {
                let targetType = item.normalizedMediaType == "series" ? "tv" : "movie"
                if let match = searchResp.results.first(where: { $0.mediaType == targetType })
                    ?? searchResp.results.first(where: { $0.mediaType == "movie" || $0.mediaType == "tv" }) {
                    if match.mediaType == "tv" {
                        resolvedSeriesId = match.id
                    } else {
                        resolvedMovieId = match.id
                    }
                }
            }

            isResolving = false
        }
    }
}

struct AddonCustomMetaDetailView: View {
    let item: StremioMetaPreview

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var settingsList: [AppSettings]

    @State private var meta: StremioMeta?
    @State private var metaSourceName: String?
    @State private var availableStreams: [StremioStream] = []
    @State private var selectedStream: StremioStream?
    @State private var isLoadingStreams = false
    @State private var isLoadingMoreStreams = false
    @State private var showStreamPicker = false
    @State private var showPlayer = false
    @State private var pendingPlayerPresentation = false
    @State private var streamError: String?
    @State private var playerViewModel = PlayerViewModel()
    @FocusState private var playFocused: Bool
    @FocusState private var streamsFocused: Bool

    private var displayTitle: String {
        meta?.name ?? item.displayName
    }

    private var effectiveBackdrop: String? {
        meta?.background ?? item.background ?? meta?.poster ?? item.poster
    }

    private var effectiveOverview: String {
        meta?.description ?? item.description ?? ""
    }

    private var metadataLineText: String {
        let yearOrRelease = meta?.releaseInfo ?? item.releaseInfo ?? item.year
        let runtimeText = meta?.runtime
        let genresArray = meta?.genres ?? item.genres
        let genresText = genresArray?.prefix(3).joined(separator: ", ")
        let rawParts: [String?] = [yearOrRelease, runtimeText, genresText, metaSourceName]
        let cleanParts: [String] = rawParts.compactMap { part in
            guard let part, !part.isEmpty else { return nil }
            return part
        }
        return cleanParts.joined(separator: " · ")
    }

    private var isStreamErrorPresented: Binding<Bool> {
        Binding(
            get: { streamError != nil },
            set: { if !$0 { streamError = nil } }
        )
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Color.black.ignoresSafeArea()
            backdropLayer
            heroContentLayer
        }
        .onExitCommand {
            if !showPlayer && !showStreamPicker {
                dismiss()
            }
        }
        .task {
            playFocused = true
            let type = item.type ?? item.normalizedMediaType
            if let fetched = await AIOStreamsService.shared.fetchMetaFromEnabledAddons(type: type, stremioId: item.id) {
                self.meta = fetched.meta
                self.metaSourceName = fetched.addonName
            }
        }
        .fullScreenCover(isPresented: $showStreamPicker, onDismiss: {
            if pendingPlayerPresentation {
                pendingPlayerPresentation = false
                showPlayer = true
            }
        }) {
            streamPickerSheetContent
        }
        .fullScreenCover(isPresented: $showPlayer) {
            PlayerView(viewModel: playerViewModel)
        }
        .alert("Streams", isPresented: isStreamErrorPresented) {
            Button("OK", role: .cancel) { streamError = nil }
        } message: {
            Text(streamError ?? "")
        }
    }

    private var streamPickerSheetContent: some View {
        StreamPickerSheet(
            title: displayTitle,
            streams: availableStreams,
            selectedStream: selectedStream,
            isLoadingMore: isLoadingMoreStreams,
            mediaType: item.normalizedMediaType,
            backdropPath: effectiveBackdrop,
            posterPath: meta?.poster ?? item.poster,
            logoPath: meta?.logo,
            metadataText: metadataLineText.isEmpty ? nil : metadataLineText,
            onRetry: {
                fetchStreams(forcePicker: true)
            },
            onSelect: { stream in
                isLoadingMoreStreams = false
                selectedStream = stream
                if let urlString = stream.url, let url = URL(string: urlString) {
                    launchPlayer(url: url, stream: stream)
                }
            },
            onDismiss: {
                isLoadingStreams = false
                isLoadingMoreStreams = false
                pendingPlayerPresentation = false
                showStreamPicker = false
            }
        )
    }

    @ViewBuilder
    private var backdropLayer: some View {
        if let backdropStr = effectiveBackdrop,
           let backdropURL = AuraArtworkURLBuilder.primaryURL(path: backdropStr, role: .detailBackdrop) {
            AuraCachedImage(url: backdropURL, role: .detailBackdrop, targetSize: CGSize(width: 1920, height: 1080)) { image in
                image
                    .resizable()
                    .scaledToFill()
                    .ignoresSafeArea()
            } placeholder: {
                AppPalette.charcoalDeep.ignoresSafeArea()
            }
            .overlay(
                LinearGradient(
                    colors: [Color.black.opacity(0.92), Color.black.opacity(0.55), Color.black.opacity(0.25)],
                    startPoint: .bottomLeading,
                    endPoint: .topTrailing
                )
                .ignoresSafeArea()
            )
        }
    }

    private var heroContentLayer: some View {
        VStack(alignment: .leading, spacing: 22) {
            Spacer()

            Text(displayTitle)
                .font(.title2.weight(.bold))
                .foregroundStyle(.white)
                .lineLimit(2)

            if !metadataLineText.isEmpty {
                Text(metadataLineText)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AppPalette.textSecondary)
            }

            if !effectiveOverview.isEmpty {
                Text(effectiveOverview)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.86))
                    .lineLimit(4)
                    .frame(maxWidth: 860, alignment: .leading)
            }

            actionButtonsRow
        }
        .padding(.horizontal, 80)
        .padding(.bottom, 84)
    }

    private var actionButtonsRow: some View {
        AuraNativeGlassActionGroup(spacing: 18) {
            AuraNativeCapsuleButton(
                title: isLoadingStreams ? "Loading Streams..." : "Play",
                systemImage: AuraSymbols.play
            ) {
                fetchStreams(forcePicker: false)
            }
            .focused($playFocused)
            .accessibilityLabel(isLoadingStreams ? "Loading Streams" : "Play \(displayTitle)")
            .accessibilityHint("Starts playback")

            AuraNativeCapsuleButton(title: "Streams") {
                fetchStreams(forcePicker: true)
            }
            .focused($streamsFocused)
            .accessibilityLabel("Choose Streams")
            .accessibilityHint("Opens available streams for \(displayTitle)")
        }
    }

    private func fetchStreams(forcePicker: Bool) {
        let stremioType = item.type ?? item.normalizedMediaType
        Task {
            isLoadingStreams = !forcePicker
            isLoadingMoreStreams = true
            streamError = nil
            availableStreams = []
            if forcePicker {
                showStreamPicker = true
            }
            do {
                let streams = try await AIOStreamsService.shared.fetchStreamsProgressive(
                    type: stremioType,
                    stremioId: item.id
                ) { partial, stillLoading in
                    availableStreams = partial
                    isLoadingMoreStreams = stillLoading
                }
                isLoadingStreams = false
                isLoadingMoreStreams = false
                availableStreams = streams
                if streams.isEmpty {
                    streamError = "No streams found for \(displayTitle)."
                } else if !forcePicker,
                          streams.count == 1,
                          let chosen = streams.first,
                          let urlString = chosen.url,
                          let url = URL(string: urlString) {
                    selectedStream = chosen
                    launchPlayer(url: url, stream: chosen)
                } else {
                    selectedStream = streams.first
                    showStreamPicker = true
                }
            } catch {
                isLoadingStreams = false
                isLoadingMoreStreams = false
                streamError = error.localizedDescription
            }
        }
    }

    private func launchPlayer(url: URL, stream: StremioStream) {
        let playerVM = PlayerViewModel()
        playerVM.configure(
            url: url,
            title: displayTitle,
            overview: effectiveOverview,
            backdropPath: effectiveBackdrop,
            posterPath: meta?.poster ?? item.poster,
            logoPath: meta?.logo,
            tmdbId: abs(item.id.hashValue),
            mediaType: item.normalizedMediaType,
            imdbId: item.id,
            availableStreams: availableStreams,
            selectedStream: stream
        )
        playerVM.loadSubtitleSettingsFromPreferences(context: modelContext)
        playerViewModel = playerVM
        if showStreamPicker {
            pendingPlayerPresentation = true
            showStreamPicker = false
        } else {
            showPlayer = true
        }
    }
}
