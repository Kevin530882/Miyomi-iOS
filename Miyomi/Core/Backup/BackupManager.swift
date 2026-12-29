import Foundation

enum BackupError: Error, LocalizedError {
    case unsupportedFormat

    var errorDescription: String? {
        switch self {
        case .unsupportedFormat:
            return "File does not match Miyomi iOS backup or Miyomi Android video JSON format."
        }
    }
}

struct BackupImportSummary {
    let mediaCount: Int
    let episodeCount: Int
    let chapterCount: Int
    let repoCount: Int
    let skippedKeyConflicts: Int
}

enum BackupManager {
    static func exportBackup(from database: MiyomiDatabase) throws -> Data {
        let payload = BackupPayload(
            formatVersion: 1,
            createdAt: Date(),
            categories: try database.fetchCategories(),
            mediaItems: try database.fetchAllMediaItems(),
            episodes: try database.fetchAllEpisodes(),
            chapters: try database.fetchAllChapters(),
            history: try database.fetchHistory(limit: 500),
            repos: try database.fetchRepos(),
            trackerLinks: try database.fetchTrackerLinks()
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(payload)
    }

    static func importBackup(data: Data, into database: MiyomiDatabase) throws -> BackupImportSummary {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        if let payload = try? decoder.decode(BackupPayload.self, from: data) {
            return try applyIOSBackup(payload, into: database)
        }

        let plainDecoder = JSONDecoder()
        if let androidVideo = try? plainDecoder.decode(AndroidVideoBackupPayload.self, from: data),
           androidVideo.entries != nil || androidVideo.titles != nil || androidVideo.categories != nil {
            return try applyAndroidVideoBackup(androidVideo, into: database)
        }

        throw BackupError.unsupportedFormat
    }

    private static func applyIOSBackup(_ payload: BackupPayload, into database: MiyomiDatabase) throws -> BackupImportSummary {
        var categoryIdMap: [Int64: Int64] = [:]
        let existingCategories = try database.fetchCategories()
        for cat in payload.categories {
            if let match = existingCategories.first(where: { $0.kind == cat.kind && $0.name.lowercased() == cat.name.lowercased() }) {
                categoryIdMap[cat.id] = match.id
            } else {
                let created = try database.addCategory(name: cat.name, kind: cat.kind)
                categoryIdMap[cat.id] = created.id
            }
        }

        var mediaIdMap: [Int64: Int64] = [:]
        for item in payload.mediaItems {
            var copy = item
            copy.categoryIds = item.categoryIds.compactMap { categoryIdMap[$0] }
            let saved = try database.upsertMediaItem(copy)
            if item.inLibrary {
                try database.setInLibrary(mediaId: saved.id, inLibrary: true, categoryIds: copy.categoryIds)
            }
            mediaIdMap[item.id] = saved.id
        }

        var epCount = 0
        let epsByMedia = Dictionary(grouping: payload.episodes, by: \.mediaId)
        for (oldId, eps) in epsByMedia {
            guard let newId = mediaIdMap[oldId] else { continue }
            let remapped = eps.map { ep -> EpisodeItem in
                var copy = ep
                copy.mediaId = newId
                return copy
            }
            try database.upsertEpisodes(remapped, for: newId)
            epCount += remapped.count
        }

        var chCount = 0
        let chsByMedia = Dictionary(grouping: payload.chapters, by: \.mediaId)
        for (oldId, chs) in chsByMedia {
            guard let newId = mediaIdMap[oldId] else { continue }
            let remapped = chs.map { ch -> ChapterItem in
                var copy = ch
                copy.mediaId = newId
                return copy
            }
            try database.upsertChapters(remapped, for: newId)
            chCount += remapped.count
        }

        // Preserve pinned signing keys: never silently replace a different key (handoff rule).
        let existingRepos = try database.fetchRepos()
        var skippedConflicts = 0
        var addedRepos = 0
        for repo in payload.repos {
            if let existing = existingRepos.first(where: { $0.indexUrl == repo.indexUrl }),
               !existing.signingKey.isEmpty,
               !repo.signingKey.isEmpty,
               existing.signingKey.lowercased() != repo.signingKey.lowercased() {
                skippedConflicts += 1
                continue
            }
            try database.upsertRepo(repo)
            addedRepos += 1
        }

        for link in payload.trackerLinks {
            guard let newMediaId = mediaIdMap[link.mediaId] else { continue }
            var copy = link
            copy.mediaId = newMediaId
            try database.upsertTrackerLink(copy)
        }

        return BackupImportSummary(
            mediaCount: mediaIdMap.count,
            episodeCount: epCount,
            chapterCount: chCount,
            repoCount: addedRepos,
            skippedKeyConflicts: skippedConflicts
        )
    }

    private static func applyAndroidVideoBackup(
        _ payload: AndroidVideoBackupPayload,
        into database: MiyomiDatabase
    ) throws -> BackupImportSummary {
        var existingCategories = try database.fetchCategories(kind: .video)
        for cat in payload.categories ?? [] {
            let name = cat.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { continue }
            if !existingCategories.contains(where: { $0.name.lowercased() == name.lowercased() }) {
                if let created = try? database.addCategory(name: name, kind: .video) {
                    existingCategories.append(created)
                }
            }
        }

        var mediaCount = 0
        var epCount = 0
        let titles = payload.entries ?? payload.titles ?? []
        for title in titles {
            guard let sourceId = title.sourceId, let url = title.url, let name = title.title else { continue }
            let catIds = (title.categories ?? []).compactMap { catName in
                existingCategories.first(where: { $0.name.lowercased() == catName.lowercased() })?.id
            }
            let item = MediaItem(
                id: 0,
                sourceId: "\(sourceId)",
                url: url,
                title: name,
                kind: .video,
                author: title.author ?? "",
                artist: "",
                summary: title.description ?? "",
                status: .unknown,
                genres: title.genres ?? [],
                coverURL: title.coverUrl.flatMap(URL.init(string:)),
                customCoverPath: nil,
                inLibrary: true,
                categoryIds: catIds,
                fetchType: title.fetchType == "Seasons" ? .seasons : .episodes,
                parentUrl: title.parentUrl,
                seasonOrder: title.seasonOrder ?? 0,
                displayFlags: 0,
                lastUpdated: Date(),
                lastFetched: Date(),
                createdAt: Date()
            )
            let saved = try database.upsertMediaItem(item)
            try database.setInLibrary(mediaId: saved.id, inLibrary: true, categoryIds: catIds)
            mediaCount += 1

            let episodes = (title.entries ?? title.episodes ?? []).compactMap { ep -> EpisodeItem? in
                guard let epUrl = ep.url, let epName = ep.name else { return nil }
                let parsed = EpisodeRecognition.parse(name: epName)
                return EpisodeItem(
                    id: 0,
                    mediaId: saved.id,
                    url: epUrl,
                    name: epName,
                    seasonNumber: parsed.season,
                    episodeNumber: parsed.episode,
                    server: "",
                    uploadDate: nil,
                    dateFetched: Date(),
                    watched: ep.watched ?? ep.seen ?? false,
                    positionMs: ep.positionMs ?? ep.watchedMillis ?? 0,
                    durationMs: ep.durationMs ?? 0,
                    viewingTimeMs: ep.viewingTimeMs ?? 0,
                    bookmarked: false,
                    localFilePath: nil,
                    lastWatchedAt: nil
                )
            }
            if !episodes.isEmpty {
                try database.upsertEpisodes(episodes, for: saved.id)
                epCount += episodes.count
            }
        }

        let existingRepos = try database.fetchRepos(kind: .video)
        var repoCount = 0
        var skippedConflicts = 0
        for repo in payload.repositories ?? [] {
            guard let indexUrl = repo.indexUrl, !indexUrl.isEmpty else { continue }
            let key = repo.signingKey ?? ""
            if let existing = existingRepos.first(where: { $0.indexUrl == indexUrl }),
               !existing.signingKey.isEmpty,
               !key.isEmpty,
               existing.signingKey.lowercased() != key.lowercased() {
                skippedConflicts += 1
                continue
            }
            let baseUrl: String
            if let slash = indexUrl.lastIndex(of: "/") {
                baseUrl = String(indexUrl[..<slash])
            } else {
                baseUrl = indexUrl
            }
            try database.upsertRepo(
                ExtensionRepo(
                    indexUrl: indexUrl,
                    baseUrl: baseUrl,
                    name: repo.name ?? "Video Repo",
                    signingKey: key,
                    website: repo.website ?? baseUrl,
                    kind: .video,
                    lastRefreshed: nil
                )
            )
            repoCount += 1
        }

        return BackupImportSummary(
            mediaCount: mediaCount,
            episodeCount: epCount,
            chapterCount: 0,
            repoCount: repoCount,
            skippedKeyConflicts: skippedConflicts
        )
    }
}
