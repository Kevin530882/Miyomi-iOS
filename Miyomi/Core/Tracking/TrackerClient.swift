import Foundation

enum TrackerError: Error, LocalizedError {
    case notAuthenticated(TrackerService)
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .notAuthenticated(let service):
            return "Please sign in to \(service.displayName) in More → Trackers first."
        case .invalidResponse:
            return "Unexpected response from tracker API."
        }
    }
}

/// Real GraphQL/REST client for AniList, MyAnimeList, and Shikimori.
/// Access tokens are stored securely in the iOS Keychain via KeychainStore.
final class TrackerClient {
    static let shared = TrackerClient()

    func isLoggedIn(_ service: TrackerService) -> Bool {
        guard let token = KeychainStore.shared.token(for: service.rawValue) else { return false }
        return !token.isEmpty
    }

    func saveToken(_ token: String, for service: TrackerService) {
        KeychainStore.shared.setToken(token.trimmingCharacters(in: .whitespacesAndNewlines), for: service.rawValue)
    }

    func logout(_ service: TrackerService) {
        KeychainStore.shared.deleteToken(for: service.rawValue)
    }

    func search(service: TrackerService, query: String, kind: MediaKind) async throws -> [TrackerSearchResult] {
        guard let token = KeychainStore.shared.token(for: service.rawValue), !token.isEmpty else {
            throw TrackerError.notAuthenticated(service)
        }
        switch service {
        case .anilist:
            return try await searchAniList(token: token, query: query, kind: kind)
        case .myAnimeList:
            return try await searchMAL(token: token, query: query, kind: kind)
        case .shikimori:
            return try await searchShikimori(token: token, query: query, kind: kind)
        }
    }

    func updateProgress(link: TrackerLink, kind: MediaKind) async throws {
        guard let token = KeychainStore.shared.token(for: link.service.rawValue), !token.isEmpty else {
            throw TrackerError.notAuthenticated(link.service)
        }
        switch link.service {
        case .anilist:
            try await updateAniList(token: token, link: link)
        case .myAnimeList:
            try await updateMAL(token: token, link: link, kind: kind)
        case .shikimori:
            try await updateShikimori(token: token, link: link, kind: kind)
        }
    }

    // MARK: - AniList GraphQL

    private func searchAniList(token: String, query: String, kind: MediaKind) async throws -> [TrackerSearchResult] {
        let mediaType = kind == .video ? "ANIME" : "MANGA"
        let gql = """
        query ($search: String, $type: MediaType) {
          Page(perPage: 10) {
            media(search: $search, type: $type) {
              id
              title { romaji english }
              episodes
              chapters
              status
              coverImage { medium }
            }
          }
        }
        """
        let bodyDict: [String: Any] = [
            "query": gql,
            "variables": ["search": query, "type": mediaType]
        ]
        let body = try JSONSerialization.data(withJSONObject: bodyDict)
        let data = try await NetworkClient.shared.fetchData(
            from: URL(string: "https://graphql.anilist.co")!,
            method: "POST",
            headers: [
                "Authorization": "Bearer \(token)",
                "Content-Type": "application/json",
                "Accept": "application/json"
            ],
            body: body
        )
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let dataNode = root["data"] as? [String: Any],
              let page = dataNode["Page"] as? [String: Any],
              let media = page["media"] as? [[String: Any]] else {
            throw TrackerError.invalidResponse
        }
        return media.compactMap { row in
            guard let id = row["id"] else { return nil }
            let titles = row["title"] as? [String: String]
            let title = titles?["english"] ?? titles?["romaji"] ?? "Untitled"
            let units = (kind == .video ? row["episodes"] as? Int : row["chapters"] as? Int) ?? 0
            let cover = (row["coverImage"] as? [String: String])?["medium"].flatMap(URL.init(string:))
            return TrackerSearchResult(
                id: "\(id)",
                service: .anilist,
                title: title,
                totalUnits: units,
                coverURL: cover,
                statusText: row["status"] as? String ?? ""
            )
        }
    }

    private func updateAniList(token: String, link: TrackerLink) async throws {
        let gql = """
        mutation ($mediaId: Int, $progress: Int, $status: MediaListStatus, $score: Float) {
          SaveMediaListEntry(mediaId: $mediaId, progress: $progress, status: $status, score: $score) {
            id
            progress
          }
        }
        """
        let status: String
        switch link.status {
        case .watchingOrReading: status = "CURRENT"
        case .completed: status = "COMPLETED"
        case .onHold: status = "PAUSED"
        case .dropped: status = "DROPPED"
        case .planToWatchOrRead: status = "PLANNING"
        }
        let bodyDict: [String: Any] = [
            "query": gql,
            "variables": [
                "mediaId": Int(link.remoteId) ?? 0,
                "progress": link.progress,
                "status": status,
                "score": link.score
            ]
        ]
        let body = try JSONSerialization.data(withJSONObject: bodyDict)
        _ = try await NetworkClient.shared.fetchData(
            from: URL(string: "https://graphql.anilist.co")!,
            method: "POST",
            headers: [
                "Authorization": "Bearer \(token)",
                "Content-Type": "application/json"
            ],
            body: body
        )
    }

    // MARK: - MyAnimeList v2 REST

    private func searchMAL(token: String, query: String, kind: MediaKind) async throws -> [TrackerSearchResult] {
        let segment = kind == .video ? "anime" : "manga"
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        let field = kind == .video ? "num_episodes" : "num_chapters"
        let url = URL(string: "https://api.myanimelist.net/v2/\(segment)?q=\(encoded)&limit=10&fields=\(field),status,main_picture")!
        let data = try await NetworkClient.shared.fetchData(
            from: url,
            headers: ["Authorization": "Bearer \(token)"]
        )
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = root["data"] as? [[String: Any]] else {
            throw TrackerError.invalidResponse
        }
        return list.compactMap { entry in
            guard let node = entry["node"] as? [String: Any],
                  let id = node["id"] else { return nil }
            let cover = (node["main_picture"] as? [String: String])?["medium"].flatMap(URL.init(string:))
            return TrackerSearchResult(
                id: "\(id)",
                service: .myAnimeList,
                title: node["title"] as? String ?? "Untitled",
                totalUnits: node[field] as? Int ?? 0,
                coverURL: cover,
                statusText: node["status"] as? String ?? ""
            )
        }
    }

    private func updateMAL(token: String, link: TrackerLink, kind: MediaKind) async throws {
        let segment = kind == .video ? "anime" : "manga"
        let progressKey = kind == .video ? "num_watched_episodes" : "num_chapters_read"
        let status: String
        switch link.status {
        case .watchingOrReading: status = kind == .video ? "watching" : "reading"
        case .completed: status = "completed"
        case .onHold: status = "on_hold"
        case .dropped: status = "dropped"
        case .planToWatchOrRead: status = kind == .video ? "plan_to_watch" : "plan_to_read"
        }
        let bodyString = "status=\(status)&\(progressKey)=\(link.progress)&score=\(Int(link.score.rounded()))"
        let url = URL(string: "https://api.myanimelist.net/v2/\(segment)/\(link.remoteId)/my_list_status")!
        _ = try await NetworkClient.shared.fetchData(
            from: url,
            method: "PATCH",
            headers: [
                "Authorization": "Bearer \(token)",
                "Content-Type": "application/x-www-form-urlencoded"
            ],
            body: bodyString.data(using: .utf8)
        )
    }

    // MARK: - Shikimori GraphQL

    private func searchShikimori(token: String, query: String, kind: MediaKind) async throws -> [TrackerSearchResult] {
        let field = kind == .video ? "animes" : "mangas"
        let countField = kind == .video ? "episodes" : "chapters"
        let gql = """
        query ($search: String) {
          \(field)(search: $search, limit: 10) {
            id
            name
            \(countField)
            status
            poster { mainUrl }
          }
        }
        """
        let bodyDict: [String: Any] = ["query": gql, "variables": ["search": query]]
        let body = try JSONSerialization.data(withJSONObject: bodyDict)
        let data = try await NetworkClient.shared.fetchData(
            from: URL(string: "https://shikimori.io/api/graphql")!,
            method: "POST",
            headers: [
                "Authorization": "Bearer \(token)",
                "Content-Type": "application/json"
            ],
            body: body
        )
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let dataNode = root["data"] as? [String: Any],
              let list = dataNode[field] as? [[String: Any]] else {
            throw TrackerError.invalidResponse
        }
        return list.compactMap { row in
            guard let id = row["id"] else { return nil }
            let cover = (row["poster"] as? [String: String])?["mainUrl"].flatMap(URL.init(string:))
            return TrackerSearchResult(
                id: "\(id)",
                service: .shikimori,
                title: row["name"] as? String ?? "Untitled",
                totalUnits: row[countField] as? Int ?? 0,
                coverURL: cover,
                statusText: row["status"] as? String ?? ""
            )
        }
    }

    private func updateShikimori(token: String, link: TrackerLink, kind: MediaKind) async throws {
        let targetType = kind == .video ? "Anime" : "Manga"
        let status: String
        switch link.status {
        case .watchingOrReading: status = "watching"
        case .completed: status = "completed"
        case .onHold: status = "on_hold"
        case .dropped: status = "dropped"
        case .planToWatchOrRead: status = "planned"
        }
        let payload: [String: Any] = [
            "user_rate": [
                "target_id": Int(link.remoteId) ?? 0,
                "target_type": targetType,
                "episodes": kind == .video ? link.progress : 0,
                "chapters": kind == .comic ? link.progress : 0,
                "status": status,
                "score": Int(link.score.rounded())
            ]
        ]
        let body = try JSONSerialization.data(withJSONObject: payload)
        _ = try await NetworkClient.shared.fetchData(
            from: URL(string: "https://shikimori.io/api/v2/user_rates")!,
            method: "POST",
            headers: [
                "Authorization": "Bearer \(token)",
                "Content-Type": "application/json"
            ],
            body: body
        )
    }
}
