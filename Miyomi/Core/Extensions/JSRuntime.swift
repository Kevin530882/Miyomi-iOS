import Foundation
import JavaScriptCore

enum JSRuntimeError: Error, LocalizedError {
    case contextUnavailable
    case evaluationFailed(String)
    case missingHandler(String)
    case invalidReturnValue(String)
    case invalidPackage(String)
    case executionLimit

    var errorDescription: String? {
        switch self {
        case .contextUnavailable:
            return "Unable to create JavaScriptCore context."
        case .evaluationFailed(let message):
            return message
        case .missingHandler(let name):
            return "Extension does not implement required function: \(name)"
        case .invalidReturnValue(let detail):
            return "Extension returned invalid data: \(detail)"
        case .invalidPackage(let detail):
            return detail
        case .executionLimit:
            return "JavaScript execution limit exceeded."
        }
    }
}

/// Miyomi iOS JavaScriptCore extension runtime.
/// Exposes a lightweight `miyomi` host object for HTTP, base64, regex extraction, and logging.
/// Extensions must run on a background queue because `miyomi.request` bridges async URLSession calls.
final class JSRuntime {
    private let context: JSContext
    private var lastError: String?
    private let decoder = JSONDecoder()

    init(validationOnly: Bool = false) throws {
        guard let context = JSContext() else {
            throw JSRuntimeError.contextUnavailable
        }
        self.context = context
        self.context.exceptionHandler = { [weak self] _, exception in
            self?.lastError = exception?.toString() ?? "Unknown JavaScript error"
        }
        if !validationOnly {
            installHostBridge()
        }
    }

    private func installHostBridge() {
        let logBlock: @convention(block) (String) -> Void = { message in
            print("[MiyomiJS] \(message)")
        }

        let requestBlock: @convention(block) (String, String, [String: Any], String?) -> [String: Any] = { urlString, method, headersObj, body in
            var headers: [String: String] = [:]
            for (k, v) in headersObj {
                headers[k] = "\(v)"
            }
            let result = NetworkClient.shared.fetchStringBlocking(
                urlString: urlString,
                method: method.isEmpty ? "GET" : method,
                headers: headers,
                body: body
            )
            switch result {
            case .success(let text):
                return ["ok": true, "body": text, "error": ""]
            case .failure(let error):
                return ["ok": false, "body": "", "error": error.localizedDescription]
            }
        }

        let base64Encode: @convention(block) (String) -> String = { input in
            Data(input.utf8).base64EncodedString()
        }

        let base64Decode: @convention(block) (String) -> String = { input in
            guard let data = Data(base64Encoded: input) else { return "" }
            return String(decoding: data, as: UTF8.self)
        }

        let extractRegex: @convention(block) (String, String) -> [String] = { text, pattern in
            guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
            let range = NSRange(text.startIndex..., in: text)
            return regex.matches(in: text, range: range).compactMap { match in
                let targetIndex = match.numberOfRanges > 1 ? 1 : 0
                guard let swiftRange = Range(match.range(at: targetIndex), in: text) else { return nil }
                return String(text[swiftRange])
            }
        }

        let host: [String: Any] = [
            "log": unsafeBitCast(logBlock, to: AnyObject.self),
            "request": unsafeBitCast(requestBlock, to: AnyObject.self),
            "base64Encode": unsafeBitCast(base64Encode, to: AnyObject.self),
            "base64Decode": unsafeBitCast(base64Decode, to: AnyObject.self),
            "extractRegex": unsafeBitCast(extractRegex, to: AnyObject.self)
        ]

        context.setObject(host, forKeyedSubscript: "miyomi" as NSString)
        context.evaluateScript("""
            var console = {
                log: function() { miyomi.log(Array.prototype.slice.call(arguments).join(' ')); },
                warn: function() { miyomi.log('[WARN] ' + Array.prototype.slice.call(arguments).join(' ')); },
                error: function() { miyomi.log('[ERROR] ' + Array.prototype.slice.call(arguments).join(' ')); }
            };
        """)
    }

    @discardableResult
    func evaluate(_ script: String) throws -> JSValue? {
        lastError = nil
        let result = context.evaluateScript(script)
        if let lastError {
            throw JSRuntimeError.evaluationFailed(lastError)
        }
        return result
    }

    func callJSON<T: Decodable>(_ type: T.Type, function name: String, arguments: [Any]) throws -> T {
        lastError = nil
        guard let fn = context.objectForKeyedSubscript(name), !fn.isUndefined, !fn.isNull else {
            throw JSRuntimeError.missingHandler(name)
        }
        let result = fn.call(withArguments: arguments)
        if let lastError {
            throw JSRuntimeError.evaluationFailed(lastError)
        }
        guard let result, !result.isUndefined, !result.isNull else {
            throw JSRuntimeError.invalidReturnValue("\(name) returned undefined/null")
        }
        let jsonString: String
        if result.isString {
            jsonString = result.toString() ?? ""
        } else if let obj = result.toObject(),
                  JSONSerialization.isValidJSONObject(obj),
                  let data = try? JSONSerialization.data(withJSONObject: obj) {
            jsonString = String(decoding: data, as: UTF8.self)
        } else {
            throw JSRuntimeError.invalidReturnValue("\(name) must return a JSON object or string")
        }
        guard let data = jsonString.data(using: .utf8) else {
            throw JSRuntimeError.invalidReturnValue("Invalid UTF-8 string from \(name)")
        }
        return try decoder.decode(T.self, from: data)
    }
}

/// Wire structs returned by Miyomi JS extensions.
struct JSMediaDTO: Codable {
    let url: String
    let title: String
    let coverUrl: String?
    let author: String?
    let artist: String?
    let summary: String?
    let status: String?
    let genres: [String]?
}

struct JSCatalogDTO: Codable {
    let items: [JSMediaDTO]
    let hasNextPage: Bool?
}

struct JSUnitDTO: Codable {
    let url: String
    let name: String
    let seasonNumber: Int?
    let number: Double?
    let server: String?
    let scanlator: String?
}

struct JSVideoStreamDTO: Codable {
    let url: String
    let label: String?
    let quality: String?
    let headers: [String: String]?
    let isHLS: Bool?
}

struct JSComicPageDTO: Codable {
    let url: String
    let headers: [String: String]?
}

struct JSLegacyOrHeaderPage: Decodable {
    let url: String
    let headers: [String: String]

    init(from decoder: Decoder) throws {
        if let container = try? decoder.singleValueContainer(),
           let url = try? container.decode(String.self) {
            self.url = url
            self.headers = [:]
            return
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.url = try container.decode(String.self, forKey: .url)
        self.headers = try container.decodeIfPresent([String: String].self, forKey: .headers) ?? [:]
    }

    private enum CodingKeys: String, CodingKey {
        case url
        case headers
    }
}

struct JSPackage: Codable {
    let pkg: String
    let sourceId: String
    let name: String
    let kind: MediaKind
    let baseUrl: String
    let script: String
    let language: String?
    let versionCode: Int?
    let apiVersion: Int?

    enum CodingKeys: String, CodingKey {
        case pkg, sourceId, name, kind, baseUrl, script, language, versionCode, apiVersion
    }
}

/// High-level async executor invoking a JS extension script safely off the main thread.
enum JSExtensionExecutor {
    static func fetchCatalog(
        ext: ExtensionEntry,
        action: String,
        page: Int,
        query: String = ""
    ) async throws -> CatalogPage {
        try await runOffMain {
            let runtime = try loadRuntime(for: ext)
            let dto: JSCatalogDTO
            switch action {
            case "popular":
                dto = try runtime.callJSON(JSCatalogDTO.self, function: "getPopular", arguments: [page])
            case "latest":
                dto = try runtime.callJSON(JSCatalogDTO.self, function: "getLatest", arguments: [page])
            default:
                dto = try runtime.callJSON(JSCatalogDTO.self, function: "search", arguments: [query, page])
            }
            let items = dto.items.map { mapMedia($0, ext: ext) }
            return CatalogPage(items: items, hasNextPage: dto.hasNextPage ?? false)
        }
    }

    static func fetchDetails(ext: ExtensionEntry, url: String) async throws -> MediaItem {
        try await runOffMain {
            let runtime = try loadRuntime(for: ext)
            let dto = try runtime.callJSON(JSMediaDTO.self, function: "getDetails", arguments: [url])
            return mapMedia(dto, ext: ext)
        }
    }

    static func fetchEpisodes(ext: ExtensionEntry, url: String, mediaId: Int64) async throws -> [EpisodeItem] {
        try await runOffMain {
            let runtime = try loadRuntime(for: ext)
            let list = try runtime.callJSON([JSUnitDTO].self, function: "getEpisodes", arguments: [url])
            let now = Date()
            return list.map { unit in
                let parsed = EpisodeRecognition.parse(name: unit.name)
                return EpisodeItem(
                    id: 0,
                    mediaId: mediaId,
                    url: unit.url,
                    name: unit.name,
                    seasonNumber: unit.seasonNumber ?? parsed.season,
                    episodeNumber: unit.number ?? parsed.episode,
                    server: unit.server ?? "",
                    uploadDate: nil,
                    dateFetched: now,
                    watched: false,
                    positionMs: 0,
                    durationMs: 0,
                    viewingTimeMs: 0,
                    bookmarked: false,
                    localFilePath: nil,
                    lastWatchedAt: nil
                )
            }
        }
    }

    static func fetchChapters(ext: ExtensionEntry, url: String, mediaId: Int64) async throws -> [ChapterItem] {
        try await runOffMain {
            let runtime = try loadRuntime(for: ext)
            let list = try runtime.callJSON([JSUnitDTO].self, function: "getChapters", arguments: [url])
            let now = Date()
            return list.map { unit in
                let parsed = EpisodeRecognition.parse(name: unit.name)
                return ChapterItem(
                    id: 0,
                    mediaId: mediaId,
                    url: unit.url,
                    name: unit.name,
                    chapterNumber: unit.number ?? parsed.episode,
                    scanlator: unit.scanlator ?? "",
                    uploadDate: nil,
                    dateFetched: now,
                    read: false,
                    lastPageRead: 0,
                    pageCount: 0,
                    bookmarked: false,
                    localArchivePath: nil,
                    lastReadAt: nil
                )
            }
        }
    }

    static func fetchVideoStreams(ext: ExtensionEntry, episodeUrl: String) async throws -> [VideoStream] {
        try await runOffMain {
            let runtime = try loadRuntime(for: ext)
            let list = try runtime.callJSON([JSVideoStreamDTO].self, function: "getStreams", arguments: [episodeUrl])
            return list.compactMap { dto in
                guard let url = URL(string: dto.url) else { return nil }
                return VideoStream(
                    label: dto.label ?? dto.quality ?? "Default",
                    url: url,
                    quality: dto.quality ?? "Auto",
                    headers: dto.headers ?? [:],
                    subtitles: [],
                    isHLS: dto.isHLS
                )
            }
        }
    }

    static func fetchChapterPages(ext: ExtensionEntry, chapterUrl: String) async throws -> [ComicPage] {
        try await runOffMain {
            let runtime = try loadRuntime(for: ext)
            let list = try runtime.callJSON([JSLegacyOrHeaderPage].self, function: "getPages", arguments: [chapterUrl])
            return list.compactMap { page in
                guard let url = URL(string: page.url) else { return nil }
                return ComicPage(url: url, headers: page.headers)
            }
        }
    }

    private static func loadRuntime(for ext: ExtensionEntry) throws -> JSRuntime {
        guard let script = ext.scriptCode, !script.isEmpty else {
            throw JSRuntimeError.evaluationFailed("Extension script is missing.")
        }
        let runtime = try JSRuntime()
        try runtime.evaluate(script)
        return runtime
    }

    private static func mapMedia(_ dto: JSMediaDTO, ext: ExtensionEntry) -> MediaItem {
        let status = MediaStatus(rawValue: (dto.status ?? "unknown").lowercased()) ?? .unknown
        return MediaItem(
            id: 0,
            sourceId: ext.stableSourceId ?? ext.pkg,
            url: dto.url,
            title: dto.title,
            kind: ext.kind,
            author: dto.author ?? "",
            artist: dto.artist ?? "",
            summary: dto.summary ?? "",
            status: status,
            genres: dto.genres ?? [],
            coverURL: dto.coverUrl.flatMap(URL.init(string:)),
            customCoverPath: nil,
            inLibrary: false,
            categoryIds: [],
            fetchType: .episodes,
            parentUrl: nil,
            seasonOrder: 0,
            displayFlags: 0,
            lastUpdated: nil,
            lastFetched: Date(),
            createdAt: Date()
        )
    }

    private static func runOffMain<T: Sendable>(_ work: @escaping () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    continuation.resume(returning: try work())
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}
