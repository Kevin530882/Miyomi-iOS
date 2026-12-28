import SwiftUI

struct DownloadsView: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        Group {
            if store.downloads.records.isEmpty {
                ContentUnavailableView(
                    "No Downloads",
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
                                        .lineLimit(1)
                                    Text(record.itemTitle)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                StatusTag(text: record.state.rawValue.capitalized, tint: stateColor(record.state))
                            }
                            if record.state == .downloading {
                                ProgressView(value: record.progress)
                                    .tint(MiyomiTheme.accent)
                            }
                            if let error = record.errorMessage {
                                Text(error)
                                    .font(.caption2)
                                    .foregroundStyle(.red)
                            }
                        }
                        .padding(.vertical, 2)
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                store.downloads.remove(id: record.id, deleteFile: true)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .navigationTitle("Downloads")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func stateColor(_ state: DownloadState) -> Color {
        switch state {
        case .completed: return .green
        case .downloading, .queued: return MiyomiTheme.accent
        case .failed: return .red
        case .paused: return .secondary
        }
    }
}
