import SwiftUI

struct HistoryView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.miyomiPalette) private var palette
    @State private var query = ""
    @State private var isSearching = false
    @State private var showClearConfirm = false

    private var filteredEntries: [HistoryEntry] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return store.history }
        return store.history.filter {
            $0.mediaTitle.localizedCaseInsensitiveContains(q) ||
                $0.itemTitle.localizedCaseInsensitiveContains(q)
        }
    }

    private var groupedEntries: [(date: Date, title: String, items: [HistoryEntry])] {
        let cal = Calendar.current
        let grouped = Dictionary(grouping: filteredEntries) { cal.startOfDay(for: $0.timestamp) }
        return grouped.keys.sorted(by: >).map { day in
            (date: day, title: relativeDayHeader(for: day), items: grouped[day] ?? [])
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if isSearching {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(palette.onSurfaceVariant)
                    TextField("Search history", text: $query)
                        .textFieldStyle(.plain)
                    if !query.isEmpty {
                        Button { query = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(palette.onSurfaceVariant)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(palette.surfaceContainerHigh, in: Capsule())
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }

            if filteredEntries.isEmpty {
                ContentUnavailableView(
                    query.isEmpty ? "No recent history" : "No results found",
                    systemImage: "clock",
                    description: Text("Episodes and chapters you watch or read will appear here.")
                )
                .frame(maxHeight: .infinity)
            } else {
                List {
                    ForEach(groupedEntries, id: \.date) { group in
                        Section {
                            M3ListGroupHeader(text: group.title)
                                .listRowInsets(EdgeInsets())
                                .listRowSeparator(.hidden)
                                .listRowBackground(palette.background)

                            ForEach(group.items) { entry in
                                historyRow(entry)
                                    .listRowInsets(EdgeInsets())
                                    .listRowSeparator(.hidden)
                                    .listRowBackground(palette.background)
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .background(palette.background.ignoresSafeArea())
        .navigationTitle("History")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: 14) {
                    Button {
                        withAnimation { isSearching.toggle() }
                    } label: {
                        Image(systemName: "magnifyingglass")
                    }
                    if !store.history.isEmpty {
                        Button {
                            showClearConfirm = true
                        } label: {
                            Image(systemName: "trash")
                        }
                    }
                }
            }
        }
        .confirmationDialog("Clear all history?", isPresented: $showClearConfirm, titleVisibility: .visible) {
            Button("Clear history", role: .destructive) {
                try? store.database.clearHistory(kind: nil)
                store.reloadAll()
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func historyRow(_ entry: HistoryEntry) -> some View {
        let media = try? store.database.fetchMediaItem(id: entry.mediaId)
        let timeString = DateFormatter.localizedString(from: entry.timestamp, dateStyle: .none, timeStyle: .short)

        return HStack(spacing: 14) {
            NavigationLink {
                if let media {
                    if media.kind == .video {
                        VideoDetailsView(initialMedia: media)
                    } else {
                        ComicDetailsView(initialMedia: media)
                    }
                }
            } label: {
                CoverImageView(
                    customCoverPath: entry.customCoverPath,
                    remoteURL: entry.coverURL,
                    placeholderIcon: entry.kind == .video ? "film" : "book.closed"
                )
                .frame(width: 48, height: 72)
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            }
            .buttonStyle(.plain)

            NavigationLink {
                if let media {
                    if media.kind == .video {
                        VideoDetailsView(initialMedia: media)
                    } else {
                        ComicDetailsView(initialMedia: media)
                    }
                }
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.mediaTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.onSurface)
                        .lineLimit(2)
                    Text("\(entry.itemTitle) • \(timeString)\(entry.kind == .video ? " · Video" : "")")
                        .font(.caption)
                        .foregroundStyle(palette.onSurfaceVariant)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)

            if let media, !media.inLibrary {
                Button {
                    store.toggleLibraryQuick(media: media)
                } label: {
                    Image(systemName: "heart")
                        .foregroundStyle(palette.onSurface)
                        .frame(width: 34, height: 34)
                }
                .buttonStyle(.borderless)
            }

            Button {
                try? store.database.deleteHistoryEntry(id: entry.id)
                store.reloadAll()
            } label: {
                Image(systemName: "trash")
                    .foregroundStyle(palette.onSurface)
                    .frame(width: 34, height: 34)
            }
            .buttonStyle(.borderless)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private func relativeDayHeader(for date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "Today" }
        if cal.isDateInYesterday(date) { return "Yesterday" }
        let fmt = DateFormatter()
        fmt.dateStyle = .medium
        return fmt.string(from: date)
    }
}
