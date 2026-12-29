import SwiftUI
import UIKit

struct VideoDetailsView: View {
    let initialMedia: MediaItem

    @Environment(AppStore.self) private var store
    @Environment(\.miyomiPalette) private var palette

    @State private var media: MediaItem
    @State private var episodes: [EpisodeItem] = []
    @State private var seasons: [MediaItem] = []
    @State private var expandSummary = false
    @State private var isLoading = false
    @State private var errorMessage: String?

    @State private var selectedEpisodeIds: Set<Int64> = []
    @State private var showCoverViewer = false
    @State private var showCategorySheet = false
    @State private var showRemoveConfirm = false
    @State private var showTrackerSheet = false
    @State private var showFilterSheet = false
    @State private var showNotes = false
    @State private var showStreamPicker = false
    @State private var pendingEpisode: EpisodeItem?
    @State private var availableStreams: [VideoStream] = []
    @State private var pendingDownloadMode = false
    @State private var showWebView = false
    @State private var showBackToTop = false
    @State private var navigateToSearchQuery: String?

    init(initialMedia: MediaItem) {
        self.initialMedia = initialMedia
        _media = State(initialValue: initialMedia)
    }

    private var filterSettings: MediaUnitFilterSettings {
        store.preferences.unitFilter(for: media.id, defaultDescending: false)
    }

    private var visibleEpisodes: [EpisodeItem] {
        let filtered = episodes.filter { ep in
            let isDl = (ep.localFilePath != nil && !(ep.localFilePath?.isEmpty ?? true)) ||
                store.downloads.record(for: ep.id, kind: .video)?.state == .completed
            return filterSettings.downloaded.matches(isDl) &&
                filterSettings.unfinished.matches(!ep.watched) &&
                filterSettings.bookmarked.matches(ep.bookmarked)
        }
        let sorted: [EpisodeItem]
        switch filterSettings.sortMode {
        case .bySource:
            sorted = EpisodeRecognition.sortEpisodes(filtered, ascending: !filterSettings.descending)
        case .byNumber:
            let base = filtered.sorted { ($0.episodeNumber ?? 0) < ($1.episodeNumber ?? 0) }
            sorted = filterSettings.descending ? Array(base.reversed()) : base
        case .byUploadDate:
            let base = filtered.sorted { ($0.uploadDate ?? $0.dateFetched) < ($1.uploadDate ?? $1.dateFetched) }
            sorted = filterSettings.descending ? Array(base.reversed()) : base
        case .alphabetically:
            let base = filtered.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            sorted = filterSettings.descending ? Array(base.reversed()) : base
        }
        return sorted
    }

    private var resumeEpisode: EpisodeItem? {
        let asc = EpisodeRecognition.sortEpisodes(episodes, ascending: true)
        return asc.first(where: { !$0.watched }) ?? asc.first
    }

    private var linkedTrackersCount: Int {
        store.trackerLinks.filter { $0.mediaId == media.id }.count
    }

    private var watchedCount: Int {
        episodes.filter(\.watched).count
    }

    private var sourceEntry: ExtensionEntry? {
        store.extensionByPkg(media.sourceId)
    }

    var body: some View {
        ScrollViewReader { proxy in
            List {
                // Header + Backdrop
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

                // Seasons if present
                if !seasons.isEmpty {
                    Section {
                        Text("Seasons")
                            .font(.headline)
                            .foregroundStyle(palette.onSurface)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                            .listRowInsets(EdgeInsets())
                            .listRowSeparator(.hidden)
                            .listRowBackground(palette.background)

                        let allTitles = seasons.map(\.title)
                        ForEach(seasons) { season in
                            let label = EpisodeRecognition.seasonDisplayName(
                                seasonTitle: season.title,
                                seriesTitle: media.title,
                                order: season.seasonOrder,
                                allTitles: allTitles
                            )
                            NavigationLink {
                                VideoDetailsView(initialMedia: season)
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "rectangle.stack")
                                        .foregroundStyle(palette.primary)
                                    Text(label)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(palette.onSurface)
                                }
                                .padding(.vertical, 4)
                            }
                            .listRowBackground(palette.surfaceContainerLow)
                        }
                    }
                }

                // Episodes
                Section {
                    HStack {
                        Text("\(episodes.count) \(episodes.count == 1 ? "episode" : "episodes")")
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

                    if isLoading && episodes.isEmpty {
                        HStack {
                            Spacer()
                            ProgressView("Fetching episodes...")
                                .tint(palette.primary)
                            Spacer()
                        }
                        .padding(.vertical, 28)
                        .listRowSeparator(.hidden)
                        .listRowBackground(palette.background)
                    } else if visibleEpisodes.isEmpty {
                        ContentUnavailableView(
                            "No episodes",
                            systemImage: "film.stack",
                            description: Text("Pull to refresh to fetch episodes from this source.")
                        )
                        .listRowSeparator(.hidden)
                        .listRowBackground(palette.background)
                    } else {
                        ForEach(Array(visibleEpisodes.enumerated()), id: \.element.id) { idx, episode in
                            episodeRow(episode)
                                .listRowInsets(EdgeInsets())
                                .listRowBackground(selectedEpisodeIds.contains(episode.id) ? palette.secondaryContainer.opacity(0.45) : palette.background)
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
                if !selectedEpisodeIds.isEmpty {
                    M3BottomActionMenu(items: [
                        M3BottomActionItem(title: "Bookmark", systemImage: "bookmark") {
                            for id in selectedEpisodeIds {
                                try? store.database.setEpisodeBookmarked(id: id, bookmarked: true)
                            }
                            selectedEpisodeIds.removeAll()
                            loadLocal()
                        },
                        M3BottomActionItem(title: "Watched", systemImage: "checkmark.circle") {
                            for id in selectedEpisodeIds {
                                try? store.database.setEpisodeWatched(id: id, watched: true)
                            }
                            selectedEpisodeIds.removeAll()
                            loadLocal()
                        },
                        M3BottomActionItem(title: "Unwatched", systemImage: "circle") {
                            for id in selectedEpisodeIds {
                                try? store.database.setEpisodeWatched(id: id, watched: false)
                            }
                            selectedEpisodeIds.removeAll()
                            loadLocal()
                        },
                        M3BottomActionItem(title: "Download", systemImage: "arrow.down.circle") {
                            let chosen = episodes.filter { selectedEpisodeIds.contains($0.id) }
                            selectedEpisodeIds.removeAll()
                            Task {
                                for ep in chosen {
                                    await preparePlayback(for: ep, forDownload: true)
                                }
                            }
                        }
                    ])
                } else {
                    Color.clear.frame(height: 84)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if selectedEpisodeIds.isEmpty {
                    VStack(alignment: .trailing, spacing: 12) {
                        if showBackToTop {
                            BackToTopButton {
                                withAnimation {
                                    proxy.scrollTo("top", anchor: .top)
                                    showBackToTop = false
                                }
                            }
                        }
                        if let target = resumeEpisode {
                            Button {
                                Task { await preparePlayback(for: target, forDownload: false) }
                            } label: {
                                Label(
                                    episodes.contains(where: { $0.watched || $0.positionMs > 0 }) ? "Resume" : "Start",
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
        .refreshable {
            await refreshDetailsAndEpisodes()
        }
        .toolbar {
            if !selectedEpisodeIds.isEmpty {
                ToolbarItem(placement: .topBarLeading) {
                    HStack(spacing: 12) {
                        Button { selectedEpisodeIds.removeAll() } label: { Image(systemName: "xmark") }
                        Text("\(selectedEpisodeIds.count)").font(.headline)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 14) {
                        Button {
                            selectedEpisodeIds = Set(visibleEpisodes.map(\.id))
                        } label: { Image(systemName: "checkmark.square") }
                        Button {
                            selectedEpisodeIds = Set(visibleEpisodes.map(\.id)).subtracting(selectedEpisodeIds)
                        } label: { Image(systemName: "arrow.left.arrow.right") }
                    }
                }
            } else {
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 14) {
                        Menu {
                            ForEach([1, 5, 10, 25], id: \.self) { count in
                                Button("Next \(count == 1 ? "episode" : "\(count) episodes")") {
                                    let targets = EpisodeRecognition.sortEpisodes(episodes, ascending: true)
                                        .filter { !$0.watched }
                                        .prefix(count)
                                    Task { for ep in targets { await preparePlayback(for: ep, forDownload: true) } }
                                }
                            }
                            Button("Unwatched") {
                                let targets = episodes.filter { !$0.watched }
                                Task { for ep in targets { await preparePlayback(for: ep, forDownload: true) } }
                            }
                            Button("Bookmarked") {
                                let targets = episodes.filter(\.bookmarked)
                                Task { for ep in targets { await preparePlayback(for: ep, forDownload: true) } }
                            }
                        } label: {
                            Image(systemName: "arrow.down")
                        }

                        Button {
                            showFilterSheet = true
                        } label: {
                            Image(systemName: "line.3.horizontal.decrease")
                                .foregroundStyle(filterSettings.hasActiveFilters ? palette.primary : palette.onSurface)
                        }

                        Menu {
                            Button {
                                Task { await refreshDetailsAndEpisodes() }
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
            if episodes.isEmpty {
                await refreshDetailsAndEpisodes()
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
                categories: store.videoCategories,
                initialSelection: Set(media.categoryIds),
                allowRemovalWhenEmpty: !media.inLibrary,
                onConfirm: { cats in
                    store.setCategories(mediaId: media.id, categoryIds: Array(cats), removeIfEmpty: !media.inLibrary)
                    loadLocal()
                }
            )
        }
        .sheet(isPresented: $showTrackerSheet) {
            TrackerLinkSheet(media: media, currentProgress: watchedCount)
        }
        .sheet(isPresented: $showFilterSheet) {
            UnitFilterSheet(
                kind: .video,
                settings: Binding(
                    get: { store.preferences.unitFilter(for: media.id, defaultDescending: false) },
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
            GlobalSearchView(kind: .video, initialQuery: query)
        }
        .confirmationDialog("Remove from library?", isPresented: $showRemoveConfirm, titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                store.setInLibrary(media: media, inLibrary: false)
                loadLocal()
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog(
            pendingDownloadMode ? "Choose quality to download" : "Choose stream",
            isPresented: $showStreamPicker,
            titleVisibility: .visible
        ) {
            ForEach(availableStreams) { stream in
                Button("\(stream.label) (\(stream.quality))") {
                    guard let ep = pendingEpisode else { return }
                    if pendingDownloadMode {
                        store.downloads.enqueueVideoDownload(media: media, episode: ep, stream: stream)
                    } else {
                        store.startVideoPlayback(
                            media: media,
                            episode: ep,
                            queue: EpisodeRecognition.sortEpisodes(episodes, ascending: true),
                            streams: availableStreams
                        )
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    // MARK: - Blurred Backdrop Header (DetailsHeaderBackground.kt + MangaInfoHeader.kt)

    private var headerBackdropSection: some View {
        ZStack(alignment: .bottomLeading) {
            CoverImageView(
                customCoverPath: media.customCoverPath,
                remoteURL: media.coverURL,
                placeholderIcon: "film"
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
                        placeholderIcon: "film"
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

                    HStack(spacing: 4) {
                        Image(systemName: statusIcon(media.status))
                            .font(.caption)
                        Text(media.status.displayName)
                        Text("•")
                        if sourceEntry == nil {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption2)
                                .foregroundStyle(palette.error)
                        }
                        Text(sourceEntry?.name ?? media.sourceId)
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

    // MARK: - Action Row (MangaActionRow)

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

    // MARK: - Expandable Description, Notes & Genre Chips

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
                                Button("Search") {
                                    navigateToSearchQuery = genre
                                }
                                Button("Copy") {
                                    UIPasteboard.general.string = genre
                                }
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

    // MARK: - Episode Row (MangaChapterListItem.kt)

    private func episodeRow(_ episode: EpisodeItem) -> some View {
        let dl = store.downloads.record(for: episode.id, kind: .video)
        let isDl = (episode.localFilePath != nil && !(episode.localFilePath?.isEmpty ?? true)) || dl?.state == .completed
        let titleText: String = {
            if filterSettings.displayNumberOnly, let num = episode.episodeNumber {
                return "Episode \(num.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(num))" : "\(num)")"
            }
            return episode.name
        }()

        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    if !episode.watched {
                        Circle()
                            .fill(palette.primary)
                            .frame(width: 7, height: 7)
                    }
                    if episode.bookmarked {
                        Image(systemName: "bookmark.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(palette.primary)
                    }
                    Text(titleText)
                        .font(.subheadline)
                        .foregroundStyle(episode.watched ? palette.onSurface.opacity(0.38) : palette.onSurface)
                        .lineLimit(1)
                }

                HStack(spacing: 4) {
                    if let upload = episode.uploadDate {
                        Text(upload, style: .relative)
                    }
                    if episode.positionMs > 0 && episode.durationMs > 0 && !episode.watched {
                        let pct = Int(min(100, max(0, Double(episode.positionMs) * 100 / Double(episode.durationMs))))
                        if episode.uploadDate != nil { Text("•") }
                        Text("\(pct)% watched")
                    }
                    if !episode.server.isEmpty {
                        if episode.uploadDate != nil || (episode.positionMs > 0 && !episode.watched) {
                            Text("•")
                        }
                        Text(episode.server)
                            .lineLimit(1)
                    }
                }
                .font(.caption)
                .foregroundStyle(episode.watched ? palette.onSurface.opacity(0.32) : palette.onSurfaceVariant)
            }

            Spacer(minLength: 4)

            if selectedEpisodeIds.isEmpty {
                if let dl, dl.state == .downloading || dl.state == .queued {
                    ProgressView()
                        .scaleEffect(0.8)
                        .frame(width: 34, height: 34)
                } else if isDl {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(palette.onSurface)
                        .frame(width: 34, height: 34)
                } else {
                    Button {
                        Task { await preparePlayback(for: episode, forDownload: true) }
                    } label: {
                        Image(systemName: "arrow.down.circle")
                            .font(.system(size: 20))
                            .foregroundStyle(palette.onSurfaceVariant)
                            .frame(width: 34, height: 34)
                    }
                    .buttonStyle(.borderless)
                }
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .onTapGesture {
            if !selectedEpisodeIds.isEmpty {
                toggleEpisodeSelection(episode.id)
            } else {
                Task { await preparePlayback(for: episode, forDownload: false) }
            }
        }
        .onLongPressGesture(minimumDuration: 0.45) {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            toggleEpisodeSelection(episode.id)
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button {
                try? store.database.setEpisodeWatched(id: episode.id, watched: !episode.watched)
                loadLocal()
            } label: {
                Label(episode.watched ? "Unwatched" : "Watched", systemImage: episode.watched ? "circle" : "checkmark")
            }
            .tint(palette.primaryContainer)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button {
                try? store.database.setEpisodeBookmarked(id: episode.id, bookmarked: !episode.bookmarked)
                loadLocal()
            } label: {
                Label("Bookmark", systemImage: episode.bookmarked ? "bookmark.slash" : "bookmark")
            }
            .tint(palette.primaryContainer)
        }
    }

    private func toggleEpisodeSelection(_ id: Int64) {
        if selectedEpisodeIds.contains(id) {
            selectedEpisodeIds.remove(id)
        } else {
            selectedEpisodeIds.insert(id)
        }
    }

    private func loadLocal() {
        let persisted = store.upsertMedia(initialMedia)
        media = persisted
        episodes = (try? store.database.fetchEpisodes(mediaId: persisted.id)) ?? []
        seasons = (try? store.database.fetchChildSeasons(sourceId: persisted.sourceId, parentUrl: persisted.url)) ?? []
    }

    private func refreshDetailsAndEpisodes() async {
        guard let ext = store.extensionByPkg(media.sourceId), ext.installed, ext.scriptCode != nil else { return }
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
            let fetched = try await JSExtensionExecutor.fetchEpisodes(ext: ext, url: media.url, mediaId: media.id)
            try store.database.upsertEpisodes(fetched, for: media.id)
            episodes = (try? store.database.fetchEpisodes(mediaId: media.id)) ?? []
            store.recomputeUnitSummaries()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func preparePlayback(for episode: EpisodeItem, forDownload: Bool) async {
        if !forDownload, let localPath = episode.localFilePath, FileManager.default.fileExists(atPath: localPath) {
            let localStream = VideoStream(label: "Offline", url: URL(fileURLWithPath: localPath), quality: "Local", isHLS: false)
            store.startVideoPlayback(
                media: media,
                episode: episode,
                queue: EpisodeRecognition.sortEpisodes(episodes, ascending: true),
                streams: [localStream]
            )
            return
        }
        if let direct = URL(string: episode.url),
           ["mp4", "m3u8", "mov", "m4v"].contains(direct.pathExtension.lowercased()) {
            let stream = VideoStream(label: "Direct", url: direct, quality: "Auto")
            if forDownload {
                store.downloads.enqueueVideoDownload(media: media, episode: episode, stream: stream)
            } else {
                store.startVideoPlayback(
                    media: media,
                    episode: episode,
                    queue: EpisodeRecognition.sortEpisodes(episodes, ascending: true),
                    streams: [stream]
                )
            }
            return
        }
        guard let ext = store.extensionByPkg(media.sourceId), ext.installed, ext.scriptCode != nil else {
            errorMessage = "Source extension is not installed."
            return
        }
        errorMessage = nil
        do {
            let streams = try await JSExtensionExecutor.fetchVideoStreams(ext: ext, episodeUrl: episode.url)
            guard !streams.isEmpty else {
                errorMessage = "No playable streams returned by extension."
                return
            }
            if streams.count == 1 && !forDownload {
                store.startVideoPlayback(
                    media: media,
                    episode: episode,
                    queue: EpisodeRecognition.sortEpisodes(episodes, ascending: true),
                    streams: streams
                )
            } else {
                pendingEpisode = episode
                availableStreams = streams
                pendingDownloadMode = forDownload
                showStreamPicker = true
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private extension Array {
    func letIf(_ condition: Bool, _ transform: ([Element]) -> [Element]) -> [Element] {
        condition ? transform(self) : self
    }
}
