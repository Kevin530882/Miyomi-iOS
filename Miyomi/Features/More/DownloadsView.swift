import SwiftUI

struct DownloadsView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.miyomiPalette) private var palette

    var body: some View {
        Group {
            if store.downloads.records.isEmpty {
                ContentUnavailableView(
                    "No downloads",
                    systemImage: "arrow.down.circle",
                    description: Text("Download episodes from Video Details for offline playback.")
                )
            } else {
                List {
                    ForEach(store.downloads.records) { record in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(record.mediaTitle)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(palette.onSurface)
                                        .lineLimit(1)
                                    Text(record.itemTitle)
                                        .font(.caption)
                                        .foregroundStyle(palette.onSurfaceVariant)
                                        .lineLimit(1)
                                }
                                Spacer()
                                StatusTag(text: record.state.rawValue.capitalized, tint: stateColor(record.state))
                            }
                            if record.state == .downloading {
                                ProgressView(value: record.progress)
                                    .tint(palette.primary)
                            }
                            if let error = record.errorMessage {
                                Text(error)
                                    .font(.caption2)
                                    .foregroundStyle(palette.error)
                            }
                        }
                        .padding(.vertical, 2)
                        .listRowBackground(palette.surfaceContainerLow)
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                store.downloads.remove(id: record.id, deleteFile: true)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .background(palette.background.ignoresSafeArea())
        .navigationTitle("Download queue")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func stateColor(_ state: DownloadState) -> Color {
        switch state {
        case .completed: return palette.tertiary
        case .downloading, .queued: return palette.primary
        case .failed: return palette.error
        case .paused: return palette.onSurfaceVariant
        }
    }
}
