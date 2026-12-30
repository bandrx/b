import SwiftUI

// MARK: - Shared Catalog Card Model (Movies, Series & Collections)

struct AuraCatalogCardModel: Identifiable, Hashable, Equatable, Sendable {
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
                parts.append(r.accessibleScore)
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

// MARK: - Unified Catalog Layout View (True UIKit UICollectionView 4-Column 16:9 Grid — Identical Focus Engine to Home Rows)

struct AuraCatalogFilterOption: Identifiable, Equatable {
    let id: String
    let title: String
    let isSelected: Bool
}

struct AuraCatalogFilterMenuConfig {
    let title: String
    let icon: String
    let options: [AuraCatalogFilterOption]
    let onSelect: (String) -> Void
}

struct AuraCatalogLayoutView<
    ListContent: View,
    ExtraContent: View,
    EmptyContent: View
>: View {
    let tabKey: String
    let accessibilityId: String
    let items: [AuraCatalogCardModel]
    let backgroundStyle: String
    var useListMode: Bool = false
    var hasExtraSections: Bool = false
    var addonCatalogs: [LoadedAddonCatalog] = []
    var filterMenu: AuraCatalogFilterMenuConfig? = nil
    var onSelectItem: (AuraCatalogCardModel) -> Void
    var onLoadMore: (() -> Void)? = nil
    var onContextMenuActions: ((AuraCatalogCardModel) -> [AuraCardMenuAction])? = nil
    @ViewBuilder let listBuilder: (FocusState<String?>.Binding) -> ListContent
    @ViewBuilder let extraSectionsBuilder: () -> ExtraContent
    @ViewBuilder let emptyStateBuilder: () -> EmptyContent

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @FocusState private var focusedItemId: String?
    @State private var reportedFocusedItemId: String?
    @Namespace private var catalogFocusNamespace
    @State private var navMemory = AuraNavigationMemory.shared
    @State private var themeCoordinator = AppThemeCoordinator.shared
    @State private var ratingsNotifier = MDBListRatingCacheNotifier.shared
    @State private var committedHeroItem: AuraCatalogCardModel?
    @State private var resolvedHeroState: AuraArtworkResolvedState?
    @State private var resolvedCardStatesById: [String: AuraArtworkResolvedState] = [:]
    @State private var heroUpdateTask: Task<Void, Never>?
    @State private var didApplyInitialFocus: Bool = false
    @State private var localFocusRequestTick: Int = 0
    @State private var selectedAddonItem: StremioMetaPreview? = nil

    private func buildAddonShelfSections() -> (sections: [AuraCatalogExtraShelfSection], itemsById: [String: StremioMetaPreview]) {
        guard !addonCatalogs.isEmpty else { return ([], [:]) }
        var sections: [AuraCatalogExtraShelfSection] = []
        var map: [String: StremioMetaPreview] = [:]
        for catalog in addonCatalogs where !catalog.items.isEmpty {
            let cards: [AuraParallaxCardItem] = catalog.items.map { item in
                let cardId = "addon_\(catalog.id)_\(item.id)"
                map[cardId] = item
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
                    id: cardId,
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
            sections.append(
                AuraCatalogExtraShelfSection(
                    id: "addon_shelf_\(catalog.id)",
                    title: catalog.catalogName,
                    items: cards
                )
            )
        }
        return (sections, map)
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
        if let remembered = AuraNavigationMemory.shared.lastFocusedId(for: tabKey) {
            if items.contains(where: { $0.id == remembered }) {
                return remembered
            }
            for catalog in addonCatalogs {
                if catalog.items.contains(where: { "addon_\(catalog.id)_\($0.id)" == remembered }) {
                    return remembered
                }
            }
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

    private func buildParallaxItems(from models: [AuraCatalogCardModel]) -> [AuraParallaxCardItem] {
        let _ = ratingsNotifier.revision
        return models.map { model in
            let resolvedCatalogRating: AuraResolvedRating? = (model.mediaType == "movie")
                ? MDBListService.shared.cachedMovieRating(tmdbId: model.tmdbId, fallbackVoteAverage: model.rating)
                : model.rating.flatMap { $0 > 0 ? AuraResolvedRating(value: $0, scale: .ten) : nil }

            let subtitle: String = {
                if model.mediaType == "collection" {
                    return model.fallbackSubtitle
                }
                var parts: [String] = []
                if let year = model.year, !year.isEmpty {
                    parts.append(year)
                }
                if let r = resolvedCatalogRating, r.value > 0 {
                    parts.append(r.accessibleScore)
                } else if let genre = model.genre, !genre.isEmpty {
                    parts.append(AuraHeroMetadataFormatter.singlePrimaryGenre(from: [genre]) ?? genre)
                }
                return parts.isEmpty ? model.fallbackSubtitle : parts.joined(separator: " · ")
            }()

            let candidateURLs = AuraArtworkURLBuilder.candidateURLs(
                paths: model.orderedBackdropCandidatePaths,
                role: .catalogCard
            )
            return AuraParallaxCardItem(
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
        }
    }

    var body: some View {
        let modelsById = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let parallaxItems = buildParallaxItems(from: items)
        let builtAddonShelves = buildAddonShelfSections()
        let addonShelfSections = builtAddonShelves.sections
        let addonItemsById = builtAddonShelves.itemsById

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

            let catalogCanvasColor: Color = backgroundStyle == AuraBackgroundStyle.oledBlack.rawValue
                ? Color.black
                : AuraColorSystem.charcoalCanvas

            let gridView = AuraCompositionalGridView(
                items: parallaxItems,
                columns: columnCount,
                cardSize: cardSize,
                cornerRadius: AuraDesignMetrics.cardCornerRadius,
                horizontalSpacing: spacing,
                verticalSpacing: AuraDesignMetrics.catalogRowVerticalSpacing,
                horizontalInset: horizontalInset,
                topInset: 56,
                bottomInset: 96,
                isScrollEnabled: !hasExtraSections,
                accessibilityId: accessibilityId,
                preferredFocusItemId: resolvedDefaultFocusId,
                focusRequestTick: localFocusRequestTick &+ navMemory.restoreTick(for: tabKey),
                scrollToTopTick: navMemory.scrollToTopTick(for: tabKey),
                extraShelfSections: addonShelfSections,
                extraShelfCardSize: AuraDesignMetrics.landscapeCardSize,
                onSelect: { cardItem in
                    if let matched = modelsById[cardItem.id] {
                        onSelectItem(matched)
                    } else if let addonItem = addonItemsById[cardItem.id] {
                        selectedAddonItem = addonItem
                    }
                },
                onPlayPause: { cardItem in
                    if let matched = modelsById[cardItem.id],
                       matched.mediaType == "movie" || matched.mediaType == "series" {
                        AuraNavigationMemory.shared.pendingDirectPlayback = AuraDirectPlaybackRequest(
                            tmdbId: matched.tmdbId,
                            mediaType: matched.mediaType,
                            title: matched.title,
                            posterPath: matched.posterPath,
                            backdropPath: matched.backdropPath,
                            logoPath: matched.logoPath
                        )
                    } else if let addonItem = addonItemsById[cardItem.id],
                              let tmdbId = addonItem.tmdbIdIfAvailable {
                        AuraNavigationMemory.shared.pendingDirectPlayback = AuraDirectPlaybackRequest(
                            tmdbId: tmdbId,
                            mediaType: addonItem.normalizedMediaType,
                            title: addonItem.displayName,
                            overview: addonItem.description ?? "",
                            posterPath: addonItem.poster,
                            backdropPath: addonItem.background ?? addonItem.poster
                        )
                    }
                },
                onFocusItem: { cardItem in
                    reportedFocusedItemId = cardItem.id
                    focusedItemId = cardItem.id
                    AuraNavigationMemory.shared.recordFocus(tab: tabKey, itemId: cardItem.id, scrollId: cardItem.id)
                    if let matched = modelsById[cardItem.id] {
                        if let state = resolvedCardStatesById[cardItem.id] {
                            resolvedHeroState = state
                        }
                        scheduleDebouncedHeroUpdate(for: matched)
                    }
                },
                onContextMenu: { cardItem in
                    if let model = modelsById[cardItem.id] {
                        var actions: [AuraCardMenuAction] = [
                            AuraCardMenuAction(title: "Play Best Stream", systemImage: "play.fill") {
                                AuraNavigationMemory.shared.pendingDirectPlayback = AuraDirectPlaybackRequest(
                                    tmdbId: model.tmdbId,
                                    mediaType: model.mediaType,
                                    title: model.title,
                                    posterPath: model.posterPath,
                                    backdropPath: model.backdropPath,
                                    logoPath: model.logoPath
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
                        if let extra = onContextMenuActions?(model) {
                            actions.append(contentsOf: extra)
                        }
                        return actions
                    }
                    if let addonItem = addonItemsById[cardItem.id], let tmdbId = addonItem.tmdbIdIfAvailable {
                        return [
                            AuraCardMenuAction(title: "Play Best Stream", systemImage: "play.fill") {
                                AuraNavigationMemory.shared.pendingDirectPlayback = AuraDirectPlaybackRequest(
                                    tmdbId: tmdbId,
                                    mediaType: addonItem.normalizedMediaType,
                                    title: addonItem.displayName,
                                    overview: addonItem.description ?? "",
                                    posterPath: addonItem.poster,
                                    backdropPath: addonItem.background ?? addonItem.poster
                                )
                            },
                            AuraCardMenuAction(title: "Choose Stream Source...", systemImage: "list.bullet.rectangle") {
                                AuraNavigationMemory.shared.pendingContextNavigation = AuraContextNavigationTarget(
                                    tmdbId: tmdbId,
                                    mediaType: addonItem.normalizedMediaType,
                                    autoPlay: true,
                                    forcePicker: true,
                                    title: addonItem.displayName,
                                    posterPath: addonItem.poster,
                                    backdropPath: addonItem.background ?? addonItem.poster
                                )
                            }
                        ]
                    }
                    return []
                },
                onResolvedArtworkState: { cardItem, state in
                    resolvedCardStatesById[cardItem.id] = state
                    let activeId = reportedFocusedItemId ?? focusedItemId ?? resolvedDefaultFocusId ?? items.first?.id
                    if cardItem.id == activeId {
                        resolvedHeroState = state
                    }
                },
                onLoadMore: onLoadMore,
                onScrollOffsetChanged: { offset in
                    AuraNavigationMemory.shared.setTabScrolledDown(offset > 24, for: tabKey)
                }
            )

            ZStack(alignment: .topLeading) {
                // Solid #0D1017 charcoal-navy canvas (or OLED Black if selected) — ZERO header & ZERO background backdrop
                catalogCanvasColor.ignoresSafeArea()

                if items.isEmpty {
                    emptyStateBuilder()
                        .padding(.top, 120)
                } else if useListMode {
                    ScrollViewReader { scrollProxy in
                        ScrollView(.vertical, showsIndicators: false) {
                            VStack(alignment: .leading, spacing: 36) {
                                listBuilder($focusedItemId)
                                    .padding(.horizontal, horizontalInset)
                                    .padding(.top, 56)
                                    .padding(.bottom, 64)
                                extraSectionsBuilder()
                            }
                        }
                        .scrollClipDisabled()
                        .onScrollGeometryChange(for: Bool.self) { scrollGeo in
                            (scrollGeo.contentOffset.y + scrollGeo.contentInsets.top) > 24
                        } action: { _, scrolledDown in
                            AuraNavigationMemory.shared.setTabScrolledDown(scrolledDown, for: tabKey)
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
                        .onChange(of: navMemory.scrollToTopTick(for: tabKey)) { _, _ in
                            if let firstId = items.first?.id {
                                withAnimation(.easeOut(duration: 0.25)) {
                                    scrollProxy.scrollTo(firstId, anchor: .top)
                                }
                                focusedItemId = firstId
                            }
                        }
                    }
                } else if hasExtraSections {
                    ScrollViewReader { scrollProxy in
                        ScrollView(.vertical, showsIndicators: false) {
                            VStack(alignment: .leading, spacing: 36) {
                                Color.clear
                                    .frame(height: 1)
                                    .id("catalog_scroll_top_anchor")
                                gridView
                                extraSectionsBuilder()
                            }
                        }
                        .scrollClipDisabled()
                        .onScrollGeometryChange(for: Bool.self) { scrollGeo in
                            (scrollGeo.contentOffset.y + scrollGeo.contentInsets.top) > 24
                        } action: { _, scrolledDown in
                            AuraNavigationMemory.shared.setTabScrolledDown(scrolledDown, for: tabKey)
                        }
                        .onChange(of: navMemory.scrollToTopTick(for: tabKey)) { _, _ in
                            withAnimation(.easeOut(duration: 0.25)) {
                                scrollProxy.scrollTo("catalog_scroll_top_anchor", anchor: .top)
                            }
                            localFocusRequestTick &+= 1
                        }
                    }
                } else {
                    gridView
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .prefersDefaultFocus(true, in: catalogFocusNamespace)
                }

                if let filterMenu, !items.isEmpty {
                    HStack {
                        Spacer()
                        Menu {
                            ForEach(filterMenu.options) { option in
                                Button {
                                    filterMenu.onSelect(option.id)
                                } label: {
                                    if option.isSelected {
                                        Label(option.title, systemImage: "checkmark")
                                    } else {
                                        Text(option.title)
                                    }
                                }
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: filterMenu.icon)
                                    .font(.system(size: 16, weight: .semibold))
                                Text(filterMenu.title)
                                    .font(.system(size: 17, weight: .semibold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(.white.opacity(0.86))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(AuraColorSystem.charcoalCardSurface.opacity(0.86))
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                            )
                        }
                        .menuStyle(.button)
                        .buttonStyle(.plain)
                        .buttonBorderShape(.capsule)
                        .prefersDefaultFocus(false, in: catalogFocusNamespace)
                        .accessibilityIdentifier("catalog-filter-menu-\(tabKey.lowercased())")
                        .accessibilityLabel("Filter or sort \(tabKey)")
                    }
                    .padding(.top, 10)
                    .padding(.trailing, horizontalInset)
                }
            }
        }
        .ignoresSafeArea(.container, edges: [.top, .horizontal])
        .focusScope(catalogFocusNamespace)
        .defaultFocus($focusedItemId, resolvedDefaultFocusId)
        .onAppear {
            let movieIds = items.filter { $0.mediaType == "movie" }.map(\.tmdbId)
            MDBListService.shared.prefetchMovieRatings(tmdbIds: movieIds, limit: 12)
            syncInitialBackdropAndFocusIfNeeded()
        }
        .onChange(of: items.count) { _, _ in
            let movieIds = items.filter { $0.mediaType == "movie" }.map(\.tmdbId)
            MDBListService.shared.prefetchMovieRatings(tmdbIds: movieIds, limit: 12)
        }
        .task(id: items.first?.id) {
            syncInitialBackdropAndFocusIfNeeded()
        }
        .onChange(of: navMemory.scrollToTopTick(for: tabKey)) { _, _ in
            if let first = items.first {
                reportedFocusedItemId = first.id
                focusedItemId = first.id
                AuraNavigationMemory.shared.recordFocus(tab: tabKey, itemId: first.id, scrollId: first.id, force: true)
            }
            AuraNavigationMemory.shared.setTabScrolledDown(false, for: tabKey)
        }
        .onDisappear {
            heroUpdateTask?.cancel()
            heroUpdateTask = nil
        }
        .navigationDestination(item: $selectedAddonItem) { item in
            CatalogItemDestinationView(item: item)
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
                reportedFocusedItemId = second.id
                localFocusRequestTick &+= 1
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
            localFocusRequestTick &+= 1
        }
    }

    private func scheduleDebouncedHeroUpdate(for item: AuraCatalogCardModel) {
        heroUpdateTask?.cancel()
        heroUpdateTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            committedHeroItem = item
            AppThemeCoordinator.shared.updateFocusedArtwork(
                posterPath: item.posterPath,
                backdropPath: item.backdropPath
            )
        }
    }
}
