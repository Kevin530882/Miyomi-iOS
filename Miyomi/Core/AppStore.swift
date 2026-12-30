import Foundation
import Observation
import SwiftUI

struct ActivePlaybackRequest: Identifiable, Hashable {
    let id = UUID()
    let media: MediaItem
    let episode: EpisodeItem
    let queue: [EpisodeItem]
    let streams: [VideoStream]
}

struct ActiveReaderRequest: Identifiable, Hashable {
    let id = UUID()
    let media: MediaItem
    let chapter: ChapterItem
    let chapters: [ChapterItem]
}

/// Central app state coordinator holding SQLite persistence, preferences, extensions,
/// libraries, updates, downloads, history, and global search caches.
@MainActor
@Observable
final class AppStore {
    let database: MiyomiDatabase
    let preferences: AppPreferences
    let downloads: DownloadManager

    var videoCategories: [LibraryCategory] = []
    var comicCategories: [LibraryCategory] = []
    var videoLibrary: [MediaItem] = []
    var comicLibrary: [MediaItem] = []
    var inLibraryIdentities: Set<MediaIdentity> = []
    var continueWatching: [(MediaItem, EpisodeItem)] = []

    var repos: [ExtensionRepo] = []
    var extensions: [ExtensionEntry] = []

    var videoUpdates: [UpdateEntry] = []
    var comicUpdates: [UpdateEntry] = []
    var unseenVideoUpdates: Int = 0
    var unseenComicUpdates: Int = 0

    var history: [HistoryEntry] = []
    var trackerLinks: [TrackerLink] = []

    var activePlayback: ActivePlaybackRequest?
    var activeReader: ActiveReaderRequest?
    var cloudSync: CloudSyncManager!
    var isRefreshingLibrary = false
    var statusBanner: String?

    /// Root navigation state mirroring Android's `HomeScreen.openTab` & `showBottomNav`.
    var selectedTab: AppTab = .videos
    var isBottomBarHidden = false
    var requestedBrowseKind: MediaKind?
    var requestedBrowseSection: Int?

    /// Per-media cached unit counts for library badges & sorting.
    var videoUnitSummaries: [Int64: MediaUnitSummary] = [:]
    var comicUnitSummaries: [Int64: MediaUnitSummary] = [:]

    /// Cached global search state per media kind so leaving/returning retains results (Round 5).
    var videoGlobalSearchQuery = ""
    var comicGlobalSearchQuery = ""
    var videoGlobalSearchResults: [String: [MediaItem]] = [:]
    var comicGlobalSearchResults: [String: [MediaItem]] = [:]

    /// Covers directory inside Documents/Covers.
    private var coversDirectory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return docs.appendingPathComponent("Covers", isDirectory: true)
    }

    init() {
        let db: MiyomiDatabase
        do {
            db = try MiyomiDatabase()
        } catch {
            // Fallback to temp DB only if Documents cannot be opened.
            let fallback = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("miyomi-fallback.db")
            db = try! MiyomiDatabase(url: fallback)
        }
        self.database = db
        let preferences = AppPreferences()
        self.preferences = preferences
        self.downloads = DownloadManager(database: db, preferences: preferences)
        try? FileManager.default.createDirectory(at: coversDirectory, withIntermediateDirectories: true)
        reloadAll()
        self.cloudSync = CloudSyncManager(store: self)
    }

    // MARK: - Reloading

    func reloadAll() {
        videoCategories = (try? database.fetchCategories(kind: .video)) ?? []
        comicCategories = (try? database.fetchCategories(kind: .comic)) ?? []
        videoLibrary = (try? database.fetchLibraryItems(kind: .video)) ?? []
        comicLibrary = (try? database.fetchLibraryItems(kind: .comic)) ?? []
        inLibraryIdentities = (try? database.fetchInLibraryIdentities()) ?? []
        continueWatching = (try? database.fetchContinueWatching(limit: 12)) ?? []
        repos = (try? database.fetchRepos()) ?? []
        extensions = (try? database.fetchExtensions()) ?? []
        videoUpdates = (try? database.fetchUpdates(kind: .video)) ?? []
        comicUpdates = (try? database.fetchUpdates(kind: .comic)) ?? []
        history = (try? database.fetchHistory()) ?? []
        trackerLinks = (try? database.fetchTrackerLinks()) ?? []
        recomputeUnitSummaries()
        recomputeUnseenCounts()
        downloads.reload()
    }

    func recomputeUnitSummaries() {
        var vMap: [Int64: MediaUnitSummary] = [:]
        for item in videoLibrary {
            let eps = (try? database.fetchEpisodes(mediaId: item.id)) ?? []
            let downloaded = eps.filter { ep in
                (ep.localFilePath != nil && !(ep.localFilePath?.isEmpty ?? true)) ||
                    downloads.record(for: ep.id, kind: .video)?.state == .completed
            }.count
            let unwatched = eps.filter { !$0.watched }.count
            let started = eps.contains { $0.watched || $0.positionMs > 0 }
            let lastWatched = eps.compactMap(\.lastWatchedAt).max()
            let latestUpload = eps.compactMap(\.uploadDate).max()
            let latestFetch = eps.map(\.dateFetched).max()
            let viewingMs = eps.reduce(Int64(0)) { $0 + $1.viewingTimeMs }
            vMap[item.id] = MediaUnitSummary(
                total: eps.count,
                completed: eps.count - unwatched,
                unfinished: unwatched,
                downloaded: downloaded,
                started: started,
                lastActivityAt: lastWatched,
                latestUnitDate: latestUpload,
                latestFetchDate: latestFetch,
                totalViewingTimeMs: viewingMs
            )
        }
        videoUnitSummaries = vMap

        var cMap: [Int64: MediaUnitSummary] = [:]
        for item in comicLibrary {
            let chs = (try? database.fetchChapters(mediaId: item.id)) ?? []
            let downloaded = chs.filter { ch in
                ch.localArchivePath != nil ||
                    downloads.record(for: ch.id, kind: .comic)?.state == .completed
            }.count
            let unread = chs.filter { !$0.read }.count
            let started = chs.contains { $0.read || $0.lastPageRead > 0 }
            let lastRead = chs.compactMap(\.lastReadAt).max()
            let latestUpload = chs.compactMap(\.uploadDate).max()
            let latestFetch = chs.map(\.dateFetched).max()
            cMap[item.id] = MediaUnitSummary(
                total: chs.count,
                completed: chs.count - unread,
                unfinished: unread,
                downloaded: downloaded,
                started: started,
                lastActivityAt: lastRead,
                latestUnitDate: latestUpload,
                latestFetchDate: latestFetch,
                totalViewingTimeMs: 0
            )
        }
        comicUnitSummaries = cMap
    }

    func openBrowse(kind: MediaKind = .video, section: Int = 1) {
        requestedBrowseKind = kind
        requestedBrowseSection = section
        selectedTab = .browse
    }

    func recordSourceUsed(_ sourceId: String, kind: MediaKind) {
        if kind == .video {
            preferences.lastUsedVideoSourceId = sourceId
        } else {
            preferences.lastUsedComicSourceId = sourceId
        }
    }

    func recomputeUnseenCounts() {
        unseenVideoUpdates = (try? database.countUnseenUpdates(kind: .video, since: preferences.lastSeenVideoUpdates)) ?? 0
        unseenComicUpdates = (try? database.countUnseenUpdates(kind: .comic, since: preferences.lastSeenComicUpdates)) ?? 0
    }

    func markUpdatesSeen(kind: MediaKind) {
        let now = Date()
        if kind == .video {
            preferences.lastSeenVideoUpdates = now
        } else {
            preferences.lastSeenComicUpdates = now
        }
        recomputeUnseenCounts()
    }

    // MARK: - Derived Extension Counts (Round 4 section 15.3)

    func eligibleExtensionUpdatesCount(kind: MediaKind? = nil) -> Int {
        ExtensionPackageGrouping.groups(extensions.filter { kind == nil || $0.kind == kind })
            .filter(ExtensionPackageGrouping.needsUpdate).count
    }

    func installedSources(kind: MediaKind) -> [ExtensionEntry] {
        extensions
            .filter { ext in
                guard ext.kind == kind, ext.installed, ext.enabled, !ext.hidden, ext.loadError == nil else {
                    return false
                }
                if ext.isNSFW && !preferences.showNSFW { return false }
                return true
            }
            .sorted { lhs, rhs in
                if lhs.pinned != rhs.pinned { return lhs.pinned && !rhs.pinned }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
    }

    func extensionByPkg(_ pkg: String) -> ExtensionEntry? {
        extensions.first { $0.pkg == pkg || $0.stableSourceId == pkg }
    }

    func extensionBySourceId(_ sourceId: String, kind: MediaKind? = nil) -> ExtensionEntry? {
        extensions.first { ext in
            if let kind, ext.kind != kind { return false }
            return ext.stableSourceId == sourceId || ext.pkg == sourceId
        }
    }

    func isInLibrary(_ item: MediaItem) -> Bool {
        inLibraryIdentities.contains(item.identity)
    }

    // MARK: - Categories

    func categories(for kind: MediaKind) -> [LibraryCategory] {
        kind == .video ? videoCategories : comicCategories
    }

    func addCategory(name: String, kind: MediaKind) {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        _ = try? database.addCategory(name: name, kind: kind)
        reloadAll()
    }

    func renameCategory(id: Int64, name: String) {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        try? database.renameCategory(id: id, newName: name)
        reloadAll()
    }

    func deleteCategory(id: Int64) {
        try? database.deleteCategory(id: id)
        reloadAll()
    }

    // MARK: - Library Mutations

    @discardableResult
    func upsertMedia(_ item: MediaItem) -> MediaItem {
        let saved = (try? database.upsertMediaItem(item)) ?? item
        reloadAll()
        return saved
    }

    func setInLibrary(media: MediaItem, inLibrary: Bool, categoryIds: [Int64]? = nil) {
        let persisted = upsertMedia(media)
        if inLibrary {
            let categories = categoryIds?.isEmpty == false
                ? categoryIds!
                : (categories(for: persisted.kind).first.map { [$0.id] } ?? [])
            try? database.setInLibrary(mediaId: persisted.id, inLibrary: true, categoryIds: categories)
        } else {
            try? database.setInLibrary(mediaId: persisted.id, inLibrary: false)
        }
        reloadAll()
    }

    func toggleLibraryQuick(media: MediaItem) {
        if isInLibrary(media) {
            setInLibrary(media: media, inLibrary: false)
        } else {
            let defaultCat = categories(for: media.kind).first.map { [$0.id] } ?? []
            setInLibrary(media: media, inLibrary: true, categoryIds: defaultCat)
        }
    }

    func setCategories(mediaId: Int64, categoryIds: [Int64], removeIfEmpty: Bool = true) {
        if categoryIds.isEmpty && removeIfEmpty {
            try? database.setInLibrary(mediaId: mediaId, inLibrary: false)
        } else {
            try? database.setInLibrary(mediaId: mediaId, inLibrary: true, categoryIds: categoryIds)
        }
        reloadAll()
    }

    func bulkRemoveFromLibrary(mediaIds: Set<Int64>, kind: MediaKind, deleteDownloads: Bool) {
        for id in mediaIds {
            if deleteDownloads {
                let matching = downloads.records.filter { $0.mediaId == id && $0.kind == kind }
                for dl in matching {
                    downloads.remove(id: dl.id, deleteFile: true)
                }
            }
            try? database.setInLibrary(mediaId: id, inLibrary: false)
        }
        reloadAll()
    }

    func bulkMoveCategories(mediaIds: Set<Int64>, categoryIds: [Int64]) {
        for id in mediaIds {
            try? database.setInLibrary(mediaId: id, inLibrary: !categoryIds.isEmpty, categoryIds: categoryIds)
        }
        reloadAll()
    }

    func bulkMarkAllUnits(mediaIds: Set<Int64>, kind: MediaKind, completed: Bool) {
        for id in mediaIds {
            if kind == .video {
                let eps = (try? database.fetchEpisodes(mediaId: id)) ?? []
                for ep in eps {
                    try? database.setEpisodeWatched(id: ep.id, watched: completed)
                }
            } else {
                let chs = (try? database.fetchChapters(mediaId: id)) ?? []
                for ch in chs {
                    try? database.setChapterRead(id: ch.id, read: completed)
                }
            }
        }
        reloadAll()
    }

    // MARK: - Covers

    func saveCustomCover(mediaId: Int64, data: Data) {
        let target = coversDirectory.appendingPathComponent("cover-\(mediaId).jpg")
        try? data.write(to: target, options: .atomic)
        try? database.setCustomCover(mediaId: mediaId, path: target.path)
        reloadAll()
    }

    func resetCustomCover(mediaId: Int64) {
        if let item = try? database.fetchMediaItem(id: mediaId), let path = item.customCoverPath {
            try? FileManager.default.removeItem(atPath: path)
        }
        try? database.setCustomCover(mediaId: mediaId, path: nil)
        reloadAll()
    }

    // MARK: - Playback & Reading

    func startVideoPlayback(media: MediaItem, episode: EpisodeItem, queue: [EpisodeItem], streams: [VideoStream]) {
        if !preferences.incognitoMode {
            try? database.recordHistory(
                mediaId: media.id,
                itemId: episode.id,
                mediaTitle: media.title,
                itemTitle: episode.name,
                kind: .video
            )
            reloadAll()
        }
        activePlayback = ActivePlaybackRequest(media: media, episode: episode, queue: queue, streams: streams)
    }

    func saveVideoProgress(episodeId: Int64, positionMs: Int64, durationMs: Int64, deltaViewingMs: Int64) {
        guard !preferences.incognitoMode else { return }
        let threshold = preferences.completionThreshold
        let completed = durationMs > 0 && (Double(positionMs) / Double(durationMs)) >= threshold
        try? database.updateEpisodeProgress(
            id: episodeId,
            positionMs: positionMs,
            durationMs: durationMs,
            addViewingTimeMs: deltaViewingMs,
            watched: completed
        )
        continueWatching = (try? database.fetchContinueWatching(limit: 12)) ?? []
    }

    func startComicReader(media: MediaItem, chapter: ChapterItem, chapters: [ChapterItem]) {
        if !preferences.incognitoMode {
            try? database.recordHistory(
                mediaId: media.id,
                itemId: chapter.id,
                mediaTitle: media.title,
                itemTitle: chapter.name,
                kind: .comic
            )
            reloadAll()
        }
        activeReader = ActiveReaderRequest(media: media, chapter: chapter, chapters: chapters)
    }

    func saveComicProgress(chapterId: Int64, page: Int, totalPages: Int) {
        guard !preferences.incognitoMode else { return }
        let read = totalPages > 0 && page >= totalPages - 1
        try? database.updateChapterProgress(id: chapterId, lastPageRead: page, pageCount: totalPages, read: read)
    }

    // MARK: - Local CBZ Comic Import

    func importLocalCBZ(from url: URL) throws -> MediaItem {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let localDir = docs.appendingPathComponent("LocalComics", isDirectory: true)
        try FileManager.default.createDirectory(at: localDir, withIntermediateDirectories: true)

        let fileName = url.lastPathComponent
        let dest = localDir.appendingPathComponent(fileName)
        if FileManager.default.fileExists(atPath: dest.path) {
            try FileManager.default.removeItem(at: dest)
        }
        try FileManager.default.copyItem(at: url, to: dest)

        let entries = try CBZReader.listImageEntries(in: dest)
        guard !entries.isEmpty else { throw CBZError.emptyArchive }

        let baseTitle = url.deletingPathExtension().lastPathComponent
        let defaultCat = comicCategories.first.map { [$0.id] } ?? []
        let media = MediaItem(
            id: 0,
            sourceId: "local.cbz",
            url: dest.lastPathComponent,
            title: baseTitle,
            kind: .comic,
            author: "Local Archive",
            artist: "",
            summary: "Imported CBZ archive with \(entries.count) pages.",
            status: .completed,
            genres: ["Local"],
            coverURL: nil,
            customCoverPath: nil,
            inLibrary: true,
            categoryIds: defaultCat,
            fetchType: .episodes,
            parentUrl: nil,
            seasonOrder: 0,
            displayFlags: 0,
            lastUpdated: Date(),
            lastFetched: Date(),
            createdAt: Date()
        )
        let saved = try database.upsertMediaItem(media)
        try database.setInLibrary(mediaId: saved.id, inLibrary: true, categoryIds: defaultCat)

        // Extract first page as cover artwork.
        if let firstEntry = entries.first,
           let coverData = try? CBZReader.extractImageData(from: dest, entry: firstEntry) {
            saveCustomCover(mediaId: saved.id, data: coverData)
        }

        let chapter = ChapterItem(
            id: 0,
            mediaId: saved.id,
            url: dest.lastPathComponent,
            name: baseTitle,
            chapterNumber: 1,
            scanlator: "CBZ",
            uploadDate: Date(),
            dateFetched: Date(),
            read: false,
            lastPageRead: 0,
            pageCount: entries.count,
            bookmarked: false,
            localArchivePath: dest.path,
            lastReadAt: nil
        )
        try database.upsertChapters([chapter], for: saved.id)
        reloadAll()
        return saved
    }

    // MARK: - Repositories & Extensions

    func addRepository(rawURL: String, expectedKind: MediaKind) async throws -> ExtensionRepo {
        let (repo, entries) = try await ExtensionManager.fetchRepository(rawURL: rawURL, expectedKind: expectedKind)
        if let existing = repos.first(where: { $0.indexUrl == repo.indexUrl }) {
            if !existing.signingKey.isEmpty && !repo.signingKey.isEmpty &&
                existing.signingKey.lowercased() != repo.signingKey.lowercased() {
                throw ExtensionRepoError.signingKeyMismatch(expected: existing.signingKey, actual: repo.signingKey)
            }
            throw ExtensionRepoError.duplicateRepository
        }
        try database.upsertRepo(repo)
        mergeRepoEntries(entries)
        reloadAll()
        return repo
    }

    func refreshRepositories(kind: MediaKind? = nil) async {
        let targets = repos.filter { kind == nil || $0.kind == kind }
        var failures: [String] = []
        for repo in targets {
            do {
                let (updatedRepo, entries) = try await ExtensionManager.fetchRepository(rawURL: repo.indexUrl, expectedKind: repo.kind)
                if !repo.signingKey.isEmpty &&
                    repo.signingKey.lowercased() != updatedRepo.signingKey.lowercased() {
                    failures.append("\(repo.name): publisher signing key changed")
                    continue
                }
                try database.upsertRepo(updatedRepo)
                mergeRepoEntries(entries)
            } catch {
                failures.append("\(repo.name): \(error.localizedDescription)")
            }
        }
        reloadAll()
        statusBanner = failures.isEmpty ? nil : failures.joined(separator: "\n")
    }

    func removeRepository(_ repo: ExtensionRepo) {
        try? database.deleteRepo(indexUrl: repo.indexUrl)
        // Remove uninstalled catalog entries tied to this repo while preserving installed copies.
        for ext in extensions where ext.repoUrl == repo.indexUrl && !ext.installed {
            try? database.deleteExtension(pkg: ext.pkg)
        }
        reloadAll()
    }

    func installOrUpdateExtensionPackage(_ ext: ExtensionEntry) async throws {
        let members = extensionPackageMembers(ext)
        // Validate every download before writing any member, as one APK install would.
        var prepared: [ExtensionEntry] = []
        for member in members {
            var updated = member
            let target = member.hasCompatibleUpdate ? (member.updateScriptUrl ?? member.scriptUrl) : member.scriptUrl
            guard let target else { throw ExtensionRepoError.invalidURL }
            let hash = member.hasCompatibleUpdate ? member.updateSHA256 : member.sha256
            updated.scriptCode = try await ExtensionManager.downloadAndVerifyScript(from: target, expectedSHA256: hash)
            updated.installed = true
            updated.loadError = nil
            if member.hasCompatibleUpdate, let version = member.updateVersion, let code = member.updateVersionCode {
                updated.version = version
                updated.versionCode = code
                updated.scriptUrl = target
                updated.sha256 = member.updateSHA256
                updated.baseUrl = member.updateBaseUrl ?? member.baseUrl
                updated.updateVersion = nil
                updated.updateVersionCode = nil
                updated.updateScriptUrl = nil
                updated.updateSHA256 = nil
                updated.updateBaseUrl = nil
            }
            prepared.append(updated)
        }
        // Preserve source preferences changed while a multi-language download was running.
        let latestPreferences = prepared.map { entry in
            var copy = entry
            if let current = extensionByPkg(entry.pkg) {
                copy.enabled = current.enabled
                copy.pinned = current.pinned
                copy.hidden = current.hidden
            }
            return copy
        }
        try database.upsertExtensionPackage(latestPreferences)
        reloadAll()
    }

    func installOrUpdateExtension(_ ext: ExtensionEntry) async throws {
        let targetURL = ext.hasCompatibleUpdate ? (ext.updateScriptUrl ?? ext.scriptUrl) : ext.scriptUrl
        guard let targetURL else {
            throw ExtensionRepoError.invalidURL
        }
        let expectedSHA = ext.hasCompatibleUpdate ? ext.updateSHA256 : ext.sha256
        let code = try await ExtensionManager.downloadAndVerifyScript(from: targetURL, expectedSHA256: expectedSHA)
        var updated = ext
        updated.scriptCode = code
        updated.installed = true
        // Preserve enabled/pinned/hidden preferences during upgrades.
        updated.enabled = ext.enabled
        updated.loadError = nil
        if ext.hasCompatibleUpdate, let uv = ext.updateVersion, let uvc = ext.updateVersionCode {
            updated.version = uv
            updated.versionCode = uvc
            updated.scriptUrl = targetURL
            updated.sha256 = ext.updateSHA256
            updated.baseUrl = ext.updateBaseUrl ?? ext.baseUrl
            updated.updateVersion = nil
            updated.updateVersionCode = nil
            updated.updateScriptUrl = nil
            updated.updateSHA256 = nil
            updated.updateBaseUrl = nil
        }
        try database.upsertExtension(updated)
        reloadAll()
    }

    func importLocalJSExtension(from url: URL, kind: MediaKind) throws {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        guard data.count <= 3 * 1024 * 1024 else {
            throw JSRuntimeError.invalidPackage("Package exceeds 3 MiB.")
        }
        if let pkg = try? JSONDecoder().decode(JSPackage.self, from: data) {
            guard pkg.sourceId.allSatisfy(\.isNumber),
                  let sourceId = Int64(pkg.sourceId), sourceId > 0 else {
                throw JSRuntimeError.invalidPackage("sourceId must be a positive decimal string.")
            }
            guard pkg.pkg.count <= 160,
                  pkg.pkg.range(of: #"^[A-Za-z0-9_.-]+$"#, options: .regularExpression) != nil else {
                throw JSRuntimeError.invalidPackage("Invalid package ID.")
            }
            guard pkg.kind == kind, pkg.apiVersion ?? 1 == 1 else {
                throw JSRuntimeError.invalidPackage("Unsupported extension API or media kind.")
            }
            guard !pkg.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  pkg.versionCode ?? 1 > 0,
                  ExtensionHTTP.isAllowedURL(pkg.baseUrl, allowHTTP: true) else {
                throw JSRuntimeError.invalidPackage("Invalid package name, version, or source URL.")
            }
            guard pkg.script.utf8.count <= 2 * 1024 * 1024 else {
                throw JSRuntimeError.invalidPackage("Script exceeds 2 MiB.")
            }
            let existing = extensionByPkg(pkg.pkg)
            if let existing {
                guard existing.stableSourceId == pkg.sourceId, existing.kind == pkg.kind else {
                    throw JSRuntimeError.invalidPackage("Updates must preserve source identity and media kind.")
                }
                guard pkg.versionCode ?? 1 >= existing.versionCode else {
                    throw JSRuntimeError.invalidPackage("Extension downgrade rejected.")
                }
            }
            if extensions.contains(where: { $0.pkg != pkg.pkg && $0.stableSourceId == pkg.sourceId }) {
                throw JSRuntimeError.invalidPackage("Source ID already installed.")
            }
            let runtime = try JSRuntime(validationOnly: true)
            try runtime.evaluate(pkg.script)

            let entry = ExtensionEntry(
                pkg: pkg.pkg,
                name: pkg.name,
                version: "\(pkg.versionCode ?? 1)",
                versionCode: pkg.versionCode ?? 1,
                libVersion: 1.0,
                kind: pkg.kind,
                language: pkg.language ?? "en",
                isNSFW: (pkg.nsfw ?? 1) != 0,
                repoUrl: nil,
                scriptUrl: nil,
                iconUrl: nil,
                sha256: NetworkClient.sha256Hex(data),
                baseUrl: pkg.baseUrl,
                installed: true,
                enabled: existing?.enabled ?? true,
                pinned: existing?.pinned ?? false,
                hidden: existing?.hidden ?? false,
                scriptCode: pkg.script,
                loadError: nil,
                updateVersion: nil,
                updateVersionCode: nil,
                updateScriptUrl: nil,
                stableSourceId: pkg.sourceId
            )
            try database.upsertExtension(entry)
            reloadAll()
            return
        }

        let code = String(decoding: data, as: UTF8.self)
        let runtime = try JSRuntime()
        try runtime.evaluate(code)

        let name = url.deletingPathExtension().lastPathComponent
        let pkg = "local.\(kind.rawValue).\(name.lowercased().replacingOccurrences(of: " ", with: "_"))"
        let entry = ExtensionEntry(
            pkg: pkg,
            name: name,
            version: "1.0.0",
            versionCode: 1,
            libVersion: 1.0,
            kind: kind,
            language: "en",
            isNSFW: false,
            repoUrl: nil,
            scriptUrl: nil,
            iconUrl: nil,
            sha256: NetworkClient.sha256Hex(data),
            baseUrl: nil,
            installed: true,
            enabled: true,
            pinned: false,
            hidden: false,
            scriptCode: code,
            loadError: nil,
            updateVersion: nil,
            updateVersionCode: nil,
            updateScriptUrl: nil
        )
        try database.upsertExtension(entry)
        reloadAll()
    }

    func toggleExtensionFlag(_ ext: ExtensionEntry, enabled: Bool? = nil, pinned: Bool? = nil, hidden: Bool? = nil) {
        var copy = ext
        if let enabled { copy.enabled = enabled }
        if let pinned { copy.pinned = pinned }
        if let hidden { copy.hidden = hidden }
        try? database.upsertExtension(copy)
        reloadAll()
    }

    func uninstallExtension(_ ext: ExtensionEntry) {
        if ext.repoUrl == nil {
            try? database.deleteExtension(pkg: ext.pkg)
        } else {
            var copy = ext
            copy.installed = false
            copy.scriptCode = nil
            copy.loadError = nil
            try? database.upsertExtension(copy)
        }
        reloadAll()
    }

    private func mergeRepoEntries(_ entries: [ExtensionEntry]) {
        for incoming in entries {
            if extensions.contains(where: { $0.pkg != incoming.pkg && $0.stableSourceId != nil && $0.stableSourceId == incoming.stableSourceId }) { continue }
            if var existing = extensionByPkg(incoming.pkg) {
                guard existing.repoUrl == incoming.repoUrl,
                      existing.kind == incoming.kind,
                      existing.stableSourceId == incoming.stableSourceId else { continue }
                if existing.installed {
                    if incoming.versionCode > existing.versionCode {
                        existing.updateVersion = incoming.version
                        existing.updateVersionCode = incoming.versionCode
                        existing.updateScriptUrl = incoming.scriptUrl
                        existing.updateSHA256 = incoming.sha256
                        existing.updateBaseUrl = incoming.baseUrl
                    }
                    existing.packageGroup = incoming.packageGroup
                    existing.iconUrl = incoming.iconUrl ?? existing.iconUrl
                    try? database.upsertExtension(existing)
                } else {
                    try? database.upsertExtension(incoming)
                }
            } else {
                try? database.upsertExtension(incoming)
            }
        }
    }

    // MARK: - Library Refresh

    func refreshLibrary(kind: MediaKind) async {
        guard !isRefreshingLibrary else { return }
        isRefreshingLibrary = true
        defer { isRefreshingLibrary = false }

        let items = kind == .video ? videoLibrary : comicLibrary
        for item in items {
            guard let ext = extensionByPkg(item.sourceId), ext.installed, ext.scriptCode != nil else {
                continue
            }
            if let fresh = try? await JSExtensionExecutor.fetchDetails(ext: ext, url: item.url) {
                var merged = fresh
                merged.id = item.id
                merged.inLibrary = true
                merged.categoryIds = item.categoryIds
                _ = try? database.upsertMediaItem(merged)
            }
            if kind == .video {
                if let eps = try? await JSExtensionExecutor.fetchEpisodes(ext: ext, url: item.url, mediaId: item.id) {
                    try? database.upsertEpisodes(eps, for: item.id)
                }
            } else {
                if let chs = try? await JSExtensionExecutor.fetchChapters(ext: ext, url: item.url, mediaId: item.id) {
                    try? database.upsertChapters(chs, for: item.id)
                }
            }
        }
        if kind == .video {
            preferences.lastLibraryUpdateVideo = Date()
        } else {
            preferences.lastLibraryUpdateComic = Date()
        }
        reloadAll()
    }
}

struct MediaUnitSummary: Equatable {
    var total: Int = 0
    var completed: Int = 0
    var unfinished: Int = 0
    var downloaded: Int = 0
    var started: Bool = false
    var lastActivityAt: Date?
    var latestUnitDate: Date?
    var latestFetchDate: Date?
    var totalViewingTimeMs: Int64 = 0
}
