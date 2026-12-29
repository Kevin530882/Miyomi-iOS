import Foundation
import Observation

struct SyncKeyValue: Codable, Hashable {
    let kind: String
    let sourceId: String
    let url: String
    let unitUrl: String
    let field: String
}

struct SyncWireRecord: Codable, Hashable {
    let key: SyncKeyValue
    let value: SyncJSONValue
    let revision: Int64
    let device: String
}

struct SyncJSONValue: Codable, Hashable {
    let object: [String: String]?
    let boolean: Bool?
    let integer: Int64?

    init(_ value: Any) {
        if let object = value as? [String: String] {
            self.object = object
            self.boolean = nil
            self.integer = nil
        } else if let boolean = value as? Bool {
            self.object = nil
            self.boolean = boolean
            self.integer = nil
        } else if let integer = value as? Int64 {
            self.object = nil
            self.boolean = nil
            self.integer = integer
        } else {
            self.object = nil
            self.boolean = nil
            self.integer = nil
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let object = try? container.decode([String: String].self) {
            self.object = object
            self.boolean = nil
            self.integer = nil
        } else if let boolean = try? container.decode(Bool.self) {
            self.object = nil
            self.boolean = boolean
            self.integer = nil
        } else if let integer = try? container.decode(Int64.self) {
            self.object = nil
            self.boolean = nil
            self.integer = integer
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unsupported sync value")
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        if let object { try container.encode(object) }
        else if let boolean { try container.encode(boolean) }
        else if let integer { try container.encode(integer) }
        else { throw EncodingError.invalidValue(NSNull(), .init(codingPath: [], debugDescription: "Empty sync value")) }
    }
}

struct SyncDocumentWire: Codable {
    let version: Int
    let records: [SyncWireRecord]
}

struct SyncDocumentResponse: Codable {
    let ok: Bool?
    let error: String?
    let document: SyncDocumentWire?
}

@MainActor
@Observable
final class CloudSyncManager {
    private let store: AppStore
    private let defaults: UserDefaults
    private let stateURL: URL
    private var records: [SyncWireRecord] = []

    var endpoint: String {
        didSet { defaults.set(endpoint, forKey: "cloud_sync_endpoint") }
    }
    var automaticSync: Bool {
        didSet { defaults.set(automaticSync, forKey: "cloud_sync_enabled") }
    }
    var lastSuccess: Date? {
        didSet {
            if let lastSuccess { defaults.set(lastSuccess.timeIntervalSince1970, forKey: "cloud_sync_last_success") }
            else { defaults.removeObject(forKey: "cloud_sync_last_success") }
        }
    }
    var statusError: String?
    var isSyncing = false

    init(store: AppStore, defaults: UserDefaults = .standard) {
        self.store = store
        self.defaults = defaults
        endpoint = defaults.string(forKey: "cloud_sync_endpoint") ?? ""
        automaticSync = defaults.bool(forKey: "cloud_sync_enabled")
        if let timestamp = defaults.object(forKey: "cloud_sync_last_success") as? Double {
            lastSuccess = Date(timeIntervalSince1970: timestamp)
        } else {
            lastSuccess = nil
        }
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        stateURL = docs.appendingPathComponent("miyomi-sync-v1.json")
        loadState()
    }

    func setWriteKey(_ key: String) {
        KeychainStore.shared.setToken(key, for: "cloud_sync_write_key")
    }

    func writeKey() -> String {
        KeychainStore.shared.token(for: "cloud_sync_write_key") ?? ""
    }

    func syncNow() async {
        guard !isSyncing else { return }
        isSyncing = true
        statusError = nil
        defer { isSyncing = false }
        guard endpoint.hasPrefix("https://script.google.com/macros/s/"), endpoint.hasSuffix("/exec") else {
            statusError = "Enter the deployed Apps Script /exec URL."
            return
        }
        let key = writeKey()
        guard !key.isEmpty else {
            statusError = "Set the write key first."
            return
        }

        let snapshot = captureSnapshot()
        let maxRevision = records.map(\.revision).max() ?? 0
        var changed: [SyncWireRecord] = []
        var observed = Set<SyncKeyValue>()
        for (syncKey, value) in snapshot {
            observed.insert(syncKey)
            if let existing = records.first(where: { $0.key == syncKey }), existing.value == value {
                continue
            }
            changed.append(SyncWireRecord(
                key: syncKey,
                value: value,
                revision: maxRevision + 1,
                device: deviceId()
            ))
        }
        records = merge(records, changed)
        persistState()

        let documentWire = SyncDocumentWire(version: 1, records: records)
        guard let documentData = try? JSONEncoder().encode(documentWire) else {
            statusError = "Unable to encode sync document."
            return
        }
        guard let documentObject = try? JSONSerialization.jsonObject(with: documentData) as? [String: Any] else {
            statusError = "Unable to encode sync document."
            return
        }
        let body: [String: Any] = [
            "folderId": "1Xg5qxdQY5geaeTL7FJdGgTg7CSZdCLR6",
            "key": key,
            "document": documentObject
        ]
        guard let payload = try? JSONSerialization.data(withJSONObject: body, options: []) else {
            statusError = "Unable to encode sync payload."
            return
        }
        guard payload.count <= 10 * 1024 * 1024 else {
            statusError = "Sync payload exceeds 10 MiB."
            return
        }
        guard let url = URL(string: endpoint) else {
            statusError = "Invalid sync endpoint."
            return
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = payload
        request.timeoutInterval = 60

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard data.count <= 10 * 1024 * 1024 else {
                statusError = "Sync response exceeds 10 MiB."
                return
            }
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                statusError = "Sync bridge returned HTTP \(http.statusCode)."
                return
            }
            let decoded = try JSONDecoder().decode(SyncDocumentResponse.self, from: data)
            guard decoded.ok == true, let document = decoded.document else {
                statusError = decoded.error ?? "Sync bridge returned an invalid response."
                return
            }
            guard document.version == 1, document.records.count <= 100_000 else {
                statusError = "Unsupported or oversized sync document."
                return
            }
            records = merge(records, document.records)
            applyRecords(records)
            persistState()
            lastSuccess = Date()
        } catch {
            statusError = error.localizedDescription
        }
    }

    private func deviceId() -> String {
        if let existing = defaults.string(forKey: "cloud_sync_device_id") { return existing }
        let device = UUID().uuidString
        defaults.set(device, forKey: "cloud_sync_device_id")
        return device
    }

    private func loadState() {
        guard let data = try? Data(contentsOf: stateURL),
              let document = try? JSONDecoder().decode(SyncDocumentWire.self, from: data) else { return }
        records = document.records
    }

    private func persistState() {
        let document = SyncDocumentWire(version: 1, records: records)
        if let data = try? JSONEncoder().encode(document) {
            try? data.write(to: stateURL, options: .atomic)
        }
    }

    private func merge(_ first: [SyncWireRecord], _ second: [SyncWireRecord]) -> [SyncWireRecord] {
        var winners: [SyncKeyValue: SyncWireRecord] = [:]
        for record in first + second {
            if let existing = winners[record.key] {
                if record.revision > existing.revision ||
                    (record.revision == existing.revision &&
                     record.device.compare(existing.device, options: .literal, range: nil, locale: nil) == .orderedDescending) {
                    winners[record.key] = record
                }
            } else {
                winners[record.key] = record
            }
        }
        return Array(winners.values)
    }

    private func captureSnapshot() -> [SyncKeyValue: SyncJSONValue] {
        var snapshot: [SyncKeyValue: SyncJSONValue] = [:]
        for item in store.videoLibrary + store.comicLibrary {
            let kind = item.kind.rawValue
            func field(_ name: String, unitUrl: String = "", _ value: Any) {
                snapshot[SyncKeyValue(kind: kind, sourceId: item.sourceId, url: item.url, unitUrl: unitUrl, field: name)] =
                    SyncJSONValue(value)
            }
            field("metadata", [
                "title": item.title,
                "cover": item.coverURL?.absoluteString ?? "",
                "parentUrl": item.parentUrl ?? "",
                "fetchType": item.fetchType.rawValue.capitalized,
                "seasonNumber": "",
                "seasonOrder": "\(item.seasonOrder)",
                "description": item.summary,
                "author": item.author,
                "genre": item.genres.joined(separator: ", ")
            ])
            field("inLibrary", item.inLibrary)
            if item.kind == .video {
                for episode in (try? store.database.fetchEpisodes(mediaId: item.id)) ?? [] {
                    func unit(_ name: String, _ value: Any) {
                        field(name, unitUrl: episode.url, value)
                    }
                    unit("metadata", [
                        "name": episode.name,
                        "number": "\(episode.episodeNumber ?? -1)",
                        "seasonNumber": "\(episode.seasonNumber ?? 0)"
                    ])
                    unit("watched", episode.watched)
                    unit("position", Int64(episode.positionMs))
                    unit("duration", Int64(episode.durationMs))
                    unit("bookmark", episode.bookmarked)
                }
            } else {
                for chapter in (try? store.database.fetchChapters(mediaId: item.id)) ?? [] {
                    func unit(_ name: String, _ value: Any) {
                        field(name, unitUrl: chapter.url, value)
                    }
                    unit("metadata", [
                        "name": chapter.name,
                        "number": "\(chapter.chapterNumber ?? -1)"
                    ])
                    unit("read", chapter.read)
                    unit("page", Int64(chapter.lastPageRead))
                    unit("bookmark", chapter.bookmarked)
                }
            }
        }
        return snapshot
    }

    private func applyRecords(_ merged: [SyncWireRecord]) {
        for record in merged where record.key.field == "inLibrary" {
            guard let found = (store.videoLibrary + store.comicLibrary).first(where: {
                $0.sourceId == record.key.sourceId && $0.url == record.key.url
            }) else { continue }
            try? store.database.setInLibrary(mediaId: found.id, inLibrary: record.value.boolean ?? false)
        }
    }
}
