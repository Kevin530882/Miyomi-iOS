import SwiftUI
import UIKit

struct ComicDetailsView: View {
    let initialMedia: MediaItem

    @Environment(AppStore.self) private var store
    @Environment(\.miyomiPalette) private var palette

    @State private var media: MediaItem
    @State private var chapters: [ChapterItem] = []
    @State private var expandSummary = false
    @State private var isLoading = false
    @State private var errorMessage: String?

    @State private var selectedChapterIds: Set<Int64> = []
    @State private var showCoverViewer = false
    @State private var showCategorySheet = false
    @State private var showTrackerSheet = false
    @State private var showFilterSheet = false
    @State private var showNotes = false
    @State private var showWebView = false
    @State private var showRemoveConfirm = false
    @State private var showBackToTop = false
    @State private var navigateToSearchQuery: String?

    init(initialMedia: MediaItem) {
        self.initialMedia = initialMedia
        _media = State(initialValue: initialMedia)
    }

    private var filterSettings: MediaUnitFilterSettings {
        store.preferences.unitFilter(for: media.id, defaultDescending: true)
    }

    private var visibleChapters: [ChapterItem] {
        let filtered = chapters.filter { ch in
            let isDl = ch.localArchivePath != nil ||
                store.downloads.record(for: ch.id, kind: .comic)?.state == .completed
            return filterSettings.downloaded.matches(isDl) &&
                filterSettings.unfinished.matches(!ch.read) &&
                filterSettings.bookmarked.matches(ch.bookmarked)
        }
        switch filterSettings.sortMode {
        case .bySource:
            return EpisodeRecognition.sortChapters(filtered, ascending: !filterSettings.descending)
        case .byNumber:
            let base = filtered.sorted { ($0.chapterNumber ?? 0) < ($1.chapterNumber ?? 0) }
            return filterSettings.descending ? Array(base.reversed()) : base
        case .byUploadDate:
            let base = filtered.sorted { ($0.uploadDate ?? $0.dateFetched) < ($1.uploadDate ?? $1.dateFetched) }
            return filterSettings.descending ? Array(base.reversed()) : base
        case .alphabetically:
            let base = filtered.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            return filterSettings.descending ? Array(base.reversed()) : base
        }
    }

    private var resumeChapter: ChapterItem? {
        let asc = EpisodeRecognition.sortChapters(chapters, ascending: true)
        return asc.first(where: { !$0.read }) ?? asc.first
    }

    private var readCount: Int {
        chapters.filter(\.read).count
    }

    private var linkedTrackersCount: Int {
        store.trackerLinks.filter { $0.mediaId == media.id }.count
    }

    private var sourceEntry: ExtensionEntry? {
        store.extensionByPkg(media.sourceId)
    }

    var body: some View {
        ScrollViewReader { proxy in
            List {
                Section {
                    headerBackdropSection
                        .id("top")
                        .listRowInsets(EdgeInsets())
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)

                    actionRow
                        .listRowInsets(EdgeInsets())
                        .listRowSeparator(.hidden)
                        .listRowBackground(palette.background)

                    descriptionAndTagsSection
                        .listRowInsets(EdgeInsets())
                        .listRowSeparator(.hidden)
                        .listRowBackground(palette.background)

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(palette.error)
                            .padding(.horizontal, 16)
                            .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                            .listRowSeparator(.hidden)
                            .listRowBackground(palette.background)
                    }
                }

                Section {
                    HStack {
                        Text("\(chapters.count) \(chapters.count == 1 ? "chapter" : "chapters")")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.onSurface)
                        Spacer()
                        Button {
                            showFilterSheet = true
                        } label: {
                            Image(systemName: "line.3.horizontal.decrease")
                                .foregroundStyle(filterSettings.hasActiveFilters ? palette.primary : palette.onSurfaceVariant)
                        }
                        .buttonStyle(.borderless)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
                    .listRowBackground(palette.background)

                    if isLoading && chapters.isEmpty {
                        HStack {
                            Spacer()
                            ProgressView("Fetching chapters...")
                                .tint(palette.primary)
                            Spacer()
                        }
                        .padding(.vertical, 28)
                        .listRowSeparator(.hidden)
                        .listRowBackground(palette.background)
                    } else if visibleChapters.isEmpty {
                        ContentUnavailableView("No chapters", systemImage: "book")
                            .listRowSeparator(.hidden)
                            .listRowBackground(palette.background)
                    } else {
                        ForEach(Array(visibleChapters.enumerated()), id: \.element.id) { idx, chapter in
                            chapterRow(chapter)
                                .listRowInsets(EdgeInsets())
                                .listRowBackground(selectedChapterIds.contains(chapter.id) ? palette.secondaryContainer.opacity(0.45) : palette.background)
                                .listRowSeparatorTint(palette.outlineVariant.opacity(0.25))
                                .onAppear {
                                    if idx >= 8 { showBackToTop = true }
                                }
                        }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(palette.background.ignoresSafeArea())
            .safeAreaInset(edge: .bottom) {
                if !selectedChapterIds.isEmpty {
                    M3BottomActionMenu(items: [
                        M3BottomActionItem(title: "Bookmark", systemImage: "bookmark") {
                            for id in selectedChapterIds {
                                try? store.database.setChapterBookmarked(id: id, bookmarked: true)
                            }
                            selectedChapterIds.removeAll()
                            loadLocal()
                        },
                        M3BottomActionItem(title: "Read", systemImage: "checkmark.circle") {
                            for id in selectedChapterIds {
                                try? store.database.setChapterRead(id: id, read: true)
                            }
                            selectedChapterIds.removeAll()
                            loadLocal()
                        },
                        M3BottomActionItem(title: "Unread", systemImage: "circle") {
                            for id in selectedChapterIds {
                                try? store.database.setChapterRead(id: id, read: false)
                            }
                            selectedChapterIds.removeAll()
                            loadLocal()
                        }
                    ])
                } else {
                    Color.clear.frame(height: 84)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if selectedChapterIds.isEmpty {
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
                                store.startComicReader(
                                    media: media,
                                    chapter: target,
                                    chapters: EpisodeRecognition.sortChapters(chapters, ascending: true)
                                )
                            } label: {
                                Label(
                                    chapters.contains(where: { $0.read || $0.lastPageRead > 0 }) ? "Resume" : "Start",
                                    systemImage: "play.fill"
                                )
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(palette.onPrimaryContainer)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 13)
                                .background(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .fill(palette.primaryContainer)
                                        .shadow(color: .black.opacity(0.32), radius: 8, y: 3)
                                )
                            }
                        }
                    }
                    .padding(.trailing, 16)
                    .padding(.bottom, 18)
                }
            }
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await refreshComic() }
        .toolbar {
            if !selectedChapterIds.isEmpty {
                ToolbarItem(placement: .topBarLeading) {
                    HStack(spacing: 12) {
                        Button { selectedChapterIds.removeAll() } label: { Image(systemName: "xmark") }
                        Text("\(selectedChapterIds.count)").font(.headline)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 14) {
                        Button {
                            selectedChapterIds = Set(visibleChapters.map(\.id))
                        } label: { Image(systemName: "checkmark.square") }
                        Button {
                            selectedChapterIds = Set(visibleChapters.map(\.id)).subtracting(selectedChapterIds)
                        } label: { Image(systemName: "arrow.left.arrow.right") }
                    }
                }
            } else {
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 14) {
                        Button {
                            showFilterSheet = true
                        } label: {
                            Image(systemName: "line.3.horizontal.decrease")
                                .foregroundStyle(filterSettings.hasActiveFilters ? palette.primary : palette.onSurface)
                        }
                        Menu {
                            Button {
                                Task { await refreshComic() }
                            } label: {
                                Label("Refresh", systemImage: "arrow.clockwise")
                            }
                            Button {
                                showCategorySheet = true
                            } label: {
                                Label("Edit categories", systemImage: "folder")
                            }
                            Button {
                                navigateToSearchQuery = media.title
                            } label: {
                                Label("Migrate", systemImage: "arrow.left.arrow.right")
                            }
                            if let url = URL(string: media.url), url.scheme?.hasPrefix("http") == true {
                                ShareLink(item: url) {
                                    Label("Share", systemImage: "square.and.arrow.up")
                                }
                            }
                            Button {
                                showNotes = true
                            } label: {
                                Label("Edit notes", systemImage: "note.text")
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                        }
                    }
                }
            }
        }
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
        .sheet(isPresented: $showFilterSheet) {
            UnitFilterSheet(
                kind: .comic,
                settings: Binding(
                    get: { store.preferences.unitFilter(for: media.id, defaultDescending: true) },
                    set: { store.preferences.setUnitFilter($0, for: media.id) }
                )
            )
        }
        .sheet(isPresented: $showWebView) {
            if let url = URL(string: media.url) {
                WebViewSheet(url: url, title: media.title)
            }
        }
        .navigationDestination(isPresented: $showNotes) {
            MediaNotesView(media: media)
        }
        .navigationDestination(item: $navigateToSearchQuery) { query in
            GlobalSearchView(kind: .comic, initialQuery: query)
        }
        .confirmationDialog("Remove from library?", isPresented: $showRemoveConfirm, titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                store.setInLibrary(media: media, inLibrary: false)
                loadLocal()
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var headerBackdropSection: some View {
        ZStack(alignment: .bottomLeading) {
            CoverImageView(
                customCoverPath: media.customCoverPath,
                remoteURL: media.coverURL,
                placeholderIcon: "book.closed"
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .blur(radius: 6)
            .opacity(0.22)
            .overlay(
                LinearGradient(
                    colors: [.clear, palette.background],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .clipped()

            HStack(alignment: .center, spacing: 16) {
                Button { showCoverViewer = true } label: {
                    CoverImageView(
                        customCoverPath: media.customCoverPath,
                        remoteURL: media.coverURL,
                        placeholderIcon: "book.closed"
                    )
                    .frame(width: 100, height: 150)
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 5) {
                    Text(media.title)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(palette.onSurface)
                        .lineLimit(4)
                        .onTapGesture { navigateToSearchQuery = media.title }
                        .onLongPressGesture { UIPasteboard.general.string = media.title }

                    HStack(spacing: 4) {
                        Image(systemName: "person")
                            .font(.caption)
                        Text(media.author.isEmpty ? "Unknown author" : media.author)
                            .font(.subheadline)
                            .lineLimit(1)
                    }
                    .foregroundStyle(palette.onSurface.opacity(0.75))

                    if !media.artist.isEmpty && media.artist != media.author {
                        HStack(spacing: 4) {
                            Image(systemName: "paintbrush.fill")
                                .font(.caption)
                            Text(media.artist)
                                .font(.subheadline)
                                .lineLimit(1)
                        }
                        .foregroundStyle(palette.onSurface.opacity(0.75))
                    }

                    HStack(spacing: 4) {
                        Image(systemName: statusIcon(media.status))
                            .font(.caption)
                        Text(media.status.displayName)
                        Text("•")
                        if media.sourceId != "local.cbz" && sourceEntry == nil {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption2)
                                .foregroundStyle(palette.error)
                        }
                        Text(media.sourceId == "local.cbz" ? "Local" : (sourceEntry?.name ?? media.sourceId))
                            .lineLimit(1)
                    }
                    .font(.caption)
                    .foregroundStyle(palette.onSurface.opacity(0.75))
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.top, 18)
            .padding(.bottom, 12)
        }
        .background(palette.background)
    }

    private func statusIcon(_ status: MediaStatus) -> String {
        switch status {
        case .ongoing: return "clock"
        case .completed: return "checkmark.circle"
        case .licensed: return "dollarsign.circle"
        case .hiatus: return "pause.circle"
        case .cancelled: return "xmark.circle"
        case .unknown: return "questionmark.circle"
        }
    }

    private var actionRow: some View {
        HStack(spacing: 0) {
            actionButton(
                title: media.inLibrary ? "In library" : "Add to library",
                systemImage: media.inLibrary ? "heart.fill" : "heart",
                active: media.inLibrary
            ) {
                if media.inLibrary { showRemoveConfirm = true } else { showCategorySheet = true }
            }
            .simultaneousGesture(LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                showCategorySheet = true
            })

            actionButton(
                title: linkedTrackersCount > 0 ? "\(linkedTrackersCount) tracker\(linkedTrackersCount == 1 ? "" : "s")" : "Tracking",
                systemImage: linkedTrackersCount > 0 ? "checkmark" : "arrow.triangle.2.circlepath",
                active: linkedTrackersCount > 0
            ) {
                showTrackerSheet = true
            }

            if let url = URL(string: media.url), url.scheme?.hasPrefix("http") == true {
                actionButton(
                    title: "WebView",
                    systemImage: "globe",
                    active: false
                ) {
                    showWebView = true
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func actionButton(
        title: String,
        systemImage: String,
        active: Bool,
        action: @escaping () -> Void
    ) -> some View {
        let color = active ? palette.primary : palette.onSurface.opacity(0.42)
        return Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: systemImage)
                    .font(.system(size: 19))
                Text(title)
                    .font(.system(size: 12))
                    .lineLimit(1)
            }
            .foregroundStyle(color)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var descriptionAndTagsSection: some View {
        let note = store.preferences.note(for: media.id)
        return VStack(alignment: .leading, spacing: 10) {
            if !note.isEmpty {
                Button { showNotes = true } label: {
                    HStack {
                        Image(systemName: "note.text")
                        Text(note)
                            .lineLimit(expandSummary ? nil : 2)
                        Spacer()
                    }
                    .font(.subheadline)
                    .foregroundStyle(palette.onSurface)
                    .padding(12)
                    .background(palette.surfaceContainerHigh, in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 16)
            }

            VStack(alignment: .center, spacing: 4) {
                Text(media.summary.isEmpty ? "No description" : media.summary)
                    .font(.subheadline)
                    .foregroundStyle(palette.onSurface.opacity(0.75))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .lineLimit(expandSummary ? nil : 3)
                Image(systemName: expandSummary ? "chevron.up" : "chevron.down")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(palette.onSurfaceVariant)
            }
            .padding(.horizontal, 16)
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                    expandSummary.toggle()
                }
            }

            if !media.genres.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(media.genres, id: \.self) { genre in
                            Menu {
                                Button("Search") { navigateToSearchQuery = genre }
                                Button("Copy") { UIPasteboard.general.string = genre }
                            } label: {
                                Text(genre)
                                    .font(.caption)
                                    .foregroundStyle(palette.onSurfaceVariant)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8)
                                            .strokeBorder(palette.outlineVariant, lineWidth: 1)
                                    )
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
        }
        .padding(.bottom, 6)
    }

    private func chapterRow(_ chapter: ChapterItem) -> some View {
        let titleText: String = {
            if filterSettings.displayNumberOnly, let num = chapter.chapterNumber {
                return "Chapter \(num.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(num))" : "\(num)")"
            }
            return chapter.name
        }()

        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    if !chapter.read {
                        Circle()
                            .fill(palette.primary)
                            .frame(width: 7, height: 7)
                    }
                    if chapter.bookmarked {
                        Image(systemName: "bookmark.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(palette.primary)
                    }
                    Text(titleText)
                        .font(.subheadline)
                        .foregroundStyle(chapter.read ? palette.onSurface.opacity(0.38) : palette.onSurface)
                        .lineLimit(1)
                }

                HStack(spacing: 4) {
                    if let upload = chapter.uploadDate {
                        Text(upload, style: .relative)
                    }
                    if chapter.pageCount > 0 && !chapter.read && chapter.lastPageRead > 0 {
                        if chapter.uploadDate != nil { Text("•") }
                        Text("Page \(chapter.lastPageRead + 1)")
                    }
                    if !chapter.scanlator.isEmpty {
                        if chapter.uploadDate != nil || (chapter.lastPageRead > 0 && !chapter.read) {
                            Text("•")
                        }
                        Text(chapter.scanlator)
                            .lineLimit(1)
                    }
                }
                .font(.caption)
                .foregroundStyle(chapter.read ? palette.onSurface.opacity(0.32) : palette.onSurfaceVariant)
            }

            Spacer(minLength: 4)

            if chapter.localArchivePath != nil {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(palette.onSurface)
                    .frame(width: 34, height: 34)
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .onTapGesture {
            if !selectedChapterIds.isEmpty {
                toggleChapterSelection(chapter.id)
            } else {
                store.startComicReader(
                    media: media,
                    chapter: chapter,
                    chapters: EpisodeRecognition.sortChapters(chapters, ascending: true)
                )
            }
        }
        .onLongPressGesture(minimumDuration: 0.45) {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            toggleChapterSelection(chapter.id)
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button {
                try? store.database.setChapterRead(id: chapter.id, read: !chapter.read)
                loadLocal()
            } label: {
                Label(chapter.read ? "Unread" : "Read", systemImage: chapter.read ? "circle" : "checkmark")
            }
            .tint(palette.primaryContainer)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button {
                try? store.database.setChapterBookmarked(id: chapter.id, bookmarked: !chapter.bookmarked)
                loadLocal()
            } label: {
                Label("Bookmark", systemImage: chapter.bookmarked ? "bookmark.slash" : "bookmark")
            }
            .tint(palette.primaryContainer)
        }
    }

    private func toggleChapterSelection(_ id: Int64) {
        if selectedChapterIds.contains(id) {
            selectedChapterIds.remove(id)
        } else {
            selectedChapterIds.insert(id)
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
            store.recomputeUnitSummaries()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
