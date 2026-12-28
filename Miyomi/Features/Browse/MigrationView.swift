import SwiftUI

struct MigrationView: View {
    let kind: MediaKind
    @Environment(AppStore.self) private var store

    private var groupedBySource: [(String, [MediaItem])] {
        let items = kind == .video ? store.videoLibrary : store.comicLibrary
        let dict = Dictionary(grouping: items, by: \.sourceId)
        return dict.sorted { $0.key < $1.key }
    }

    var body: some View {
        Group {
            if groupedBySource.isEmpty {
                ContentUnavailableView(
                    "Nothing to Migrate",
                    systemImage: "arrow.left.arrow.right",
                    description: Text("Add titles to your library to migrate them between sources.")
                )
            } else {
                List {
                    ForEach(groupedBySource, id: \.0) { sourceId, items in
                        Section(store.extensionByPkg(sourceId)?.name ?? sourceId) {
                            ForEach(items) { item in
                                NavigationLink {
                                    GlobalSearchView(kind: kind, initialQuery: item.title)
                                } label: {
                                    Text(item.title)
                                }
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
                .contentMargins(.bottom, MiyomiTheme.floatingTabBarClearance, for: .scrollContent)
            }
        }
    }
}
