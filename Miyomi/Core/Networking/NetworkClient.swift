import CryptoKit
import Foundation

enum NetworkError: Error, LocalizedError {
    case invalidURL(String)
    case invalidResponse
    case httpStatus(Int, String)
    case payloadTooLarge

    var errorDescription: String? {
        switch self {
        case .invalidURL(let raw):
            return "Invalid URL: \(raw)"
        case .invalidResponse:
            return "Invalid HTTP response."
        case .httpStatus(let code, let url):
            return "HTTP \(code) from \(url)"
        case .payloadTooLarge:
            return "Downloaded payload exceeded the safety limit."
        }
    }
}

actor NetworkClient {
    static let shared = NetworkClient()

    private let session: URLSession
    private static let maxBytes = 100 * 1024 * 1024

    init() {
        let config = URLSessionConfiguration.default
        config.httpCookieStorage = HTTPCookieStorage.shared
        config.urlCache = AppHTTPResponseCache.shared
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 120
        config.httpAdditionalHeaders = [
            "User-Agent": "Miyomi-iOS/0.1.0 (iPhone; iOS)"
        ]
        self.session = URLSession(configuration: config)
    }

    /// Converts GitHub web raw routes to raw.githubusercontent.com (ported from Miyomi Round 4/parity).
    static func normalizeGitHubRawURL(_ urlString: String) -> String {
        guard let url = URL(string: urlString),
              url.scheme?.lowercased() == "https",
              url.host?.lowercased() == "github.com" else {
            return urlString
        }
        let parts = url.pathComponents.filter { $0 != "/" }
        // Pattern: /{owner}/{repo}/raw/{branch}/{path...}
        guard parts.count >= 5, parts[2] == "raw" else {
            return urlString
        }
        let owner = parts[0]
        let repo = parts[1]
        let rest = parts.dropFirst(3).joined(separator: "/")
        return "https://raw.githubusercontent.com/\(owner)/\(repo)/\(rest)"
    }

    static func sha256Hex(_ data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    func fetchData(
        from url: URL,
        method: String = "GET",
        headers: [String: String] = [:],
        body: Data? = nil
    ) async throws -> Data {
        let normalized = URL(string: Self.normalizeGitHubRawURL(url.absoluteString)) ?? url
        var request = URLRequest(url: normalized)
        request.httpMethod = method
        request.httpBody = body
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw NetworkError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw NetworkError.httpStatus(http.statusCode, normalized.absoluteString)
        }
        guard data.count <= Self.maxBytes else {
            throw NetworkError.payloadTooLarge
        }
        return data
    }

    func fetchString(
        from url: URL,
        method: String = "GET",
        headers: [String: String] = [:],
        body: Data? = nil
    ) async throws -> String {
        let data = try await fetchData(from: url, method: method, headers: headers, body: body)
        return String(decoding: data, as: UTF8.self)
    }

    func fetchJSON<T: Decodable>(
        _ type: T.Type,
        from url: URL,
        method: String = "GET",
        headers: [String: String] = [:],
        body: Data? = nil
    ) async throws -> T {
        let data = try await fetchData(from: url, method: method, headers: headers, body: body)
        return try JSONDecoder().decode(T.self, from: data)
    }

    nonisolated func fetchStringBlocking(
        urlString: String,
        method: String = "GET",
        headers: [String: String] = [:],
        body: String? = nil
    ) -> Result<String, Error> {
        guard let url = URL(string: urlString) else {
            return .failure(NetworkError.invalidURL(urlString))
        }
        let semaphore = DispatchSemaphore(value: 0)
        var outcome: Result<String, Error> = .failure(NetworkError.invalidResponse)
        Task.detached {
            do {
                let text = try await self.fetchString(
                    from: url,
                    method: method,
                    headers: headers,
                    body: body?.data(using: .utf8)
                )
                outcome = .success(text)
            } catch {
                outcome = .failure(error)
            }
            semaphore.signal()
        }
        semaphore.wait()
        return outcome
    }
}
