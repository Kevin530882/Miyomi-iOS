import Foundation
import Observation

@MainActor
@Observable
final class DownloadManager {
    private let database: MiyomiDatabase
    var records: [DownloadRecord] = []
    private var activeTasks: [String: Task<Void, Never>] = [:]

    private var downloadsDir: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return docs.appendingPathComponent("Downloads", isDirectory: true)
    }

    init(database: MiyomiDatabase) {
        self.database = database
        try? FileManager.default.createDirectory(at: downloadsDir, withIntermediateDirectories: true)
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
                let data = try await NetworkClient.shared.fetchData(from: url, headers: headers)
                try Task.checkCancellation()
                try data.write(to: destination, options: .atomic)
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
