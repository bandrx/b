import Foundation
import SwiftData

// MARK: - Sideload-Safe Backup Snapshot (Versioned, Strictly Sendable DTOs)

struct BackupAppSettingsDTO: Codable, Equatable, Sendable {
    var tmdbApiKey: String
    var aioStreamsUrl: String
    var aioStreamsAdditionalUrls: String
    var mdblistApiKey: String
    var omdbApiKey: String = ""
    var preferredQuality: String
    var preferredLanguage: String
    var subtitleLanguage: String

    var subdlApiKey: String
    var openSubtitlesApiKey: String
    var subtitleFontSize: Double
    var subtitleFontWeight: String
    var subtitleFontName: String
    var subtitleTextColor: String
    var subtitleTextOpacity: Double
    var subtitleBackgroundOpacity: Double
    var subtitleBottomOffset: Double
    var fixArabicRTL: Bool
    var fixReversedPunctuation: Bool
    var autoSyncSubtitles: Bool
    var subtitleAutoMode: String
    var secondarySubtitleLanguage: String

    var aiTranslationEnabled: Bool
    var aiTranslationProvider: String
    var aiTranslationApiKey: String
    var aiTranslationTargetLanguage: String
    var aiTranslationCustomEndpoint: String
    var aiTranslationModel: String

    var resumePlaybackBehavior: String
    var nextEpisodeBehavior: String
    var playAtOnce: Bool
    var autoPlayBestStream: Bool = true
    var dialogueBoostEnabled: Bool = false
    var seekPreviewThumbnailsEnabled: Bool = true
    var playerEngineName: String
    var audioOutputMode: String
    var dolbyVisionEnabled: Bool
    var dolbyVisionP7ToHDR10Fallback: Bool
    var hdrEnabled: Bool
    var matchContentFrameRate: Bool
    var losslessMultichannelAudio: Bool
    var objectAudioEnabled: Bool
    var seekCacheEnabled: Bool
    var sessionCacheLimitGB: Int = 2
    var bufferAheadMode: String
    var rewindOnResumeSeconds: Int
    var audioSyncOffsetMs: Int
    var externalPlayer: String

    var skipIntroMode: String
    var skipRecapMode: String
    var skipCreditsMode: String
    var skipDelaySeconds: Int
    var useIntroDB: Bool

    var homeHeroStyle: String
    var moviesLayoutStyle: String
    var showWatchedIndicators: Bool
    var blurUnwatchedEpisodeThumbnails: Bool
    var hideUnwatchedEpisodeDescriptions: Bool
    var backgroundStyle: String
    var autoPlayMutedTrailers: Bool
    var includeLogosInHome: Bool
    var preferredArtworkLanguage: String
    var showHomeTVShowsRow: Bool = true
    var showHomeMoviesRow: Bool = true
    var homeRowOrder: [String] = []

    // Legacy Trakt keys retained as optional for backward-compatible backup import only
    var traktUsername: String? = nil
    var traktScrobbleEnabled: Bool? = nil

    enum CodingKeys: String, CodingKey {
        case tmdbApiKey, aioStreamsUrl, aioStreamsAdditionalUrls, mdblistApiKey, omdbApiKey, preferredQuality, preferredLanguage, subtitleLanguage
        case subdlApiKey, openSubtitlesApiKey, subtitleFontSize, subtitleFontWeight, subtitleFontName, subtitleTextColor
        case subtitleTextOpacity, subtitleBackgroundOpacity, subtitleBottomOffset, fixArabicRTL, fixReversedPunctuation
        case autoSyncSubtitles, subtitleAutoMode, secondarySubtitleLanguage
        case aiTranslationEnabled, aiTranslationProvider, aiTranslationApiKey, aiTranslationTargetLanguage
        case aiTranslationCustomEndpoint, aiTranslationModel
        case resumePlaybackBehavior, nextEpisodeBehavior, playAtOnce, autoPlayBestStream, dialogueBoostEnabled, seekPreviewThumbnailsEnabled, playerEngineName, audioOutputMode
        case dolbyVisionEnabled, dolbyVisionP7ToHDR10Fallback, hdrEnabled, matchContentFrameRate
        case losslessMultichannelAudio, objectAudioEnabled, seekCacheEnabled, sessionCacheLimitGB
        case bufferAheadMode, rewindOnResumeSeconds, audioSyncOffsetMs, externalPlayer
        case skipIntroMode, skipRecapMode, skipCreditsMode, skipDelaySeconds, useIntroDB
        case homeHeroStyle, moviesLayoutStyle, showWatchedIndicators, blurUnwatchedEpisodeThumbnails
        case hideUnwatchedEpisodeDescriptions, backgroundStyle, autoPlayMutedTrailers, includeLogosInHome
        case preferredArtworkLanguage
        case showHomeTVShowsRow, showHomeMoviesRow, homeRowOrder
        case traktUsername, traktScrobbleEnabled
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.tmdbApiKey = try c.decodeIfPresent(String.self, forKey: .tmdbApiKey) ?? ""
        self.aioStreamsUrl = try c.decodeIfPresent(String.self, forKey: .aioStreamsUrl) ?? ""
        self.aioStreamsAdditionalUrls = try c.decodeIfPresent(String.self, forKey: .aioStreamsAdditionalUrls) ?? ""
        self.mdblistApiKey = try c.decodeIfPresent(String.self, forKey: .mdblistApiKey) ?? ""
        self.omdbApiKey = try c.decodeIfPresent(String.self, forKey: .omdbApiKey) ?? ""
        self.preferredQuality = try c.decodeIfPresent(String.self, forKey: .preferredQuality) ?? "4K"
        self.preferredLanguage = try c.decodeIfPresent(String.self, forKey: .preferredLanguage) ?? "en"
        self.subtitleLanguage = try c.decodeIfPresent(String.self, forKey: .subtitleLanguage) ?? "ar"

        self.subdlApiKey = try c.decodeIfPresent(String.self, forKey: .subdlApiKey) ?? ""
        self.openSubtitlesApiKey = try c.decodeIfPresent(String.self, forKey: .openSubtitlesApiKey) ?? ""
        self.subtitleFontSize = try c.decodeIfPresent(Double.self, forKey: .subtitleFontSize) ?? 58
        self.subtitleFontWeight = try c.decodeIfPresent(String.self, forKey: .subtitleFontWeight) ?? "Medium"
        self.subtitleFontName = try c.decodeIfPresent(String.self, forKey: .subtitleFontName) ?? SubtitleStyle.defaultFontName
        self.subtitleTextColor = try c.decodeIfPresent(String.self, forKey: .subtitleTextColor) ?? "White"
        self.subtitleTextOpacity = try c.decodeIfPresent(Double.self, forKey: .subtitleTextOpacity) ?? 1.0
        self.subtitleBackgroundOpacity = try c.decodeIfPresent(Double.self, forKey: .subtitleBackgroundOpacity) ?? 0.0
        self.subtitleBottomOffset = try c.decodeIfPresent(Double.self, forKey: .subtitleBottomOffset) ?? 56
        self.fixArabicRTL = try c.decodeIfPresent(Bool.self, forKey: .fixArabicRTL) ?? true
        self.fixReversedPunctuation = try c.decodeIfPresent(Bool.self, forKey: .fixReversedPunctuation) ?? true
        self.autoSyncSubtitles = try c.decodeIfPresent(Bool.self, forKey: .autoSyncSubtitles) ?? true
        self.subtitleAutoMode = try c.decodeIfPresent(String.self, forKey: .subtitleAutoMode) ?? "Preferred Languages"
        self.secondarySubtitleLanguage = try c.decodeIfPresent(String.self, forKey: .secondarySubtitleLanguage) ?? "en"

        self.aiTranslationEnabled = try c.decodeIfPresent(Bool.self, forKey: .aiTranslationEnabled) ?? false
        self.aiTranslationProvider = try c.decodeIfPresent(String.self, forKey: .aiTranslationProvider) ?? "OpenAI"
        self.aiTranslationApiKey = try c.decodeIfPresent(String.self, forKey: .aiTranslationApiKey) ?? ""
        self.aiTranslationTargetLanguage = try c.decodeIfPresent(String.self, forKey: .aiTranslationTargetLanguage) ?? "ar"
        self.aiTranslationCustomEndpoint = try c.decodeIfPresent(String.self, forKey: .aiTranslationCustomEndpoint) ?? ""
        self.aiTranslationModel = try c.decodeIfPresent(String.self, forKey: .aiTranslationModel) ?? ""

        self.resumePlaybackBehavior = try c.decodeIfPresent(String.self, forKey: .resumePlaybackBehavior) ?? "Resume"
        self.nextEpisodeBehavior = try c.decodeIfPresent(String.self, forKey: .nextEpisodeBehavior) ?? "Show Overlay"
        self.playAtOnce = try c.decodeIfPresent(Bool.self, forKey: .playAtOnce) ?? true
        self.autoPlayBestStream = try c.decodeIfPresent(Bool.self, forKey: .autoPlayBestStream) ?? true
        self.dialogueBoostEnabled = try c.decodeIfPresent(Bool.self, forKey: .dialogueBoostEnabled) ?? false
        self.seekPreviewThumbnailsEnabled = try c.decodeIfPresent(Bool.self, forKey: .seekPreviewThumbnailsEnabled) ?? true
        self.playerEngineName = try c.decodeIfPresent(String.self, forKey: .playerEngineName) ?? "AetherEngine"
        self.audioOutputMode = try c.decodeIfPresent(String.self, forKey: .audioOutputMode) ?? "Dolby Digital Plus 5.1"
        self.dolbyVisionEnabled = try c.decodeIfPresent(Bool.self, forKey: .dolbyVisionEnabled) ?? true
        self.dolbyVisionP7ToHDR10Fallback = try c.decodeIfPresent(Bool.self, forKey: .dolbyVisionP7ToHDR10Fallback) ?? true
        self.hdrEnabled = try c.decodeIfPresent(Bool.self, forKey: .hdrEnabled) ?? true
        self.matchContentFrameRate = try c.decodeIfPresent(Bool.self, forKey: .matchContentFrameRate) ?? true
        self.losslessMultichannelAudio = try c.decodeIfPresent(Bool.self, forKey: .losslessMultichannelAudio) ?? true
        self.objectAudioEnabled = try c.decodeIfPresent(Bool.self, forKey: .objectAudioEnabled) ?? true
        self.seekCacheEnabled = try c.decodeIfPresent(Bool.self, forKey: .seekCacheEnabled) ?? true
        self.sessionCacheLimitGB = try c.decodeIfPresent(Int.self, forKey: .sessionCacheLimitGB) ?? 2
        self.bufferAheadMode = try c.decodeIfPresent(String.self, forKey: .bufferAheadMode) ?? "Standard"
        self.rewindOnResumeSeconds = try c.decodeIfPresent(Int.self, forKey: .rewindOnResumeSeconds) ?? 5
        self.audioSyncOffsetMs = try c.decodeIfPresent(Int.self, forKey: .audioSyncOffsetMs) ?? 0
        self.externalPlayer = try c.decodeIfPresent(String.self, forKey: .externalPlayer) ?? "Built-in AetherEngine"

        self.skipIntroMode = try c.decodeIfPresent(String.self, forKey: .skipIntroMode) ?? "Show Button"
        self.skipRecapMode = try c.decodeIfPresent(String.self, forKey: .skipRecapMode) ?? "Show Button"
        self.skipCreditsMode = try c.decodeIfPresent(String.self, forKey: .skipCreditsMode) ?? "Show Button"
        self.skipDelaySeconds = try c.decodeIfPresent(Int.self, forKey: .skipDelaySeconds) ?? 8
        self.useIntroDB = try c.decodeIfPresent(Bool.self, forKey: .useIntroDB) ?? false

        self.homeHeroStyle = try c.decodeIfPresent(String.self, forKey: .homeHeroStyle) ?? "Ambient"
        self.moviesLayoutStyle = try c.decodeIfPresent(String.self, forKey: .moviesLayoutStyle) ?? "Grid"
        self.showWatchedIndicators = try c.decodeIfPresent(Bool.self, forKey: .showWatchedIndicators) ?? true
        self.blurUnwatchedEpisodeThumbnails = try c.decodeIfPresent(Bool.self, forKey: .blurUnwatchedEpisodeThumbnails) ?? false
        self.hideUnwatchedEpisodeDescriptions = try c.decodeIfPresent(Bool.self, forKey: .hideUnwatchedEpisodeDescriptions) ?? false
        self.backgroundStyle = try c.decodeIfPresent(String.self, forKey: .backgroundStyle) ?? "Soft Glow"
        self.autoPlayMutedTrailers = try c.decodeIfPresent(Bool.self, forKey: .autoPlayMutedTrailers) ?? true
        self.includeLogosInHome = try c.decodeIfPresent(Bool.self, forKey: .includeLogosInHome) ?? true
        self.preferredArtworkLanguage = try c.decodeIfPresent(String.self, forKey: .preferredArtworkLanguage) ?? "English"
        self.showHomeTVShowsRow = try c.decodeIfPresent(Bool.self, forKey: .showHomeTVShowsRow) ?? true
        self.showHomeMoviesRow = try c.decodeIfPresent(Bool.self, forKey: .showHomeMoviesRow) ?? true
        self.homeRowOrder = try c.decodeIfPresent([String].self, forKey: .homeRowOrder) ?? []

        self.traktUsername = try c.decodeIfPresent(String.self, forKey: .traktUsername)
        self.traktScrobbleEnabled = try c.decodeIfPresent(Bool.self, forKey: .traktScrobbleEnabled)
    }

    @MainActor
    init(
        from model: AppSettings,
        includeCredentials: Bool = false,
        credentialStore: AuraCredentialStorage = AuraKeychainStore.shared
    ) {
        if includeCredentials {
            let credentials = AuraKeychainStore.loadCredentials(for: model, store: credentialStore)
            self.tmdbApiKey = credentials.tmdbApiKey
            self.aioStreamsUrl = model.aioStreamsUrl
            self.aioStreamsAdditionalUrls = model.aioStreamsAdditionalUrls
            self.mdblistApiKey = credentials.mdblistApiKey
            self.omdbApiKey = credentials.omdbApiKey
            self.subdlApiKey = credentials.subdlApiKey
            self.openSubtitlesApiKey = credentials.openSubtitlesApiKey
            self.aiTranslationApiKey = credentials.aiTranslationApiKey
        } else {
            self.tmdbApiKey = ""
            self.aioStreamsUrl = ""
            self.aioStreamsAdditionalUrls = ""
            self.mdblistApiKey = ""
            self.omdbApiKey = ""
            self.subdlApiKey = ""
            self.openSubtitlesApiKey = ""
            self.aiTranslationApiKey = ""
        }
        self.preferredQuality = model.preferredQuality
        self.preferredLanguage = model.preferredLanguage
        self.subtitleLanguage = model.subtitleLanguage

        self.subtitleFontSize = model.subtitleFontSize
        self.subtitleFontWeight = model.subtitleFontWeight
        self.subtitleFontName = SubtitleStyle.normalizedFontName(model.subtitleFontName)
        self.subtitleTextColor = model.subtitleTextColor
        self.subtitleTextOpacity = model.subtitleTextOpacity
        self.subtitleBackgroundOpacity = model.subtitleBackgroundOpacity
        self.subtitleBottomOffset = model.subtitleBottomOffset
        self.fixArabicRTL = model.fixArabicRTL
        self.fixReversedPunctuation = model.fixReversedPunctuation
        self.autoSyncSubtitles = model.autoSyncSubtitles
        self.subtitleAutoMode = model.subtitleAutoMode
        self.secondarySubtitleLanguage = model.secondarySubtitleLanguage

        self.aiTranslationEnabled = model.aiTranslationEnabled
        self.aiTranslationProvider = model.aiTranslationProvider
        self.aiTranslationTargetLanguage = model.aiTranslationTargetLanguage
        self.aiTranslationCustomEndpoint = model.aiTranslationCustomEndpoint
        self.aiTranslationModel = model.aiTranslationModel

        self.resumePlaybackBehavior = model.resumePlaybackBehavior
        self.nextEpisodeBehavior = model.nextEpisodeBehavior
        self.playAtOnce = model.playAtOnce
        self.autoPlayBestStream = model.autoPlayBestStream
        self.dialogueBoostEnabled = model.dialogueBoostEnabled
        self.seekPreviewThumbnailsEnabled = model.seekPreviewThumbnailsEnabled
        self.playerEngineName = model.playerEngineName
        self.audioOutputMode = model.audioOutputMode
        self.dolbyVisionEnabled = model.dolbyVisionEnabled
        self.dolbyVisionP7ToHDR10Fallback = model.dolbyVisionP7ToHDR10Fallback
        self.hdrEnabled = model.hdrEnabled
        self.matchContentFrameRate = model.matchContentFrameRate
        self.losslessMultichannelAudio = model.losslessMultichannelAudio
        self.objectAudioEnabled = model.objectAudioEnabled
        self.seekCacheEnabled = model.seekCacheEnabled
        self.sessionCacheLimitGB = model.sessionCacheLimitGB
        self.bufferAheadMode = model.bufferAheadMode
        self.rewindOnResumeSeconds = model.rewindOnResumeSeconds
        self.audioSyncOffsetMs = model.audioSyncOffsetMs
        self.externalPlayer = model.externalPlayer

        self.skipIntroMode = model.skipIntroMode
        self.skipRecapMode = model.skipRecapMode
        self.skipCreditsMode = model.skipCreditsMode
        self.skipDelaySeconds = model.skipDelaySeconds
        self.useIntroDB = model.useIntroDB

        self.homeHeroStyle = model.homeHeroStyle
        self.moviesLayoutStyle = model.moviesLayoutStyle
        self.showWatchedIndicators = model.showWatchedIndicators
        self.blurUnwatchedEpisodeThumbnails = model.blurUnwatchedEpisodeThumbnails
        self.hideUnwatchedEpisodeDescriptions = model.hideUnwatchedEpisodeDescriptions
        self.backgroundStyle = model.backgroundStyle
        self.autoPlayMutedTrailers = model.autoPlayMutedTrailers
        self.includeLogosInHome = model.includeLogosInHome
        self.preferredArtworkLanguage = model.preferredArtworkLanguage
        self.showHomeTVShowsRow = model.showHomeTVShowsRow
        self.showHomeMoviesRow = model.showHomeMoviesRow
        self.homeRowOrder = model.homeRowOrder
    }

    @MainActor
    @discardableResult
    func apply(
        to model: AppSettings,
        credentialStore: AuraCredentialStorage = AuraKeychainStore.shared,
        preserveExistingManifestsWhenEmpty: Bool = false
    ) -> Bool {
        let imported = AuraStoredCredentials(
            tmdbApiKey: tmdbApiKey, mdblistApiKey: mdblistApiKey, omdbApiKey: omdbApiKey,
            subdlApiKey: subdlApiKey, openSubtitlesApiKey: openSubtitlesApiKey, aiTranslationApiKey: aiTranslationApiKey
        )
        do {
            try AuraKeychainStore.saveCredentials(imported, clearing: model, store: credentialStore, preserveEmpty: true)
        } catch {
            return false
        }

        if !preserveExistingManifestsWhenEmpty || !aioStreamsUrl.isEmpty || !aioStreamsAdditionalUrls.isEmpty {
            model.aioStreamsUrl = aioStreamsUrl
            model.aioStreamsAdditionalUrls = aioStreamsAdditionalUrls
        }
        model.preferredQuality = preferredQuality
        model.preferredLanguage = preferredLanguage
        model.subtitleLanguage = subtitleLanguage

        model.subtitleFontSize = subtitleFontSize
        model.subtitleFontWeight = subtitleFontWeight
        model.subtitleFontName = SubtitleStyle.normalizedFontName(subtitleFontName)
        model.subtitleTextColor = subtitleTextColor
        model.subtitleTextOpacity = subtitleTextOpacity
        model.subtitleBackgroundOpacity = subtitleBackgroundOpacity
        model.subtitleBottomOffset = subtitleBottomOffset
        model.fixArabicRTL = fixArabicRTL
        model.fixReversedPunctuation = fixReversedPunctuation
        model.autoSyncSubtitles = autoSyncSubtitles
        model.subtitleAutoMode = subtitleAutoMode
        model.secondarySubtitleLanguage = secondarySubtitleLanguage

        model.aiTranslationEnabled = aiTranslationEnabled
        model.aiTranslationProvider = aiTranslationProvider
        model.aiTranslationTargetLanguage = aiTranslationTargetLanguage
        model.aiTranslationCustomEndpoint = aiTranslationCustomEndpoint
        model.aiTranslationModel = aiTranslationModel

        model.resumePlaybackBehavior = resumePlaybackBehavior
        model.nextEpisodeBehavior = nextEpisodeBehavior
        model.playAtOnce = playAtOnce
        model.autoPlayBestStream = autoPlayBestStream
        model.dialogueBoostEnabled = dialogueBoostEnabled
        model.seekPreviewThumbnailsEnabled = seekPreviewThumbnailsEnabled
        model.playerEngineName = playerEngineName
        model.audioOutputMode = audioOutputMode
        model.dolbyVisionEnabled = dolbyVisionEnabled
        model.dolbyVisionP7ToHDR10Fallback = dolbyVisionP7ToHDR10Fallback
        model.hdrEnabled = hdrEnabled
        model.matchContentFrameRate = matchContentFrameRate
        model.losslessMultichannelAudio = losslessMultichannelAudio
        model.objectAudioEnabled = objectAudioEnabled
        model.seekCacheEnabled = seekCacheEnabled
        model.sessionCacheLimitGB = sessionCacheLimitGB
        model.bufferAheadMode = bufferAheadMode
        model.rewindOnResumeSeconds = rewindOnResumeSeconds
        model.audioSyncOffsetMs = audioSyncOffsetMs
        model.externalPlayer = externalPlayer

        model.skipIntroMode = skipIntroMode
        model.skipRecapMode = skipRecapMode
        model.skipCreditsMode = skipCreditsMode
        model.skipDelaySeconds = skipDelaySeconds
        model.useIntroDB = useIntroDB

        model.homeHeroStyle = homeHeroStyle
        model.moviesLayoutStyle = moviesLayoutStyle
        model.showWatchedIndicators = showWatchedIndicators
        model.blurUnwatchedEpisodeThumbnails = blurUnwatchedEpisodeThumbnails
        model.hideUnwatchedEpisodeDescriptions = hideUnwatchedEpisodeDescriptions
        model.backgroundStyle = backgroundStyle
        model.autoPlayMutedTrailers = autoPlayMutedTrailers
        model.includeLogosInHome = includeLogosInHome
        model.preferredArtworkLanguage = preferredArtworkLanguage
        model.showHomeTVShowsRow = showHomeTVShowsRow
        model.showHomeMoviesRow = showHomeMoviesRow
        model.homeRowOrder = homeRowOrder

        if let traktUsername {
            model.traktUsername = traktUsername
        }
        if let traktScrobbleEnabled {
            model.traktScrobbleEnabled = traktScrobbleEnabled
        }
        return true
    }
}

struct BackupWatchHistoryDTO: Codable, Equatable, Sendable {
    let tmdbId: Int
    let mediaType: String
    let title: String
    let posterPath: String?
    let backdropPath: String?
    let currentTime: Double
    let totalDuration: Double
    let seasonNumber: Int?
    let episodeNumber: Int?
    let episodeTitle: String?
    let episodeStillPath: String?
    let lastWatched: Date
    let isCompleted: Bool

    @MainActor
    init(from model: WatchHistory) {
        self.tmdbId = model.tmdbId
        self.mediaType = model.mediaType
        self.title = model.title
        self.posterPath = model.posterPath
        self.backdropPath = model.backdropPath
        self.currentTime = model.currentTime
        self.totalDuration = model.totalDuration
        self.seasonNumber = model.seasonNumber
        self.episodeNumber = model.episodeNumber
        self.episodeTitle = model.episodeTitle
        self.episodeStillPath = model.episodeStillPath
        self.lastWatched = model.lastWatched
        self.isCompleted = model.isCompleted
    }
}

struct BackupWatchlistItemDTO: Codable, Equatable, Sendable {
    let tmdbId: Int
    let mediaType: String
    let title: String
    let posterPath: String?
    let backdropPath: String?
    let addedDate: Date

    @MainActor
    init(from model: WatchlistItem) {
        self.tmdbId = model.tmdbId
        self.mediaType = model.mediaType
        self.title = model.title
        self.posterPath = model.posterPath
        self.backdropPath = model.backdropPath
        self.addedDate = model.addedDate
    }
}

struct BackupCustomArtworkDTO: Codable, Equatable, Sendable {
    let key: String
    let tmdbId: Int
    let mediaType: String
    let customPosterPath: String?
    let customBackdropPath: String?
    let customLogoPath: String?
    let multipleArtworkEnabled: Bool
    let rotationPosters: [String]
    let rotationBackdrops: [String]
    let updatedAt: Date

    @MainActor
    init(from model: CustomArtwork) {
        self.key = model.key
        self.tmdbId = model.tmdbId
        self.mediaType = model.mediaType
        self.customPosterPath = model.customPosterPath
        self.customBackdropPath = model.customBackdropPath
        self.customLogoPath = model.customLogoPath
        self.multipleArtworkEnabled = model.multipleArtworkEnabled
        self.rotationPosters = model.rotationPosters
        self.rotationBackdrops = model.rotationBackdrops
        self.updatedAt = model.updatedAt
    }
}

struct AuraBackupSnapshot: Codable, Sendable {
    static let currentSchemaVersion = 1

    let schemaVersion: Int
    let exportedAt: Date
    let appVersion: String
    let settings: BackupAppSettingsDTO?
    let watchHistory: [BackupWatchHistoryDTO]
    let watchlist: [BackupWatchlistItemDTO]
    let customArtwork: [BackupCustomArtworkDTO]
    let installedAddons: [InstalledJSONAddon]
    let hasManagedAddons: Bool
    let homeCatalogLayout: [HomeCatalogRowConfig]
    let subtitleSyncOffsets: [String: StoredSyncOffsetEntry]
    let globalPreferredAudioLanguage: String?
    let recentSearches: [String]
    let watchedEpisodesBySeries: [String: [String]]
    let seriesPreferencesBySeries: [String: SeriesPlaybackPreference]
}

// MARK: - Backup Errors & Summary

enum AuraBackupError: LocalizedError {
    case emptyPayload
    case invalidJSON
    case missingSchemaVersion
    case unsupportedSchemaVersion(Int)
    case missingBackupSections
    case invalidBackupURL
    case downloadFailed(String)

    var errorDescription: String? {
        switch self {
        case .emptyPayload:
            return "Backup file is empty."
        case .invalidJSON:
            return "The backup payload is not valid AuraTV JSON."
        case .missingSchemaVersion:
            return "Backup is missing schemaVersion."
        case .unsupportedSchemaVersion(let ver):
            return "Unsupported backup schemaVersion \(ver)."
        case .missingBackupSections:
            return "JSON does not contain valid AuraTV backup data."
        case .invalidBackupURL:
            return "Please enter a valid https:// .json URL."
        case .downloadFailed(let detail):
            return "Failed to fetch backup: \(detail)"
        }
    }
}

struct AuraBackupRestoreSummary: Sendable {
    let historyCount: Int
    let watchlistCount: Int
    let artworkCount: Int
    let addonCount: Int
    let layoutRowCount: Int

    var conciseDescription: String {
        "Restored \(addonCount) addon(s), \(historyCount) history, \(watchlistCount) watchlist, \(layoutRowCount) Home row(s)."
    }
}

// MARK: - Backup & Restore Service

enum AuraBackupService {
    nonisolated static let maxBackupBytes: Int = 10 * 1024 * 1024

    nonisolated static func encodeSnapshot(_ snapshot: AuraBackupSnapshot) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(snapshot)
    }

    nonisolated static func decodeAndValidate(_ data: Data) throws -> AuraBackupSnapshot {
        guard !data.isEmpty else {
            throw AuraBackupError.emptyPayload
        }
        guard data.count <= maxBackupBytes else {
            throw AuraBackupError.downloadFailed("Backup exceeds maximum allowed size (\(maxBackupBytes / (1024 * 1024)) MB).")
        }
        guard let root = try? JSONSerialization.jsonObject(with: data, options: []) as? [String: Any] else {
            throw AuraBackupError.invalidJSON
        }
        guard let version = root["schemaVersion"] as? Int else {
            throw AuraBackupError.missingSchemaVersion
        }
        guard (1...AuraBackupSnapshot.currentSchemaVersion).contains(version) else {
            throw AuraBackupError.unsupportedSchemaVersion(version)
        }

        let expectedSectionKeys = [
            "settings",
            "watchHistory",
            "watchlist",
            "customArtwork",
            "installedAddons",
            "homeCatalogLayout",
            "subtitleSyncOffsets",
            "recentSearches",
            "watchedEpisodesBySeries",
            "seriesPreferencesBySeries"
        ]
        guard expectedSectionKeys.contains(where: { root[$0] != nil }) else {
            throw AuraBackupError.missingBackupSections
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let snapshot = try? decoder.decode(AuraBackupSnapshot.self, from: data) else {
            throw AuraBackupError.invalidJSON
        }
        return snapshot
    }

    @MainActor
    static func createSnapshot(
        context: ModelContext,
        defaults: UserDefaults = .standard,
        includeCredentials: Bool = false,
        credentialStore: AuraCredentialStorage = AuraKeychainStore.shared
    ) -> AuraBackupSnapshot {
        let settingsDTO = (try? context.fetch(FetchDescriptor<AppSettings>()).first).map {
            BackupAppSettingsDTO(
                from: $0,
                includeCredentials: includeCredentials,
                credentialStore: credentialStore
            )
        }

        let historyDTOs = ((try? context.fetch(FetchDescriptor<WatchHistory>(
            sortBy: [SortDescriptor(\.lastWatched, order: .reverse)]
        ))) ?? []).map { BackupWatchHistoryDTO(from: $0) }

        let watchlistDTOs = ((try? context.fetch(FetchDescriptor<WatchlistItem>(
            sortBy: [SortDescriptor(\.addedDate, order: .reverse)]
        ))) ?? []).map { BackupWatchlistItemDTO(from: $0) }

        let artworkDTOs = ((try? context.fetch(FetchDescriptor<CustomArtwork>())) ?? []).map {
            BackupCustomArtworkDTO(from: $0)
        }

        let installedAddons: [InstalledJSONAddon]
        let hasManagedAddons: Bool
        if includeCredentials {
            let loadedAddons: [InstalledJSONAddon] = {
                if let data = defaults.data(forKey: AIOStreamsService.installedAddonsDefaultsKey),
                   let decoded = try? JSONDecoder().decode([InstalledJSONAddon].self, from: data) {
                    return decoded
                }
                if defaults === UserDefaults.standard {
                    return AIOStreamsService.shared.installedAddons
                }
                return []
            }()
            installedAddons = loadedAddons
            hasManagedAddons = defaults.bool(forKey: AIOStreamsService.managedAddonsFlagKey) || !loadedAddons.isEmpty
        } else {
            // Manifest URLs frequently embed Debrid/service credentials inside their URL paths;
            // omit them from credential-redacted backups.
            installedAddons = []
            hasManagedAddons = false
        }

        let homeLayout = HomeCatalogRowConfig.load(from: defaults)

        let syncOffsets: [String: StoredSyncOffsetEntry] = {
            guard let data = defaults.data(forKey: SubtitleSyncOffsetStore.defaultsKey),
                  let decoded = try? JSONDecoder().decode([String: StoredSyncOffsetEntry].self, from: data) else {
                return [:]
            }
            return decoded
        }()

        let globalAudio = defaults.string(forKey: SeriesPlaybackPreferencesStore.globalAudioKey)
        let recentSearches = defaults.stringArray(forKey: RecentSearchStore.storageKey) ?? []

        var watchedEpisodes: [String: [String]] = [:]
        var seriesPrefs: [String: SeriesPlaybackPreference] = [:]

        for (key, value) in defaults.dictionaryRepresentation() {
            if key.hasPrefix(EpisodeWatchedStore.keyPrefix), let arr = value as? [String] {
                let seriesKey = String(key.dropFirst(EpisodeWatchedStore.keyPrefix.count))
                watchedEpisodes[seriesKey] = arr
            } else if key.hasPrefix(SeriesPlaybackPreferencesStore.seriesKeyPrefix),
                      let data = value as? Data,
                      let pref = try? JSONDecoder().decode(SeriesPlaybackPreference.self, from: data) {
                let seriesKey = String(key.dropFirst(SeriesPlaybackPreferencesStore.seriesKeyPrefix.count))
                seriesPrefs[seriesKey] = pref
            }
        }

        let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"

        return AuraBackupSnapshot(
            schemaVersion: AuraBackupSnapshot.currentSchemaVersion,
            exportedAt: Date(),
            appVersion: appVersion,
            settings: settingsDTO,
            watchHistory: historyDTOs,
            watchlist: watchlistDTOs,
            customArtwork: artworkDTOs,
            installedAddons: installedAddons,
            hasManagedAddons: hasManagedAddons,
            homeCatalogLayout: homeLayout,
            subtitleSyncOffsets: syncOffsets,
            globalPreferredAudioLanguage: globalAudio,
            recentSearches: recentSearches,
            watchedEpisodesBySeries: watchedEpisodes,
            seriesPreferencesBySeries: seriesPrefs
        )
    }

    @MainActor
    static func exportJSONData(
        context: ModelContext,
        defaults: UserDefaults = .standard,
        includeCredentials: Bool = false,
        credentialStore: AuraCredentialStorage = AuraKeychainStore.shared
    ) throws -> Data {
        let snapshot = createSnapshot(
            context: context,
            defaults: defaults,
            includeCredentials: includeCredentials,
            credentialStore: credentialStore
        )
        return try encodeSnapshot(snapshot)
    }

    @MainActor
    @discardableResult
    static func restoreSnapshot(
        _ snapshot: AuraBackupSnapshot,
        context: ModelContext,
        defaults: UserDefaults = .standard,
        syncRuntimeSingletons: Bool = true,
        credentialStore: AuraCredentialStorage = AuraKeychainStore.shared
    ) throws -> AuraBackupRestoreSummary {
        // 1. Restore SwiftData entities first and save atomically before mutating UserDefaults.
        let existingSettings = try context.fetch(FetchDescriptor<AppSettings>())
        let targetSettings: AppSettings
        if let first = existingSettings.first {
            targetSettings = first
        } else {
            targetSettings = AppSettings()
        }
        let isRedactedAddonSection = !snapshot.hasManagedAddons && snapshot.installedAddons.isEmpty
        if let dto = snapshot.settings {
            guard dto.apply(
                to: targetSettings,
                credentialStore: credentialStore,
                preserveExistingManifestsWhenEmpty: isRedactedAddonSection
            ) else { throw AuraCredentialError.unavailable }
        }
        if existingSettings.isEmpty { context.insert(targetSettings) }

        let oldHistory = try context.fetch(FetchDescriptor<WatchHistory>())
        for item in oldHistory { context.delete(item) }
        for dto in snapshot.watchHistory {
            context.insert(
                WatchHistory(
                    tmdbId: dto.tmdbId,
                    mediaType: dto.mediaType,
                    title: dto.title,
                    posterPath: dto.posterPath,
                    backdropPath: dto.backdropPath,
                    currentTime: dto.currentTime,
                    totalDuration: dto.totalDuration,
                    seasonNumber: dto.seasonNumber,
                    episodeNumber: dto.episodeNumber,
                    episodeTitle: dto.episodeTitle,
                    episodeStillPath: dto.episodeStillPath,
                    lastWatched: dto.lastWatched,
                    isCompleted: dto.isCompleted
                )
            )
        }

        let oldWatchlist = try context.fetch(FetchDescriptor<WatchlistItem>())
        for item in oldWatchlist { context.delete(item) }
        for dto in snapshot.watchlist {
            context.insert(
                WatchlistItem(
                    tmdbId: dto.tmdbId,
                    mediaType: dto.mediaType,
                    title: dto.title,
                    posterPath: dto.posterPath,
                    backdropPath: dto.backdropPath,
                    addedDate: dto.addedDate
                )
            )
        }

        let oldArtwork = try context.fetch(FetchDescriptor<CustomArtwork>())
        for item in oldArtwork { context.delete(item) }
        for dto in snapshot.customArtwork {
            let model = CustomArtwork(
                key: dto.key,
                tmdbId: dto.tmdbId,
                mediaType: dto.mediaType,
                customPosterPath: dto.customPosterPath,
                customBackdropPath: dto.customBackdropPath,
                customLogoPath: dto.customLogoPath,
                updatedAt: dto.updatedAt
            )
            model.multipleArtworkEnabled = dto.multipleArtworkEnabled
            model.rotationPosters = dto.rotationPosters
            model.rotationBackdrops = dto.rotationBackdrops
            context.insert(model)
        }

        try context.save()

        // 2. Restore UserDefaults keys (preserve existing addons when restoring a credential-redacted backup).
        if !isRedactedAddonSection {
            defaults.set(snapshot.hasManagedAddons || !snapshot.installedAddons.isEmpty, forKey: AIOStreamsService.managedAddonsFlagKey)
            if let addonsData = try? JSONEncoder().encode(snapshot.installedAddons) {
                defaults.set(addonsData, forKey: AIOStreamsService.installedAddonsDefaultsKey)
            } else {
                defaults.removeObject(forKey: AIOStreamsService.installedAddonsDefaultsKey)
            }
        }

        let resolvedLayoutToSave: [HomeCatalogRowConfig]
        if !snapshot.homeCatalogLayout.isEmpty {
            resolvedLayoutToSave = snapshot.homeCatalogLayout
            if snapshot.settings != nil {
                targetSettings.showHomeTVShowsRow = HomeCatalogRowConfig.isBuiltInRowVisible(
                    HomeCatalogRowConfig.tvShowsID,
                    in: snapshot.homeCatalogLayout
                )
                targetSettings.showHomeMoviesRow = HomeCatalogRowConfig.isBuiltInRowVisible(
                    HomeCatalogRowConfig.moviesID,
                    in: snapshot.homeCatalogLayout
                )
                targetSettings.homeRowOrder = snapshot.homeCatalogLayout.map(\.id)
                try? context.save()
            }
        } else if !targetSettings.showHomeTVShowsRow
                    || !targetSettings.showHomeMoviesRow
                    || !targetSettings.homeRowOrder.isEmpty {
            resolvedLayoutToSave = HomeCatalogRowConfig.applyingPreferences(
                showTVShows: targetSettings.showHomeTVShowsRow,
                showMovies: targetSettings.showHomeMoviesRow,
                orderedIds: targetSettings.homeRowOrder,
                to: HomeCatalogRowConfig.defaultRows(from: HomeCatalogRowConfig.builtInDescriptors)
            )
        } else {
            resolvedLayoutToSave = []
        }

        HomeCatalogRowConfig.save(resolvedLayoutToSave, to: defaults)

        if snapshot.subtitleSyncOffsets.isEmpty {
            defaults.removeObject(forKey: SubtitleSyncOffsetStore.defaultsKey)
        } else if let offsetData = try? JSONEncoder().encode(snapshot.subtitleSyncOffsets) {
            defaults.set(offsetData, forKey: SubtitleSyncOffsetStore.defaultsKey)
        }

        if let globalAudio = snapshot.globalPreferredAudioLanguage, !globalAudio.isEmpty {
            defaults.set(globalAudio, forKey: SeriesPlaybackPreferencesStore.globalAudioKey)
        } else {
            defaults.removeObject(forKey: SeriesPlaybackPreferencesStore.globalAudioKey)
        }

        if snapshot.recentSearches.isEmpty {
            defaults.removeObject(forKey: RecentSearchStore.storageKey)
        } else {
            defaults.set(snapshot.recentSearches, forKey: RecentSearchStore.storageKey)
        }

        for key in defaults.dictionaryRepresentation().keys where
            key.hasPrefix(EpisodeWatchedStore.keyPrefix) || key.hasPrefix(SeriesPlaybackPreferencesStore.seriesKeyPrefix) {
            defaults.removeObject(forKey: key)
        }

        for (seriesKey, tokens) in snapshot.watchedEpisodesBySeries {
            defaults.set(tokens, forKey: "\(EpisodeWatchedStore.keyPrefix)\(seriesKey)")
        }
        for (seriesKey, pref) in snapshot.seriesPreferencesBySeries {
            if let data = try? JSONEncoder().encode(pref) {
                defaults.set(data, forKey: "\(SeriesPlaybackPreferencesStore.seriesKeyPrefix)\(seriesKey)")
            }
        }

        // 3. Synchronize runtime singletons when restoring live app storage.
        if syncRuntimeSingletons {
            let credentials = AuraKeychainStore.loadCredentials(for: targetSettings, store: credentialStore)
            TMDBService.shared.apiKey = credentials.tmdbApiKey
            MDBListService.shared.apiKey = credentials.mdblistApiKey
            OMDbSeasonRatingsService.shared.apiKey = credentials.omdbApiKey
            SubtitleService.shared.subdlApiKey = credentials.subdlApiKey
            SubtitleService.shared.openSubtitlesApiKey = credentials.openSubtitlesApiKey
            AIOStreamsService.shared.reloadFromPersistedDefaults()
            HomeCatalogLayoutStore.shared.applyRestoredLayout(resolvedLayoutToSave, defaults: defaults)
        }

        return AuraBackupRestoreSummary(
            historyCount: snapshot.watchHistory.count,
            watchlistCount: snapshot.watchlist.count,
            artworkCount: snapshot.customArtwork.count,
            addonCount: snapshot.installedAddons.count,
            layoutRowCount: snapshot.homeCatalogLayout.count
        )
    }

    @MainActor
    static func restoreFromBackupURL(
        _ rawURL: String,
        context: ModelContext,
        defaults: UserDefaults = .standard,
        session: URLSession = .shared
    ) async throws -> AuraBackupRestoreSummary {
        guard let url = AIOStreamsService.validatedStrictJSONURL(from: rawURL),
              url.scheme?.lowercased() == "https" else {
            throw AuraBackupError.invalidBackupURL
        }

        let data: Data
        do {
            data = try await SubtitleService.downloadBoundedData(
                for: URLRequest(url: url),
                using: session,
                maxBytes: maxBackupBytes
            )
        } catch let sizeErr as SubtitleService.SubtitleLoadError {
            throw AuraBackupError.downloadFailed(sizeErr.localizedDescription)
        } catch {
            throw AuraBackupError.downloadFailed(error.localizedDescription)
        }

        let snapshot = try await AuraBackgroundWork.run(priority: .userInitiated) {
            try AuraBackupService.decodeAndValidate(data)
        }

        return try restoreSnapshot(snapshot, context: context, defaults: defaults)
    }

    /// Snapshots SwiftData models on `@MainActor`, then runs JSON serialization off `@MainActor`.
    @MainActor
    static func exportJSONDataAsync(
        context: ModelContext,
        defaults: UserDefaults = .standard,
        includeCredentials: Bool = false,
        credentialStore: AuraCredentialStorage = AuraKeychainStore.shared
    ) async throws -> Data {
        let snapshot = createSnapshot(
            context: context,
            defaults: defaults,
            includeCredentials: includeCredentials,
            credentialStore: credentialStore
        )
        return try await AuraBackgroundWork.run(priority: .userInitiated) {
            try AuraBackupService.encodeSnapshot(snapshot)
        }
    }
}
