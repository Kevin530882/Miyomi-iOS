import XCTest
@testable import Miyomi

final class ExtensionPackageGroupingTests: XCTestCase {
    private func member(_ id: Int, repo: String = "https://repo.invalid/index.json") -> ExtensionEntry {
        var entry = ExtensionEntry(
            pkg: "miyomi.video.yuzono.s\(id)", name: "MyReadingManga", version: "1", versionCode: 1,
            libVersion: 1, kind: .video, language: id == 1 ? "en" : "es", isNSFW: true,
            repoUrl: repo, scriptUrl: "https://repo.invalid/\(id).js", iconUrl: nil, sha256: nil,
            baseUrl: "https://source.invalid", installed: false, enabled: true, pinned: false,
            hidden: false, scriptCode: nil, loadError: nil, updateVersion: nil,
            updateVersionCode: nil, updateScriptUrl: nil, stableSourceId: String(id))
        entry.packageGroup = "miyomi.group." + String(repeating: "a", count: 24)
        return entry
    }

    func testOnePackageRetains32SourceIdentitiesAndSeparatesRepositories() {
        let entries = (1...32).map { member($0) }
        let groups = ExtensionPackageGrouping.groups(entries)
        XCTAssertEqual(groups.count, 1)
        var partial = entries
        partial[0].installed = true
        XCTAssertTrue(ExtensionPackageGrouping.needsUpdate(partial))
        XCTAssertFalse(ExtensionPackageGrouping.needsUpdate(entries))
        XCTAssertEqual(Set(groups[0].compactMap(\.stableSourceId)), Set((1...32).map(String.init)))
        XCTAssertEqual(ExtensionPackageGrouping.groups(entries + [member(33, repo: "https://other.invalid/index.json")]).count, 2)
    }

    func testGroupMetadataAndSourcesSurviveDatabaseRestart() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("fixture.db")
        let database = try MiyomiDatabase(url: url)
        try database.upsertExtensionPackage([member(1), member(2)])
        let reopened = try MiyomiDatabase(url: url)
        let entries = try reopened.fetchExtensions()
        XCTAssertEqual(entries.count, 2)
        XCTAssertEqual(entries[0].packageGroup, member(1).packageGroup)
        XCTAssertEqual(ExtensionPackageGrouping.groups(entries).count, 1)
    }
}
