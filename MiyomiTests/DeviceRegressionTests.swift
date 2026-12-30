import XCTest
@testable import Miyomi

final class DeviceRegressionTests: XCTestCase {
    func testSerializedEpisodeIdentityContainsAnEmbeddedURL() throws {
        let identity = #"{"urls":[{"url":"https://host.invalid/file"}]}"#
        try ExtensionHTTP.validateResult(["url": identity])
        XCTAssertThrowsError(try ExtensionHTTP.validateResult([["url": identity]], pages: true))
    }

    func testKnownImageCdnFallbackPreservesPathAndQueryAndLeavesOtherHostsAlone() {
        let url = URL(string: "https://rx.qvzra.org/image.png?x=1")!
        XCTAssertEqual(RemoteImageCache.imageCandidates(url).map(\.absoluteString), [
            "https://rx.qvzra.org/image.png?x=1",
            "https://rx.qvzra.org/image.png?x=1&v=1",
            "https://rx.rzyn.net/image.png?x=1"
        ])
        let other = URL(string: "https://other.invalid/image.png")!
        XCTAssertEqual(RemoteImageCache.imageCandidates(other), [other])
    }

    func testVortexOpaqueIdentityAndStrictMediaURLs() throws {
        try ExtensionHTTP.validateResult(["url": "hardcore-leveling-warrior:-earth-game#236"])
        for value in ["javascript:alert(1)", "file:///tmp/page.png", "relative-page.png"] {
            XCTAssertThrowsError(try ExtensionHTTP.validateResult([["url": value]], pages: true))
            XCTAssertThrowsError(try ExtensionHTTP.validateResult(["coverUrl": value]))
        }
    }

    func testRepeatedChapterRefreshDeduplicatesURLsAndKeepsProgress() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let database = try MiyomiDatabase(url: directory.appendingPathComponent("test.db"))
        let media = try database.upsertMediaItem(MediaItem(
            id: 0, sourceId: "fixture", url: "/series/fixture", title: "Fixture", kind: .comic,
            author: "", artist: "", summary: "", status: .ongoing, genres: [], coverURL: nil,
            customCoverPath: nil, inLibrary: true, categoryIds: [], fetchType: .episodes,
            parentUrl: nil, seasonOrder: 0, displayFlags: 0, lastUpdated: nil, lastFetched: nil,
            createdAt: Date()))
        let chapter = ChapterItem(
            id: 0, mediaId: media.id, url: "/chapter/1", name: "Chapter 1", chapterNumber: 1,
            scanlator: "", uploadDate: nil, dateFetched: Date(), read: false, lastPageRead: 0,
            pageCount: 10, bookmarked: false, localArchivePath: nil, lastReadAt: nil)
        try database.upsertChapters([chapter, chapter], for: media.id)
        let saved = try XCTUnwrap(database.fetchChapters(mediaId: media.id).first)
        try database.updateChapterProgress(id: saved.id, lastPageRead: 4, pageCount: 10, read: false)
        try database.setChapterBookmarked(id: saved.id, bookmarked: true)
        try database.upsertChapters([chapter, chapter], for: media.id)
        let rows = try database.fetchChapters(mediaId: media.id)
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows[0].id, saved.id)
        XCTAssertEqual(rows[0].lastPageRead, 4)
        XCTAssertTrue(rows[0].bookmarked)
    }
}
