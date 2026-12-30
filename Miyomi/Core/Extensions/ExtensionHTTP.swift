import Foundation

/// The SDK bridge keeps response metadata even for non-2xx answers.
/// URLSession delegates bound bytes while receiving them, before allocation grows.
final class ExtensionHTTP: NSObject, URLSessionDataDelegate, URLSessionTaskDelegate, @unchecked Sendable {
    private let done = DispatchSemaphore(value: 0)
    private var bytes = Data()
    private var response: HTTPURLResponse?
    private var failure: Error?
    private let limit: Int
    private let output: OutputStream?
    private var received = 0

    private let allowHTTP: Bool
    private let followRedirects: Bool

    private init(limit: Int, allowHTTP: Bool, destination: URL? = nil, followRedirects: Bool = true) {
        self.limit = limit
        self.allowHTTP = allowHTTP
        self.followRedirects = followRedirects
        self.output = destination.flatMap { OutputStream(url: $0, append: false) }
        self.output?.open()
    }

    static let browserUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"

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
                    if pages || key == "coverUrl" || url.range(of: #"^[A-Za-z][A-Za-z0-9+.-]*://"#, options: .regularExpression) != nil || url.hasPrefix("//") {
                        guard isAllowedURL(url, allowHTTP: allowsHTTP) else { throw NetworkError.invalidURL(url) }
                    }
                } else if item is [Any] || item is [String: Any] { try validateResult(item) }
            }
        } else if pages, let url = value as? String {
            guard isAllowedURL(url, allowHTTP: allowsHTTP) else { throw NetworkError.invalidURL(url) }
        }
    }

    static func request(url: String, method: String, headers: [String: String], body: String?, limit: Int = 4 * 1024 * 1024, allowHTTP: Bool = false, destination: URL? = nil, followRedirects: Bool = true) throws -> [String: Any] {
        guard isAllowedURL(url, allowHTTP: allowHTTP), let target = URL(string: url) else {
            throw NetworkError.invalidURL(url)
        }
        let delegate = ExtensionHTTP(limit: limit, allowHTTP: allowHTTP, destination: destination, followRedirects: followRedirects)
        defer { delegate.output?.close() }
        if destination != nil && delegate.output == nil { throw NetworkError.invalidResponse }
        let config = URLSessionConfiguration.default
        config.httpCookieStorage = HTTPCookieStorage.shared
        config.urlCache = AppHTTPResponseCache.shared
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 10
        let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        var request = URLRequest(url: target)
        request.setValue(browserUserAgent, forHTTPHeaderField: "User-Agent")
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
        if dataTask.originalRequest?.httpMethod != "HEAD" && response.expectedContentLength > Int64(limit) {
            failure = NetworkError.payloadTooLarge
            completionHandler(.cancel)
        } else { completionHandler(.allow) }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        if received + data.count > limit {
            failure = NetworkError.payloadTooLarge
            dataTask.cancel()
        } else if failure == nil {
            received += data.count
            if let output {
                data.withUnsafeBytes { raw in
                    guard let base = raw.bindMemory(to: UInt8.self).baseAddress else { return }
                    var offset = 0
                    while offset < data.count {
                        let written = output.write(base.advanced(by: offset), maxLength: data.count - offset)
                        if written <= 0 { failure = output.streamError ?? NetworkError.invalidResponse; dataTask.cancel(); return }
                        offset += written
                    }
                }
            } else { bytes.append(data) }
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        failure = failure ?? error
        done.signal()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        if !followRedirects { completionHandler(nil); return }
        guard let url = request.url, Self.isAllowedURL(url.absoluteString, allowHTTP: allowHTTP) else {
            failure = NetworkError.invalidURL(request.url?.absoluteString ?? "")
            completionHandler(nil)
            return
        }
        completionHandler(request)
    }
}
