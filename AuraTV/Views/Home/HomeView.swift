import SwiftUI
import SwiftData
import UIKit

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
    @State private var selectedHomeCW: ContinueWatchingCardSnapshot?
    @State private var selectedHomeAddon: StremioMetaPreview?
    @State private var selectedHeroDestination: AuraHeroNavDestination?
    @State private var resolvedHeroArtworkState: AuraArtworkResolvedState?
    @FocusState private var focusedHomeItem: String?
    @State private var didApplyInitialDebugFocus = false
    @State private var suppressHeroFocus: Bool = HomeView.shouldSuppressInitialHeroFocus
    @State private var requestedHomeCardId: String? = HomeView.initialRequestedCardIdFromArguments
    @State private var homeFocusRequestTick: Int = 0
    @State private var homeDownFromHeroTick: Int = 0
    @State private var heroFocusFailsafeTask: Task<Void, Never>? = nil
    @State private var scrollStateBox = AuraHomeScrollStateBox()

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

    private var dolbyVisionEnabled: Bool {
        settingsList.first?.dolbyVisionEnabled ?? true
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

    private var homeCanvasColor: Color {
        backgroundStyle == AuraBackgroundStyle.oledBlack.rawValue
            ? Color.black
            : AuraColorSystem.charcoalCanvas
    }

    var body: some View {
        ZStack {
            AuraDynamicBackgroundView(
                styleSetting: backgroundStyle,
                fallbackBackdropURL: homeFallbackBackdropURL,
                baseCanvas: homeCanvasColor
            )

            if viewModel.isLoading && !viewModel.hasAnyHomeContent {
                ProgressView()
                    .scaleEffect(1.5)
                    .tint(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .focusable()
                    .onMoveCommand { direction in
                        if direction == .left {
                            AuraNavigationMemory.shared.requestOpenSidebar()
                        }
                    }
            } else if !viewModel.hasAnyHomeContent {
                ContentUnavailableView {
                    Label(
                        viewModel.error != nil ? "Unable to Load Home" : "No Content Available",
                        systemImage: viewModel.error != nil ? "wifi.exclamationmark" : "tv"
                    )
                } description: {
                    Text(viewModel.error ?? "Check your network connection or TMDB / addon settings and try again.")
                } actions: {
                    AuraFocusableButton {
                        Task {
                            await viewModel.loadAll(context: modelContext, force: true)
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
                    .accessibilityIdentifier("home-retry-button")
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .onMoveCommand { direction in
                    if direction == .left {
                        AuraNavigationMemory.shared.requestOpenSidebar()
                    }
                }
            } else {
                let _ = ratingsNotifier.revision
                let resolvedLayoutRows = layoutStore.resolvedRows(loadedCatalogs: viewModel.addonCatalogs)
                let visibleLayoutRows = resolvedLayoutRows.filter(\.isVisible)
                let catalogsByConfigID = Dictionary(
                    viewModel.addonCatalogs.map { ($0.homeConfigID, $0) },
                    uniquingKeysWith: { first, _ in first }
                )
                let activeZoomNamespace = resolvedZoomNamespace
                let cwHistoryById = Dictionary(
                    viewModel.continueWatching.map { ("cw_\($0.mediaType)_\($0.tmdbId)", $0) },
                    uniquingKeysWith: { first, _ in first }
                )
                let seriesById = Dictionary(
                    viewModel.trendingSeries.map { ("home_series_\($0.id)", $0) },
                    uniquingKeysWith: { first, _ in first }
                )
                let movieById = Dictionary(
                    viewModel.trendingMovies.map { ("home_movie_\($0.id)", $0) },
                    uniquingKeysWith: { first, _ in first }
                )
                let addonItemsById: [String: StremioMetaPreview] = {
                    var map: [String: StremioMetaPreview] = [:]
                    for catalog in viewModel.addonCatalogs {
                        for item in catalog.items {
                            map["addon_\(catalog.id)_\(item.id)"] = item
                        }
                    }
                    return map
                }()
                let shelfSections = buildHomeShelfSections(
                    visibleLayoutRows: visibleLayoutRows,
                    catalogsByConfigID: catalogsByConfigID
                )
                let ambientHeroHeight: CGFloat = 1078
                let heroView = SpotlightCarouselView(
                    items: viewModel.spotlightItems,
                    style: heroStyle,
                    logos: viewModel.spotlightLogos.merging(customMovieLogos) { _, custom in custom },
                    runtimes: viewModel.spotlightRuntimes,
                    certifications: viewModel.spotlightCertifications,
                    ratings: viewModel.spotlightRatings,
                    customBackdrops: customMovieBackdrops,
                    showLogos: includeLogos,
                    autoPlayTrailersOnFocus: autoPlayTrailersOnFocus,
                    scrollProgress: 0,
                    ambientHeroHeight: ambientHeroHeight,
                    zoomNamespace: activeZoomNamespace,
                    allowsFocus: !suppressHeroFocus && !AuraNavigationMemory.shared.shouldYieldInitialFocus(tab: "Home", currentItemId: "home_hero"),
                    shouldPauseAutoRotation: { [scrollStateBox] in
                        scrollStateBox.isScrolledBelowHero
                    },
                    embedArtworkProbe: false,
                    focusedItem: $focusedHomeItem,
                    onHeroFocusChanged: { focused in
                        if focused {
                            scrollStateBox.activeHomeCardId = "home_hero"
                            AuraNavigationMemory.shared.setTabScrolledDown(false, for: "Home")
                            if let currentHero = viewModel.spotlightItems.first {
                                AppThemeCoordinator.shared.updateFocusedArtwork(
                                    posterPath: currentHero.posterPath,
                                    backdropPath: customMovieBackdrops[currentHero.id] ?? currentHero.backdropPath
                                )
                            }
                        }
                    },
                    onMoveDownFromHero: {
                        homeDownFromHeroTick &+= 1
                    },
                    onResolvedHeroArtworkState: { state in
                        if resolvedHeroArtworkState != state {
                            resolvedHeroArtworkState = state
                        }
                    },
                    onSelectHeroDestination: { dest in
                        selectedHeroDestination = dest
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

                GeometryReader { homeGeo in
                    AuraUnifiedHomeCollectionView(
                        hasHero: shouldRenderHeroCarousel,
                        isAmbientHero: isAmbientHeroAtTop,
                        heroHeight: heroStyle == .ambient ? ambientHeroHeight : 518,
                        heroView: heroView,
                        sections: shelfSections,
                        scrollStateBox: scrollStateBox,
                        preferredFocusItemId: requestedHomeCardId ?? resolvedDefaultFocusTarget,
                        focusRequestTick: homeFocusRequestTick &+ navMemory.restoreTick(for: "Home"),
                        scrollToTopTick: navMemory.scrollToTopTick(for: "Home"),
                        moveDownFromHeroTick: homeDownFromHeroTick,
                        onSelectCard: { cardItem in
                            handleSelectHomeCard(
                                cardItem,
                                cwHistoryById: cwHistoryById,
                                seriesById: seriesById,
                                movieById: movieById,
                                addonItemsById: addonItemsById
                            )
                        },
                        onPlayPauseCard: { cardItem in
                            handlePlayPauseHomeCard(
                                cardItem,
                                cwHistoryById: cwHistoryById,
                                seriesById: seriesById,
                                movieById: movieById,
                                addonItemsById: addonItemsById,
                                forcePicker: false
                            )
                        },
                        onFocusCard: { cardItem, sectionId in
                            let prevId = scrollStateBox.activeHomeCardId
                            scrollStateBox.activeHomeCardId = cardItem.id
                            releaseHeroFocusSuppression()
                            AuraNavigationMemory.shared.recordFocus(tab: "Home", itemId: cardItem.id, scrollId: sectionId)
                            AuraNavigationMemory.shared.setTabScrolledDown(true, for: "Home")
                            handleHomeFocusChange(from: prevId, to: cardItem.id)
                        },
                        onBlurCard: { cardItem in
                            if autoPlayTrailersOnFocus {
                                handleHomeCardBlur(cardItem.id)
                            }
                        },
                        onContextMenu: { cardItem in
                            buildContextMenuActions(
                                for: cardItem,
                                cwHistoryById: cwHistoryById,
                                seriesById: seriesById,
                                movieById: movieById,
                                addonItemsById: addonItemsById
                            )
                        }
                    )
                    // Extend collection view 120pt below the 1080p fold (paired with bottom contentInset = 180pt)
                    // so UIKit pre-materializes the first shelf below the full-bleed Hero on frame 0 with zero visual peeking.
                    .frame(
                        width: max(homeGeo.size.width, 1920),
                        height: max(homeGeo.size.height, 1080) + 120,
                        alignment: .top
                    )
                }
                .ignoresSafeArea(.container, edges: isAmbientHeroAtTop ? [.top, .bottom, .horizontal] : .horizontal)
                .overlay(alignment: .topLeading) {
                    AuraUITestArtworkProbeView(
                        identifier: "hero-artwork-probe-home",
                        state: resolvedHeroArtworkState
                    )
                }
                .task(id: viewModel.continueWatching.first?.tmdbId) {
                    if let remembered = AuraNavigationMemory.shared.lastFocusedId(for: "Home"),
                       remembered != "home_hero",
                       !didApplyInitialDebugFocus {
                        let hasCWMatch = remembered.hasPrefix("cw_") && viewModel.continueWatching.contains(where: { "cw_\($0.mediaType)_\($0.tmdbId)" == remembered })
                        if hasCWMatch || !remembered.hasPrefix("cw_") {
                            didApplyInitialDebugFocus = true
                            requestFocusOnHomeCard(remembered)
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
                    requestFocusOnHomeCard(targetId)
                    #endif
                }
                .task(id: viewModel.trendingMovies.first?.id) {
                    MDBListService.shared.prefetchMovieRatings(tmdbIds: viewModel.trendingMovies.map(\.id), limit: 12)
                    #if DEBUG
                    guard !didApplyInitialDebugFocus,
                          Self.debugHomeFocusArgument == "landscape",
                          !viewModel.trendingMovies.isEmpty else { return }
                    didApplyInitialDebugFocus = true
                    let target = "home_movie_\(viewModel.trendingMovies.first?.id ?? 37724)"
                    requestFocusOnHomeCard(target)
                    #endif
                }
                .onChange(of: viewModel.continueWatching.map { "cw_\($0.mediaType)_\($0.tmdbId)" }) { _, validIds in
                    if AuraNavigationMemory.shared.reconcileFocusedItem(tab: "Home", prefix: "cw_", validIds: validIds) {
                        AuraNavigationMemory.shared.requestRestoreFocus(for: "Home")
                    }
                }
                .onChange(of: navMemory.restoreTick(for: "Home")) { _, _ in
                    guard let focusTarget = AuraNavigationMemory.shared.lastFocusedId(for: "Home") else { return }
                    if focusTarget == "home_hero" {
                        suppressHeroFocus = false
                        requestedHomeCardId = "home_hero"
                    } else {
                        requestFocusOnHomeCard(focusTarget)
                    }
                }
                .onChange(of: navMemory.scrollToTopTick(for: "Home")) { _, _ in
                    suppressHeroFocus = false
                    requestedHomeCardId = "home_hero"
                    scrollStateBox.activeHomeCardId = "home_hero"
                    AuraNavigationMemory.shared.recordFocus(tab: "Home", itemId: "home_hero", scrollId: "home_top_anchor", force: true)
                    AuraNavigationMemory.shared.setTabScrolledDown(false, for: "Home")
                }
                .onReceive(NotificationCenter.default.publisher(for: .auraLibraryStateDidChange)) { _ in
                    viewModel.loadWatchlistState(context: modelContext)
                    viewModel.loadWatchedState(context: modelContext)
                    viewModel.loadContinueWatching(context: modelContext)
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
                .navigationDestination(item: $selectedHomeCW) { snap in
                    let key = CustomArtwork.makeKey(tmdbId: snap.tmdbId, mediaType: snap.mediaType)
                    let fallbackBackdrop = customContinueBackdrops[key] ?? snap.backdropPath
                    let initialLogo: String? = includeLogos
                        ? (snap.mediaType == "series"
                            ? (customSeriesLogos[snap.tmdbId] ?? viewModel.rowLogos["series_\(snap.tmdbId)"])
                            : (customMovieLogos[snap.tmdbId] ?? viewModel.rowLogos["movie_\(snap.tmdbId)"]))
                        : nil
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
                .navigationDestination(item: $selectedHomeAddon) { item in
                    CatalogItemDestinationView(item: item)
                }
                .navigationDestination(item: $selectedHeroDestination) { target in
                    if target.mediaType == "series" {
                        SeriesDetailView(
                            tmdbId: target.tmdbId,
                            initialTitle: target.title,
                            initialOverview: target.overview,
                            initialPosterPath: target.posterPath,
                            initialBackdropPath: target.backdropPath,
                            initialLogoPath: target.logoPath,
                            initialYear: target.releaseYear,
                            initialVoteAverage: target.voteAverage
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
                            initialVoteAverage: target.voteAverage
                        )
                    }
                }
            }
        }
        .onAppear {
            viewModel.loadWatchlistState(context: modelContext)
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
                viewModel.loadWatchlistState(context: modelContext)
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
                streams: StreamAutoSelector.rankedCandidates(
                    from: homeAvailableStreams,
                    includeIncompatibleDVFallback: true,
                    allowDolbyVisionOnly: dolbyVisionEnabled,
                    preferredQuality: preferredQuality
                ),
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

    // MARK: - Unified Home Shelf Builder (Zero SwiftUI Vertical ScrollView)

    private func buildHomeShelfSections(
        visibleLayoutRows: [HomeCatalogRowConfig],
        catalogsByConfigID: [String: LoadedAddonCatalog]
    ) -> [AuraHomeShelfSection] {
        var sections: [AuraHomeShelfSection] = []

        // 1. Continue Watching (16:9 landscape main backdrop + ClearLogo, zero progress bar)
        if !viewModel.continueWatching.isEmpty {
            let cwCards: [AuraParallaxCardItem] = viewModel.continueWatching.map { item in
                let key = CustomArtwork.makeKey(tmdbId: item.tmdbId, mediaType: item.mediaType)
                let hasNewEp = item.mediaType == "series" && viewModel.newEpisodeSeriesIds.contains(item.tmdbId)
                let candidateURLs = AuraArtworkURLBuilder.candidateURLs(
                    paths: [
                        customContinueBackdrops[key],
                        item.backdropPath,
                        customContinuePosters[key],
                        item.posterPath
                    ],
                    role: .shelfCard
                )
                let seriesEpisodeSubtitle: String? = {
                    guard item.mediaType == "series",
                          let s = item.seasonNumber,
                          let e = item.episodeNumber else {
                        return nil
                    }
                    return "S\(s) E\(e)"
                }()
                let accessibleLabel = seriesEpisodeSubtitle.map { "\(item.title), \($0)" } ?? item.title
                let logoOverride: String? = includeLogos
                    ? (item.mediaType == "series"
                        ? (customSeriesLogos[item.tmdbId] ?? viewModel.rowLogos["series_\(item.tmdbId)"])
                        : (customMovieLogos[item.tmdbId] ?? viewModel.rowLogos["movie_\(item.tmdbId)"]))
                    : nil
                return AuraParallaxCardItem(
                    id: "cw_\(item.mediaType)_\(item.tmdbId)",
                    accessibilityId: "card-cw-\(item.mediaType)-\(item.tmdbId)",
                    accessibilityLabel: accessibleLabel,
                    accessibilityValue: nil,
                    accessibilityHint: "Opens details or resumes playback",
                    candidateURLs: candidateURLs,
                    role: .shelfCard,
                    cropAlignment: .top,
                    placeholderIcon: item.mediaType == "series" ? "tv" : "film",
                    title: item.title,
                    subtitle: seriesEpisodeSubtitle,
                    logoPath: logoOverride,
                    logoMediaType: includeLogos ? item.mediaType : nil,
                    logoTmdbId: includeLogos ? item.tmdbId : nil,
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
            sections.append(AuraHomeShelfSection(id: "home_row_cw", title: "Continue Watching", items: cwCards))
        }

        // 2. Ordered Built-In & JSON Addon Shelves
        for row in visibleLayoutRows {
            if row.id == HomeCatalogRowConfig.tvShowsID {
                guard !viewModel.trendingSeries.isEmpty else { continue }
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
                sections.append(AuraHomeShelfSection(id: "home_row_\(row.id)", title: row.effectiveTitle, items: cardItems))
            } else if row.id == HomeCatalogRowConfig.moviesID {
                guard !viewModel.trendingMovies.isEmpty else { continue }
                let cardItems: [AuraParallaxCardItem] = viewModel.trendingMovies.map { movie in
                    let cardYear = movie.releaseDate.flatMap { $0.count >= 4 ? String($0.prefix(4)) : nil }
                    let cardGenre = TMDBGenres.movieGenreNames(for: movie.genreIds).first
                    let tenScaleRating = MDBListService.shared.cachedTenScaleMovieRating(
                        tmdbId: movie.id,
                        fallbackVoteAverage: movie.voteAverage
                    )
                    let subtitle = AuraMediaMetadataLineView.accessibleText(
                        year: cardYear,
                        rating: tenScaleRating,
                        ratingScale: .ten,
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
                sections.append(AuraHomeShelfSection(id: "home_row_\(row.id)", title: row.effectiveTitle, items: cardItems))
            } else if let catalog = catalogsByConfigID[row.id], !catalog.items.isEmpty {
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
                sections.append(AuraHomeShelfSection(id: "home_row_\(row.id)", title: row.effectiveTitle, items: cardItems))
            }
        }

        return sections
    }

    private func handleSelectHomeCard(
        _ cardItem: AuraParallaxCardItem,
        cwHistoryById: [String: WatchHistory],
        seriesById: [String: TMDBSeries],
        movieById: [String: TMDBMovie],
        addonItemsById: [String: StremioMetaPreview]
    ) {
        if let cw = cwHistoryById[cardItem.id] {
            selectedHomeCW = ContinueWatchingCardSnapshot(item: cw)
        } else if let series = seriesById[cardItem.id] {
            selectedHomeSeries = series
        } else if let movie = movieById[cardItem.id] {
            selectedHomeMovie = movie
        } else if let addon = addonItemsById[cardItem.id] {
            selectedHomeAddon = addon
        }
    }

    private func handlePlayPauseHomeCard(
        _ cardItem: AuraParallaxCardItem,
        cwHistoryById: [String: WatchHistory],
        seriesById: [String: TMDBSeries],
        movieById: [String: TMDBMovie],
        addonItemsById: [String: StremioMetaPreview],
        forcePicker: Bool
    ) {
        if let historyItem = cwHistoryById[cardItem.id] {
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
                forcePicker: forcePicker
            )
        } else if let selectedSeries = seriesById[cardItem.id] {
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
                forcePicker: forcePicker
            )
        } else if let selectedMovie = movieById[cardItem.id] {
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
                forcePicker: forcePicker
            )
        } else if let addon = addonItemsById[cardItem.id], let tmdbId = addon.tmdbIdIfAvailable {
            launchPlayback(
                HomePlaybackRequest(
                    tmdbId: tmdbId,
                    mediaType: addon.normalizedMediaType,
                    title: addon.displayName,
                    overview: addon.description ?? "",
                    posterPath: addon.poster,
                    backdropPath: addon.background ?? addon.poster,
                    logoPath: nil,
                    seasonNumber: nil,
                    episodeNumber: nil,
                    episodeTitle: nil,
                    episodeStillPath: nil,
                    resumeFrom: 0
                ),
                forcePicker: forcePicker
            )
        }
    }

    private func buildContextMenuActions(
        for cardItem: AuraParallaxCardItem,
        cwHistoryById: [String: WatchHistory],
        seriesById: [String: TMDBSeries],
        movieById: [String: TMDBMovie],
        addonItemsById: [String: StremioMetaPreview]
    ) -> [AuraCardMenuAction] {
        if let history = cwHistoryById[cardItem.id] {
            let inWatchlist = viewModel.isInWatchlist(tmdbId: history.tmdbId, mediaType: history.mediaType)
            return [
                AuraCardMenuAction(title: "Play Best Stream", systemImage: "play.fill") {
                    handlePlayPauseHomeCard(cardItem, cwHistoryById: cwHistoryById, seriesById: seriesById, movieById: movieById, addonItemsById: addonItemsById, forcePicker: false)
                },
                AuraCardMenuAction(title: "Choose Stream Source...", systemImage: "list.bullet.rectangle") {
                    handlePlayPauseHomeCard(cardItem, cwHistoryById: cwHistoryById, seriesById: seriesById, movieById: movieById, addonItemsById: addonItemsById, forcePicker: true)
                },
                AuraCardMenuAction(
                    title: inWatchlist ? "Remove from Watchlist" : "Add to Watchlist",
                    systemImage: inWatchlist ? "bookmark.slash" : "bookmark"
                ) {
                    viewModel.toggleWatchlist(
                        tmdbId: history.tmdbId,
                        mediaType: history.mediaType,
                        title: history.title,
                        posterPath: history.posterPath,
                        backdropPath: history.backdropPath,
                        context: modelContext
                    )
                },
                AuraCardMenuAction(title: "Mark as Watched", systemImage: "checkmark.circle") {
                    viewModel.markContinueWatchingAsWatched(history, context: modelContext)
                },
                AuraCardMenuAction(
                    title: "Remove from Continue Watching",
                    systemImage: "trash",
                    isDestructive: true
                ) {
                    viewModel.removeFromContinueWatching(history, context: modelContext)
                }
            ]
        }

        if let series = seriesById[cardItem.id] {
            let inWatchlist = viewModel.isInWatchlist(tmdbId: series.id, mediaType: "series")
            let isWatched = viewModel.watchedSeriesIds.contains(series.id)
            return [
                AuraCardMenuAction(title: "Play Best Stream", systemImage: "play.fill") {
                    handlePlayPauseHomeCard(cardItem, cwHistoryById: cwHistoryById, seriesById: seriesById, movieById: movieById, addonItemsById: addonItemsById, forcePicker: false)
                },
                AuraCardMenuAction(title: "Choose Stream Source...", systemImage: "list.bullet.rectangle") {
                    handlePlayPauseHomeCard(cardItem, cwHistoryById: cwHistoryById, seriesById: seriesById, movieById: movieById, addonItemsById: addonItemsById, forcePicker: true)
                },
                AuraCardMenuAction(
                    title: inWatchlist ? "Remove from Watchlist" : "Add to Watchlist",
                    systemImage: inWatchlist ? "bookmark.slash" : "bookmark"
                ) {
                    viewModel.toggleWatchlist(
                        tmdbId: series.id,
                        mediaType: "series",
                        title: series.name,
                        posterPath: series.posterPath,
                        backdropPath: customSeriesBackdrops[series.id] ?? series.backdropPath,
                        context: modelContext
                    )
                },
                AuraCardMenuAction(
                    title: isWatched ? "Mark as Unwatched" : "Mark as Watched",
                    systemImage: isWatched ? "circle" : "checkmark.circle"
                ) {
                    viewModel.toggleWatched(
                        tmdbId: series.id,
                        mediaType: "series",
                        title: series.name,
                        posterPath: series.posterPath,
                        backdropPath: customSeriesBackdrops[series.id] ?? series.backdropPath,
                        context: modelContext
                    )
                }
            ]
        }

        if let movie = movieById[cardItem.id] {
            let inWatchlist = viewModel.isInWatchlist(tmdbId: movie.id, mediaType: "movie")
            let isWatched = viewModel.watchedMovieIds.contains(movie.id)
            return [
                AuraCardMenuAction(title: "Play Best Stream", systemImage: "play.fill") {
                    handlePlayPauseHomeCard(cardItem, cwHistoryById: cwHistoryById, seriesById: seriesById, movieById: movieById, addonItemsById: addonItemsById, forcePicker: false)
                },
                AuraCardMenuAction(title: "Choose Stream Source...", systemImage: "list.bullet.rectangle") {
                    handlePlayPauseHomeCard(cardItem, cwHistoryById: cwHistoryById, seriesById: seriesById, movieById: movieById, addonItemsById: addonItemsById, forcePicker: true)
                },
                AuraCardMenuAction(
                    title: inWatchlist ? "Remove from Watchlist" : "Add to Watchlist",
                    systemImage: inWatchlist ? "bookmark.slash" : "bookmark"
                ) {
                    viewModel.toggleWatchlist(
                        tmdbId: movie.id,
                        mediaType: "movie",
                        title: movie.title,
                        posterPath: movie.posterPath,
                        backdropPath: customMovieBackdrops[movie.id] ?? movie.backdropPath,
                        context: modelContext
                    )
                },
                AuraCardMenuAction(
                    title: isWatched ? "Mark as Unwatched" : "Mark as Watched",
                    systemImage: isWatched ? "circle" : "checkmark.circle"
                ) {
                    viewModel.toggleWatched(
                        tmdbId: movie.id,
                        mediaType: "movie",
                        title: movie.title,
                        posterPath: movie.posterPath,
                        backdropPath: customMovieBackdrops[movie.id] ?? movie.backdropPath,
                        context: modelContext
                    )
                }
            ]
        }

        if let addon = addonItemsById[cardItem.id], let tmdbId = addon.tmdbIdIfAvailable {
            return [
                AuraCardMenuAction(title: "Play Best Stream", systemImage: "play.fill") {
                    handlePlayPauseHomeCard(cardItem, cwHistoryById: cwHistoryById, seriesById: seriesById, movieById: movieById, addonItemsById: addonItemsById, forcePicker: false)
                },
                AuraCardMenuAction(title: "Choose Stream Source...", systemImage: "list.bullet.rectangle") {
                    handlePlayPauseHomeCard(cardItem, cwHistoryById: cwHistoryById, seriesById: seriesById, movieById: movieById, addonItemsById: addonItemsById, forcePicker: true)
                },
                AuraCardMenuAction(
                    title: viewModel.isInWatchlist(tmdbId: tmdbId, mediaType: addon.normalizedMediaType) ? "Remove from Watchlist" : "Add to Watchlist",
                    systemImage: viewModel.isInWatchlist(tmdbId: tmdbId, mediaType: addon.normalizedMediaType) ? "bookmark.slash" : "bookmark"
                ) {
                    viewModel.toggleWatchlist(
                        tmdbId: tmdbId,
                        mediaType: addon.normalizedMediaType,
                        title: addon.displayName,
                        posterPath: addon.poster,
                        backdropPath: addon.background ?? addon.poster,
                        context: modelContext
                    )
                }
            ]
        }

        return []
    }

    private func handleHomeCardBlur(_ oldId: String) {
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

    private func handleHomeFocusChange(from oldId: String?, to newId: String?) {
        if autoPlayTrailersOnFocus, let oldId, oldId != newId {
            handleHomeCardBlur(oldId)
        }

        guard let newId else { return }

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
                    backdropPath: customContinueBackdrops[artworkKey] ?? item.backdropPath,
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

    private func releaseHeroFocusSuppression() {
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

    private func requestFocusOnHomeCard(_ targetId: String) {
        requestedHomeCardId = targetId
        suppressHeroFocus = (targetId != "home_hero")
        if suppressHeroFocus {
            scheduleHeroFocusFailsafe()
        }
        homeFocusRequestTick &+= 1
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
        let targetId = request.tmdbId
        let targetType = request.mediaType
        let historyDescriptor = FetchDescriptor<WatchHistory>(
            predicate: #Predicate<WatchHistory> { row in
                row.tmdbId == targetId && row.mediaType == targetType
            },
            sortBy: [SortDescriptor(\.lastWatched, order: .reverse)]
        )
        let fetchedHistory = try? modelContext.fetch(historyDescriptor).first
        let historyMatch = viewModel.continueWatching.first(where: {
            $0.tmdbId == targetId && $0.mediaType == targetType
        }) ?? fetchedHistory
        let usableResumeHistory = (historyMatch != nil && !(historyMatch!.isCompleted) && historyMatch!.progress < 0.90) ? historyMatch : nil
        let resolvedSeason = targetType == "series" ? (request.seasonNumber ?? historyMatch?.seasonNumber ?? 1) : nil
        let resolvedEpisode = targetType == "series" ? (request.episodeNumber ?? historyMatch?.episodeNumber ?? 1) : nil
        let resolvedResume = request.resumeFrom > 0 ? request.resumeFrom : (usableResumeHistory?.currentTime ?? 0)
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
                       let winner = StreamAutoSelector.selectBestStream(
                        from: streams,
                        allowDolbyVisionOnly: dolbyVisionEnabled,
                        preferredQuality: pref?.preferredResolution ?? preferredQuality
                       ),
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
                       let winner = StreamAutoSelector.selectBestStream(
                        from: streams,
                        allowDolbyVisionOnly: dolbyVisionEnabled,
                        preferredQuality: preferredQuality
                       ),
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
}

// MARK: - Unified 60fps Home UICollectionView Engine (Hero Parallax + Orthogonal Shelves + Native Focus Physics)

@MainActor
final class AuraHomeScrollStateBox {
    var isScrolledBelowHero: Bool = false
    var activeHomeCardId: String? = nil
}

struct AuraHomeShelfSection: Identifiable, Equatable {
    let id: String
    let title: String
    let items: [AuraParallaxCardItem]
}

@MainActor
private final class AuraHomeSectionHeaderView: UICollectionReusableView {
    static let reuseIdentifier = "AuraHomeSectionHeaderView"
    static let elementKind = UICollectionView.elementKindSectionHeader

    private let titleLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        clipsToBounds = false
        isUserInteractionEnabled = false

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = UIFontMetrics(forTextStyle: .caption1).scaledFont(
            for: UIFont.systemFont(ofSize: 25, weight: .bold)
        )
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = .white
        titleLabel.numberOfLines = 1
        addSubview(titleLabel)

        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: AuraDesignMetrics.screenHorizontalInset),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -AuraDesignMetrics.screenHorizontalInset),
            titleLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(title: String) {
        if titleLabel.text != title {
            titleLabel.text = title
        }
    }
}

@MainActor
private final class AuraHomeHeroSectionCell: UICollectionViewCell {
    static let reuseIdentifier = "AuraHomeHeroSectionCell"

    private let parallaxContainer = UIView()
    private let bottomMeltOverlay = UIView()
    private let bottomMeltGradientLayer = CAGradientLayer()
    private var hostingController: UIHostingController<SpotlightCarouselView>?

    override var preferredFocusEnvironments: [UIFocusEnvironment] {
        if let hostingView = hostingController?.view {
            return [hostingView]
        }
        return super.preferredFocusEnvironments
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        clipsToBounds = true
        insetsLayoutMarginsFromSafeArea = false
        layoutMargins = .zero
        contentView.backgroundColor = .clear
        contentView.clipsToBounds = true
        contentView.insetsLayoutMarginsFromSafeArea = false
        contentView.layoutMargins = .zero
        isAccessibilityElement = false

        parallaxContainer.translatesAutoresizingMaskIntoConstraints = false
        parallaxContainer.backgroundColor = .clear
        parallaxContainer.clipsToBounds = false
        contentView.addSubview(parallaxContainer)

        // Stationary bottom feather gradient attached directly to contentView (above parallaxContainer)
        // covering only the bottom 120pt seam (strictly below the Hero title logo) so scrolling parallax
        // NEVER exposes a sharp horizontal clip edge at the Hero/Continue Watching seam.
        bottomMeltOverlay.translatesAutoresizingMaskIntoConstraints = false
        bottomMeltOverlay.backgroundColor = .clear
        bottomMeltOverlay.isUserInteractionEnabled = false
        bottomMeltGradientLayer.startPoint = CGPoint(x: 0.5, y: 0.0)
        bottomMeltGradientLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
        bottomMeltGradientLayer.locations = [0.0, 0.30, 0.60, 0.85, 1.0]
        bottomMeltOverlay.layer.addSublayer(bottomMeltGradientLayer)
        contentView.addSubview(bottomMeltOverlay)

        NSLayoutConstraint.activate([
            parallaxContainer.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            parallaxContainer.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            parallaxContainer.topAnchor.constraint(equalTo: contentView.topAnchor),
            parallaxContainer.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            bottomMeltOverlay.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            bottomMeltOverlay.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            bottomMeltOverlay.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            bottomMeltOverlay.heightAnchor.constraint(equalToConstant: 120)
        ])

        updateBottomMeltColor(AuraColorSystem.charcoalCanvasUIColor)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bottomMeltGradientLayer.frame = bottomMeltOverlay.bounds
        CATransaction.commit()
    }

    private func updateBottomMeltColor(_ canvasColor: UIColor) {
        bottomMeltGradientLayer.colors = [
            canvasColor.withAlphaComponent(0.0).cgColor,
            canvasColor.withAlphaComponent(0.16).cgColor,
            canvasColor.withAlphaComponent(0.52).cgColor,
            canvasColor.withAlphaComponent(0.88).cgColor,
            canvasColor.withAlphaComponent(1.0).cgColor
        ]
    }

    func configure(heroView: SpotlightCarouselView) {
        updateBottomMeltColor(AuraColorSystem.charcoalCanvasUIColor)
        if let existing = hostingController {
            existing.rootView = heroView
        } else {
            let hc = UIHostingController(rootView: heroView)
            hc.safeAreaRegions = []
            hc.view.backgroundColor = .clear
            hc.view.insetsLayoutMarginsFromSafeArea = false
            hc.view.layoutMargins = .zero
            hc.view.translatesAutoresizingMaskIntoConstraints = false
            hc.view.clipsToBounds = false
            parallaxContainer.addSubview(hc.view)
            NSLayoutConstraint.activate([
                hc.view.leadingAnchor.constraint(equalTo: parallaxContainer.leadingAnchor),
                hc.view.trailingAnchor.constraint(equalTo: parallaxContainer.trailingAnchor),
                hc.view.topAnchor.constraint(equalTo: parallaxContainer.topAnchor),
                hc.view.bottomAnchor.constraint(equalTo: parallaxContainer.bottomAnchor)
            ])
            hostingController = hc
        }
    }

    func applyScrollParallax(offset: CGFloat) {
        let clamped = max(0, offset)
        if UIAccessibility.isReduceMotionEnabled {
            parallaxContainer.transform = .identity
        } else {
            // Subtle bounded cinema parallax so ClearLogo/title retains generous breathing room above Continue Watching.
            parallaxContainer.transform = CGAffineTransform(translationX: 0, y: min(clamped, 360) * 0.12)
        }
    }
}

@MainActor
private final class AuraHomeCollectionView: UICollectionView {
    weak var explicitPreferredFocusView: UIView?
    var pendingPreferredFocusIndexPath: IndexPath?
    var onFocusEnteredHeroCell: (() -> Void)?

    override var preferredFocusEnvironments: [UIFocusEnvironment] {
        if let explicit = explicitPreferredFocusView,
           explicit.isDescendant(of: self),
           explicit.canBecomeFocused {
            return [explicit]
        }
        if let pendingIP = pendingPreferredFocusIndexPath {
            if let cardCell = cellForItem(at: pendingIP) as? AuraCompositionalCardCell,
               cardCell.hostView.cardControl.canBecomeFocused {
                return [cardCell.hostView.cardControl]
            }
            if let heroCell = cellForItem(at: pendingIP) as? AuraHomeHeroSectionCell {
                return heroCell.preferredFocusEnvironments
            }
        }
        return super.preferredFocusEnvironments
    }

    override func didUpdateFocus(
        in context: UIFocusUpdateContext,
        with coordinator: UIFocusAnimationCoordinator
    ) {
        super.didUpdateFocus(in: context, with: coordinator)
        if let next = context.nextFocusedView, next.isDescendant(of: self) {
            explicitPreferredFocusView = nil
            pendingPreferredFocusIndexPath = nil
            if let heroCell = cellForItem(at: IndexPath(item: 0, section: 0)) as? AuraHomeHeroSectionCell,
               next.isDescendant(of: heroCell) {
                onFocusEnteredHeroCell?()
            }
        }
    }
}

private struct AuraUnifiedHomeCollectionView: UIViewRepresentable {
    let hasHero: Bool
    let isAmbientHero: Bool
    let heroHeight: CGFloat
    let heroView: SpotlightCarouselView
    let sections: [AuraHomeShelfSection]
    let scrollStateBox: AuraHomeScrollStateBox
    var preferredFocusItemId: String? = nil
    var focusRequestTick: Int = 0
    var scrollToTopTick: Int = 0
    var moveDownFromHeroTick: Int = 0
    let onSelectCard: (AuraParallaxCardItem) -> Void
    let onPlayPauseCard: (AuraParallaxCardItem) -> Void
    let onFocusCard: (AuraParallaxCardItem, String) -> Void
    let onBlurCard: (AuraParallaxCardItem) -> Void
    let onContextMenu: (AuraParallaxCardItem) -> [AuraCardMenuAction]

    @Environment(\.displayScale) private var displayScale

    private static let heroSectionID = "home_hero_section"
    private static let heroItemID = "home_hero_item"

    @MainActor
    final class Coordinator: NSObject, UICollectionViewDelegate, UICollectionViewDataSourcePrefetching {
        var hasHero: Bool = true
        var isAmbientHero: Bool = true
        var heroHeight: CGFloat = 1078
        var heroView: SpotlightCarouselView?
        var sections: [AuraHomeShelfSection] = []
        var sectionsById: [String: AuraHomeShelfSection] = [:]
        var itemsById: [String: AuraParallaxCardItem] = [:]
        var sectionIdByItemId: [String: String] = [:]
        var orderedSectionIds: [String] = []
        var scrollStateBox = AuraHomeScrollStateBox()
        var displayScale: CGFloat = 2.0

        var onSelectCard: (AuraParallaxCardItem) -> Void = { _ in }
        var onPlayPauseCard: (AuraParallaxCardItem) -> Void = { _ in }
        var onFocusCard: (AuraParallaxCardItem, String) -> Void = { _, _ in }
        var onBlurCard: (AuraParallaxCardItem) -> Void = { _ in }
        var onContextMenu: (AuraParallaxCardItem) -> [AuraCardMenuAction] = { _ in [] }

        weak var collectionViewRef: AuraHomeCollectionView?
        var dataSource: UICollectionViewDiffableDataSource<String, String>?
        var lastSnapshotSignature: String = ""
        var lastLayoutSignature: String = ""
        var lastFocusTick: Int = -1
        var lastScrollToTopTick: Int = 0
        var lastMoveDownTick: Int = 0
        var requestedFocusIndexPath: IndexPath?
        var focusedSectionIndex: Int = 0

        /// Computes a clean top-aligned vertical offset for the first shelf below the Hero
        /// so `Continue Watching` sits right beneath the top margin with zero giant empty black gap.
        func firstShelfScrollOffsetY(in collectionView: UICollectionView) -> CGFloat {
            guard hasHero else { return 0 }
            let desiredY = max(0, heroHeight - 48)
            let maxY = max(0, collectionView.contentSize.height + collectionView.contentInset.bottom - collectionView.bounds.height)
            return min(desiredY, maxY)
        }

        func makeDataSource(for collectionView: UICollectionView) -> UICollectionViewDiffableDataSource<String, String> {
            let ds = UICollectionViewDiffableDataSource<String, String>(collectionView: collectionView) { [weak self] cv, indexPath, itemId in
                guard let self else { return UICollectionViewCell() }
                if itemId == AuraUnifiedHomeCollectionView.heroItemID {
                    guard let cell = cv.dequeueReusableCell(
                        withReuseIdentifier: AuraHomeHeroSectionCell.reuseIdentifier,
                        for: indexPath
                    ) as? AuraHomeHeroSectionCell,
                          let heroView = self.heroView else {
                        return UICollectionViewCell()
                    }
                    cell.configure(heroView: heroView)
                    cell.applyScrollParallax(offset: max(0, cv.contentOffset.y))
                    return cell
                }

                guard let cell = cv.dequeueReusableCell(
                    withReuseIdentifier: AuraCompositionalCardCell.reuseIdentifier,
                    for: indexPath
                ) as? AuraCompositionalCardCell,
                      let item = self.itemsById[itemId] else {
                    return UICollectionViewCell()
                }
                self.configureCardCell(cell, with: item, sectionIndex: indexPath.section, itemIndex: indexPath.item)
                return cell
            }

            ds.supplementaryViewProvider = { [weak self] cv, kind, indexPath in
                guard kind == AuraHomeSectionHeaderView.elementKind,
                      let header = cv.dequeueReusableSupplementaryView(
                        ofKind: kind,
                        withReuseIdentifier: AuraHomeSectionHeaderView.reuseIdentifier,
                        for: indexPath
                      ) as? AuraHomeSectionHeaderView,
                      let self,
                      self.orderedSectionIds.indices.contains(indexPath.section) else {
                    return UICollectionReusableView()
                }
                let secId = self.orderedSectionIds[indexPath.section]
                let title = self.sectionsById[secId]?.title ?? ""
                header.configure(title: title)
                return header
            }

            self.dataSource = ds
            return ds
        }

        func configureCardCell(
            _ cell: AuraCompositionalCardCell,
            with item: AuraParallaxCardItem,
            sectionIndex: Int,
            itemIndex: Int
        ) {
            let sectionId = sectionIdByItemId[item.id] ?? ""
            cell.hostView.configure(
                item: item,
                cardSize: AuraDesignMetrics.homeShelfCardSize,
                cornerRadius: AuraDesignMetrics.cardCornerRadius,
                displayScale: displayScale,
                onSelect: { [weak self] in
                    self?.onSelectCard(item)
                },
                onPlayPause: { [weak self] in
                    self?.onPlayPauseCard(item)
                },
                onFocusChanged: { [weak self] focused in
                    guard let self else { return }
                    if focused {
                        let previousSection = self.focusedSectionIndex
                        self.focusedSectionIndex = sectionIndex
                        if self.hasHero && sectionIndex == 1 && previousSection == 0,
                           let cv = self.collectionViewRef {
                            let targetY = self.firstShelfScrollOffsetY(in: cv)
                            if cv.contentOffset.y < targetY - 24 {
                                cv.setContentOffset(CGPoint(x: 0, y: targetY), animated: !UIAccessibility.isReduceMotionEnabled)
                            }
                        }
                        self.onFocusCard(item, sectionId)
                        self.prefetchAheadOfFocus(sectionIndex: sectionIndex, itemIndex: itemIndex)
                    } else {
                        self.onBlurCard(item)
                    }
                },
                onContextMenuActions: { [weak self] in
                    self?.onContextMenu(item) ?? []
                }
            )
        }

        private func prefetchAheadOfFocus(sectionIndex: Int, itemIndex: Int) {
            let shelfOffset = hasHero ? 1 : 0
            let shelfIdx = sectionIndex - shelfOffset
            guard sections.indices.contains(shelfIdx) else { return }

            var urls: [URL] = []
            urls.reserveCapacity(8)
            let currentItems = sections[shelfIdx].items
            let horizontalStart = itemIndex + 1
            let horizontalEnd = min(currentItems.count, horizontalStart + 4)
            if horizontalStart < horizontalEnd {
                for idx in horizontalStart..<horizontalEnd {
                    if let url = currentItems[idx].candidateURLs.first {
                        urls.append(url)
                    }
                }
            }
            if sections.indices.contains(shelfIdx + 1) {
                for nextItem in sections[shelfIdx + 1].items.prefix(4) {
                    if let url = nextItem.candidateURLs.first {
                        urls.append(url)
                    }
                }
            }
            if !urls.isEmpty {
                AuraImageCache.shared.prefetch(
                    urls: urls,
                    role: .shelfCard,
                    logicalSize: AuraDesignMetrics.homeShelfCardSize,
                    limit: urls.count
                )
            }
        }

        func collectionView(_ collectionView: UICollectionView, canFocusItemAt indexPath: IndexPath) -> Bool {
            false
        }

        func indexPathForPreferredFocusedView(in collectionView: UICollectionView) -> IndexPath? {
            if let requested = requestedFocusIndexPath,
               requested.section < orderedSectionIds.count {
                requestedFocusIndexPath = nil
                return requested
            }
            return nil
        }

        func collectionView(_ collectionView: UICollectionView, prefetchItemsAt indexPaths: [IndexPath]) {
            guard !indexPaths.isEmpty else { return }
            let shelfOffset = hasHero ? 1 : 0
            var urls: [URL] = []
            for ip in indexPaths {
                let shelfIdx = ip.section - shelfOffset
                guard sections.indices.contains(shelfIdx) else { continue }
                let shelfItems = sections[shelfIdx].items
                guard shelfItems.indices.contains(ip.item) else { continue }
                if let url = shelfItems[ip.item].candidateURLs.first {
                    urls.append(url)
                }
            }
            if !urls.isEmpty {
                AuraImageCache.shared.prefetch(
                    urls: urls,
                    role: .shelfCard,
                    logicalSize: AuraDesignMetrics.homeShelfCardSize,
                    limit: urls.count
                )
            }
        }

        func collectionView(_ collectionView: UICollectionView, cancelPrefetchingForItemsAt indexPaths: [IndexPath]) {
            guard !indexPaths.isEmpty else { return }
            let shelfOffset = hasHero ? 1 : 0
            var urls: [URL] = []
            for ip in indexPaths {
                let shelfIdx = ip.section - shelfOffset
                guard sections.indices.contains(shelfIdx) else { continue }
                let shelfItems = sections[shelfIdx].items
                guard shelfItems.indices.contains(ip.item) else { continue }
                if let url = shelfItems[ip.item].candidateURLs.first {
                    urls.append(url)
                }
            }
            if !urls.isEmpty {
                AuraImageCache.shared.cancelPrefetch(
                    urls: urls,
                    role: .shelfCard,
                    logicalSize: AuraDesignMetrics.homeShelfCardSize
                )
            }
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            let offset = max(0, scrollView.contentOffset.y + scrollView.adjustedContentInset.top)
            let scrolledBelowHero = offset > 24
            scrollStateBox.isScrolledBelowHero = scrolledBelowHero
            AuraNavigationMemory.shared.setTabScrolledDown(scrolledBelowHero || focusedSectionIndex > 0, for: "Home")

            if hasHero,
               let cv = scrollView as? UICollectionView,
               let heroCell = cv.cellForItem(at: IndexPath(item: 0, section: 0)) as? AuraHomeHeroSectionCell {
                heroCell.applyScrollParallax(offset: offset)
            }
        }

        func indexPath(forItemId targetId: String) -> IndexPath? {
            if targetId == "home_hero", hasHero {
                return IndexPath(item: 0, section: 0)
            }
            let shelfOffset = hasHero ? 1 : 0
            for (sIdx, shelf) in sections.enumerated() {
                if let itemIdx = shelf.items.firstIndex(where: { $0.id == targetId }) {
                    return IndexPath(item: itemIdx, section: sIdx + shelfOffset)
                }
            }
            return nil
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    private func makeLayout(coordinator: Coordinator) -> UICollectionViewCompositionalLayout {
        let cellHeight = AuraFocusableParallaxCardView.totalHeight(
            for: AuraDesignMetrics.homeShelfCardSize,
            hasCaption: true
        )
        let config = UICollectionViewCompositionalLayoutConfiguration()
        config.interSectionSpacing = 0

        return UICollectionViewCompositionalLayout(sectionProvider: { [weak coordinator] sectionIndex, _ in
            guard let coordinator else { return nil }
            let isHeroSection = coordinator.hasHero && sectionIndex == 0
            if isHeroSection {
                let itemSize = NSCollectionLayoutSize(
                    widthDimension: .fractionalWidth(1.0),
                    heightDimension: .absolute(coordinator.heroHeight)
                )
                let item = NSCollectionLayoutItem(layoutSize: itemSize)
                let group = NSCollectionLayoutGroup.vertical(layoutSize: itemSize, subitems: [item])
                let section = NSCollectionLayoutSection(group: group)
                section.contentInsetsReference = .none
                section.supplementaryContentInsetsReference = .none
                section.contentInsets = NSDirectionalEdgeInsets(
                    top: coordinator.isAmbientHero ? 0 : AuraDesignMetrics.catalogHeaderTopPadding,
                    leading: 0,
                    bottom: coordinator.isAmbientHero ? 0 : 18,
                    trailing: 0
                )
                return section
            }

            let cardSize = AuraDesignMetrics.homeShelfCardSize
            let itemSize = NSCollectionLayoutSize(
                widthDimension: .absolute(cardSize.width),
                heightDimension: .absolute(cellHeight)
            )
            let item = NSCollectionLayoutItem(layoutSize: itemSize)
            let group = NSCollectionLayoutGroup.horizontal(layoutSize: itemSize, subitems: [item])

            let section = NSCollectionLayoutSection(group: group)
            section.contentInsetsReference = .none
            section.supplementaryContentInsetsReference = .none
            section.orthogonalScrollingBehavior = .continuous
            section.interGroupSpacing = AuraDesignMetrics.homeShelfCardSpacing
            let isLastSection = sectionIndex == max(coordinator.orderedSectionIds.count - 1, 0)
            section.contentInsets = NSDirectionalEdgeInsets(
                top: 14,
                leading: AuraDesignMetrics.screenHorizontalInset,
                bottom: isLastSection ? AuraDesignMetrics.homeBottomMargin : 22,
                trailing: AuraDesignMetrics.screenHorizontalInset
            )

            let isFirstShelfAfterAmbientHero = coordinator.hasHero && coordinator.isAmbientHero && sectionIndex == 1
            let headerHeight: CGFloat = isFirstShelfAfterAmbientHero ? 64 : 38
            let headerSize = NSCollectionLayoutSize(
                widthDimension: .fractionalWidth(1.0),
                heightDimension: .absolute(headerHeight)
            )
            let header = NSCollectionLayoutBoundarySupplementaryItem(
                layoutSize: headerSize,
                elementKind: AuraHomeSectionHeaderView.elementKind,
                alignment: .top
            )
            section.boundarySupplementaryItems = [header]
            return section
        }, configuration: config)
    }

    func makeUIView(context: Context) -> AuraHomeCollectionView {
        let coord = context.coordinator
        coord.hasHero = hasHero
        coord.isAmbientHero = isAmbientHero
        coord.heroHeight = heroHeight
        coord.heroView = heroView
        coord.scrollStateBox = scrollStateBox

        let cv = AuraHomeCollectionView(frame: CGRect(x: 0, y: 0, width: 1920, height: 1200), collectionViewLayout: makeLayout(coordinator: coord))
        cv.backgroundColor = .clear
        cv.clipsToBounds = false
        cv.showsVerticalScrollIndicator = false
        cv.showsHorizontalScrollIndicator = false
        cv.remembersLastFocusedIndexPath = true
        cv.isPrefetchingEnabled = true
        cv.contentInsetAdjustmentBehavior = .never
        cv.insetsLayoutMarginsFromSafeArea = false
        cv.layoutMargins = .zero
        cv.contentInset = UIEdgeInsets(top: 0, left: 0, bottom: 180, right: 0)
        cv.register(AuraHomeHeroSectionCell.self, forCellWithReuseIdentifier: AuraHomeHeroSectionCell.reuseIdentifier)
        cv.register(AuraCompositionalCardCell.self, forCellWithReuseIdentifier: AuraCompositionalCardCell.reuseIdentifier)
        cv.register(
            AuraHomeSectionHeaderView.self,
            forSupplementaryViewOfKind: AuraHomeSectionHeaderView.elementKind,
            withReuseIdentifier: AuraHomeSectionHeaderView.reuseIdentifier
        )
        cv.delegate = coord
        cv.prefetchDataSource = coord
        coord.collectionViewRef = cv
        cv.onFocusEnteredHeroCell = { [weak coord, weak cv] in
            guard let coord, let cv else { return }
            let wasBelowHero = coord.focusedSectionIndex > 0
            coord.focusedSectionIndex = 0
            if wasBelowHero && cv.contentOffset.y > 0 {
                cv.setContentOffset(.zero, animated: !UIAccessibility.isReduceMotionEnabled)
            }
        }
        _ = coord.makeDataSource(for: cv)
        return cv
    }

    func updateUIView(_ collectionView: AuraHomeCollectionView, context: Context) {
        let coord = context.coordinator
        let previousItemsById = coord.itemsById

        coord.hasHero = hasHero
        coord.isAmbientHero = isAmbientHero
        coord.heroHeight = heroHeight
        coord.heroView = heroView
        coord.scrollStateBox = scrollStateBox
        coord.displayScale = displayScale
        coord.onSelectCard = onSelectCard
        coord.onPlayPauseCard = onPlayPauseCard
        coord.onFocusCard = onFocusCard
        coord.onBlurCard = onBlurCard
        coord.onContextMenu = onContextMenu

        // Deduplicate sections and items for DiffableDataSource safety
        var seenItemIds = Set<String>()
        var cleanSections: [AuraHomeShelfSection] = []
        var newSectionsById: [String: AuraHomeShelfSection] = [:]
        var newItemsById: [String: AuraParallaxCardItem] = [:]
        var newSectionIdByItemId: [String: String] = [:]

        for section in sections {
            let uniqueItems = section.items.filter { seenItemIds.insert($0.id).inserted }
            guard !uniqueItems.isEmpty else { continue }
            let clean = AuraHomeShelfSection(id: section.id, title: section.title, items: uniqueItems)
            cleanSections.append(clean)
            newSectionsById[clean.id] = clean
            for item in uniqueItems {
                newItemsById[item.id] = item
                newSectionIdByItemId[item.id] = clean.id
            }
        }

        var orderedIds: [String] = []
        if hasHero {
            orderedIds.append(Self.heroSectionID)
        }
        orderedIds.append(contentsOf: cleanSections.map(\.id))

        coord.sections = cleanSections
        coord.sectionsById = newSectionsById
        coord.itemsById = newItemsById
        coord.sectionIdByItemId = newSectionIdByItemId
        coord.orderedSectionIds = orderedIds

        let layoutSig = "\(hasHero)|\(isAmbientHero)|\(Int(heroHeight))|\(orderedIds.count)"
        if coord.lastLayoutSignature != layoutSig {
            coord.lastLayoutSignature = layoutSig
            collectionView.collectionViewLayout.invalidateLayout()
        }

        let snapshotSig = orderedIds.map { secId in
            if secId == Self.heroSectionID { return "\(secId):\(Self.heroItemID)" }
            let ids = newSectionsById[secId]?.items.map(\.id).joined(separator: ",") ?? ""
            return "\(secId):\(ids)"
        }.joined(separator: "|")

        let isEnabled = context.environment.isEnabled
        collectionView.isUserInteractionEnabled = isEnabled

        if let ds = coord.dataSource {
            if snapshotSig != coord.lastSnapshotSignature {
                coord.lastSnapshotSignature = snapshotSig
                var snapshot = NSDiffableDataSourceSnapshot<String, String>()
                snapshot.appendSections(orderedIds)
                if hasHero {
                    snapshot.appendItems([Self.heroItemID], toSection: Self.heroSectionID)
                }
                for shelf in cleanSections {
                    snapshot.appendItems(shelf.items.map(\.id), toSection: shelf.id)
                }
                ds.apply(snapshot, animatingDifferences: false)
                collectionView.layoutIfNeeded()
            } else {
                // Reconfigure visible cells in-place without dropping focus
                for visible in collectionView.visibleCells {
                    if let heroCell = visible as? AuraHomeHeroSectionCell {
                        heroCell.configure(heroView: heroView)
                    } else if let cardCell = visible as? AuraCompositionalCardCell,
                              let ip = collectionView.indexPath(for: cardCell),
                              let itemId = ds.itemIdentifier(for: ip),
                              let current = newItemsById[itemId],
                              previousItemsById[itemId] != current {
                        coord.configureCardCell(cardCell, with: current, sectionIndex: ip.section, itemIndex: ip.item)
                    }
                }
            }
        }

        for visible in collectionView.visibleCells {
            if let cardCell = visible as? AuraCompositionalCardCell {
                cardCell.hostView.cardControl.isEnabled = isEnabled
            }
        }

        // 1. Menu-to-Top smooth scroll back to Hero / Row 1
        if scrollToTopTick != coord.lastScrollToTopTick, !orderedIds.isEmpty {
            coord.lastScrollToTopTick = scrollToTopTick
            let topIP = IndexPath(item: 0, section: 0)
            coord.focusedSectionIndex = 0
            coord.requestedFocusIndexPath = topIP
            collectionView.pendingPreferredFocusIndexPath = topIP
            collectionView.setContentOffset(.zero, animated: !UIAccessibility.isReduceMotionEnabled)
            DispatchQueue.main.async {
                collectionView.setNeedsFocusUpdate()
                collectionView.updateFocusIfNeeded()
            }
            return
        }

        // 2. Fallback Down-from-Hero routing (only fires if UIKit didn't move natively within 120ms)
        if moveDownFromHeroTick != coord.lastMoveDownTick {
            coord.lastMoveDownTick = moveDownFromHeroTick
            let firstShelfSection = hasHero ? 1 : 0
            if orderedIds.indices.contains(firstShelfSection) {
                let targetIP = IndexPath(item: 0, section: firstShelfSection)
                coord.requestedFocusIndexPath = targetIP
                collectionView.pendingPreferredFocusIndexPath = targetIP
                collectionView.layoutIfNeeded()
                let targetY = coord.firstShelfScrollOffsetY(in: collectionView)
                collectionView.setContentOffset(
                    CGPoint(x: 0, y: targetY),
                    animated: !UIAccessibility.isReduceMotionEnabled
                )
                collectionView.layoutIfNeeded()
                if let cell = collectionView.cellForItem(at: targetIP) as? AuraCompositionalCardCell {
                    collectionView.explicitPreferredFocusView = cell.hostView.cardControl
                }
                DispatchQueue.main.async {
                    if let cell = collectionView.cellForItem(at: targetIP) as? AuraCompositionalCardCell {
                        collectionView.explicitPreferredFocusView = cell.hostView.cardControl
                    }
                    collectionView.setNeedsFocusUpdate()
                    collectionView.updateFocusIfNeeded()
                }
            }
            return
        }

        // 3. Programmatic focus restoration (-homeFocus cw / landscape, Tab return, Detail pop)
        if let targetId = preferredFocusItemId,
           isEnabled,
           focusRequestTick != coord.lastFocusTick,
           let targetIP = coord.indexPath(forItemId: targetId) {
            coord.lastFocusTick = focusRequestTick
            coord.requestedFocusIndexPath = targetIP
            collectionView.pendingPreferredFocusIndexPath = targetIP
            collectionView.layoutIfNeeded()
            if targetIP.section == 0 && hasHero {
                collectionView.setContentOffset(.zero, animated: false)
            } else if targetIP.section == 1 && hasHero {
                let targetY = coord.firstShelfScrollOffsetY(in: collectionView)
                collectionView.setContentOffset(CGPoint(x: 0, y: targetY), animated: false)
                collectionView.layoutIfNeeded()
            } else {
                collectionView.scrollToItem(at: targetIP, at: .centeredVertically, animated: false)
                collectionView.layoutIfNeeded()
            }
            if let cell = collectionView.cellForItem(at: targetIP) as? AuraCompositionalCardCell {
                collectionView.explicitPreferredFocusView = cell.hostView.cardControl
            }
            DispatchQueue.main.async {
                if let cell = collectionView.cellForItem(at: targetIP) as? AuraCompositionalCardCell {
                    collectionView.explicitPreferredFocusView = cell.hostView.cardControl
                }
                collectionView.setNeedsFocusUpdate()
                collectionView.updateFocusIfNeeded()
            }
        }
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

    @Environment(\.dismiss) private var dismiss
    @State private var detailToken = UUID()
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
                .focusable()
                .onAppear {
                    AuraNavigationMemory.shared.pushDetail(id: detailToken) { dismiss() }
                }
                .onDisappear {
                    AuraNavigationMemory.shared.popDetail(id: detailToken)
                }
                .onExitCommand {
                    dismiss()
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

    @State private var detailToken = UUID()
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
        .onAppear {
            AuraNavigationMemory.shared.pushDetail(id: detailToken) { dismiss() }
        }
        .onDisappear {
            AuraNavigationMemory.shared.popDetail(id: detailToken)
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
