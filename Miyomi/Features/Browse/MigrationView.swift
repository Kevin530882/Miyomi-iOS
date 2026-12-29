import SwiftUI

struct MigrationView: View {
    let kind: MediaKind
    @Environment(AppStore.self) private var store
    @Environment(\.miyomiPalette) private var palette

    private var groupedBySource: [(sourceId: String, items: [MediaItem])] {
        let items = kind == .video ? store.videoLibrary : store.comicLibrary
        let dict = Dictionary(grouping: items, by: \.sourceId)
        return dict.keys.sorted().map { ($0, dict[$0] ?? []) }
    }

    var body: some View {
        Group {
            if groupedBySource.isEmpty {
                ContentUnavailableView(
                    "Nothing to migrate",
                    systemImage: "arrow.left.arrow.right",
                    description: Text("Add titles to your library to migrate them between sources.")
                )
                .frame(maxHeight: .infinity)
            } else {
                List {
                    Section {
                        M3ListGroupHeader(text: "Select a source to migrate from")
                            .listRowInsets(EdgeInsets())
                            .listRowSeparator(.hidden)
                            .listRowBackground(palette.background)

                        ForEach(groupedBySource, id: \.sourceId) { group in
                            let ext = store.extensionByPkg(group.sourceId)
                            NavigationLink {
                                MigrateSourceItemsView(
                                    kind: kind,
                                    sourceName: ext?.name ?? group.sourceId,
                                    items: group.items
                                )
                            } label: {
                                HStack(spacing: 14) {
                                    CoverImageView(
                                        customCoverPath: nil,
                                        remoteURL: ext?.iconUrl.flatMap(URL.init(string:)),
                                        placeholderIcon: "puzzlepiece.extension"
                                    )
                                    .frame(width: 44, height: 44)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(ext?.name ?? group.sourceId)
                                            .font(.subheadline.weight(.medium))
                                            .foregroundStyle(palette.onSurface)
                                        Text("\(group.items.count) \(group.items.count == 1 ? "title" : "titles")")
                                            .font(.caption)
                                            .foregroundStyle(palette.onSurfaceVariant)
                                    }
                                }

                                private struct MigrationReplacementReviewView: View {
                                    let kind: MediaKind
                                    let original: MediaItem
                                    let replacement: MediaItem
                                    @Environment(AppStore.self) private var store
                                    @Environment(\.dismiss) private var dismiss
                                    @Environment(\.miyomiPalette) private var palette

                                    var body: some View {
                                        Form {
                                            Section("Original") {
                                                Text(original.title)
                                                Text(original.url).font(.caption).foregroundStyle(palette.onSurfaceVariant)
                                            }
                                            Section("Replacement") {
                                                Text(replacement.title)
                                                Text(replacement.url).font(.caption).foregroundStyle(palette.onSurfaceVariant)
                                            }
                                            Section("Select data to include") {
                                                Button("Copy") { performMigration(copyOnly: true) }
                                                Button("Migrate") { performMigration(copyOnly: false) }
                                                    .foregroundStyle(palette.primary)
                                                Button("Cancel", role: .cancel) { dismiss() }
                                            }
                                            Section("Match preview") {
                                                Text("Only exact source-unit URLs are copied. Display-title and episode-number guesses are not applied.")
                                                    .font(.footnote)
                                                    .foregroundStyle(palette.onSurfaceVariant)
                                            }
                                        }
                                        .navigationTitle("Possible duplicate")
                                        .navigationBarTitleDisplayMode(.inline)
                                    }

                                    private func performMigration(copyOnly: Bool) {
                                        let saved = store.upsertMedia(replacement)
                                        do {
                                            try store.database.setInLibrary(mediaId: saved.id, inLibrary: true, categoryIds: replacement.categoryIds)
                                            if kind == .video {
                                                let sourceUnits = (try? store.database.fetchEpisodes(mediaId: original.id)) ?? []
                                                let targetUnits = (try? store.database.fetchEpisodes(mediaId: saved.id)) ?? []
                                                let exact = sourceUnits.filter { source in
                                                    targetUnits.contains { $0.url == source.url }
                                                }
                                                for source in exact {
                                                    guard let target = targetUnits.first(where: { $0.url == source.url }) else { continue }
                                                    try store.database.updateEpisodeProgress(
                                                        id: target.id,
                                                        positionMs: source.positionMs,
                                                        durationMs: source.durationMs,
                                                        addViewingTimeMs: source.viewingTimeMs,
                                                        watched: source.watched
                                                    )
                                                    try store.database.setEpisodeWatched(id: target.id, watched: source.watched)
                                                    try store.database.setEpisodeBookmarked(id: target.id, bookmarked: source.bookmarked)
                                                }
                                            } else {
                                                let sourceUnits = (try? store.database.fetchChapters(mediaId: original.id)) ?? []
                                                let targetUnits = (try? store.database.fetchChapters(mediaId: saved.id)) ?? []
                                                for source in sourceUnits {
                                                    guard let target = targetUnits.first(where: { $0.url == source.url }) else { continue }
                                                    try store.database.updateChapterProgress(
                                                        id: target.id,
                                                        lastPageRead: source.lastPageRead,
                                                        pageCount: source.pageCount,
                                                        read: source.read
                                                    )
                                                    try store.database.setChapterRead(id: target.id, read: source.read)
                                                    try store.database.setChapterBookmarked(id: target.id, bookmarked: source.bookmarked)
                                                }
                                            }
                                            if !copyOnly {
                                                try store.database.setInLibrary(mediaId: original.id, inLibrary: false)
                                            }
                                            store.reloadAll()
                                        } catch {
                                            store.statusBanner = error.localizedDescription
                                        }
                                        dismiss()
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                            .listRowBackground(palette.background)
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .padding(.bottom, MiyomiTheme.floatingTabBarClearance)
            }
        }
        .background(palette.background)
    }
}

private struct MigrateSourceItemsView: View {
    let kind: MediaKind
    let sourceName: String
    let items: [MediaItem]
    @Environment(\.miyomiPalette) private var palette

    var body: some View {
        List(items) { item in
            NavigationLink {
                GlobalSearchView(kind: kind, initialQuery: item.title, migrationOriginal: item)
            } label: {
                HStack(spacing: 14) {
                    CoverImageView(
                        customCoverPath: item.customCoverPath,
                        remoteURL: item.coverURL,
                        placeholderIcon: kind == .video ? "film" : "book.closed"
                    )
                    .frame(width: 40, height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: 4))

                    Text(item.title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(palette.onSurface)
                        .lineLimit(2)
                }
                .padding(.vertical, 2)
            }
            .listRowBackground(palette.background)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(palette.background.ignoresSafeArea())
        .navigationTitle(sourceName)
        .navigationBarTitleDisplayMode(.inline)
    }
}
