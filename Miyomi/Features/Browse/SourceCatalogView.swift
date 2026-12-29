import SwiftUI

enum SourceCatalogTab: String, CaseIterable, Identifiable, Hashable {
    case search
    case popular
    case latest

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .search: return "Search"
        case .popular: return "Popular"
        case .latest: return "Latest"
        }
    }
}

/// Source catalog screen matching Android VideoSourceScreen.kt & VideoCatalogPager.
struct SourceCatalogView: View {
    let source: ExtensionEntry
    var initialTab: SourceCatalogTab = .popular
    var initialQuery: String = ""

    @Environment(AppStore.self) private var store
    @Environment(\.miyomiPalette) private var palette

    @State private var activeTab: SourceCatalogTab
    @State private var query: String
    @State private var allLoadedItems: [MediaItem] = []
    @State private var providerPage = 1
    @State private var hasMoreFromProvider = true
    @State private var currentAppPage = 1
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var requestGeneration = 0
    @State private var lastLoadedTab: SourceCatalogTab?

    private let itemsPerPage = 10
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 3)

    init(source: ExtensionEntry, initialTab: SourceCatalogTab = .popular, initialQuery: String = "") {
        self.source = source
        self.initialTab = initialTab
        self.initialQuery = initialQuery
        _activeTab = State(initialValue: initialQuery.isEmpty ? initialTab : .search)
        _query = State(initialValue: initialQuery)
    }

    private var visibleItems: [MediaItem] {
        let start = (currentAppPage - 1) * itemsPerPage
        guard start < allLoadedItems.count else { return [] }
        let end = min(start + itemsPerPage, allLoadedItems.count)
        return Array(allLoadedItems[start..<end])
    }

    private var totalKnownPages: Int {
        max(1, Int(ceil(Double(allLoadedItems.count) / Double(itemsPerPage))))
    }

    private var pageIndicatorText: String {
        "\(currentAppPage) of \(totalKnownPages)\(hasMoreFromProvider ? "+" : "")"
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(palette.onSurfaceVariant)
                    TextField("Search \(source.name)", text: $query)
                        .textFieldStyle(.plain)
                        .submitLabel(.search)
                        .onSubmit {
                            if activeTab == .search {
                                Task { await resetAndFetch(forceRefresh: true) }
                            } else {
                                activeTab = .search
                            }
                        }
                    if !query.isEmpty {
                        Button {
                            query = ""
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(palette.onSurfaceVariant)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 48)
                .background(palette.surfaceContainerHigh, in: Capsule())

                HStack(spacing: 8) {
                    ForEach(SourceCatalogTab.allCases) { tab in
                        let active = activeTab == tab
                        Button {
                            activeTab = tab
                        } label: {
                            HStack(spacing: 5) {
                                if active {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 12, weight: .bold))
                                }
                                Text(tab.displayName)
                                    .font(.subheadline.weight(.medium))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(active ? palette.onPrimary : palette.onSurface)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(Capsule().fill(active ? palette.primary : Color.clear))
                            .overlay(
                                Capsule().strokeBorder(active ? palette.primary : palette.outline, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(12)

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(palette.error)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 6)
            }

            VStack(spacing: 0) {
                if isLoading && visibleItems.isEmpty {
                    ProgressView("Loading \(source.name)...")
                        .tint(palette.primary)
                        .frame(maxHeight: .infinity)
                } else if visibleItems.isEmpty {
                    ContentUnavailableView("No results", systemImage: "magnifyingglass")
                        .frame(maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 4) {
                            ForEach(visibleItems, id: \.url) { item in
                                NavigationLink {
                                    if item.kind == .video {
                                        VideoDetailsView(initialMedia: item)
                                    } else {
                                        ComicDetailsView(initialMedia: item)
                                    }
                                } label: {
                                    M3LibraryGridItem(
                                        title: item.title,
                                        customCoverPath: item.customCoverPath,
                                        remoteURL: item.coverURL,
                                        displayMode: .compactGrid,
                                        showInLibraryBadge: store.isInLibrary(item),
                                        dimInLibrary: true
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 4)
                        .padding(.bottom, 16)
                    }
                    .refreshable { await resetAndFetch(forceRefresh: true) }

                    // Centered pagination bar matching Android VideoCatalogPager.
                    HStack(spacing: 28) {
                        Button {
                            if currentAppPage > 1 { currentAppPage -= 1 }
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.headline)
                        }
                        .disabled(currentAppPage <= 1)

                        Text(pageIndicatorText)
                            .font(.subheadline.monospacedDigit().weight(.semibold))
                            .foregroundStyle(palette.onSurface)

                        Button {
                            Task { await goToNextPage() }
                        } label: {
                            Image(systemName: "chevron.right")
                                .font(.headline)
                        }
                        .disabled(isLoading || (currentAppPage >= totalKnownPages && !hasMoreFromProvider))
                    }
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity)
                    .background(palette.surfaceContainerLow)
                }
            }
            .screenTabSwipe(selection: $activeTab, values: SourceCatalogTab.allCases)
        }
        .background(palette.background.ignoresSafeArea())
        .navigationTitle(source.name)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { store.recordSourceUsed(source.pkg, kind: source.kind) }
        .task(id: activeTab) {
            if lastLoadedTab != activeTab || allLoadedItems.isEmpty { await resetAndFetch() }
        }
    }

    private func resetAndFetch(forceRefresh: Bool = false) async {
        lastLoadedTab = activeTab
        requestGeneration += 1
        isLoading = false
        allLoadedItems = []
        providerPage = 1
        currentAppPage = 1
        hasMoreFromProvider = true
        await fetchNextBatch(forceRefresh: forceRefresh)
    }

    private func goToNextPage() async {
        let nextPage = currentAppPage + 1
        let neededCount = nextPage * itemsPerPage
        let generation = requestGeneration
        while allLoadedItems.count < neededCount && hasMoreFromProvider && generation == requestGeneration && !Task.isCancelled {
            await fetchNextBatch()
        }
        if generation == requestGeneration && (nextPage - 1) * itemsPerPage < allLoadedItems.count {
            currentAppPage = nextPage
        }
    }

    private func fetchNextBatch(forceRefresh: Bool = false) async {
        guard !isLoading, hasMoreFromProvider else { return }
        if activeTab == .search && query.trimmingCharacters(in: .whitespaces).isEmpty { return }
        let generation = requestGeneration
        isLoading = true
        errorMessage = nil
        defer { if generation == requestGeneration { isLoading = false } }
        do {
            let page = try await JSExtensionExecutor.fetchCatalog(
                ext: source,
                action: activeTab.rawValue,
                page: providerPage,
                query: query,
                forceRefresh: forceRefresh
            )
            guard generation == requestGeneration, !Task.isCancelled else { return }
            allLoadedItems.append(contentsOf: page.items)
            hasMoreFromProvider = page.hasNextPage && !page.items.isEmpty
            providerPage += 1
        } catch {
            guard generation == requestGeneration, !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
            hasMoreFromProvider = false
        }
    }
}
