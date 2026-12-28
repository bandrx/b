import SwiftUI
import SwiftData

// MARK: - Settings Categories (Reference Hierarchy — Only Real Implemented Sections Shown)

enum SettingsCategory: String, CaseIterable, Identifiable, Hashable, Sendable {
    case playback = "Playback"
    case subtitles = "Subtitles"
    case skipIntroCredits = "Skip Intro & Credits"
    case appearance = "Appearance"
    case library = "Library"
    case serversAccounts = "Servers & Accounts"
    case trakt = "Trakt"
    case artworkMetadata = "Artwork & Metadata"
    case about = "About"

    var id: String { rawValue }

    /// Sections that have real, working settings implemented in AuraTV today.
    /// Future sections (e.g. `.trakt`) remain modeled here for clean enablement without shipping dead tabs.
    var isImplemented: Bool {
        switch self {
        case .trakt:
            return false
        case .playback, .subtitles, .skipIntroCredits, .appearance,
             .library, .serversAccounts, .artworkMetadata, .about:
            return true
        }
    }

    static var visibleCategories: [SettingsCategory] {
        allCases.filter(\.isImplemented)
    }

    var accessibilitySlug: String {
        switch self {
        case .playback: return "playback"
        case .subtitles: return "subtitles"
        case .skipIntroCredits: return "skip-intro-credits"
        case .appearance: return "appearance"
        case .library: return "library"
        case .serversAccounts: return "servers-accounts"
        case .trakt: return "trakt"
        case .artworkMetadata: return "artwork-metadata"
        case .about: return "about"
        }
    }

    var iconName: String {
        switch self {
        case .playback: return "play.rectangle"
        case .subtitles: return "captions.bubble"
        case .skipIntroCredits: return "forward.end"
        case .appearance: return "circle.lefthalf.filled"
        case .library: return "books.vertical"
        case .serversAccounts: return "list.bullet.rectangle"
        case .trakt: return "checkmark.circle"
        case .artworkMetadata: return "photo.on.rectangle"
        case .about: return "info.circle"
        }
    }

    var summarySubtitle: String {
        switch self {
        case .playback:
            return "How titles start, what plays next, and which player and audio Aura uses."
        case .subtitles:
            return "Languages, Mini LED-safe look of the text, custom fonts, and live translation."
        case .skipIntroCredits:
            return "What happens at intros, recaps, and end credits during playback."
        case .appearance:
            return "Interface language, Home layout, catalog views, and spoiler protection."
        case .library:
            return "Library refresh, JSON addons, backup & restore, cache, and watch history."
        case .serversAccounts:
            return "Phone QR onboarding, addon validation, TMDB, MDBList, and subtitle keys."
        case .trakt:
            return "Scrobbling and watched history with Trakt."
        case .artworkMetadata:
            return "Transparent title logos, artwork language preferences, and subtitle auto-sync."
        case .about:
            return "AuraTV version details, video engine, and platform specifications."
        }
    }
}

// MARK: - Testable Single-Focus-Highlight Policy (At Most ONE White Highlight)

enum AuraSettingsRowVisualState: Equatable, Sendable {
    case focused          // Pure solid white capsule highlight — at most ONE control on screen
    case selectedInactive // Rounded dark-gray capsule while right pane is active
    case idle             // Floating muted icon & text directly on charcoal background
}

enum AuraSettingsHighlightPolicy {
    static func visualState(
        for category: SettingsCategory,
        selectedCategory: SettingsCategory,
        focusedCategory: SettingsCategory?
    ) -> AuraSettingsRowVisualState {
        if focusedCategory == category {
            return .focused
        }
        if selectedCategory == category {
            return .selectedInactive
        }
        return .idle
    }

    static func prominentWhiteCount(
        selectedCategory: SettingsCategory,
        focusedCategory: SettingsCategory?
    ) -> Int {
        SettingsCategory.allCases.filter {
            visualState(for: $0, selectedCategory: selectedCategory, focusedCategory: focusedCategory) == .focused
        }.count
    }
}

// MARK: - Settings Navigation Routes & Focus Targets

private enum SettingsRoute: Hashable {
    case subtitleStyle
    case subtitleSize
    case customFonts
    case firstLanguage
    case secondLanguage
    case aiTranslation
    case homeLayout
    case backupRestore
    case addonsAndKeys
}

private enum SettingsFocusTarget: Hashable {
    case backPill
    case category(SettingsCategory)
    case detailRow(String)
}

// MARK: - Two-Pane Split View Settings (Unified Deep Charcoal + Preview/Detail Modes)

struct SettingsView: View {
    static let focusMemoryTabKey: String = "Settings"

    static func categoryFocusID(for category: SettingsCategory) -> String {
        "settings_cat_\(category.rawValue)"
    }

    static func category(forFocusID focusID: String?) -> SettingsCategory? {
        guard let focusID else { return nil }
        return SettingsCategory.allCases.first { categoryFocusID(for: $0) == focusID }
    }

    var onOpenSidebar: (() -> Void)? = nil

    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query private var artworkOverrides: [CustomArtwork]
    @Query(sort: \WatchHistory.lastWatched, order: .reverse) private var recentHistory: [WatchHistory]

    @State private var viewModel = SettingsViewModel()
    @SceneStorage("auratv.settingsCategoryRaw") private var storedCategoryRaw: String = SettingsCategory.playback.rawValue
    @State private var selectedCategory: SettingsCategory = .playback
    @State private var previewCategory: SettingsCategory = .playback
    @State private var isInDetailPane: Bool = false
    @State private var navigationPath: [SettingsRoute] = []
    @State private var lastFocusedDetailRowIdByCategory: [SettingsCategory: String] = [:]
    @State private var didInitializeState: Bool = false

    @State private var navMemory = AuraNavigationMemory.shared
    @State private var showSavedAlert: Bool = false
    @State private var showPhoneQRSetup: Bool = false
    @State private var layoutStore = HomeCatalogLayoutStore.shared
    @State private var cacheService = CacheMaintenanceService.shared
    @State private var refreshCoordinator = AuraLibraryRefreshCoordinator.shared
    @State private var catalogPrefs = AuraCatalogPreferences.shared
    @State private var themeCoordinator = AppThemeCoordinator.shared

    // Native Confirmation Dialogs
    @State private var showClearCacheConfirmation: Bool = false
    @State private var showClearHistoryConfirmation: Bool = false
    @State private var showClearWatchlistConfirmation: Bool = false
    @State private var showRestoreArtworkConfirmation: Bool = false
    @State private var pendingAddonRemoval: InstalledJSONAddon? = nil

    @FocusState private var focusTarget: SettingsFocusTarget?
    @Namespace private var sidebarPillNamespace

    private var focusedCategoryInSidebar: SettingsCategory? {
        if case .category(let cat) = focusTarget {
            return cat
        }
        return nil
    }

    private var activeDetailPaneMode: Bool {
        if isInDetailPane { return true }
        if case .detailRow = focusTarget { return true }
        return false
    }

    private var contextualBackdropURL: URL? {
        if let active = themeCoordinator.focusedBackdropURL {
            return active
        }
        if let historyPath = recentHistory.first(where: { !($0.backdropPath?.isEmpty ?? true) })?.backdropPath {
            return AuraArtworkURLBuilder.primaryURL(path: historyPath, role: .settingsBackdrop)
        }
        return nil
    }

    private var appVersionDisplay: String {
        let shortVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let buildNumber = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(shortVersion) (\(buildNumber))"
    }

    private var rootCanvasColor: Color {
        viewModel.backgroundStyle == AuraBackgroundStyle.oledBlack.rawValue
            ? Color.black
            : AuraColorSystem.charcoalCanvas
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            ZStack(alignment: .topLeading) {
                rootCanvasColor.ignoresSafeArea()

                splitViewRootLayout
            }
            .ignoresSafeArea()
            .onExitCommand {
                handleMenuExit()
            }
            .navigationDestination(for: SettingsRoute.self) { route in
                destinationView(for: route)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            initializeCategoryAndFocusIfNeeded()
        }
        .task {
            viewModel.loadSettings(context: modelContext)
            await cacheService.refreshCacheSize()
        }
        // Cancellable micro-debounced preview update so fast sidebar scrolling stays 60fps
        .task(id: focusedCategoryInSidebar) {
            guard let hovered = focusedCategoryInSidebar, !activeDetailPaneMode else { return }
            if hovered != previewCategory {
                do {
                    try await Task.sleep(for: .milliseconds(80))
                } catch {
                    return
                }
                guard !Task.isCancelled else { return }
                previewCategory = hovered
                if hovered == .library {
                    await cacheService.refreshCacheSize()
                }
            }
        }
        .onChange(of: selectedCategory) { _, newCat in
            storedCategoryRaw = newCat.rawValue
            previewCategory = newCat
            if newCat == .library {
                cacheService.clearStatusMessage()
                Task {
                    await cacheService.refreshCacheSize()
                }
            }
        }
        .onChange(of: focusTarget) { _, newTarget in
            guard navigationPath.isEmpty else { return }
            switch newTarget {
            case .category(let cat):
                if isInDetailPane {
                    isInDetailPane = false
                }
                AuraNavigationMemory.shared.recordFocus(
                    tab: Self.focusMemoryTabKey,
                    itemId: Self.categoryFocusID(for: cat)
                )
            case .detailRow(let rowId):
                if !isInDetailPane {
                    isInDetailPane = true
                }
                lastFocusedDetailRowIdByCategory[selectedCategory] = rowId
            default:
                break
            }
        }
        .onChange(of: navigationPath.count) { oldCount, newCount in
            AuraNavigationMemory.shared.hasActiveNestedSettings = newCount > 0
            if oldCount > 0 && newCount == 0 {
                let rowId = lastFocusedDetailRowIdByCategory[selectedCategory] ?? firstDetailRowId(for: selectedCategory)
                Task { @MainActor in
                    await Task.yield()
                    isInDetailPane = true
                    focusTarget = .detailRow(rowId)
                }
            }
        }
        .onChange(of: navMemory.restoreTick(for: Self.focusMemoryTabKey)) { _, _ in
            if navigationPath.isEmpty {
                Task { @MainActor in
                    await Task.yield()
                    if isInDetailPane {
                        let rowId = lastFocusedDetailRowIdByCategory[selectedCategory] ?? firstDetailRowId(for: selectedCategory)
                        focusTarget = .detailRow(rowId)
                    } else {
                        focusTarget = .category(selectedCategory)
                    }
                }
            }
        }
        .alert("Settings Saved", isPresented: $showSavedAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("All preferences and manifest settings have been saved.")
        }
        .confirmationDialog("Clear Cache?", isPresented: $showClearCacheConfirmation, titleVisibility: .visible) {
            Button("Clear Cache (\(cacheService.formattedSize))", role: .destructive) {
                Task {
                    await cacheService.clearAllCaches()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Clears cached artwork, HTTP responses, subtitles, MDBList cache, and temporary player segments. Watch history, addons, and custom fonts are kept.")
        }
        .confirmationDialog("Clear Watch History?", isPresented: $showClearHistoryConfirmation, titleVisibility: .visible) {
            Button("Clear Watch History", role: .destructive) {
                viewModel.clearWatchHistory(context: modelContext)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Removes all Continue Watching items and playback progress from this Apple TV.")
        }
        .confirmationDialog("Clear Watchlist?", isPresented: $showClearWatchlistConfirmation, titleVisibility: .visible) {
            Button("Clear Watchlist", role: .destructive) {
                viewModel.clearWatchlist(context: modelContext)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Removes all saved movies and series from Collections.")
        }
        .confirmationDialog("Restore Default Artwork?", isPresented: $showRestoreArtworkConfirmation, titleVisibility: .visible) {
            Button("Restore All Default Artwork", role: .destructive) {
                viewModel.clearCustomArtwork(context: modelContext)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Removes custom posters, backdrops, and clear logos for \(artworkOverrides.count) titles.")
        }
        .confirmationDialog(
            "Remove Addon?",
            isPresented: Binding(
                get: { pendingAddonRemoval != nil },
                set: { if !$0 { pendingAddonRemoval = nil } }
            ),
            titleVisibility: .visible,
            presenting: pendingAddonRemoval
        ) { addon in
            Button("Remove \(addon.name)", role: .destructive) {
                viewModel.removeJSONAddon(addon, context: modelContext)
                pendingAddonRemoval = nil
            }
            Button("Cancel", role: .cancel) {
                pendingAddonRemoval = nil
            }
        } message: { addon in
            Text("Removes \(addon.name) from installed catalogs and stream providers.")
        }
        .sheet(isPresented: $showPhoneQRSetup) {
            PhoneQRSetupView(settingsViewModel: viewModel) {
                viewModel.loadSettings(context: modelContext)
            }
            .presentationBackground(rootCanvasColor)
            .preferredColorScheme(.dark)
        }
        .onDisappear {
            AuraNavigationMemory.shared.hasActiveNestedSettings = false
            viewModel.saveSettings(context: modelContext)
        }
    }

    // MARK: - Split View Root Layout (Matches Attached Reference Screenshots)

    private var splitViewRootLayout: some View {
        ZStack(alignment: .topLeading) {
            // Top-left '< ⚙ Settings' back pill appears ONLY when right detail pane is focused
            if activeDetailPaneMode {
                AuraNavigationBackPill(
                    title: "Settings",
                    systemImage: "gearshape.fill",
                    accessibilityId: "settings-back-pill"
                ) {
                    exitDetailPaneToSidebar()
                }
                .focused($focusTarget, equals: .backPill)
                .padding(.leading, 40)
                .padding(.top, 32)
                .transition(.opacity)
                .zIndex(2)
            }

            HStack(alignment: .top, spacing: 56) {
                leftSidebarColumn
                    .frame(width: 500, alignment: .topLeading)
                    .focusSection()
                    .onMoveCommand { direction in
                        if direction == .right {
                            let target = focusedCategoryInSidebar ?? selectedCategory
                            enterDetailPane(for: target)
                        } else if direction == .left {
                            onOpenSidebar?()
                        }
                    }

                rightPaneContainer
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .focusSection()
                    .onMoveCommand { direction in
                        if direction == .left && activeDetailPaneMode {
                            exitDetailPaneToSidebar()
                        }
                    }
            }
            .padding(.horizontal, AuraDesignMetrics.screenHorizontalInset)
            .padding(.top, 108)
            .padding(.bottom, 48)
        }
        .defaultFocus($focusTarget, .category(selectedCategory))
        .animation(reduceMotion ? nil : AuraMotion.panelSpring, value: activeDetailPaneMode)
    }

    // MARK: - Left Sidebar Column (3 Exact States: Focused White Capsule / Active Dark Gray Capsule / Floating Muted)

    private var leftSidebarColumn: some View {
        VStack(alignment: .leading, spacing: 26) {
            Text("Settings")
                .font(.system(size: 46, weight: .bold))
                .foregroundStyle(.white.opacity(activeDetailPaneMode ? 0.55 : 1.0))
                .lineLimit(1)
                .padding(.leading, 18)
                .animation(reduceMotion ? nil : AuraMotion.panelSpring, value: activeDetailPaneMode)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(SettingsCategory.visibleCategories) { category in
                        let rowState: AuraSettingsRowVisualState = {
                            if focusedCategoryInSidebar == category {
                                return .focused
                            }
                            if activeDetailPaneMode && selectedCategory == category {
                                return .selectedInactive
                            }
                            if !activeDetailPaneMode && selectedCategory == category && focusedCategoryInSidebar == nil {
                                return .selectedInactive
                            }
                            return .idle
                        }()

                        SettingsSidebarCategoryRow(
                            category: category,
                            visualState: rowState,
                            isSelected: selectedCategory == category,
                            isSidebarDimmed: activeDetailPaneMode,
                            pillNamespace: sidebarPillNamespace
                        ) {
                            enterDetailPane(for: category)
                        }
                        .equatable()
                        .focused($focusTarget, equals: .category(category))
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 10)
            }
            .scrollClipDisabled()
        }
    }

    // MARK: - Right Pane Container (Preview Mode vs Detail Mode)

    private var rightPaneContainer: some View {
        let panelShape = RoundedRectangle(cornerRadius: 30, style: .continuous)

        return ZStack(alignment: .topLeading) {
            panelShape
                .fill(AuraColorSystem.charcoalCanvasElevated)
                .overlay(
                    panelShape.strokeBorder(Color.white.opacity(0.06), lineWidth: 1)
                )
                .allowsHitTesting(false)

            if activeDetailPaneMode {
                rightDetailPane(for: selectedCategory)
                    .transition(.opacity)
            } else {
                rightPreviewPane(for: previewCategory)
                    .transition(.opacity)
            }
        }
        .clipShape(panelShape)
        .animation(reduceMotion ? nil : AuraMotion.panelSpring, value: activeDetailPaneMode)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("settings-detail-panel")
    }

    // MARK: - Right Pane: Preview Mode (1:1 Reference Match with Atmospheric Header + 2x2 Summary Grid)

    private struct PreviewSummaryTile: Identifiable {
        let id: String
        let label: String
        let value: String
    }

    private func rightPreviewPane(for category: SettingsCategory) -> some View {
        let tiles = livePreviewTiles(for: category)
        let gridColumns = [
            GridItem(.flexible(), spacing: 18),
            GridItem(.flexible(), spacing: 18)
        ]

        return ZStack(alignment: .topLeading) {
            // Subtle dark moody atmospheric top backdrop fading cleanly into #101218
            previewHeaderArtwork
                .frame(height: 410)
                .allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 18) {
                Spacer()
                    .frame(height: 118)

                // Monochrome category icon inside subtle dark rounded badge
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color(red: 12.0 / 255.0, green: 14.0 / 255.0, blue: 18.0 / 255.0).opacity(0.90))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.06), lineWidth: 1)
                        )
                    Image(systemName: category.iconName)
                        .font(.system(size: 30, weight: .medium))
                        .foregroundStyle(.white)
                }
                .frame(width: 68, height: 68)

                Text(category.rawValue)
                    .font(.system(size: 42, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.top, 8)
                    .accessibilityIdentifier("settings-detail-title")

                Text(category.summarySubtitle)
                    .font(.system(size: 21, weight: .regular))
                    .foregroundStyle(Color.white.opacity(0.56))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("settings-detail-subtitle")

                // Clean 2x2 grid of 4 dark summary tiles (#161921, 16pt radius) bound to live AuraTV state
                LazyVGrid(columns: gridColumns, alignment: .leading, spacing: 18) {
                    ForEach(tiles) { tile in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(tile.label)
                                .font(.system(size: 18, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.46))
                                .lineLimit(1)

                            Text(tile.value)
                                .font(.system(size: 24, weight: .bold).monospacedDigit())
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                        .padding(.horizontal, 24)
                        .padding(.vertical, 20)
                        .frame(maxWidth: .infinity, minHeight: 108, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(AuraColorSystem.charcoalCardSurface)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .strokeBorder(Color.white.opacity(0.05), lineWidth: 1)
                                )
                        )
                    }
                }
                .padding(.top, 14)

                Spacer()
            }
            .padding(.horizontal, 48)
            .id(category)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var previewHeaderArtwork: some View {
        ZStack {
            if let url = contextualBackdropURL {
                AuraCachedImage(
                    url: url,
                    role: .settingsBackdrop,
                    targetSize: CGSize(width: 1120, height: 410),
                    keepPreviousWhileLoading: true,
                    crossfadeDuration: reduceMotion ? 0.0 : 0.24
                ) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(maxWidth: .infinity, maxHeight: 410, alignment: .top)
                        .clipped()
                        .opacity(0.32)
                } placeholder: {
                    previewFallbackBackdrop
                }
            } else {
                previewFallbackBackdrop
            }

            LinearGradient(
                stops: [
                    .init(color: AuraColorSystem.charcoalCanvasElevated.opacity(0.16), location: 0.0),
                    .init(color: AuraColorSystem.charcoalCanvasElevated.opacity(0.68), location: 0.58),
                    .init(color: AuraColorSystem.charcoalCanvasElevated, location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    private var previewFallbackBackdrop: some View {
        LinearGradient(
            colors: [
                Color(red: 22.0 / 255.0, green: 24.0 / 255.0, blue: 29.0 / 255.0),
                AuraColorSystem.charcoalCanvasElevated
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    private func livePreviewTiles(for category: SettingsCategory) -> [PreviewSummaryTile] {
        switch category {
        case .playback:
            return [
                PreviewSummaryTile(id: "resume", label: "Resume", value: viewModel.resumePlaybackBehavior),
                PreviewSummaryTile(id: "next", label: "Next episode", value: viewModel.nextEpisodeBehavior),
                PreviewSummaryTile(id: "engine", label: "Player engine", value: viewModel.playerEngineName),
                PreviewSummaryTile(id: "audio", label: "Audio", value: viewModel.audioOutputMode)
            ]
        case .subtitles:
            let firstLang = viewModel.displayLanguageName(for: viewModel.subtitleLanguage)
            let secondLang = viewModel.displayLanguageName(for: viewModel.secondarySubtitleLanguage)
            let languagesValue = secondLang == "None" || secondLang == firstLang ? firstLang : "\(firstLang), \(secondLang)"
            return [
                PreviewSummaryTile(id: "turnon", label: "Turn on", value: viewModel.subtitleAutoMode),
                PreviewSummaryTile(id: "langs", label: "Languages", value: languagesValue),
                PreviewSummaryTile(id: "font", label: "Font", value: viewModel.subtitleFontName),
                PreviewSummaryTile(id: "size", label: "Size", value: "\(Int(viewModel.subtitleFontSize)) pt")
            ]
        case .skipIntroCredits:
            return [
                PreviewSummaryTile(id: "intro", label: "Skip Intro", value: viewModel.skipIntroMode),
                PreviewSummaryTile(id: "recap", label: "Skip Recap", value: viewModel.skipRecapMode),
                PreviewSummaryTile(id: "credits", label: "Skip Credits", value: viewModel.skipCreditsMode),
                PreviewSummaryTile(id: "delay", label: "Automatic skip delay", value: "\(viewModel.skipDelaySeconds) s")
            ]
        case .appearance:
            return [
                PreviewSummaryTile(id: "hero", label: "Home Hero", value: viewModel.homeHeroStyle),
                PreviewSummaryTile(id: "bg", label: "Background", value: viewModel.backgroundStyle),
                PreviewSummaryTile(id: "lang", label: "Language", value: viewModel.displayLanguageName(for: viewModel.preferredLanguage)),
                PreviewSummaryTile(id: "spoilers", label: "Episode spoilers", value: viewModel.blurUnwatchedEpisodeThumbnails ? "Protected" : "Visible")
            ]
        case .library:
            let enabledCount = viewModel.installedAddons.filter(\.isEnabled).count
            return [
                PreviewSummaryTile(id: "cache", label: "Cache size", value: cacheService.formattedSize),
                PreviewSummaryTile(id: "addons", label: "Active addons", value: "\(enabledCount) of \(viewModel.installedAddons.count)"),
                PreviewSummaryTile(id: "shelves", label: "Home shelves", value: "\(layoutStore.rows.filter(\.isVisible).count) visible"),
                PreviewSummaryTile(id: "history", label: "Watch history", value: "\(recentHistory.count) title\(recentHistory.count == 1 ? "" : "s")")
            ]
        case .serversAccounts:
            let subsActive = !viewModel.subdlApiKey.isEmpty || !viewModel.openSubtitlesApiKey.isEmpty
            return [
                PreviewSummaryTile(id: "manifests", label: "JSON addons", value: "\(viewModel.installedAddons.count) configured"),
                PreviewSummaryTile(id: "tmdb", label: "TMDB API", value: viewModel.tmdbApiKey.isEmpty ? "Not Set" : "Active"),
                PreviewSummaryTile(id: "mdblist", label: "MDBList", value: viewModel.mdblistApiKey.isEmpty ? "Optional" : "Active"),
                PreviewSummaryTile(id: "subsapi", label: "Online subtitles", value: subsActive ? "Active" : "Embedded")
            ]
        case .trakt:
            return [
                PreviewSummaryTile(id: "account", label: "Account", value: "Not Configured")
            ]
        case .artworkMetadata:
            return [
                PreviewSummaryTile(id: "logos", label: "Home logos", value: viewModel.includeLogosInHome ? "Enabled" : "Off"),
                PreviewSummaryTile(id: "logolang", label: "Logo language", value: viewModel.preferredArtworkLanguage),
                PreviewSummaryTile(id: "autosync", label: "Subtitle auto-sync", value: viewModel.autoSyncSubtitles ? "On" : "Off"),
                PreviewSummaryTile(id: "custom", label: "Custom artwork", value: "\(artworkOverrides.count) title\(artworkOverrides.count == 1 ? "" : "s")")
            ]
        case .about:
            return [
                PreviewSummaryTile(id: "version", label: "Version", value: appVersionDisplay),
                PreviewSummaryTile(id: "platform", label: "Platform", value: "tvOS 27.2"),
                PreviewSummaryTile(id: "engine", label: "Video engine", value: "AetherEngine"),
                PreviewSummaryTile(id: "providers", label: "Metadata", value: "TMDB · AIOStreams")
            ]
        }
    }

    // MARK: - Right Pane: Detail Mode (Matches Skip Intro, Subtitles & Trakt Detail References)

    private func rightDetailPane(for category: SettingsCategory) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(category.rawValue)
                .font(.system(size: 38, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.horizontal, 44)
                .padding(.top, 38)
                .padding(.bottom, 22)
                .accessibilityIdentifier("settings-detail-title")

            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 26) {
                    detailGroups(for: category)
                }
                .padding(.horizontal, 44)
                .padding(.top, 8)
                .padding(.bottom, 52)
            }
            .scrollClipDisabled()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .id("detail-\(category.rawValue)")
    }

    // MARK: - Real Working Settings Groups per Category (4 Standardized Row Styles)

    @ViewBuilder
    private func detailGroups(for category: SettingsCategory) -> some View {
        switch category {
        case .playback:
            AuraSettingsGroupSection(
                header: "Playback & Resume",
                footer: "Smart Auto-Play selects the highest-ranked stream on Play tap (long-press Play opens manual streams)."
            ) {
                AuraSettingsPickerRow(
                    icon: "arrow.uturn.backward",
                    title: "Resume Playback",
                    value: viewModel.resumePlaybackBehavior,
                    accessibilityId: "settings-tile-playback-resume"
                ) {
                    viewModel.resumePlaybackBehavior = viewModel.nextValue(after: viewModel.resumePlaybackBehavior, in: SettingsViewModel.resumeOptions)
                    viewModel.saveSettings(context: modelContext)
                }
                .auraDetailRowFocus($focusTarget, id: "playback-resume")

                AuraSettingsPickerRow(
                    icon: "gobackward",
                    title: "Rewind on Resume",
                    value: viewModel.displayRewindOnResume(viewModel.rewindOnResumeSeconds),
                    accessibilityId: "settings-tile-playback-rewind"
                ) {
                    viewModel.rewindOnResumeSeconds = viewModel.nextValue(after: viewModel.rewindOnResumeSeconds, in: SettingsViewModel.rewindOnResumeOptions)
                    viewModel.saveSettings(context: modelContext)
                }
                .auraDetailRowFocus($focusTarget, id: "playback-rewind")

                AuraSettingsPickerRow(
                    icon: "forward.end",
                    title: "Next Episode",
                    value: viewModel.nextEpisodeBehavior,
                    accessibilityId: "settings-tile-playback-next"
                ) {
                    viewModel.nextEpisodeBehavior = viewModel.nextValue(after: viewModel.nextEpisodeBehavior, in: SettingsViewModel.nextEpisodeOptions)
                    viewModel.saveSettings(context: modelContext)
                }
                .auraDetailRowFocus($focusTarget, id: "playback-next")

                AuraSettingsToggleRow(
                    icon: "sparkles",
                    title: "Smart Auto-Play Best Stream",
                    isOn: persistedBinding(\.autoPlayBestStream),
                    accessibilityId: "settings-tile-playback-autoplay"
                )
                .auraDetailRowFocus($focusTarget, id: "playback-autoplay")

                AuraSettingsToggleRow(
                    icon: "bolt.fill",
                    title: "Play at Once",
                    isOn: persistedBinding(\.playAtOnce),
                    accessibilityId: "settings-tile-playback-playatonce"
                )
                .auraDetailRowFocus($focusTarget, id: "playback-playatonce")
            }

            AuraSettingsGroupSection(
                header: "Player & Audio",
                footer: "Dialogue Boost clarifies speech (1–4 kHz) and tames loud bass. Lossless Multichannel and Spatial Audio pass through 7.1 LPCM and object tracks when supported."
            ) {
                AuraSettingsPickerRow(
                    icon: "play.tv",
                    title: "Player Engine",
                    value: viewModel.playerEngineName,
                    accessibilityId: "settings-tile-playback-engine"
                ) {
                    viewModel.playerEngineName = viewModel.nextValue(after: viewModel.playerEngineName, in: SettingsViewModel.playerEngineOptions)
                    viewModel.saveSettings(context: modelContext)
                }
                .auraDetailRowFocus($focusTarget, id: "playback-engine")

                AuraSettingsPickerRow(
                    icon: "arrow.up.right.square",
                    title: "External Player",
                    value: viewModel.externalPlayer,
                    accessibilityId: "settings-tile-playback-external"
                ) {
                    viewModel.externalPlayer = viewModel.nextValue(after: viewModel.externalPlayer, in: SettingsViewModel.externalPlayerOptions)
                    viewModel.saveSettings(context: modelContext)
                }
                .auraDetailRowFocus($focusTarget, id: "playback-external")

                AuraSettingsPickerRow(
                    icon: "speaker.wave.3",
                    title: "Audio Output",
                    value: viewModel.audioOutputMode,
                    accessibilityId: "settings-tile-playback-audio"
                ) {
                    viewModel.audioOutputMode = viewModel.nextValue(after: viewModel.audioOutputMode, in: SettingsViewModel.audioModeOptions)
                    viewModel.saveSettings(context: modelContext)
                }
                .auraDetailRowFocus($focusTarget, id: "playback-audio")

                AuraSettingsPickerRow(
                    icon: "4k.tv",
                    title: "Preferred Stream Quality",
                    value: viewModel.preferredQuality,
                    accessibilityId: "settings-tile-playback-quality"
                ) {
                    viewModel.preferredQuality = viewModel.nextValue(after: viewModel.preferredQuality, in: SettingsViewModel.qualityOptions)
                    viewModel.saveSettings(context: modelContext)
                }
                .auraDetailRowFocus($focusTarget, id: "playback-quality")

                AuraSettingsToggleRow(
                    icon: "waveform",
                    title: "Dialogue Boost",
                    isOn: persistedBinding(\.dialogueBoostEnabled),
                    accessibilityId: "settings-tile-playback-dialogue"
                )
                .auraDetailRowFocus($focusTarget, id: "playback-dialogue")

                AuraSettingsToggleRow(
                    icon: "hifispeaker.2",
                    title: "Lossless Multichannel Audio",
                    isOn: persistedBinding(\.losslessMultichannelAudio),
                    accessibilityId: "settings-tile-playback-lossless"
                )
                .auraDetailRowFocus($focusTarget, id: "playback-lossless")

                AuraSettingsToggleRow(
                    icon: "dot.radiowaves.left.and.right",
                    title: "TrueHD Atmos & DTS:X",
                    isOn: persistedBinding(\.objectAudioEnabled),
                    accessibilityId: "settings-tile-playback-objectaudio"
                )
                .auraDetailRowFocus($focusTarget, id: "playback-objectaudio")
            }

            AuraSettingsGroupSection(header: "Audio Sync Offset") {
                AuraSettingsActionStatusRow(
                    icon: "minus.circle",
                    title: "Shift Earlier (-25 ms)",
                    trailingValue: viewModel.formatAudioSyncOffset(viewModel.audioSyncOffsetMs),
                    accessibilityId: "settings-tile-audio-earlier"
                ) {
                    viewModel.adjustAudioSyncOffset(by: -25)
                    viewModel.saveSettings(context: modelContext)
                }
                .auraDetailRowFocus($focusTarget, id: "playback-sync-earlier")

                AuraSettingsActionStatusRow(
                    icon: "arrow.counterclockwise",
                    title: "Reset Audio Delay",
                    trailingValue: "0 ms",
                    accessibilityId: "settings-tile-audio-reset"
                ) {
                    viewModel.audioSyncOffsetMs = 0
                    viewModel.saveSettings(context: modelContext)
                }
                .auraDetailRowFocus($focusTarget, id: "playback-sync-reset")

                AuraSettingsActionStatusRow(
                    icon: "plus.circle",
                    title: "Shift Later (+25 ms)",
                    trailingValue: viewModel.formatAudioSyncOffset(viewModel.audioSyncOffsetMs),
                    accessibilityId: "settings-tile-audio-later"
                ) {
                    viewModel.adjustAudioSyncOffset(by: 25)
                    viewModel.saveSettings(context: modelContext)
                }
                .auraDetailRowFocus($focusTarget, id: "playback-sync-later")
            }

            AuraSettingsGroupSection(
                header: "Dynamic Range & Caching",
                footer: "Match Content Frame Rate aligns TV refresh rate and dynamic range. Seek Cache spools 2–4 GB to disk."
            ) {
                AuraSettingsToggleRow(
                    icon: "sparkles.tv",
                    title: "Dolby Vision",
                    isOn: persistedBinding(\.dolbyVisionEnabled),
                    accessibilityId: "settings-tile-playback-dv"
                )
                .auraDetailRowFocus($focusTarget, id: "playback-dv")

                AuraSettingsToggleRow(
                    icon: "tv.inset.filled",
                    title: "DV Profile 7 to HDR10 Fallback",
                    isOn: persistedBinding(\.dolbyVisionP7ToHDR10Fallback),
                    accessibilityId: "settings-tile-playback-dvp7"
                )
                .auraDetailRowFocus($focusTarget, id: "playback-dvp7")

                AuraSettingsToggleRow(
                    icon: "sun.max",
                    title: "HDR Enabled",
                    isOn: persistedBinding(\.hdrEnabled),
                    accessibilityId: "settings-tile-playback-hdr"
                )
                .auraDetailRowFocus($focusTarget, id: "playback-hdr")

                AuraSettingsToggleRow(
                    icon: "film",
                    title: "Match Content Frame Rate",
                    isOn: persistedBinding(\.matchContentFrameRate),
                    accessibilityId: "settings-tile-playback-framerate"
                )
                .auraDetailRowFocus($focusTarget, id: "playback-framerate")

                AuraSettingsToggleRow(
                    icon: "internaldrive",
                    title: "Seek Cache",
                    isOn: persistedBinding(\.seekCacheEnabled),
                    accessibilityId: "settings-tile-playback-seekcache"
                )
                .auraDetailRowFocus($focusTarget, id: "playback-seekcache")

                AuraSettingsPickerRow(
                    icon: "gauge.with.dots.needle.67percent",
                    title: "Buffer Ahead",
                    value: viewModel.bufferAheadMode,
                    accessibilityId: "settings-tile-playback-buffer"
                ) {
                    viewModel.bufferAheadMode = viewModel.nextValue(after: viewModel.bufferAheadMode, in: SettingsViewModel.bufferAheadOptions)
                    viewModel.saveSettings(context: modelContext)
                }
                .auraDetailRowFocus($focusTarget, id: "playback-buffer")

                AuraSettingsPickerRow(
                    icon: "externaldrive",
                    title: "Session Cache Limit",
                    value: viewModel.displaySessionCacheLimit(viewModel.sessionCacheLimitGB),
                    accessibilityId: "settings-tile-playback-cachelimit"
                ) {
                    viewModel.sessionCacheLimitGB = viewModel.nextValue(after: viewModel.sessionCacheLimitGB, in: SettingsViewModel.sessionCacheLimitOptions)
                    viewModel.saveSettings(context: modelContext)
                }
                .auraDetailRowFocus($focusTarget, id: "playback-cachelimit")
            }

        case .subtitles:
            AuraSettingsGroupSection(header: nil) {
                AuraSettingsNavigationRow(
                    iconText: "Aa",
                    title: "Style & Preview",
                    subtitle: "\(viewModel.subtitleFontName) · \(viewModel.subtitleFontWeight) · \(viewModel.subtitleTextColor)",
                    accessibilityId: "settings-tile-subtitles-style"
                ) {
                    pushRoute(.subtitleStyle)
                }
                .auraDetailRowFocus($focusTarget, id: "subtitles-style")

                AuraSettingsNavigationRow(
                    iconText: "AA",
                    title: "Size & Position",
                    subtitle: "\(Int(viewModel.subtitleFontSize)) pt · \(Int(viewModel.subtitleBottomOffset)) px",
                    accessibilityId: "settings-tile-subtitles-size"
                ) {
                    pushRoute(.subtitleSize)
                }
                .auraDetailRowFocus($focusTarget, id: "subtitles-size")

                AuraSettingsNavigationRow(
                    icon: "character.textbox",
                    title: "Custom Fonts",
                    subtitle: viewModel.subtitleFontName,
                    accessibilityId: "settings-tile-subtitles-font"
                ) {
                    pushRoute(.customFonts)
                }
                .auraDetailRowFocus($focusTarget, id: "subtitles-font")
            }

            AuraSettingsGroupSection(
                header: "Selection",
                footer: "The first language that is available is turned on automatically. Choosing Off keeps subtitles off until turned on manually."
            ) {
                AuraSettingsPickerRow(
                    title: "Turn on subtitles",
                    value: viewModel.subtitleAutoMode,
                    accessibilityId: "settings-tile-subtitles-mode"
                ) {
                    viewModel.subtitleAutoMode = viewModel.nextValue(after: viewModel.subtitleAutoMode, in: SettingsViewModel.subtitleAutoOptions)
                    viewModel.saveSettings(context: modelContext)
                }
                .auraDetailRowFocus($focusTarget, id: "subtitles-mode")

                AuraSettingsPickerRow(
                    title: "First language",
                    value: viewModel.displayLanguageName(for: viewModel.subtitleLanguage),
                    accessibilityId: "settings-tile-subtitles-lang"
                ) {
                    pushRoute(.firstLanguage)
                }
                .auraDetailRowFocus($focusTarget, id: "subtitles-lang")

                AuraSettingsPickerRow(
                    title: "Second language",
                    value: viewModel.displayLanguageName(for: viewModel.secondarySubtitleLanguage),
                    accessibilityId: "settings-tile-subtitles-lang2"
                ) {
                    pushRoute(.secondLanguage)
                }
                .auraDetailRowFocus($focusTarget, id: "subtitles-lang2")
            }

            AuraSettingsGroupSection(
                header: "Arabic Engine & Live Translation",
                footer: "Applies right-to-left directional embedding and punctuation anchoring on Arabic SRT/VTT lines."
            ) {
                AuraSettingsToggleRow(
                    icon: "text.alignright",
                    title: "Fix Arabic RTL Alignment",
                    isOn: persistedBinding(\.fixArabicRTL),
                    accessibilityId: "settings-tile-subtitles-rtl"
                )
                .auraDetailRowFocus($focusTarget, id: "subtitles-rtl")

                AuraSettingsToggleRow(
                    icon: "quote.opening",
                    title: "Fix Reversed Punctuation",
                    isOn: persistedBinding(\.fixReversedPunctuation),
                    accessibilityId: "settings-tile-subtitles-punct"
                )
                .auraDetailRowFocus($focusTarget, id: "subtitles-punct")

                AuraSettingsToggleRow(
                    icon: "translate",
                    title: "AI Live Subtitle Translation",
                    isOn: persistedBinding(\.aiTranslationEnabled),
                    accessibilityId: "settings-tile-subtitles-ai"
                )
                .auraDetailRowFocus($focusTarget, id: "subtitles-ai")

                AuraSettingsNavigationRow(
                    icon: "key",
                    title: "Translation Provider & API Key",
                    subtitle: "\(viewModel.aiTranslationProvider) · \(viewModel.displayLanguageName(for: viewModel.aiTranslationTargetLanguage))",
                    accessibilityId: "settings-tile-subtitles-ai-config"
                ) {
                    pushRoute(.aiTranslation)
                }
                .auraDetailRowFocus($focusTarget, id: "subtitles-ai-config")
            }

        case .skipIntroCredits:
            AuraSettingsGroupSection(
                header: nil,
                footer: "Uses chapter and playback markers available in the stream. Titles without markers show no skip prompt."
            ) {
                AuraSettingsPickerRow(
                    icon: "forward.fill",
                    title: "Skip Intro",
                    value: viewModel.skipIntroMode,
                    accessibilityId: "settings-tile-skip-intro"
                ) {
                    viewModel.skipIntroMode = viewModel.nextValue(after: viewModel.skipIntroMode, in: SettingsViewModel.skipModeOptions)
                    viewModel.saveSettings(context: modelContext)
                }
                .auraDetailRowFocus($focusTarget, id: "skip-intro")

                AuraSettingsPickerRow(
                    icon: "arrow.uturn.forward",
                    title: "Skip Recap",
                    value: viewModel.skipRecapMode,
                    accessibilityId: "settings-tile-skip-recap"
                ) {
                    viewModel.skipRecapMode = viewModel.nextValue(after: viewModel.skipRecapMode, in: SettingsViewModel.skipModeOptions)
                    viewModel.saveSettings(context: modelContext)
                }
                .auraDetailRowFocus($focusTarget, id: "skip-recap")

                AuraSettingsPickerRow(
                    icon: "forward.end.fill",
                    title: "Skip Credits",
                    value: viewModel.skipCreditsMode,
                    accessibilityId: "settings-tile-skip-credits"
                ) {
                    viewModel.skipCreditsMode = viewModel.nextValue(after: viewModel.skipCreditsMode, in: SettingsViewModel.skipModeOptions)
                    viewModel.saveSettings(context: modelContext)
                }
                .auraDetailRowFocus($focusTarget, id: "skip-credits")
            }

            AuraSettingsGroupSection(
                header: "Automatic Skip",
                footer: "With Skip After Delay a countdown appears with a cancel option."
            ) {
                AuraSettingsPickerRow(
                    title: "Delay before automatic skip",
                    value: "\(viewModel.skipDelaySeconds) s",
                    accessibilityId: "settings-tile-skip-delay"
                ) {
                    viewModel.skipDelaySeconds = viewModel.nextValue(after: viewModel.skipDelaySeconds, in: SettingsViewModel.skipDelayOptions)
                    viewModel.saveSettings(context: modelContext)
                }
                .auraDetailRowFocus($focusTarget, id: "skip-delay")
            }

        case .appearance:
            AuraSettingsGroupSection(
                header: "Home Screen",
                footer: "Manage row visibility, order, and titles in Home Layout. Muted trailers play on focused Home cards after 2 seconds."
            ) {
                AuraSettingsPickerRow(
                    icon: "rectangle.topthird.inset.filled",
                    title: "Home Hero",
                    value: viewModel.homeHeroStyle,
                    accessibilityId: "settings-tile-appearance-hero"
                ) {
                    viewModel.homeHeroStyle = viewModel.nextValue(after: viewModel.homeHeroStyle, in: SettingsViewModel.homeLayoutOptions)
                    viewModel.saveSettings(context: modelContext)
                }
                .auraDetailRowFocus($focusTarget, id: "appearance-hero")

                AuraSettingsPickerRow(
                    icon: "circle.lefthalf.filled",
                    title: "Background Style",
                    value: viewModel.backgroundStyle,
                    accessibilityId: "settings-tile-appearance-bg"
                ) {
                    viewModel.backgroundStyle = viewModel.nextValue(after: viewModel.backgroundStyle, in: SettingsViewModel.backgroundStyleOptions)
                    viewModel.saveSettings(context: modelContext)
                }
                .auraDetailRowFocus($focusTarget, id: "appearance-bg")

                AuraSettingsNavigationRow(
                    icon: "rectangle.3.group",
                    title: "Home Layout & Row Order",
                    subtitle: "\(layoutStore.rows.filter(\.isVisible).count) of \(layoutStore.rows.count) rows visible",
                    accessibilityId: "settings-tile-appearance-layout"
                ) {
                    pushRoute(.homeLayout)
                }
                .auraDetailRowFocus($focusTarget, id: "appearance-layout")

                AuraSettingsToggleRow(
                    icon: "tv",
                    title: "Show TV Shows Row",
                    isOn: persistedBinding(\.showHomeTVShowsRow),
                    accessibilityId: "settings-tile-appearance-tvrow"
                )
                .auraDetailRowFocus($focusTarget, id: "appearance-tvrow")

                AuraSettingsToggleRow(
                    icon: "film",
                    title: "Show Movies Row",
                    isOn: persistedBinding(\.showHomeMoviesRow),
                    accessibilityId: "settings-tile-appearance-movierow"
                )
                .auraDetailRowFocus($focusTarget, id: "appearance-movierow")

                AuraSettingsToggleRow(
                    icon: "play.square.stack",
                    title: "Auto-Play Muted Trailers",
                    isOn: persistedBinding(\.autoPlayMutedTrailers),
                    accessibilityId: "settings-tile-appearance-trailers"
                )
                .auraDetailRowFocus($focusTarget, id: "appearance-trailers")
            }

            AuraSettingsGroupSection(header: "Catalogs & Language") {
                AuraSettingsPickerRow(
                    icon: "square.grid.2x2",
                    title: "Movies Grid Layout",
                    value: viewModel.moviesLayoutStyle,
                    accessibilityId: "settings-tile-appearance-movieslayout"
                ) {
                    viewModel.moviesLayoutStyle = viewModel.nextValue(after: viewModel.moviesLayoutStyle, in: SettingsViewModel.moviesLayoutOptions)
                    viewModel.saveSettings(context: modelContext)
                }
                .auraDetailRowFocus($focusTarget, id: "appearance-movieslayout")

                AuraSettingsPickerRow(
                    icon: "film.stack",
                    title: "Movies Category",
                    value: catalogPrefs.moviesCategory.rawValue,
                    accessibilityId: "settings-tile-appearance-moviescat"
                ) {
                    catalogPrefs.moviesCategory = viewModel.nextValue(after: catalogPrefs.moviesCategory, in: MovieCategory.allCases)
                }
                .auraDetailRowFocus($focusTarget, id: "appearance-moviescat")

                AuraSettingsPickerRow(
                    icon: "tv.and.mediabox",
                    title: "Series Category",
                    value: catalogPrefs.seriesCategory.rawValue,
                    accessibilityId: "settings-tile-appearance-seriescat"
                ) {
                    catalogPrefs.seriesCategory = viewModel.nextValue(after: catalogPrefs.seriesCategory, in: SeriesCategory.allCases)
                }
                .auraDetailRowFocus($focusTarget, id: "appearance-seriescat")

                AuraSettingsPickerRow(
                    icon: "arrow.up.arrow.down",
                    title: "Collections Sort Order",
                    value: catalogPrefs.collectionsSortOrder.rawValue,
                    accessibilityId: "settings-tile-appearance-sort"
                ) {
                    catalogPrefs.collectionsSortOrder = viewModel.nextValue(after: catalogPrefs.collectionsSortOrder, in: CollectionsSortOrder.allCases)
                }
                .auraDetailRowFocus($focusTarget, id: "appearance-sort")

                AuraSettingsPickerRow(
                    icon: "globe",
                    title: "Interface Language",
                    value: viewModel.displayLanguageName(for: viewModel.preferredLanguage),
                    accessibilityId: "settings-tile-appearance-lang"
                ) {
                    let codes = SettingsViewModel.languageOptions.map(\.code)
                    viewModel.preferredLanguage = viewModel.nextValue(after: viewModel.preferredLanguage, in: codes)
                    viewModel.saveSettings(context: modelContext)
                }
                .auraDetailRowFocus($focusTarget, id: "appearance-lang")
            }

            AuraSettingsGroupSection(
                header: "Spoilers & Watched Status",
                footer: "Protects unwatched Series episode thumbnails and synopses until watched, focused, or revealed."
            ) {
                AuraSettingsToggleRow(
                    icon: "checkmark.circle",
                    title: "Show Watched Indicator",
                    isOn: persistedBinding(\.showWatchedIndicators),
                    accessibilityId: "settings-tile-appearance-watched"
                )
                .auraDetailRowFocus($focusTarget, id: "appearance-watched")

                AuraSettingsToggleRow(
                    icon: "eye.slash",
                    title: "Blur Unwatched Episode Thumbnails",
                    isOn: persistedBinding(\.blurUnwatchedEpisodeThumbnails),
                    accessibilityId: "settings-tile-appearance-spoilers"
                )
                .auraDetailRowFocus($focusTarget, id: "appearance-spoilers")

                AuraSettingsToggleRow(
                    icon: "text.badge.minus",
                    title: "Hide Unwatched Episode Descriptions",
                    isOn: persistedBinding(\.hideUnwatchedEpisodeDescriptions),
                    accessibilityId: "settings-tile-appearance-spoilers-text"
                )
                .auraDetailRowFocus($focusTarget, id: "appearance-spoilers-text")
            }

        case .library:
            AuraSettingsGroupSection(
                header: "Catalogs & Home",
                footer: "Reloads Home shelves, Continue Watching, Movies, and Series catalogs."
            ) {
                AuraSettingsActionStatusRow(
                    icon: "arrow.clockwise",
                    title: refreshCoordinator.isRefreshing ? "Refreshing Library…" : "Refresh Library & Catalogs",
                    subtitle: refreshCoordinator.statusMessage,
                    trailingValue: refreshCoordinator.isRefreshing ? "Working" : nil,
                    accessibilityId: "settings-refresh-library"
                ) {
                    refreshCoordinator.requestRefresh()
                }
                .auraDetailRowFocus($focusTarget, id: "library-refresh")

                AuraSettingsNavigationRow(
                    icon: "puzzlepiece.extension",
                    title: "Installed JSON Addons",
                    subtitle: "\(viewModel.installedAddons.filter(\.isEnabled).count) of \(viewModel.installedAddons.count) enabled",
                    accessibilityId: "settings-tile-library-addons"
                ) {
                    pushRoute(.addonsAndKeys)
                }
                .auraDetailRowFocus($focusTarget, id: "library-addons")

                AuraSettingsNavigationRow(
                    icon: "arrow.up.arrow.down.circle",
                    title: "Backup & Restore",
                    subtitle: "QR Server · JSON URL",
                    accessibilityId: "settings-tile-library-backup"
                ) {
                    pushRoute(.backupRestore)
                }
                .auraDetailRowFocus($focusTarget, id: "library-backup")
            }

            AuraSettingsGroupSection(header: "Storage & Maintenance") {
                AuraSettingsActionStatusRow(
                    icon: "trash",
                    title: "Clear Cache",
                    subtitle: cacheService.statusMessage,
                    trailingValue: cacheService.isClearing ? "Clearing…" : cacheService.formattedSize,
                    isDestructive: true,
                    accessibilityId: "settings-tile-library-cache"
                ) {
                    cacheService.clearStatusMessage()
                    showClearCacheConfirmation = true
                }
                .auraDetailRowFocus($focusTarget, id: "library-cache")

                AuraSettingsActionStatusRow(
                    icon: "clock.arrow.circlepath",
                    title: "Clear Watch History",
                    isDestructive: true,
                    accessibilityId: "settings-tile-library-history"
                ) {
                    showClearHistoryConfirmation = true
                }
                .auraDetailRowFocus($focusTarget, id: "library-history")

                AuraSettingsActionStatusRow(
                    icon: "bookmark.slash",
                    title: "Clear Watchlist",
                    isDestructive: true,
                    accessibilityId: "settings-tile-library-watchlist"
                ) {
                    showClearWatchlistConfirmation = true
                }
                .auraDetailRowFocus($focusTarget, id: "library-watchlist")
            }

        case .serversAccounts:
            AuraSettingsGroupSection(
                header: "Onboarding & Addons",
                footer: "Configure JSON stream/catalog addons and metadata API keys using your phone or directly on Apple TV."
            ) {
                AuraSettingsNavigationRow(
                    icon: "qrcode",
                    title: "Setup via Phone (QR Code)",
                    subtitle: "Local network web onboarding",
                    accessibilityId: "settings-tile-servers-qr"
                ) {
                    showPhoneQRSetup = true
                }
                .auraDetailRowFocus($focusTarget, id: "servers-qr")

                AuraSettingsNavigationRow(
                    icon: "list.bullet.rectangle",
                    title: "Addons & Metadata API Keys",
                    subtitle: "\(viewModel.installedAddons.count) manifests · \(viewModel.tmdbApiKey.isEmpty ? "TMDB not set" : "TMDB active")",
                    accessibilityId: "settings-tile-servers-addons"
                ) {
                    pushRoute(.addonsAndKeys)
                }
                .auraDetailRowFocus($focusTarget, id: "servers-addons")

                AuraSettingsActionStatusRow(
                    icon: "checkmark.shield",
                    title: viewModel.isTestingConnection ? "Validating Addons…" : "Validate Enabled JSON Addons",
                    subtitle: viewModel.connectionTestStatus,
                    accessibilityId: "settings-tile-servers-validate"
                ) {
                    viewModel.saveSettings(context: modelContext)
                    Task {
                        await viewModel.testAIOStreamsConnection()
                    }
                }
                .auraDetailRowFocus($focusTarget, id: "servers-validate")
            }

        case .trakt:
            EmptyView()

        case .artworkMetadata:
            AuraSettingsGroupSection(
                header: "Artwork & Subtitles",
                footer: "Loads transparent TMDB ClearLogos on Home and auto-aligns external SRT/VTT subtitles on playback start."
            ) {
                AuraSettingsToggleRow(
                    icon: "sparkles.rectangle.stack",
                    title: "Official TMDB Logos on Home",
                    isOn: persistedBinding(\.includeLogosInHome),
                    accessibilityId: "settings-tile-artwork-logos"
                )
                .auraDetailRowFocus($focusTarget, id: "artwork-logos")

                AuraSettingsPickerRow(
                    icon: "globe",
                    title: "Preferred Logo Language",
                    value: viewModel.preferredArtworkLanguage,
                    accessibilityId: "settings-tile-artwork-lang"
                ) {
                    viewModel.preferredArtworkLanguage = viewModel.nextValue(after: viewModel.preferredArtworkLanguage, in: SettingsViewModel.artworkLanguageOptions)
                    viewModel.saveSettings(context: modelContext)
                }
                .auraDetailRowFocus($focusTarget, id: "artwork-lang")

                AuraSettingsToggleRow(
                    icon: "waveform.and.magnifyingglass",
                    title: "Auto-Sync External Subtitles",
                    isOn: persistedBinding(\.autoSyncSubtitles),
                    accessibilityId: "settings-tile-artwork-autosync"
                )
                .auraDetailRowFocus($focusTarget, id: "artwork-autosync")

                AuraSettingsActionStatusRow(
                    icon: "arrow.counterclockwise",
                    title: "Restore All Default Artwork",
                    trailingValue: "\(artworkOverrides.count) title\(artworkOverrides.count == 1 ? "" : "s")",
                    isDestructive: true,
                    accessibilityId: "settings-tile-artwork-restore"
                ) {
                    showRestoreArtworkConfirmation = true
                }
                .auraDetailRowFocus($focusTarget, id: "artwork-restore")
            }

        case .about:
            AuraSettingsGroupSection(header: "Application") {
                AuraSettingsActionStatusRow(
                    icon: "app.badge",
                    title: "Version",
                    trailingValue: appVersionDisplay,
                    accessibilityId: "settings-tile-about-app"
                ) {}
                .auraDetailRowFocus($focusTarget, id: "about-app")

                AuraSettingsActionStatusRow(
                    icon: "appletv",
                    title: "Target Platform",
                    trailingValue: "Apple TV 4K · tvOS 27.2",
                    accessibilityId: "settings-tile-about-platform"
                ) {}
                .auraDetailRowFocus($focusTarget, id: "about-platform")

                AuraSettingsActionStatusRow(
                    icon: "play.circle",
                    title: "Video Engine",
                    trailingValue: "AetherEngine",
                    accessibilityId: "settings-tile-about-engine"
                ) {}
                .auraDetailRowFocus($focusTarget, id: "about-engine")

                AuraSettingsActionStatusRow(
                    icon: "server.rack",
                    title: "Metadata & Streams",
                    trailingValue: "TMDB · AIOStreams",
                    accessibilityId: "settings-tile-about-providers"
                ) {}
                .auraDetailRowFocus($focusTarget, id: "about-providers")
            }
        }
    }

    // MARK: - Focus & Navigation Helpers

    private func firstDetailRowId(for category: SettingsCategory) -> String {
        switch category {
        case .playback: return "playback-resume"
        case .subtitles: return "subtitles-style"
        case .skipIntroCredits: return "skip-intro"
        case .appearance: return "appearance-hero"
        case .library: return "library-refresh"
        case .serversAccounts: return "servers-qr"
        case .trakt: return "playback-resume"
        case .artworkMetadata: return "artwork-logos"
        case .about: return "about-app"
        }
    }

    private func enterDetailPane(for category: SettingsCategory) {
        selectedCategory = category
        previewCategory = category
        isInDetailPane = true
        let targetRow = lastFocusedDetailRowIdByCategory[category] ?? firstDetailRowId(for: category)
        Task { @MainActor in
            await Task.yield()
            focusTarget = .detailRow(targetRow)
        }
    }

    private func exitDetailPaneToSidebar() {
        isInDetailPane = false
        let targetCategory = selectedCategory
        Task { @MainActor in
            await Task.yield()
            focusTarget = .category(targetCategory)
        }
    }

    private func handleMenuExit() {
        if !navigationPath.isEmpty {
            navigationPath.removeLast()
        } else if activeDetailPaneMode {
            exitDetailPaneToSidebar()
        } else {
            onOpenSidebar?()
        }
    }

    private func pushRoute(_ route: SettingsRoute) {
        navigationPath.append(route)
    }

    private func initializeCategoryAndFocusIfNeeded() {
        guard !didInitializeState else { return }
        didInitializeState = true

        var initialCategory = SettingsCategory(rawValue: storedCategoryRaw) ?? .playback
        if !initialCategory.isImplemented {
            initialCategory = .playback
        }
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let idx = args.firstIndex(of: "-settingsCategory"), args.indices.contains(idx + 1) {
            let requested = args[idx + 1].lowercased()
            if let matched = SettingsCategory.visibleCategories.first(where: {
                $0.rawValue.lowercased() == requested || $0.accessibilitySlug == requested
            }) {
                initialCategory = matched
            }
        }
        #endif
        selectedCategory = initialCategory
        previewCategory = initialCategory

        if focusTarget == nil {
            Task { @MainActor in
                await Task.yield()
                if focusTarget == nil && navigationPath.isEmpty {
                    focusTarget = .category(initialCategory)
                }
            }
        }
    }

    private func persistedBinding<T>(_ keyPath: ReferenceWritableKeyPath<SettingsViewModel, T>) -> Binding<T> {
        Binding(
            get: { viewModel[keyPath: keyPath] },
            set: { newValue in
                viewModel[keyPath: keyPath] = newValue
                viewModel.saveSettings(context: modelContext)
            }
        )
    }

    // MARK: - Pushed Sub-Pages (Unified Charcoal Surface)

    @ViewBuilder
    private func destinationView(for route: SettingsRoute) -> some View {
        switch route {
        case .subtitleStyle:
            SettingsSubtitleStylePreviewView(viewModel: viewModel)
        case .subtitleSize:
            SettingsSubtitleSizePositionView(viewModel: viewModel)
        case .customFonts:
            SettingsCustomFontsView(viewModel: viewModel, showPhoneQRSetup: $showPhoneQRSetup)
        case .firstLanguage:
            SettingsLanguagePickerView(
                title: "First Language",
                selection: persistedBinding(\.subtitleLanguage),
                viewModel: viewModel
            )
        case .secondLanguage:
            SettingsLanguagePickerView(
                title: "Second Language",
                selection: persistedBinding(\.secondarySubtitleLanguage),
                viewModel: viewModel
            )
        case .aiTranslation:
            SettingsAITranslationView(viewModel: viewModel, showSavedAlert: $showSavedAlert)
        case .homeLayout:
            SettingsHomeLayoutView(layoutStore: layoutStore, viewModel: viewModel)
        case .backupRestore:
            SettingsBackupRestoreView(viewModel: viewModel, showPhoneQRSetup: $showPhoneQRSetup)
        case .addonsAndKeys:
            SettingsAddonsAndKeysView(
                viewModel: viewModel,
                showSavedAlert: $showSavedAlert,
                pendingAddonRemoval: $pendingAddonRemoval
            )
        }
    }
}

// MARK: - Left Sidebar Leaf Category Row (3 Exact Visual States + matchedGeometryEffect Capsule)

private struct SettingsSidebarCategoryRow: View, Equatable {
    let category: SettingsCategory
    let visualState: AuraSettingsRowVisualState
    let isSelected: Bool
    let isSidebarDimmed: Bool
    let pillNamespace: Namespace.ID
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static func == (lhs: SettingsSidebarCategoryRow, rhs: SettingsSidebarCategoryRow) -> Bool {
        lhs.category == rhs.category &&
        lhs.visualState == rhs.visualState &&
        lhs.isSelected == rhs.isSelected &&
        lhs.isSidebarDimmed == rhs.isSidebarDimmed
    }

    private var accessibilityStateValue: String {
        switch visualState {
        case .focused:
            return isSelected ? "Focused, Selected" : "Focused"
        case .selectedInactive:
            return "Selected"
        case .idle:
            return ""
        }
    }

    private var foregroundColor: Color {
        switch visualState {
        case .focused:
            return AuraColorSystem.focusedDarkInk
        case .selectedInactive:
            return .white
        case .idle:
            return Color.white.opacity(isSidebarDimmed ? 0.50 : 0.68)
        }
    }

    var body: some View {
        let capsuleShape = Capsule(style: .continuous)

        Button(action: action) {
            HStack(spacing: 18) {
                Image(systemName: category.iconName)
                    .font(.system(size: 22, weight: visualState == .idle ? .regular : .semibold))
                    .foregroundStyle(foregroundColor)
                    .frame(width: 32)

                Text(category.rawValue)
                    .font(.system(size: 24, weight: visualState == .idle ? .medium : .semibold))
                    .foregroundStyle(foregroundColor)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 8)
            }
            .padding(.horizontal, 22)
            .frame(maxWidth: .infinity, minHeight: 62, maxHeight: 62, alignment: .leading)
            .background {
                if visualState == .focused {
                    capsuleShape
                        .fill(Color.white)
                        .matchedGeometryEffect(id: "settingsSidebarPill", in: pillNamespace)
                        .shadow(color: Color.black.opacity(0.45), radius: 14, x: 0, y: 6)
                } else if visualState == .selectedInactive {
                    capsuleShape
                        .fill(AuraColorSystem.charcoalControlPill)
                } else {
                    capsuleShape
                        .fill(Color.white.opacity(0.001))
                }
            }
            .contentShape(capsuleShape)
            .animation(reduceMotion ? nil : AuraMotion.snappyFocusSpring, value: visualState)
        }
        .buttonStyle(AuraTactilePlatterFreeButtonStyle())
        .focusEffectDisabled()
        .accessibilityIdentifier("settings-cat-\(category.accessibilitySlug)")
        .accessibilityLabel(category.rawValue)
        .accessibilityValue(accessibilityStateValue)
        .accessibilityHint("Opens \(category.rawValue) settings")
    }
}

// MARK: - Explicit Detail-Row Focus Environment Bridge (Belt-and-Suspenders tvOS Focus Visibility)

private struct AuraExplicitRowFocusedKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

private extension EnvironmentValues {
    var auraExplicitRowFocused: Bool {
        get { self[AuraExplicitRowFocusedKey.self] }
        set { self[AuraExplicitRowFocusedKey.self] = newValue }
    }
}

private extension View {
    func auraDetailRowFocus(_ binding: FocusState<SettingsFocusTarget?>.Binding, id: String) -> some View {
        let target = SettingsFocusTarget.detailRow(id)
        return self
            .environment(\.auraExplicitRowFocused, binding.wrappedValue == target)
            .focused(binding, equals: target)
    }
}

// MARK: - Standardized Reusable Grouped Section & 4 Leaf Settings Row Styles

private struct AuraSettingsGroupSection<Content: View>: View {
    let header: String?
    var footer: String? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let header, !header.isEmpty {
                Text(header)
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.46))
                    .padding(.leading, 8)
            }

            VStack(spacing: 8) {
                content()
            }

            if let footer, !footer.isEmpty {
                Text(footer)
                    .font(.system(size: 18, weight: .regular))
                    .foregroundStyle(Color.white.opacity(0.40))
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 8)
                    .padding(.top, 4)
            }
        }
    }
}

/// Shared dark/white rounded row container used by all 4 standardized Settings row styles.
/// Unfocused: `#161921` (`16pt` radius) with subtle hairline border.
/// Focused: unmistakable pure `#FFFFFF` (`16pt` radius), `1.02` lift, deep elevation shadow.
private struct AuraSettingsRowShell<Content: View>: View {
    let isFocused: Bool
    let reduceMotion: Bool
    @ViewBuilder var content: () -> Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)

        content()
            .padding(.horizontal, 22)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, minHeight: 74, alignment: .leading)
            .background(
                shape.fill(isFocused ? Color.white : AuraColorSystem.charcoalCardSurface)
            )
            .overlay(
                shape.strokeBorder(isFocused ? Color.clear : Color.white.opacity(0.05), lineWidth: 1)
            )
            .contentShape(shape)
            .scaleEffect(isFocused && !reduceMotion ? 1.02 : 1.0)
            .shadow(
                color: isFocused ? Color.black.opacity(0.58) : .clear,
                radius: isFocused ? 20 : 0,
                x: 0,
                y: isFocused ? 10 : 0
            )
            .zIndex(isFocused ? 2 : 0)
            .animation(reduceMotion ? nil : AuraMotion.snappyFocusSpring, value: isFocused)
    }
}

private struct AuraSettingsRowIconBadge: View {
    var systemImage: String? = nil
    var textGlyph: String? = nil
    let isFocused: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isFocused ? Color.black.opacity(0.07) : Color.white.opacity(0.07))
                .frame(width: 44, height: 44)

            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(isFocused ? AuraColorSystem.focusedDarkInk : Color.white.opacity(0.88))
            } else if let textGlyph {
                Text(textGlyph)
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(isFocused ? AuraColorSystem.focusedDarkInk : Color.white.opacity(0.88))
            }
        }
    }
}

/// 1. Navigation Row (`>`): Icon + title + muted preview subtitle + chevron.
private struct AuraSettingsNavigationRow: View {
    var icon: String? = nil
    var iconText: String? = nil
    let title: String
    var subtitle: String? = nil
    let accessibilityId: String
    let action: () -> Void

    @Environment(\.auraExplicitRowFocused) private var isExplicitlyFocused
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        AuraFocusableButton(action: action) { isButtonFocused in
            let isFocused = isExplicitlyFocused || isButtonFocused
            AuraSettingsRowShell(isFocused: isFocused, reduceMotion: reduceMotion) {
                HStack(spacing: 18) {
                    if icon != nil || iconText != nil {
                        AuraSettingsRowIconBadge(systemImage: icon, textGlyph: iconText, isFocused: isFocused)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(title)
                            .font(.system(size: 23, weight: .semibold))
                            .foregroundStyle(isFocused ? AuraColorSystem.focusedDarkInk : .white)
                            .lineLimit(1)

                        if let subtitle, !subtitle.isEmpty {
                            Text(subtitle)
                                .font(.system(size: 18, weight: .regular).monospacedDigit())
                                .foregroundStyle(isFocused ? AuraColorSystem.focusedDarkInk.opacity(0.64) : Color.white.opacity(0.48))
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                    }

                    Spacer(minLength: 16)

                    Image(systemName: "chevron.right")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(isFocused ? AuraColorSystem.focusedDarkInk.opacity(0.70) : Color.white.opacity(0.44))
                }
            }
        }
        .zIndex(isExplicitlyFocused ? 2 : 0)
        .accessibilityIdentifier(accessibilityId)
        .accessibilityLabel(subtitle.map { "\(title), \($0)" } ?? title)
    }
}

/// 2. Picker / Cycle Row (`⌄`): Optional icon + title + current value + up/down chevrons.
private struct AuraSettingsPickerRow: View {
    var icon: String? = nil
    let title: String
    let value: String
    let accessibilityId: String
    let action: () -> Void

    @Environment(\.auraExplicitRowFocused) private var isExplicitlyFocused
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        AuraFocusableButton(action: action) { isButtonFocused in
            let isFocused = isExplicitlyFocused || isButtonFocused
            AuraSettingsRowShell(isFocused: isFocused, reduceMotion: reduceMotion) {
                HStack(spacing: 18) {
                    if let icon {
                        AuraSettingsRowIconBadge(systemImage: icon, isFocused: isFocused)
                    }

                    Text(title)
                        .font(.system(size: 23, weight: .semibold))
                        .foregroundStyle(isFocused ? AuraColorSystem.focusedDarkInk : .white)
                        .lineLimit(1)

                    Spacer(minLength: 16)

                    HStack(spacing: 8) {
                        Text(value)
                            .font(.system(size: 21, weight: .medium).monospacedDigit())
                            .foregroundStyle(isFocused ? AuraColorSystem.focusedDarkInk.opacity(0.80) : Color.white.opacity(0.62))
                            .lineLimit(1)

                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(isFocused ? AuraColorSystem.focusedDarkInk.opacity(0.62) : Color.white.opacity(0.46))
                    }
                }
            }
        }
        .zIndex(isExplicitlyFocused ? 2 : 0)
        .accessibilityIdentifier(accessibilityId)
        .accessibilityLabel("\(title), \(value)")
    }
}

/// 3. Toggle Row: Icon + title + clean monochrome white/dark-gray pill toggle switch (zero loud accent colors).
private struct AuraSettingsToggleRow: View {
    var icon: String? = nil
    let title: String
    @Binding var isOn: Bool
    let accessibilityId: String

    @Environment(\.auraExplicitRowFocused) private var isExplicitlyFocused
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        AuraFocusableButton {
            isOn.toggle()
        } label: { isButtonFocused in
            let isFocused = isExplicitlyFocused || isButtonFocused
            AuraSettingsRowShell(isFocused: isFocused, reduceMotion: reduceMotion) {
                HStack(spacing: 18) {
                    if let icon {
                        AuraSettingsRowIconBadge(systemImage: icon, isFocused: isFocused)
                    }

                    Text(title)
                        .font(.system(size: 23, weight: .semibold))
                        .foregroundStyle(isFocused ? AuraColorSystem.focusedDarkInk : .white)
                        .lineLimit(1)

                    Spacer(minLength: 16)

                    monochromeToggleSwitch(isFocused: isFocused)
                }
            }
        }
        .zIndex(isExplicitlyFocused ? 2 : 0)
        .accessibilityIdentifier(accessibilityId)
        .accessibilityLabel("\(title), \(isOn ? "On" : "Off")")
        .accessibilityValue(isOn ? "On" : "Off")
    }

    private func monochromeToggleSwitch(isFocused: Bool) -> some View {
        let trackFill: Color = {
            if isFocused {
                return isOn ? AuraColorSystem.focusedDarkInk : Color.black.opacity(0.18)
            } else {
                return isOn ? Color.white : Color.white.opacity(0.18)
            }
        }()
        let thumbFill: Color = {
            if isFocused {
                return .white
            } else {
                return isOn ? AuraColorSystem.focusedDarkInk : Color.white.opacity(0.76)
            }
        }()

        return ZStack(alignment: isOn ? .trailing : .leading) {
            Capsule(style: .continuous)
                .fill(trackFill)
                .frame(width: 58, height: 34)

            Circle()
                .fill(thumbFill)
                .frame(width: 26, height: 26)
                .padding(4)
        }
        .animation(reduceMotion ? nil : AuraMotion.snappyFocusSpring, value: isOn)
    }
}

/// 4. Action / Status Row: Icon + title + right-aligned value or muted status/stats subtitle with `.monospacedDigit()`.
private struct AuraSettingsActionStatusRow: View {
    var icon: String? = nil
    let title: String
    var subtitle: String? = nil
    var trailingValue: String? = nil
    var isDestructive: Bool = false
    let accessibilityId: String
    let action: () -> Void

    @Environment(\.auraExplicitRowFocused) private var isExplicitlyFocused
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        AuraFocusableButton(action: action) { isButtonFocused in
            let isFocused = isExplicitlyFocused || isButtonFocused
            let titleInk: Color = {
                if isFocused { return isDestructive ? Color(red: 0.76, green: 0.14, blue: 0.14) : AuraColorSystem.focusedDarkInk }
                return isDestructive ? AppPalette.errorInk : .white
            }()

            AuraSettingsRowShell(isFocused: isFocused, reduceMotion: reduceMotion) {
                HStack(spacing: 18) {
                    if let icon {
                        AuraSettingsRowIconBadge(systemImage: icon, isFocused: isFocused)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(title)
                            .font(.system(size: 23, weight: .semibold))
                            .foregroundStyle(titleInk)
                            .lineLimit(1)

                        if let subtitle, !subtitle.isEmpty {
                            Text(subtitle)
                                .font(.system(size: 18, weight: .regular).monospacedDigit())
                                .foregroundStyle(isFocused ? AuraColorSystem.focusedDarkInk.opacity(0.64) : Color.white.opacity(0.48))
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                    }

                    Spacer(minLength: 16)

                    if let trailingValue, !trailingValue.isEmpty {
                        Text(trailingValue)
                            .font(.system(size: 21, weight: .medium).monospacedDigit())
                            .foregroundStyle(isFocused ? AuraColorSystem.focusedDarkInk.opacity(0.80) : Color.white.opacity(0.60))
                            .lineLimit(1)
                    }
                }
            }
        }
        .zIndex(isExplicitlyFocused ? 2 : 0)
        .accessibilityIdentifier(accessibilityId)
        .accessibilityLabel(trailingValue.map { "\(title), \($0)" } ?? title)
    }
}

// MARK: - Pushed Settings Sub-Views (Unified Charcoal Surface)

private struct SettingsSubtitleStylePreviewView: View {
    @Environment(\.modelContext) private var modelContext
    let viewModel: SettingsViewModel

    var body: some View {
        let previewStyle = SubtitleStyle(
            fontSize: viewModel.subtitleFontSize,
            fontWeight: viewModel.subtitleFontWeight,
            fontName: viewModel.subtitleFontName,
            textColor: viewModel.subtitleTextColor,
            textOpacity: viewModel.subtitleTextOpacity,
            backgroundOpacity: viewModel.subtitleBackgroundOpacity,
            bottomOffset: viewModel.subtitleBottomOffset
        )

        ZStack {
            AuraColorSystem.charcoalCanvas.ignoresSafeArea()

            List {
                Section("Mini LED Live Preview") {
                    VStack(spacing: 10) {
                        Text(SubtitleProcessor.process(
                            text: "هذه ترجمة عربية مصممة لشاشات Mini LED بدون توهج.",
                            isArabic: true,
                            fixRTL: viewModel.fixArabicRTL,
                            fixReversedPunctuation: viewModel.fixReversedPunctuation
                        ))
                        .font(previewStyle.font)
                        .foregroundStyle(previewStyle.colorValue)

                        Text("Sharp cinema subtitles with zero Mini LED blooming.")
                            .font(previewStyle.font)
                            .foregroundStyle(previewStyle.colorValue)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
                    .padding(.horizontal, 24)
                    .background(
                        Color.black.opacity(max(viewModel.subtitleBackgroundOpacity, 0.0)),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                }

                Section("Preset Color") {
                    ForEach(SubtitleStyle.miniLEDPresets) { preset in
                        let isSelected = viewModel.subtitleTextColor.lowercased() == preset.name.lowercased()
                        Button {
                            viewModel.subtitleTextColor = preset.name
                            viewModel.saveSettings(context: modelContext)
                        } label: {
                            HStack(spacing: 16) {
                                Circle()
                                    .fill(preset.color)
                                    .frame(width: 22, height: 22)
                                    .overlay(Circle().stroke(Color.white.opacity(0.24), lineWidth: 1))

                                Text(preset.name)

                                Spacer()

                                Text(preset.subtitle)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)

                                if isSelected {
                                    Image(systemName: "checkmark")
                                        .fontWeight(.bold)
                                }
                            }
                        }
                    }
                }

                Section("Opacity & Background Box") {
                    LabeledContent("Subtitle Opacity") {
                        Text("\(Int((viewModel.subtitleTextOpacity * 100).rounded()))%")
                            .monospacedDigit()
                    }

                    Button("Decrease Opacity (-5%)") {
                        viewModel.subtitleTextOpacity = max(0.40, viewModel.subtitleTextOpacity - 0.05)
                        viewModel.saveSettings(context: modelContext)
                    }

                    Button("Increase Opacity (+5%)") {
                        viewModel.subtitleTextOpacity = min(1.00, viewModel.subtitleTextOpacity + 0.05)
                        viewModel.saveSettings(context: modelContext)
                    }

                    Picker(
                        "Background Box Opacity",
                        selection: Binding(
                            get: { viewModel.subtitleBackgroundOpacity },
                            set: { newValue in
                                viewModel.subtitleBackgroundOpacity = newValue
                                viewModel.saveSettings(context: modelContext)
                            }
                        )
                    ) {
                        ForEach(SettingsViewModel.subtitleBackgroundOpacityOptions, id: \.self) { value in
                            Text("\(Int(value * 100))%").tag(value)
                        }
                    }
                }
            }
            .listStyle(.grouped)
            .auraSettingsScrollMargins()
        }
        .auraSettingsNavigationHeader("Style & Preview")
    }
}

private struct SettingsSubtitleSizePositionView: View {
    @Environment(\.modelContext) private var modelContext
    let viewModel: SettingsViewModel

    var body: some View {
        ZStack {
            AuraColorSystem.charcoalCanvas.ignoresSafeArea()

            List {
                Section("Typography & Placement") {
                    Picker(
                        "Font Size",
                        selection: Binding(
                            get: { viewModel.subtitleFontSize },
                            set: { newValue in
                                viewModel.subtitleFontSize = newValue
                                viewModel.saveSettings(context: modelContext)
                            }
                        )
                    ) {
                        ForEach(SettingsViewModel.subtitleSizeOptions, id: \.self) { size in
                            Text("\(Int(size)) pt").tag(size)
                        }
                    }

                    Picker(
                        "Font Weight",
                        selection: Binding(
                            get: { viewModel.subtitleFontWeight },
                            set: { newValue in
                                viewModel.subtitleFontWeight = newValue
                                viewModel.saveSettings(context: modelContext)
                            }
                        )
                    ) {
                        ForEach(SettingsViewModel.fontWeightOptions, id: \.self) { weight in
                            Text(weight).tag(weight)
                        }
                    }

                    Picker(
                        "Bottom Offset",
                        selection: Binding(
                            get: { viewModel.subtitleBottomOffset },
                            set: { newValue in
                                viewModel.subtitleBottomOffset = newValue
                                viewModel.saveSettings(context: modelContext)
                            }
                        )
                    ) {
                        ForEach(SettingsViewModel.subtitleBottomOffsetOptions, id: \.self) { offset in
                            Text("\(Int(offset)) pt").tag(offset)
                        }
                    }
                }
            }
            .listStyle(.grouped)
            .auraSettingsScrollMargins()
        }
        .auraSettingsNavigationHeader("Size & Position")
    }
}

private struct SettingsCustomFontsView: View {
    @Environment(\.modelContext) private var modelContext
    let viewModel: SettingsViewModel
    @Binding var showPhoneQRSetup: Bool

    var body: some View {
        let allFonts = SettingsViewModel.fontNameOptions

        ZStack {
            AuraColorSystem.charcoalCanvas.ignoresSafeArea()

            List {
                Section {
                    Button {
                        showPhoneQRSetup = true
                    } label: {
                        Label("Import Font from Phone (QR)", systemImage: "qrcode")
                    }
                } footer: {
                    Text("Upload custom Arabic or Latin font files directly from your phone over local Wi-Fi.")
                }

                Section("Available Fonts (\(allFonts.count))") {
                    ForEach(allFonts, id: \.self) { fontName in
                        let isSelected = viewModel.subtitleFontName == fontName
                        let sampleStyle = SubtitleStyle(
                            fontSize: 22,
                            fontWeight: viewModel.subtitleFontWeight,
                            fontName: fontName,
                            textColor: viewModel.subtitleTextColor,
                            textOpacity: viewModel.subtitleTextOpacity
                        )

                        Button {
                            viewModel.subtitleFontName = fontName
                            viewModel.saveSettings(context: modelContext)
                        } label: {
                            HStack {
                                Text(fontName)
                                    .lineLimit(1)
                                Spacer()
                                Text("Aa · خط الترجمة")
                                    .font(sampleStyle.font)
                                    .foregroundStyle(sampleStyle.colorValue)
                                    .lineLimit(1)
                                if isSelected {
                                    Image(systemName: "checkmark")
                                        .fontWeight(.bold)
                                }
                            }
                        }
                    }
                }
            }
            .listStyle(.grouped)
            .auraSettingsScrollMargins()
        }
        .auraSettingsNavigationHeader("Custom Fonts")
    }
}

private struct SettingsLanguagePickerView: View {
    @Environment(\.modelContext) private var modelContext
    let title: String
    @Binding var selection: String
    let viewModel: SettingsViewModel

    var body: some View {
        ZStack {
            AuraColorSystem.charcoalCanvas.ignoresSafeArea()

            List {
                Section(title) {
                    ForEach(SettingsViewModel.languageOptions, id: \.code) { lang in
                        let isSelected = selection == lang.code
                        Button {
                            selection = lang.code
                            viewModel.saveSettings(context: modelContext)
                        } label: {
                            HStack {
                                Text(lang.name)
                                Spacer()
                                Text(lang.code.uppercased())
                                    .foregroundStyle(.secondary)
                                    .padding(.trailing, 8)
                                if isSelected {
                                    Image(systemName: "checkmark")
                                        .fontWeight(.bold)
                                }
                            }
                        }
                    }
                }
            }
            .listStyle(.grouped)
            .auraSettingsScrollMargins()
        }
        .auraSettingsNavigationHeader(title)
    }
}

private struct SettingsAITranslationView: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var viewModel: SettingsViewModel
    @Binding var showSavedAlert: Bool

    var body: some View {
        ZStack {
            AuraColorSystem.charcoalCanvas.ignoresSafeArea()

            Form {
                Section {
                    Toggle("AI Live Subtitle Translation", isOn: $viewModel.aiTranslationEnabled)

                    Picker("Translation Provider", selection: $viewModel.aiTranslationProvider) {
                        ForEach(SettingsViewModel.aiTranslationProviderOptions, id: \.self) { provider in
                            Text(provider).tag(provider)
                        }
                    }

                    Picker("Target Language", selection: $viewModel.aiTranslationTargetLanguage) {
                        ForEach(SettingsViewModel.languageOptions, id: \.code) { lang in
                            Text(lang.name).tag(lang.code)
                        }
                    }

                    SecureField("Translation API Key", text: $viewModel.aiTranslationApiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    if viewModel.aiTranslationProvider == "Custom (Ollama / OpenAI)" {
                        TextField("Custom Endpoint URL", text: $viewModel.aiTranslationCustomEndpoint)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }

                    TextField("Translation Model (\(viewModel.defaultAIModelPlaceholder(for: viewModel.aiTranslationProvider)))", text: $viewModel.aiTranslationModel)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    Button("Save Translation Settings") {
                        viewModel.saveSettings(context: modelContext)
                        showSavedAlert = true
                    }
                } header: {
                    Text("AI Live Subtitle Translation")
                } footer: {
                    Text("Translates upcoming SRT/VTT lines in batches ahead of playback while leaving ASS and PGS graphics untouched.")
                }
            }
            .formStyle(.grouped)
            .auraSettingsScrollMargins()
        }
        .auraSettingsNavigationHeader("AI Live Translation")
    }
}

private struct SettingsAddonsAndKeysView: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var viewModel: SettingsViewModel
    @Binding var showSavedAlert: Bool
    @Binding var pendingAddonRemoval: InstalledJSONAddon?

    var body: some View {
        ZStack {
            AuraColorSystem.charcoalCanvas.ignoresSafeArea()

            Form {
                Section {
                    TextField("https://.../manifest.json", text: $viewModel.libraryAddonURLInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .onSubmit {
                            Task {
                                await viewModel.addStrictJSONAddon(viewModel.libraryAddonURLInput, context: modelContext)
                            }
                        }

                    Button(viewModel.isAddingJSONAddon ? "Installing Addon..." : "Install Addon from URL") {
                        Task {
                            await viewModel.addStrictJSONAddon(viewModel.libraryAddonURLInput, context: modelContext)
                        }
                    }
                    .disabled(viewModel.isAddingJSONAddon)

                    if viewModel.isAddingJSONAddon {
                        HStack(spacing: 12) {
                            ProgressView().tint(.white)
                            Text("Validating and fetching JSON...")
                                .foregroundStyle(.secondary)
                        }
                    } else if let errorMsg = viewModel.jsonAddonErrorMessage, !errorMsg.isEmpty {
                        Label(errorMsg, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(AppPalette.errorInk)
                    } else if let okMsg = viewModel.jsonAddonStatusMessage, !okMsg.isEmpty {
                        Label(okMsg, systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.white)
                    }
                } header: {
                    Text("Install JSON Addon")
                } footer: {
                    Text("Enter any valid http:// or https:// .json addon URL (Catalog, Subtitles, Stream, or Meta).")
                }

                if viewModel.installedAddons.isEmpty {
                    Section("Installed JSON Addons") {
                        Text("No JSON addons installed yet.")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    ForEach(viewModel.installedAddons) { addon in
                        let capsText = addon.capabilities.isEmpty ? "JSON" : addon.capabilities.map(\.rawValue).joined(separator: " · ")
                        Section {
                            LabeledContent("Capabilities", value: capsText)

                            Toggle(
                                "Enabled",
                                isOn: Binding(
                                    get: { addon.isEnabled },
                                    set: { _ in
                                        viewModel.toggleJSONAddon(addon, context: modelContext)
                                    }
                                )
                            )

                            Button("Remove Addon", role: .destructive) {
                                pendingAddonRemoval = addon
                            }
                        } header: {
                            Text(addon.name)
                        } footer: {
                            Text(addon.url)
                        }
                    }
                }

                Section("Metadata & Subtitle API Keys") {
                    SecureField("TMDB API Key (v3)", text: $viewModel.tmdbApiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    SecureField("MDBList API Key (Optional)", text: $viewModel.mdblistApiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    SecureField("OMDb API Key (Optional — Episode IMDb)", text: $viewModel.omdbApiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    SecureField("SubDL API Key (Optional)", text: $viewModel.subdlApiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    SecureField("OpenSubtitles API Key (Optional)", text: $viewModel.openSubtitlesApiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    Button("Save API Keys") {
                        viewModel.saveSettings(context: modelContext)
                        showSavedAlert = true
                    }
                }
            }
            .formStyle(.grouped)
            .auraSettingsScrollMargins()
        }
        .auraSettingsNavigationHeader("Addons & API Keys")
    }
}

private struct SettingsHomeLayoutView: View {
    @Environment(\.modelContext) private var modelContext
    let layoutStore: HomeCatalogLayoutStore
    let viewModel: SettingsViewModel
    @State private var editingLayoutRow: HomeCatalogRowConfig? = nil
    @State private var editingLayoutRowDraft: String = ""

    var body: some View {
        let rows = layoutStore.rows

        ZStack {
            AuraColorSystem.charcoalCanvas.ignoresSafeArea()

            List {
                Section {
                    Button {
                        layoutStore.resetToDefault()
                        viewModel.syncHomeLayoutFromStore(layoutStore, context: modelContext)
                    } label: {
                        Label("Reset Home Layout to Default Order", systemImage: "arrow.counterclockwise")
                    }
                } footer: {
                    Text("Reorder, rename (Arabic or English), or hide built-in and JSON addon shelves on Home.")
                }

                if rows.isEmpty {
                    Section("Home Shelves") {
                        Text("No catalog shelves registered yet. Visit Home to populate built-in and JSON addon rows.")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                        Section {
                            Toggle(
                                "Show on Home",
                                isOn: Binding(
                                    get: { row.isVisible },
                                    set: { _ in
                                        layoutStore.toggleVisibility(id: row.id)
                                        viewModel.syncHomeLayoutFromStore(layoutStore, context: modelContext)
                                    }
                                )
                            )

                            Button {
                                layoutStore.moveUp(id: row.id)
                                viewModel.syncHomeLayoutFromStore(layoutStore, context: modelContext)
                            } label: {
                                Label("Move Up", systemImage: "arrow.up")
                            }
                            .disabled(index == 0)

                            Button {
                                layoutStore.moveDown(id: row.id)
                                viewModel.syncHomeLayoutFromStore(layoutStore, context: modelContext)
                            } label: {
                                Label("Move Down", systemImage: "arrow.down")
                            }
                            .disabled(index + 1 >= rows.count)

                            Button {
                                editingLayoutRowDraft = row.customTitle ?? row.defaultTitle
                                editingLayoutRow = row
                            } label: {
                                LabeledContent("Rename Shelf", value: row.effectiveTitle)
                            }

                            if row.hasCustomTitle {
                                Button("Reset to \"\(row.defaultTitle)\"") {
                                    layoutStore.resetName(id: row.id)
                                    viewModel.syncHomeLayoutFromStore(layoutStore, context: modelContext)
                                }
                            }
                        } header: {
                            Text("\(index + 1). \(row.effectiveTitle)")
                        } footer: {
                            Text(row.hasCustomTitle ? "Renamed · Default: \(row.defaultTitle)" : row.sourceSubtitle)
                        }
                    }
                }
            }
            .listStyle(.grouped)
            .auraSettingsScrollMargins()
        }
        .auraSettingsNavigationHeader("Home Layout")
        .alert(
            "Rename Shelf",
            isPresented: Binding(
                get: { editingLayoutRow != nil },
                set: { if !$0 { editingLayoutRow = nil } }
            ),
            presenting: editingLayoutRow
        ) { row in
            TextField("Row Title (Arabic or English)", text: $editingLayoutRowDraft)
            Button("Save") {
                layoutStore.rename(id: row.id, to: editingLayoutRowDraft)
                viewModel.syncHomeLayoutFromStore(layoutStore, context: modelContext)
                editingLayoutRow = nil
            }
            if row.hasCustomTitle {
                Button("Reset Name") {
                    layoutStore.resetName(id: row.id)
                    viewModel.syncHomeLayoutFromStore(layoutStore, context: modelContext)
                    editingLayoutRow = nil
                }
            }
            Button("Cancel", role: .cancel) {
                editingLayoutRow = nil
            }
        } message: { row in
            Text("Enter a custom Arabic or English title for \(row.defaultTitle).")
        }
        .onAppear {
            _ = layoutStore.sync()
        }
    }
}

private struct SettingsBackupRestoreView: View {
    @Environment(\.modelContext) private var modelContext
    let viewModel: SettingsViewModel
    @Binding var showPhoneQRSetup: Bool

    var body: some View {
        ZStack {
            AuraColorSystem.charcoalCanvas.ignoresSafeArea()

            List {
                Section("Phone / Web Browser") {
                    Button {
                        showPhoneQRSetup = true
                    } label: {
                        Label("Open QR Backup & Restore Server", systemImage: "qrcode.viewfinder")
                    }
                }

                Section {
                    TextField(
                        "https://.../auratv-backup.json",
                        text: Binding(
                            get: { viewModel.backupRestoreURLInput },
                            set: { viewModel.backupRestoreURLInput = $0 }
                        )
                    )
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .onSubmit {
                        Task {
                            await viewModel.restoreBackupFromURL(viewModel.backupRestoreURLInput, context: modelContext)
                        }
                    }

                    Button(viewModel.isRestoringBackup ? "Restoring..." : "Restore from Backup URL") {
                        Task {
                            await viewModel.restoreBackupFromURL(viewModel.backupRestoreURLInput, context: modelContext)
                        }
                    }
                    .disabled(viewModel.isRestoringBackup)

                    if viewModel.isRestoringBackup {
                        HStack(spacing: 12) {
                            ProgressView().tint(.white)
                            Text("Downloading and validating backup...")
                                .foregroundStyle(.secondary)
                        }
                    } else if let err = viewModel.backupRestoreErrorMessage, !err.isEmpty {
                        Label(err, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(AppPalette.errorInk)
                    } else if let ok = viewModel.backupRestoreStatusMessage, !ok.isEmpty {
                        Label(ok, systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.white)
                    }
                } header: {
                    Text("Restore from Backup URL (.json)")
                } footer: {
                    Text("Export or restore settings, addons, Home layout, watch history, and artwork without iCloud.")
                }
            }
            .listStyle(.grouped)
            .auraSettingsScrollMargins()
        }
        .auraSettingsNavigationHeader("Backup & Restore")
    }
}

private extension View {
    func auraSettingsScrollMargins() -> some View {
        self
            .contentMargins(.horizontal, 240, for: .scrollContent)
            .contentMargins(.top, 32, for: .scrollContent)
    }

    func auraSettingsNavigationHeader(_ title: String) -> some View {
        self
            .navigationTitle(title)
            .toolbarTitleDisplayMode(.inline)
    }
}
