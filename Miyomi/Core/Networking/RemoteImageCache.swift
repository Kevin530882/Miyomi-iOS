import CryptoKit
import Foundation
import SwiftUI
import UIKit

enum AppHTTPResponseCache {
    static let shared: URLCache = {
        let directory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("HTTPResponses", isDirectory: true)
        if let directory { try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true) }
        return URLCache(memoryCapacity: 32 * 1024 * 1024, diskCapacity: 256 * 1024 * 1024, directory: directory)
    }()
}

/// Shared decoded artwork/page memory and HTTP disk caching, including request headers.
@MainActor
final class RemoteImageCache {
    static let shared = RemoteImageCache()
    private let memory = NSCache<NSString, UIImage>()
    private let session: URLSession
    private var requests: [String: Task<UIImage, Error>] = [:]

    init(session: URLSession? = nil) {
        memory.totalCostLimit = 64 * 1024 * 1024
        memory.countLimit = 256
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.default
            config.urlCache = AppHTTPResponseCache.shared
            config.httpCookieStorage = HTTPCookieStorage.shared
            config.timeoutIntervalForRequest = 30
            config.timeoutIntervalForResource = 120
            self.session = URLSession(configuration: config)
        }
    }

    nonisolated static func key(url: URL, headers: [String: String] = [:], imageTransform: JSImageTiles? = nil) -> String {
        let headerKey = headers.map { ($0.key.lowercased(), $0.value) }.sorted { $0.0 < $1.0 }
        let cookies = (HTTPCookieStorage.shared.cookies(for: url) ?? []).map { "\($0.domain)|\($0.path)|\($0.name)=\($0.value)" }.sorted()
        let fields = [url.absoluteString] + headerKey.map { "\($0.0):\($0.1)" } + cookies + (imageTransform.map { [$0.cacheIdentity] } ?? [])
        let data = (try? JSONSerialization.data(withJSONObject: fields)) ?? Data()
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    func cached(url: URL, headers: [String: String] = [:], imageTransform: JSImageTiles? = nil) -> UIImage? {
        memory.object(forKey: Self.key(url: url, headers: headers, imageTransform: imageTransform) as NSString)
    }

    nonisolated static func imageCandidates(_ url: URL) -> [URL] {
        guard let host = url.host, host.range(of: #"^rx\.qvzr[a-z]\.org$"#, options: .regularExpression) != nil,
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return [url] }
        var query = components.queryItems ?? []
        query.removeAll { $0.name == "v" }
        query.append(URLQueryItem(name: "v", value: "1"))
        components.queryItems = query
        let versioned = components.url ?? url
        components = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        components.host = "rx.rzyn.net"
        return [url, versioned, components.url ?? url].reduce(into: []) { values, value in
            if !values.contains(value) { values.append(value) }
        }
    }

    func image(url: URL, headers: [String: String] = [:], imageTransform: JSImageTiles? = nil) async throws -> UIImage {
        try imageTransform?.validate()
        let key = Self.key(url: url, headers: headers, imageTransform: imageTransform)
        if let image = memory.object(forKey: key as NSString) { return image }
        if let request = requests[key] { return try await request.value }
        let task = Task.detached(priority: .userInitiated) { [session] in
            let candidates = Self.imageCandidates(url)
            for (index, candidate) in candidates.enumerated() {
                try Task.checkCancellation()
                var request = URLRequest(url: candidate)
                request.setValue(ExtensionHTTP.browserUserAgent, forHTTPHeaderField: "User-Agent")
                if candidate.host?.hasSuffix(".phncdn.com") == true {
                    request.setValue("https://www.pornhub.com/", forHTTPHeaderField: "Referer")
                }
                headers.forEach { request.setValue($0.value, forHTTPHeaderField: $0.key) }
                do {
                    let (data, response) = try await session.data(for: request)
                    guard let http = response as? HTTPURLResponse else { throw NetworkError.invalidResponse }
                    if http.statusCode == 429 { throw NetworkError.httpStatus(429, candidate.absoluteString) }
                    guard (200..<300).contains(http.statusCode) else { throw NetworkError.invalidResponse }
                    guard data.count <= 32 * 1024 * 1024 else { throw NetworkError.payloadTooLarge }
                    guard let image = UIImage(data: data) else { throw NetworkError.invalidResponse }
                    return try imageTransform?.apply(to: image) ?? image
                } catch {
                    if let failure = error as? NetworkError, case .httpStatus(429, _) = failure { throw error }
                    if Task.isCancelled || index == candidates.count - 1 { throw error }
                }
            }
            throw NetworkError.invalidResponse
        }
        requests[key] = task
        defer { requests[key] = nil }
        let image = try await task.value
        let cost = image.cgImage.map { $0.bytesPerRow * $0.height } ?? Int(image.size.width * image.size.height * 4)
        memory.setObject(image, forKey: key as NSString, cost: cost)
        return image
    }
}

@MainActor
struct CachedRemoteArtwork<Placeholder: View>: View {
    let url: URL
    let contentMode: ContentMode
    @ViewBuilder var placeholder: () -> Placeholder
    @State private var loaded: UIImage?
    @State private var loadedKey: String?
    @State private var failed = false

    private var key: String { RemoteImageCache.key(url: url) }

    var body: some View {
        Group {
            if let image = RemoteImageCache.shared.cached(url: url) ?? (loadedKey == key ? loaded : nil) {
                Image(uiImage: image).resizable().aspectRatio(contentMode: contentMode)
            } else {
                ZStack {
                    placeholder()
                    if !failed { ProgressView().scaleEffect(0.75) }
                }
            }
        }
        .task(id: key) {
            let expected = key
            failed = false
            do {
                let image = try await RemoteImageCache.shared.image(url: url)
                guard !Task.isCancelled, expected == key else { return }
                loaded = image
                loadedKey = expected
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
    }
}
