import SwiftUI
import UIKit

struct UpdatesView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.miyomiPalette) private var palette

    @State private var selectedPage = 0 // 0 = Videos, 1 = Comics
    @State private var selectedIds: Set<String> = []
    @State private var showFilterSheet = false

    private var activeKind: MediaKind { selectedPage == 0 ? .video : .comic }

    private var activeFilters: UpdatesFilterSettings {
        activeKind == .video ? store.preferences.videoUpdatesFilters : store.preferences.comicUpdatesFilters
    }

    private var lastUpdated: Date? {
        activeKind == .video ? store.preferences.lastLibraryUpdateVideo : store.preferences.lastLibraryUpdateComic
    }

    private var filteredEntries: [UpdateEntry] {
        let base = activeKind == .video ? store.videoUpdates : store.comicUpdates
        return base.filter { entry in
            let dl = store.downloads.record(for: entry.itemId, kind: entry.kind)?.state == .completed
            let media = try? store.database.fetchMediaItem(id: entry.mediaId)
            let matchesCat = activeFilters.categoryIds.isEmpty ||
                (media?.categoryIds.contains(where: { activeFilters.categoryIds.contains($0) }) ?? false)
            let matchesSrc = activeFilters.sourceIds.isEmpty ||
                (media.map { activeFilters.sourceIds.contains($0.sourceId) } ?? false)

            return activeFilters.downloaded.matches(dl) &&
                activeFilters.unfinished.matches(!entry.isCompleted) &&
                activeFilters.started.matches(entry.isCompleted) &&
                matchesCat && matchesSrc
        }
    }

    private var groupedEntries: [(date: Date, title: String, items: [UpdateEntry])] {
        let cal = Calendar.current
        let grouped = Dictionary(grouping: filteredEntries) { cal.startOfDay(for: $0.date) }
        return grouped.keys.sorted(by: >).map { day in
            (date: day, title: relativeDayHeader(for: day), items: grouped[day] ?? [])
        }
    }

    var body: some View {
        @Bindable var prefs = store.preferences
        NavigationStack {
            VStack(spacing: 0) {
                M3PrimaryTabBar(
                    items: [
                        M3TabItem(
                            id: 0,
                            title: "Videos",
                            badgeCount: selectedPage != 0 ? store.unseenVideoUpdates : nil
                        ),
                        M3TabItem(
                            id: 1,
                            title: "Comics",
                            badgeCount: selectedPage != 1 ? store.unseenComicUpdates : nil
                        )
                    ],
                    selectedIndex: $selectedPage
                )
                .onChange(of: selectedPage) { _, newPage in
                    selectedIds.removeAll()
                    store.markUpdatesSeen(kind: newPage == 0 ? .video : .comic)
                }

                List {
                    Section {
                        Text(lastUpdatedText)
                            .font(.subheadline.italic())
                            .foregroundStyle(palette.onSurfaceVariant)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .listRowInsets(EdgeInsets())
                            .listRowSeparator(.hidden)
                            .listRowBackground(palette.background)
                    }

                    if filteredEntries.isEmpty {
                        ContentUnavailableView(
                            activeFilters.hasActiveFilters ? "No matching updates" : "No recent updates",
                            systemImage: "bell",
                            description: Text("Pull down or tap refresh to check your library.")
                        )
                        .listRowSeparator(.hidden)
                        .listRowBackground(palette.background)
                    } else {
                        ForEach(groupedEntries, id: \.date) { group in
                            Section {
                                M3ListGroupHeader(text: group.title)
                                    .listRowInsets(EdgeInsets())
                                    .listRowSeparator(.hidden)
                                    .listRowBackground(palette.background)

                                ForEach(group.items) { entry in
                                    updateRow(entry)
                                        .listRowInsets(EdgeInsets())
                                        .listRowSeparator(.hidden)
                                        .listRowBackground(
                                            selectedIds.contains(entry.id)
                                                ? palette.secondaryContainer.opacity(0.55)
                                                : palette.background
                                        )
                                }
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .padding(.bottom, selectedIds.isEmpty ? MiyomiTheme.floatingTabBarClearance : 76)
                .screenTabSwipe(selection: $selectedPage, values: [0, 1], enabled: selectedIds.isEmpty)
                .refreshable {
                    await store.refreshLibrary(kind: activeKind)
                }
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !selectedIds.isEmpty {
                    ToolbarItem(placement: .topBarLeading) {
                        HStack(spacing: 12) {
                            Button { selectedIds.removeAll() } label: { Image(systemName: "xmark") }
                            Text("\(selectedIds.count)").font(.headline)
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        HStack(spacing: 14) {
                            Button {
                                selectedIds = Set(filteredEntries.map(\.id))
                            } label: { Image(systemName: "checkmark.square") }
                            Button {
                                selectedIds = Set(filteredEntries.map(\.id)).subtracting(selectedIds)
                            } label: { Image(systemName: "arrow.left.arrow.right") }
                        }
                    }
                } else {
                    ToolbarItem(placement: .topBarLeading) {
                        Text("Updates")
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(palette.onSurface)
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        HStack(spacing: 14) {
                            Button {
                                showFilterSheet = true
                            } label: {
                                Image(systemName: "line.3.horizontal.decrease")
                                    .foregroundStyle(activeFilters.hasActiveFilters ? palette.primary : palette.onSurface)
                            }
                            Button {
                                Task { await store.refreshLibrary(kind: activeKind) }
                            } label: {
                                if store.isRefreshingLibrary {
                                    ProgressView().scaleEffect(0.75)
                                } else {
                                    Image(systemName: "arrow.clockwise")
                                }
                            }
                        }
                    }
                }
            }
            .overlay(alignment: .bottom) {
                if !selectedIds.isEmpty {
                    M3BottomActionMenu(items: [
                        M3BottomActionItem(
                            title: activeKind == .video ? "Watched" : "Read",
                            systemImage: "checkmark.circle"
                        ) {
                            markSelected(completed: true)
                        },
                        M3BottomActionItem(
                            title: activeKind == .video ? "Unwatched" : "Unread",
                            systemImage: "circle"
                        ) {
                            markSelected(completed: false)
                        }
                    ])
                }
            }
            .onChange(of: selectedIds.isEmpty) { _, isEmpty in
                store.isBottomBarHidden = !isEmpty
            }
            .onDisappear {
                store.isBottomBarHidden = false
                store.markUpdatesSeen(kind: activeKind)
            }
            .onAppear {
                store.markUpdatesSeen(kind: activeKind)
            }
            .sheet(isPresented: $showFilterSheet) {
                if activeKind == .video {
                    UpdatesFilterSheet(
                        kind: .video,
                        categories: store.videoCategories,
                        sources: store.installedSources(kind: .video),
                        filters: $prefs.videoUpdatesFilters
                    )
                } else {
                    UpdatesFilterSheet(
                        kind: .comic,
                        categories: store.comicCategories,
                        sources: store.installedSources(kind: .comic),
                        filters: $prefs.comicUpdatesFilters
                    )
                }
            }
        }
    }

    private var lastUpdatedText: String {
        guard let lastUpdated else { return "Library last updated: Never" }
        let fmt = RelativeDateTimeFormatter()
        fmt.unitsStyle = .full
        return "Library last updated: \(fmt.localizedString(for: lastUpdated, relativeTo: Date()))"
    }

    private func relativeDayHeader(for date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "Today" }
        if cal.isDateInYesterday(date) { return "Yesterday" }
        let fmt = DateFormatter()
        fmt.dateStyle = .medium
        return fmt.string(from: date)
    }

    private func updateRow(_ entry: UpdateEntry) -> some View {
        let alpha = entry.isCompleted ? 0.38 : 1.0
        let dl = store.downloads.record(for: entry.itemId, kind: entry.kind)

        let rowContent = HStack(spacing: 14) {
            CoverImageView(
                customCoverPath: entry.customCoverPath,
                remoteURL: entry.coverURL,
                placeholderIcon: entry.kind == .video ? "film" : "book.closed"
            )
            .frame(width: 44, height: 44)
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(entry.mediaTitle)
                    .font(.subheadline)
                    .foregroundStyle(palette.onSurface.opacity(alpha))
                    .lineLimit(1)

                HStack(spacing: 5) {
                    if !entry.isCompleted {
                        Circle()
                            .fill(palette.primary)
                            .frame(width: 7, height: 7)
                    }
                    Text(entry.itemTitle)
                        .font(.caption)
                        .foregroundStyle(palette.onSurface.opacity(alpha))
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 4)

            if dl?.state == .completed {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 19))
                    .foregroundStyle(palette.onSurface)
            } else if dl?.state == .downloading || dl?.state == .queued {
                ProgressView().scaleEffect(0.75)
            }
        }
        .frame(height: 56)
        .padding(.horizontal, 16)
        .contentShape(Rectangle())

        return Group {
            if !selectedIds.isEmpty {
                Button { toggle(entry.id) } label: { rowContent }
                    .buttonStyle(.plain)
            } else {
                NavigationLink {
                    if let media = try? store.database.fetchMediaItem(id: entry.mediaId) {
                        if media.kind == .video {
                            VideoDetailsView(initialMedia: media)
                        } else {
                            ComicDetailsView(initialMedia: media)
                        }
                    }
                } label: {
                    rowContent
                }
                .buttonStyle(.plain)
                .simultaneousGesture(LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    toggle(entry.id)
                })
            }
        }
    }

    private func toggle(_ id: String) {
        if selectedIds.contains(id) {
            selectedIds.remove(id)
        } else {
            selectedIds.insert(id)
        }
    }

    private func markSelected(completed: Bool) {
        let targets = filteredEntries.filter { selectedIds.contains($0.id) }
        for entry in targets {
            if entry.kind == .video {
                try? store.database.setEpisodeWatched(id: entry.itemId, watched: completed)
            } else {
                try? store.database.setChapterRead(id: entry.itemId, read: completed)
            }
        }
        selectedIds.removeAll()
        store.reloadAll()
    }
}
