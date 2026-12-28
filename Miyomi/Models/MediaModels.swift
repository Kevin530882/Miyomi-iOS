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

struct MediaItem: Identifiable, Codable, Hashable {
    let id: String
    let title: String
    let sourceId: String
    let kind: MediaKind
    let coverURL: URL?
    let categories: [String]
}

struct ExtensionManifest: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let version: String
    let kind: MediaKind
    let language: String
    let isNSFW: Bool
}

struct UpdateEntry: Identifiable, Codable, Hashable {
    let id: String
    let mediaTitle: String
    let itemTitle: String
    let kind: MediaKind
    let date: Date
}
