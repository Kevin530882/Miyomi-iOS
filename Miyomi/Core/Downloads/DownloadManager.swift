import Foundation
import Observation
import Network

@MainActor
@Observable
final class DownloadManager {
    private let database: MiyomiDatabase
    private let preferences: AppPreferences?
    var records: [DownloadRecord] = []
    private var activeTasks: [String: Task<Void, Never>] = [:]
    private let monitor = NWPathMonitor()
    private let monitorQueue = DispatchQueue(label: "Miyomi.DownloadNetwork")
    private var allowsExpensiveNetwork = true

    private var downloadsDir: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return docs.appendingPathComponent("Downloads", isDirectory: true)
    }

    init(database: MiyomiDatabase, preferences: AppPreferences? = nil) {
        self.database = database
        self.preferences = preferences
        try? FileManager.default.createDirectory(at: downloadsDir, withIntermediateDirectories: true)
        monitor.pathUpdateHandler = { [weak self] path in
            Task { @MainActor [weak self] in
                self?.allowsExpensiveNetwork = !path.isExpensive
            }
        }
        monitor.start(queue: monitorQueue)
        reload()
    }

    func reload() {
        records = (try? database.fetchDownloads()) ?? []
    }

    func record(for itemId: Int64, kind: MediaKind) -> DownloadRecord? {
        records.first { $0.itemId == itemId && $0.kind == kind }
    }

    func enqueueVideoDownload(media: MediaItem, episode: EpisodeItem, stream: VideoStream) {
        let id = "v-\(episode.id)"
        let record = DownloadRecord(
            id: id,
            mediaId: media.id,
            itemId: episode.id,
            kind: .video,
            mediaTitle: media.title,
            itemTitle: episode.name,
            sourceURL: stream.url.absoluteString,
            localPath: nil,
            progress: 0,
            state: .queued,
            errorMessage: nil,
            createdAt: Date()
        )
        try? database.upsertDownload(record)
        reload()
        startDownload(record: record, headers: stream.headers, fileExtension: stream.url.pathExtension.isEmpty ? "mp4" : stream.url.pathExtension)
    }

    func cancel(id: String) {
        activeTasks[id]?.cancel()
        activeTasks.removeValue(forKey: id)
        if var existing = records.first(where: { $0.id == id }) {
            existing.state = .paused
            try? database.upsertDownload(existing)
            reload()
        }
    }

    func retry(id: String) {
        guard var existing = records.first(where: { $0.id == id }) else { return }
        existing.state = .queued
        existing.errorMessage = nil
        try? database.upsertDownload(existing)
        reload()
        startDownload(record: existing, headers: [:], fileExtension: (URL(string: existing.sourceURL)?.pathExtension.isEmpty == false
            ? URL(string: existing.sourceURL)!.pathExtension
            : "mp4"))
    }

    func remove(id: String, deleteFile: Bool = true) {
        activeTasks[id]?.cancel()
        activeTasks.removeValue(forKey: id)
        if let existing = records.first(where: { $0.id == id }) {
            if deleteFile, let path = existing.localPath {
                try? FileManager.default.removeItem(atPath: path)
            }
            if existing.kind == .video {
                try? database.setEpisodeLocalPath(id: existing.itemId, path: nil)
            } else {
                try? database.setChapterLocalArchivePath(id: existing.itemId, path: nil)
            }
        }
        try? database.deleteDownload(id: id)
        reload()
    }

    private func startDownload(record: DownloadRecord, headers: [String: String], fileExtension: String) {
        activeTasks[record.id]?.cancel()
        let destination = downloadsDir.appendingPathComponent("\(record.id).\(fileExtension)")
        let db = self.database

        let task = Task { [weak self] in
            guard let self else { return }
            var current = record
            current.state = .downloading
            current.errorMessage = nil
            try? db.upsertDownload(current)
            self.reload()

            do {
                guard let url = URL(string: record.sourceURL) else {
                    throw NetworkError.invalidURL(record.sourceURL)
                }
                if self.preferences?.wifiOnlyDownloads == true,
                   self.allowsExpensiveNetwork {
                    throw NetworkError.httpStatus(0, "Wi-Fi-only downloads are enabled")
                }
                if url.pathExtension.lowercased() == "m3u8" {
                    throw NetworkError.invalidResponse
                }
                var request = URLRequest(url: url)
                request.timeoutInterval = 10
                headers.forEach { request.setValue($0.value, forHTTPHeaderField: $0.key) }
                let (tempURL, _) = try await URLSession.shared.download(for: request)
                try Task.checkCancellation()
                try? FileManager.default.removeItem(at: destination)
                try FileManager.default.moveItem(at: tempURL, to: destination)
                current.localPath = destination.path
                current.progress = 1.0
                current.state = .completed
                try? db.upsertDownload(current)
                if record.kind == .video {
                    try? db.setEpisodeLocalPath(id: record.itemId, path: destination.path)
                } else {
                    try? db.setChapterLocalArchivePath(id: record.itemId, path: destination.path)
                }
                self.reload()
            } catch is CancellationError {
                current.state = .paused
                try? db.upsertDownload(current)
                self.reload()
            } catch {
                current.state = .failed
                current.errorMessage = error.localizedDescription
                try? db.upsertDownload(current)
                self.reload()
            }
            self.activeTasks.removeValue(forKey: record.id)
        }
        activeTasks[record.id] = task
    }
}
