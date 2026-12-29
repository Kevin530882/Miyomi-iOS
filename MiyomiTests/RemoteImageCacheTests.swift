import UIKit
import XCTest
@testable import Miyomi

private final class ImageFixtureProtocol: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    private static var payloads: [URL: Data] = [:]
    private static var counts: [URL: Int] = [:]
    private static var referers: [URL: [String]] = [:]

    static func add(url: URL, data: Data) {
        lock.withLock { payloads[url] = data; counts[url] = 0; referers[url] = [] }
    }
    static func count(for url: URL) -> Int { lock.withLock { counts[url] ?? 0 } }
    static func headers(for url: URL) -> [String] { lock.withLock { referers[url] ?? [] } }
    override class func canInit(with request: URLRequest) -> Bool { request.url?.host == "cache.fixture" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let url = request.url else { return }
        let data = Self.lock.withLock { () -> Data in
            Self.counts[url, default: 0] += 1
            Self.referers[url, default: []].append(request.value(forHTTPHeaderField: "Referer") ?? "")
            return Self.payloads[url] ?? Data()
        }
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "image/png"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

final class RemoteImageCacheTests: XCTestCase {
    @MainActor
    private func fixture() -> (RemoteImageCache, URL) {
        let url = URL(string: "https://cache.fixture/\(UUID().uuidString).png")!
        let data = UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2)).pngData { renderer in
            UIColor.red.setFill()
            renderer.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
        }
        ImageFixtureProtocol.add(url: url, data: data)
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.protocolClasses = [ImageFixtureProtocol.self]
        return (RemoteImageCache(session: URLSession(configuration: config)), url)
    }

    @MainActor
    func testDecodedImageIsImmediatelyReusableWithoutAnotherRequest() async throws {
        let (cache, url) = fixture()
        _ = try await cache.image(url: url)
        XCTAssertNotNil(cache.cached(url: url))
        _ = try await cache.image(url: url)
        XCTAssertEqual(ImageFixtureProtocol.count(for: url), 1)
    }

    @MainActor
    func testReaderHeadersArePreservedAndSeparateCacheEntries() async throws {
        let (cache, url) = fixture()
        _ = try await cache.image(url: url, headers: ["Referer": "https://first.fixture/"])
        _ = try await cache.image(url: url, headers: ["Referer": "https://second.fixture/"])
        XCTAssertEqual(ImageFixtureProtocol.count(for: url), 2)
        XCTAssertEqual(ImageFixtureProtocol.headers(for: url), ["https://first.fixture/", "https://second.fixture/"])
    }
}
