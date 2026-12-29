import SwiftUI

/// Global Search matching Android GlobalSearchScreen.kt + GlobalSearchToolbar.kt.
struct GlobalSearchView: View {
    let kind: MediaKind
    var initialQuery: String = ""
    var migrationOriginal: MediaItem?

    @Environment(AppStore.self) private var store
    @Environment(\.miyomiPalette) private var palette

    @State private var query: String
    @State private var isSearching = false
    @State private var progress = 0
    @State private var total = 0
    @State private var searchTask: Task<Void, Never>?

    init(kind: MediaKind, initialQuery: String = "", migrationOriginal: MediaItem? = nil) {
        self.kind = kind
        self.initialQuery = initialQuery
        self.migrationOriginal = migrationOriginal
        _query = State(initialValue: initialQuery)
    }

    private var cachedResults: [String: [MediaItem]] {
        kind == .video ? store.videoGlobalSearchResults : store.comicGlobalSearchResults
    }

    private var eligibleSources: [ExtensionEntry] {
        var sources = store.installedSources(kind: kind)
        if store.preferences.globalSearchPinnedOnly {
            sources = sources.filter(\.pinned)
        }
        if store.preferences.globalSearchHasResultsOnly {
            sources = sources.filter { !(cachedResults[$0.pkg]?.isEmpty ?? true) }
        }
        return sources.sorted { lhs, rhs in
            let lHas = !(cachedResults[lhs.pkg]?.isEmpty ?? true)
            let rHas = !(cachedResults[rhs.pkg]?.isEmpty ?? true)
            if lHas != rHas { return lHas && !rHas }
            if lhs.pinned != rhs.pinned { return lhs.pinned && !rhs.pinned }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    var body: some View {
        @Bindable var prefs = store.preferences
        VStack(spacing: 0) {
            if isSearching && total > 0 {
                ProgressView(value: Double(progress), total: Double(total))
                    .tint(palette.primary)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    filterChip(
                        title: "Pinned",
                        systemImage: "pin.fill",
                        selected: prefs.globalSearchPinnedOnly
                    ) {
                        prefs.globalSearchPinnedOnly = true
                    }
                    filterChip(
                        title: "All",
                        systemImage: "checkmark.circle",
                        selected: !prefs.globalSearchPinnedOnly
                    ) {
                        prefs.globalSearchPinnedOnly = false
                    }
                    Divider().frame(height: 22)
                    filterChip(
                        title: "Has results",
                        systemImage: "line.3.horizontal.decrease",
                        selected: prefs.globalSearchHasResultsOnly
                    ) {
                        prefs.globalSearchHasResultsOnly.toggle()
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            .background(palette.surface)

            Rectangle()
                .fill(palette.outlineVariant.opacity(0.5))
                .frame(height: 0.7)

            if eligibleSources.isEmpty {
                ContentUnavailableView(
                    "No matching sources",
                    systemImage: "magnifyingglass",
                    description: Text("Install a \(kind.displayName.lowercased()) extension or adjust your filters.")
                )
                .frame(maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 18) {
                        ForEach(eligibleSources) { source in
                            VStack(alignment: .leading, spacing: 10) {
                                NavigationLink {
                                    SourceCatalogView(source: source, initialTab: .search, initialQuery: query)
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(source.name)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(palette.onSurface)
                                            Text(source.language.uppercased())
                                                .font(.caption2)
                                                .foregroundStyle(palette.onSurfaceVariant)
                                        }
                                        Spacer()
                                        Image(systemName: "arrow.right")
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(palette.onSurface)
                                    }
                                    .padding(.horizontal, 16)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                let items = cachedResults[source.pkg] ?? []
                                if items.isEmpty {
                                    Text(isSearching ? "Searching..." : "No results")
                                        .font(.caption)
                                        .foregroundStyle(palette.onSurfaceVariant)
                                        .padding(.horizontal, 16)
                                } else {
                                    ScrollView(.horizontal, showsIndicators: false) {
                                        LazyHStack(spacing: 8) {
                                            ForEach(items, id: \.url) { item in
                                                NavigationLink {
                                                    if let original = migrationOriginal {
                                                        MigrationReplacementReviewView(
                                                            kind: kind,
                                                            original: original,
                                                            replacement: item
                                                        )
                                                    } else if item.kind == .video {
                                                        VideoDetailsView(initialMedia: item)
                                                    } else {
                                                        ComicDetailsView(initialMedia: item)
                                                    }
                                                } label: {
                                                    M3LibraryGridItem(
                                                        title: item.title,
                                                        customCoverPath: item.customCoverPath,
                                                        remoteURL: item.coverURL,
                                                        displayMode: .comfortableGrid,
                                                        showInLibraryBadge: store.isInLibrary(item),
                                                        dimInLibrary: true
                                                    )
                                                    .frame(width: 106)
                                                }
                                                .buttonStyle(.plain)
                                            }
                                        }
                                        .padding(.horizontal, 16)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.vertical, 12)
                }
            }
        }
        .background(palette.background.ignoresSafeArea())
        .navigationTitle("Search \(kind.displayName)")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "Search all \(kind.displayName.lowercased()) sources")
        .onSubmit(of: .search) {
            runGlobalSearch()
        }
        .onAppear {
            if !initialQuery.isEmpty && query != initialQuery {
                query = initialQuery
                runGlobalSearch()
            } else if query.isEmpty {
                query = kind == .video ? store.videoGlobalSearchQuery : store.comicGlobalSearchQuery
            }
        }
        .onDisappear {
            searchTask?.cancel()
        }
    }

    private func filterChip(title: String, systemImage: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: 12))
                Text(title)
                    .font(.caption.weight(.semibold))
            }
            .foregroundStyle(selected ? palette.onSecondaryContainer : palette.onSurfaceVariant)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(selected ? palette.secondaryContainer : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(selected ? Color.clear : palette.outlineVariant, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func runGlobalSearch() {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        searchTask?.cancel()

        if kind == .video {
            store.videoGlobalSearchQuery = trimmed
            store.videoGlobalSearchResults = [:]
        } else {
            store.comicGlobalSearchQuery = trimmed
            store.comicGlobalSearchResults = [:]
        }

        let sources = store.installedSources(kind: kind)
        total = sources.count
        progress = 0

        searchTask = Task {
            isSearching = true
            defer { isSearching = false }

            let batchSize = 5
            var index = 0
            while index < sources.count && !Task.isCancelled {
                let end = min(index + batchSize, sources.count)
                let slice = Array(sources[index..<end])
                await withTaskGroup(of: (String, [MediaItem]).self) { group in
                    for source in slice {
                        group.addTask {
                            let page = try? await JSExtensionExecutor.fetchCatalog(
                                ext: source,
                                action: "search",
                                page: 1,
                                query: trimmed
                            )
                            return (source.pkg, page?.items ?? [])
                        }
                    }
                    for await (pkg, items) in group {
                        if kind == .video {
                            store.videoGlobalSearchResults[pkg] = items
                        } else {
                            store.comicGlobalSearchResults[pkg] = items
                        }
                        progress += 1
                    }
                }
                index = end
            }
        }
    }
}
