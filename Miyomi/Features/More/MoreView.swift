import SwiftUI

struct MoreView: View {
    @State private var jsCheckResult: String?

    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Library & Data") {
                    Label("History", systemImage: "clock")
                    Label("Downloads", systemImage: "arrow.down.circle")
                    Label("Backup & Restore", systemImage: "externaldrive")
                }

                Section("Tracking") {
                    Label("AniList", systemImage: "list.star")
                    Label("MyAnimeList", systemImage: "list.bullet.rectangle")
                    Label("Shikimori", systemImage: "sparkles")
                }

                Section("Developer Check") {
                    Button {
                        runJSSmokeTest()
                    } label: {
                        Label("Test JavaScriptCore Runtime", systemImage: "terminal")
                    }

                    if let jsCheckResult {
                        Text(jsCheckResult)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("About") {
                    HStack {
                        Text("Miyomi iOS")
                        Spacer()
                        Text(appVersion)
                            .foregroundStyle(.secondary)
                    }
                }
            }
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
