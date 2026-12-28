import SwiftUI

struct UpdatesView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedKind: MediaKind = .video

    private var entries: [UpdateEntry] {
        selectedKind == .video ? store.videoUpdates : store.comicUpdates
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                Picker("Updates Type", selection: $selectedKind) {
                    Text(badgeLabel("Videos", count: store.unseenVideoUpdates)).tag(MediaKind.video)
                    Text(badgeLabel("Comics", count: store.unseenComicUpdates)).tag(MediaKind.comic)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .onChange(of: selectedKind) { _, newKind in
                    store.markUpdatesSeen(kind: newKind)
                }

                if entries.isEmpty {
                    ContentUnavailableView(
                        "No \(selectedKind.displayName) Updates",
                        systemImage: "bell",
                        description: Text("Pull down to check your library for new episodes or chapters.")
                    )
                    .frame(maxHeight: .infinity)
                } else {
                    List(entries) { entry in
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
                                        .foregroundStyle(entry.isCompleted ? .secondary : .primary)
                                        .lineLimit(1)
                                    Text(entry.itemTitle)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                    Text(entry.date, style: .relative)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                if entry.isCompleted {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(MiyomiTheme.adaptiveAccent(for: colorScheme))
                                }
                            }
                        }
                    }
                    .listStyle(.plain)
                    .contentMargins(.bottom, MiyomiTheme.floatingTabBarClearance, for: .scrollContent)
                }
            }
            .padding(.top, 6)
            .navigationTitle("Updates")
            .refreshable {
                await store.refreshLibrary(kind: selectedKind)
            }
            .onAppear {
                store.markUpdatesSeen(kind: selectedKind)
            }
            .onDisappear {
                store.markUpdatesSeen(kind: selectedKind)
            }
        }
    }

    private func badgeLabel(_ title: String, count: Int) -> String {
        guard count > 0 else { return title }
        return "\(title) (\(count > 99 ? "99+" : "\(count)"))"
    }
}
