import SwiftUI

struct MoreView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.miyomiPalette) private var palette

    private var activeDownloadsCount: Int {
        store.downloads.records.filter { $0.state == .downloading || $0.state == .queued }.count
    }

    var body: some View {
        @Bindable var prefs = store.preferences
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 0) {
                    // Android LogoHeader
                    VStack(spacing: 0) {
                        MiyomiLogoView(height: 54)
                            .padding(.vertical, 32)
                        divider
                    }

                    // Incognito mode row
                    HStack(spacing: 16) {
                        Image(systemName: "eyeglasses")
                            .font(.system(size: 20))
                            .foregroundStyle(palette.primary)
                            .frame(width: 28)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Incognito mode")
                                .font(.body)
                                .foregroundStyle(palette.onSurface)
                            Text("Pauses reading & watch history")
                                .font(.caption)
                                .foregroundStyle(palette.onSurfaceVariant)
                        }

                        Spacer()

                        Toggle("", isOn: $prefs.incognitoMode)
                            .labelsHidden()
                            .tint(palette.primary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)

                    divider

                    NavigationLink {
                        DownloadsView()
                    } label: {
                        moreRow(
                            title: "Download queue",
                            subtitle: activeDownloadsCount > 0 ? "\(activeDownloadsCount) pending" : nil,
                            systemImage: "arrow.down.circle"
                        )
                    }
                    .buttonStyle(.plain)

                    NavigationLink {
                        CategoriesView()
                    } label: {
                        moreRow(title: "Categories", systemImage: "tag")
                    }
                    .buttonStyle(.plain)

                    NavigationLink {
                        HistoryView()
                    } label: {
                        moreRow(title: "History", systemImage: "clock")
                    }
                    .buttonStyle(.plain)

                    NavigationLink {
                        StatsView()
                    } label: {
                        moreRow(title: "Statistics", systemImage: "chart.bar.xaxis")
                    }
                    .buttonStyle(.plain)

                    NavigationLink {
                        BackupView()
                    } label: {
                        moreRow(title: "Data and storage", systemImage: "externaldrive")
                    }
                    .buttonStyle(.plain)

                    divider

                    NavigationLink {
                        SettingsView()
                    } label: {
                        moreRow(title: "Settings", systemImage: "gearshape")
                    }
                    .buttonStyle(.plain)
                }
                .padding(.bottom, MiyomiTheme.floatingTabBarClearance + 16)
            }
            .background(palette.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private func moreRow(title: String, subtitle: String? = nil, systemImage: String) -> some View {
        HStack(spacing: 16) {
            Image(systemName: systemImage)
                .font(.system(size: 20))
                .foregroundStyle(palette.primary)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body)
                    .foregroundStyle(palette.onSurface)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(palette.onSurfaceVariant)
                }
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
        .contentShape(Rectangle())
    }

    private var divider: some View {
        Rectangle()
            .fill(palette.outlineVariant.opacity(0.45))
            .frame(height: 0.7)
    }
}
