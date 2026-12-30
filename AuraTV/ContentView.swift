import SwiftUI
import SwiftData
import os

// MARK: - Shared Zoom Transition Foundation (Batch 1 -> Batch 2)

private struct AuraZoomNamespaceKey: EnvironmentKey {
    static let defaultValue: Namespace.ID? = nil
}

extension EnvironmentValues {
    var auraZoomNamespace: Namespace.ID? {
        get { self[AuraZoomNamespaceKey.self] }
        set { self[AuraZoomNamespaceKey.self] = newValue }
    }
}

enum AuraZoomTransitionID {
    static func hero(mediaType: String, tmdbId: Int) -> String {
        "zoom_hero_\(mediaType)_\(tmdbId)"
    }

    static func continueWatching(mediaType: String, tmdbId: Int) -> String {
        "zoom_cw_\(mediaType)_\(tmdbId)"
    }

    static func homeShelf(mediaType: String, tmdbId: Int) -> String {
        "zoom_home_\(mediaType)_\(tmdbId)"
    }

    static func addon(tabKey: String, catalogKey: String, itemId: String) -> String {
        "zoom_addon_\(tabKey)_\(catalogKey)_\(itemId)"
    }

    static func catalog(tabKey: String, mediaType: String, tmdbId: Int) -> String {
        "zoom_catalog_\(tabKey)_\(mediaType)_\(tmdbId)"
    }

    static func poster(tmdbId: Int) -> String {
        "zoom_poster_movie_\(tmdbId)"
    }

    static func seriesCard(tmdbId: Int) -> String {
        "zoom_card_series_\(tmdbId)"
    }
}

extension View {
    @ViewBuilder
    func auraMatchedZoomSource<ID: Hashable>(id: ID, in namespace: Namespace.ID?) -> some View {
        if let namespace {
            self.matchedTransitionSource(id: id, in: namespace)
        } else {
            self
        }
    }
}

// MARK: - Content View (Native tvOS sidebarAdaptable TabView + Lifecycle State Preservation)

struct ContentView: View {
    private static let logger = Logger(subsystem: "com.auratv.AuraTV", category: "Navigation")

    private enum ScreenshotLaunchMode {
        case standard(AppTab)
        #if DEBUG
        case movieDetail
        case seriesDetail
        case personDetail
        case streamPicker
        case playerHUD
        case subtitlesMenu
        case subtitleSync
        case playbackLoading
        case changeArtwork
        case nativeControlGallery
        case nativeControlLab
        #endif

        var isStandard: Bool {
            if case .standard = self { return true }
            return false
        }
    }

    private static var hasScreenshotLaunchArgument: Bool {
        #if DEBUG
        return AuraTVApp.rawScreenshotTabArgument() != nil
        #else
        return false
        #endif
    }

    /// Reads `-screenshotTab <name>` from launch arguments (or NSArgumentDomain) in DEBUG builds
    /// so CI screenshot automation and PlayerRemoteTests can open onto a preview screen safely.
    private static func screenshotLaunchModeFromArguments() -> ScreenshotLaunchMode {
        #if DEBUG
        guard let value = AuraTVApp.rawScreenshotTabArgument() else {
            return .standard(.home)
        }

        switch value.lowercased() {
        case "moviedetail":
            return .movieDetail
        case "seriesdetail":
            return .seriesDetail
        case "persondetail":
            return .personDetail
        case "streampicker":
            return .streamPicker
        case "playerhud":
            return .playerHUD
        case "subtitlesmenu":
            return .subtitlesMenu
        case "subtitlesync":
            return .subtitleSync
        case "playbackloading":
            return .playbackLoading
        case "changeartwork":
            return .changeArtwork
        case "nativecontrolgallery":
            return .nativeControlGallery
        case "nativecontrollab":
            return .nativeControlLab
        default:
            if let tab = AppTab.allCases.first(where: { $0.rawValue.lowercased() == value.lowercased() }) {
                return .standard(tab)
            }
            return .standard(.home)
        }
        #else
        return .standard(.home)
        #endif
    }

    private static func initialTabFromArguments() -> AppTab {
        if case .standard(let tab) = screenshotLaunchModeFromArguments() {
            return tab
        }
        return .home
    }

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @SceneStorage("auratv.selectedTabRaw") private var storedTabRaw: String = AppTab.home.rawValue
    @SceneStorage("auratv.searchQuery") private var storedSearchQuery: String = ""
    @SceneStorage("auratv.moviesCategoryRaw") private var storedMoviesCategoryRaw: String = MovieCategory.popular.rawValue
    @SceneStorage("auratv.seriesCategoryRaw") private var storedSeriesCategoryRaw: String = SeriesCategory.popular.rawValue

    @State private var selectedTab: AppTab = ContentView.initialTabFromArguments()
    @State private var hasVisitedHome: Bool = ContentView.initialTabFromArguments() == .home
    @State private var isSidebarExpanded: Bool = false
    @State private var lastSidebarFocusedTab: AppTab = ContentView.initialTabFromArguments()
    @FocusState private var focusedSidebarTab: AppTab?
    @Namespace private var sidebarFocusNamespace
    @State private var libraryRefreshTask: Task<Void, Never>?
    @State private var launchMode: ScreenshotLaunchMode = ContentView.screenshotLaunchModeFromArguments()
    @State private var deepLinkDestination: DeepLinkDestination?
    @State private var directPlayerViewModel: PlayerViewModel?
    @State private var showDirectPlayer: Bool = false
    @State private var didRestoreSceneTab: Bool = false
    @State private var didApplyDebugCatalogSeed: Bool = false

    // Persist tab ViewModels across tab switches & backgrounding so grids, lists, and selected categories stay instant
    @State private var homeViewModel = HomeViewModel()
    @State private var seriesViewModel = SeriesViewModel()
    @State private var moviesViewModel = MoviesViewModel()
    @State private var searchViewModel = SearchViewModel()
    @State private var navMemory = AuraNavigationMemory.shared
    @State private var themeCoordinator = AppThemeCoordinator.shared
    @State private var refreshCoordinator = AuraLibraryRefreshCoordinator.shared
    @State private var catalogPrefs = AuraCatalogPreferences.shared
    @Namespace private var mediaZoomNamespace

    private struct DeepLinkDestination: Identifiable, Hashable {
        let id = UUID()
        let mediaType: String
        let tmdbId: Int
        let autoPlay: Bool
    }

    enum AppTab: String, Hashable, CaseIterable {
        case search = "Search"
        case home = "Home"
        case series = "Series"
        case movies = "Movies"
        case collections = "Collections"
        case settings = "Settings"

        var iconName: String {
            switch self {
            case .search: return "magnifyingglass"
            case .home: return "house.fill"
            case .series: return "tv"
            case .movies: return "film"
            case .collections: return "square.stack.fill"
            case .settings: return "gearshape.fill"
            }
        }
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            Group {
                switch launchMode {
                #if DEBUG
                case .movieDetail:
                    MovieDetailPreviewHostView()
                case .seriesDetail:
                    SeriesDetailPreviewHostView()
                case .personDetail:
                    PersonDetailPreviewHostView()
                case .streamPicker:
                    StreamPickerPreviewHostView()
                case .playerHUD:
                    PlayerPreviewHostView(previewMode: .hud)
                case .subtitlesMenu:
                    PlayerPreviewHostView(previewMode: .subtitlesMenu)
                case .subtitleSync:
                    PlayerPreviewHostView(previewMode: .subtitleSync)
                case .playbackLoading:
                    PlayerPreviewHostView(previewMode: .loading)
                case .changeArtwork:
                    ChangeArtworkPreviewHostView()
                case .nativeControlGallery:
                    NativeControlGalleryView()
                case .nativeControlLab:
                    NativeControlLaboratoryRootView()
                #endif
                case .standard:
                    customSidebarRootView
                        .tint(.white)
                        .preferredColorScheme(.dark)
                        .environment(\.auraZoomNamespace, mediaZoomNamespace)
                }
            }
        }
        .onAppear {
            launchMode = Self.screenshotLaunchModeFromArguments()
            if case .standard(let requested) = launchMode {
                if !didRestoreSceneTab {
                    if !Self.hasScreenshotLaunchArgument && !storedSearchQuery.isEmpty && searchViewModel.query.isEmpty {
                        searchViewModel.query = storedSearchQuery
                    }
                    if let savedMoviesCat = MovieCategory(rawValue: storedMoviesCategoryRaw) {
                        moviesViewModel.selectedCategory = savedMoviesCat
                        catalogPrefs.moviesCategory = savedMoviesCat
                    }
                    if let savedSeriesCat = SeriesCategory(rawValue: storedSeriesCategoryRaw) {
                        seriesViewModel.selectedCategory = savedSeriesCat
                        catalogPrefs.seriesCategory = savedSeriesCat
                    }
                }
                if !Self.hasScreenshotLaunchArgument && !didRestoreSceneTab,
                   let persistedTab = AppTab(rawValue: storedTabRaw) {
                    selectedTab = persistedTab
                } else if selectedTab != requested {
                    selectedTab = requested
                }
                AuraNavigationMemory.shared.activeTabKey = selectedTab.rawValue
            }
            didRestoreSceneTab = true
            let activeMode: String
            switch launchMode {
            #if DEBUG
            case .movieDetail: activeMode = "MovieDetail"
            case .seriesDetail: activeMode = "SeriesDetail"
            case .personDetail: activeMode = "PersonDetail"
            case .streamPicker: activeMode = "StreamPicker"
            case .playerHUD: activeMode = "PlayerHUD"
            case .subtitlesMenu: activeMode = "SubtitlesMenu"
            case .subtitleSync: activeMode = "SubtitleSync"
            case .playbackLoading: activeMode = "PlaybackLoading"
            case .changeArtwork: activeMode = "ChangeArtwork"
            case .nativeControlGallery: activeMode = "NativeControlGallery"
            case .nativeControlLab: activeMode = "NativeControlLab"
            #endif
            case .standard(let tab): activeMode = tab.rawValue
            }
            Self.logger.notice("ContentView active tab: \(activeMode, privacy: .public)")
            #if DEBUG
            applyDebugCatalogPreviewIfRequested()
            #endif
        }
        .onChange(of: selectedTab) { _, newTab in
            storedTabRaw = newTab.rawValue
            lastSidebarFocusedTab = newTab
            AuraNavigationMemory.shared.activeTabKey = newTab.rawValue
            if newTab == .home {
                hasVisitedHome = true
            } else {
                AppThemeCoordinator.shared.clearHomePreview()
            }
        }
        .onChange(of: navMemory.sidebarOpenRequestCount) { _, _ in
            if !isSidebarExpanded && !navMemory.hasActiveDetail && !navMemory.hasActiveNestedSettings {
                openSidebar()
            }
        }
        .onChange(of: refreshCoordinator.refreshRequestCount) { _, _ in
            triggerLibraryRefresh()
        }
        .onChange(of: catalogPrefs.moviesCategory) { _, newCategory in
            if moviesViewModel.selectedCategory != newCategory {
                moviesViewModel.selectedCategory = newCategory
            }
        }
        .onChange(of: catalogPrefs.seriesCategory) { _, newCategory in
            if seriesViewModel.selectedCategory != newCategory {
                seriesViewModel.selectedCategory = newCategory
            }
        }
        .onDisappear {
            libraryRefreshTask?.cancel()
        }
        .onChange(of: searchViewModel.query) { _, newQuery in
            storedSearchQuery = newQuery
        }
        .onChange(of: moviesViewModel.selectedCategory) { _, newCategory in
            storedMoviesCategoryRaw = newCategory.rawValue
            if catalogPrefs.moviesCategory != newCategory {
                catalogPrefs.moviesCategory = newCategory
            }
        }
        .onChange(of: seriesViewModel.selectedCategory) { _, newCategory in
            storedSeriesCategoryRaw = newCategory.rawValue
            if catalogPrefs.seriesCategory != newCategory {
                catalogPrefs.seriesCategory = newCategory
            }
        }
        .onChange(of: scenePhase) { _, phase in
            guard launchMode.isStandard else { return }
            switch phase {
            case .active:
                AuraNavigationMemory.shared.activeTabKey = selectedTab.rawValue
                AuraNavigationMemory.shared.requestRestoreFocus(for: selectedTab.rawValue)
            case .background:
                storedTabRaw = selectedTab.rawValue
                storedSearchQuery = searchViewModel.query
                storedMoviesCategoryRaw = moviesViewModel.selectedCategory.rawValue
                storedSeriesCategoryRaw = seriesViewModel.selectedCategory.rawValue
                AppThemeCoordinator.shared.clearHomePreview()
            default:
                break
            }
        }
        .onOpenURL { url in
            guard let destination = Self.parseDeepLinkDestination(url) else { return }
            Self.logger.notice("Opening Top Shelf deep link: \(destination.mediaType, privacy: .public) id=\(destination.tmdbId) autoPlay=\(destination.autoPlay)")
            let hadActiveModal = showDirectPlayer
                || deepLinkDestination != nil
                || navMemory.pendingContextNavigation != nil
                || navMemory.pendingAddonNavigation != nil
            if isSidebarExpanded {
                isSidebarExpanded = false
            }
            if showDirectPlayer {
                showDirectPlayer = false
                directPlayerViewModel = nil
            }
            navMemory.pendingContextNavigation = nil
            navMemory.pendingAddonNavigation = nil
            if case .standard = launchMode {
                selectedTab = .home
            }
            if hadActiveModal {
                deepLinkDestination = nil
                Task { @MainActor in
                    await Task.yield()
                    try? await Task.sleep(for: .milliseconds(250))
                    deepLinkDestination = destination
                }
            } else {
                deepLinkDestination = destination
            }
        }
        .sheet(item: $deepLinkDestination) { dest in
            NavigationStack {
                if dest.mediaType == "series" {
                    SeriesDetailView(tmdbId: dest.tmdbId, autoPlayOnAppear: dest.autoPlay)
                } else {
                    MovieDetailView(tmdbId: dest.tmdbId, autoPlayOnAppear: dest.autoPlay)
                }
            }
            .presentationBackground(Color.black)
            .preferredColorScheme(.dark)
        }
        .onChange(of: navMemory.pendingDirectPlayback) { _, request in
            guard let request else { return }
            navMemory.pendingDirectPlayback = nil
            launchDirectPlayback(request)
        }
        .fullScreenCover(isPresented: $showDirectPlayer, onDismiss: {
            directPlayerViewModel = nil
            homeViewModel.loadContinueWatching(context: modelContext)
            homeViewModel.loadWatchedState(context: modelContext)
            homeViewModel.loadWatchlistState(context: modelContext)
        }) {
            if let playerVM = directPlayerViewModel {
                PlayerView(viewModel: playerVM)
            }
        }
    }

    @MainActor
    private func launchDirectPlayback(_ request: AuraDirectPlaybackRequest) {
        let targetId = request.tmdbId
        let targetType = request.mediaType
        let descriptor = FetchDescriptor<WatchHistory>(
            predicate: #Predicate<WatchHistory> { item in
                item.tmdbId == targetId && item.mediaType == targetType
            },
            sortBy: [SortDescriptor(\.lastWatched, order: .reverse)]
        )
        let savedHistory = try? modelContext.fetch(descriptor).first
        let resolvedSeason = targetType == "series" ? (request.seasonNumber ?? savedHistory?.seasonNumber ?? 1) : nil
        let resolvedEpisode = targetType == "series" ? (request.episodeNumber ?? savedHistory?.episodeNumber ?? 1) : nil
        let resolvedResume: Double = {
            if request.resumeTime > 0 { return request.resumeTime }
            guard let savedHistory, !savedHistory.isCompleted, savedHistory.progress < 0.90 else { return 0 }
            return savedHistory.currentTime
        }()
        let resolvedEpisodeTitle = request.episodeTitle ?? savedHistory?.episodeTitle
        let resolvedStillPath = request.episodeStillPath ?? savedHistory?.episodeStillPath

        let playerVM = PlayerViewModel()
        playerVM.loadSubtitleSettingsFromPreferences(context: modelContext)
        playerVM.configureForBackgroundResolution(
            title: request.title,
            overview: request.overview,
            backdropPath: request.backdropPath ?? savedHistory?.backdropPath,
            posterPath: request.posterPath ?? savedHistory?.posterPath,
            logoPath: request.logoPath,
            tmdbId: request.tmdbId,
            mediaType: request.mediaType,
            seasonNumber: resolvedSeason,
            episodeNumber: resolvedEpisode,
            episodeTitle: resolvedEpisodeTitle,
            episodeStillPath: resolvedStillPath,
            resumeFrom: resolvedResume
        )
        directPlayerViewModel = playerVM
        showDirectPlayer = true
        playerVM.beginBackgroundStreamResolution(context: modelContext)

        if targetType == "series", let seasonNum = resolvedSeason, let epNum = resolvedEpisode {
            Task { @MainActor [weak playerVM] in
                guard let seasonDetail = try? await TMDBService.shared.fetchSeasonDetails(
                    seriesId: request.tmdbId,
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
    }

    // MARK: - Custom Deep-Charcoal SideBar Root (Exact 3-State Visual Match + Focus Memory)

    private var rootTabCanvasColor: Color {
        selectedTab == .home ? AuraColorSystem.canvas : AuraColorSystem.charcoalCanvas
    }

    private var customSidebarRootView: some View {
        ZStack(alignment: .topLeading) {
            rootTabCanvasColor.ignoresSafeArea()

            // Active tab content canvas (isolated in its own focusSection; disabled only while sidebar is expanded).
            // Leading-edge D-Pad Left and root Menu sidebar triggers live INSIDE each tab's NavigationStack root view
            // (never on an ancestor wrapping NavigationStack, which would swallow tvOS Menu back-navigation for pushed routes).
            activeTabContentView
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .focusSection()
                .disabled(isSidebarExpanded)
                .allowsHitTesting(!isSidebarExpanded)

            if isSidebarExpanded {
                // Lightweight dimming veil behind floating sidebar with symmetric fade
                Color.black.opacity(0.46)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .transition(.opacity)
                    .zIndex(10)

                AuraFloatingSidebarPanel(
                    selectedTab: selectedTab,
                    focusedTab: $focusedSidebarTab,
                    ambientGlowColor: themeCoordinator.focusedGlowColor,
                    namespace: sidebarFocusNamespace,
                    onSelectTab: { tab in
                        selectSidebarTab(tab)
                    },
                    onDismissSidebar: {
                        closeSidebar(restoreFocus: true)
                    }
                )
                .focusSection()
                .disabled(!isSidebarExpanded)
                .allowsHitTesting(isSidebarExpanded)
                .accessibilityHidden(!isSidebarExpanded)
                .transition(
                    reduceMotion
                        ? .opacity
                        : .move(edge: .leading).combined(with: .opacity)
                )
                .zIndex(11)
            }
        }
    }

    @ViewBuilder
    private var activeTabContentView: some View {
        ZStack {
            // Keep HomeView subtree alive once visited so scroll offset, shelf state, and Focus Memory persist across tab switches.
            if hasVisitedHome || selectedTab == .home {
                NavigationStack {
                    HomeView(viewModel: homeViewModel, zoomNamespace: mediaZoomNamespace)
                        .auraTabRootNavigationDestinations(tabKey: AppTab.home.rawValue, navMemory: navMemory)
                        .onExitCommand {
                            guard !isSidebarExpanded, !navMemory.hasActiveDetail else { return }
                            if !navMemory.handleRootMenuPress(for: AppTab.home.rawValue) {
                                openSidebar()
                            }
                        }
                }
                .background(Color.black.ignoresSafeArea())
                .opacity(selectedTab == .home ? 1 : 0)
                .transaction { $0.animation = nil }
                .disabled(selectedTab != .home)
                .allowsHitTesting(selectedTab == .home)
                .accessibilityHidden(selectedTab != .home)
            }

            switch selectedTab {
            case .home:
                EmptyView()

            case .search:
                NavigationStack {
                    SearchView(viewModel: searchViewModel, onOpenSidebar: openSidebar)
                        .auraTabRootNavigationDestinations(tabKey: AppTab.search.rawValue, navMemory: navMemory)
                }
                .background(AuraColorSystem.charcoalCanvas.ignoresSafeArea())

            case .series:
                NavigationStack {
                    SeriesView(viewModel: seriesViewModel)
                        .auraTabRootNavigationDestinations(tabKey: AppTab.series.rawValue, navMemory: navMemory)
                        .onExitCommand {
                            guard !isSidebarExpanded, !navMemory.hasActiveDetail else { return }
                            if !navMemory.handleRootMenuPress(for: AppTab.series.rawValue) {
                                openSidebar()
                            }
                        }
                }
                .background(AuraColorSystem.charcoalCanvas.ignoresSafeArea())

            case .movies:
                NavigationStack {
                    MoviesView(viewModel: moviesViewModel)
                        .auraTabRootNavigationDestinations(tabKey: AppTab.movies.rawValue, navMemory: navMemory)
                        .onExitCommand {
                            guard !isSidebarExpanded, !navMemory.hasActiveDetail else { return }
                            if !navMemory.handleRootMenuPress(for: AppTab.movies.rawValue) {
                                openSidebar()
                            }
                        }
                }
                .background(AuraColorSystem.charcoalCanvas.ignoresSafeArea())

            case .collections:
                NavigationStack {
                    CollectionsView(
                        referenceMovies: moviesViewModel.popularMovies + homeViewModel.trendingMovies,
                        referenceSeries: seriesViewModel.popularSeries + homeViewModel.trendingSeries
                    )
                    .auraTabRootNavigationDestinations(tabKey: AppTab.collections.rawValue, navMemory: navMemory)
                    .onExitCommand {
                        guard !isSidebarExpanded, !navMemory.hasActiveDetail else { return }
                        if !navMemory.handleRootMenuPress(for: AppTab.collections.rawValue) {
                            openSidebar()
                        }
                    }
                }
                .background(AuraColorSystem.charcoalCanvas.ignoresSafeArea())

            case .settings:
                SettingsView(onOpenSidebar: openSidebar)
                    .background(AuraColorSystem.charcoalCanvas.ignoresSafeArea())
            }
        }
    }

    private func openSidebar() {
        guard !isSidebarExpanded else { return }
        let targetTab = selectedTab
        lastSidebarFocusedTab = targetTab
        focusedSidebarTab = targetTab
        if reduceMotion {
            isSidebarExpanded = true
        } else {
            withAnimation(AuraMotion.sidebarSpring) {
                isSidebarExpanded = true
            }
        }
        Task { @MainActor in
            await Task.yield()
            if isSidebarExpanded {
                focusedSidebarTab = targetTab
            }
        }
    }

    private func closeSidebar(restoreFocus: Bool) {
        guard isSidebarExpanded else { return }
        if let focused = focusedSidebarTab {
            lastSidebarFocusedTab = focused
        }
        let tabKey = selectedTab.rawValue
        // Synchronously arm the tab-return guard BEFORE removing the sidebar so HeroSlideButton.canBecomeFocused
        // yields on frame 0; then trigger restoreTick on the next main-actor turn once the content subtree is enabled.
        if restoreFocus && selectedTab == .home {
            AuraNavigationMemory.shared.armTabReturnFocusGuard(tab: tabKey)
        }
        focusedSidebarTab = nil
        if reduceMotion {
            isSidebarExpanded = false
        } else {
            withAnimation(AuraMotion.sidebarSpring) {
                isSidebarExpanded = false
            }
        }
        if restoreFocus {
            Task { @MainActor in
                await Task.yield()
                guard !isSidebarExpanded, selectedTab.rawValue == tabKey else { return }
                AuraNavigationMemory.shared.requestRestoreFocus(for: tabKey)
            }
        }
    }

    private func selectSidebarTab(_ tab: AppTab) {
        let tabKey = tab.rawValue
        if tab == .home {
            hasVisitedHome = true
            AuraNavigationMemory.shared.armTabReturnFocusGuard(tab: tabKey)
        }
        selectedTab = tab
        lastSidebarFocusedTab = tab
        focusedSidebarTab = nil
        if reduceMotion {
            isSidebarExpanded = false
        } else {
            withAnimation(AuraMotion.sidebarSpring) {
                isSidebarExpanded = false
            }
        }
        Task { @MainActor in
            await Task.yield()
            guard !isSidebarExpanded, selectedTab == tab else { return }
            AuraNavigationMemory.shared.requestRestoreFocus(for: tabKey)
        }
    }

    private func triggerLibraryRefresh() {
        let coordinator = refreshCoordinator
        guard !coordinator.isRefreshing else { return }

        coordinator.isRefreshing = true
        coordinator.statusMessage = nil
        libraryRefreshTask?.cancel()
        let homeVM = homeViewModel
        let seriesVM = seriesViewModel
        let moviesVM = moviesViewModel
        let context = modelContext
        libraryRefreshTask = Task { @MainActor in
            await Self.performSidebarRefresh(
                home: { await homeVM.refresh(context: context) },
                series: { await seriesVM.loadSeries(force: true) },
                movies: { await moviesVM.loadMovies(force: true) }
            )
            coordinator.isRefreshing = false
            guard !Task.isCancelled else { return }
            coordinator.statusMessage = "Library & catalogs updated"
        }
    }

    @MainActor
    static func performSidebarRefresh(
        home: @MainActor () async -> Void,
        series: @escaping @Sendable () async -> Void,
        movies: @escaping @Sendable () async -> Void
    ) async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                await series()
            }
            group.addTask {
                await movies()
            }
            await home()
        }
    }

    static func parseDeepLink(_ url: URL) -> (mediaType: String, tmdbId: Int, autoPlay: Bool)? {
        guard url.scheme?.lowercased() == "auratv" else { return nil }
        let host = url.host?.lowercased() ?? ""
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let queryItems = components?.queryItems ?? []
        let autoPlayRaw = queryItems.first(where: { $0.name.lowercased() == "autoplay" })?.value?.lowercased()
        let autoPlay = (autoPlayRaw == "1" || autoPlayRaw == "true")

        if host == "detail" {
            let typeVal = queryItems.first(where: { $0.name == "type" })?.value?.lowercased() ?? "movie"
            if let rawId = queryItems.first(where: { $0.name == "id" })?.value,
               let tmdbId = Int(rawId), tmdbId > 0 {
                let normalizedType = (typeVal == "series" || typeVal == "tv") ? "series" : "movie"
                return (mediaType: normalizedType, tmdbId: tmdbId, autoPlay: autoPlay)
            }
        }

        if (host == "movie" || host == "series" || host == "tv"),
           let idSegment = url.pathComponents.first(where: { Int($0) != nil }),
           let tmdbId = Int(idSegment), tmdbId > 0 {
            let normalizedType = (host == "series" || host == "tv") ? "series" : "movie"
            return (mediaType: normalizedType, tmdbId: tmdbId, autoPlay: autoPlay)
        }

        return nil
    }

    private static func parseDeepLinkDestination(_ url: URL) -> DeepLinkDestination? {
        guard let parsed = parseDeepLink(url) else { return nil }
        return DeepLinkDestination(mediaType: parsed.mediaType, tmdbId: parsed.tmdbId, autoPlay: parsed.autoPlay)
    }

    #if DEBUG
    @MainActor
    private func applyDebugCatalogPreviewIfRequested() {
        let args = ProcessInfo.processInfo.arguments
        let wantsCatalogSeed = args.contains("-previewCatalogSeed")
        let wantsSearchQuery = args.firstIndex(of: "-searchQuery")
        let wantsSearchEmpty = args.contains("-searchEmpty")
        let wantsSearchFailure = args.contains("-searchFailure")
        let wantsSearchClearRecent = args.contains("-searchClearRecent")
        guard !didApplyDebugCatalogSeed,
              (wantsCatalogSeed || wantsSearchQuery != nil || wantsSearchEmpty || wantsSearchFailure || wantsSearchClearRecent) else {
            return
        }
        didApplyDebugCatalogSeed = true

        if wantsSearchClearRecent {
            searchViewModel.clearRecentSearches()
            searchViewModel.clearSearch()
        }

        if wantsCatalogSeed {
            ScreenshotPreviewStoreFactory.seedStandardPreviewCatalogIfNeeded(
                context: modelContext,
                homeViewModel: homeViewModel,
                moviesViewModel: moviesViewModel,
                seriesViewModel: seriesViewModel,
                searchViewModel: searchViewModel
            )
        }

        if wantsSearchEmpty {
            let query = (wantsSearchQuery.flatMap { args.indices.contains($0 + 1) ? args[$0 + 1] : nil }) ?? "zxqjv-no-match"
            searchViewModel.applyDebugSearchEmpty(query: query)
        } else if wantsSearchFailure {
            let query = (wantsSearchQuery.flatMap { args.indices.contains($0 + 1) ? args[$0 + 1] : nil }) ?? "Skyfall"
            searchViewModel.applyDebugSearchFailure(query: query)
        } else if !wantsCatalogSeed, let idx = wantsSearchQuery, args.indices.contains(idx + 1) {
            searchViewModel.applyDebugSearchPreview(query: args[idx + 1])
        }

        if let homeFocusIdx = args.firstIndex(of: "-homeFocus"), args.indices.contains(homeFocusIdx + 1) {
            switch args[homeFocusIdx + 1].lowercased() {
            case "cw":
                navMemory.requestProgrammaticFocus(tab: AppTab.home.rawValue, itemId: "cw_movie_37724", scrollId: "home_row_cw")
            case "landscape":
                let movieId = homeViewModel.trendingMovies.first?.id ?? 37724
                navMemory.requestProgrammaticFocus(tab: AppTab.home.rawValue, itemId: "home_movie_\(movieId)", scrollId: "home_row_\(HomeCatalogRowConfig.moviesID)")
            default:
                break
            }
        } else if wantsSearchQuery != nil,
                  !args.contains("-searchKeepKeyboardFocus"),
                  !wantsSearchEmpty,
                  !wantsSearchFailure,
                  case .standard(let activeTab) = launchMode,
                  activeTab == .search {
            navMemory.requestProgrammaticFocus(tab: AppTab.search.rawValue, itemId: "search_movie_37724")
        }
    }
    #endif
}

// MARK: - Floating Deep-Charcoal SideBar Panel (Exact 3-State Visual Match + Ambient Right-Edge Bleed)

private struct AuraFloatingSidebarPanel: View {
    let selectedTab: ContentView.AppTab
    var focusedTab: FocusState<ContentView.AppTab?>.Binding
    let ambientGlowColor: Color
    let namespace: Namespace.ID
    let onSelectTab: (ContentView.AppTab) -> Void
    let onDismissSidebar: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Namespace private var pillNamespace

    private var ambientEdgeTint: Color {
        ambientGlowColor == .clear
            ? Color(red: 148.0 / 255.0, green: 52.0 / 255.0, blue: 44.0 / 255.0)
            : ambientGlowColor
    }

    var body: some View {
        let panelShape = RoundedRectangle(cornerRadius: 28, style: .continuous)

        VStack(alignment: .leading, spacing: 12) {
            ForEach(ContentView.AppTab.allCases, id: \.self) { tab in
                AuraSidebarRowButton(
                    tab: tab,
                    isSelected: tab == selectedTab,
                    isFocused: focusedTab.wrappedValue == tab,
                    pillNamespace: pillNamespace,
                    reduceMotion: reduceMotion
                ) {
                    onSelectTab(tab)
                }
                .focused(focusedTab, equals: tab)
                .prefersDefaultFocus(tab == selectedTab, in: namespace)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 20)
        .frame(width: 344, alignment: .leading)
        .background {
            ZStack {
                // Layer 1: Real system dark frosted glass blur so background artwork subtly bleeds through
                if reduceTransparency {
                    panelShape.fill(AuraColorSystem.reducedTransparencySurface)
                } else {
                    panelShape
                        .fill(.regularMaterial)
                        .environment(\.colorScheme, .dark)
                }

                // Layer 2: Deep black tint overlay keeping the sidebar rich charcoal-black (never washed-out gray/blue)
                panelShape.fill(Color.black.opacity(reduceTransparency ? 0.40 : 0.72))

                // Subtle ambient right-edge tone bleed from underlying artwork
                if !reduceTransparency {
                    RadialGradient(
                        stops: [
                            .init(color: ambientEdgeTint.opacity(0.16), location: 0.0),
                            .init(color: ambientEdgeTint.opacity(0.05), location: 0.48),
                            .init(color: .clear, location: 1.0)
                        ],
                        center: UnitPoint(x: 1.02, y: 0.72),
                        startRadius: 12,
                        endRadius: 240
                    )
                    .clipShape(panelShape)
                }
            }
        }
        .overlay(
            panelShape.strokeBorder(Color.white.opacity(0.09), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.76), radius: 36, x: 14, y: 12)
        .padding(.leading, 36)
        .padding(.top, 36)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .ignoresSafeArea()
        .focusScope(namespace)
        .defaultFocus(focusedTab, selectedTab)
        .onMoveCommand { direction in
            if direction == .right {
                onDismissSidebar()
            }
        }
        .onExitCommand {
            onDismissSidebar()
        }
        .animation(reduceMotion ? nil : AuraMotion.sidebarFocusGlideSpring, value: focusedTab.wrappedValue)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("aura-sidebar-panel")
    }
}

private struct AuraSidebarRowButton: View {
    let tab: ContentView.AppTab
    let isSelected: Bool
    let isFocused: Bool
    let pillNamespace: Namespace.ID
    let reduceMotion: Bool
    let action: () -> Void

    private var iconTint: Color {
        if isFocused { return AuraColorSystem.focusedDarkInk }
        if isSelected { return .white }
        return Color.white.opacity(0.84)
    }

    private var labelTint: Color {
        if isFocused { return AuraColorSystem.focusedDarkInk }
        if isSelected { return .white }
        return Color.white.opacity(0.80)
    }

    private var iconBadgeFill: Color {
        if isFocused { return Color.black.opacity(0.09) }
        if isSelected { return Color.white.opacity(0.12) }
        return Color.white.opacity(0.10)
    }

    var body: some View {
        let rowShape = RoundedRectangle(cornerRadius: 18, style: .continuous)

        Button(action: action) {
            HStack(spacing: 18) {
                ZStack {
                    Circle()
                        .fill(iconBadgeFill)
                        .frame(width: 44, height: 44)

                    Image(systemName: tab.iconName)
                        .font(.system(size: 21, weight: isFocused || isSelected ? .semibold : .medium))
                        .foregroundStyle(iconTint)
                }

                Text(tab.rawValue)
                    .font(.caption.weight(isFocused || isSelected ? .semibold : .medium))
                    .foregroundStyle(labelTint)
                    .lineLimit(1)

                Spacer(minLength: 8)
            }
            .padding(.horizontal, 14)
            .frame(width: 312, height: 68, alignment: .leading)
            .background {
                if isFocused {
                    rowShape
                        .fill(Color.white)
                        .matchedGeometryEffect(id: "sidebarFocusPill", in: pillNamespace)
                        .shadow(color: Color.black.opacity(0.42), radius: 14, x: 0, y: 6)
                } else if isSelected {
                    rowShape
                        .fill(Color.white.opacity(0.14))
                } else {
                    // Preserves full 312x68 hit & accessibility frame while staying visually transparent on the sidebar.
                    rowShape
                        .fill(Color.white.opacity(0.001))
                }
            }
            .contentShape(rowShape)
            .scaleEffect(isFocused && !reduceMotion ? 1.015 : 1.0)
            .animation(reduceMotion ? nil : AuraMotion.sidebarFocusGlideSpring, value: isFocused)
        }
        .buttonStyle(AuraTactilePlatterFreeButtonStyle())
        .focusEffectDisabled()
        .accessibilityLabel(tab.rawValue)
        .accessibilityIdentifier("sidebar-tab-\(tab.rawValue.lowercased())")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Root Context Navigation Destinations (Scoped per Tab NavigationStack)

private extension View {
    func auraTabRootNavigationDestinations(
        tabKey: String,
        navMemory: AuraNavigationMemory
    ) -> some View {
        self
            .navigationDestination(item: Binding(
                get: {
                    let owner = navMemory.pendingContextTabKey ?? navMemory.activeTabKey
                    return owner == tabKey ? navMemory.pendingContextNavigation : nil
                },
                set: { newValue in
                    navMemory.pendingContextNavigation = newValue
                    if newValue == nil {
                        navMemory.pendingContextTabKey = nil
                    }
                }
            )) { target in
                if target.mediaType == "series" {
                    SeriesDetailView(
                        tmdbId: target.tmdbId,
                        autoPlayOnAppear: target.autoPlay && !target.forcePicker,
                        forceStreamPickerOnAppear: target.forcePicker,
                        initialTitle: target.title,
                        initialPosterPath: target.posterPath,
                        initialBackdropPath: target.backdropPath
                    )
                } else {
                    MovieDetailView(
                        tmdbId: target.tmdbId,
                        autoPlayOnAppear: target.autoPlay && !target.forcePicker,
                        forceStreamPickerOnAppear: target.forcePicker,
                        initialTitle: target.title,
                        initialPosterPath: target.posterPath,
                        initialBackdropPath: target.backdropPath
                    )
                }
            }
            .navigationDestination(item: Binding(
                get: {
                    let owner = navMemory.pendingAddonTabKey ?? navMemory.activeTabKey
                    return owner == tabKey ? navMemory.pendingAddonNavigation : nil
                },
                set: { newValue in
                    navMemory.pendingAddonNavigation = newValue
                    if newValue == nil {
                        navMemory.pendingAddonTabKey = nil
                    }
                }
            )) { addonItem in
                CatalogItemDestinationView(item: addonItem)
            }
    }
}

#if DEBUG
enum ScreenshotPreviewStoreFactory {
    /// Sample stream options shared between StreamPickerSheet previews and deterministic DEBUG UI tests.
    static let samplePreviewStreams: [StremioStream] = [
        StremioStream(
            name: "[RD+] Torrentio\n4K DV",
            title: "Skyfall.2012.2160p.UHD.BluRay.DoVi.TrueHD.7.1.HEVC\n💾 42.8 GB · ⚡ Cached",
            url: "https://cdn.example/preview-4k.mkv"
        ),
        StremioStream(
            name: "[PM+] MediaFusion\n4K HDR10",
            title: "Skyfall.2012.2160p.WEB-DL.HDR10.DDP5.1.Atmos.HEVC-FLUX\n💾 24.6 GB · ⚡ Cached",
            url: "https://cdn.example/preview-4k-hdr.mkv"
        ),
        StremioStream(
            name: "Comet\n1080p BluRay",
            title: "Skyfall.2012.1080p.BluRay.Atmos.x264-ETHEL\n💾 14.2 GB",
            url: "https://cdn.example/preview-1080p.mkv"
        ),
        StremioStream(
            name: "Peerflix\n1080p WEB-DL",
            title: "Skyfall.2012.1080p.WEB-DL.AAC.5.1.H264-playWEB\n💾 6.8 GB",
            url: "https://cdn.example/preview-webdl.mkv"
        )
    ]

    /// Builds an isolated in-memory SwiftData container for DEBUG screenshot & UI test fixtures
    /// so preview launches never insert or mutate real persistent user watch history.
    @MainActor
    static func seedHomeContinueWatchingIfNeeded(context: ModelContext) {
        let historyDescriptor = FetchDescriptor<WatchHistory>()
        if (try? context.fetch(historyDescriptor).isEmpty) ?? true {
            context.insert(
                WatchHistory(
                    tmdbId: 37724,
                    mediaType: "movie",
                    title: "Skyfall",
                    posterPath: "/d0IVecFQvsGdSbnMAHqiYsNYaJT.jpg",
                    backdropPath: "/wkA622CCN2X0uwpgqYEOnUYEDf5.jpg",
                    currentTime: 2400,
                    totalDuration: 8580,
                    lastWatched: Date(),
                    isCompleted: false
                )
            )
            context.insert(
                WatchHistory(
                    tmdbId: 1396,
                    mediaType: "series",
                    title: "Breaking Bad",
                    posterPath: "/anFx9aTOOYqgS3v7x3R84Kz67ly.jpg",
                    backdropPath: "/tsRy63Mu5cu8etL1X7ZLyf7UP1M.jpg",
                    currentTime: 900,
                    totalDuration: 2820,
                    seasonNumber: 1,
                    episodeNumber: 1,
                    episodeTitle: "Pilot",
                    lastWatched: Date().addingTimeInterval(-3600),
                    isCompleted: false
                )
            )
            context.insert(
                WatchHistory(
                    tmdbId: 335984,
                    mediaType: "movie",
                    title: "Blade Runner 2049",
                    posterPath: "/gajva2L0rPYkEWjzgFlBXCAVBE5.jpg",
                    backdropPath: "/gNdLJU9TxrpGx4dkZidjys3fyy0.jpg",
                    currentTime: 3600,
                    totalDuration: 9780,
                    lastWatched: Date().addingTimeInterval(-7200),
                    isCompleted: false
                )
            )
            context.insert(
                WatchHistory(
                    tmdbId: 95396,
                    mediaType: "series",
                    title: "Severance",
                    posterPath: "/pPHpeI2X1qEd1CS1SeyrdhZ4qnT.jpg",
                    backdropPath: "/ixgFmf1X59PUZam2qbAfskx2gQr.jpg",
                    currentTime: 1440,
                    totalDuration: 3000,
                    seasonNumber: 2,
                    episodeNumber: 4,
                    episodeTitle: "Woe's Hollow",
                    lastWatched: Date().addingTimeInterval(-10800),
                    isCompleted: false
                )
            )
            context.insert(
                WatchHistory(
                    tmdbId: 157336,
                    mediaType: "movie",
                    title: "Interstellar",
                    posterPath: "/yQvGrMoipbRoddT0ZR8tPoR7NfX.jpg",
                    backdropPath: "/8sNiAPPYU14PUepFNeSNGUTiHW.jpg",
                    currentTime: 4800,
                    totalDuration: 10140,
                    lastWatched: Date().addingTimeInterval(-14400),
                    isCompleted: false
                )
            )
        }
        try? context.save()
    }

    @MainActor
    static func seedStandardPreviewCatalogIfNeeded(
        context: ModelContext,
        homeViewModel: HomeViewModel,
        moviesViewModel: MoviesViewModel,
        seriesViewModel: SeriesViewModel,
        searchViewModel: SearchViewModel
    ) {
        seedHomeContinueWatchingIfNeeded(context: context)

        let watchlistDescriptor = FetchDescriptor<WatchlistItem>()
        if (try? context.fetch(watchlistDescriptor).isEmpty) ?? true {
            let now = Date()
            context.insert(WatchlistItem(tmdbId: 37724, mediaType: "movie", title: "Skyfall", posterPath: "/d0IVecFQvsGdSbnMAHqiYsNYaJT.jpg", backdropPath: "/wkA622CCN2X0uwpgqYEOnUYEDf5.jpg", addedDate: now))
            context.insert(WatchlistItem(tmdbId: 1396, mediaType: "series", title: "Breaking Bad", posterPath: "/anFx9aTOOYqgS3v7x3R84Kz67ly.jpg", backdropPath: "/tsRy63Mu5cu8etL1X7ZLyf7UP1M.jpg", addedDate: now.addingTimeInterval(-60)))
            context.insert(WatchlistItem(tmdbId: 335984, mediaType: "movie", title: "Blade Runner 2049", posterPath: "/gajva2L0rPYkEWjzgFlBXCAVBE5.jpg", backdropPath: "/gNdLJU9TxrpGx4dkZidjys3fyy0.jpg", addedDate: now.addingTimeInterval(-120)))
            context.insert(WatchlistItem(tmdbId: 100088, mediaType: "series", title: "The Last of Us", posterPath: "/dmo6TYuuJgaYinXBPjrgG9mB5od.jpg", backdropPath: "/lY2DhbA7Hy44fAKddr06UrXWWaQ.jpg", addedDate: now.addingTimeInterval(-180)))
            context.insert(WatchlistItem(tmdbId: 157336, mediaType: "movie", title: "Interstellar", posterPath: "/yQvGrMoipbRoddT0ZR8tPoR7NfX.jpg", backdropPath: "/8sNiAPPYU14PUepFNeSNGUTiHW.jpg", addedDate: now.addingTimeInterval(-240)))
            context.insert(WatchlistItem(tmdbId: 95396, mediaType: "series", title: "Severance", posterPath: "/pPHpeI2X1qEd1CS1SeyrdhZ4qnT.jpg", backdropPath: "/ixgFmf1X59PUZam2qbAfskx2gQr.jpg", addedDate: now.addingTimeInterval(-300)))
            context.insert(WatchlistItem(tmdbId: 438631, mediaType: "movie", title: "Dune", posterPath: "/v1tRXZ4JtD2Iv6fjkPvT4GiwslV.jpg", backdropPath: "/xS0g3s4blsiPmtpjjb7chFjI1ip.jpg", addedDate: now.addingTimeInterval(-360)))
            context.insert(WatchlistItem(tmdbId: 60059, mediaType: "series", title: "Better Call Saul", posterPath: "/fC2HDm5t0kHl7mTm7jxMR31b7by.jpg", backdropPath: "/rfxryDIv8huejujg4JueDJx8zCz.jpg", addedDate: now.addingTimeInterval(-420)))
        }
        try? context.save()

        homeViewModel.applyDebugCatalogPreviewIfEmpty(context: context)
        moviesViewModel.applyDebugCatalogPreviewIfEmpty()
        seriesViewModel.applyDebugCatalogPreviewIfEmpty()

        let args = ProcessInfo.processInfo.arguments
        if let qIdx = args.firstIndex(of: "-searchQuery"), args.indices.contains(qIdx + 1) {
            searchViewModel.applyDebugSearchPreview(query: args[qIdx + 1])
        }
    }

    @MainActor
    static func makeMovieDetailPreviewContainer() -> ModelContainer {
        let container = AuraTVApp.makeResilientModelContainer(inMemory: true)
        let context = container.mainContext
        let descriptor = FetchDescriptor<WatchHistory>(
            predicate: #Predicate<WatchHistory> { item in
                item.tmdbId == 37724 && item.mediaType == "movie"
            }
        )
        if !ProcessInfo.processInfo.arguments.contains("-noResumeProgress"),
           (try? context.fetch(descriptor).first) == nil {
            let demoProgress = WatchHistory(
                tmdbId: 37724,
                mediaType: "movie",
                title: "Skyfall",
                backdropPath: "/wkA622CCN2X0uwpgqYEOnUYEDf5.jpg",
                currentTime: 2400,
                totalDuration: 8580,
                lastWatched: Date(),
                isCompleted: false
            )
            context.insert(demoProgress)
            try? context.save()
        }
        return container
    }

    @MainActor
    static func makeSeriesDetailPreviewContainer() -> ModelContainer {
        let container = AuraTVApp.makeResilientModelContainer(inMemory: true)
        let context = container.mainContext
        let descriptor = FetchDescriptor<WatchHistory>(
            predicate: #Predicate<WatchHistory> { item in
                item.tmdbId == 1396 && item.mediaType == "series"
            }
        )
        if !ProcessInfo.processInfo.arguments.contains("-noResumeProgress"),
           (try? context.fetch(descriptor).first) == nil {
            let demoProgress = WatchHistory(
                tmdbId: 1396,
                mediaType: "series",
                title: "Breaking Bad",
                currentTime: 900,
                totalDuration: 2820,
                seasonNumber: 1,
                episodeNumber: 1,
                episodeTitle: "Pilot",
                lastWatched: Date(),
                isCompleted: false
            )
            context.insert(demoProgress)
            try? context.save()
        }
        return container
    }
}

private struct PersonDetailPreviewHostView: View {
    @State private var previewContainer: ModelContainer = AuraTVApp.makeResilientModelContainer(inMemory: true)

    var body: some View {
        NavigationStack {
            PersonDetailView(
                personId: 8784,
                initialName: "Daniel Craig",
                initialProfilePath: "/iFerDZUmC5Fu26i4qI8xnUVEHc7.jpg",
                initialKnownFor: "Acting"
            )
        }
        .modelContainer(previewContainer)
        .preferredColorScheme(.dark)
    }
}

private struct MovieDetailPreviewHostView: View {
    @State private var previewContainer: ModelContainer = ScreenshotPreviewStoreFactory.makeMovieDetailPreviewContainer()

    var body: some View {
        NavigationStack {
            MovieDetailView(tmdbId: 37724, initialTitle: "Skyfall")
        }
        .modelContainer(previewContainer)
        .preferredColorScheme(.dark)
    }
}

private struct SeriesDetailPreviewHostView: View {
    @State private var previewContainer: ModelContainer = ScreenshotPreviewStoreFactory.makeSeriesDetailPreviewContainer()

    var body: some View {
        NavigationStack {
            SeriesDetailView(tmdbId: 1396, initialTitle: "Breaking Bad")
        }
        .modelContainer(previewContainer)
        .preferredColorScheme(.dark)
    }
}

private struct StreamPickerPreviewHostView: View {
    @State private var selectedStreamId: String?
    @State private var progressiveStreams: [StremioStream]
    @State private var progressiveLoadingMore: Bool

    init() {
        let isProgressive = ProcessInfo.processInfo.arguments.contains("-previewProgressiveStreams")
        let all = ScreenshotPreviewStoreFactory.samplePreviewStreams
        if isProgressive, all.count >= 4 {
            _selectedStreamId = State(initialValue: nil)
            _progressiveStreams = State(initialValue: [all[1], all[2]])
            _progressiveLoadingMore = State(initialValue: true)
        } else {
            _selectedStreamId = State(initialValue: "https://cdn.example/preview-4k.mkv")
            _progressiveStreams = State(initialValue: [])
            _progressiveLoadingMore = State(initialValue: false)
        }
    }

    private var isLoadingPreview: Bool {
        ProcessInfo.processInfo.arguments.contains("-previewStreamLoading")
    }

    private var isEmptyPreview: Bool {
        ProcessInfo.processInfo.arguments.contains("-previewStreamEmpty")
    }

    private var isProgressivePreview: Bool {
        ProcessInfo.processInfo.arguments.contains("-previewProgressiveStreams")
    }

    private var previewErrorMessage: String? {
        ProcessInfo.processInfo.arguments.contains("-previewStreamError")
            ? "Unable to reach configured stream providers."
            : nil
    }

    private var previewStreams: [StremioStream] {
        if isLoadingPreview || isEmptyPreview || previewErrorMessage != nil {
            return []
        }
        if isProgressivePreview {
            return progressiveStreams
        }
        return ScreenshotPreviewStoreFactory.samplePreviewStreams
    }

    var body: some View {
        StreamPickerSheet(
            title: "Skyfall",
            streams: previewStreams,
            selectedStream: previewStreams.first(where: { $0.id == selectedStreamId }),
            isLoadingMore: isLoadingPreview || (isProgressivePreview && progressiveLoadingMore),
            subtitle: "Skyfall",
            mediaType: "movie",
            tmdbId: 37724,
            backdropPath: "/wkA622CCN2X0uwpgqYEOnUYEDf5.jpg",
            posterPath: "/d0IVecFQvsGdSbnMAHqiYsNYaJT.jpg",
            logoPath: "/3FJMB018u5gvnDl7dv0IMVSWym9.png",
            metadataText: "2012 · PG-13 · 2h 23m · Action, Adventure",
            errorMessage: previewErrorMessage,
            onRetry: {},
            onSelect: { stream in
                selectedStreamId = stream.id
            },
            onDismiss: {}
        )
        .preferredColorScheme(.dark)
        .task {
            guard isProgressivePreview else { return }
            let all = ScreenshotPreviewStoreFactory.samplePreviewStreams
            guard all.count >= 4 else { return }
            try? await Task.sleep(for: .milliseconds(5000))
            guard !Task.isCancelled else { return }
            // Progressively prepend Torrentio ahead of the focused MediaFusion card and append Peerflix
            progressiveStreams = all
            progressiveLoadingMore = false
        }
    }
}

private struct ChangeArtworkPreviewHostView: View {
    @State private var previewContainer: ModelContainer = AuraTVApp.makeResilientModelContainer(inMemory: true)

    var body: some View {
        NavigationStack {
            ChangeArtworkView(
                tmdbId: 37724,
                mediaType: "movie",
                title: "Skyfall",
                defaultPosterPath: "/d0IVecFQvsGdSbnMAHqiYsNYaJT.jpg",
                defaultBackdropPath: "/wkA622CCN2X0uwpgqYEOnUYEDf5.jpg",
                defaultLogoPath: "/3FJMB018u5gvnDl7dv0IMVSWym9.png"
            )
        }
        .modelContainer(previewContainer)
        .preferredColorScheme(.dark)
    }
}

private struct PlayerPreviewHostView: View {
    let previewMode: PlayerViewModel.PreviewScreenMode
    @State private var previewContainer: ModelContainer = AuraTVApp.makeResilientModelContainer(inMemory: true)
    @State private var playerViewModel = PlayerViewModel()
    @State private var isReady = false

    var body: some View {
        ZStack {
            Color.auraBackground.ignoresSafeArea()
            if isReady {
                PlayerView(viewModel: playerViewModel)
            }
        }
        .modelContainer(previewContainer)
        .preferredColorScheme(.dark)
        .onAppear {
            if !isReady {
                playerViewModel.configurePreviewHUD(mode: previewMode)
                isReady = true
            }
        }
    }
}
#endif
