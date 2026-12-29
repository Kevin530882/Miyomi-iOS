import XCTest
@testable import Miyomi

final class NavigationAndCacheTests: XCTestCase {
    func testHorizontalSwipesMoveExactlyOneTabAndDoNotWrap() {
        XCTAssertEqual(ScreenTabSwipe.destination(current: 0, count: 3, horizontal: -100, vertical: 5), 1)
        XCTAssertEqual(ScreenTabSwipe.destination(current: 2, count: 3, horizontal: 100, vertical: 5), 1)
        XCTAssertNil(ScreenTabSwipe.destination(current: 2, count: 3, horizontal: -100, vertical: 5))
        XCTAssertNil(ScreenTabSwipe.destination(current: 0, count: 3, horizontal: 100, vertical: 5))
    }

    func testScrollingAndShortDragsDoNotSwitchTabs() {
        XCTAssertNil(ScreenTabSwipe.destination(current: 0, count: 2, horizontal: -20, vertical: 0))
        XCTAssertNil(ScreenTabSwipe.destination(current: 0, count: 2, horizontal: -80, vertical: 100))
        XCTAssertNil(ScreenTabSwipe.destination(current: 0, count: 2, horizontal: -80, vertical: 60))
        XCTAssertNil(ScreenTabSwipe.destination(current: 0, count: 1, horizontal: -100, vertical: 0))
        XCTAssertEqual(ScreenTabSwipe.destination(current: 0, count: 2, horizontal: 100, vertical: 0, rightToLeft: true), 1)
    }

    private func key(_ source: String = "source-v1", operation: String = "popular", page: String = "1") -> SourceMetadataCache.Key {
        SourceMetadataCache.Key(package: "fixture.package", source: source, operation: operation, arguments: [page])
    }

    func testMetadataReuseExpiryAndRefreshReplacement() async {
        let now = Date(timeIntervalSince1970: 10_000)
        let cache = SourceMetadataCache(now: { now })
        let request = key()
        await cache.store(Data([1]), for: request)
        let cached = await cache.data(for: request)
        XCTAssertEqual(cached, Data([1]))
        await cache.store(Data([2]), for: request, createdAt: now.addingTimeInterval(-901))
        let expired = await cache.data(for: request)
        let stale = await cache.data(for: request, allowExpired: true)
        XCTAssertNil(expired)
        XCTAssertEqual(stale, Data([2]))
        await cache.store(Data([3]), for: request)
        let refreshed = await cache.data(for: request)
        XCTAssertEqual(refreshed, Data([3]))
    }

    func testMetadataSeparatesSourceVersionsActionsAndPages() async {
        let cache = SourceMetadataCache()
        await cache.store(Data([1]), for: key())
        let otherVersion = await cache.data(for: key("source-v2"))
        let otherAction = await cache.data(for: key(operation: "latest"))
        let otherPage = await cache.data(for: key(page: "2"))
        XCTAssertNil(otherVersion)
        XCTAssertNil(otherAction)
        XCTAssertNil(otherPage)
        await cache.invalidate(package: "fixture.package")
        let removed = await cache.data(for: key())
        XCTAssertNil(removed)
    }

    func testMetadataCacheBoundsAndRecentAccess() async {
        let cache = SourceMetadataCache(maxBytes: 3, maxEntries: 2)
        await cache.store(Data([1]), for: key(page: "1"))
        await cache.store(Data([2]), for: key(page: "2"))
        _ = await cache.data(for: key(page: "1"))
        await cache.store(Data([3]), for: key(page: "3"))
        let recent = await cache.data(for: key(page: "1"))
        let evicted = await cache.data(for: key(page: "2"))
        XCTAssertEqual(recent, Data([1]))
        XCTAssertNil(evicted)
        await cache.store(Data([1, 2, 3, 4]), for: key(page: "4"))
        let oversized = await cache.data(for: key(page: "4"))
        XCTAssertNil(oversized)
    }

    func testConcurrentMetadataLoadsShareOneRequestAndRefreshBypassesStoredData() async throws {
        actor Counter {
            var value = 0
            func load() async throws -> Data {
                value += 1
                try await Task.sleep(nanoseconds: 20_000_000)
                return Data([UInt8(value)])
            }
        }
        let counter = Counter()
        let cache = SourceMetadataCache()
        let request = key()
        async let first = cache.response(for: request) { try await counter.load() }
        async let second = cache.response(for: request) { try await counter.load() }
        let values = try await [first, second]
        XCTAssertEqual(values, [Data([1]), Data([1])])
        let refreshed = try await cache.response(for: request, forceRefresh: true) { try await counter.load() }
        XCTAssertEqual(refreshed, Data([2]))
    }
}
