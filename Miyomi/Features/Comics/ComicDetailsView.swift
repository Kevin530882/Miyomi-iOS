import SwiftUI
import UIKit

struct ComicDetailsView: View {
    let initialMedia: MediaItem

    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var media: MediaItem
    @State private var chapters: [ChapterItem] = []
    @State private var sortAscending = false
    @State private var expandSummary = false
    @State private var isLoading = false
    @State private var errorMessage: String?

    @State private var showCoverViewer = false
    @State private var showCategorySheet = false
    @State private var showTrackerSheet = false
    @State private var showRemoveConfirm = false
    @State private var showBackToTop = false
    @State private var navigateToSearchQuery: String?

    init(initialMedia: MediaItem) {
        self.initialMedia = initialMedia
        _media = State(initialValue: initialMedia)
    }

    private var sortedChapters: [ChapterItem] {
        EpisodeRecognition.sortChapters(chapters, ascending: sortAscending)
    }

    private var resumeChapter: ChapterItem? {
        let asc = EpisodeRecognition.sortChapters(chapters, ascending: true)
        return asc.first(where: { !$0.read }) ?? asc.first
    }

    private var readCount: Int {
        chapters.filter(\.read).count
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    headerSection.id("top")
                    actionBar

                    if !media.summary.isEmpty || !media.genres.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            if !media.summary.isEmpty {
                                Text(media.summary)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(expandSummary ? nil : 3)
                                    .onTapGesture { withAnimation { expandSummary.toggle() } }
                            }
                            if !media.genres.isEmpty {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 6) {
                                        ForEach(media.genres, id: \.self) { genre in
                                            StatusTag(text: genre, tint: .secondary)
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.horizontal)
                    }

                    HStack {
                        Text("\(chapters.count) Chapters")
                            .font(.headline)
                        Spacer()
                        Button {
                            sortAscending.toggle()
                        } label: {
                            Label(sortAscending ? "Oldest" : "Newest", systemImage: "arrow.up.arrow.down")
                                .font(.caption.weight(.semibold))
                        }
                    }
                    .padding(.horizontal)

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(.red)
                            .padding(.horizontal)
                    }

                    if isLoading && chapters.isEmpty {
                        ProgressView("Fetching chapters...")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 24)
                    } else if sortedChapters.isEmpty {
                        ContentUnavailableView("No Chapters", systemImage: "book")
                    } else {
                        ForEach(sortedChapters) { chapter in
                            chapterRow(chapter)
                                .onAppear {
                                    if chapter.id == sortedChapters.dropFirst(6).first?.id {
                                        showBackToTop = true
                                    }
                                }
                        }
                    }
                }
                .padding(.bottom, 96)
            }
            .overlay(alignment: .bottomTrailing) {
                VStack(alignment: .trailing, spacing: 12) {
                    if showBackToTop {
                        BackToTopButton {
                            withAnimation {
                                proxy.scrollTo("top", anchor: .top)
                                showBackToTop = false
                            }
                        }
                    }
                    if let target = resumeChapter {
                        Button {
                            store.startComicReader(media: media, chapter: target, chapters: EpisodeRecognition.sortChapters(chapters, ascending: true))
                        } label: {
                            Label(
                                target.lastPageRead > 0 && !target.read ? "Resume" : "Read",
                                systemImage: "book.fill"
                            )
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(colorScheme == .dark ? MiyomiTheme.darkSurface : .white)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 12)
                            .background(
                                Capsule().fill(MiyomiTheme.adaptiveAccent(for: colorScheme))
                                    .shadow(color: .black.opacity(0.28), radius: 8, y: 3)
                            )
                        }
                    }
                }
                .padding(.trailing, 16)
                .padding(.bottom, 20)
            }
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await refreshComic() }
        .task {
            loadLocal()
            if chapters.isEmpty && media.sourceId != "local.cbz" {
                await refreshComic()
            }
        }
        .sheet(isPresented: $showCoverViewer) {
            CoverViewerSheet(
                title: media.title,
                customCoverPath: media.customCoverPath,
                remoteURL: media.coverURL,
                onReplaceCover: { data in
                    store.saveCustomCover(mediaId: media.id, data: data)
                    loadLocal()
                },
                onResetCover: {
                    store.resetCustomCover(mediaId: media.id)
                    loadLocal()
                }
            )
        }
        .sheet(isPresented: $showCategorySheet) {
            CategoryPickerSheet(
                categories: store.comicCategories,
                initialSelection: Set(media.categoryIds),
                allowRemovalWhenEmpty: !media.inLibrary,
                onConfirm: { cats in
                    store.setCategories(mediaId: media.id, categoryIds: Array(cats), removeIfEmpty: !media.inLibrary)
                    loadLocal()
                }
            )
        }
        .sheet(isPresented: $showTrackerSheet) {
            TrackerLinkSheet(media: media, currentProgress: readCount)
        }
        .confirmationDialog("Remove from Library?", isPresented: $showRemoveConfirm, titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                store.setInLibrary(media: media, inLibrary: false)
                loadLocal()
            }
            Button("Cancel", role: .cancel) {}
        }
        .navigationDestination(item: $navigateToSearchQuery) { query in
            GlobalSearchView(kind: .comic, initialQuery: query)
        }
    }

    private var headerSection: some View {
        HStack(alignment: .top, spacing: 14) {
            Button { showCoverViewer = true } label: {
                CoverImageView(
                    customCoverPath: media.customCoverPath,
                    remoteURL: media.coverURL,
                    placeholderIcon: "book.closed"
                )
                .frame(width: 112, height: 164)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 6) {
                Text(media.title)
                    .font(.title3.weight(.bold))
                    .lineLimit(3)
                    .minimumScaleFactor(0.75)
                    .onTapGesture { navigateToSearchQuery = media.title }
                    .onLongPressGesture { UIPasteboard.general.string = media.title }
                if !media.author.isEmpty {
                    Text(media.author).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
                if !media.artist.isEmpty && media.artist != media.author {
                    Text(media.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                HStack(spacing: 6) {
                    StatusTag(text: media.status.displayName, tint: MiyomiTheme.adaptiveAccent(for: colorScheme))
                    StatusTag(
                        text: media.sourceId == "local.cbz" ? "Local CBZ" : (store.extensionByPkg(media.sourceId)?.name ?? media.sourceId),
                        tint: .secondary
                    )
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal)
        .padding(.top, 8)
    }

    private var actionBar: some View {
        HStack {
            Button {
                if media.inLibrary { showRemoveConfirm = true } else { showCategorySheet = true }
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: media.inLibrary ? "heart.fill" : "heart").font(.title3)
                    Text(media.inLibrary ? "In Library" : "Add to Library").font(.caption2)
                }
                .foregroundStyle(media.inLibrary ? MiyomiTheme.adaptiveAccent(for: colorScheme) : .secondary)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)

            Button { showTrackerSheet = true } label: {
                VStack(spacing: 4) {
                    Image(systemName: "arrow.triangle.2.circlepath").font(.title3)
                    Text("Tracking").font(.caption2)
                }
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal)
    }

    private func chapterRow(_ chapter: ChapterItem) -> some View {
        Button {
            store.startComicReader(
                media: media,
                chapter: chapter,
                chapters: EpisodeRecognition.sortChapters(chapters, ascending: true)
            )
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        if chapter.bookmarked {
                            Image(systemName: "bookmark.fill")
                                .font(.caption2)
                                .foregroundStyle(MiyomiTheme.adaptiveAccent(for: colorScheme))
                        }
                        Text(chapter.name)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(chapter.read ? .secondary : .primary)
                            .lineLimit(2)
                    }
                    HStack(spacing: 8) {
                        if !chapter.scanlator.isEmpty { Text(chapter.scanlator) }
                        if chapter.pageCount > 0 && !chapter.read && chapter.lastPageRead > 0 {
                            Text("Page \(chapter.lastPageRead + 1) / \(chapter.pageCount)")
                        } else if chapter.read {
                            Text("Read")
                        }
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }
                Spacer()
                if chapter.localArchivePath != nil {
                    Image(systemName: "arrow.down.circle.fill")
                        .foregroundStyle(MiyomiTheme.adaptiveAccent(for: colorScheme))
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .leading) {
            Button {
                try? store.database.setChapterRead(id: chapter.id, read: !chapter.read)
                loadLocal()
            } label: {
                Label(chapter.read ? "Unread" : "Read", systemImage: chapter.read ? "circle" : "checkmark")
            }
            .tint(MiyomiTheme.accent)
        }
        .swipeActions(edge: .trailing) {
            Button {
                try? store.database.setChapterBookmarked(id: chapter.id, bookmarked: !chapter.bookmarked)
                loadLocal()
            } label: {
                Label("Bookmark", systemImage: "bookmark")
            }
            .tint(.blue)
        }
        .contextMenu {
            Button {
                try? store.database.setChapterRead(id: chapter.id, read: !chapter.read)
                loadLocal()
            } label: {
                Label(chapter.read ? "Mark Unread" : "Mark Read", systemImage: chapter.read ? "circle" : "checkmark.circle")
            }
            Button {
                try? store.database.setChapterBookmarked(id: chapter.id, bookmarked: !chapter.bookmarked)
                loadLocal()
            } label: {
                Label(chapter.bookmarked ? "Remove Bookmark" : "Bookmark", systemImage: "bookmark")
            }
        }
    }

    private func loadLocal() {
        let persisted = store.upsertMedia(initialMedia)
        media = persisted
        chapters = (try? store.database.fetchChapters(mediaId: persisted.id)) ?? []
    }

    private func refreshComic() async {
        guard media.sourceId != "local.cbz",
              let ext = store.extensionByPkg(media.sourceId),
              ext.installed, ext.scriptCode != nil else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let fresh = try await JSExtensionExecutor.fetchDetails(ext: ext, url: media.url)
            var merged = fresh
            merged.id = media.id
            merged.inLibrary = media.inLibrary
            merged.categoryIds = media.categoryIds
            media = store.upsertMedia(merged)
            let fetched = try await JSExtensionExecutor.fetchChapters(ext: ext, url: media.url, mediaId: media.id)
            try store.database.upsertChapters(fetched, for: media.id)
            chapters = (try? store.database.fetchChapters(mediaId: media.id)) ?? []
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
