import SwiftUI
import UniformTypeIdentifiers

struct ComicsLibraryView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedCategoryId: Int64?
    @State private var searchText = ""
    @State private var showCBZImporter = false
    @State private var importError: String?

    @State private var isSelecting = false
    @State private var selectedIds: Set<Int64> = []
    @State private var showBulkCategorySheet = false
    @State private var showDeleteConfirm = false

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)

    private var filteredComics: [MediaItem] {
        let base: [MediaItem]
        if let catId = selectedCategoryId {
            base = store.comicLibrary.filter { $0.categoryIds.contains(catId) }
        } else {
            base = store.comicLibrary
        }
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return base }
        return base.filter { $0.title.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if store.comicCategories.count > 1 {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                categoryChip(title: "All", isSelected: selectedCategoryId == nil) {
                                    selectedCategoryId = nil
                                }
                                ForEach(store.comicCategories) { cat in
                                    categoryChip(title: cat.name, isSelected: selectedCategoryId == cat.id) {
                                        selectedCategoryId = cat.id
                                    }
                                }
                            }
                            .padding(.horizontal)
                        }
                    }

                    if let importError {
                        Text(importError)
                            .font(.caption)
                            .foregroundStyle(.red)
                            .padding(.horizontal)
                    }

                    if filteredComics.isEmpty {
                        ContentUnavailableView(
                            "Your Comics Library is Empty",
                            systemImage: "books.vertical",
                            description: Text("Import a local CBZ archive or add a comic extension repository in Browse → Extensions.")
                        )
                        .padding(.top, 48)
                    } else {
                        LazyVGrid(columns: columns, spacing: 10) {
                            ForEach(filteredComics) { comic in
                                if isSelecting {
                                    Button {
                                        toggleSelection(comic.id)
                                    } label: {
                                        MediaPosterCard(
                                            title: comic.title,
                                            customCoverPath: comic.customCoverPath,
                                            remoteURL: comic.coverURL,
                                            isSelected: selectedIds.contains(comic.id),
                                            showSelectionOverlay: true
                                        )
                                    }
                                    .buttonStyle(.plain)
                                } else {
                                    NavigationLink {
                                        ComicDetailsView(initialMedia: comic)
                                    } label: {
                                        MediaPosterCard(
                                            title: comic.title,
                                            customCoverPath: comic.customCoverPath,
                                            remoteURL: comic.coverURL
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .simultaneousGesture(
                                        LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                                            isSelecting = true
                                            selectedIds.insert(comic.id)
                                        }
                                    )
                                }
                            }
                        }
                        .padding(.horizontal)
                    }
                }
                .padding(.top, 6)
                .padding(.bottom, MiyomiTheme.floatingTabBarClearance + (isSelecting ? 64 : 0))
            }
            .navigationTitle(isSelecting ? "\(selectedIds.count) Selected" : "Comics")
            .searchable(text: $searchText, prompt: "Filter comic library")
            .refreshable {
                await store.refreshLibrary(kind: .comic)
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
                                selectedIds = Set(filteredComics.map(\.id))
                            }
                            Button("Invert Selection") {
                                selectedIds = Set(filteredComics.map(\.id)).subtracting(selectedIds)
                            }
                        }
                    }
                } else {
                    ToolbarItem(placement: .topBarTrailing) {
                        HStack(spacing: 12) {
                            Button {
                                showCBZImporter = true
                            } label: {
                                Image(systemName: "plus.rectangle.on.folder")
                            }
                            .accessibilityLabel("Import CBZ")

                            NavigationLink {
                                GlobalSearchView(kind: .comic)
                            } label: {
                                Image(systemName: "magnifyingglass")
                            }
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
                    title: "Move Categories",
                    categories: store.comicCategories,
                    initialSelection: [],
                    onConfirm: { cats in
                        store.bulkMoveCategories(mediaIds: selectedIds, categoryIds: Array(cats))
                        isSelecting = false
                        selectedIds.removeAll()
                    }
                )
            }
            .confirmationDialog(
                "Remove \(selectedIds.count) comic(s) from library?",
                isPresented: $showDeleteConfirm,
                titleVisibility: .visible
            ) {
                Button("Remove", role: .destructive) {
                    store.bulkRemoveFromLibrary(mediaIds: selectedIds, kind: .comic, deleteDownloads: true)
                    isSelecting = false
                    selectedIds.removeAll()
                }
                Button("Cancel", role: .cancel) {}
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
                store.bulkMarkAllUnits(mediaIds: selectedIds, kind: .comic, completed: true)
                isSelecting = false
                selectedIds.removeAll()
            } label: {
                VStack(spacing: 2) {
                    Image(systemName: "checkmark.circle")
                    Text("Read").font(.caption2)
                }
            }
            Button {
                store.bulkMarkAllUnits(mediaIds: selectedIds, kind: .comic, completed: false)
                isSelecting = false
                selectedIds.removeAll()
            } label: {
                VStack(spacing: 2) {
                    Image(systemName: "circle")
                    Text("Unread").font(.caption2)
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
}
