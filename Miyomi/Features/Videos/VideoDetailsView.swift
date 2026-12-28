import SwiftUI
import UIKit

struct VideoDetailsView: View {
    let initialMedia: MediaItem

    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var media: MediaItem
    @State private var episodes: [EpisodeItem] = []
    @State private var seasons: [MediaItem] = []
    @State private var sortAscending = true
    @State private var expandSummary = false
    @State private var isLoading = false
    @State private var errorMessage: String?

    @State private var showCoverViewer = false
    @State private var showCategorySheet = false
    @State private var showRemoveConfirm = false
    @State private var showTrackerSheet = false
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

    private var sortedEpisodes: [EpisodeItem] {
        EpisodeRecognition.sortEpisodes(episodes, ascending: sortAscending)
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

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    headerSection
                        .id("top")

                    actionBar

                    if !media.summary.isEmpty || !media.genres.isEmpty {
                        descriptionSection
                    }

                    if !seasons.isEmpty {
                        seasonsSection
                    }

                    episodesHeader

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(.red)
                            .padding(.horizontal)
                    }

                    if isLoading && episodes.isEmpty {
                        ProgressView("Fetching episodes...")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 24)
                    } else if sortedEpisodes.isEmpty {
                        ContentUnavailableView(
                            "No Episodes",
                            systemImage: "film.stack",
                            description: Text("Pull to refresh to fetch episodes from this source.")
                        )
                    } else {
                        ForEach(sortedEpisodes) { episode in
                            episodeRow(episode)
                                .onAppear {
                                    if episode.id == sortedEpisodes.dropFirst(6).first?.id {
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
                    if let target = resumeEpisode {
                        Button {
                            Task { await preparePlayback(for: target, forDownload: false) }
                        } label: {
                            Label(
                                target.positionMs > 0 && !target.watched ? "Resume" : "Start",
                                systemImage: "play.fill"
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
        .refreshable {
            await refreshDetailsAndEpisodes()
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        Task { await refreshDetailsAndEpisodes() }
                    } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                    if let url = URL(string: media.url), url.scheme?.hasPrefix("http") == true {
                        Button {
                            showWebView = true
                        } label: {
                            Label("Open in WebView", systemImage: "safari")
                        }
                    }
                    Button {
                        showCategorySheet = true
                    } label: {
                        Label("Edit Categories", systemImage: "folder")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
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
        .sheet(isPresented: $showWebView) {
            if let url = URL(string: media.url) {
                WebViewSheet(url: url, title: media.title)
            }
        }
        .confirmationDialog("Remove from Library?", isPresented: $showRemoveConfirm, titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                store.setInLibrary(media: media, inLibrary: false)
                loadLocal()
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog(
            pendingDownloadMode ? "Choose Quality to Download" : "Choose Stream",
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
                            queue: sortedEpisodes,
                            streams: availableStreams
                        )
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        .navigationDestination(item: $navigateToSearchQuery) { query in
            GlobalSearchView(kind: .video, initialQuery: query)
        }
    }

    private var headerSection: some View {
        HStack(alignment: .top, spacing: 14) {
            Button {
                showCoverViewer = true
            } label: {
                CoverImageView(
                    customCoverPath: media.customCoverPath,
                    remoteURL: media.coverURL,
                    placeholderIcon: "film"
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
                    .onTapGesture {
                        navigateToSearchQuery = media.title
                    }
                    .onLongPressGesture {
                        UIPasteboard.general.string = media.title
                    }

                if !media.author.isEmpty {
                    Text(media.author)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                HStack(spacing: 6) {
                    StatusTag(text: media.status.displayName, tint: MiyomiTheme.adaptiveAccent(for: colorScheme))
                    if let source = store.extensionByPkg(media.sourceId) {
                        StatusTag(text: source.name, tint: .secondary)
                    } else {
                        StatusTag(text: media.sourceId, tint: .orange)
                    }
                }

                if !media.categoryIds.isEmpty {
                    let names = store.videoCategories
                        .filter { media.categoryIds.contains($0.id) }
                        .map(\.name)
                        .joined(separator: ", ")
                    if !names.isEmpty {
                        Text(names)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal)
        .padding(.top, 8)
    }

    private var actionBar: some View {
        HStack(spacing: 0) {
            Button {
                if media.inLibrary {
                    showRemoveConfirm = true
                } else {
                    showCategorySheet = true
                }
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: media.inLibrary ? "heart.fill" : "heart")
                        .font(.title3)
                        .foregroundStyle(media.inLibrary ? MiyomiTheme.adaptiveAccent(for: colorScheme) : .secondary)
                    Text(media.inLibrary ? "In Library" : "Add to Library")
                        .font(.caption2)
                        .foregroundStyle(media.inLibrary ? MiyomiTheme.adaptiveAccent(for: colorScheme) : .secondary)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
            .simultaneousGesture(
                LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                    showCategorySheet = true
                }
            )

            Button {
                showTrackerSheet = true
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: linkedTrackersCount > 0 ? "checkmark.seal.fill" : "arrow.triangle.2.circlepath")
                        .font(.title3)
                        .foregroundStyle(linkedTrackersCount > 0 ? MiyomiTheme.adaptiveAccent(for: colorScheme) : .secondary)
                    Text(linkedTrackersCount > 0 ? "\(linkedTrackersCount) Tracked" : "Tracking")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)

            Button {
                if let url = URL(string: media.url), url.scheme?.hasPrefix("http") == true {
                    showWebView = true
                }
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "safari")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                    Text("WebView")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 6)
        .padding(.horizontal)
    }

    private var descriptionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !media.summary.isEmpty {
                Text(media.summary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(expandSummary ? nil : 3)
                    .onTapGesture {
                        withAnimation { expandSummary.toggle() }
                    }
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

    private var seasonsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Seasons")
                .font(.headline)
                .padding(.horizontal)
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
                    HStack {
                        Image(systemName: "rectangle.stack")
                            .foregroundStyle(MiyomiTheme.adaptiveAccent(for: colorScheme))
                        Text(label)
                            .foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 10)
                    .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                    .padding(.horizontal)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var episodesHeader: some View {
        HStack {
            Text("\(episodes.count) Episodes")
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
    }

    private func episodeRow(_ episode: EpisodeItem) -> some View {
        let dl = store.downloads.record(for: episode.id, kind: .video)
        return Button {
            Task { await preparePlayback(for: episode, forDownload: false) }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        if episode.bookmarked {
                            Image(systemName: "bookmark.fill")
                                .font(.caption2)
                                .foregroundStyle(MiyomiTheme.adaptiveAccent(for: colorScheme))
                        }
                        Text(episode.name)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(episode.watched ? .secondary : .primary)
                            .lineLimit(2)
                    }
                    HStack(spacing: 8) {
                        if !episode.server.isEmpty {
                            Text(episode.server)
                        }
                        if episode.positionMs > 0 && episode.durationMs > 0 && !episode.watched {
                            Text("\(EpisodeRecognition.formatTime(Double(episode.positionMs) / 1000)) / \(EpisodeRecognition.formatTime(Double(episode.durationMs) / 1000))")
                        } else if episode.watched {
                            Text("Watched")
                        }
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }

                Spacer()

                if let dl {
                    switch dl.state {
                    case .downloading, .queued:
                        ProgressView()
                            .scaleEffect(0.8)
                    case .completed:
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(MiyomiTheme.adaptiveAccent(for: colorScheme))
                    default:
                        downloadButton(for: episode)
                    }
                } else {
                    downloadButton(for: episode)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .leading) {
            Button {
                try? store.database.setEpisodeWatched(id: episode.id, watched: !episode.watched)
                loadLocal()
            } label: {
                Label(episode.watched ? "Unwatched" : "Watched", systemImage: episode.watched ? "circle" : "checkmark")
            }
            .tint(MiyomiTheme.accent)
        }
        .swipeActions(edge: .trailing) {
            Button {
                try? store.database.setEpisodeBookmarked(id: episode.id, bookmarked: !episode.bookmarked)
                loadLocal()
            } label: {
                Label("Bookmark", systemImage: episode.bookmarked ? "bookmark.slash" : "bookmark")
            }
            .tint(.blue)
        }
        .contextMenu {
            Button {
                try? store.database.setEpisodeWatched(id: episode.id, watched: !episode.watched)
                loadLocal()
            } label: {
                Label(episode.watched ? "Mark Unwatched" : "Mark Watched", systemImage: episode.watched ? "circle" : "checkmark.circle")
            }
            Button {
                try? store.database.setEpisodeBookmarked(id: episode.id, bookmarked: !episode.bookmarked)
                loadLocal()
            } label: {
                Label(episode.bookmarked ? "Remove Bookmark" : "Bookmark", systemImage: "bookmark")
            }
            if let dl, dl.state == .completed {
                Button(role: .destructive) {
                    store.downloads.remove(id: dl.id, deleteFile: true)
                    loadLocal()
                } label: {
                    Label("Delete Download", systemImage: "trash")
                }
            }
        }
    }

    private func downloadButton(for episode: EpisodeItem) -> some View {
        Button {
            Task { await preparePlayback(for: episode, forDownload: true) }
        } label: {
            Image(systemName: "arrow.down.circle")
                .font(.title3)
                .foregroundStyle(.secondary)
        }
        .buttonStyle(.borderless)
    }

    private func loadLocal() {
        let persisted = store.upsertMedia(initialMedia)
        media = persisted
        episodes = (try? store.database.fetchEpisodes(mediaId: persisted.id)) ?? []
        seasons = (try? store.database.fetchChildSeasons(sourceId: persisted.sourceId, parentUrl: persisted.url)) ?? []
    }

    private func refreshDetailsAndEpisodes() async {
        guard let ext = store.extensionByPkg(media.sourceId), ext.installed, ext.scriptCode != nil else {
            return
        }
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
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func preparePlayback(for episode: EpisodeItem, forDownload: Bool) async {
        if !forDownload, let localPath = episode.localFilePath, FileManager.default.fileExists(atPath: localPath) {
            let localStream = VideoStream(label: "Offline", url: URL(fileURLWithPath: localPath), quality: "Local", isHLS: false)
            store.startVideoPlayback(media: media, episode: episode, queue: sortedEpisodes, streams: [localStream])
            return
        }

        // Direct URL fallback if episode URL itself is already a media stream.
        if let direct = URL(string: episode.url),
           ["mp4", "m3u8", "mov", "m4v"].contains(direct.pathExtension.lowercased()) {
            let stream = VideoStream(label: "Direct", url: direct, quality: "Auto")
            if forDownload {
                store.downloads.enqueueVideoDownload(media: media, episode: episode, stream: stream)
            } else {
                store.startVideoPlayback(media: media, episode: episode, queue: sortedEpisodes, streams: [stream])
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
                store.startVideoPlayback(media: media, episode: episode, queue: sortedEpisodes, streams: streams)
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
