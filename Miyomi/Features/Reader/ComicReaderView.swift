import SwiftUI
import UIKit

enum ReaderPageSource: Identifiable {
    case remote(id: Int, url: URL, headers: [String: String], imageTransform: JSImageTiles? = nil)
    case localData(id: Int, data: Data)

    var id: Int {
        switch self {
        case .remote(let id, _, _, _): return id
        case .localData(let id, _): return id
        }
    }

}

@MainActor
private struct ComicRemoteImage: View {
    let url: URL
    let headers: [String: String]
    var imageTransform: JSImageTiles? = nil
    let fitWidth: Bool
    @State private var image: UIImage?
    @State private var imageKey: String?

    private var requestKey: String { RemoteImageCache.key(url: url, headers: headers, imageTransform: imageTransform) }
    @State private var failed = false

    var body: some View {
        Group {
            if let image = RemoteImageCache.shared.cached(url: url, headers: headers, imageTransform: imageTransform) ?? (imageKey == requestKey ? image : nil) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: fitWidth ? .infinity : nil)
            } else if failed {
                Image(systemName: "exclamationmark.triangle")
                    .foregroundStyle(.secondary)
                    .frame(height: 220)
            } else {
                ProgressView().frame(height: 220)
            }
        }
        .task(id: requestKey) {
            let expected = requestKey
            failed = false
            do {
                let result = try await RemoteImageCache.shared.image(url: url, headers: headers, imageTransform: imageTransform)
                guard !Task.isCancelled, expected == requestKey else { return }
                image = result
                imageKey = expected
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
    }
}

/// Full comic reader supporting local CBZ archives and remote extension pages,
/// with Vertical (Webtoon), Left-to-Right, and Right-to-Left (Manga) modes.
struct ComicReaderView: View {
    let request: ActiveReaderRequest

    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var currentChapter: ChapterItem
    @State private var pages: [ReaderPageSource] = []
    @State private var currentPage = 0
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var showChrome = true

    init(request: ActiveReaderRequest) {
        self.request = request
        _currentChapter = State(initialValue: request.chapter)
        _currentPage = State(initialValue: max(0, request.chapter.lastPageRead))
    }

    private var backgroundColor: Color {
        switch store.preferences.readerBackground {
        case .black: return .black
        case .gray: return Color(hex: 0x262626)
        case .white: return .white
        }
    }

    private var currentChapterIndex: Int? {
        request.chapters.firstIndex(where: { $0.id == currentChapter.id })
    }

    private var previousChapter: ChapterItem? {
        guard let idx = currentChapterIndex, idx > 0 else { return nil }
        return request.chapters[idx - 1]
    }

    private var nextChapter: ChapterItem? {
        guard let idx = currentChapterIndex, idx + 1 < request.chapters.count else { return nil }
        return request.chapters[idx + 1]
    }

    var body: some View {
        ZStack {
            backgroundColor.ignoresSafeArea()

            if isLoading {
                ProgressView("Loading pages...")
                    .tint(MiyomiTheme.accent)
                    .foregroundStyle(.white)
            } else if let errorMessage {
                VStack(spacing: 12) {
                    Text(errorMessage)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                    Button("Close") { dismiss() }
                        .buttonStyle(.borderedProminent)
                        .tint(MiyomiTheme.accent)
                }
            } else if !pages.isEmpty {
                readerContent
            }

            if showChrome {
                chromeOverlay
                    .transition(.opacity)
            }
        }
        .statusBarHidden(!showChrome)
        .onAppear {
            if store.preferences.keepScreenOn {
                UIApplication.shared.isIdleTimerDisabled = true
            }
        }
        .onDisappear {
            saveProgress()
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .task(id: currentChapter.id) {
            await loadPages(for: currentChapter)
        }
    }

    @ViewBuilder
    private var readerContent: some View {
        switch store.preferences.readingMode {
        case .vertical:
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(pages) { page in
                        pageView(page, fitWidth: true)
                            .onAppear {
                                currentPage = page.id
                                saveProgress()
                            }
                    }
                }
            }
            .ignoresSafeArea()
            .onTapGesture { withAnimation { showChrome.toggle() } }

        case .leftToRight, .rightToLeft:
            TabView(selection: $currentPage) {
                ForEach(pages) { page in
                    ZoomablePageView(page: page)
                        .tag(page.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .environment(\.layoutDirection, store.preferences.readingMode == .rightToLeft ? .rightToLeft : .leftToRight)
            .ignoresSafeArea()
            .onTapGesture { withAnimation { showChrome.toggle() } }
            .onChange(of: currentPage) { _, _ in
                saveProgress()
            }
        }
    }

    @ViewBuilder
    private func pageView(_ page: ReaderPageSource, fitWidth: Bool) -> some View {
        switch page {
        case .localData(_, let data):
            if let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: fitWidth ? .infinity : nil)
            }
        case .remote(_, let url, let headers, let transform):
            ComicRemoteImage(url: url, headers: headers, imageTransform: transform, fitWidth: fitWidth)
        }
    }

    private var chromeOverlay: some View {
        @Bindable var prefs = store.preferences
        return VStack {
            HStack {
                Button {
                    saveProgress()
                    dismiss()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(8)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(request.media.title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(currentChapter.name)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.8))
                        .lineLimit(1)
                }

                Spacer()

                Menu {
                    Picker("Reading Mode", selection: $prefs.readingMode) {
                        ForEach(ReadingMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    Picker("Background", selection: $prefs.readerBackground) {
                        ForEach(ReaderBackground.allCases) { bg in
                            Text(bg.displayName).tag(bg)
                        }
                    }
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .foregroundStyle(.white)
                        .padding(8)
                }
            }
            .padding(.horizontal)
            .padding(.top, 8)
            .background(Color.black.opacity(0.76))

            Spacer()

            VStack(spacing: 8) {
                HStack(spacing: 12) {
                    Button {
                        if let prev = previousChapter {
                            saveProgress()
                            currentChapter = prev
                            currentPage = 0
                        }
                    } label: {
                        Image(systemName: "backward.end.fill")
                            .foregroundStyle(previousChapter == nil ? .white.opacity(0.35) : .white)
                    }
                    .disabled(previousChapter == nil)

                    Text("\(min(currentPage + 1, max(pages.count, 1)))")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.white)

                    Slider(
                        value: Binding(
                            get: { Double(currentPage) },
                            set: { currentPage = Int($0.rounded()) }
                        ),
                        in: 0...Double(max(pages.count - 1, 1)),
                        step: 1
                    )
                    .tint(MiyomiTheme.accent)

                    Text("\(pages.count)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.white)

                    Button {
                        if let next = nextChapter {
                            saveProgress()
                            currentChapter = next
                            currentPage = 0
                        }
                    } label: {
                        Image(systemName: "forward.end.fill")
                            .foregroundStyle(nextChapter == nil ? .white.opacity(0.35) : .white)
                    }
                    .disabled(nextChapter == nil)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 14)
            .background(Color.black.opacity(0.78))
        }
    }

    private func loadPages(for chapter: ChapterItem) async {
        isLoading = true
        errorMessage = nil
        pages = []
        defer { isLoading = false }

        do {
            if let archivePath = chapter.localArchivePath,
               FileManager.default.fileExists(atPath: archivePath) {
                let archiveURL = URL(fileURLWithPath: archivePath)
                let entries = try CBZReader.listImageEntries(in: archiveURL)
                var loaded: [ReaderPageSource] = []
                for (index, entry) in entries.enumerated() {
                    let data = try CBZReader.extractImageData(from: archiveURL, entry: entry)
                    loaded.append(.localData(id: index, data: data))
                }
                pages = loaded
            } else if let ext = store.extensionByPkg(request.media.sourceId),
                      ext.installed, ext.scriptCode != nil {
                let urls = try await JSExtensionExecutor.fetchChapterPages(ext: ext, chapterUrl: chapter.url, mangaUrl: request.media.url)
                pages = urls.enumerated().map {
                    .remote(id: $0.offset, url: $0.element.url, headers: $0.element.headers, imageTransform: $0.element.imageTransform)
                }
            } else {
                errorMessage = "Source extension is not installed and no local CBZ archive exists."
            }
            currentPage = min(currentPage, max(0, pages.count - 1))
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func saveProgress() {
        guard !pages.isEmpty else { return }
        store.saveComicProgress(chapterId: currentChapter.id, page: currentPage, totalPages: pages.count)
    }
}

private struct ZoomablePageView: View {
    let page: ReaderPageSource
    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0

    var body: some View {
        Group {
            switch page {
            case .localData(_, let data):
                if let image = UIImage(data: data) {
                    Image(uiImage: image).resizable().scaledToFit()
                }
            case .remote(_, let url, let headers, let transform):
                ComicRemoteImage(url: url, headers: headers, imageTransform: transform, fitWidth: true)
            }
        }
        .scaleEffect(scale)
        .gesture(
            MagnificationGesture()
                .onChanged { value in
                    scale = max(1.0, min(4.0, lastScale * value))
                }
                .onEnded { _ in
                    lastScale = scale
                }
        )
        .onTapGesture(count: 2) {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                scale = scale > 1.2 ? 1.0 : 2.2
                lastScale = scale
            }
        }
    }
}
