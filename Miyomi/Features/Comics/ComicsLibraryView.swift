import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct ComicsLibraryView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.miyomiPalette) private var palette

    @State private var selectedCategoryIndex = 0
    @State private var searchText = ""
    @State private var isSearching = false
    @State private var showFilterSheet = false
    @State private var showCBZImporter = false
    @State private var importError: String?

    @State private var selectedIds: Set<Int64> = []
    @State private var showBulkCategorySheet = false
    @State private var showDeleteConfirm = false
    @State private var randomTarget: MediaItem?
    @State private var showBackToTop = false

    private var settings: MediaLibraryDisplaySettings {
        store.preferences.comicLibrarySettings
    }

    private var categories: [LibraryCategory] {
        store.comicCategories
    }

    private var effectiveColumnCount: Int {
        settings.columns > 0 ? settings.columns : 3
    }

    private var gridColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 4), count: effectiveColumnCount)
    }

    private func items(for category: LibraryCategory?) -> [MediaItem] {
        let base: [MediaItem]
        if let category, settings.showTabs && categories.count > 1 {
            base = store.comicLibrary.filter { $0.categoryIds.contains(category.id) }
        } else {
            base = store.comicLibrary
        }
        let filtered = base.filter { item in
            let summary = store.comicUnitSummaries[item.id] ?? MediaUnitSummary()
            let matchesQuery = searchText.isEmpty || item.title.localizedCaseInsensitiveContains(searchText)
            let tracked = store.trackerLinks.contains { $0.mediaId == item.id }
            return matchesQuery &&
                settings.downloaded.matches(summary.downloaded > 0) &&
                settings.unfinished.matches(summary.unfinished > 0) &&
                settings.started.matches(summary.started) &&
                settings.completed.matches(item.status == .completed) &&
                settings.tracked.matches(tracked)
        }
        return sortLibrary(filtered, summaries: store.comicUnitSummaries, settings: settings)
    }

    private var activeCategory: LibraryCategory? {
        guard !categories.isEmpty else { return nil }
        return categories[min(selectedCategoryIndex, categories.count - 1)]
    }

    private var visibleComics: [MediaItem] {
        items(for: activeCategory)
    }

    var body: some View {
        @Bindable var prefs = store.preferences
        NavigationStack {
            VStack(spacing: 0) {
                if settings.showTabs && categories.count > 1 {
                    M3PrimaryTabBar(
                        items: categories.enumerated().map { idx, cat in
                            M3TabItem(
                                id: idx,
                                title: settings.showCount ? "\(cat.name) (\(items(for: cat).count))" : cat.name
                            )
                        },
                        selectedIndex: $selectedCategoryIndex,
                        scrollable: true
                    )
                }

                if isSearching {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(palette.onSurfaceVariant)
                        TextField("Filter library", text: $searchText)
                            .textFieldStyle(.plain)
                        if !searchText.isEmpty {
                            Button { searchText = "" } label: {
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

                if let importError {
                    Text(importError)
                        .font(.caption)
                        .foregroundStyle(palette.error)
                        .padding(.horizontal, 16)
                        .padding(.top, 6)
                }

                ScrollViewReader { proxy in
                    ScrollView {
                        Color.clear.frame(height: 1).id("comic-top")
                        if visibleComics.isEmpty {
                            VStack(spacing: 12) {
                                ContentUnavailableView(
                                    searchText.isEmpty ? "Your library is empty" : "No matches found",
                                    systemImage: "books.vertical",
                                    description: Text(
                                        searchText.isEmpty
                                            ? "Import a local CBZ archive or browse extensions to add comics."
                                            : "Try a different filter or search globally."
                                    )
                                )
                                if searchText.isEmpty {
                                    HStack(spacing: 12) {
                                        Button("Import CBZ") {
                                            showCBZImporter = true
                                        }
                                        .buttonStyle(.bordered)
                                        Button("Browse sources") {
                                            store.openBrowse(kind: .comic, section: 0)
                                        }
                                        .buttonStyle(.borderedProminent)
                                        .tint(palette.primary)
                                        .foregroundStyle(palette.onPrimary)
                                    }
                                }
                            }
                            .padding(.top, 52)
                        } else if settings.displayMode == .list {
                            LazyVStack(spacing: 0) {
                                ForEach(visibleComics) { comic in
                                    comicListRow(comic)
                                }
                            }
                        } else {
                            LazyVGrid(columns: gridColumns, spacing: 4) {
                                ForEach(Array(visibleComics.enumerated()), id: \.element.id) { idx, comic in
                                    comicGridCell(comic)
                                        .onAppear {
                                            if idx >= 12 { showBackToTop = true }
                                        }
                                }
                            }
                            .padding(.horizontal, 4)
                            .padding(.top, 4)
                        }
                    }
                    .overlay(alignment: .bottomTrailing) {
                        if showBackToTop && selectedIds.isEmpty {
                            BackToTopButton {
                                withAnimation {
                                    proxy.scrollTo("comic-top", anchor: .top)
                                    showBackToTop = false
                                }
                            }
                            .padding(.trailing, 16)
                            .padding(.bottom, MiyomiTheme.floatingTabBarClearance + 12)
                        }
                    }
                    .padding(.bottom, selectedIds.isEmpty ? MiyomiTheme.floatingTabBarClearance : 76)
                }
                .screenTabSwipe(selection: $selectedCategoryIndex, values: Array(categories.indices), enabled: settings.showTabs && selectedIds.isEmpty)
                .refreshable {
                    await store.refreshLibrary(kind: .comic)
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
                        HStack(spacing: 16) {
                            Button {
                                selectedIds = Set(visibleComics.map(\.id))
                            } label: { Image(systemName: "checkmark.square") }
                            Button {
                                selectedIds = Set(visibleComics.map(\.id)).subtracting(selectedIds)
                            } label: { Image(systemName: "arrow.left.arrow.right") }
                        }
                    }
                } else {
                    ToolbarItem(placement: .topBarLeading) {
                        HStack(spacing: 8) {
                            Text("Comics")
                                .font(.title2.weight(.semibold))
                                .foregroundStyle(palette.onSurface)
                            if settings.showCount || !store.comicLibrary.isEmpty {
                                Text("\(visibleComics.count)")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(palette.onSurface)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2.5)
                                    .background(Capsule().fill(palette.onSurface.opacity(0.10)))
                            }
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        HStack(spacing: 14) {
                            Button {
                                withAnimation { isSearching.toggle() }
                            } label: {
                                Image(systemName: "magnifyingglass")
                            }
                            Button {
                                showFilterSheet = true
                            } label: {
                                Image(systemName: "line.3.horizontal.decrease")
                                    .foregroundStyle(settings.hasActiveFilters ? palette.primary : palette.onSurface)
                            }
                            Menu {
                                Button("Update library") {
                                    Task { await store.refreshLibrary(kind: .comic) }
                                }
                                Button("Import CBZ archive") {
                                    showCBZImporter = true
                                }
                                Button("Open random entry") {
                                    randomTarget = visibleComics.randomElement()
                                }
                            } label: {
                                Image(systemName: "ellipsis")
                            }
                        }
                    }
                }
            }
            .overlay(alignment: .bottom) {
                if !selectedIds.isEmpty {
                    M3BottomActionMenu(items: [
                        M3BottomActionItem(title: "Categories", systemImage: "folder") {
                            showBulkCategorySheet = true
                        },
                        M3BottomActionItem(title: "Read", systemImage: "checkmark.circle") {
                            store.bulkMarkAllUnits(mediaIds: selectedIds, kind: .comic, completed: true)
                            selectedIds.removeAll()
                        },
                        M3BottomActionItem(title: "Unread", systemImage: "circle") {
                            store.bulkMarkAllUnits(mediaIds: selectedIds, kind: .comic, completed: false)
                            selectedIds.removeAll()
                        },
                        M3BottomActionItem(title: "Remove", systemImage: "trash", destructive: true) {
                            showDeleteConfirm = true
                        }
                    ])
                }
            }
            .onChange(of: selectedIds.isEmpty) { _, isEmpty in
                store.isBottomBarHidden = !isEmpty
            }
            .onDisappear {
                store.isBottomBarHidden = false
            }
            .sheet(isPresented: $showFilterSheet) {
                LibrarySettingsSheet(kind: .comic, settings: $prefs.comicLibrarySettings)
            }
            .fileImporter(
                isPresented: $showCBZImporter,
                allowedContentTypes: [
                    UTType(filenameExtension: "cbz") ?? .zip,
                    .zip
                ],
                allowsMultipleSelection: false
            ) { result in
                importError = nil
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    do {
                        _ = try store.importLocalCBZ(from: url)
                    } catch {
                        importError = error.localizedDescription
                    }
                case .failure(let error):
                    importError = error.localizedDescription
                }
            }
            .sheet(isPresented: $showBulkCategorySheet) {
                CategoryPickerSheet(
                    title: "Set categories",
                    categories: store.comicCategories,
                    initialSelection: [],
                    onConfirm: { cats in
                        store.bulkMoveCategories(mediaIds: selectedIds, categoryIds: Array(cats))
                        selectedIds.removeAll()
                    }
                )
            }
            .navigationDestination(item: $randomTarget) { item in
                ComicDetailsView(initialMedia: item)
            }
            .confirmationDialog(
                "Remove \(selectedIds.count) comics from library?",
                isPresented: $showDeleteConfirm,
                titleVisibility: .visible
            ) {
                Button("Remove", role: .destructive) {
                    store.bulkRemoveFromLibrary(mediaIds: selectedIds, kind: .comic, deleteDownloads: true)
                    selectedIds.removeAll()
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    private func comicGridCell(_ comic: MediaItem) -> some View {
        let summary = store.comicUnitSummaries[comic.id] ?? MediaUnitSummary()
        let isSelected = selectedIds.contains(comic.id)
        let lang = settings.languageBadge
            ? (comic.sourceId == "local.cbz" ? "LOCAL" : store.extensionByPkg(comic.sourceId)?.language)
            : nil

        let onContinue: (() -> Void)? = settings.showContinue && selectedIds.isEmpty ? {
            openContinueReading(comic)
        } : nil

        let content = M3LibraryGridItem(
            title: comic.title,
            customCoverPath: comic.customCoverPath,
            remoteURL: comic.coverURL,
            displayMode: settings.displayMode,
            downloadsCount: settings.downloadBadge ? summary.downloaded : 0,
            unfinishedCount: settings.unfinishedBadge ? summary.unfinished : 0,
            languageCode: lang,
            isSelected: isSelected,
            onContinue: onContinue
        )

        return Group {
            if !selectedIds.isEmpty {
                Button { toggle(comic.id) } label: { content }
                    .buttonStyle(.plain)
            } else {
                NavigationLink {
                    ComicDetailsView(initialMedia: comic)
                } label: {
                    content
                }
                .buttonStyle(.plain)
                .simultaneousGesture(LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    toggle(comic.id)
                })
            }
        }
    }

    private func comicListRow(_ comic: MediaItem) -> some View {
        let summary = store.comicUnitSummaries[comic.id] ?? MediaUnitSummary()
        let isSelected = selectedIds.contains(comic.id)
        let lang = settings.languageBadge
            ? (comic.sourceId == "local.cbz" ? "LOCAL" : store.extensionByPkg(comic.sourceId)?.language)
            : nil
        let onContinue: (() -> Void)? = settings.showContinue && selectedIds.isEmpty ? {
            openContinueReading(comic)
        } : nil

        let row = M3MediaListRow(
            title: comic.title,
            customCoverPath: comic.customCoverPath,
            remoteURL: comic.coverURL,
            downloadsCount: settings.downloadBadge ? summary.downloaded : 0,
            unfinishedCount: settings.unfinishedBadge ? summary.unfinished : 0,
            languageCode: lang,
            isSelected: isSelected,
            onContinue: onContinue
        )

        return Group {
            if !selectedIds.isEmpty {
                Button { toggle(comic.id) } label: { row }
                    .buttonStyle(.plain)
            } else {
                NavigationLink {
                    ComicDetailsView(initialMedia: comic)
                } label: {
                    row
                }
                .buttonStyle(.plain)
                .simultaneousGesture(LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    toggle(comic.id)
                })
            }
        }
    }

    private func openContinueReading(_ comic: MediaItem) {
        let chapters = EpisodeRecognition.sortChapters(
            (try? store.database.fetchChapters(mediaId: comic.id)) ?? [],
            ascending: true
        )
        guard let next = chapters.first(where: { !$0.read }) ?? chapters.first else { return }
        store.startComicReader(media: comic, chapter: next, chapters: chapters)
    }

    private func toggle(_ id: Int64) {
        if selectedIds.contains(id) {
            selectedIds.remove(id)
        } else {
            selectedIds.insert(id)
        }
    }
}
