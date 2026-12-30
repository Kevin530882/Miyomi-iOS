import UIKit
import XCTest
@testable import Miyomi

private final class HeadMetadataFixture: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { request.url?.host == "head.fixture" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1",
            headerFields: ["Content-Length": "134217728", "Content-Type": "video/mp4"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

final class SharedHostCompatibilityTests: XCTestCase {
    func testHEADReadsMetadataWithoutApplyingMediaContentLengthToTheEmptyBody() throws {
        URLProtocol.registerClass(HeadMetadataFixture.self)
        defer { URLProtocol.unregisterClass(HeadMetadataFixture.self) }
        let response = try ExtensionHTTP.request(url: "https://head.fixture/video", method: "HEAD", headers: [:], body: nil, limit: 16)
        XCTAssertEqual(response["ok"] as? Bool, true)
        XCTAssertEqual(response["body"] as? String, "")
    }

    func testTilePermutationValidationAndPixelOrder() throws {
        let transform = JSImageTiles(type: "tiles", columns: 2, rows: 1, tiles: [1, 0])
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 2, height: 1), format: format).image { renderer in
            UIColor.red.setFill(); renderer.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
            UIColor.blue.setFill(); renderer.fill(CGRect(x: 1, y: 0, width: 1, height: 1))
        }
        let output = try transform.apply(to: image).cgImage!
        let bytes = output.dataProvider!.data! as Data
        XCTAssertEqual(Array(bytes.prefix(4)), [0, 0, 255, 255])
        XCTAssertEqual(Array(bytes.dropFirst(4).prefix(4)), [255, 0, 0, 255])
        XCTAssertThrowsError(try JSImageTiles(type: "tiles", columns: 2, rows: 1, tiles: [0, 0]).validate())
    }

    func testTransformedAndOriginalImagesHaveDifferentCacheKeys() {
        let url = URL(string: "https://fixture.invalid/page.png")!
        let tiles = JSImageTiles(type: "tiles", columns: 2, rows: 1, tiles: [1, 0])
        XCTAssertNotEqual(RemoteImageCache.key(url: url), RemoteImageCache.key(url: url, imageTransform: tiles))
    }

    func testCaptionTimingSupportsWebVTTAndSRTAndRejectsReversedCues() throws {
        let vtt = "WEBVTT\n\n00:01.000 --> 00:03.000 align:center\n<b>Fixture</b> &amp; captions\n"
        let cues = try JSSubtitleCue.parse(vtt)
        XCTAssertEqual(cues, [JSSubtitleCue(start: 1, end: 3, text: "Fixture & captions\n")])
        let srt = "1\n00:00:04,500 --> 00:00:05,000\nSecond"
        XCTAssertEqual(try JSSubtitleCue.parse(srt).first?.start, 4.5)
        XCTAssertThrowsError(try JSSubtitleCue.parse("00:03.000 --> 00:01.000\nInvalid"))
    }

    func testCreatorScannerSupportsUnicodeAndRejectsTrailingData() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        try Data("[{\"id\":\"a\",\"name\":\"Fixture 雪 }\",\"service\":\"onlyfans\"}]".utf8).write(to: file)
        var names: [String] = []
        try JSCreatorCatalogue.visit(file: file) { row, _ in names.append(row["name"] as! String) }
        XCTAssertEqual(names, ["Fixture 雪 }"])
        try Data("[] trailing".utf8).write(to: file)
        XCTAssertThrowsError(try JSCreatorCatalogue.visit(file: file) { _, _ in })
    }
}
