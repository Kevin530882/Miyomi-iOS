import SwiftUI
import UIKit

struct VideosHomeView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.miyomiPalette) private var palette

    @State private var showLibrary = false
    @State private var popularItems: [MediaItem] = []
    @State private var latestItems: [MediaItem] = []
    @State private var browsePage = 1
    @State private var browseHasNext = false
    @State private var isLoadingSource = false
    @State private var isLoadingMore = false
    @State private var feedError: String?
    @State private var feedFetchedAt: Date?
    @State private var loadedFeedSource: String?
    @State private var homeRequestGeneration = 0

    @State private var heroIndex = 0
    @State private var showHistory = false
    @State private var showBackToTop = false
    @State private var libraryPickerTarget: MediaItem?
    @State private var removeTarget: MediaItem?
    @State private var isStartingPlay = false
    @State private var playbackError: String?

    private let browseColumns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)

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

    private var heroTitles: [MediaItem] {
        Array(popularItems.prefix(6))
    }

    private var popularRailItems: [MediaItem] {
        let heroUrls = Set(heroTitles.map(\.url))
        return popularItems.filter { !heroUrls.contains($0.url) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if showLibrary {
                    VideoLibraryView(onBack: { showLibrary = false })
                } else {
                    homeContent
                }
            }
            .navigationDestination(isPresented: $showHistory) {
                HistoryView()
            }
        }
    }

    private var homeContent: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 22) {
                    sourceSelector
                        .id("home-top")
                        .padding(.horizontal, 16)

                    if isLoadingSource && popularItems.isEmpty && activeSource != nil {
                        heroSkeleton
                        railSkeleton
                        railSkeleton
                    } else if !heroTitles.isEmpty {
                        heroPager
                    }

                    if !store.continueWatching.isEmpty {
                        continueWatchingSection
                    }

                    if !store.videoLibrary.isEmpty {
                        libraryRailSection
                    }

                    if !popularRailItems.isEmpty, let activeSource {
                        videoRailSection(
                            title: "Popular",
                            items: popularRailItems,
                            source: activeSource,
                            tab: .popular
                        )
                    }

                    if !latestItems.isEmpty, let activeSource {
                        videoRailSection(
                            title: "Recently added",
                            items: latestItems,
                            source: activeSource,
                            tab: .latest
                        )
                    }

                    if let feedError {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(feedError)
                                .font(.caption)
                                .foregroundStyle(palette.error)
                            Button("Retry") {
                                if let activeSource {
                                    Task { await loadHomeFeeds(for: activeSource, reset: true, forceRefresh: true) }
                                }
                            }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.primary)
                        }
                        .padding(.horizontal, 16)
                    }

                    if !isLoadingSource && activeSource == nil {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Add video sources")
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(palette.onSurface)
                            Text("Install a JavaScript video extension from a repository to start streaming.")
                                .font(.subheadline)
                                .foregroundStyle(palette.onSurfaceVariant)
                            Button("Browse extensions") {
                                store.openBrowse(kind: .video, section: 1)
                            }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.primary)
                            .padding(.top, 4)
                        }
                        .padding(.horizontal, 16)
                    }

                    if let activeSource, !popularItems.isEmpty {
                        browseAllSection(source: activeSource)
                    }
                }
                .padding(.top, 8)
                .padding(.bottom, MiyomiTheme.floatingTabBarClearance + 16)
            }
            .background(palette.background.ignoresSafeArea())
            .overlay(alignment: .bottomTrailing) {
                if showBackToTop {
                    BackToTopButton {
                        withAnimation {
                            proxy.scrollTo("home-top", anchor: .top)
                            showBackToTop = false
                        }
                    }
                    .padding(.trailing, 16)
                    .padding(.bottom, MiyomiTheme.floatingTabBarClearance + 12)
                }
            }
            .refreshable {
                await store.refreshLibrary(kind: .video)
                if let activeSource {
                    await loadHomeFeeds(for: activeSource, reset: true, forceRefresh: true)
                }
            }
            .navigationTitle("Videos")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Text("Videos")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(palette.onSurface)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 14) {
                        if let activeSource {
                            NavigationLink {
                                SourceCatalogView(source: activeSource, initialTab: .search)
                            } label: {
                                Image(systemName: "magnifyingglass")
                                    .foregroundStyle(palette.onSurface)
                            }
                        } else {
                            NavigationLink {
                                GlobalSearchView(kind: .video)
                            } label: {
                                Image(systemName: "magnifyingglass")
                                    .foregroundStyle(palette.onSurface)
                            }
                        }

                        Button {
                            showLibrary = true
                        } label: {
                            Image(systemName: "books.vertical.fill")
                                .foregroundStyle(palette.primary)
                        }
                        .accessibilityLabel("My list")
                    }
                }
            }
            .task(id: activeSource.map { "\($0.pkg):\($0.versionCode):\($0.sha256 ?? "")" }) {
                if let activeSource {
                    await loadHomeFeeds(for: activeSource, reset: true)
                } else {
                    homeRequestGeneration += 1
                    popularItems = []
                    latestItems = []
                    feedFetchedAt = nil
                    loadedFeedSource = nil
                    feedError = nil
                    isLoadingSource = false
                    browseHasNext = false
                }
            }
            .task(id: "\(heroTitles.count)-\(showLibrary)-\(store.selectedTab)") {
                guard !showLibrary, store.selectedTab == .videos, heroTitles.count > 1 else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(5.5))
                    guard !Task.isCancelled else { break }
                    withAnimation(.easeInOut(duration: 0.45)) {
                        heroIndex = (heroIndex + 1) % heroTitles.count
                    }
                }
            }
            .sheet(item: $libraryPickerTarget) { persisted in
                CategoryPickerSheet(
                    categories: store.videoCategories,
                    initialSelection: Set(persisted.categoryIds),
                    allowRemovalWhenEmpty: !persisted.inLibrary,
                    onConfirm: { cats in
                        store.setCategories(
                            mediaId: persisted.id,
                            categoryIds: Array(cats),
                            removeIfEmpty: !persisted.inLibrary
                        )
                    }
                )
            }
            .confirmationDialog(
                "Remove from library?",
                isPresented: Binding(
                    get: { removeTarget != nil },
                    set: { if !$0 { removeTarget = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("Remove", role: .destructive) {
                    if let removeTarget {
                        store.setInLibrary(media: removeTarget, inLibrary: false)
                    }
                    removeTarget = nil
                }
                Button("Cancel", role: .cancel) { removeTarget = nil }
            } message: {
                Text(removeTarget?.title ?? "")
            }
            .alert("Playback", isPresented: Binding(
                get: { playbackError != nil },
                set: { if !$0 { playbackError = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(playbackError ?? "")
            }
        }
    }

    // MARK: - Source Selector (OutlinedDropdown style from VideosHomeScreen.kt)

    private var sourceSelector: some View {
        Menu {
            if videoSources.isEmpty {
                Button("Add video extensions") {
                    store.openBrowse(kind: .video, section: 1)
                }
            } else {
                ForEach(videoSources) { source in
                    Button {
                        store.preferences.selectedVideoSourceId = source.pkg
                        store.recordSourceUsed(source.pkg, kind: .video)
                        Task { await loadHomeFeeds(for: source, reset: true) }
                    } label: {
                        let label = sourceLabel(source)
                        if source.pkg == activeSource?.pkg {
                            Label(label, systemImage: "checkmark")
                        } else {
                            Text(label)
                        }
                    }
                }
            }
        } label: {
            ZStack(alignment: .topLeading) {
                HStack {
                    Text(activeSource.map(sourceLabel) ?? "No sources")
                        .font(.body)
                        .foregroundStyle(palette.onSurface)
                        .lineLimit(1)
                    Spacer()
                    Image(systemName: "arrowtriangle.down.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(palette.onSurfaceVariant)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 14)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(palette.primary, lineWidth: 1.4)
                )
                .padding(.top, 6)

                Text("Source")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(palette.primary)
                    .padding(.horizontal, 4)
                    .background(palette.background)
                    .padding(.leading, 12)
            }
        }
        .buttonStyle(.plain)
    }

    private func sourceLabel(_ source: ExtensionEntry) -> String {
        source.language.isEmpty ? source.name : "\(source.name) (\(source.language.uppercased()))"
    }

    // MARK: - Hero Carousel Card (exact 3:4 framed card from VideosHomeScreen.kt)

    private var heroPager: some View {
        VStack(spacing: 10) {
            TabView(selection: $heroIndex) {
                ForEach(Array(heroTitles.enumerated()), id: \.element.url) { idx, title in
                    heroCard(title)
                        .padding(.horizontal, 24)
                        .tag(idx)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: 440)

            HStack(spacing: 6) {
                ForEach(0..<heroTitles.count, id: \.self) { idx in
                    Circle()
                        .fill(idx == heroIndex ? palette.primary : palette.outlineVariant)
                        .frame(width: 6, height: 6)
                }
            }
        }
    }

    private func heroCard(_ title: MediaItem) -> some View {
        let inLib = store.isInLibrary(title)
        let meta = title.genres
            .filter { !["movie", "series", "tv", "tv series"].contains($0.lowercased()) }
            .prefix(3)
            .joined(separator: " • ")

        return ZStack {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(palette.surfaceContainer)

            ZStack(alignment: .bottom) {
                NavigationLink {
                    VideoDetailsView(initialMedia: title)
                } label: {
                    GeometryReader { geometry in
                        CoverImageView(
                            customCoverPath: title.customCoverPath,
                            remoteURL: title.coverURL,
                            placeholderIcon: "film"
                        )
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped()
                    }
                }
                .buttonStyle(.plain)

                LinearGradient(
                    stops: [
                        .init(color: palette.surface.opacity(0), location: 0.0),
                        .init(color: palette.surface.opacity(0), location: 0.56),
                        .init(color: palette.surface.opacity(0.92), location: 0.78),
                        .init(color: palette.surface, location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .allowsHitTesting(false)

                VStack(spacing: 8) {
                    Text(title.title)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(palette.onSurface)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .shadow(color: palette.surface, radius: 6)

                    if !meta.isEmpty {
                        Text(meta)
                            .font(.caption)
                            .foregroundStyle(palette.onSurfaceVariant)
                            .lineLimit(1)
                    }

                    HStack(spacing: 8) {
                        Button {
                            Task { await quickPlay(title) }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "play.fill")
                                    .font(.system(size: 14))
                                Text("Play")
                                    .font(.subheadline.weight(.semibold))
                            }
                            .foregroundStyle(palette.onPrimary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(palette.primary)
                            )
                        }
                        .disabled(isStartingPlay)

                        Button {
                            if inLib {
                                removeTarget = title
                            } else {
                                libraryPickerTarget = store.upsertMedia(title)
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: inLib ? "checkmark" : "plus")
                                    .font(.system(size: 14, weight: .semibold))
                                Text("My List")
                                    .font(.subheadline.weight(.semibold))
                            }
                            .foregroundStyle(palette.onSecondaryContainer)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(palette.secondaryContainer)
                            )
                        }
                    }
                    .padding(.top, 2)
                }
                .padding(16)
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .padding(12)
        }
    }

    // MARK: - Section Heading (matching VideoSectionHeading)

    private func sectionHeading(_ title: String, action: (() -> Void)? = nil) -> some View {
        Button {
            action?()
        } label: {
            HStack {
                Text(title)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(palette.onSurface)
                Spacer()
                if action != nil {
                    Image(systemName: "arrow.right")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(palette.onSurface)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(action == nil)
    }

    // MARK: - Continue Watching Rail (poster style from VideoHomeComponents.kt)

    private var continueWatchingSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeading("Continue watching") {
                showHistory = true
            }
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(store.continueWatching, id: \.1.id) { media, episode in
                        NavigationLink {
                            VideoDetailsView(initialMedia: media)
                        } label: {
                            homePosterCard(
                                title: media,
                                episode: episode,
                                showLibraryMark: false
                            )
                            .frame(width: 138)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private var libraryRailSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeading("Video library") {
                showLibrary = true
            }
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(store.videoLibrary.prefix(20)) { media in
                        NavigationLink {
                            VideoDetailsView(initialMedia: media)
                        } label: {
                            homePosterCard(title: media, episode: nil, showLibraryMark: false)
                                .frame(width: 138)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private func videoRailSection(
        title: String,
        items: [MediaItem],
        source: ExtensionEntry,
        tab: SourceCatalogTab
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            NavigationLink {
                SourceCatalogView(source: source, initialTab: tab)
            } label: {
                HStack {
                    Text(title)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(palette.onSurface)
                    Spacer()
                    Image(systemName: "arrow.right")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(palette.onSurface)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(items.prefix(20), id: \.url) { item in
                        NavigationLink {
                            VideoDetailsView(initialMedia: item)
                        } label: {
                            homePosterCard(title: item, episode: nil, showLibraryMark: true)
                                .frame(width: 138)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private func homePosterCard(title: MediaItem, episode: EpisodeItem?, showLibraryMark: Bool) -> some View {
        let inLib = showLibraryMark && store.isInLibrary(title)
        let badges = videoHomeBadges(for: title)

        return ZStack(alignment: .bottomLeading) {
            GeometryReader { geometry in
                CoverImageView(
                    customCoverPath: title.customCoverPath,
                    remoteURL: title.coverURL,
                    placeholderIcon: "film"
                )
                .frame(width: geometry.size.width, height: geometry.size.height)
                .clipped()
            }
            .opacity(inLib ? MiyomiTheme.libraryCoverDimAlpha : 1.0)

            LinearGradient(
                colors: [.clear, Color.black.opacity(0.92)],
                startPoint: .center,
                endPoint: .bottom
            )

            // Badges
            VStack {
                HStack(alignment: .top) {
                    if inLib {
                        M3BadgeGroup(inLibrary: true)
                    } else if !showLibraryMark {
                        badgeStrip(badges)
                    }
                    Spacer()
                    if showLibraryMark {
                        badgeStrip(badges)
                    }
                }
                .padding(8)
                Spacer()
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title.title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                if let episode {
                    if let num = episode.episodeNumber, num >= 0 {
                        Text("Ep \(num.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(num))" : "\(num)")")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.8))
                    } else {
                        Text(episode.name)
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.8))
                            .lineLimit(1)
                    }
                }
            }
            .padding(10)
            .padding(.bottom, episode != nil ? 4 : 0)

            if let episode {
                GeometryReader { geo in
                    VStack {
                        Spacer()
                        ZStack(alignment: .leading) {
                            Rectangle()
                                .fill(palette.surfaceContainerHighest.opacity(0.6))
                                .frame(height: 3)
                            Rectangle()
                                .fill(palette.primary)
                                .frame(width: geo.size.width * episode.progressFraction, height: 3)
                        }
                    }
                }
            }
        }
        .aspectRatio(0.67, contentMode: .fit)
        .background(palette.surfaceContainer)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func badgeStrip(_ badges: [String]) -> some View {
        HStack(spacing: 4) {
            ForEach(badges.prefix(2), id: \.self) { badge in
                Text(badge)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(palette.onSurface)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2.5)
                    .background(
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(palette.surfaceContainerHigh.opacity(0.95))
                    )
            }
        }
    }

    private func videoHomeBadges(for title: MediaItem) -> [String] {
        var result: [String] = []
        let text = "\(title.title) \(title.genres.joined(separator: " "))".lowercased()
        if text.contains("dub") { result.append("Dub") }
        if text.contains("sub") { result.append("Sub") }
        if text.contains("4k") || text.contains("2160p") { result.append("4K") }
        else if text.contains("1080p") { result.append("1080P") }
        else if text.contains("hd") { result.append("HD") }
        if title.genres.contains(where: { $0.lowercased().contains("movie") }) { result.append("Movie") }
        return result
    }

    // MARK: - Browse All Grid

    private func browseAllSection(source: ExtensionEntry) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            NavigationLink {
                SourceCatalogView(source: source, initialTab: .popular)
            } label: {
                HStack {
                    Text("Browse all")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(palette.onSurface)
                    Spacer()
                    Image(systemName: "arrow.right")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(palette.onSurface)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
            }
            .buttonStyle(.plain)

            LazyVGrid(columns: browseColumns, spacing: 8) {
                ForEach(Array(popularItems.enumerated()), id: \.element.url) { idx, item in
                    NavigationLink {
                        VideoDetailsView(initialMedia: item)
                    } label: {
                        homePosterCard(title: item, episode: nil, showLibraryMark: true)
                    }
                    .buttonStyle(.plain)
                    .onAppear {
                        if idx >= 6 { showBackToTop = true }
                        if idx == popularItems.count - 3 && browseHasNext && !isLoadingMore {
                            Task { await loadMore(for: source) }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)

            if browseHasNext {
                HStack {
                    Spacer()
                    ProgressView()
                        .tint(palette.primary)
                        .padding(.vertical, 12)
                    Spacer()
                }
            }
        }
    }

    // MARK: - Skeletons

    private var heroSkeleton: some View {
        M3ShimmerBlock()
            .frame(height: 410)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .padding(.horizontal, 24)
    }

    private var railSkeleton: some View {
        VStack(alignment: .leading, spacing: 12) {
            M3ShimmerBlock()
                .frame(width: 130, height: 24)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .padding(.horizontal, 16)
            HStack(spacing: 12) {
                ForEach(0..<3, id: \.self) { _ in
                    M3ShimmerBlock()
                        .aspectRatio(0.67, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
            .padding(.horizontal, 16)
        }
    }

    // MARK: - Data Loading

    private func loadHomeFeeds(for source: ExtensionEntry, reset: Bool, forceRefresh: Bool = false) async {
        homeRequestGeneration += 1
        let generation = homeRequestGeneration
        let sourceKey = "\(source.pkg):\(source.versionCode):\(source.sha256 ?? "")"
        if loadedFeedSource != sourceKey {
            popularItems = []
            latestItems = []
            feedFetchedAt = nil
            loadedFeedSource = sourceKey
        }
        if !forceRefresh, let cached = await JSExtensionExecutor.cachedVideoHome(ext: source) {
            guard generation == homeRequestGeneration, activeSource?.pkg == source.pkg, !Task.isCancelled else { return }
            popularItems = cached.popular
            latestItems = cached.latest
            browsePage = cached.browsePage
            browseHasNext = cached.browseHasNext
            feedFetchedAt = cached.fetchedAt
            if cached.isFresh {
                feedError = nil
                isLoadingSource = false
                return
            }
        }
        if reset {
            isLoadingSource = true
            feedError = nil
            browsePage = 1
        }
        defer { if generation == homeRequestGeneration { isLoadingSource = false } }
        do {
            let pop = try await JSExtensionExecutor.fetchCatalog(ext: source, action: "popular", page: 1, forceRefresh: forceRefresh)
            guard generation == homeRequestGeneration, activeSource?.pkg == source.pkg, !Task.isCancelled else { return }
            feedFetchedAt = Date()
            popularItems = pop.items
            browseHasNext = pop.hasNextPage
            heroIndex = 0
        } catch {
            if generation != homeRequestGeneration || Task.isCancelled || activeSource?.pkg != source.pkg { return }
            feedError = error.localizedDescription
        }
        if let lat = try? await JSExtensionExecutor.fetchCatalog(ext: source, action: "latest", page: 1, forceRefresh: forceRefresh) {
            guard generation == homeRequestGeneration, activeSource?.pkg == source.pkg, !Task.isCancelled else { return }
            latestItems = lat.items
        }
        await saveHomeCache(for: source)
    }

    private func saveHomeCache(for source: ExtensionEntry) async {
        guard let fetchedAt = feedFetchedAt, activeSource?.pkg == source.pkg else { return }
        await JSExtensionExecutor.cacheVideoHome(VideoHomeSnapshot(
            popular: popularItems, latest: latestItems, browsePage: browsePage,
            browseHasNext: browseHasNext, fetchedAt: fetchedAt
        ), ext: source)
    }

    private func loadMore(for source: ExtensionEntry) async {
        guard !isLoadingMore, browseHasNext else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        let nextPage = browsePage + 1
        let more = try? await JSExtensionExecutor.fetchCatalog(ext: source, action: "popular", page: nextPage)
        guard activeSource?.pkg == source.pkg, !Task.isCancelled else { return }
        if let more {
            let existing = Set(popularItems.map(\.url))
            let unique = more.items.filter { !existing.contains($0.url) }
            popularItems.append(contentsOf: unique)
            browseHasNext = more.hasNextPage && !unique.isEmpty
            browsePage = nextPage
            await saveHomeCache(for: source)
        } else {
            browseHasNext = false
        }
    }

    private func quickPlay(_ title: MediaItem) async {
        isStartingPlay = true
        defer { isStartingPlay = false }
        let saved = store.upsertMedia(title)
        var eps = (try? store.database.fetchEpisodes(mediaId: saved.id)) ?? []
        if eps.isEmpty, let ext = store.extensionByPkg(saved.sourceId), ext.installed, ext.scriptCode != nil {
            if let fetched = try? await JSExtensionExecutor.fetchEpisodes(ext: ext, url: saved.url, mediaId: saved.id) {
                try? store.database.upsertEpisodes(fetched, for: saved.id)
                eps = (try? store.database.fetchEpisodes(mediaId: saved.id)) ?? []
            }
        }
        let sorted = EpisodeRecognition.sortEpisodes(eps, ascending: true)
        guard let target = sorted.first(where: { !$0.watched }) ?? sorted.first else {
            playbackError = "No episodes available for this title."
            return
        }
        if let local = target.localFilePath, FileManager.default.fileExists(atPath: local) {
            let stream = VideoStream(label: "Offline", url: URL(fileURLWithPath: local), quality: "Local", isHLS: false)
            store.startVideoPlayback(media: saved, episode: target, queue: sorted, streams: [stream])
            return
        }
        guard let ext = store.extensionByPkg(saved.sourceId), ext.installed, ext.scriptCode != nil,
              let streams = try? await JSExtensionExecutor.fetchVideoStreams(ext: ext, episodeUrl: target.url),
              !streams.isEmpty else {
            playbackError = "Could not load streams for \(target.name)."
            return
        }
        store.startVideoPlayback(media: saved, episode: target, queue: sorted, streams: streams)
    }
}

// MARK: - Video Library Screen (matching VideoLibraryScreen.kt)

struct VideoLibraryView: View {
    let onBack: () -> Void

    @Environment(AppStore.self) private var store
    @Environment(\.miyomiPalette) private var palette

    @State private var selectedCategoryIndex = 0
    @State private var query = ""
    @State private var isSearching = false
    @State private var showFilterSheet = false
    @State private var selectedIds: Set<Int64> = []
    @State private var showBulkCategorySheet = false
    @State private var showDeleteConfirm = false
    @State private var deleteDownloads = false
    @State private var randomTarget: MediaItem?
    @State private var migrateTarget: MediaItem?
    @State private var showBackToTop = false

    private var settings: MediaLibraryDisplaySettings {
        store.preferences.videoLibrarySettings
    }

    private var categories: [LibraryCategory] {
        store.videoCategories
    }

    private var effectiveColumnCount: Int {
        settings.columns > 0 ? settings.columns : 3
    }

    private var gridColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 4), count: effectiveColumnCount)
    }

    private func items(for category: LibraryCategory?) -> [MediaItem] {
        let base: [MediaItem]
        if let category, settings.showTabs {
            base = store.videoLibrary.filter { $0.categoryIds.contains(category.id) }
        } else {
            base = store.videoLibrary
        }
        let filtered = base.filter { item in
            let summary = store.videoUnitSummaries[item.id] ?? MediaUnitSummary()
            let matchesQuery = query.isEmpty || item.title.localizedCaseInsensitiveContains(query)
            let tracked = store.trackerLinks.contains { $0.mediaId == item.id }
            return matchesQuery &&
                settings.downloaded.matches(summary.downloaded > 0) &&
                settings.unfinished.matches(summary.unfinished > 0) &&
                settings.started.matches(summary.started) &&
                settings.completed.matches(item.status == .completed) &&
                settings.tracked.matches(tracked)
        }
        return sortLibrary(filtered, summaries: store.videoUnitSummaries, settings: settings)
    }

    private var activeCategory: LibraryCategory? {
        guard !categories.isEmpty else { return nil }
        return categories[min(selectedCategoryIndex, categories.count - 1)]
    }

    private var visibleItems: [MediaItem] {
        items(for: activeCategory)
    }

    var body: some View {
        @Bindable var prefs = store.preferences
        VStack(spacing: 0) {
            if settings.showTabs && !categories.isEmpty {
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
                    TextField("Search video library", text: $query)
                        .textFieldStyle(.plain)
                    if !query.isEmpty {
                        Button { query = "" } label: {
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

            ScrollViewReader { proxy in
                ScrollView {
                    Color.clear.frame(height: 1).id("lib-top")
                    if visibleItems.isEmpty {
                        ContentUnavailableView(
                            query.isEmpty ? "No videos in this category" : "No matches found",
                            systemImage: "play.rectangle"
                        )
                        .padding(.top, 60)
                    } else if settings.displayMode == .list {
                        LazyVStack(spacing: 0) {
                            ForEach(visibleItems) { item in
                                libraryListRow(item)
                            }
                        }
                    } else {
                        LazyVGrid(columns: gridColumns, spacing: 4) {
                            ForEach(Array(visibleItems.enumerated()), id: \.element.id) { idx, item in
                                libraryGridCell(item)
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
                                proxy.scrollTo("lib-top", anchor: .top)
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
                await store.refreshLibrary(kind: .video)
            }
        }
        .background(palette.background.ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !selectedIds.isEmpty {
                ToolbarItem(placement: .topBarLeading) {
                    HStack(spacing: 12) {
                        Button {
                            selectedIds.removeAll()
                        } label: {
                            Image(systemName: "xmark")
                        }
                        Text("\(selectedIds.count)")
                            .font(.headline)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 16) {
                        Button {
                            selectedIds = Set(visibleItems.map(\.id))
                        } label: {
                            Image(systemName: "checkmark.square")
                        }
                        Button {
                            let all = Set(visibleItems.map(\.id))
                            selectedIds = all.subtracting(selectedIds)
                        } label: {
                            Image(systemName: "arrow.left.arrow.right")
                        }
                    }
                }
            } else {
                ToolbarItem(placement: .topBarLeading) {
                    HStack(spacing: 8) {
                        Button(action: onBack) {
                            Image(systemName: "chevron.left")
                                .fontWeight(.semibold)
                        }
                        Text("Video library")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(palette.onSurface)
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
                                Task { await store.refreshLibrary(kind: .video) }
                            }
                            Button("Open random entry") {
                                randomTarget = visibleItems.randomElement()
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
                    M3BottomActionItem(title: "Watched", systemImage: "checkmark.circle") {
                        store.bulkMarkAllUnits(mediaIds: selectedIds, kind: .video, completed: true)
                        selectedIds.removeAll()
                    },
                    M3BottomActionItem(title: "Unwatched", systemImage: "circle") {
                        store.bulkMarkAllUnits(mediaIds: selectedIds, kind: .video, completed: false)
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
            LibrarySettingsSheet(kind: .video, settings: $prefs.videoLibrarySettings)
        }
        .sheet(isPresented: $showBulkCategorySheet) {
            CategoryPickerSheet(
                title: "Set categories",
                categories: store.videoCategories,
                initialSelection: [],
                onConfirm: { cats in
                    store.bulkMoveCategories(mediaIds: selectedIds, categoryIds: Array(cats))
                    selectedIds.removeAll()
                }
            )
        }
        .navigationDestination(item: $randomTarget) { item in
            VideoDetailsView(initialMedia: item)
        }
        .navigationDestination(item: $migrateTarget) { item in
            GlobalSearchView(kind: .video, initialQuery: item.title)
        }
        .confirmationDialog(
            "Remove \(selectedIds.count) videos from library?",
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("Remove only", role: .destructive) {
                store.bulkRemoveFromLibrary(mediaIds: selectedIds, kind: .video, deleteDownloads: false)
                selectedIds.removeAll()
            }
            Button("Remove & delete downloads", role: .destructive) {
                store.bulkRemoveFromLibrary(mediaIds: selectedIds, kind: .video, deleteDownloads: true)
                selectedIds.removeAll()
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func libraryGridCell(_ item: MediaItem) -> some View {
        let summary = store.videoUnitSummaries[item.id] ?? MediaUnitSummary()
        let isSelected = selectedIds.contains(item.id)
        let lang = settings.languageBadge ? store.extensionByPkg(item.sourceId)?.language : nil

        let content = M3LibraryGridItem(
            title: item.title,
            customCoverPath: item.customCoverPath,
            remoteURL: item.coverURL,
            displayMode: settings.displayMode,
            downloadsCount: settings.downloadBadge ? summary.downloaded : 0,
            unfinishedCount: settings.unfinishedBadge ? summary.unfinished : 0,
            languageCode: lang,
            isSelected: isSelected
        )

        return Group {
            if !selectedIds.isEmpty {
                Button { toggle(item.id) } label: { content }
                    .buttonStyle(.plain)
            } else {
                NavigationLink {
                    VideoDetailsView(initialMedia: item)
                } label: {
                    content
                }
                .buttonStyle(.plain)
                .simultaneousGesture(LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    toggle(item.id)
                })
            }
        }
    }

    private func libraryListRow(_ item: MediaItem) -> some View {
        let summary = store.videoUnitSummaries[item.id] ?? MediaUnitSummary()
        let isSelected = selectedIds.contains(item.id)
        let lang = settings.languageBadge ? store.extensionByPkg(item.sourceId)?.language : nil

        let row = M3MediaListRow(
            title: item.title,
            customCoverPath: item.customCoverPath,
            remoteURL: item.coverURL,
            downloadsCount: settings.downloadBadge ? summary.downloaded : 0,
            unfinishedCount: settings.unfinishedBadge ? summary.unfinished : 0,
            languageCode: lang,
            isSelected: isSelected
        )

        return Group {
            if !selectedIds.isEmpty {
                Button { toggle(item.id) } label: { row }
                    .buttonStyle(.plain)
            } else {
                NavigationLink {
                    VideoDetailsView(initialMedia: item)
                } label: {
                    row
                }
                .buttonStyle(.plain)
                .simultaneousGesture(LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    toggle(item.id)
                })
            }
        }
    }

    private func toggle(_ id: Int64) {
        if selectedIds.contains(id) {
            selectedIds.remove(id)
        } else {
            selectedIds.insert(id)
        }
    }
}

// MARK: - Shared Library Sort Helper

func sortLibrary(
    _ items: [MediaItem],
    summaries: [Int64: MediaUnitSummary],
    settings: MediaLibraryDisplaySettings
) -> [MediaItem] {
    let sorted: [MediaItem]
    switch settings.sortMode {
    case .alphabetical:
        sorted = items.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    case .totalUnits:
        sorted = items.sorted { (summaries[$0.id]?.total ?? 0) < (summaries[$1.id]?.total ?? 0) }
    case .lastActivity:
        sorted = items.sorted {
            (summaries[$0.id]?.lastActivityAt ?? .distantPast) < (summaries[$1.id]?.lastActivityAt ?? .distantPast)
        }
    case .lastUpdated:
        sorted = items.sorted { ($0.lastUpdated ?? .distantPast) < ($1.lastUpdated ?? .distantPast) }
    case .unfinishedCount:
        sorted = items.sorted { (summaries[$0.id]?.unfinished ?? 0) < (summaries[$1.id]?.unfinished ?? 0) }
    case .latestUnit:
        sorted = items.sorted {
            (summaries[$0.id]?.latestUnitDate ?? .distantPast) < (summaries[$1.id]?.latestUnitDate ?? .distantPast)
        }
    case .dateFetched:
        sorted = items.sorted {
            (summaries[$0.id]?.latestFetchDate ?? .distantPast) < (summaries[$1.id]?.latestFetchDate ?? .distantPast)
        }
    case .dateAdded:
        sorted = items.sorted { $0.createdAt < $1.createdAt }
    case .random:
        sorted = items.sorted { lhs, rhs in
            let lHash = lhs.id &* 2654435761 ^ Int64(settings.randomSeed)
            let rHash = rhs.id &* 2654435761 ^ Int64(settings.randomSeed)
            return lHash < rHash
        }
    }
    return settings.descending ? sorted.reversed() : sorted
}
