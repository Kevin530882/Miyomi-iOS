import SwiftUI

struct VideosHomeView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedCategoryId: Int64?
    @State private var searchText = ""
    @State private var popularPreview: [MediaItem] = []
    @State private var latestPreview: [MediaItem] = []
    @State private var isLoadingSource = false

    // Multi-select state matching Miyomi parity.
    @State private var isSelecting = false
    @State private var selectedIds: Set<Int64> = []
    @State private var showBulkCategorySheet = false
    @State private var showDeleteConfirm = false
    @State private var deleteDownloadsWithRemoval = false

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)

    private var videoSources: [ExtensionEntry] {
        store.installedSources(kind: .video)
    }

    private var activeSource: ExtensionEntry? {
        if let saved = store.preferences.selectedVideoSourceId,
           let found = videoSources.first(where: { $0.pkg == saved }) {
            return found
        }
        return videoSources.first
    }

    private var filteredLibrary: [MediaItem] {
        let base: [MediaItem]
        if let catId = selectedCategoryId {
            base = store.videoLibrary.filter { $0.categoryIds.contains(catId) }
        } else {
            base = store.videoLibrary
        }
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return base }
        return base.filter { $0.title.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    if !store.continueWatching.isEmpty && !isSelecting {
                        continueWatchingSection
                    }

                    if let activeSource, !isSelecting {
                        sourceFeedSection(source: activeSource)
                    }

                    savedLibrarySection
                }
                .padding(.top, 4)
                .padding(.bottom, MiyomiTheme.floatingTabBarClearance + (isSelecting ? 64 : 0))
            }
            .navigationTitle(isSelecting ? "\(selectedIds.count) Selected" : "Videos")
            .searchable(text: $searchText, prompt: "Filter video library")
            .refreshable {
                await store.refreshLibrary(kind: .video)
                if let activeSource {
                    await loadHomeFeeds(for: activeSource)
                }
            }
            .toolbar {
                if isSelecting {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Cancel") {
                            isSelecting = false
                            selectedIds.removeAll()
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu("Select") {
                            Button("Select All") {
                                selectedIds = Set(filteredLibrary.map(\.id))
                            }
                            Button("Invert Selection") {
                                let all = Set(filteredLibrary.map(\.id))
                                selectedIds = all.subtracting(selectedIds)
                            }
                        }
                    }
                } else {
                    if !videoSources.isEmpty {
                        ToolbarItem(placement: .topBarLeading) {
                            Menu {
                                ForEach(videoSources) { source in
                                    Button {
                                        store.preferences.selectedVideoSourceId = source.pkg
                                        Task { await loadHomeFeeds(for: source) }
                                    } label: {
                                        if source.pkg == activeSource?.pkg {
                                            Label(source.name, systemImage: "checkmark")
                                        } else {
                                            Text(source.name)
                                        }
                                    }
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Text(activeSource?.name ?? "Source")
                                        .font(.subheadline.weight(.semibold))
                                    Image(systemName: "chevron.down")
                                        .font(.caption2.weight(.bold))
                                }
                            }
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        NavigationLink {
                            GlobalSearchView(kind: .video)
                        } label: {
                            Image(systemName: "magnifyingglass")
                        }
                    }
                }
            }
            .overlay(alignment: .bottom) {
                if isSelecting && !selectedIds.isEmpty {
                    selectionActionBar
                        .padding(.bottom, MiyomiTheme.floatingTabBarClearance - 8)
                }
            }
            .task(id: activeSource?.pkg) {
                if let activeSource {
                    await loadHomeFeeds(for: activeSource)
                }
            }
            .sheet(isPresented: $showBulkCategorySheet) {
                CategoryPickerSheet(
                    title: "Move Categories",
                    categories: store.videoCategories,
                    initialSelection: [],
                    onConfirm: { cats in
                        store.bulkMoveCategories(mediaIds: selectedIds, categoryIds: Array(cats))
                        isSelecting = false
                        selectedIds.removeAll()
                    }
                )
            }
            .confirmationDialog(
                "Remove \(selectedIds.count) item(s) from library?",
                isPresented: $showDeleteConfirm,
                titleVisibility: .visible
            ) {
                Button("Remove Only", role: .destructive) {
                    store.bulkRemoveFromLibrary(mediaIds: selectedIds, kind: .video, deleteDownloads: false)
                    isSelecting = false
                    selectedIds.removeAll()
                }
                Button("Remove & Delete Downloads", role: .destructive) {
                    store.bulkRemoveFromLibrary(mediaIds: selectedIds, kind: .video, deleteDownloads: true)
                    isSelecting = false
                    selectedIds.removeAll()
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    // MARK: - Sections

    private var continueWatchingSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Continue Watching")
                .font(.headline)
                .padding(.horizontal)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(store.continueWatching, id: \.1.id) { media, episode in
                        NavigationLink {
                            VideoDetailsView(initialMedia: media)
                        } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                ZStack(alignment: .bottom) {
                                    CoverImageView(
                                        customCoverPath: media.customCoverPath,
                                        remoteURL: media.coverURL,
                                        placeholderIcon: "play.rectangle"
                                    )
                                    .frame(width: 148, height: 86)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                                    ProgressView(value: episode.progressFraction)
                                        .tint(MiyomiTheme.accent)
                                        .padding(.horizontal, 6)
                                        .padding(.bottom, 6)
                                }
                                Text(media.title)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Text(episode.name)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .frame(width: 148)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal)
            }
        }
    }

    @ViewBuilder
    private func sourceFeedSection(source: ExtensionEntry) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if isLoadingSource && popularPreview.isEmpty {
                ProgressView("Loading \(source.name)...")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }

            if !popularPreview.isEmpty {
                horizontalRail(title: "Popular", source: source, initialTab: .popular, items: popularPreview)
            }
            if !latestPreview.isEmpty {
                horizontalRail(title: "Recently Added", source: source, initialTab: .latest, items: latestPreview)
            }
        }
    }

    private func horizontalRail(
        title: String,
        source: ExtensionEntry,
        initialTab: SourceCatalogTab,
        items: [MediaItem]
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            NavigationLink {
                SourceCatalogView(source: source, initialTab: initialTab)
            } label: {
                HStack {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Spacer()
                    Text("Browse all")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MiyomiTheme.adaptiveAccent(for: colorScheme))
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(MiyomiTheme.adaptiveAccent(for: colorScheme))
                }
                .contentShape(Rectangle())
                .padding(.horizontal)
            }
            .buttonStyle(.plain)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 10) {
                    ForEach(items, id: \.url) { item in
                        NavigationLink {
                            VideoDetailsView(initialMedia: item)
                        } label: {
                            MediaPosterCard(
                                title: item.title,
                                customCoverPath: item.customCoverPath,
                                remoteURL: item.coverURL,
                                inLibraryBadge: store.isInLibrary(item),
                                dimInLibrary: true
                            )
                            .frame(width: 112)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal)
            }
        }
    }

    private var savedLibrarySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Library")
                    .font(.headline)
                Spacer()
                Text("\(filteredLibrary.count)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    categoryChip(title: "All", isSelected: selectedCategoryId == nil) {
                        selectedCategoryId = nil
                    }
                    ForEach(store.videoCategories) { category in
                        categoryChip(title: category.name, isSelected: selectedCategoryId == category.id) {
                            selectedCategoryId = category.id
                        }
                    }
                }
                .padding(.horizontal)
            }

            if filteredLibrary.isEmpty {
                ContentUnavailableView(
                    "No Saved Videos",
                    systemImage: "play.rectangle",
                    description: Text(
                        videoSources.isEmpty
                            ? "Add a JavaScript video extension repository in Browse → Extensions to get started."
                            : "Save titles from a source catalog or search to build your video library."
                    )
                )
                .padding(.top, 24)
            } else {
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(filteredLibrary) { item in
                        if isSelecting {
                            Button {
                                toggleSelection(item.id)
                            } label: {
                                MediaPosterCard(
                                    title: item.title,
                                    customCoverPath: item.customCoverPath,
                                    remoteURL: item.coverURL,
                                    isSelected: selectedIds.contains(item.id),
                                    showSelectionOverlay: true
                                )
                            }
                            .buttonStyle(.plain)
                        } else {
                            NavigationLink {
                                VideoDetailsView(initialMedia: item)
                            } label: {
                                MediaPosterCard(
                                    title: item.title,
                                    customCoverPath: item.customCoverPath,
                                    remoteURL: item.coverURL
                                )
                            }
                            .buttonStyle(.plain)
                            .simultaneousGesture(
                                LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                                    isSelecting = true
                                    selectedIds.insert(item.id)
                                }
                            )
                        }
                    }
                }
                .padding(.horizontal)
            }
        }
    }

    private func categoryChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(
                    Capsule().fill(
                        isSelected
                            ? MiyomiTheme.adaptiveAccent(for: colorScheme)
                            : Color.secondary.opacity(0.14)
                    )
                )
                .foregroundStyle(
                    isSelected
                        ? (colorScheme == .dark ? MiyomiTheme.darkSurface : .white)
                        : .primary
                )
        }
        .buttonStyle(.plain)
    }

    private var selectionActionBar: some View {
        HStack(spacing: 18) {
            Button {
                showBulkCategorySheet = true
            } label: {
                VStack(spacing: 2) {
                    Image(systemName: "folder")
                    Text("Categories").font(.caption2)
                }
            }
            Button {
                store.bulkMarkAllUnits(mediaIds: selectedIds, kind: .video, completed: true)
                isSelecting = false
                selectedIds.removeAll()
            } label: {
                VStack(spacing: 2) {
                    Image(systemName: "checkmark.circle")
                    Text("Watched").font(.caption2)
                }
            }
            Button {
                store.bulkMarkAllUnits(mediaIds: selectedIds, kind: .video, completed: false)
                isSelecting = false
                selectedIds.removeAll()
            } label: {
                VStack(spacing: 2) {
                    Image(systemName: "circle")
                    Text("Unwatched").font(.caption2)
                }
            }
            Button(role: .destructive) {
                showDeleteConfirm = true
            } label: {
                VStack(spacing: 2) {
                    Image(systemName: "trash")
                    Text("Remove").font(.caption2)
                }
            }
        }
        .font(.subheadline)
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.22), radius: 12, y: 4)
    }

    private func toggleSelection(_ id: Int64) {
        if selectedIds.contains(id) {
            selectedIds.remove(id)
        } else {
            selectedIds.insert(id)
        }
    }

    private func loadHomeFeeds(for source: ExtensionEntry) async {
        isLoadingSource = true
        defer { isLoadingSource = false }
        if let pop = try? await JSExtensionExecutor.fetchCatalog(ext: source, action: "popular", page: 1) {
            popularPreview = Array(pop.items.prefix(12))
        }
        if let lat = try? await JSExtensionExecutor.fetchCatalog(ext: source, action: "latest", page: 1) {
            latestPreview = Array(lat.items.prefix(12))
        }
    }
}
