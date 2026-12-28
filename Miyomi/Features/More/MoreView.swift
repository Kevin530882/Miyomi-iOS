import SwiftUI

struct MoreView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @State private var jsCheckResult: String?

    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    var body: some View {
        @Bindable var prefs = store.preferences
        NavigationStack {
            List {
                Section {
                    HStack {
                        Spacer()
                        VStack(spacing: 8) {
                            MiyomiLogoView(height: 54)
                            Text("Miyomi")
                                .font(.title3.weight(.bold))
                        }
                        Spacer()
                    }
                    .padding(.vertical, 8)
                    .listRowBackground(Color.clear)
                }

                Section {
                    Toggle(isOn: $prefs.incognitoMode) {
                        Label("Incognito Mode", systemImage: "eyeglasses")
                    }
                    .tint(MiyomiTheme.adaptiveAccent(for: colorScheme))
                } footer: {
                    Text("Pauses reading/watching history and progress updates while enabled.")
                }

                Section("Library & Data") {
                    NavigationLink {
                        HistoryView()
                    } label: {
                        Label("History", systemImage: "clock")
                    }
                    NavigationLink {
                        DownloadsView()
                    } label: {
                        HStack {
                            Label("Downloads", systemImage: "arrow.down.circle")
                            Spacer()
                            let active = store.downloads.records.filter { $0.state == .downloading || $0.state == .queued }.count
                            if active > 0 {
                                StatusTag(text: "\(active)", tint: MiyomiTheme.adaptiveAccent(for: colorScheme))
                            }
                        }
                    }
                    NavigationLink {
                        CategoriesView()
                    } label: {
                        Label("Categories", systemImage: "folder")
                    }
                    NavigationLink {
                        BackupView()
                    } label: {
                        Label("Backup & Restore", systemImage: "externaldrive")
                    }
                }

                Section("Tracking & Settings") {
                    NavigationLink {
                        TrackersView()
                    } label: {
                        Label("Trackers", systemImage: "arrow.triangle.2.circlepath")
                    }
                    NavigationLink {
                        SettingsView()
                    } label: {
                        Label("Settings", systemImage: "gearshape")
                    }
                    NavigationLink {
                        AboutView()
                    } label: {
                        HStack {
                            Label("About", systemImage: "info.circle")
                            Spacer()
                            Text(appVersion)
                                .foregroundStyle(.secondary)
                                .font(.caption)
                        }
                    }
                }

                Section("Diagnostics") {
                    Button {
                        runJSSmokeTest()
                    } label: {
                        Label("Test JavaScriptCore Runtime", systemImage: "terminal")
                    }
                    if let jsCheckResult {
                        Text(jsCheckResult)
                            .font(.footnote.monospaced())
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .contentMargins(.bottom, MiyomiTheme.floatingTabBarClearance, for: .scrollContent)
            .navigationTitle("More")
        }
    }

    private func runJSSmokeTest() {
        do {
            let runtime = try JSRuntime()
            let value = try runtime.evaluate("'JavaScriptCore OK (' + (21 * 2) + ')'")
            jsCheckResult = value?.toString() ?? "Empty result"
        } catch {
            jsCheckResult = "Error: \(error.localizedDescription)"
        }
    }
}
