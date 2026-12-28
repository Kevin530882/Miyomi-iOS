import Foundation

enum MediaKind: String, Codable, Hashable, CaseIterable, Identifiable {
    case video
    case comic

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .video: return "Videos"
        case .comic: return "Comics"
        }
    }
}

enum MediaStatus: String, Codable, Hashable, CaseIterable {
    case unknown
    case ongoing
    case completed
    case licensed
    case hiatus
    case cancelled

    var displayName: String {
        switch self {
        case .unknown: return "Unknown"
        case .ongoing: return "Ongoing"
        case .completed: return "Completed"
        case .licensed: return "Licensed"
        case .hiatus: return "On Hiatus"
        case .cancelled: return "Cancelled"
        }
    }
}

enum VideoFetchType: String, Codable, Hashable {
    case episodes
    case seasons
}

struct LibraryCategory: Identifiable, Codable, Hashable {
    let id: Int64
    var name: String
    var kind: MediaKind
    var sortOrder: Int
}

struct MediaIdentity: Hashable, Codable {
    let sourceId: String
    let url: String
}

struct MediaItem: Identifiable, Codable, Hashable {
    var id: Int64
    var sourceId: String
    var url: String
    var title: String
    var kind: MediaKind
    var author: String
    var artist: String
    var summary: String
    var status: MediaStatus
    var genres: [String]
    var coverURL: URL?
    var customCoverPath: String?
    var inLibrary: Bool
    var categoryIds: [Int64]
    var fetchType: VideoFetchType
    var parentUrl: String?
    var seasonOrder: Int
    var displayFlags: Int64
    var lastUpdated: Date?
    var lastFetched: Date?
    var createdAt: Date

    var identity: MediaIdentity {
        MediaIdentity(sourceId: sourceId, url: url)
    }

    var effectiveRemoteCover: URL? { coverURL }
}

struct EpisodeItem: Identifiable, Codable, Hashable {
    var id: Int64
    var mediaId: Int64
    var url: String
    var name: String
    var seasonNumber: Int?
    var episodeNumber: Double?
    var server: String
    var uploadDate: Date?
    var dateFetched: Date
    var watched: Bool
    var positionMs: Int64
    var durationMs: Int64
    var viewingTimeMs: Int64
    var bookmarked: Bool
    var localFilePath: String?
    var lastWatchedAt: Date?

    var progressFraction: Double {
        guard durationMs > 0 else { return watched ? 1.0 : 0.0 }
        return min(1.0, max(0.0, Double(positionMs) / Double(durationMs)))
    }
}

struct ChapterItem: Identifiable, Codable, Hashable {
    var id: Int64
    var mediaId: Int64
    var url: String
    var name: String
    var chapterNumber: Double?
    var scanlator: String
    var uploadDate: Date?
    var dateFetched: Date
    var read: Bool
    var lastPageRead: Int
    var pageCount: Int
    var bookmarked: Bool
    var localArchivePath: String?
    var lastReadAt: Date?
}

struct VideoStream: Identifiable, Codable, Hashable {
    let id: String
    let label: String
    let url: URL
    let quality: String
    let headers: [String: String]
    let subtitles: [SubtitleTrack]
    let isHLS: Bool

    init(
        id: String = UUID().uuidString,
        label: String,
        url: URL,
        quality: String = "Auto",
        headers: [String: String] = [:],
        subtitles: [SubtitleTrack] = [],
        isHLS: Bool? = nil
    ) {
        self.id = id
        self.label = label
        self.url = url
        self.quality = quality
        self.headers = headers
        self.subtitles = subtitles
        self.isHLS = isHLS ?? (url.pathExtension.lowercased() == "m3u8")
    }
}

struct SubtitleTrack: Identifiable, Codable, Hashable {
    let id: String
    let language: String
    let label: String
    let url: URL

    init(id: String = UUID().uuidString, language: String, label: String, url: URL) {
        self.id = id
        self.language = language
        self.label = label
        self.url = url
    }
}

struct ExtensionRepo: Identifiable, Codable, Hashable {
    var id: String { indexUrl }
    var indexUrl: String
    var baseUrl: String
    var name: String
    var signingKey: String
    var website: String
    var kind: MediaKind
    var lastRefreshed: Date?
}

struct ExtensionEntry: Identifiable, Codable, Hashable {
    var id: String { pkg }
    var pkg: String
    var name: String
    var version: String
    var versionCode: Int
    var libVersion: Double
    var kind: MediaKind
    var language: String
    var isNSFW: Bool
    var repoUrl: String?
    var scriptUrl: String?
    var iconUrl: String?
    var sha256: String?
    var baseUrl: String?
    var installed: Bool
    var enabled: Bool
    var pinned: Bool
    var hidden: Bool
    var scriptCode: String?
    var loadError: String?
    var updateVersion: String?
    var updateVersionCode: Int?
    var updateScriptUrl: String?

    var hasCompatibleUpdate: Bool {
        guard installed, loadError == nil, let updateVersionCode else { return false }
        return updateVersionCode > versionCode
    }
}

struct CatalogPage: Codable, Hashable {
    let items: [MediaItem]
    let hasNextPage: Bool
}

struct UpdateEntry: Identifiable, Codable, Hashable {
    let id: String
    let mediaId: Int64
    let itemId: Int64
    let mediaTitle: String
    let itemTitle: String
    let coverURL: URL?
    let customCoverPath: String?
    let kind: MediaKind
    let date: Date
    let isCompleted: Bool
}

struct HistoryEntry: Identifiable, Codable, Hashable {
    let id: Int64
    let mediaId: Int64
    let itemId: Int64
    let mediaTitle: String
    let itemTitle: String
    let coverURL: URL?
    let customCoverPath: String?
    let kind: MediaKind
    let timestamp: Date
}

enum TrackerService: String, Codable, CaseIterable, Identifiable {
    case anilist
    case myAnimeList
    case shikimori

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .anilist: return "AniList"
        case .myAnimeList: return "MyAnimeList"
        case .shikimori: return "Shikimori"
        }
    }

    var systemImage: String {
        switch self {
        case .anilist: return "list.star"
        case .myAnimeList: return "list.bullet.rectangle"
        case .shikimori: return "sparkles"
        }
    }
}

enum TrackerStatus: String, Codable, CaseIterable, Identifiable {
    case watchingOrReading = "IN_PROGRESS"
    case completed = "COMPLETED"
    case onHold = "ON_HOLD"
    case dropped = "DROPPED"
    case planToWatchOrRead = "PLANNING"

    var id: String { rawValue }

    func label(for kind: MediaKind) -> String {
        switch self {
        case .watchingOrReading: return kind == .video ? "Watching" : "Reading"
        case .completed: return "Completed"
        case .onHold: return "On Hold"
        case .dropped: return "Dropped"
        case .planToWatchOrRead: return kind == .video ? "Plan to Watch" : "Plan to Read"
        }
    }
}

struct TrackerSearchResult: Identifiable, Codable, Hashable {
    let id: String
    let service: TrackerService
    let title: String
    let totalUnits: Int
    let coverURL: URL?
    let statusText: String
}

struct TrackerLink: Identifiable, Codable, Hashable {
    var id: Int64
    var mediaId: Int64
    var service: TrackerService
    var remoteId: String
    var remoteTitle: String
    var progress: Int
    var totalUnits: Int
    var score: Double
    var status: TrackerStatus
    var lastSyncedAt: Date?
}

enum DownloadState: String, Codable, Hashable {
    case queued
    case downloading
    case paused
    case completed
    case failed
}

struct DownloadRecord: Identifiable, Codable, Hashable {
    var id: String
    var mediaId: Int64
    var itemId: Int64
    var kind: MediaKind
    var mediaTitle: String
    var itemTitle: String
    var sourceURL: String
    var localPath: String?
    var progress: Double
    var state: DownloadState
    var errorMessage: String?
    var createdAt: Date
}

enum ReadingMode: String, CaseIterable, Identifiable, Codable {
    case vertical
    case leftToRight
    case rightToLeft

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .vertical: return "Vertical (Webtoon)"
        case .leftToRight: return "Left to Right"
        case .rightToLeft: return "Right to Left (Manga)"
        }
    }
}

enum ReaderBackground: String, CaseIterable, Identifiable, Codable {
    case black
    case gray
    case white

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .black: return "Black"
        case .gray: return "Gray"
        case .white: return "White"
        }
    }
}

struct BackupPayload: Codable {
    var formatVersion: Int = 1
    var createdAt: Date = Date()
    var categories: [LibraryCategory]
    var mediaItems: [MediaItem]
    var episodes: [EpisodeItem]
    var chapters: [ChapterItem]
    var history: [HistoryEntry]
    var repos: [ExtensionRepo]
    var trackerLinks: [TrackerLink]
}

/// Minimal Android Miyomi backup video payload (field 200 JSON) for best-effort import.
struct AndroidVideoBackupPayload: Codable {
    struct AndroidCategory: Codable {
        var name: String?
    }
    struct AndroidEpisode: Codable {
        var url: String?
        var name: String?
        var seen: Bool?
        var positionMs: Int64?
        var durationMs: Int64?
        var viewingTimeMs: Int64?
    }
    struct AndroidTitle: Codable {
        var sourceId: String?
        var url: String?
        var title: String?
        var description: String?
        var author: String?
        var coverUrl: String?
        var genres: [String]?
        var categories: [String]?
        var episodes: [AndroidEpisode]?
    }
    struct AndroidRepo: Codable {
        var indexUrl: String?
        var name: String?
        var signingKey: String?
        var website: String?
    }

    var version: Int?
    var categories: [AndroidCategory]?
    var titles: [AndroidTitle]?
    var repositories: [AndroidRepo]?
}
