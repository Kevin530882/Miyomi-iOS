import SwiftUI

struct AboutView: View {
    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    var body: some View {
        List {
            Section {
                HStack {
                    Spacer()
                    VStack(spacing: 10) {
                        MiyomiLogoView(height: 68)
                        Text("Miyomi for iOS")
                            .font(.title3.weight(.bold))
                        Text("Version \(appVersion)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.vertical, 12)
                .listRowBackground(Color.clear)
            }

            Section("Attribution") {
                Text("Miyomi is inspired by Mihon and Aniyomi, bringing comic reading and video playback together with a native SwiftUI iOS interface and JavaScriptCore extension support.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("Build") {
                LabeledContent("Bundle ID", value: Bundle.main.bundleIdentifier ?? "app.miyomi.ios")
                LabeledContent("UI Framework", value: "SwiftUI (iOS 17+)")
                LabeledContent("Database", value: "SQLite3 (WAL)")
                LabeledContent("Extensions", value: "JavaScriptCore")
                LabeledContent("Video Engine", value: "AVKit / AVPlayer")
            }
        }
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.inline)
    }
}
