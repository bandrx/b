import SwiftUI

// MARK: - Episode Card View (Native UIKit 3D Parallax + Real Blur Spoiler Shield + focusedFrameGuide Captions)

struct EpisodeCardView: View, Equatable {
    let episode: TMDBEpisode
    var isWatched: Bool = false
    var progress: Double? = nil
    var imdbRating: Double? = nil
    var fallbackBackdropPath: String? = nil
    var blurThumbnail: Bool = false
    var hideDescription: Bool = false
    var isSpoilerRevealed: Bool = false
    var restoreFocusToken: String? = nil
    var restoreFocusTick: Int = 0
    var onToggleWatched: (() -> Void)? = nil
    var onToggleSpoilerReveal: (() -> Void)? = nil
    var onPlay: (() -> Void)? = nil
    var onChooseSource: (() -> Void)? = nil

    private let cardSize = AuraDesignMetrics.detailShelfCardSize

    static func == (lhs: EpisodeCardView, rhs: EpisodeCardView) -> Bool {
        lhs.episode == rhs.episode &&
        lhs.isWatched == rhs.isWatched &&
        lhs.progress == rhs.progress &&
        lhs.imdbRating == rhs.imdbRating &&
        lhs.fallbackBackdropPath == rhs.fallbackBackdropPath &&
        lhs.blurThumbnail == rhs.blurThumbnail &&
        lhs.hideDescription == rhs.hideDescription &&
        lhs.isSpoilerRevealed == rhs.isSpoilerRevealed &&
        lhs.restoreFocusTick == rhs.restoreFocusTick &&
        lhs.restoreFocusToken == rhs.restoreFocusToken
    }

    init(
        episode: TMDBEpisode,
        isWatched: Bool = false,
        progress: Double? = nil,
        imdbRating: Double? = nil,
        fallbackBackdropPath: String? = nil,
        blurThumbnail: Bool = false,
        hideDescription: Bool = false,
        isSpoilerRevealed: Bool = false,
        restoreFocusToken: String? = nil,
        restoreFocusTick: Int = 0,
        onToggleWatched: (() -> Void)? = nil,
        onToggleSpoilerReveal: (() -> Void)? = nil,
        onPlay: (() -> Void)? = nil,
        onChooseSource: (() -> Void)? = nil
    ) {
        self.episode = episode
        self.isWatched = isWatched
        self.progress = progress
        self.imdbRating = imdbRating
        self.fallbackBackdropPath = fallbackBackdropPath
        self.blurThumbnail = blurThumbnail
        self.hideDescription = hideDescription
        self.isSpoilerRevealed = isSpoilerRevealed
        self.restoreFocusToken = restoreFocusToken
        self.restoreFocusTick = restoreFocusTick
        self.onToggleWatched = onToggleWatched
        self.onToggleSpoilerReveal = onToggleSpoilerReveal
        self.onPlay = onPlay
        self.onChooseSource = onChooseSource
    }

    private var shouldBlurThumbnail: Bool {
        blurThumbnail && !isWatched && !isSpoilerRevealed
    }

    private var shouldHideDescription: Bool {
        hideDescription && !isWatched && !isSpoilerRevealed
    }

    private var stillCandidateURLs: [URL] {
        AuraArtworkURLBuilder.candidateURLs(
            paths: [episode.stillPath, fallbackBackdropPath],
            role: .episodeStill
        )
    }

    private var primarySubtitleText: String {
        if shouldHideDescription {
            return "Spoiler protected · Focus to reveal"
        }
        if let runtime = episode.runtime, runtime > 0 {
            return formatRuntime(runtime)
        }
        if let airDate = episode.airDate, airDate.count >= 4 {
            return String(airDate.prefix(4))
        }
        return "Episode \(episode.episodeNumber)"
    }

    private var validImdbRating: Double? {
        guard !shouldHideDescription, let imdbRating, imdbRating > 0 else { return nil }
        return imdbRating
    }

    private var formattedSubtitleLine: String {
        if let validImdbRating {
            return "\(primarySubtitleText) · ★ \(String(format: "%.1f", validImdbRating))"
        }
        return primarySubtitleText
    }

    private var cardItem: AuraParallaxCardItem {
        AuraParallaxCardItem(
            id: "ep_S\(episode.seasonNumber)_E\(episode.episodeNumber)",
            accessibilityId: "episode-card-S\(episode.seasonNumber)-E\(episode.episodeNumber)",
            accessibilityLabel: "Episode \(episode.episodeNumber): \(episode.name)",
            accessibilityValue: formattedSubtitleLine,
            accessibilityHint: episode.overview ?? "Plays episode \(episode.episodeNumber)",
            candidateURLs: stillCandidateURLs,
            role: .episodeStill,
            cropAlignment: .center,
            placeholderIcon: "play.rectangle",
            title: "S\(episode.seasonNumber), E\(episode.episodeNumber) · \(episode.name)",
            subtitle: formattedSubtitleLine,
            overlaySpec: AuraParallaxCardOverlaySpec(
                insetBottomScrimTitle: nil,
                progress: progress,
                topLeadingBadge: nil,
                isWatched: isWatched,
                showPlayIconOnFocus: false,
                spoilerBlurActive: shouldBlurThumbnail
            )
        )
    }

    var body: some View {
        let token = "S\(episode.seasonNumber)E\(episode.episodeNumber)"
        AuraFocusableParallaxCardView(
            item: cardItem,
            cardSize: cardSize,
            cornerRadius: AuraDesignMetrics.cardCornerRadius,
            requestFocusTick: restoreFocusTick,
            shouldFocus: restoreFocusToken == token,
            onSelect: { onPlay?() },
            onPlayPause: { onPlay?() },
            onContextMenuActions: { buildContextActions() }
        )
    }

    private func buildContextActions() -> [AuraCardMenuAction] {
        var actions: [AuraCardMenuAction] = []
        if let onPlay {
            actions.append(AuraCardMenuAction(title: "Play Episode", systemImage: "play.fill", handler: onPlay))
        }
        if let onChooseSource {
            actions.append(AuraCardMenuAction(title: "Choose Stream Source...", systemImage: "list.bullet.rectangle", handler: onChooseSource))
        }
        if let onToggleWatched {
            actions.append(AuraCardMenuAction(
                title: isWatched ? "Mark Episode as Unwatched" : "Mark Episode as Watched",
                systemImage: isWatched ? "checkmark.circle.fill" : "checkmark.circle",
                handler: onToggleWatched
            ))
        }
        if !isWatched, (blurThumbnail || hideDescription), let onToggleSpoilerReveal {
            actions.append(AuraCardMenuAction(
                title: isSpoilerRevealed ? "Hide Spoiler" : "Reveal Spoiler",
                systemImage: isSpoilerRevealed ? "eye.slash" : "eye",
                handler: onToggleSpoilerReveal
            ))
        }
        return actions
    }

    private func formatRuntime(_ minutes: Int) -> String {
        let hours = minutes / 60
        let mins = minutes % 60
        if hours > 0 {
            return "\(hours)h \(mins)m"
        } else {
            return "\(mins) min"
        }
    }
}
