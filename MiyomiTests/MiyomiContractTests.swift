import XCTest
@testable import Miyomi

final class MiyomiContractTests: XCTestCase {
    func testExact64BitSourceIdAndPackageDefaultsDecode() throws {
        let json = """
        {"pkg":"miyomi.comic.en.example","sourceId":"9223372036854775806","name":"Example","kind":"comic","baseUrl":"https://example.invalid","script":"function getPopular(page){return {items:[],hasNextPage:false}}","language":"en","versionCode":1,"apiVersion":1}
        """.data(using: .utf8)!
        let package = try JSONDecoder().decode(JSPackage.self, from: json)
        XCTAssertEqual(package.sourceId, "9223372036854775806")
        XCTAssertEqual(package.kind, .comic)
        XCTAssertEqual(package.language, "en")
        XCTAssertEqual(package.apiVersion, 1)
    }

    func testComicPageURLAndHeadersDecode() throws {
        let json = """
        [{"url":"https://example.invalid/a.png"},{"url":"https://example.invalid/b.png","headers":{"Referer":"https://example.invalid"}}]
        """.data(using: .utf8)!
        let pages = try JSONDecoder().decode([JSLegacyOrHeaderPage].self, from: json)
        XCTAssertEqual(pages.count, 2)
        XCTAssertEqual(pages[1].headers["Referer"], "https://example.invalid")
    }

    func testPlayerSeekDefaultsAndExplicitSavedOverrides() {
        let defaults = UserDefaults(suiteName: "MiyomiContractTests")!
        defaults.removePersistentDomain(forName: "MiyomiContractTests")
        let preferences = AppPreferences(defaults: defaults)
        XCTAssertEqual(preferences.rewindSeconds, 10)
        XCTAssertEqual(preferences.forwardSeconds, 10)
        preferences.rewindSeconds = 7
        preferences.forwardSeconds = 22
        XCTAssertEqual(preferences.rewindSeconds, 7)
        XCTAssertEqual(preferences.forwardSeconds, 22)
    }

    func testSyncWireUsesEmptyUnitUrlAndExactSourceId() throws {
        let key = SyncKeyValue(
            kind: "comic",
            sourceId: "9223372036854775806",
            url: "/title",
            unitUrl: "",
            field: "inLibrary"
        )
        let record = SyncWireRecord(
            key: key,
            value: SyncJSONValue(true),
            revision: 1,
            device: "test-device"
        )
        let data = try JSONEncoder().encode(record)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let encodedKey = try XCTUnwrap(object["key"] as? [String: Any])
        XCTAssertEqual(encodedKey["sourceId"] as? String, "9223372036854775806")
        XCTAssertEqual(encodedKey["unitUrl"] as? String, "")
    }
}
