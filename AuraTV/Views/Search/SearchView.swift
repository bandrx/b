import SwiftUI

// MARK: - Search View (Unified Dark Charcoal Canvas + 1-Row Keyboard + 6-Column Portrait Poster Grid)

struct SearchView: View {
    let viewModel: SearchViewModel
    var onOpenSidebar: (() -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var navMemory = AuraNavigationMemory.shared
    @State private var selectedDetailResult: TMDBSearchResult?
    @State private var lastSelectedResultKey: String?
    @State private var lastFocusedKeyId: String = "a"
    @State private var keyboardMode: SearchKeyboardMode = .latin
    @FocusState private var focusedItem: SearchFocusTarget?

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
            return ["ا", "ب", "ت", "ث", "ج", "ح", "خ", "د", "ذ", "ر", "ز", "س", "ش",
                    "ص", "ض", "ط", "ظ", "ع", "غ", "ف", "ق", "ك", "ل", "م", "ن", "ه", "و", "ي"]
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
            AuraColorSystem.charcoalCanvas.ignoresSafeArea()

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

    // MARK: - Top Native TextField Query Header (Restores iPhone Continuity Keyboard & Siri Dictation)

    private var floatingQueryHeader: some View {
        let isFieldFocused = focusedItem == .queryField
        return HStack(spacing: 22) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 34, weight: .medium))
                .foregroundStyle(isFieldFocused ? Color.white.opacity(0.88) : Color.white.opacity(0.42))
                .accessibilityHidden(true)

            TextField(
                "",
                text: Binding(
                    get: { viewModel.query },
                    set: { viewModel.query = $0 }
                ),
                prompt: Text("Titles, networks, studios, franchises")
                    .foregroundStyle(Color.white.opacity(0.28))
            )
            .font(.system(size: 38, weight: .bold))
            .foregroundStyle(Color.white.opacity(0.94))
            .submitLabel(.search)
            .autocorrectionDisabled(true)
            .textInputAutocapitalization(.never)
            .focused($focusedItem, equals: .queryField)
            .accessibilityIdentifier("search-query-display")
            .accessibilityLabel("Search query")
            .accessibilityValue(viewModel.query)
        }
        .frame(height: 62, alignment: .leading)
        .focusSection()
        .onMoveCommand { direction in
            if direction == .left {
                onOpenSidebar?()
            }
        }
    }

    // MARK: - Single-Row Horizontal Keyboard (Matches Reference Screenshot)

    private var keyboardBar: some View {
        HStack(spacing: 12) {
            // Globe language switcher
            SearchKeyboardSymbolKey(
                systemImage: "globe",
                accessibilityLabel: "Switch Keyboard Language",
                accessibilityId: "search-key-globe"
            ) {
                keyboardMode = (keyboardMode == .arabic) ? .latin : .arabic
            }
            .focused($focusedItem, equals: .key("globe"))

            // Compact light-gray '123' pill
            SearchKeyboardPillKey(
                title: keyboardMode == .numbers ? "abc" : "123",
                width: 62,
                accessibilityLabel: keyboardMode == .numbers ? "Letters" : "Numbers and Symbols",
                accessibilityId: "search-key-123"
            ) {
                keyboardMode = (keyboardMode == .numbers) ? .latin : .numbers
            }
            .focused($focusedItem, equals: .key("123"))

            // Compact light-gray 'SPACE' pill
            SearchKeyboardPillKey(
                title: "SPACE",
                width: 86,
                accessibilityLabel: "Space",
                accessibilityId: "search-key-space"
            ) {
                if !viewModel.query.isEmpty && !viewModel.query.hasSuffix(" ") {
                    viewModel.query.append(" ")
                }
            }
            .focused($focusedItem, equals: .key("space"))

            // Single-row character keys (a-z / numbers / Arabic)
            HStack(spacing: 4) {
                ForEach(keyboardCharacters, id: \.self) { char in
                    SearchKeyboardLetterKey(character: char) {
                        viewModel.query.append(char)
                    }
                    .focused($focusedItem, equals: .key(char))
                }
            }
            .frame(maxWidth: .infinity)

            // Far-right Delete key
            SearchKeyboardSymbolKey(
                systemImage: "delete.left.fill",
                accessibilityLabel: "Delete",
                accessibilityId: "search-key-delete"
            ) {
                if !viewModel.query.isEmpty {
                    viewModel.query.removeLast()
                }
            }
            .focused($focusedItem, equals: .key("delete"))
        }
        .frame(height: 76, alignment: .center)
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
        let hasCollectionBadges = allResults.contains(where: { !($0.collectionName?.isEmpty ?? true) })
        let metadataHeight: CGFloat = hasCollectionBadges ? 96 : 64

        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 26) {
                // Results header: Bold white 'Results', monospacedDigit count, muted '·', query/franchise context
                HStack(alignment: .center, spacing: 12) {
                    Text("Results")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)

                    Text("\(allResults.count)")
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
                            SearchPosterResultCard(
                                result: result,
                                posterSize: posterSize,
                                metadataHeight: metadataHeight
                            ) {
                                viewModel.recordSelection(viewModel.query)
                                lastSelectedResultKey = result.uniqueKey
                                AuraNavigationMemory.shared.recordFocus(tab: "Search", itemId: "search_\(result.uniqueKey)")
                                selectedDetailResult = result
                            }
                            .focused($focusedItem, equals: .result(result.uniqueKey))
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

// MARK: - Leaf Keyboard Keys (Isolated @Environment(\.isFocused) for Zero-Hitch 60fps Navigation)

private struct SearchKeyboardLetterKey: View {
    let character: String
    let action: () -> Void

    @Environment(\.isFocused) private var isFocused
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            Text(character)
                .font(.system(size: 30, weight: isFocused ? .semibold : .regular))
                .foregroundStyle(isFocused ? AuraColorSystem.focusedDarkInk : Color.white.opacity(0.68))
                .frame(width: 48, height: 72)
                .background(
                    Capsule(style: .continuous)
                        .fill(isFocused ? Color.white : Color.clear)
                )
                .animation(reduceMotion ? nil : AuraMotion.snappyFocusSpring, value: isFocused)
        }
        .buttonStyle(AuraTactilePlatterFreeButtonStyle())
        .focusEffectDisabled()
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

    @Environment(\.isFocused) private var isFocused
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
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
        .buttonStyle(AuraTactilePlatterFreeButtonStyle())
        .focusEffectDisabled()
        .accessibilityLabel(accessibilityLabel)
        .accessibilityIdentifier(accessibilityId)
    }
}

private struct SearchKeyboardSymbolKey: View {
    let systemImage: String
    let accessibilityLabel: String
    let accessibilityId: String
    let action: () -> Void

    @Environment(\.isFocused) private var isFocused
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(isFocused ? AuraColorSystem.focusedDarkInk : Color.white.opacity(0.66))
                .frame(width: 48, height: 52)
                .background(
                    Capsule(style: .continuous)
                        .fill(isFocused ? Color.white : Color.clear)
                )
                .animation(reduceMotion ? nil : AuraMotion.snappyFocusSpring, value: isFocused)
        }
        .buttonStyle(AuraTactilePlatterFreeButtonStyle())
        .focusEffectDisabled()
        .accessibilityLabel(accessibilityLabel)
        .accessibilityIdentifier(accessibilityId)
    }
}

private struct SearchCharcoalActionButton: View {
    let title: String
    var systemImage: String? = nil
    var accessibilityId: String? = nil
    let action: () -> Void

    @Environment(\.isFocused) private var isFocused
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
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
        .buttonStyle(AuraTactilePlatterFreeButtonStyle())
        .focusEffectDisabled()
        .accessibilityLabel(title)
        .accessibilityIdentifier(accessibilityId ?? "search-action-\(title.lowercased())")
    }
}

// MARK: - Leaf 6-Column Portrait Poster Result Card (Isolated Focus + Fixed-Height Left Metadata)

private struct SearchPosterResultCard: View {
    let result: TMDBSearchResult
    let posterSize: CGSize
    let metadataHeight: CGFloat
    let onSelect: () -> Void

    @Environment(\.isFocused) private var isFocused
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var posterURLs: [URL] {
        AuraArtworkURLBuilder.candidateURLs(
            paths: [result.posterPath, result.backdropPath],
            role: .catalogCard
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

        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 12) {
                // Portrait poster artwork (zero borders; focused scale + deep black shadow ONLY when focused)
                ZStack {
                    if let primaryURL = posterURLs.first {
                        AuraCachedImage(
                            url: primaryURL,
                            role: .catalogCard,
                            targetSize: posterSize,
                            keepPreviousWhileLoading: true,
                            crossfadeDuration: reduceMotion ? 0.0 : 0.20,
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
                .scaleEffect(isFocused && !reduceMotion ? 1.06 : 1.0)
                .shadow(
                    color: isFocused ? Color.black.opacity(0.76) : .clear,
                    radius: isFocused ? 26 : 0,
                    x: 0,
                    y: isFocused ? 14 : 0
                )
                .shadow(
                    color: isFocused ? Color.black.opacity(0.45) : .clear,
                    radius: isFocused ? 10 : 0,
                    x: 0,
                    y: isFocused ? 5 : 0
                )
                .animation(reduceMotion ? nil : AuraMotion.snappyFocusSpring, value: isFocused)

                // Fixed-height left-aligned metadata block so long titles never shift row alignment
                VStack(alignment: .leading, spacing: 5) {
                    Text(result.displayTitle)
                        .font(.system(size: 21, weight: .bold))
                        .foregroundStyle(isFocused ? .white : Color.white.opacity(0.90))
                        .lineLimit(1)
                        .truncationMode(.tail)

                    Text(subtitleLine)
                        .font(.system(size: 18, weight: .medium).monospacedDigit())
                        .foregroundStyle(isFocused ? Color.white.opacity(0.74) : AuraColorSystem.metadataGray)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    if let collection = result.collectionName, !collection.isEmpty {
                        Text(collection)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.72))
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
            }
            .frame(width: posterSize.width, alignment: .topLeading)
        }
        .buttonStyle(AuraTactilePlatterFreeButtonStyle())
        .focusEffectDisabled()
        .accessibilityIdentifier("card-search-\(result.mediaType ?? "m")-\(result.id)")
        .accessibilityLabel("\(result.displayTitle), \(subtitleLine)")
        .accessibilityHint("Opens details for \(result.displayTitle)")
    }

    private var posterPlaceholder: some View {
        ZStack {
            AuraColorSystem.charcoalCardSurface
            Image(systemName: result.isMovie ? "film" : "tv")
                .font(.title2.weight(.medium))
                .foregroundStyle(Color.white.opacity(0.28))
        }
        .frame(width: posterSize.width, height: posterSize.height)
    }
}
