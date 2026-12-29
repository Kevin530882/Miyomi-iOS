import Foundation

/// The SDK bridge keeps response metadata even for non-2xx answers.
/// URLSession delegates bound bytes while receiving them, before allocation grows.
final class ExtensionHTTP: NSObject, URLSessionDataDelegate, URLSessionTaskDelegate, @unchecked Sendable {
    private let done = DispatchSemaphore(value: 0)
    private var bytes = Data()
    private var response: HTTPURLResponse?
    private var failure: Error?
    private let limit: Int

    private let allowHTTP: Bool

    private init(limit: Int, allowHTTP: Bool) {
        self.limit = limit
        self.allowHTTP = allowHTTP
    }

    static var allowsHTTP: Bool { UserDefaults.standard.bool(forKey: "js_allow_http_sources") }

    static func isAllowedURL(_ value: String, allowHTTP: Bool) -> Bool {
        guard let url = URL(string: value), let host = url.host, !host.isEmpty else { return false }
        return url.scheme?.lowercased() == "https" || (allowHTTP && url.scheme?.lowercased() == "http")
    }

    static func validateResult(_ value: Any, pages: Bool = false) throws {
        if let rows = value as? [Any] {
            for row in rows { try validateResult(row, pages: pages) }
        } else if let row = value as? [String: Any] {
            for (key, item) in row {
                if (key == "url" || key == "coverUrl"), let url = item as? String {
                    if url.contains(":") || url.hasPrefix("//") {
                        guard isAllowedURL(url, allowHTTP: allowsHTTP) else { throw NetworkError.invalidURL(url) }
                    }
                } else if item is [Any] || item is [String: Any] { try validateResult(item) }
            }
        } else if pages, let url = value as? String {
            guard isAllowedURL(url, allowHTTP: allowsHTTP) else { throw NetworkError.invalidURL(url) }
        }
    }

    static func request(url: String, method: String, headers: [String: String], body: String?, limit: Int = 4 * 1024 * 1024, allowHTTP: Bool = false) throws -> [String: Any] {
        guard isAllowedURL(url, allowHTTP: allowHTTP), let target = URL(string: url) else {
            throw NetworkError.invalidURL(url)
        }
        let delegate = ExtensionHTTP(limit: limit, allowHTTP: allowHTTP)
        let config = URLSessionConfiguration.default
        config.httpCookieStorage = HTTPCookieStorage.shared
        config.urlCache = AppHTTPResponseCache.shared
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 10
        let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        var request = URLRequest(url: target)
        request.httpMethod = method.isEmpty ? "GET" : method.uppercased()
        if request.httpMethod != "GET" && request.httpMethod != "HEAD" { request.httpBody = body?.data(using: .utf8) }
        for (key, value) in headers { request.setValue(value, forHTTPHeaderField: key) }
        let task = session.dataTask(with: request)
        task.resume()
        guard delegate.done.wait(timeout: .now() + 10) == .success else {
            task.cancel()
            session.invalidateAndCancel()
            throw URLError(.timedOut)
        }
        session.finishTasksAndInvalidate()
        if let failure = delegate.failure { throw failure }
        guard let response = delegate.response else { throw NetworkError.invalidResponse }
        var responseHeaders: [String: String] = [:]
        for (key, value) in response.allHeaderFields { responseHeaders[String(describing: key)] = String(describing: value) }
        let ok = (200..<300).contains(response.statusCode)
        return ["ok": ok, "status": response.statusCode, "headers": responseHeaders,
                "body": String(decoding: delegate.bytes, as: UTF8.self), "finalUrl": response.url?.absoluteString ?? url,
                "error": ok ? "" : "HTTP \(response.statusCode)"]
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse, completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        self.response = response as? HTTPURLResponse
        if response.expectedContentLength > Int64(limit) {
            failure = NetworkError.payloadTooLarge
            completionHandler(.cancel)
        } else { completionHandler(.allow) }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        if bytes.count + data.count > limit {
            failure = NetworkError.payloadTooLarge
            dataTask.cancel()
        } else if failure == nil { bytes.append(data) }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        failure = failure ?? error
        done.signal()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        guard let url = request.url, Self.isAllowedURL(url.absoluteString, allowHTTP: allowHTTP) else {
            failure = NetworkError.invalidURL(request.url?.absoluteString ?? "")
            completionHandler(nil)
            return
        }
        completionHandler(request)
    }
}
