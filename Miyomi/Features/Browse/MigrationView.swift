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
                GlobalSearchView(kind: kind, initialQuery: item.title)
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
