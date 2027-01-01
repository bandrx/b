import SwiftUI
import SwiftData
import UIKit

// MARK: - Search View (Deep Charcoal #080A0E Canvas + Sleek Charcoal Search Field + 1-Row Keyboard + 6-Column Portrait Grid)

struct SearchView: View {
    let viewModel: SearchViewModel
    var onOpenSidebar: (() -> Void)? = nil

    @Environment(\.modelContext) private var modelContext
    @Query private var settingsList: [AppSettings]
    @Query private var watchlistItems: [WatchlistItem]
    @Query private var watchHistoryItems: [WatchHistory]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var navMemory = AuraNavigationMemory.shared
    @State private var selectedDetailResult: TMDBSearchResult?
    @State private var lastSelectedResultKey: String?
    @State private var lastFocusedKeyId: String = "a"
    @State private var isQueryFieldFocused: Bool = false
    @State private var keyboardMode: SearchKeyboardMode = .latin
    @FocusState private var focusedItem: SearchFocusTarget?

    private var rootCanvasColor: Color {
        settingsList.first?.backgroundStyle == AuraBackgroundStyle.oledBlack.rawValue
            ? Color.black
            : AuraColorSystem.charcoalCanvas
    }

    private enum SearchKeyboardMode: Equatable {
        case latin
        case arabic
        case numbers
    }

    enum SearchFocusTarget: Hashable {
        case backPill
        case queryField
        case key(String)
        case clear
        case retry
        case recent(String)
        case result(String)
    }

    init(viewModel: SearchViewModel, onOpenSidebar: (() -> Void)? = nil) {
        self.viewModel = viewModel
        self.onOpenSidebar = onOpenSidebar
    }

    @MainActor
    init() {
        self.viewModel = SearchViewModel()
        self.onOpenSidebar = nil
    }

    private var trimmedQuery: String {
        viewModel.query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var hasAnyResults: Bool {
        !viewModel.searchResults.isEmpty || !viewModel.addonSearchResults.isEmpty
    }

    private var keyboardCharacters: [String] {
        switch keyboardMode {
        case .latin:
            return ["a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k", "l", "m",
                    "n", "o", "p", "q", "r", "s", "t", "u", "v", "w", "x", "y", "z"]
        case .arabic:
            return ["ا", "أ", "إ", "آ", "ب", "ت", "ث", "ج", "ح", "خ", "د", "ذ", "ر", "ز", "س", "ش",
                    "ص", "ض", "ط", "ظ", "ع", "غ", "ف", "ق", "ك", "ل", "م", "ن", "ه", "ة", "و", "ؤ", "ي", "ى", "ئ", "ء"]
        case .numbers:
            return ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", ":", "&", "'", ".", "+", "/", "?", "!"]
        }
    }

    private var resultsContextLabel: String? {
        if let banner = viewModel.matchedContextBanner, !banner.isEmpty {
            let clean = banner
                .replacingOccurrences(of: " · Franchise", with: "")
                .replacingOccurrences(of: " · Network", with: "")
                .replacingOccurrences(of: " · Studio", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return clean.isEmpty ? banner : clean
        }
        return trimmedQuery.isEmpty ? nil : trimmedQuery
    }

    private var isFocusInKeyboardOrTop: Bool {
        switch focusedItem {
        case .queryField, .key, .backPill, .none:
            return true
        case .result, .clear, .retry, .recent:
            return false
        }
    }

    var body: some View {
        let horizontalInset = AuraDesignMetrics.screenHorizontalInset
        let gridSpacing: CGFloat = 34
        let posterSize = AuraDesignMetrics.posterCardSize // 260 x 390 (6 across 1920pt)
        let gridColumns = Array(
            repeating: GridItem(.fixed(posterSize.width), spacing: gridSpacing),
            count: AuraDesignMetrics.catalogPosterColumns
        )

        ZStack(alignment: .topLeading) {
            rootCanvasColor.ignoresSafeArea()

            VStack(alignment: .leading, spacing: 0) {
                // Top-left '< Q Search' back pill synced with tvOS Menu
                HStack {
                    AuraNavigationBackPill(
                        title: "Search",
                        systemImage: "magnifyingglass",
                        accessibilityId: "search-back-pill"
                    ) {
                        handleBackAction()
                    }
                    .focused($focusedItem, equals: .backPill)

                    Spacer()
                }
                .padding(.horizontal, horizontalInset)
                .padding(.top, 38)

                // Floating magnifying glass + query text directly on charcoal canvas (zero box/border)
                floatingQueryHeader
                    .padding(.horizontal, horizontalInset)
                    .padding(.top, 34)

                // Single-row horizontal keyboard + subtle bottom divider
                keyboardBar
                    .padding(.horizontal, horizontalInset)
                    .padding(.top, 26)
                    .focusSection()
                    .onMoveCommand { direction in
                        if direction == .left {
                            onOpenSidebar?()
                        }
                    }

                Rectangle()
                    .fill(AuraColorSystem.charcoalDivider)
                    .frame(height: 1)
                    .padding(.horizontal, horizontalInset)
                    .padding(.top, 20)

                // Results / Guidance / Loading / Empty / Failure content
                Group {
                    if trimmedQuery.isEmpty {
                        idleGuidanceContent(horizontalInset: horizontalInset)
                    } else if (viewModel.isSearching || viewModel.isDebouncePending) && !hasAnyResults {
                        loadingStateView
                    } else if let errorMessage = viewModel.error, !hasAnyResults {
                        failureStateView(message: errorMessage)
                    } else if viewModel.hasCompletedSearch && !hasAnyResults {
                        noResultsStateView
                    } else {
                        resultsContent(
                            gridColumns: gridColumns,
                            horizontalInset: horizontalInset,
                            posterSize: posterSize
                        )
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .ignoresSafeArea()
        .defaultFocus($focusedItem, .queryField)
        .onExitCommand {
            handleMenuExit()
        }
        .navigationDestination(item: $selectedDetailResult) { result in
            detailDestination(for: result)
        }
        .onChange(of: selectedDetailResult) { oldValue, newValue in
            if oldValue != nil && newValue == nil, let restoreKey = lastSelectedResultKey {
                Task { @MainActor in
                    await Task.yield()
                    focusedItem = .result(restoreKey)
                }
            }
        }
        .onChange(of: focusedItem) { _, target in
            switch target {
            case .key(let keyId):
                lastFocusedKeyId = keyId
            case .result(let key):
                lastSelectedResultKey = key
                AuraNavigationMemory.shared.recordFocus(tab: "Search", itemId: "search_\(key)")
                if let match = viewModel.searchResults.first(where: { $0.uniqueKey == key }) {
                    AppThemeCoordinator.shared.updateFocusedArtwork(
                        posterPath: match.posterPath,
                        backdropPath: match.backdropPath ?? match.posterPath
                    )
                }
            default:
                break
            }
        }
        .onAppear {
            viewModel.resumePendingSearchIfNeeded()
            restoreSearchFocusIfAppropriate()
        }
        .onChange(of: navMemory.restoreTick(for: "Search")) { _, _ in
            restoreSearchFocusIfAppropriate()
        }
        .onDisappear {
            viewModel.stopPrefetching()
        }
    }

    // MARK: - Frameless Floating Native UITextField Query Header (iPhone Continuity Keyboard & Dictation, ZERO Box/Border)

    private var floatingQueryHeader: some View {
        let isFieldFocused = isQueryFieldFocused || (focusedItem == .queryField)

        return HStack(spacing: 18) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 32, weight: isFieldFocused ? .semibold : .medium))
                .foregroundStyle(isFieldFocused ? Color.white : Color.white.opacity(0.46))
                .accessibilityHidden(true)

            AuraCharcoalSearchTextField(
                text: Binding(
                    get: { viewModel.query },
                    set: { viewModel.query = $0 }
                ),
                placeholder: "Titles, networks, studios, franchises",
                accessibilityId: "search-query-display",
                onFocusChanged: { focused in
                    isQueryFieldFocused = focused
                    if focused && focusedItem != .queryField {
                        focusedItem = .queryField
                    }
                }
            )
            .focusEffectDisabled()
            .focused($focusedItem, equals: .queryField)
        }
        .frame(maxWidth: 880, minHeight: 58, maxHeight: 58, alignment: .leading)
        .animation(reduceMotion ? nil : AuraMotion.snappyFocusSpring, value: isFieldFocused)
        .focusSection()
        .onMoveCommand { direction in
            if direction == .left {
                onOpenSidebar?()
            }
        }
    }

    // MARK: - Single-Row Horizontal Keyboard (Guaranteed Zero Right-Edge Overflow in 1760pt for EN, AR & 123)

    private var keyboardBar: some View {
        GeometryReader { geo in
            let availableWidth = max(geo.size.width, 800)
            let outerSpacing: CGFloat = 10
            let globeWidth: CGFloat = 44
            let modePillWidth: CGFloat = 58
            let spacePillWidth: CGFloat = 82
            let deleteWidth: CGFloat = 44
            let fixedChromeWidth = globeWidth + modePillWidth + spacePillWidth + deleteWidth + (outerSpacing * 4)
            let charCount = CGFloat(max(keyboardCharacters.count, 1))
            let charSpacing: CGFloat = keyboardMode == .arabic ? 2 : 4
            let totalCharSpacing = charSpacing * max(charCount - 1, 0)
            let remainingForChars = max(availableWidth - fixedChromeWidth - totalCharSpacing, 320)
            let keyWidth = min(46, max(28, floor(remainingForChars / charCount)))

            HStack(spacing: outerSpacing) {
                // Globe language switcher
                SearchKeyboardSymbolKey(
                    systemImage: "globe",
                    width: globeWidth,
                    accessibilityLabel: "Switch Keyboard Language",
                    accessibilityId: "search-key-globe"
                ) {
                    keyboardMode = (keyboardMode == .arabic) ? .latin : .arabic
                }
                .focused($focusedItem, equals: .key("globe"))

                // Compact light-gray '123' pill
                SearchKeyboardPillKey(
                    title: keyboardMode == .numbers ? "abc" : "123",
                    width: modePillWidth,
                    accessibilityLabel: keyboardMode == .numbers ? "Letters" : "Numbers and Symbols",
                    accessibilityId: "search-key-123"
                ) {
                    keyboardMode = (keyboardMode == .numbers) ? .latin : .numbers
                }
                .focused($focusedItem, equals: .key("123"))

                // Compact light-gray 'SPACE' pill
                SearchKeyboardPillKey(
                    title: "SPACE",
                    width: spacePillWidth,
                    accessibilityLabel: "Space",
                    accessibilityId: "search-key-space"
                ) {
                    if !viewModel.query.isEmpty && !viewModel.query.hasSuffix(" ") {
                        viewModel.query.append(" ")
                    }
                }
                .focused($focusedItem, equals: .key("space"))

                // Single-row character keys (a-z / numbers / Arabic) fitted strictly inside remaining width
                HStack(spacing: charSpacing) {
                    ForEach(keyboardCharacters, id: \.self) { char in
                        SearchKeyboardLetterKey(
                            character: char,
                            width: keyWidth,
                            fontSize: keyboardMode == .arabic ? 26 : 28
                        ) {
                            viewModel.query.append(char)
                        }
                        .focused($focusedItem, equals: .key(char))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .center)

                // Far-right Delete key
                SearchKeyboardSymbolKey(
                    systemImage: "delete.left.fill",
                    width: deleteWidth,
                    accessibilityLabel: "Delete",
                    accessibilityId: "search-key-delete"
                ) {
                    if !viewModel.query.isEmpty {
                        viewModel.query.removeLast()
                    }
                }
                .focused($focusedItem, equals: .key("delete"))
            }
            .frame(width: availableWidth, height: 76, alignment: .center)
        }
        .frame(height: 76)
    }

    // MARK: - Idle Guidance & Recent Searches

    @ViewBuilder
    private func idleGuidanceContent(horizontalInset: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 40) {
            Spacer(minLength: 28)

            HStack(alignment: .top, spacing: 22) {
                Image(systemName: "plus.magnifyingglass")
                    .font(.title3.weight(.medium))
                    .foregroundStyle(AuraColorSystem.metadataGray)
                    .padding(.top, 2)

                VStack(alignment: .leading, spacing: 10) {
                    Text("Find something to watch")
                        .font(.callout.weight(.bold))
                        .foregroundStyle(.white)

                    Text("Type a title, network (HBO, CBS), studio (Pixar, A24), or franchise (MCU, LOTR, 007).\nSelect any poster to view details and available streams.")
                        .font(.caption2)
                        .foregroundStyle(AuraColorSystem.metadataGray)
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: 920, alignment: .leading)
            .padding(.horizontal, horizontalInset)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("search-guidance-empty")

            if !viewModel.recentSearches.isEmpty {
                recentSearchesBar(horizontalInset: horizontalInset)
                    .focusSection()
            }

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func recentSearchesBar(horizontalInset: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Recent Searches")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white.opacity(0.88))

                Spacer()

                SearchCharcoalActionButton(
                    title: "Clear",
                    systemImage: "trash",
                    accessibilityId: "search-clear-recent"
                ) {
                    viewModel.clearRecentSearches()
                }
            }
            .padding(.horizontal, horizontalInset)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(viewModel.recentSearches, id: \.self) { term in
                        SearchCharcoalActionButton(
                            title: term,
                            systemImage: "clock.arrow.circlepath"
                        ) {
                            viewModel.selectRecentSearch(term)
                        }
                        .focused($focusedItem, equals: .recent(term))
                    }
                }
                .padding(.horizontal, horizontalInset)
                .padding(.vertical, 12)
            }
            .scrollClipDisabled()
        }
    }

    // MARK: - Loading, Empty & Failure States (Cohesive Dark Charcoal)

    private var loadingStateView: some View {
        VStack(spacing: 18) {
            Spacer()
            ProgressView()
                .scaleEffect(1.3)
                .tint(.white)
            Text("Searching…")
                .font(.caption2.weight(.medium))
                .foregroundStyle(AuraColorSystem.metadataGray)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("search-loading-state")
    }

    private func failureStateView(message: String) -> some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "exclamationmark.triangle")
                .font(.title2.weight(.medium))
                .foregroundStyle(AuraColorSystem.metadataGray)

            Text("Search Unavailable")
                .font(.callout.weight(.bold))
                .foregroundStyle(.white)

            Text(message)
                .font(.caption2)
                .foregroundStyle(AuraColorSystem.metadataGray)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 720)

            HStack(spacing: 18) {
                SearchCharcoalActionButton(
                    title: "Try Again",
                    systemImage: AuraSymbols.rewatch,
                    accessibilityId: "search-retry-button"
                ) {
                    viewModel.retrySearch()
                }
                .focused($focusedItem, equals: .retry)

                SearchCharcoalActionButton(
                    title: "Clear Search",
                    systemImage: AuraSymbols.dismiss,
                    accessibilityId: "search-clear-button"
                ) {
                    viewModel.clearSearch()
                    focusedItem = .key(lastFocusedKeyId)
                }
                .focused($focusedItem, equals: .clear)
            }
            .padding(.top, 8)
            .focusSection()

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("search-error-state")
    }

    private var noResultsStateView: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "magnifyingglass")
                .font(.title2.weight(.medium))
                .foregroundStyle(AuraColorSystem.metadataGray)

            Text("No Results for \"\(trimmedQuery)\"")
                .font(.callout.weight(.bold))
                .foregroundStyle(.white)

            Text("Try a different title, network, studio, or franchise.")
                .font(.caption2)
                .foregroundStyle(AuraColorSystem.metadataGray)

            SearchCharcoalActionButton(
                title: "Clear Search",
                systemImage: AuraSymbols.dismiss,
                accessibilityId: "search-clear-button"
            ) {
                viewModel.clearSearch()
                focusedItem = .key(lastFocusedKeyId)
            }
            .focused($focusedItem, equals: .clear)
            .padding(.top, 8)
            .focusSection()

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("search-empty-state")
    }

    // MARK: - Results Header + 6-Column Portrait Poster Grid

    @ViewBuilder
    private func resultsContent(
        gridColumns: [GridItem],
        horizontalInset: CGFloat,
        posterSize: CGSize
    ) -> some View {
        let allResults = viewModel.searchResults
        let totalResultCount = allResults.count + viewModel.addonSearchResults.count
        let hasCollectionBadges = allResults.contains(where: { !($0.collectionName?.isEmpty ?? true) })
        let metadataHeight: CGFloat = hasCollectionBadges ? 96 : 64

        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 26) {
                // Results header: Bold white 'Results', monospacedDigit count (TMDB + installed addons), muted '·', query/franchise context
                HStack(alignment: .center, spacing: 12) {
                    Text("Results")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)

                    Text("\(totalResultCount)")
                        .font(.caption.weight(.medium).monospacedDigit())
                        .foregroundStyle(Color.white.opacity(0.54))

                    if let context = resultsContextLabel {
                        Text("·")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Color.white.opacity(0.42))

                        Text(context)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Color.white.opacity(0.68))
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .accessibilityIdentifier("search-context-banner")
                    }

                    if viewModel.isSearching {
                        ProgressView()
                            .controlSize(.small)
                            .tint(.white)
                            .padding(.leading, 6)
                    }

                    Spacer()

                    SearchCharcoalActionButton(
                        title: "Clear",
                        systemImage: AuraSymbols.dismiss,
                        accessibilityId: "search-clear-button"
                    ) {
                        viewModel.clearSearch()
                        focusedItem = .key(lastFocusedKeyId)
                    }
                    .focused($focusedItem, equals: .clear)
                }
                .padding(.horizontal, horizontalInset)
                .padding(.top, 26)

                if !allResults.isEmpty {
                    LazyVGrid(columns: gridColumns, spacing: 38) {
                        ForEach(allResults, id: \.uniqueKey) { result in
                            let isResultFocused = focusedItem == .result(result.uniqueKey)
                            SearchPosterResultCard(
                                result: result,
                                posterSize: posterSize,
                                metadataHeight: metadataHeight,
                                isExplicitlyFocused: isResultFocused,
                                isInWatchlist: isSearchResultInWatchlist(result),
                                isWatched: isSearchResultWatched(result),
                                onPlayPause: {
                                    AuraNavigationMemory.shared.pendingDirectPlayback = AuraDirectPlaybackRequest(
                                        tmdbId: result.id,
                                        mediaType: result.isMovie ? "movie" : "series",
                                        title: result.displayTitle,
                                        overview: result.overview ?? "",
                                        posterPath: result.posterPath,
                                        backdropPath: result.backdropPath
                                    )
                                },
                                onToggleWatchlist: {
                                    toggleSearchResultWatchlist(result)
                                },
                                onToggleWatched: {
                                    toggleSearchResultWatched(result)
                                }
                            ) {
                                viewModel.recordSelection(viewModel.query)
                                lastSelectedResultKey = result.uniqueKey
                                AuraNavigationMemory.shared.recordFocus(tab: "Search", itemId: "search_\(result.uniqueKey)")
                                selectedDetailResult = result
                            }
                            .focused($focusedItem, equals: .result(result.uniqueKey))
                            .zIndex(isResultFocused ? 10 : 0)
                            .id(result.uniqueKey)
                        }
                    }
                    .padding(.horizontal, horizontalInset)
                    .padding(.top, 8)
                    .padding(.bottom, 56)
                    .focusSection()
                }

                if !viewModel.addonSearchResults.isEmpty {
                    AddonCatalogShelfView(
                        catalog: LoadedAddonCatalog(
                            addonName: "Addon Catalogs",
                            addonURL: "search",
                            catalogId: "search",
                            catalogName: "From Installed Addons",
                            mediaType: "mixed",
                            items: viewModel.addonSearchResults
                        ),
                        memoryTabKey: "Search"
                    )
                }
            }
            .padding(.bottom, 64)
        }
        .scrollClipDisabled()
    }

    // MARK: - Focus & Menu Handling

    private func handleBackAction() {
        if !isFocusInKeyboardOrTop {
            focusedItem = .key(lastFocusedKeyId)
        } else {
            onOpenSidebar?()
        }
    }

    private func isSearchResultInWatchlist(_ result: TMDBSearchResult) -> Bool {
        let type = result.isMovie ? "movie" : "series"
        return watchlistItems.contains { $0.tmdbId == result.id && $0.mediaType == type }
    }

    private func isSearchResultWatched(_ result: TMDBSearchResult) -> Bool {
        let type = result.isMovie ? "movie" : "series"
        return watchHistoryItems.contains { $0.tmdbId == result.id && $0.mediaType == type && $0.isCompleted }
    }

    private func toggleSearchResultWatchlist(_ result: TMDBSearchResult) {
        let targetId = result.id
        let targetType = result.isMovie ? "movie" : "series"
        let descriptor = FetchDescriptor<WatchlistItem>(
            predicate: #Predicate<WatchlistItem> { item in
                item.tmdbId == targetId && item.mediaType == targetType
            }
        )
        if let existing = try? modelContext.fetch(descriptor), !existing.isEmpty {
            for row in existing { modelContext.delete(row) }
        } else {
            modelContext.insert(WatchlistItem(
                tmdbId: targetId,
                mediaType: targetType,
                title: result.displayTitle,
                posterPath: result.posterPath,
                backdropPath: result.backdropPath
            ))
        }
        try? modelContext.save()
        NotificationCenter.default.post(name: .auraLibraryStateDidChange, object: nil)
    }

    private func toggleSearchResultWatched(_ result: TMDBSearchResult) {
        let targetId = result.id
        let targetType = result.isMovie ? "movie" : "series"
        let descriptor = FetchDescriptor<WatchHistory>(
            predicate: #Predicate<WatchHistory> { item in
                item.tmdbId == targetId && item.mediaType == targetType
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
                tmdbId: targetId,
                mediaType: targetType,
                title: result.displayTitle,
                posterPath: result.posterPath,
                backdropPath: result.backdropPath,
                currentTime: 0,
                totalDuration: 0,
                isCompleted: true
            ))
        }
        try? modelContext.save()
        NotificationCenter.default.post(name: .auraLibraryStateDidChange, object: nil)
    }

    private func handleMenuExit() {
        if !isFocusInKeyboardOrTop {
            focusedItem = .key(lastFocusedKeyId)
        } else {
            onOpenSidebar?()
        }
    }

    private func restoreSearchFocusIfAppropriate() {
        if let saved = AuraNavigationMemory.shared.lastFocusedId(for: "Search"),
           saved.hasPrefix("search_") {
            let key = String(saved.dropFirst("search_".count))
            if viewModel.searchResults.contains(where: { $0.uniqueKey == key }) {
                Task { @MainActor in
                    await Task.yield()
                    focusedItem = .result(key)
                }
                return
            }
        }
        if focusedItem == nil {
            focusedItem = .queryField
        }
    }

    @ViewBuilder
    private func detailDestination(for result: TMDBSearchResult) -> some View {
        let year = result.displayDate.count >= 4 ? String(result.displayDate.prefix(4)) : nil
        if result.isMovie {
            MovieDetailView(
                tmdbId: result.id,
                initialTitle: result.displayTitle,
                initialOverview: result.overview,
                initialPosterPath: result.posterPath,
                initialBackdropPath: result.backdropPath,
                initialYear: year,
                initialVoteAverage: result.voteAverage
            )
        } else {
            SeriesDetailView(
                tmdbId: result.id,
                initialTitle: result.displayTitle,
                initialOverview: result.overview,
                initialPosterPath: result.posterPath,
                initialBackdropPath: result.backdropPath,
                initialYear: year,
                initialVoteAverage: result.voteAverage
            )
        }
    }
}

// MARK: - Native Charcoal UITextField (Preserves iPhone Continuity Keyboard & Siri Dictation without White Bar)

private struct AuraCharcoalSearchTextField: UIViewRepresentable {
    @Binding var text: String
    let placeholder: String
    let accessibilityId: String
    var onFocusChanged: (@MainActor (Bool) -> Void)? = nil

    @MainActor
    final class CharcoalUITextField: UITextField {
        var onFocusChange: (@MainActor (Bool) -> Void)?

        private static let transparentBackgroundImage: UIImage = {
            let renderer = UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2))
            return renderer.image { _ in }
        }()

        override init(frame: CGRect) {
            super.init(frame: frame)
            borderStyle = .none
            background = Self.transparentBackgroundImage
            disabledBackground = Self.transparentBackgroundImage
            backgroundColor = .clear
            layer.cornerRadius = 0
            layer.borderWidth = 0
            layer.borderColor = nil
            layer.backgroundColor = nil
            overrideUserInterfaceStyle = .dark
            textColor = UIColor.white.withAlphaComponent(0.95)
            tintColor = .white
            returnKeyType = .search
            autocorrectionType = .no
            autocapitalizationType = .none
            spellCheckingType = .no
            enablesReturnKeyAutomatically = false
            font = UIFont.systemFont(ofSize: 28, weight: .semibold)
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func textRect(forBounds bounds: CGRect) -> CGRect {
            bounds
        }

        override func editingRect(forBounds bounds: CGRect) -> CGRect {
            bounds
        }

        override func placeholderRect(forBounds bounds: CGRect) -> CGRect {
            bounds
        }

        override func becomeFirstResponder() -> Bool {
            let result = super.becomeFirstResponder()
            stripSystemFocusPlatter()
            return result
        }

        override func resignFirstResponder() -> Bool {
            let result = super.resignFirstResponder()
            stripSystemFocusPlatter()
            return result
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            stripSystemFocusPlatter()
        }

        /// Strips UIKit tvOS's bright-white background/visual-effect chrome inside `UITextField`
        /// in all states (idle, focused, and active editing) without ever hiding the text editor /
        /// label hierarchy so text floats cleanly on `#08080A` and Continuity Keyboard stays intact.
        private func stripSystemFocusPlatter() {
            borderStyle = .none
            backgroundColor = .clear
            layer.backgroundColor = nil
            layer.borderWidth = 0
            layer.borderColor = nil
            layer.shadowOpacity = 0
            stripWhiteChrome(in: self)
        }

        private func stripWhiteChrome(in view: UIView) {
            for subview in view.subviews {
                let typeName = String(describing: type(of: subview))
                if typeName.contains("FieldEditor") || typeName.contains("Canvas") || subview is UILabel {
                    continue
                }
                if subview is UIVisualEffectView {
                    subview.backgroundColor = .clear
                    subview.layer.backgroundColor = nil
                    subview.layer.borderWidth = 0
                    subview.alpha = 0
                    continue
                }
                if (typeName.contains("Background") || typeName.contains("Backdrop") || subview is UIImageView) && subview.subviews.isEmpty {
                    subview.backgroundColor = .clear
                    subview.layer.backgroundColor = nil
                    subview.layer.borderWidth = 0
                    subview.alpha = 0
                    continue
                }
                if typeName.contains("Floating") || typeName.contains("Background") {
                    subview.backgroundColor = .clear
                    subview.layer.backgroundColor = nil
                    subview.layer.borderWidth = 0
                    subview.layer.shadowOpacity = 0
                    stripWhiteChrome(in: subview)
                }
            }
        }

        override func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {
            super.didUpdateFocus(in: context, with: coordinator)
            let focused = (context.nextFocusedView === self)
            stripSystemFocusPlatter()
            coordinator.addCoordinatedAnimations {
                self.stripSystemFocusPlatter()
                self.textColor = UIColor.white.withAlphaComponent(focused ? 1.0 : 0.90)
            }
            onFocusChange?(focused)
        }
    }

    @MainActor
    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: AuraCharcoalSearchTextField
        var isUpdatingFromSwiftUI: Bool = false

        init(parent: AuraCharcoalSearchTextField) {
            self.parent = parent
        }

        @objc func handleEditingChanged(_ sender: UITextField) {
            guard !isUpdatingFromSwiftUI else { return }
            let latest = sender.text ?? ""
            if parent.text != latest {
                parent.text = latest
            }
        }

        func textFieldDidEndEditing(_ textField: UITextField) {
            let latest = textField.text ?? ""
            if parent.text != latest {
                parent.text = latest
            }
        }

        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            let latest = textField.text ?? ""
            if parent.text != latest {
                parent.text = latest
            }
            return true
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> CharcoalUITextField {
        let tf = CharcoalUITextField(frame: .zero)
        tf.delegate = context.coordinator
        tf.addTarget(context.coordinator, action: #selector(Coordinator.handleEditingChanged(_:)), for: .editingChanged)
        tf.attributedPlaceholder = NSAttributedString(
            string: placeholder,
            attributes: [
                .foregroundColor: UIColor.white.withAlphaComponent(0.48),
                .font: UIFont.systemFont(ofSize: 26, weight: .medium)
            ]
        )
        tf.accessibilityIdentifier = accessibilityId
        tf.accessibilityLabel = "Search query"
        tf.onFocusChange = onFocusChanged
        tf.text = text
        return tf
    }

    func updateUIView(_ uiView: CharcoalUITextField, context: Context) {
        context.coordinator.parent = self
        uiView.onFocusChange = onFocusChanged
        if uiView.text != text {
            context.coordinator.isUpdatingFromSwiftUI = true
            uiView.text = text
            context.coordinator.isUpdatingFromSwiftUI = false
        }
        uiView.accessibilityValue = text
    }
}

// MARK: - Leaf Keyboard Keys (Inner Button Focus Reader for Zero-Hitch 60fps Navigation)

private struct SearchKeyboardLetterKey: View {
    let character: String
    var width: CGFloat = 46
    var fontSize: CGFloat = 28
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        AuraFocusableButton(action: action) { isFocused in
            Text(character)
                .font(.system(size: fontSize, weight: isFocused ? .semibold : .regular))
                .foregroundStyle(isFocused ? AuraColorSystem.focusedDarkInk : Color.white.opacity(0.68))
                .frame(width: width, height: 68)
                .background(
                    Capsule(style: .continuous)
                        .fill(isFocused ? Color.white : Color.clear)
                )
                .animation(reduceMotion ? nil : AuraMotion.snappyFocusSpring, value: isFocused)
        }
        .accessibilityLabel(character)
        .accessibilityIdentifier("search-key-\(character)")
    }
}

private struct SearchKeyboardPillKey: View {
    let title: String
    let width: CGFloat
    let accessibilityLabel: String
    let accessibilityId: String
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        AuraFocusableButton(action: action) { isFocused in
            Text(title)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(AuraColorSystem.focusedDarkInk)
                .frame(width: width, height: 38)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(isFocused ? Color.white : AuraColorSystem.charcoalKeyPill)
                )
                .scaleEffect(isFocused && !reduceMotion ? 1.08 : 1.0)
                .animation(reduceMotion ? nil : AuraMotion.snappyFocusSpring, value: isFocused)
        }
        .accessibilityLabel(accessibilityLabel)
        .accessibilityIdentifier(accessibilityId)
    }
}

private struct SearchKeyboardSymbolKey: View {
    let systemImage: String
    var width: CGFloat = 44
    let accessibilityLabel: String
    let accessibilityId: String
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        AuraFocusableButton(action: action) { isFocused in
            Image(systemName: systemImage)
                .font(.system(size: 23, weight: .medium))
                .foregroundStyle(isFocused ? AuraColorSystem.focusedDarkInk : Color.white.opacity(0.66))
                .frame(width: width, height: 50)
                .background(
                    Capsule(style: .continuous)
                        .fill(isFocused ? Color.white : Color.clear)
                )
                .animation(reduceMotion ? nil : AuraMotion.snappyFocusSpring, value: isFocused)
        }
        .accessibilityLabel(accessibilityLabel)
        .accessibilityIdentifier(accessibilityId)
    }
}

private struct SearchCharcoalActionButton: View {
    let title: String
    var systemImage: String? = nil
    var accessibilityId: String? = nil
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        AuraFocusableButton(action: action) { isFocused in
            HStack(spacing: 8) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 18, weight: .semibold))
                }
                Text(title)
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(isFocused ? AuraColorSystem.focusedDarkInk : Color.white.opacity(0.86))
            .padding(.horizontal, 18)
            .frame(height: 44)
            .background(
                Capsule(style: .continuous)
                    .fill(isFocused ? Color.white : AuraColorSystem.charcoalCardSurface)
            )
            .scaleEffect(isFocused && !reduceMotion ? 1.05 : 1.0)
            .shadow(
                color: isFocused ? Color.black.opacity(0.48) : .clear,
                radius: isFocused ? 14 : 0,
                x: 0,
                y: isFocused ? 6 : 0
            )
            .animation(reduceMotion ? nil : AuraMotion.snappyFocusSpring, value: isFocused)
        }
        .accessibilityLabel(title)
        .accessibilityIdentifier(accessibilityId ?? "search-action-\(title.lowercased())")
    }
}

// MARK: - Leaf 6-Column Portrait Poster Result Card (Crisp tvOS Elevation, Rim & Shadow Focus)

private struct SearchPosterResultCard: View {
    let result: TMDBSearchResult
    let posterSize: CGSize
    let metadataHeight: CGFloat
    var isExplicitlyFocused: Bool = false
    var isInWatchlist: Bool = false
    var isWatched: Bool = false
    var onPlayPause: (() -> Void)? = nil
    var onToggleWatchlist: (() -> Void)? = nil
    var onToggleWatched: (() -> Void)? = nil
    let onSelect: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var posterURLs: [URL] {
        AuraArtworkURLBuilder.candidateURLs(
            paths: [result.posterPath, result.backdropPath],
            role: .posterCard
        )
    }

    private var subtitleLine: String {
        let year = result.displayDate.count >= 4 ? String(result.displayDate.prefix(4)) : nil
        let kind = result.isMovie ? "Movie" : "Series"
        if let year, !year.isEmpty {
            return "\(year) · \(kind)"
        }
        return kind
    }

    var body: some View {
        let posterShape = RoundedRectangle(cornerRadius: AuraDesignMetrics.catalogPosterCornerRadius, style: .continuous)

        AuraFocusableButton(action: onSelect) { isButtonFocused in
            let isFocused = isExplicitlyFocused || isButtonFocused

            VStack(alignment: .leading, spacing: 12) {
                // Portrait poster artwork: unmistakable tvOS elevation, crisp rim, and deep multi-layer shadow on focus
                ZStack {
                    if let primaryURL = posterURLs.first {
                        AuraCachedImage(
                            url: primaryURL,
                            role: .posterCard,
                            targetSize: posterSize,
                            keepPreviousWhileLoading: true,
                            crossfadeDuration: reduceMotion ? 0.0 : 0.15,
                            fallbackURLs: Array(posterURLs.dropFirst())
                        ) { image in
                            image
                                .resizable()
                                .scaledToFill()
                                .frame(width: posterSize.width, height: posterSize.height)
                                .clipped()
                        } placeholder: {
                            posterPlaceholder
                        }
                    } else {
                        posterPlaceholder
                    }
                }
                .frame(width: posterSize.width, height: posterSize.height)
                .clipShape(posterShape)
                .overlay(
                    posterShape.strokeBorder(
                        isFocused ? Color.white.opacity(0.45) : Color.clear,
                        lineWidth: isFocused ? 2.5 : 0
                    )
                )
                .scaleEffect(isFocused && !reduceMotion ? 1.055 : 1.0)
                .shadow(
                    color: isFocused ? Color.black.opacity(0.86) : .clear,
                    radius: isFocused ? 32 : 0,
                    x: 0,
                    y: isFocused ? 18 : 0
                )
                .shadow(
                    color: isFocused ? Color.black.opacity(0.48) : .clear,
                    radius: isFocused ? 12 : 0,
                    x: 0,
                    y: isFocused ? 6 : 0
                )
                .animation(reduceMotion ? nil : AuraMotion.snappyFocusSpring, value: isFocused)

                // Fixed-height left-aligned metadata block shifts cleanly clear of the lifted poster on focus
                VStack(alignment: .leading, spacing: 5) {
                    Text(result.displayTitle)
                        .font(.system(size: 21, weight: .bold))
                        .foregroundStyle(isFocused ? .white : Color.white.opacity(0.86))
                        .lineLimit(1)
                        .truncationMode(.tail)

                    Text(subtitleLine)
                        .font(.system(size: 18, weight: .medium).monospacedDigit())
                        .foregroundStyle(isFocused ? Color.white.opacity(0.78) : AuraColorSystem.metadataGray)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    if let collection = result.collectionName, !collection.isEmpty {
                        Text(collection)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.74))
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(AuraColorSystem.charcoalControlPill)
                            )
                            .padding(.top, 2)
                    }

                    Spacer(minLength: 0)
                }
                .frame(width: posterSize.width, height: metadataHeight, alignment: .topLeading)
                .offset(y: isFocused && !reduceMotion ? 11 : 0)
                .animation(reduceMotion ? nil : AuraMotion.snappyFocusSpring, value: isFocused)
            }
            .frame(width: posterSize.width, alignment: .topLeading)
        }
        .onPlayPauseCommand {
            onPlayPause?()
        }
        .contextMenu {
            if let onPlayPause {
                Button {
                    onPlayPause()
                } label: {
                    Label("Play Best Stream", systemImage: "play.fill")
                }
            }
            if let onToggleWatchlist {
                Button {
                    onToggleWatchlist()
                } label: {
                    Label(
                        isInWatchlist ? "Remove from Watchlist" : "Add to Watchlist",
                        systemImage: isInWatchlist ? "bookmark.slash" : "bookmark"
                    )
                }
            }
            if let onToggleWatched {
                Button {
                    onToggleWatched()
                } label: {
                    Label(
                        isWatched ? "Mark as Unwatched" : "Mark as Watched",
                        systemImage: isWatched ? "circle" : "checkmark.circle"
                    )
                }
            }
        }
        .accessibilityIdentifier("card-search-\(result.mediaType ?? "m")-\(result.id)")
        .accessibilityLabel("\(result.displayTitle), \(subtitleLine)")
        .accessibilityHint("Opens details for \(result.displayTitle)")
    }

    private var posterPlaceholder: some View {
        AuraShimmerPlaceholderView(
            cornerRadius: AuraDesignMetrics.catalogPosterCornerRadius,
            iconName: result.isMovie ? "film" : "tv"
        )
        .frame(width: posterSize.width, height: posterSize.height)
    }
}
