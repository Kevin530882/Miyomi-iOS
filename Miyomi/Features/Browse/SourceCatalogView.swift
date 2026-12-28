import SwiftUI

enum SourceCatalogTab: String, CaseIterable, Identifiable {
    case popular
    case latest
    case search

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .popular: return "Popular"
        case .latest: return "Latest"
        case .search: return "Search"
        }
    }
}

/// Source browse/search screen with 10-item-per-page pagination matching Miyomi VideoCatalogPager.
struct SourceCatalogView: View {
    let source: ExtensionEntry
    var initialTab: SourceCatalogTab = .popular
    var initialQuery: String = ""

    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var activeTab: SourceCatalogTab
    @State private var query: String
    @State private var allLoadedItems: [MediaItem] = []
    @State private var providerPage = 1
    @State private var hasMoreFromProvider = true
    @State private var currentAppPage = 1
    @State private var isLoading = false
    @State private var errorMessage: String?

    private let itemsPerPage = 10
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)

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
        let suffix = hasMoreFromProvider ? "+" : ""
        return "\(currentAppPage) of \(totalKnownPages)\(suffix)"
    }

    var body: some View {
        VStack(spacing: 10) {
            Picker("Mode", selection: $activeTab) {
                ForEach(SourceCatalogTab.allCases) { tab in
                    Text(tab.displayName).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .onChange(of: activeTab) { _, _ in
                Task { await resetAndFetch() }
            }

            if activeTab == .search {
                HStack {
                    TextField("Search \(source.name)...", text: $query)
                        .textFieldStyle(.roundedBorder)
                        .submitLabel(.search)
                        .onSubmit { Task { await resetAndFetch() } }
                    Button("Go") {
                        Task { await resetAndFetch() }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(MiyomiTheme.adaptiveAccent(for: colorScheme))
                }
                .padding(.horizontal)
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .padding(.horizontal)
            }

            if isLoading && visibleItems.isEmpty {
                ProgressView("Loading \(source.name)...")
                    .frame(maxHeight: .infinity)
            } else if visibleItems.isEmpty {
                ContentUnavailableView("No Results", systemImage: "magnifyingglass")
                    .frame(maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(visibleItems, id: \.url) { item in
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
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.top, 4)
                    .padding(.bottom, 16)
                }

                // Centered pagination bar matching Miyomi VideoCatalogPager.
                HStack(spacing: 24) {
                    Button {
                        if currentAppPage > 1 {
                            currentAppPage -= 1
                        }
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.headline)
                    }
                    .disabled(currentAppPage <= 1)

                    Text(pageIndicatorText)
                        .font(.subheadline.monospacedDigit().weight(.semibold))

                    Button {
                        Task { await goToNextPage() }
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.headline)
                    }
                    .disabled(isLoading || (currentAppPage >= totalKnownPages && !hasMoreFromProvider))
                }
                .padding(.vertical, 10)
            }
        }
        .navigationTitle(source.name)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if allLoadedItems.isEmpty {
                await resetAndFetch()
            }
        }
    }

    private func resetAndFetch() async {
        allLoadedItems = []
        providerPage = 1
        currentAppPage = 1
        hasMoreFromProvider = true
        await fetchNextBatch()
    }

    private func goToNextPage() async {
        let nextPage = currentAppPage + 1
        let neededCount = nextPage * itemsPerPage
        while allLoadedItems.count < neededCount && hasMoreFromProvider {
            await fetchNextBatch()
        }
        if (nextPage - 1) * itemsPerPage < allLoadedItems.count {
            currentAppPage = nextPage
        }
    }

    private func fetchNextBatch() async {
        guard !isLoading, hasMoreFromProvider else { return }
        if activeTab == .search && query.trimmingCharacters(in: .whitespaces).isEmpty {
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let page = try await JSExtensionExecutor.fetchCatalog(
                ext: source,
                action: activeTab.rawValue,
                page: providerPage,
                query: query
            )
            allLoadedItems.append(contentsOf: page.items)
            hasMoreFromProvider = page.hasNextPage && !page.items.isEmpty
            providerPage += 1
        } catch {
            errorMessage = error.localizedDescription
            hasMoreFromProvider = false
        }
    }
}
