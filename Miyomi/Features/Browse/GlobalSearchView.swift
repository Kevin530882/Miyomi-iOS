import SwiftUI

/// Shared horizontal-row global search for both Videos and Comics (matching Miyomi Round 5).
struct GlobalSearchView: View {
    let kind: MediaKind
    var initialQuery: String = ""

    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var query: String
    @State private var isSearching = false
    @State private var searchTask: Task<Void, Never>?

    init(kind: MediaKind, initialQuery: String = "") {
        self.kind = kind
        self.initialQuery = initialQuery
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
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Toggle("Pinned", isOn: $prefs.globalSearchPinnedOnly)
                    .toggleStyle(.button)
                    .controlSize(.small)
                Toggle("Has results", isOn: $prefs.globalSearchHasResultsOnly)
                    .toggleStyle(.button)
                    .controlSize(.small)
                Spacer()
                if isSearching {
                    ProgressView().scaleEffect(0.8)
                }
            }
            .padding(.horizontal)

            if eligibleSources.isEmpty {
                ContentUnavailableView(
                    "No Matching Sources",
                    systemImage: "magnifyingglass",
                    description: Text("Install a \(kind.displayName.lowercased()) extension or adjust your filters.")
                )
                .frame(maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 18) {
                        ForEach(eligibleSources) { source in
                            VStack(alignment: .leading, spacing: 8) {
                                NavigationLink {
                                    SourceCatalogView(source: source, initialTab: .search, initialQuery: query)
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(source.name)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(.primary)
                                            Text(source.language.uppercased())
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Image(systemName: "arrow.right")
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(MiyomiTheme.adaptiveAccent(for: colorScheme))
                                    }
                                    .padding(.horizontal)
                                }
                                .buttonStyle(.plain)

                                let items = cachedResults[source.pkg] ?? []
                                if items.isEmpty {
                                    Text(isSearching ? "Searching..." : "No results")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal)
                                } else {
                                    ScrollView(.horizontal, showsIndicators: false) {
                                        LazyHStack(spacing: 10) {
                                            ForEach(items, id: \.url) { item in
                                                NavigationLink {
                                                    if item.kind == .video {
                                                        VideoDetailsView(initialMedia: item)
                                                    } else {
                                                        ComicDetailsView(initialMedia: item)
                                                    }
                                                } label: {
                                                    MediaPosterCard(
                                                        title: item.title,
                                                        customCoverPath: item.customCoverPath,
                                                        remoteURL: item.coverURL,
                                                        inLibraryBadge: store.isInLibrary(item),
                                                        dimInLibrary: true
                                                    )
                                                    .frame(width: 106)
                                                }
                                                .buttonStyle(.plain)
                                            }
                                        }
                                        .padding(.horizontal)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.vertical, 8)
                }
            }
        }
        .navigationTitle("Search \(kind.displayName)")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "Search all \(kind.displayName.lowercased()) sources")
        .onSubmit(of: .search) {
            runGlobalSearch()
        }
        .onAppear {
            if !initialQuery.isEmpty {
                query = initialQuery
                runGlobalSearch()
            } else {
                query = kind == .video ? store.videoGlobalSearchQuery : store.comicGlobalSearchQuery
            }
        }
        .onDisappear {
            searchTask?.cancel()
        }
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
        searchTask = Task {
            isSearching = true
            defer { isSearching = false }

            // Limit concurrency to 5 sources at once (matching Miyomi Round 5 section 16.3).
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
                    }
                }
                index = end
            }
        }
    }
}
