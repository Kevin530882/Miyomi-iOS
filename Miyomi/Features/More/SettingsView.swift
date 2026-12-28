import SwiftUI

struct SettingsView: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        @Bindable var prefs = store.preferences
        Form {
            Section("Appearance") {
                Picker("Theme", selection: $prefs.themeMode) {
                    ForEach(ThemeMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
            }

            Section("Video Player") {
                Stepper("Double-tap rewind: \(prefs.rewindSeconds)s", value: $prefs.rewindSeconds, in: 3...30)
                Stepper("Double-tap forward: \(prefs.forwardSeconds)s", value: $prefs.forwardSeconds, in: 5...60, step: 5)
                Toggle("Auto-play next episode", isOn: $prefs.autoPlayNextEpisode)
                Picker("Default speed", selection: $prefs.defaultPlaybackSpeed) {
                    ForEach([0.5, 0.75, 1.0, 1.25, 1.5, 2.0], id: \.self) { speed in
                        Text("\(String(format: "%.2g", speed))x").tag(speed)
                    }
                }
                HStack {
                    Text("Mark watched at")
                    Spacer()
                    Text("\(Int((prefs.completionThreshold * 100).rounded()))%")
                        .foregroundStyle(.secondary)
                }
                Slider(value: $prefs.completionThreshold, in: 0.7...0.98, step: 0.02)
                    .tint(MiyomiTheme.accent)
            }

            Section("Comic Reader") {
                Picker("Reading mode", selection: $prefs.readingMode) {
                    ForEach(ReadingMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                Picker("Background", selection: $prefs.readerBackground) {
                    ForEach(ReaderBackground.allCases) { bg in
                        Text(bg.displayName).tag(bg)
                    }
                }
                Toggle("Keep screen awake", isOn: $prefs.keepScreenOn)
            }

            Section("Browse & Security") {
                Toggle("Show 18+ extensions", isOn: $prefs.showNSFW)
                Toggle("App Lock (Face ID / Passcode)", isOn: $prefs.appLockEnabled)
                Toggle("Wi-Fi only downloads", isOn: $prefs.wifiOnlyDownloads)
            }
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
    }
}
