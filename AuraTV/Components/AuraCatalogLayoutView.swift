import SwiftUI

// MARK: - Shared Catalog Card Model (Movies, Series & Collections)

struct AuraCatalogCardModel: Identifiable, Equatable, Sendable {
    let id: String
    let tmdbId: Int
    let mediaType: String
    let title: String
    let year: String?
    let rating: Double?
    let genre: String?
    let fallbackSubtitle: String
    let posterPath: String?
    let backdropPath: String?
    var logoPath: String? = nil
    var showTitleLogoOverlay: Bool = true
    let accessibilityId: String
    let isWatched: Bool
    let placeholderIcon: String

    var heroImagePath: String? {
        backdropPath ?? posterPath
    }

    var orderedBackdropCandidatePaths: [String] {
        var paths: [String] = []
        if let backdropPath, !backdropPath.isEmpty {
            paths.append(backdropPath)
        }
        if let posterPath, !posterPath.isEmpty, posterPath != backdropPath {
            paths.append(posterPath)
        }
        return paths
    }

    var orderedPosterCandidatePaths: [String] {
        var paths: [String] = []
        if let posterPath, !posterPath.isEmpty {
            paths.append(posterPath)
        }
        if let backdropPath, !backdropPath.isEmpty, backdropPath != posterPath {
            paths.append(backdropPath)
        }
        return paths
    }

    var accessibleSubtitle: String {
        AuraMediaMetadataLineView.accessibleText(
            year: year,
            rating: rating,
            genre: genre,
            fallbackText: fallbackSubtitle,
            placement: .afterYear
        )
    }
}

// MARK: - Shared 16:9 Catalog Card View (Native UIKit 3D Parallax + focusedFrameGuide Captions)

private struct AuraCatalogFocusReporterKey: EnvironmentKey {
    static let defaultValue: (@MainActor (String) -> Void)? = nil
}

private struct AuraCatalogArtworkReporterKey: EnvironmentKey {
    static let defaultValue: (@MainActor (String, AuraArtworkResolvedState) -> Void)? = nil
}

extension EnvironmentValues {
    var auraCatalogFocusReporter: (@MainActor (String) -> Void)? {
        get { self[AuraCatalogFocusReporterKey.self] }
        set { self[AuraCatalogFocusReporterKey.self] = newValue }
    }

    var auraCatalogArtworkReporter: (@MainActor (String, AuraArtworkResolvedState) -> Void)? {
        get { self[AuraCatalogArtworkReporterKey.self] }
        set { self[AuraCatalogArtworkReporterKey.self] = newValue }
    }
}

struct AuraLandscapeMediaCard<Destination: View, ExtraMenu: View>: View {
    let model: AuraCatalogCardModel
    let cardSize: CGSize
    var focusedItem: FocusState<String?>.Binding
    var zoomNamespace: Namespace.ID? = nil
    @ViewBuilder let destination: () -> Destination
    @ViewBuilder let extraMenuContent: () -> ExtraMenu

    @Environment(\.auraZoomNamespace) private var envZoomNamespace
    @Environment(\.auraCatalogFocusReporter) private var catalogFocusReporter
    @Environment(\.auraCatalogArtworkReporter) private var catalogArtworkReporter
    @State private var navigateToDetail: Bool = false
    @State private var ratingsNotifier = MDBListRatingCacheNotifier.shared

    var body: some View {
        let _ = ratingsNotifier.revision
        let resolvedCatalogRating: AuraResolvedRating? = (model.mediaType == "movie")
            ? MDBListService.shared.cachedMovieRating(tmdbId: model.tmdbId, fallbackVoteAverage: model.rating)
            : model.rating.flatMap { $0 > 0 ? AuraResolvedRating(value: $0, scale: .ten) : nil }

        // Movies & Series: concise "Year · ★ Rating" (or single primary genre if rating unavailable).
        // Collections: explicit collection subtitle / item count when no year/rating is set.
        let subtitle: String = {
            if model.mediaType == "collection" {
                return model.fallbackSubtitle
            }
            var parts: [String] = []
            if let year = model.year, !year.isEmpty {
                parts.append(year)
            }
            if let r = resolvedCatalogRating, r.value > 0 {
                parts.append("★ \(r.formattedValue)")
            } else if let genre = model.genre, !genre.isEmpty {
                parts.append(AuraHeroMetadataFormatter.singlePrimaryGenre(from: [genre]) ?? genre)
            }
            return parts.isEmpty ? model.fallbackSubtitle : parts.joined(separator: " · ")
        }()
        let candidateURLs = AuraArtworkURLBuilder.candidateURLs(
            paths: model.orderedBackdropCandidatePaths,
            role: .catalogCard
        )
        let cardItem = AuraParallaxCardItem(
            id: model.id,
            accessibilityId: model.accessibilityId,
            accessibilityLabel: "\(model.title), \(subtitle)",
            accessibilityHint: "Opens \(model.mediaType == "series" ? "series" : "movie") details",
            candidateURLs: candidateURLs,
            role: .catalogCard,
            cropAlignment: .top,
            placeholderIcon: model.placeholderIcon,
            title: model.title,
            subtitle: subtitle,
            logoPath: model.showTitleLogoOverlay ? model.logoPath : nil,
            logoMediaType: (model.showTitleLogoOverlay && (model.mediaType == "movie" || model.mediaType == "series")) ? model.mediaType : nil,
            logoTmdbId: (model.showTitleLogoOverlay && (model.mediaType == "movie" || model.mediaType == "series")) ? model.tmdbId : nil,
            showCaptionOnlyWhenFocused: false,
            overlaySpec: AuraParallaxCardOverlaySpec(
                isWatched: model.isWatched
            )
        )

        AuraUnifiedMediaCardView(
            item: cardItem,
            cardSize: cardSize,
            cornerRadius: AuraDesignMetrics.cardCornerRadius,
            onSelect: { navigateToDetail = true },
            onFocusChanged: { focused in
                if focused {
                    focusedItem.wrappedValue = model.id
                    catalogFocusReporter?(model.id)
                }
            },
            onContextMenuActions: {
                [
                    AuraCardMenuAction(title: "Play Best Stream", systemImage: "play.fill") {
                        AuraNavigationMemory.shared.pendingContextNavigation = AuraContextNavigationTarget(
                            tmdbId: model.tmdbId,
                            mediaType: model.mediaType,
                            autoPlay: true,
                            forcePicker: false,
                            title: model.title,
                            posterPath: model.posterPath,
                            backdropPath: model.backdropPath
                        )
                    },
                    AuraCardMenuAction(title: "Choose Stream Source...", systemImage: "list.bullet.rectangle") {
                        AuraNavigationMemory.shared.pendingContextNavigation = AuraContextNavigationTarget(
                            tmdbId: model.tmdbId,
                            mediaType: model.mediaType,
                            autoPlay: true,
                            forcePicker: true,
                            title: model.title,
                            posterPath: model.posterPath,
                            backdropPath: model.backdropPath
                        )
                    }
                ]
            },
            onResolvedArtworkState: { resolvedState in
                catalogArtworkReporter?(model.id, resolvedState)
            }
        )
        .auraMatchedZoomSource(
            id: AuraZoomTransitionID.catalog(tabKey: model.accessibilityId, mediaType: model.mediaType, tmdbId: model.tmdbId),
            in: zoomNamespace ?? envZoomNamespace
        )
        .navigationDestination(isPresented: $navigateToDetail) {
            destination()
        }
    }
}

// MARK: - Ordered Hero Artwork Fallback Resolver (Strict Same-Item Identity + No-Selection Recovery)

struct AuraCatalogHeroCandidatePlan: Equatable, Sendable {
    let presentationIdentity: String
    let urls: [URL]
    let isNoSelectionRecovery: Bool
}

enum AuraCatalogHeroFallback {
    /// Produces a compact, identity-scoped hero candidate plan for production rendering.
    /// - When `activeItem` is present: returns ONLY `activeItem`'s own ordered artwork paths
    ///   (backdrop -> poster across role sizes, max ~4 URLs). NEVER mixes unrelated catalog items
    ///   or `lastValidHeroURL` into the selected title's candidate list, and NEVER iterates `items`
    ///   in SwiftUI `body`.
    /// - When `activeItem == nil` (no active selection yet): falls back to the first available
    ///   item's backdrop or `lastValidHeroURL` (`isNoSelectionRecovery = true`).
    static func candidatePlan(
        activeItem: AuraCatalogCardModel?,
        items: [AuraCatalogCardModel],
        lastValidHeroURL: URL?,
        preferredSize: String = AuraArtworkRole.catalogBackdrop.preferredTMDBSize,
        fallbackSizes: [String] = AuraArtworkRole.catalogBackdrop.fallbackTMDBSizes,
        imageURLBuilder: (String, String) -> URL? = { TMDBService.shared.imageURL(path: $0, size: $1) }
    ) -> AuraCatalogHeroCandidatePlan {
        func buildURLs(for paths: [String]) -> [URL] {
            var seenPaths: Set<String> = []
            var seenURLs: Set<String> = []
            var urls: [URL] = []
            for path in paths where !path.isEmpty && seenPaths.insert(path).inserted {
                if let url = imageURLBuilder(path, preferredSize), seenURLs.insert(url.absoluteString).inserted {
                    urls.append(url)
                }
                if !path.hasPrefix("http://") && !path.hasPrefix("https://") {
                    for fbSize in fallbackSizes where fbSize != preferredSize {
                        if let fbURL = imageURLBuilder(path, fbSize), seenURLs.insert(fbURL.absoluteString).inserted {
                            urls.append(fbURL)
                        }
                    }
                }
            }
            return urls
        }

        if let activeItem {
            let paths = activeItem.orderedBackdropCandidatePaths
            let identity = "\(activeItem.mediaType.lowercased()):\(activeItem.tmdbId):\(activeItem.heroImagePath ?? "none")"
            return AuraCatalogHeroCandidatePlan(
                presentationIdentity: identity,
                urls: buildURLs(for: paths),
                isNoSelectionRecovery: false
            )
        }

        // No-selection recovery path ONLY when no active catalog item is selected.
        var recoveryURLs: [URL] = []
        if let firstHealthy = items.first(where: { !$0.orderedBackdropCandidatePaths.isEmpty }) {
            recoveryURLs = buildURLs(for: firstHealthy.orderedBackdropCandidatePaths)
        }
        if let lastValidHeroURL, !recoveryURLs.contains(lastValidHeroURL) {
            recoveryURLs.append(lastValidHeroURL)
        }
        return AuraCatalogHeroCandidatePlan(
            presentationIdentity: "catalog:no-selection",
            urls: recoveryURLs,
            isNoSelectionRecovery: true
        )
    }

    /// Legacy recovery candidate helper retained for backward compatibility and no-selection recovery tests.
    static func orderedURLs(
        activeItem: AuraCatalogCardModel?,
        displayedBackdropPath: String?,
        items: [AuraCatalogCardModel],
        lastValidHeroURL: URL?,
        preferredSize: String = "w780",
        fallbackSize: String? = nil,
        imageURLBuilder: (String, String) -> URL?
    ) -> [URL] {
        var paths: [String] = []
        if let displayedBackdropPath, !displayedBackdropPath.isEmpty {
            paths.append(displayedBackdropPath)
        }
        if let activeItem {
            paths.append(contentsOf: activeItem.orderedBackdropCandidatePaths)
        }
        for item in items {
            paths.append(contentsOf: item.orderedBackdropCandidatePaths)
        }

        var seenPaths: Set<String> = []
        var seenURLs: Set<String> = []
        var urls: [URL] = []
        for path in paths where seenPaths.insert(path).inserted {
            if let url = imageURLBuilder(path, preferredSize), seenURLs.insert(url.absoluteString).inserted {
                urls.append(url)
            }
            if let fallbackSize, fallbackSize != preferredSize,
               !path.hasPrefix("http://"), !path.hasPrefix("https://"),
               let fallback = imageURLBuilder(path, fallbackSize),
               seenURLs.insert(fallback.absoluteString).inserted {
                urls.append(fallback)
            }
        }

        if let lastValidHeroURL, !urls.contains(lastValidHeroURL) {
            if urls.isEmpty {
                urls.append(lastValidHeroURL)
            } else {
                urls.insert(lastValidHeroURL, at: min(2, urls.count))
            }
        }
        return urls
    }
}

// MARK: - Unified Catalog Layout View (Image-Only Hero + 4-Column 16:9 Landscape Grid)

struct AuraCatalogLayoutView<
    CardContent: View,
    ListContent: View,
    ExtraContent: View,
    EmptyContent: View
>: View {
    let tabKey: String
    let accessibilityId: String
    let items: [AuraCatalogCardModel]
    let backgroundStyle: String
    var useListMode: Bool = false
    var onAppearPrefetch: ([AuraCatalogCardModel], Int, CGSize) -> Void
    @ViewBuilder let cardBuilder: (AuraCatalogCardModel, Int, CGSize, FocusState<String?>.Binding) -> CardContent
    @ViewBuilder let listBuilder: (FocusState<String?>.Binding) -> ListContent
    @ViewBuilder let extraSectionsBuilder: () -> ExtraContent
    @ViewBuilder let emptyStateBuilder: () -> EmptyContent

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @FocusState private var focusedItemId: String?
    @State private var reportedFocusedItemId: String?
    @Namespace private var catalogFocusNamespace
    @State private var navMemory = AuraNavigationMemory.shared
    @State private var themeCoordinator = AppThemeCoordinator.shared
    @State private var committedHeroItem: AuraCatalogCardModel?
    @State private var lastValidHeroURL: URL?
    @State private var resolvedHeroState: AuraArtworkResolvedState?
    @State private var resolvedCardStatesById: [String: AuraArtworkResolvedState] = [:]
    @State private var heroUpdateTask: Task<Void, Never>?
    @State private var didApplyInitialFocus: Bool = false

    private var artworkHarmony: AuraArtworkColorHarmony {
        let extracted = themeCoordinator.focusedGlowColor
        return AuraArtworkColorHarmony.resolve(
            from: extracted == .clear ? nil : extracted,
            reduceTransparency: reduceTransparency
        )
    }

    private var localizedScrimTint: Color {
        guard !reduceTransparency else { return .black }
        return artworkHarmony.ambientWash
    }

    private static var debugCatalogFocusArgument: String? {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let idx = args.firstIndex(of: "-catalogFocus"), args.indices.contains(idx + 1) {
            return args[idx + 1].lowercased()
        }
        #endif
        return nil
    }

    private var resolvedDefaultFocusId: String? {
        if let remembered = AuraNavigationMemory.shared.lastFocusedId(for: tabKey),
           items.contains(where: { $0.id == remembered }) {
            return remembered
        }
        #if DEBUG
        if Self.debugCatalogFocusArgument == "second", items.indices.contains(1) {
            return items[1].id
        }
        #endif
        return items.first?.id
    }

    private var activeFocusedCatalogItem: AuraCatalogCardModel? {
        if let activeId = reportedFocusedItemId ?? focusedItemId,
           let matched = items.first(where: { $0.id == activeId }) {
            return matched
        }
        #if DEBUG
        if Self.debugCatalogFocusArgument == "second", items.indices.contains(1) {
            return items[1]
        }
        #endif
        return items.first
    }

    private var activeHeroCandidatePlan: AuraCatalogHeroCandidatePlan {
        let targetItem: AuraCatalogCardModel?
        if let committed = committedHeroItem,
           let currentMatch = items.first(where: { $0.id == committed.id }) {
            targetItem = currentMatch
        } else {
            targetItem = activeFocusedCatalogItem
        }
        return AuraCatalogHeroFallback.candidatePlan(
            activeItem: targetItem,
            items: items,
            lastValidHeroURL: lastValidHeroURL,
            preferredSize: AuraArtworkRole.catalogBackdrop.preferredTMDBSize,
            fallbackSizes: AuraArtworkRole.catalogBackdrop.fallbackTMDBSizes,
            imageURLBuilder: { TMDBService.shared.imageURL(path: $0, size: $1) }
        )
    }

    private var activeHeroBackdropURL: URL? {
        activeHeroCandidatePlan.urls.first ?? lastValidHeroURL
    }

    var body: some View {
        GeometryReader { geometry in
            let horizontalInset = AuraDesignMetrics.screenHorizontalInset
            let spacing = AuraDesignMetrics.catalogGridSpacing
            let columnCount = dynamicTypeSize.isAccessibilitySize ? 3 : AuraDesignMetrics.catalogGridColumns
            let totalWidth = geometry.size.width + geometry.safeAreaInsets.leading + geometry.safeAreaInsets.trailing
            let availableWidth = max(totalWidth - (horizontalInset * 2), 320)
            let cardSize = AuraDesignMetrics.catalogGridCardSize(
                forAvailableWidth: availableWidth,
                spacing: spacing,
                columns: columnCount
            )
            let gridColumns = Array(
                repeating: GridItem(.fixed(cardSize.width), spacing: spacing),
                count: columnCount
            )

            let catalogCanvasColor: Color = backgroundStyle == AuraBackgroundStyle.oledBlack.rawValue
                ? Color.black
                : AuraColorSystem.charcoalCanvas

            ZStack(alignment: .topLeading) {
                // Solid #0D1017 charcoal-navy canvas (or OLED Black if selected) — ZERO full-screen backdrop behind grid
                catalogCanvasColor.ignoresSafeArea()

                ScrollViewReader { scrollProxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 36) {
                            // Clean top-left header: Bold white screen title + subtle muted inline item count
                            HStack(alignment: .firstTextBaseline, spacing: 14) {
                                Text(tabKey)
                                    .font(.system(size: 54, weight: .bold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)

                                if !items.isEmpty {
                                    Text("· \(items.count) \(items.count == 1 ? "Item" : "Items")")
                                        .font(.caption.weight(.medium).monospacedDigit())
                                        .foregroundStyle(AuraColorSystem.metadataGray)
                                }
                            }
                            .padding(.horizontal, horizontalInset)
                            .padding(.top, 52)
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier("catalog-header-\(tabKey.lowercased())")

                            if items.isEmpty {
                                emptyStateBuilder()
                                    .padding(.top, 120)
                            } else if useListMode {
                                listBuilder($focusedItemId)
                                    .padding(.horizontal, horizontalInset)
                                    .padding(.bottom, 64)
                            } else {
                                LazyVGrid(
                                    columns: gridColumns,
                                    spacing: AuraDesignMetrics.catalogRowVerticalSpacing
                                ) {
                                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                                        cardBuilder(item, index, cardSize, $focusedItemId)
                                            .id(item.id)
                                            .onAppear {
                                                onAppearPrefetch(items, index, cardSize)
                                            }
                                    }
                                }
                                .accessibilityIdentifier(accessibilityId)
                                .environment(\.auraCatalogFocusReporter) { itemId in
                                    reportedFocusedItemId = itemId
                                    if let matched = items.first(where: { $0.id == itemId }) {
                                        AuraNavigationMemory.shared.recordFocus(tab: tabKey, itemId: itemId, scrollId: itemId)
                                        if let state = resolvedCardStatesById[itemId] {
                                            resolvedHeroState = state
                                        }
                                        scheduleDebouncedHeroUpdate(for: matched)
                                    }
                                }
                                .environment(\.auraCatalogArtworkReporter) { itemId, state in
                                    resolvedCardStatesById[itemId] = state
                                    let activeId = reportedFocusedItemId ?? focusedItemId ?? items.first?.id
                                    if itemId == activeId {
                                        resolvedHeroState = state
                                    }
                                }
                                .padding(.horizontal, horizontalInset)
                                .padding(.bottom, 72)
                            }

                            extraSectionsBuilder()
                        }
                    }
                    .scrollClipDisabled()
                    .onAppear {
                        let movieIds = items.filter { $0.mediaType == "movie" }.map(\.tmdbId)
                        MDBListService.shared.prefetchMovieRatings(tmdbIds: movieIds, limit: 12)
                    }
                    .onChange(of: items.count) { _, _ in
                        let movieIds = items.filter { $0.mediaType == "movie" }.map(\.tmdbId)
                        MDBListService.shared.prefetchMovieRatings(tmdbIds: movieIds, limit: 12)
                    }
                    .onChange(of: navMemory.restoreTick(for: tabKey)) { _, _ in
                        if let scrollTarget = AuraNavigationMemory.shared.lastScrollId(for: tabKey) {
                            scrollProxy.scrollTo(scrollTarget, anchor: .center)
                        }
                        if let focusTarget = AuraNavigationMemory.shared.lastFocusedId(for: tabKey),
                           items.contains(where: { $0.id == focusTarget }) {
                            focusedItemId = focusTarget
                        }
                    }
                }
            }
        }
        .ignoresSafeArea(.container, edges: [.top, .horizontal])
        .focusScope(catalogFocusNamespace)
        .defaultFocus($focusedItemId, resolvedDefaultFocusId)
        .onAppear {
            syncInitialBackdropAndFocusIfNeeded()
        }
        .task(id: items.first?.id) {
            syncInitialBackdropAndFocusIfNeeded()
        }
        .onChange(of: focusedItemId) { _, newId in
            guard let newId, let matched = items.first(where: { $0.id == newId }) else { return }
            AuraNavigationMemory.shared.recordFocus(tab: tabKey, itemId: newId, scrollId: newId)
            if let state = resolvedCardStatesById[newId] {
                resolvedHeroState = state
            }
            scheduleDebouncedHeroUpdate(for: matched)
        }
        .onDisappear {
            heroUpdateTask?.cancel()
            heroUpdateTask = nil
        }
        .overlay(alignment: .topLeading) {
            AuraUITestArtworkProbeView(
                identifier: "hero-artwork-probe-\(tabKey.lowercased())",
                state: resolvedHeroState
            )
        }
    }

    private func syncInitialBackdropAndFocusIfNeeded() {
        #if DEBUG
        if Self.debugCatalogFocusArgument == "second", items.indices.contains(1) {
            let second = items[1]
            committedHeroItem = second
            if let state = resolvedCardStatesById[second.id] {
                resolvedHeroState = state
            }
            if !didApplyInitialFocus {
                didApplyInitialFocus = true
                focusedItemId = second.id
                AuraNavigationMemory.shared.recordFocus(tab: tabKey, itemId: second.id, scrollId: second.id)
            }
            AppThemeCoordinator.shared.updateFocusedArtwork(posterPath: second.posterPath, backdropPath: second.backdropPath)
            return
        }
        #endif

        if committedHeroItem == nil, let initial = activeFocusedCatalogItem {
            committedHeroItem = initial
            if let state = resolvedCardStatesById[initial.id] {
                resolvedHeroState = state
            }
            AppThemeCoordinator.shared.updateFocusedArtwork(posterPath: initial.posterPath, backdropPath: initial.backdropPath)
        }

        if !didApplyInitialFocus, let target = resolvedDefaultFocusId {
            didApplyInitialFocus = true
            if focusedItemId == nil {
                focusedItemId = target
            }
        }
    }

    private func scheduleDebouncedHeroUpdate(for item: AuraCatalogCardModel) {
        heroUpdateTask?.cancel()
        heroUpdateTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled else { return }
            committedHeroItem = item
            AppThemeCoordinator.shared.updateFocusedArtwork(
                posterPath: item.posterPath,
                backdropPath: item.backdropPath
            )
        }
    }
}
