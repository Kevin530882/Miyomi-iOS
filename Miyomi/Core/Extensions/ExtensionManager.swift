import Foundation

enum ExtensionRepoError: Error, LocalizedError {
    case duplicateRepository
    case invalidIndex(String)
    case emptyRepository
    case wrongMediaKind(actual: MediaKind)
    case signingKeyMismatch(expected: String, actual: String)
    case hashMismatch
    case invalidURL

    var errorDescription: String? {
        switch self {
        case .duplicateRepository:
            return "This repository is already added."
        case .invalidIndex(let detail):
            return "Invalid repository index: \(detail)"
        case .emptyRepository:
            return "Repository index contained no compatible extensions."
        case .wrongMediaKind(let actual):
            return "This repository contains \(actual.displayName.lowercased()) extensions instead."
        case .signingKeyMismatch(let expected, let actual):
            return "Repository signing key changed (expected \(expected.prefix(10))..., got \(actual.prefix(10))...)."
        case .hashMismatch:
            return "Downloaded extension script failed SHA-256 verification."
        case .invalidURL:
            return "Please enter a valid HTTPS repository URL."
        }
    }
}

struct RepoIndexDocument: Codable {
    struct Meta: Codable {
        var name: String?
        var signingKey: String?
        var website: String?
    }
    struct Entry: Codable {
        var pkg: String
        var sourceId: String?
        var name: String
        var version: String
        var versionCode: Int?
        var libVersion: Double?
        var kind: String?
        var language: String?
        var nsfw: Int?
        var scriptUrl: String?
        var iconUrl: String?
        var sha256: String?
        var baseUrl: String?
    }

    var meta: Meta?
    var extensions: [Entry]
}

enum ExtensionManager {
    /// Normalizes full index URLs, raw base URLs, and GitHub repo/tree URLs
    /// (matching Miyomi Round 4 section 15.2).
    static func normalizeRepoURLs(_ rawInput: String) throws -> (indexUrl: String, baseUrl: String) {
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let initial = URL(string: trimmed),
              let scheme = initial.scheme?.lowercased(), scheme == "https" || scheme == "http" else {
            throw ExtensionRepoError.invalidURL
        }

        var normalized = NetworkClient.normalizeGitHubRawURL(trimmed)

        // Convert github.com/{owner}/{repo} or /tree/{branch} to raw index.json URL.
        if let url = URL(string: normalized), url.host?.lowercased() == "github.com" {
            let parts = url.pathComponents.filter { $0 != "/" }
            if parts.count == 2 {
                let owner = parts[0]
                let repo = parts[1].replacingOccurrences(of: ".git", with: "")
                normalized = "https://raw.githubusercontent.com/\(owner)/\(repo)/main/index.json"
            } else if parts.count >= 4 && parts[2] == "tree" {
                let owner = parts[0]
                let repo = parts[1]
                let branch = parts.dropFirst(3).joined(separator: "/")
                normalized = "https://raw.githubusercontent.com/\(owner)/\(repo)/\(branch)/index.json"
            }
        }

        while normalized.hasSuffix("/") {
            normalized.removeLast()
        }

        if normalized.hasSuffix(".json") {
            let base = parentURLString(normalized)
            return (normalized, base)
        } else {
            return ("\(normalized)/index.json", normalized)
        }
    }

    private static func parentURLString(_ urlString: String) -> String {
        guard let slash = urlString.lastIndex(of: "/") else { return urlString }
        return String(urlString[..<slash])
    }

    static func fetchRepository(
        rawURL: String,
        expectedKind: MediaKind
    ) async throws -> (repo: ExtensionRepo, entries: [ExtensionEntry]) {
        let urls = try normalizeRepoURLs(rawURL)
        guard let indexURL = URL(string: urls.indexUrl) else {
            throw ExtensionRepoError.invalidURL
        }
        let data = try await NetworkClient.shared.fetchData(from: indexURL)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            // Also tolerate plain JSON arrays of entries.
            guard let array = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
                throw ExtensionRepoError.invalidIndex("Expected a JSON object or array.")
            }
            return try buildResult(metaDict: [:], rawEntries: array, urls: urls, expectedKind: expectedKind)
        }

        let metaDict = (root["meta"] as? [String: Any]) ?? [:]
        let rawEntries = (root["extensions"] as? [[String: Any]]) ?? []
        return try buildResult(metaDict: metaDict, rawEntries: rawEntries, urls: urls, expectedKind: expectedKind)
    }

    private static func buildResult(
        metaDict: [String: Any],
        rawEntries: [[String: Any]],
        urls: (indexUrl: String, baseUrl: String),
        expectedKind: MediaKind
    ) throws -> (repo: ExtensionRepo, entries: [ExtensionEntry]) {
        var parsed: [ExtensionEntry] = []
        var sawVideo = false
        var sawComic = false

        // Decode entry-by-entry so one malformed entry never breaks the entire repo (Round 4/5).
        for dict in rawEntries {
            guard let pkg = dict["pkg"] as? String, !pkg.isEmpty,
                  let name = dict["name"] as? String, !name.isEmpty,
                  let version = dict["version"] as? String else {
                continue
            }
            if let sourceId = dict["sourceId"] as? String {
                guard sourceId.range(of: #"^[1-9][0-9]*$"#, options: .regularExpression) != nil,
                      let numeric = Int64(sourceId), numeric > 0,
                      (dict["apiVersion"] as? Int) == 1,
                      let hash = dict["sha256"] as? String,
                      hash.range(of: #"^[a-f0-9]{64}$"#, options: .regularExpression) != nil,
                      let version = dict["versionCode"] as? Int, version > 0,
                      URL(string: urls.indexUrl)?.scheme == "https",
                      let script = dict["scriptUrl"] as? String, !script.isEmpty else { continue }
            }
            let kindRaw = (dict["kind"] as? String)?.lowercased()
            let inferredKind: MediaKind
            if kindRaw == "video" || kindRaw == "anime" || pkg.contains("animeextension") || pkg.contains(".video.") {
                inferredKind = .video
                sawVideo = true
            } else if kindRaw == "comic" || kindRaw == "manga" || pkg.contains(".extension.") {
                inferredKind = .comic
                sawComic = true
            } else {
                inferredKind = expectedKind
                if expectedKind == .video { sawVideo = true } else { sawComic = true }
            }

            guard inferredKind == expectedKind else { continue }

            let code = (dict["versionCode"] as? Int) ?? Int(version.filter(\.isNumber)) ?? 1
            let lib = (dict["libVersion"] as? Double) ?? 1.0
            let lang = (dict["language"] as? String) ?? "en"
            let nsfw = ((dict["nsfw"] as? Int) ?? 0) != 0
            let rawScript = dict["scriptUrl"] as? String
            let scriptUrl = rawScript.map { resolveURL($0, base: urls.baseUrl) }
            let rawIcon = dict["iconUrl"] as? String
            let iconUrl = rawIcon.map { resolveURL($0, base: urls.baseUrl) } ?? "\(urls.baseUrl)/icon/\(pkg).png"
            let sha256 = dict["sha256"] as? String
            let baseUrl = dict["baseUrl"] as? String

            parsed.append(
                ExtensionEntry(
                    pkg: pkg,
                    name: name,
                    version: version,
                    versionCode: code,
                    libVersion: lib,
                    kind: inferredKind,
                    language: lang,
                    isNSFW: nsfw,
                    repoUrl: urls.indexUrl,
                    scriptUrl: scriptUrl,
                    iconUrl: iconUrl,
                    sha256: sha256,
                    baseUrl: baseUrl,
                    installed: false,
                    enabled: true,
                    pinned: false,
                    hidden: false,
                    scriptCode: nil,
                    loadError: nil,
                    updateVersion: nil,
                    updateVersionCode: nil,
                    updateScriptUrl: nil,
                    stableSourceId: dict["sourceId"] as? String,
                    packageGroup: (dict["packageGroup"] as? String).flatMap { $0.range(of: #"^miyomi\.group\.[a-f0-9]{24}$"#, options: .regularExpression) != nil ? $0 : nil }
                )
            )
        }

        guard Set(parsed.map(\.pkg)).count == parsed.count,
              Set(parsed.compactMap(\.stableSourceId)).count == parsed.compactMap(\.stableSourceId).count else {
            throw ExtensionRepoError.invalidIndex("Duplicate package or stable source identity.")
        }
        if parsed.isEmpty {
            if expectedKind == .video && sawComic && !sawVideo {
                throw ExtensionRepoError.wrongMediaKind(actual: .comic)
            }
            if expectedKind == .comic && sawVideo && !sawComic {
                throw ExtensionRepoError.wrongMediaKind(actual: .video)
            }
            throw ExtensionRepoError.emptyRepository
        }

        let repoName = (metaDict["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let hostFallback = URL(string: urls.baseUrl)?.host ?? "Repository"
        let repo = ExtensionRepo(
            indexUrl: urls.indexUrl,
            baseUrl: urls.baseUrl,
            name: (repoName?.isEmpty == false ? repoName! : hostFallback),
            signingKey: (metaDict["signingKey"] as? String) ?? "",
            website: (metaDict["website"] as? String) ?? urls.baseUrl,
            kind: expectedKind,
            lastRefreshed: Date()
        )
        return (repo, parsed)
    }

    static func downloadAndVerifyScript(from urlString: String, expectedSHA256: String?) async throws -> String {
        guard let url = URL(string: urlString) else {
            throw ExtensionRepoError.invalidURL
        }
        let data = try await Task.detached {
            let response = try ExtensionHTTP.request(url: url.absoluteString, method: "GET", headers: [:], body: nil, limit: 2 * 1024 * 1024)
            guard response["ok"] as? Bool == true, let body = response["body"] as? String else { throw NetworkError.invalidResponse }
            return Data(body.utf8)
        }.value
        if let expected = expectedSHA256?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
           !expected.isEmpty {
            let actual = NetworkClient.sha256Hex(data).lowercased()
            guard actual == expected else {
                throw ExtensionRepoError.hashMismatch
            }
        }
        let script = String(decoding: data, as: UTF8.self)
        // Smoke-parse in JavaScriptCore to catch syntax errors before persisting.
        let runtime = try JSRuntime(validationOnly: true)
        try runtime.evaluate(script)
        return script
    }

    private static func resolveURL(_ raw: String, base: String) -> String {
        if raw.hasPrefix("http://") || raw.hasPrefix("https://") {
            return NetworkClient.normalizeGitHubRawURL(raw)
        }
        let clean = raw.hasPrefix("/") ? String(raw.dropFirst()) : raw
        return NetworkClient.normalizeGitHubRawURL("\(base)/\(clean)")
    }
}
