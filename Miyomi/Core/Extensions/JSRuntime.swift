import Foundation
import JavaScriptCore
import SwiftSoup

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

    init(validationOnly: Bool = false, packageId: String = "legacy", sourceBaseURL: String? = nil) throws {
        guard let context = JSContext() else {
            throw JSRuntimeError.contextUnavailable
        }
        self.context = context
        self.context.exceptionHandler = { [weak self] _, exception in
            self?.lastError = exception?.toString() ?? "Unknown JavaScript error"
        }
        if !validationOnly {
            installHostBridge(packageId: packageId, sourceBaseURL: sourceBaseURL)
        }
    }

    private func installHostBridge(packageId: String, sourceBaseURL: String?) {
        let logBlock: @convention(block) (String) -> Void = { _ in }
        let requestBlock: @convention(block) (String, String, [String: Any], String?) -> [String: Any] = { url, method, input, body in
            let headers = input.mapValues { String(describing: $0) }
            do { return try ExtensionHTTP.request(url: url, method: method, headers: headers, body: body, allowHTTP: ExtensionHTTP.allowsHTTP) }
            catch { return ["ok": false, "status": 0, "headers": [:], "body": "", "finalUrl": url, "error": error.localizedDescription] }
        }
        let requestNoRedirect: @convention(block) (String, String, [String: Any], String?) -> [String: Any] = { url, method, input, body in
            do {
                return try ExtensionHTTP.request(url: url, method: method, headers: input.mapValues { String(describing: $0) }, body: body,
                    allowHTTP: ExtensionHTTP.allowsHTTP, followRedirects: false)
            } catch { return ["ok": false, "status": 0, "headers": [:], "body": "", "finalUrl": url, "error": error.localizedDescription] }
        }
        let queryAll: @convention(block) (String, String) -> [[String: Any]] = { html, selector in
            do {
                let doc = try SwiftSoup.parse(html)
                return try doc.select(selector).array().prefix(10_000).map { element in
                    var attrs: [String: String] = [:]
                    if let attributes = element.getAttributes() {
                        for attr in attributes.asList() { attrs[attr.getKey()] = attr.getValue() }
                    }
                    var sibling = try element.previousElementSibling()
                    if element.tagName() != "p" { sibling = nil }
                    var previousText = ""
                    while let previous = sibling {
                        previousText = try previous.text()
                        if !previousText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { break }
                        sibling = try previous.previousElementSibling()
                    }
                    return ["text": try element.text(), "ownText": element.ownText(), "previousText": previousText, "html": try element.html(), "attrs": attrs]
                }
            } catch { return [] }
        }
        let defaults = UserDefaults.standard
        let prefPrefix = "miyomi.js.\(packageId):"
        let getPref: @convention(block) (String) -> Any = { key in
            guard let data = defaults.data(forKey: prefPrefix + key),
                  let value = try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed) else { return NSNull() }
            return value
        }
        let setPref: @convention(block) (String, JSValue) -> Void = { key, value in
            if let object = value.toObject(), let data = try? JSONSerialization.data(withJSONObject: object, options: .fragmentsAllowed) {
                defaults.set(data, forKey: prefPrefix + key)
            } else { defaults.removeObject(forKey: prefPrefix + key) }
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
            return regex.matches(in: text, range: range).prefix(10_000).compactMap { match in
                let targetIndex = match.numberOfRanges > 1 ? 1 : 0
                guard let swiftRange = Range(match.range(at: targetIndex), in: text) else { return nil }
                return String(text[swiftRange])
            }
        }

        let creatorCatalogue: @convention(block) (String, String, Int, String) -> [String: Any] = { url, query, page, order in
            do {
                guard let base = sourceBaseURL, url == base.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/api/v1/creators" else {
                    throw JSRuntimeError.invalidReturnValue("Creator catalogue must use the installed source's public endpoint")
                }
                return try JSCreatorCatalogue.query(packageID: packageId, url: url, query: query, page: page, order: order)
            }
            catch { return ["error": error.localizedDescription] }
        }
        let host: [String: Any] = [
            "creatorCatalogue": unsafeBitCast(creatorCatalogue, to: AnyObject.self),
            "log": unsafeBitCast(logBlock, to: AnyObject.self),
            "request": unsafeBitCast(requestBlock, to: AnyObject.self),
            "requestNoRedirect": unsafeBitCast(requestNoRedirect, to: AnyObject.self),
            "queryAll": unsafeBitCast(queryAll, to: AnyObject.self),
            "getPref": unsafeBitCast(getPref, to: AnyObject.self),
            "setPref": unsafeBitCast(setPref, to: AnyObject.self),
            "base64Encode": unsafeBitCast(base64Encode, to: AnyObject.self),
            "base64Decode": unsafeBitCast(base64Decode, to: AnyObject.self),
            "extractRegex": unsafeBitCast(extractRegex, to: AnyObject.self)
        ]

        context.setObject(host, forKeyedSubscript: "miyomi" as NSString)
        context.evaluateScript("""
            miyomi.getCapabilities = function() { return ["imageTiles", "creatorCatalogue", "externalSubtitles", "manualRedirects"]; };
            var console = {
                log: function() { miyomi.log(Array.prototype.slice.call(arguments).join(' ')); },
                warn: function() { miyomi.log('[WARN] ' + Array.prototype.slice.call(arguments).join(' ')); },
                error: function() { miyomi.log('[ERROR] ' + Array.prototype.slice.call(arguments).join(' ')); }
            };
        """)
    }

    @discardableResult
    func evaluate(_ script: String) throws -> JSValue? {
        guard script.utf8.count <= 2 * 1024 * 1024 else { throw JSRuntimeError.invalidPackage("Script exceeds 2 MiB.") }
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
        try ExtensionHTTP.validateResult(JSONSerialization.jsonObject(with: data), pages: name == "getPages" || name == "getStreams")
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

struct JSStreamTrackDTO: Codable {
    let url: String
    let label: String?
    let language: String?
}

struct JSVideoStreamDTO: Codable {
    let url: String
    let label: String?
    let quality: String?
    let headers: [String: String]?
    let isHLS: Bool?
    let subtitles: [JSStreamTrackDTO]?
    let audioTracks: [JSStreamTrackDTO]?
}

struct JSComicPageDTO: Codable {
    let url: String
    let headers: [String: String]?
}

struct JSLegacyOrHeaderPage: Decodable {
    let url: String
    let headers: [String: String]
    let imageTransform: JSImageTiles?

    init(from decoder: Decoder) throws {
        if let container = try? decoder.singleValueContainer(),
           let url = try? container.decode(String.self) {
            self.url = url
            self.headers = [:]
            self.imageTransform = nil
            return
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.url = try container.decode(String.self, forKey: .url)
        self.headers = try container.decodeIfPresent([String: String].self, forKey: .headers) ?? [:]
        self.imageTransform = try container.decodeIfPresent(JSImageTiles.self, forKey: .imageTransform)
        try imageTransform?.validate()
    }

    private enum CodingKeys: String, CodingKey {
        case url
        case headers
        case imageTransform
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
    let nsfw: Int?

    enum CodingKeys: String, CodingKey {
        case pkg, sourceId, name, kind, baseUrl, script, language, versionCode, apiVersion, nsfw
    }
}

/// High-level async executor invoking a JS extension script safely off the main thread.
enum JSExtensionExecutor {
    static func sourceCacheIdentity(for ext: ExtensionEntry) -> String {
        let prefix = "miyomi.js.\(ext.pkg):"
        let preferences = UserDefaults.standard.dictionaryRepresentation().compactMap { key, value -> String? in
            guard key.hasPrefix(prefix), let data = value as? Data else { return nil }
            return key + ":" + data.base64EncodedString()
        }.sorted()
        let cookies = (HTTPCookieStorage.shared.cookies ?? []).map { "\($0.domain)|\($0.path)|\($0.name)=\($0.value)" }.sorted()
        let scriptHash = NetworkClient.sha256Hex(Data((ext.scriptCode ?? "").utf8))
        let fields = [ext.pkg, ext.stableSourceId ?? "", ext.kind.rawValue, String(ext.versionCode), ext.baseUrl ?? "", scriptHash, String(ExtensionHTTP.allowsHTTP)] + preferences + cookies
        return NetworkClient.sha256Hex((try? JSONSerialization.data(withJSONObject: fields)) ?? Data())
    }

    static func fetchCatalog(
        ext: ExtensionEntry,
        action: String,
        page: Int,
        query: String = "",
        forceRefresh: Bool = false
    ) async throws -> CatalogPage {
        let key = SourceMetadataCache.Key(package: ext.pkg, source: sourceCacheIdentity(for: ext), operation: action, arguments: [query, String(page)])
        let data = try await SourceMetadataCache.shared.response(for: key, forceRefresh: forceRefresh) {
            let dto: JSCatalogDTO = try await runOffMain {
                let runtime = try loadRuntime(for: ext)
                switch action {
                case "popular":
                    return try runtime.callJSON(JSCatalogDTO.self, function: "getPopular", arguments: [page])
                case "latest":
                    return try runtime.callJSON(JSCatalogDTO.self, function: "getLatest", arguments: [page])
                default:
                    return try runtime.callJSON(JSCatalogDTO.self, function: "search", arguments: [query, page])
                }
            }
            return try JSONEncoder().encode(dto)
        }
        try Task.checkCancellation()
        let dto = try JSONDecoder().decode(JSCatalogDTO.self, from: data)
        return CatalogPage(items: dto.items.map { mapMedia($0, ext: ext) }, hasNextPage: dto.hasNextPage ?? false)
    }

    static func cachedVideoHome(ext: ExtensionEntry) async -> VideoHomeSnapshot? {
        let key = SourceMetadataCache.Key(package: ext.pkg, source: sourceCacheIdentity(for: ext), operation: "video-home", arguments: [])
        guard let data = await SourceMetadataCache.shared.data(for: key, allowExpired: true) else { return nil }
        return try? JSONDecoder().decode(VideoHomeSnapshot.self, from: data)
    }

    static func cacheVideoHome(_ snapshot: VideoHomeSnapshot, ext: ExtensionEntry) async {
        let key = SourceMetadataCache.Key(package: ext.pkg, source: sourceCacheIdentity(for: ext), operation: "video-home", arguments: [])
        if let data = try? JSONEncoder().encode(snapshot) {
            await SourceMetadataCache.shared.store(data, for: key, createdAt: snapshot.fetchedAt)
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
            return try list.map { dto in
                guard let url = URL(string: dto.url), ExtensionHTTP.isAllowedURL(dto.url, allowHTTP: ExtensionHTTP.allowsHTTP) else {
                    throw JSRuntimeError.invalidReturnValue("Invalid stream URL")
                }
                guard dto.audioTracks?.isEmpty != false else {
                    throw JSRuntimeError.invalidReturnValue("Separate external audio is unsupported; select a master HLS stream.")
                }
                let subtitles = try (dto.subtitles ?? []).map { track -> SubtitleTrack in
                    guard let url = URL(string: track.url), ExtensionHTTP.isAllowedURL(track.url, allowHTTP: ExtensionHTTP.allowsHTTP) else {
                        throw JSRuntimeError.invalidReturnValue("Invalid subtitle URL")
                    }
                    return SubtitleTrack(id: track.url, language: track.language ?? "und", label: track.label ?? track.language ?? "Subtitles", url: url)
                }
                return VideoStream(
                    label: dto.label ?? dto.quality ?? "Default",
                    url: url,
                    quality: dto.quality ?? "Auto",
                    headers: dto.headers ?? [:],
                    subtitles: subtitles,
                    isHLS: dto.isHLS
                )
            }
        }
    }

    static func fetchChapterPages(ext: ExtensionEntry, chapterUrl: String, mangaUrl: String = "") async throws -> [ComicPage] {
        try await runOffMain {
            let runtime = try loadRuntime(for: ext)
            let list = try runtime.callJSON([JSLegacyOrHeaderPage].self, function: "getPages", arguments: [chapterUrl, mangaUrl])
            return list.compactMap { page in
                guard let url = URL(string: page.url) else { return nil }
                return ComicPage(url: url, headers: page.headers, imageTransform: page.imageTransform)
            }
        }
    }

    private static func loadRuntime(for ext: ExtensionEntry) throws -> JSRuntime {
        guard let script = ext.scriptCode, !script.isEmpty else {
            throw JSRuntimeError.evaluationFailed("Extension script is missing.")
        }
        let runtime = try JSRuntime(packageId: ext.pkg, sourceBaseURL: ext.baseUrl)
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
