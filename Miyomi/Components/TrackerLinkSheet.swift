import SwiftUI

struct TrackerLinkSheet: View {
    let media: MediaItem
    let currentProgress: Int

    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var selectedService: TrackerService = .anilist
    @State private var query: String = ""
    @State private var results: [TrackerSearchResult] = []
    @State private var isSearching = false
    @State private var errorMessage: String?

    init(media: MediaItem, currentProgress: Int) {
        self.media = media
        self.currentProgress = currentProgress
        _query = State(initialValue: media.title)
    }

    private var existingLinks: [TrackerLink] {
        store.trackerLinks.filter { $0.mediaId == media.id }
    }

    var body: some View {
        NavigationStack {
            List {
                if !existingLinks.isEmpty {
                    Section("Linked") {
                        ForEach(existingLinks) { link in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Label(link.service.displayName, systemImage: link.service.systemImage)
                                        .font(.subheadline.weight(.semibold))
                                    Spacer()
                                    Text("\(link.progress) / \(link.totalUnits > 0 ? "\(link.totalUnits)" : "?")")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Text(link.remoteTitle)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                HStack {
                                    Button("Sync \(currentProgress)") {
                                        Task { await sync(link: link, progress: currentProgress) }
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)

                                    Spacer()

                                    Button("Unlink", role: .destructive) {
                                        try? store.database.deleteTrackerLink(id: link.id)
                                        store.reloadAll()
                                    }
                                    .buttonStyle(.borderless)
                                    .controlSize(.small)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }

                Section("Link Tracker") {
                    Picker("Service", selection: $selectedService) {
                        ForEach(TrackerService.allCases) { service in
                            Text(service.displayName).tag(service)
                        }
                    }
                    .pickerStyle(.segmented)

                    HStack {
                        TextField("Search title...", text: $query)
                            .submitLabel(.search)
                            .onSubmit { Task { await runSearch() } }
                        Button("Search") {
                            Task { await runSearch() }
                        }
                        .disabled(isSearching || query.trimmingCharacters(in: .whitespaces).isEmpty)
                    }

                    if !TrackerClient.shared.isLoggedIn(selectedService) {
                        Text("Sign in to \(selectedService.displayName) under More → Trackers to link entries.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }

                    if isSearching {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                    } else {
                        ForEach(results) { item in
                            Button {
                                let link = TrackerLink(
                                    id: 0,
                                    mediaId: media.id,
                                    service: item.service,
                                    remoteId: item.id,
                                    remoteTitle: item.title,
                                    progress: currentProgress,
                                    totalUnits: item.totalUnits,
                                    score: 0,
                                    status: .watchingOrReading,
                                    lastSyncedAt: nil
                                )
                                try? store.database.upsertTrackerLink(link)
                                store.reloadAll()
                            } label: {
                                HStack(spacing: 12) {
                                    CoverImageView(customCoverPath: nil, remoteURL: item.coverURL)
                                        .frame(width: 40, height: 56)
                                        .clipShape(RoundedRectangle(cornerRadius: 6))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.title)
                                            .font(.subheadline.weight(.medium))
                                            .foregroundStyle(.primary)
                                            .lineLimit(2)
                                        Text("\(item.statusText) • \(item.totalUnits > 0 ? "\(item.totalUnits)" : "?")")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Tracking")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func runSearch() async {
        errorMessage = nil
        isSearching = true
        defer { isSearching = false }
        do {
            results = try await TrackerClient.shared.search(
                service: selectedService,
                query: query,
                kind: media.kind
            )
        } catch {
            errorMessage = error.localizedDescription
            results = []
        }
    }

    private func sync(link: TrackerLink, progress: Int) async {
        errorMessage = nil
        var updated = link
        updated.progress = max(link.progress, progress)
        if link.totalUnits > 0 && updated.progress >= link.totalUnits {
            updated.status = .completed
        }
        updated.lastSyncedAt = Date()
        do {
            try await TrackerClient.shared.updateProgress(link: updated, kind: media.kind)
            try? store.database.upsertTrackerLink(updated)
            store.reloadAll()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
