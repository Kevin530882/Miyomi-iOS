import SwiftUI

enum AppTab: Hashable {
    case videos
    case comics
    case updates
    case browse
    case more
}

struct RootTabView: View {
    @State private var selectedTab: AppTab = .videos

    var body: some View {
        TabView(selection: $selectedTab) {
            VideosHomeView()
                .tabItem {
                    Label("Videos", systemImage: "play.rectangle.fill")
                }
                .tag(AppTab.videos)

            ComicsLibraryView()
                .tabItem {
                    Label("Comics", systemImage: "books.vertical.fill")
                }
                .tag(AppTab.comics)

            UpdatesView()
                .tabItem {
                    Label("Updates", systemImage: "bell.fill")
                }
                .tag(AppTab.updates)

            BrowseView()
                .tabItem {
                    Label("Browse", systemImage: "safari.fill")
                }
                .tag(AppTab.browse)

            MoreView()
                .tabItem {
                    Label("More", systemImage: "ellipsis")
                }
                .tag(AppTab.more)
        }
        .tint(MiyomiTheme.accent)
    }
}
