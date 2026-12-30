import Foundation

/// Full relational SQLite persistence mirroring Miyomi Android's comics + video_media.db schemas.
final class MiyomiDatabase {
    private let db: SQLiteDatabase
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    static func defaultDatabaseURL() -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return docs.appendingPathComponent("miyomi.db")
    }

    init(url: URL = MiyomiDatabase.defaultDatabaseURL()) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        self.db = try SQLiteDatabase(path: url.path)
        try migrate()
        try seedDefaultCategories()
    }

    private func migrate() throws {
        try db.execute("""
            CREATE TABLE IF NOT EXISTS categories (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                name TEXT NOT NULL,
                kind TEXT NOT NULL,
                sort_order INTEGER NOT NULL DEFAULT 0,
                UNIQUE(name, kind)
            );
        """)

        try db.execute("""
            CREATE TABLE IF NOT EXISTS media_items (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                source_id TEXT NOT NULL,
                url TEXT NOT NULL,
                title TEXT NOT NULL,
                kind TEXT NOT NULL,
                author TEXT NOT NULL DEFAULT '',
                artist TEXT NOT NULL DEFAULT '',
                summary TEXT NOT NULL DEFAULT '',
                status TEXT NOT NULL DEFAULT 'unknown',
                genres_json TEXT NOT NULL DEFAULT '[]',
                cover_url TEXT,
                custom_cover_path TEXT,
                in_library INTEGER NOT NULL DEFAULT 0,
                fetch_type TEXT NOT NULL DEFAULT 'episodes',
                parent_url TEXT,
                season_order INTEGER NOT NULL DEFAULT 0,
                display_flags INTEGER NOT NULL DEFAULT 0,
                last_updated REAL,
                last_fetched REAL,
                created_at REAL NOT NULL,
                UNIQUE(source_id, url)
            );
        """)

        try db.execute("""
            CREATE TABLE IF NOT EXISTS media_categories (
                media_id INTEGER NOT NULL REFERENCES media_items(id) ON DELETE CASCADE,
                category_id INTEGER NOT NULL REFERENCES categories(id) ON DELETE CASCADE,
                PRIMARY KEY(media_id, category_id)
            );
        """)

        try db.execute("""
            CREATE TABLE IF NOT EXISTS episodes (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                media_id INTEGER NOT NULL REFERENCES media_items(id) ON DELETE CASCADE,
                url TEXT NOT NULL,
                name TEXT NOT NULL,
                season_number INTEGER,
                episode_number REAL,
                server TEXT NOT NULL DEFAULT '',
                upload_date REAL,
                date_fetched REAL NOT NULL,
                watched INTEGER NOT NULL DEFAULT 0,
                position_ms INTEGER NOT NULL DEFAULT 0,
                duration_ms INTEGER NOT NULL DEFAULT 0,
                viewing_time_ms INTEGER NOT NULL DEFAULT 0,
                bookmarked INTEGER NOT NULL DEFAULT 0,
                local_file_path TEXT,
                last_watched_at REAL,
                UNIQUE(media_id, url)
            );
        """)

        try db.execute("""
            CREATE TABLE IF NOT EXISTS chapters (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                media_id INTEGER NOT NULL REFERENCES media_items(id) ON DELETE CASCADE,
                url TEXT NOT NULL,
                name TEXT NOT NULL,
                chapter_number REAL,
                scanlator TEXT NOT NULL DEFAULT '',
                upload_date REAL,
                date_fetched REAL NOT NULL,
                read INTEGER NOT NULL DEFAULT 0,
                last_page_read INTEGER NOT NULL DEFAULT 0,
                page_count INTEGER NOT NULL DEFAULT 0,
                bookmarked INTEGER NOT NULL DEFAULT 0,
                local_archive_path TEXT,
                last_read_at REAL,
                UNIQUE(media_id, url)
            );
        """)

        try db.execute("""
            CREATE TABLE IF NOT EXISTS history (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                media_id INTEGER NOT NULL REFERENCES media_items(id) ON DELETE CASCADE,
                item_id INTEGER NOT NULL,
                media_title TEXT NOT NULL,
                item_title TEXT NOT NULL,
                kind TEXT NOT NULL,
                timestamp REAL NOT NULL
            );
        """)

        try db.execute("""
            CREATE TABLE IF NOT EXISTS extension_repos (
                index_url TEXT PRIMARY KEY,
                base_url TEXT NOT NULL,
                name TEXT NOT NULL,
                signing_key TEXT NOT NULL DEFAULT '',
                website TEXT NOT NULL DEFAULT '',
                kind TEXT NOT NULL,
                last_refreshed REAL
            );
        """)

        try db.execute("""
            CREATE TABLE IF NOT EXISTS extensions (
                pkg TEXT PRIMARY KEY,
                name TEXT NOT NULL,
                version TEXT NOT NULL,
                version_code INTEGER NOT NULL,
                lib_version REAL NOT NULL DEFAULT 1.0,
                kind TEXT NOT NULL,
                language TEXT NOT NULL DEFAULT 'en',
                is_nsfw INTEGER NOT NULL DEFAULT 0,
                repo_url TEXT,
                script_url TEXT,
                icon_url TEXT,
                sha256 TEXT,
                base_url TEXT,
                installed INTEGER NOT NULL DEFAULT 0,
                enabled INTEGER NOT NULL DEFAULT 1,
                pinned INTEGER NOT NULL DEFAULT 0,
                hidden INTEGER NOT NULL DEFAULT 0,
                script_code TEXT,
                load_error TEXT,
                update_version TEXT,
                update_version_code INTEGER,
                update_script_url TEXT
            );
        """)
        try? db.execute("ALTER TABLE extensions ADD COLUMN stable_source_id TEXT;")
        try? db.execute("ALTER TABLE extensions ADD COLUMN package_group TEXT;")
        try? db.execute("ALTER TABLE extensions ADD COLUMN update_sha256 TEXT;")
        try? db.execute("ALTER TABLE extensions ADD COLUMN update_base_url TEXT;")

        try db.execute("""
            CREATE TABLE IF NOT EXISTS tracker_links (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                media_id INTEGER NOT NULL REFERENCES media_items(id) ON DELETE CASCADE,
                service TEXT NOT NULL,
                remote_id TEXT NOT NULL,
                remote_title TEXT NOT NULL,
                progress INTEGER NOT NULL DEFAULT 0,
                total_units INTEGER NOT NULL DEFAULT 0,
                score REAL NOT NULL DEFAULT 0,
                status TEXT NOT NULL DEFAULT 'IN_PROGRESS',
                last_synced_at REAL,
                UNIQUE(media_id, service)
            );
        """)

        try db.execute("""
            CREATE TABLE IF NOT EXISTS downloads (
                id TEXT PRIMARY KEY,
                media_id INTEGER NOT NULL,
                item_id INTEGER NOT NULL,
                kind TEXT NOT NULL,
                media_title TEXT NOT NULL,
                item_title TEXT NOT NULL,
                source_url TEXT NOT NULL,
                local_path TEXT,
                progress REAL NOT NULL DEFAULT 0,
                state TEXT NOT NULL DEFAULT 'queued',
                error_message TEXT,
                created_at REAL NOT NULL
            );
        """)
    }

    private func seedDefaultCategories() throws {
        let count = try db.query("SELECT COUNT(*) FROM categories WHERE kind = 'video';") { $0.int(0) }.first ?? 0
        if count == 0 {
            let defaults = ["Anime", "Movies", "TV", "18+"]
            for (index, name) in defaults.enumerated() {
                try db.run(
                    "INSERT OR IGNORE INTO categories (name, kind, sort_order) VALUES (?, ?, ?);",
                    bindings: [.text(name), .text("video"), .integer(Int64(index))]
                )
            }
        }
        let comicCount = try db.query("SELECT COUNT(*) FROM categories WHERE kind = 'comic';") { $0.int(0) }.first ?? 0
        if comicCount == 0 {
            try db.run(
                "INSERT OR IGNORE INTO categories (name, kind, sort_order) VALUES (?, ?, ?);",
                bindings: [.text("Default"), .text("comic"), .integer(0)]
            )
        }
    }

    // MARK: - Categories

    func fetchCategories(kind: MediaKind? = nil) throws -> [LibraryCategory] {
        if let kind {
            return try db.query(
                "SELECT id, name, kind, sort_order FROM categories WHERE kind = ? ORDER BY sort_order, name;",
                bindings: [.text(kind.rawValue)]
            ) { row in
                LibraryCategory(
                    id: row.int64(0),
                    name: row.string(1),
                    kind: MediaKind(rawValue: row.string(2)) ?? .video,
                    sortOrder: row.int(3)
                )
            }
        }
        return try db.query(
            "SELECT id, name, kind, sort_order FROM categories ORDER BY kind, sort_order, name;"
        ) { row in
            LibraryCategory(
                id: row.int64(0),
                name: row.string(1),
                kind: MediaKind(rawValue: row.string(2)) ?? .video,
                sortOrder: row.int(3)
            )
        }
    }

    @discardableResult
    func addCategory(name: String, kind: MediaKind) throws -> LibraryCategory {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let maxOrder = try db.query(
            "SELECT COALESCE(MAX(sort_order), -1) FROM categories WHERE kind = ?;",
            bindings: [.text(kind.rawValue)]
        ) { $0.int(0) }.first ?? -1
        let id = try db.run(
            "INSERT INTO categories (name, kind, sort_order) VALUES (?, ?, ?);",
            bindings: [.text(trimmed), .text(kind.rawValue), .integer(Int64(maxOrder + 1))]
        )
        return LibraryCategory(id: id, name: trimmed, kind: kind, sortOrder: maxOrder + 1)
    }

    func renameCategory(id: Int64, newName: String) throws {
        try db.run(
            "UPDATE categories SET name = ? WHERE id = ?;",
            bindings: [.text(newName.trimmingCharacters(in: .whitespacesAndNewlines)), .integer(id)]
        )
    }

    func deleteCategory(id: Int64) throws {
        try db.run("DELETE FROM categories WHERE id = ?;", bindings: [.integer(id)])
    }

    // MARK: - Media Items

    func fetchLibraryItems(kind: MediaKind) throws -> [MediaItem] {
        let items = try db.query(
            """
            SELECT id, source_id, url, title, kind, author, artist, summary, status,
                   genres_json, cover_url, custom_cover_path, in_library, fetch_type,
                   parent_url, season_order, display_flags, last_updated, last_fetched, created_at
            FROM media_items
            WHERE kind = ? AND in_library = 1
            ORDER BY title COLLATE NOCASE;
            """,
            bindings: [.text(kind.rawValue)],
            map: mapMediaItem
        )
        return try attachCategoryIds(to: items)
    }

    func fetchAllMediaItems() throws -> [MediaItem] {
        let items = try db.query(
            """
            SELECT id, source_id, url, title, kind, author, artist, summary, status,
                   genres_json, cover_url, custom_cover_path, in_library, fetch_type,
                   parent_url, season_order, display_flags, last_updated, last_fetched, created_at
            FROM media_items
            ORDER BY title COLLATE NOCASE;
            """,
            map: mapMediaItem
        )
        return try attachCategoryIds(to: items)
    }

    func fetchMediaItem(id: Int64) throws -> MediaItem? {
        guard let item = try db.query(
            """
            SELECT id, source_id, url, title, kind, author, artist, summary, status,
                   genres_json, cover_url, custom_cover_path, in_library, fetch_type,
                   parent_url, season_order, display_flags, last_updated, last_fetched, created_at
            FROM media_items
            WHERE id = ?;
            """,
            bindings: [.integer(id)],
            map: mapMediaItem
        ).first else {
            return nil
        }
        return try attachCategoryIds(to: [item]).first
    }

    func fetchMediaItem(sourceId: String, url: String) throws -> MediaItem? {
        guard let item = try db.query(
            """
            SELECT id, source_id, url, title, kind, author, artist, summary, status,
                   genres_json, cover_url, custom_cover_path, in_library, fetch_type,
                   parent_url, season_order, display_flags, last_updated, last_fetched, created_at
            FROM media_items
            WHERE source_id = ? AND url = ?;
            """,
            bindings: [.text(sourceId), .text(url)],
            map: mapMediaItem
        ).first else {
            return nil
        }
        return try attachCategoryIds(to: [item]).first
    }

    func fetchInLibraryIdentities() throws -> Set<MediaIdentity> {
        let list = try db.query(
            "SELECT source_id, url FROM media_items WHERE in_library = 1;"
        ) { row in
            MediaIdentity(sourceId: row.string(0), url: row.string(1))
        }
        return Set(list)
    }

    func fetchChildSeasons(sourceId: String, parentUrl: String) throws -> [MediaItem] {
        let items = try db.query(
            """
            SELECT id, source_id, url, title, kind, author, artist, summary, status,
                   genres_json, cover_url, custom_cover_path, in_library, fetch_type,
                   parent_url, season_order, display_flags, last_updated, last_fetched, created_at
            FROM media_items
            WHERE source_id = ? AND parent_url = ?
            ORDER BY season_order, title COLLATE NOCASE;
            """,
            bindings: [.text(sourceId), .text(parentUrl)],
            map: mapMediaItem
        )
        return try attachCategoryIds(to: items)
    }

    /// Upserts media metadata while preserving saved library membership, custom covers, and categories.
    @discardableResult
    func upsertMediaItem(_ item: MediaItem) throws -> MediaItem {
        let genresJson = (try? String(data: encoder.encode(item.genres), encoding: .utf8)) ?? "[]"
        if let existing = try fetchMediaItem(sourceId: item.sourceId, url: item.url) {
            let preservedCover = existing.customCoverPath ?? item.customCoverPath
            let effectiveRemote = item.coverURL ?? existing.coverURL
            let effectiveSummary = item.summary.isEmpty ? existing.summary : item.summary
            let effectiveAuthor = item.author.isEmpty ? existing.author : item.author
            let effectiveArtist = item.artist.isEmpty ? existing.artist : item.artist
            let effectiveGenres = item.genres.isEmpty ? existing.genres : item.genres
            let mergedGenresJson = (try? String(data: encoder.encode(effectiveGenres), encoding: .utf8)) ?? genresJson
            // Linked season children always remain leaves regardless of inherited metadata.
            let effectiveFetchType: VideoFetchType = (existing.parentUrl != nil || item.parentUrl != nil)
                ? .episodes
                : item.fetchType

            try db.run(
                """
                UPDATE media_items
                SET title = ?, author = ?, artist = ?, summary = ?, status = ?,
                    genres_json = ?, cover_url = ?, custom_cover_path = ?,
                    fetch_type = ?, parent_url = COALESCE(?, parent_url),
                    season_order = ?, display_flags = ?, last_updated = ?, last_fetched = ?
                WHERE id = ?;
                """,
                bindings: [
                    .text(item.title),
                    .text(effectiveAuthor),
                    .text(effectiveArtist),
                    .text(effectiveSummary),
                    .text(item.status.rawValue),
                    .text(mergedGenresJson),
                    .optionalText(effectiveRemote?.absoluteString),
                    .optionalText(preservedCover),
                    .text(effectiveFetchType.rawValue),
                    .optionalText(item.parentUrl),
                    .integer(Int64(item.seasonOrder > 0 ? item.seasonOrder : existing.seasonOrder)),
                    .integer(item.displayFlags),
                    .date(item.lastUpdated ?? existing.lastUpdated),
                    .date(item.lastFetched ?? Date()),
                    .integer(existing.id)
                ]
            )
            return try fetchMediaItem(id: existing.id) ?? existing
        }

        let effectiveFetchType: VideoFetchType = item.parentUrl != nil ? .episodes : item.fetchType
        let newId = try db.run(
            """
            INSERT INTO media_items (
                source_id, url, title, kind, author, artist, summary, status,
                genres_json, cover_url, custom_cover_path, in_library, fetch_type,
                parent_url, season_order, display_flags, last_updated, last_fetched, created_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
            """,
            bindings: [
                .text(item.sourceId),
                .text(item.url),
                .text(item.title),
                .text(item.kind.rawValue),
                .text(item.author),
                .text(item.artist),
                .text(item.summary),
                .text(item.status.rawValue),
                .text(genresJson),
                .optionalText(item.coverURL?.absoluteString),
                .optionalText(item.customCoverPath),
                .bool(item.inLibrary),
                .text(effectiveFetchType.rawValue),
                .optionalText(item.parentUrl),
                .integer(Int64(item.seasonOrder)),
                .integer(item.displayFlags),
                .date(item.lastUpdated),
                .date(item.lastFetched),
                .date(item.createdAt)
            ]
        )
        if !item.categoryIds.isEmpty {
            try setCategories(for: newId, categoryIds: item.categoryIds)
        }
        return try fetchMediaItem(id: newId) ?? item
    }

    func setInLibrary(mediaId: Int64, inLibrary: Bool, categoryIds: [Int64]? = nil) throws {
        try db.transaction {
            try db.run(
                "UPDATE media_items SET in_library = ? WHERE id = ?;",
                bindings: [.bool(inLibrary), .integer(mediaId)]
            )
            if !inLibrary {
                try db.run("DELETE FROM media_categories WHERE media_id = ?;", bindings: [.integer(mediaId)])
            } else if let categoryIds {
                try db.run("DELETE FROM media_categories WHERE media_id = ?;", bindings: [.integer(mediaId)])
                for catId in Set(categoryIds) {
                    try db.run(
                        "INSERT OR IGNORE INTO media_categories (media_id, category_id) VALUES (?, ?);",
                        bindings: [.integer(mediaId), .integer(catId)]
                    )
                }
            }
        }
    }

    func setCategories(for mediaId: Int64, categoryIds: [Int64]) throws {
        try db.transaction {
            try db.run("DELETE FROM media_categories WHERE media_id = ?;", bindings: [.integer(mediaId)])
            for catId in Set(categoryIds) {
                try db.run(
                    "INSERT OR IGNORE INTO media_categories (media_id, category_id) VALUES (?, ?);",
                    bindings: [.integer(mediaId), .integer(catId)]
                )
            }
        }
    }

    func setCustomCover(mediaId: Int64, path: String?) throws {
        try db.run(
            "UPDATE media_items SET custom_cover_path = ? WHERE id = ?;",
            bindings: [.optionalText(path), .integer(mediaId)]
        )
    }

    func setDisplayFlags(mediaId: Int64, flags: Int64) throws {
        try db.run(
            "UPDATE media_items SET display_flags = ? WHERE id = ?;",
            bindings: [.integer(flags), .integer(mediaId)]
        )
    }

    // MARK: - Episodes

    func fetchEpisodes(mediaId: Int64) throws -> [EpisodeItem] {
        try db.query(
            """
            SELECT id, media_id, url, name, season_number, episode_number, server,
                   upload_date, date_fetched, watched, position_ms, duration_ms,
                   viewing_time_ms, bookmarked, local_file_path, last_watched_at
            FROM episodes
            WHERE media_id = ?;
            """,
            bindings: [.integer(mediaId)],
            map: mapEpisode
        )
    }

    func fetchAllEpisodes() throws -> [EpisodeItem] {
        try db.query(
            """
            SELECT id, media_id, url, name, season_number, episode_number, server,
                   upload_date, date_fetched, watched, position_ms, duration_ms,
                   viewing_time_ms, bookmarked, local_file_path, last_watched_at
            FROM episodes;
            """,
            map: mapEpisode
        )
    }

    func upsertEpisodes(_ episodes: [EpisodeItem], for mediaId: Int64) throws {
        try db.transaction {
            let existing = try fetchEpisodes(mediaId: mediaId)
            let byUrl = Dictionary(uniqueKeysWithValues: existing.map { ($0.url, $0) })
            let now = Date()

            for ep in episodes {
                let parsed = EpisodeRecognition.parse(name: ep.name)
                if let old = byUrl[ep.url] {
                    try db.run(
                        """
                        UPDATE episodes
                        SET name = ?, season_number = ?, episode_number = ?, server = ?, upload_date = ?
                        WHERE id = ?;
                        """,
                        bindings: [
                            .text(ep.name),
                            .optionalInt(ep.seasonNumber ?? parsed.season ?? old.seasonNumber),
                            .optionalDouble(ep.episodeNumber ?? parsed.episode ?? old.episodeNumber),
                            .text(ep.server.isEmpty ? old.server : ep.server),
                            .date(ep.uploadDate ?? old.uploadDate),
                            .integer(old.id)
                        ]
                    )
                } else {
                    try db.run(
                        """
                        INSERT INTO episodes (
                            media_id, url, name, season_number, episode_number, server,
                            upload_date, date_fetched, watched, position_ms, duration_ms,
                            viewing_time_ms, bookmarked, local_file_path, last_watched_at
                        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
                        """,
                        bindings: [
                            .integer(mediaId),
                            .text(ep.url),
                            .text(ep.name),
                            .optionalInt(ep.seasonNumber ?? parsed.season),
                            .optionalDouble(ep.episodeNumber ?? parsed.episode),
                            .text(ep.server),
                            .date(ep.uploadDate),
                            .date(ep.dateFetched == Date.distantPast ? now : ep.dateFetched),
                            .bool(ep.watched),
                            .integer(ep.positionMs),
                            .integer(ep.durationMs),
                            .integer(ep.viewingTimeMs),
                            .bool(ep.bookmarked),
                            .optionalText(ep.localFilePath),
                            .date(ep.lastWatchedAt)
                        ]
                    )
                }
            }
        }
    }

    func updateEpisodeProgress(
        id: Int64,
        positionMs: Int64,
        durationMs: Int64,
        addViewingTimeMs: Int64,
        watched: Bool
    ) throws {
        try db.run(
            """
            UPDATE episodes
            SET position_ms = ?, duration_ms = ?, viewing_time_ms = viewing_time_ms + ?,
                watched = CASE WHEN watched = 1 THEN 1 ELSE ? END,
                last_watched_at = ?
            WHERE id = ?;
            """,
            bindings: [
                .integer(max(0, positionMs)),
                .integer(max(0, durationMs)),
                .integer(max(0, addViewingTimeMs)),
                .bool(watched),
                .date(Date()),
                .integer(id)
            ]
        )
    }

    func setEpisodeWatched(id: Int64, watched: Bool) throws {
        // Preserves accumulated viewing time (matching Miyomi parity doc).
        try db.run(
            "UPDATE episodes SET watched = ? WHERE id = ?;",
            bindings: [.bool(watched), .integer(id)]
        )
    }

    func setEpisodeBookmarked(id: Int64, bookmarked: Bool) throws {
        try db.run(
            "UPDATE episodes SET bookmarked = ? WHERE id = ?;",
            bindings: [.bool(bookmarked), .integer(id)]
        )
    }

    func setEpisodeLocalPath(id: Int64, path: String?) throws {
        try db.run(
            "UPDATE episodes SET local_file_path = ? WHERE id = ?;",
            bindings: [.optionalText(path), .integer(id)]
        )
    }

    func fetchContinueWatching(limit: Int = 12) throws -> [(MediaItem, EpisodeItem)] {
        let rows = try db.query(
            """
            SELECT e.id, e.media_id, e.url, e.name, e.season_number, e.episode_number, e.server,
                   e.upload_date, e.date_fetched, e.watched, e.position_ms, e.duration_ms,
                   e.viewing_time_ms, e.bookmarked, e.local_file_path, e.last_watched_at
            FROM episodes e
            INNER JOIN media_items m ON m.id = e.media_id
            WHERE e.last_watched_at IS NOT NULL AND e.watched = 0 AND e.position_ms > 0
            ORDER BY e.last_watched_at DESC
            LIMIT ?;
            """,
            bindings: [.integer(Int64(limit))],
            map: mapEpisode
        )
        var results: [(MediaItem, EpisodeItem)] = []
        for ep in rows {
            if let media = try fetchMediaItem(id: ep.mediaId) {
                results.append((media, ep))
            }
        }
        return results
    }

    // MARK: - Chapters

    func fetchChapters(mediaId: Int64) throws -> [ChapterItem] {
        try db.query(
            """
            SELECT id, media_id, url, name, chapter_number, scanlator, upload_date,
                   date_fetched, read, last_page_read, page_count, bookmarked,
                   local_archive_path, last_read_at
            FROM chapters
            WHERE media_id = ?;
            """,
            bindings: [.integer(mediaId)],
            map: mapChapter
        )
    }

    func fetchAllChapters() throws -> [ChapterItem] {
        try db.query(
            """
            SELECT id, media_id, url, name, chapter_number, scanlator, upload_date,
                   date_fetched, read, last_page_read, page_count, bookmarked,
                   local_archive_path, last_read_at
            FROM chapters;
            """,
            map: mapChapter
        )
    }

    func upsertChapters(_ chapters: [ChapterItem], for mediaId: Int64) throws {
        try db.transaction {
            let existing = try fetchChapters(mediaId: mediaId)
            let byUrl = Dictionary(uniqueKeysWithValues: existing.map { ($0.url, $0) })
            let now = Date()

            // A source may return the same chapter more than once in one refresh.
            // Keep the first occurrence and preserve existing reading progress.
            var seen = Set<String>()
            for ch in chapters where seen.insert(ch.url).inserted {
                let parsed = EpisodeRecognition.parse(name: ch.name)
                if let old = byUrl[ch.url] {
                    try db.run(
                        """
                        UPDATE chapters
                        SET name = ?, chapter_number = ?, scanlator = ?, upload_date = ?,
                            local_archive_path = COALESCE(?, local_archive_path)
                        WHERE id = ?;
                        """,
                        bindings: [
                            .text(ch.name),
                            .optionalDouble(ch.chapterNumber ?? parsed.episode ?? old.chapterNumber),
                            .text(ch.scanlator.isEmpty ? old.scanlator : ch.scanlator),
                            .date(ch.uploadDate ?? old.uploadDate),
                            .optionalText(ch.localArchivePath),
                            .integer(old.id)
                        ]
                    )
                } else {
                    try db.run(
                        """
                        INSERT INTO chapters (
                            media_id, url, name, chapter_number, scanlator, upload_date,
                            date_fetched, read, last_page_read, page_count, bookmarked,
                            local_archive_path, last_read_at
                        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
                        """,
                        bindings: [
                            .integer(mediaId),
                            .text(ch.url),
                            .text(ch.name),
                            .optionalDouble(ch.chapterNumber ?? parsed.episode),
                            .text(ch.scanlator),
                            .date(ch.uploadDate),
                            .date(ch.dateFetched == Date.distantPast ? now : ch.dateFetched),
                            .bool(ch.read),
                            .integer(Int64(ch.lastPageRead)),
                            .integer(Int64(ch.pageCount)),
                            .bool(ch.bookmarked),
                            .optionalText(ch.localArchivePath),
                            .date(ch.lastReadAt)
                        ]
                    )
                }
            }
        }
    }

    func updateChapterProgress(id: Int64, lastPageRead: Int, pageCount: Int, read: Bool) throws {
        try db.run(
            """
            UPDATE chapters
            SET last_page_read = ?, page_count = ?,
                read = CASE WHEN read = 1 THEN 1 ELSE ? END,
                last_read_at = ?
            WHERE id = ?;
            """,
            bindings: [
                .integer(Int64(max(0, lastPageRead))),
                .integer(Int64(max(0, pageCount))),
                .bool(read),
                .date(Date()),
                .integer(id)
            ]
        )
    }

    func setChapterRead(id: Int64, read: Bool) throws {
        try db.run("UPDATE chapters SET read = ? WHERE id = ?;", bindings: [.bool(read), .integer(id)])
    }

    func setChapterBookmarked(id: Int64, bookmarked: Bool) throws {
        try db.run("UPDATE chapters SET bookmarked = ? WHERE id = ?;", bindings: [.bool(bookmarked), .integer(id)])
    }

    func setChapterLocalArchivePath(id: Int64, path: String?) throws {
        try db.run(
            "UPDATE chapters SET local_archive_path = ? WHERE id = ?;",
            bindings: [.optionalText(path), .integer(id)]
        )
    }

    // MARK: - Updates & History

    func fetchUpdates(kind: MediaKind, limit: Int = 200) throws -> [UpdateEntry] {
        if kind == .video {
            return try db.query(
                """
                SELECT e.id, e.media_id, m.title, e.name, m.cover_url, m.custom_cover_path,
                       e.date_fetched, e.watched
                FROM episodes e
                INNER JOIN media_items m ON m.id = e.media_id
                WHERE m.in_library = 1 AND m.kind = 'video'
                ORDER BY e.date_fetched DESC
                LIMIT ?;
                """,
                bindings: [.integer(Int64(limit))]
            ) { row in
                UpdateEntry(
                    id: "v-\(row.int64(0))",
                    mediaId: row.int64(1),
                    itemId: row.int64(0),
                    mediaTitle: row.string(2),
                    itemTitle: row.string(3),
                    coverURL: row.optionalString(4).flatMap(URL.init(string:)),
                    customCoverPath: row.optionalString(5),
                    kind: .video,
                    date: row.date(6),
                    isCompleted: row.bool(7)
                )
            }
        }
        return try db.query(
            """
            SELECT c.id, c.media_id, m.title, c.name, m.cover_url, m.custom_cover_path,
                   c.date_fetched, c.read
            FROM chapters c
            INNER JOIN media_items m ON m.id = c.media_id
            WHERE m.in_library = 1 AND m.kind = 'comic'
            ORDER BY c.date_fetched DESC
            LIMIT ?;
            """,
            bindings: [.integer(Int64(limit))]
        ) { row in
            UpdateEntry(
                id: "c-\(row.int64(0))",
                mediaId: row.int64(1),
                itemId: row.int64(0),
                mediaTitle: row.string(2),
                itemTitle: row.string(3),
                coverURL: row.optionalString(4).flatMap(URL.init(string:)),
                customCoverPath: row.optionalString(5),
                kind: .comic,
                date: row.date(6),
                isCompleted: row.bool(7)
            )
        }
    }

    func countUnseenUpdates(kind: MediaKind, since: Date) throws -> Int {
        let table = kind == .video ? "episodes" : "chapters"
        return try db.query(
            """
            SELECT COUNT(*)
            FROM \(table) t
            INNER JOIN media_items m ON m.id = t.media_id
            WHERE m.in_library = 1 AND m.kind = ? AND t.date_fetched > ?;
            """,
            bindings: [.text(kind.rawValue), .real(since.timeIntervalSince1970)]
        ) { $0.int(0) }.first ?? 0
    }

    func recordHistory(mediaId: Int64, itemId: Int64, mediaTitle: String, itemTitle: String, kind: MediaKind) throws {
        try db.run(
            """
            DELETE FROM history WHERE media_id = ? AND item_id = ? AND kind = ?;
            """,
            bindings: [.integer(mediaId), .integer(itemId), .text(kind.rawValue)]
        )
        try db.run(
            """
            INSERT INTO history (media_id, item_id, media_title, item_title, kind, timestamp)
            VALUES (?, ?, ?, ?, ?, ?);
            """,
            bindings: [
                .integer(mediaId),
                .integer(itemId),
                .text(mediaTitle),
                .text(itemTitle),
                .text(kind.rawValue),
                .date(Date())
            ]
        )
    }

    func fetchHistory(kind: MediaKind? = nil, limit: Int = 200) throws -> [HistoryEntry] {
        let whereClause = kind != nil ? "WHERE h.kind = ?" : ""
        let bindings: [SQLiteValue] = kind.map { [.text($0.rawValue), .integer(Int64(limit))] } ?? [.integer(Int64(limit))]
        return try db.query(
            """
            SELECT h.id, h.media_id, h.item_id, h.media_title, h.item_title,
                   m.cover_url, m.custom_cover_path, h.kind, h.timestamp
            FROM history h
            LEFT JOIN media_items m ON m.id = h.media_id
            \(whereClause)
            ORDER BY h.timestamp DESC
            LIMIT ?;
            """,
            bindings: bindings
        ) { row in
            HistoryEntry(
                id: row.int64(0),
                mediaId: row.int64(1),
                itemId: row.int64(2),
                mediaTitle: row.string(3),
                itemTitle: row.string(4),
                coverURL: row.optionalString(5).flatMap(URL.init(string:)),
                customCoverPath: row.optionalString(6),
                kind: MediaKind(rawValue: row.string(7)) ?? .video,
                timestamp: row.date(8)
            )
        }
    }

    func deleteHistoryEntry(id: Int64) throws {
        try db.run("DELETE FROM history WHERE id = ?;", bindings: [.integer(id)])
    }

    func clearHistory(kind: MediaKind? = nil) throws {
        if let kind {
            try db.run("DELETE FROM history WHERE kind = ?;", bindings: [.text(kind.rawValue)])
        } else {
            try db.run("DELETE FROM history;")
        }
    }

    // MARK: - Repositories & Extensions

    func fetchRepos(kind: MediaKind? = nil) throws -> [ExtensionRepo] {
        let sql = kind != nil
            ? "SELECT index_url, base_url, name, signing_key, website, kind, last_refreshed FROM extension_repos WHERE kind = ? ORDER BY name;"
            : "SELECT index_url, base_url, name, signing_key, website, kind, last_refreshed FROM extension_repos ORDER BY kind, name;"
        let bindings: [SQLiteValue] = kind.map { [.text($0.rawValue)] } ?? []
        return try db.query(sql, bindings: bindings) { row in
            ExtensionRepo(
                indexUrl: row.string(0),
                baseUrl: row.string(1),
                name: row.string(2),
                signingKey: row.string(3),
                website: row.string(4),
                kind: MediaKind(rawValue: row.string(5)) ?? .video,
                lastRefreshed: row.optionalDate(6)
            )
        }
    }

    func upsertRepo(_ repo: ExtensionRepo) throws {
        try db.run(
            """
            INSERT INTO extension_repos (index_url, base_url, name, signing_key, website, kind, last_refreshed)
            VALUES (?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(index_url) DO UPDATE SET
                base_url = excluded.base_url,
                name = excluded.name,
                website = excluded.website,
                last_refreshed = excluded.last_refreshed;
            """,
            bindings: [
                .text(repo.indexUrl),
                .text(repo.baseUrl),
                .text(repo.name),
                .text(repo.signingKey),
                .text(repo.website),
                .text(repo.kind.rawValue),
                .date(repo.lastRefreshed)
            ]
        )
    }

    func deleteRepo(indexUrl: String) throws {
        try db.run("DELETE FROM extension_repos WHERE index_url = ?;", bindings: [.text(indexUrl)])
    }

    func fetchExtensions(kind: MediaKind? = nil) throws -> [ExtensionEntry] {
        let sql = """
            SELECT pkg, name, version, version_code, lib_version, kind, language,
                   is_nsfw, repo_url, script_url, icon_url, sha256, base_url,
                   installed, enabled, pinned, hidden, script_code, load_error,
                   update_version, update_version_code, update_script_url, stable_source_id,
                   update_sha256, update_base_url, package_group
            FROM extensions
            \(kind != nil ? "WHERE kind = ?" : "")
            ORDER BY name COLLATE NOCASE;
        """
        let bindings: [SQLiteValue] = kind.map { [.text($0.rawValue)] } ?? []
        return try db.query(sql, bindings: bindings) { row in
            ExtensionEntry(
                pkg: row.string(0),
                name: row.string(1),
                version: row.string(2),
                versionCode: row.int(3),
                libVersion: row.double(4),
                kind: MediaKind(rawValue: row.string(5)) ?? .video,
                language: row.string(6),
                isNSFW: row.bool(7),
                repoUrl: row.optionalString(8),
                scriptUrl: row.optionalString(9),
                iconUrl: row.optionalString(10),
                sha256: row.optionalString(11),
                baseUrl: row.optionalString(12),
                installed: row.bool(13),
                enabled: row.bool(14),
                pinned: row.bool(15),
                hidden: row.bool(16),
                scriptCode: row.optionalString(17),
                loadError: row.optionalString(18),
                updateVersion: row.optionalString(19),
                updateVersionCode: row.optionalInt(20),
                updateScriptUrl: row.optionalString(21),
                updateSHA256: row.optionalString(23),
                updateBaseUrl: row.optionalString(24),
                stableSourceId: row.optionalString(22),
                packageGroup: row.optionalString(25)
            )
        }
    }

    func upsertExtension(_ ext: ExtensionEntry) throws {
        try db.run(
            """
            INSERT INTO extensions (
                pkg, name, version, version_code, lib_version, kind, language,
                is_nsfw, repo_url, script_url, icon_url, sha256, base_url,
                installed, enabled, pinned, hidden, script_code, load_error,
                update_version, update_version_code, update_script_url, stable_source_id,
                update_sha256, update_base_url, package_group
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(pkg) DO UPDATE SET
                name = excluded.name,
                version = excluded.version,
                version_code = excluded.version_code,
                lib_version = excluded.lib_version,
                kind = excluded.kind,
                language = excluded.language,
                is_nsfw = excluded.is_nsfw,
                repo_url = excluded.repo_url,
                script_url = excluded.script_url,
                icon_url = excluded.icon_url,
                sha256 = excluded.sha256,
                base_url = excluded.base_url,
                installed = excluded.installed,
                enabled = excluded.enabled,
                pinned = excluded.pinned,
                hidden = excluded.hidden,
                script_code = excluded.script_code,
                load_error = excluded.load_error,
                update_version = excluded.update_version,
                update_version_code = excluded.update_version_code,
                update_script_url = excluded.update_script_url,
                stable_source_id = excluded.stable_source_id,
                update_sha256 = excluded.update_sha256,
                update_base_url = excluded.update_base_url,
                package_group = excluded.package_group;
            """,
            bindings: [
                .text(ext.pkg),
                .text(ext.name),
                .text(ext.version),
                .integer(Int64(ext.versionCode)),
                .real(ext.libVersion),
                .text(ext.kind.rawValue),
                .text(ext.language),
                .bool(ext.isNSFW),
                .optionalText(ext.repoUrl),
                .optionalText(ext.scriptUrl),
                .optionalText(ext.iconUrl),
                .optionalText(ext.sha256),
                .optionalText(ext.baseUrl),
                .bool(ext.installed),
                .bool(ext.enabled),
                .bool(ext.pinned),
                .bool(ext.hidden),
                .optionalText(ext.scriptCode),
                .optionalText(ext.loadError),
                .optionalText(ext.updateVersion),
                .optionalInt(ext.updateVersionCode),
                .optionalText(ext.updateScriptUrl),
                .optionalText(ext.stableSourceId),
                .optionalText(ext.updateSHA256),
                .optionalText(ext.updateBaseUrl),
                .optionalText(ext.packageGroup)
            ]
        )
    }

    func upsertExtensionPackage(_ entries: [ExtensionEntry]) throws {
        try db.transaction { for entry in entries { try upsertExtension(entry) } }
    }

    func deleteExtension(pkg: String) throws {
        try db.run("DELETE FROM extensions WHERE pkg = ?;", bindings: [.text(pkg)])
    }

    // MARK: - Tracker Links

    func fetchTrackerLinks(mediaId: Int64? = nil) throws -> [TrackerLink] {
        let sql = """
            SELECT id, media_id, service, remote_id, remote_title, progress,
                   total_units, score, status, last_synced_at
            FROM tracker_links
            \(mediaId != nil ? "WHERE media_id = ?" : "")
            ORDER BY service;
        """
        let bindings: [SQLiteValue] = mediaId.map { [.integer($0)] } ?? []
        return try db.query(sql, bindings: bindings) { row in
            TrackerLink(
                id: row.int64(0),
                mediaId: row.int64(1),
                service: TrackerService(rawValue: row.string(2)) ?? .anilist,
                remoteId: row.string(3),
                remoteTitle: row.string(4),
                progress: row.int(5),
                totalUnits: row.int(6),
                score: row.double(7),
                status: TrackerStatus(rawValue: row.string(8)) ?? .watchingOrReading,
                lastSyncedAt: row.optionalDate(9)
            )
        }
    }

    func upsertTrackerLink(_ link: TrackerLink) throws {
        try db.run(
            """
            INSERT INTO tracker_links (
                media_id, service, remote_id, remote_title, progress,
                total_units, score, status, last_synced_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(media_id, service) DO UPDATE SET
                remote_id = excluded.remote_id,
                remote_title = excluded.remote_title,
                progress = excluded.progress,
                total_units = excluded.total_units,
                score = excluded.score,
                status = excluded.status,
                last_synced_at = excluded.last_synced_at;
            """,
            bindings: [
                .integer(link.mediaId),
                .text(link.service.rawValue),
                .text(link.remoteId),
                .text(link.remoteTitle),
                .integer(Int64(link.progress)),
                .integer(Int64(link.totalUnits)),
                .real(link.score),
                .text(link.status.rawValue),
                .date(link.lastSyncedAt)
            ]
        )
    }

    func deleteTrackerLink(id: Int64) throws {
        try db.run("DELETE FROM tracker_links WHERE id = ?;", bindings: [.integer(id)])
    }

    // MARK: - Downloads

    func fetchDownloads() throws -> [DownloadRecord] {
        try db.query(
            """
            SELECT id, media_id, item_id, kind, media_title, item_title,
                   source_url, local_path, progress, state, error_message, created_at
            FROM downloads
            ORDER BY created_at DESC;
            """
        ) { row in
            DownloadRecord(
                id: row.string(0),
                mediaId: row.int64(1),
                itemId: row.int64(2),
                kind: MediaKind(rawValue: row.string(3)) ?? .video,
                mediaTitle: row.string(4),
                itemTitle: row.string(5),
                sourceURL: row.string(6),
                localPath: row.optionalString(7),
                progress: row.double(8),
                state: DownloadState(rawValue: row.string(9)) ?? .queued,
                errorMessage: row.optionalString(10),
                createdAt: row.date(11)
            )
        }
    }

    func upsertDownload(_ record: DownloadRecord) throws {
        try db.run(
            """
            INSERT INTO downloads (
                id, media_id, item_id, kind, media_title, item_title,
                source_url, local_path, progress, state, error_message, created_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
                local_path = excluded.local_path,
                progress = excluded.progress,
                state = excluded.state,
                error_message = excluded.error_message;
            """,
            bindings: [
                .text(record.id),
                .integer(record.mediaId),
                .integer(record.itemId),
                .text(record.kind.rawValue),
                .text(record.mediaTitle),
                .text(record.itemTitle),
                .text(record.sourceURL),
                .optionalText(record.localPath),
                .real(record.progress),
                .text(record.state.rawValue),
                .optionalText(record.errorMessage),
                .date(record.createdAt)
            ]
        )
    }

    func deleteDownload(id: String) throws {
        try db.run("DELETE FROM downloads WHERE id = ?;", bindings: [.text(id)])
    }

    // MARK: - Helpers

    private func attachCategoryIds(to items: [MediaItem]) throws -> [MediaItem] {
        guard !items.isEmpty else { return [] }
        let pairs = try db.query("SELECT media_id, category_id FROM media_categories;") { row in
            (row.int64(0), row.int64(1))
        }
        var map: [Int64: [Int64]] = [:]
        for (mediaId, catId) in pairs {
            map[mediaId, default: []].append(catId)
        }
        return items.map { item in
            var copy = item
            copy.categoryIds = map[item.id] ?? []
            return copy
        }
    }

    private func mapMediaItem(_ row: SQLiteRow) -> MediaItem {
        let genresData = row.string(9).data(using: .utf8) ?? Data()
        let genres = (try? decoder.decode([String].self, from: genresData)) ?? []
        return MediaItem(
            id: row.int64(0),
            sourceId: row.string(1),
            url: row.string(2),
            title: row.string(3),
            kind: MediaKind(rawValue: row.string(4)) ?? .video,
            author: row.string(5),
            artist: row.string(6),
            summary: row.string(7),
            status: MediaStatus(rawValue: row.string(8)) ?? .unknown,
            genres: genres,
            coverURL: row.optionalString(10).flatMap(URL.init(string:)),
            customCoverPath: row.optionalString(11),
            inLibrary: row.bool(12),
            categoryIds: [],
            fetchType: VideoFetchType(rawValue: row.string(13)) ?? .episodes,
            parentUrl: row.optionalString(14),
            seasonOrder: row.int(15),
            displayFlags: row.int64(16),
            lastUpdated: row.optionalDate(17),
            lastFetched: row.optionalDate(18),
            createdAt: row.date(19)
        )
    }

    private func mapEpisode(_ row: SQLiteRow) -> EpisodeItem {
        EpisodeItem(
            id: row.int64(0),
            mediaId: row.int64(1),
            url: row.string(2),
            name: row.string(3),
            seasonNumber: row.optionalInt(4),
            episodeNumber: row.optionalDouble(5),
            server: row.string(6),
            uploadDate: row.optionalDate(7),
            dateFetched: row.date(8),
            watched: row.bool(9),
            positionMs: row.int64(10),
            durationMs: row.int64(11),
            viewingTimeMs: row.int64(12),
            bookmarked: row.bool(13),
            localFilePath: row.optionalString(14),
            lastWatchedAt: row.optionalDate(15)
        )
    }

    private func mapChapter(_ row: SQLiteRow) -> ChapterItem {
        ChapterItem(
            id: row.int64(0),
            mediaId: row.int64(1),
            url: row.string(2),
            name: row.string(3),
            chapterNumber: row.optionalDouble(4),
            scanlator: row.string(5),
            uploadDate: row.optionalDate(6),
            dateFetched: row.date(7),
            read: row.bool(8),
            lastPageRead: row.int(9),
            pageCount: row.int(10),
            bookmarked: row.bool(11),
            localArchivePath: row.optionalString(12),
            lastReadAt: row.optionalDate(13)
        )
    }
}
