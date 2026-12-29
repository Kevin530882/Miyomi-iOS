import Foundation

/// Session cache like Android's 15-minute, eight-source video-home cache.
/// Holds source metadata only; streams and signed page URLs are always resolved fresh.
actor SourceMetadataCache {
    struct Key: Hashable, Sendable {
        let package: String
        let source: String
        let operation: String
        let arguments: [String]
    }
    private struct Entry {
        let data: Data
        let createdAt: Date
        var accessed: UInt64
    }
    static let shared = SourceMetadataCache()
    static let lifetime: TimeInterval = 15 * 60
    private let maxBytes: Int
    private let maxEntries: Int
    private let maxSources: Int
    private let now: @Sendable () -> Date
    private var entries: [Key: Entry] = [:]
    private var requests: [Key: Task<Data, Error>] = [:]
    private var clock: UInt64 = 0

    init(maxBytes: Int = 8 * 1024 * 1024, maxEntries: Int = 128, maxSources: Int = 8, now: @escaping @Sendable () -> Date = { Date() }) {
        self.maxBytes = maxBytes
        self.maxEntries = maxEntries
        self.maxSources = maxSources
        self.now = now
    }

    func response(for key: Key, forceRefresh: Bool = false, load: @escaping @Sendable () async throws -> Data) async throws -> Data {
        if !forceRefresh, let cached = data(for: key) { return cached }
        if let task = requests[key] { return try await task.value }
        let task = Task { try await load() }
        requests[key] = task
        defer { requests[key] = nil }
        let result = try await task.value
        store(result, for: key)
        return result
    }

    func data(for key: Key, allowExpired: Bool = false) -> Data? {
        guard var entry = entries[key] else { return nil }
        let age = now().timeIntervalSince(entry.createdAt)
        guard age >= 0, allowExpired || age < Self.lifetime else { return nil }
        clock &+= 1
        entry.accessed = clock
        entries[key] = entry
        return entry.data
    }

    func store(_ data: Data, for key: Key, createdAt: Date? = nil) {
        guard data.count <= maxBytes else { return }
        clock &+= 1
        entries[key] = Entry(data: data, createdAt: createdAt ?? now(), accessed: clock)
        while Set(entries.keys.map(\.source)).count > maxSources {
            let sources = Dictionary(grouping: entries, by: { $0.key.source })
            guard let oldestSource = sources.min(by: {
                ($0.value.map { $0.value.accessed }.max() ?? 0) < ($1.value.map { $0.value.accessed }.max() ?? 0)
            })?.key else { break }
            entries = entries.filter { $0.key.source != oldestSource }
        }
        while entries.count > maxEntries || entries.values.reduce(0, { $0 + $1.data.count }) > maxBytes {
            guard let oldest = entries.min(by: { $0.value.accessed < $1.value.accessed })?.key else { break }
            entries.removeValue(forKey: oldest)
        }
    }

    func invalidate(package: String) {
        entries = entries.filter { $0.key.package != package }
    }
}

struct VideoHomeSnapshot: Codable {
    let popular: [MediaItem]
    let latest: [MediaItem]
    let browsePage: Int
    let browseHasNext: Bool
    let fetchedAt: Date

    var isFresh: Bool {
        let age = Date().timeIntervalSince(fetchedAt)
        return age >= 0 && age < SourceMetadataCache.lifetime
    }
}
