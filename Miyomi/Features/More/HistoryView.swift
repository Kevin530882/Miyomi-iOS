import SwiftUI

struct HistoryView: View {
    @Environment(AppStore.self) private var store
    @State private var selectedKind: MediaKind? = nil
    @State private var showClearConfirm = false

    private var entries: [HistoryEntry] {
        guard let selectedKind else { return store.history }
        return store.history.filter { $0.kind == selectedKind }
    }

    var body: some View {
        VStack(spacing: 8) {
            Picker("Filter", selection: $selectedKind) {
                Text("All").tag(MediaKind?.none)
                Text("Videos").tag(MediaKind?.some(.video))
                Text("Comics").tag(MediaKind?.some(.comic))
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)

            if entries.isEmpty {
                ContentUnavailableView(
                    "No History Yet",
                    systemImage: "clock",
                    description: Text("Episodes and chapters you watch or read will appear here.")
                )
                .frame(maxHeight: .infinity)
            } else {
                List {
                    ForEach(entries) { entry in
                        NavigationLink {
                            if let media = try? store.database.fetchMediaItem(id: entry.mediaId) {
                                if media.kind == .video {
                                    VideoDetailsView(initialMedia: media)
                                } else {
                                    ComicDetailsView(initialMedia: media)
                                }
                            }
                        } label: {
                            HStack(spacing: 12) {
                                CoverImageView(
                                    customCoverPath: entry.customCoverPath,
                                    remoteURL: entry.coverURL,
                                    placeholderIcon: entry.kind == .video ? "film" : "book.closed"
                                )
                                .frame(width: 44, height: 62)
                                .clipShape(RoundedRectangle(cornerRadius: 6))

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(entry.mediaTitle)
                                        .font(.subheadline.weight(.semibold))
                                        .lineLimit(1)
                                    Text(entry.itemTitle)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                    Text(entry.timestamp, style: .relative)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                try? store.database.deleteHistoryEntry(id: entry.id)
                                store.reloadAll()
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
        .navigationTitle("History")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !store.history.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Clear", role: .destructive) {
                        showClearConfirm = true
                    }
                }
            }
        }
        .confirmationDialog("Clear history?", isPresented: $showClearConfirm, titleVisibility: .visible) {
            Button("Clear Shown", role: .destructive) {
                try? store.database.clearHistory(kind: selectedKind)
                store.reloadAll()
            }
            Button("Cancel", role: .cancel) {}
        }
    }
}
