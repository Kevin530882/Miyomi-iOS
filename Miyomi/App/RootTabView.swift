import SwiftUI

enum AppTab: String, CaseIterable, Identifiable, Hashable {
    case videos
    case comics
    case updates
    case browse
    case more

    var id: String { rawValue }

    var title: String {
        switch self {
        case .videos: return "Videos"
        case .comics: return "Comics"
        case .updates: return "Updates"
        case .browse: return "Browse"
        case .more: return "More"
        }
    }

    var systemImage: String {
        switch self {
        case .videos: return "play.rectangle"
        case .comics: return "books.vertical"
        case .updates: return "bell"
        case .browse: return "safari"
        case .more: return "ellipsis"
        }
    }

    var selectedSystemImage: String {
        switch self {
        case .videos: return "play.rectangle.fill"
        case .comics: return "books.vertical.fill"
        case .updates: return "bell.fill"
        case .browse: return "safari.fill"
        case .more: return "ellipsis"
        }
    }
}

struct RootTabView: View {
    @Environment(AppStore.self) private var store
    @State private var selectedTab: AppTab = .videos

    private var badges: [AppTab: Int] {
        [
            .updates: store.unseenVideoUpdates + store.unseenComicUpdates,
            .browse: store.eligibleExtensionUpdatesCount()
        ]
    }

    var body: some View {
        @Bindable var appStore = store
        ZStack(alignment: .bottom) {
            Group {
                switch selectedTab {
                case .videos:
                    VideosHomeView()
                case .comics:
                    ComicsLibraryView()
                case .updates:
                    UpdatesView()
                case .browse:
                    BrowseView()
                case .more:
                    MoreView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            FloatingGlassTabBar(selectedTab: $selectedTab, badges: badges)
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .fullScreenCover(item: $appStore.activePlayback) { request in
            VideoPlayerView(request: request)
        }
        .fullScreenCover(item: $appStore.activeReader) { request in
            ComicReaderView(request: request)
        }
    }
}
