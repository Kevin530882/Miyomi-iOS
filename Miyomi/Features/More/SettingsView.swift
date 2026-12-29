import SwiftUI

/// Settings hub matching Android SettingsMainScreen.kt.
struct SettingsView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.miyomiPalette) private var palette

    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.2.0"
        return "Miyomi \(version)"
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                NavigationLink { AppearanceSettingsView() } label: {
                    settingsRow(title: "Appearance", subtitle: "Theme, color scheme & AMOLED", icon: "paintpalette")
                }
                .buttonStyle(.plain)

                NavigationLink { PlayerSettingsView() } label: {
                    settingsRow(title: "Player", subtitle: "Seek intervals, speed & completion", icon: "play.rectangle")
                }
                .buttonStyle(.plain)

                NavigationLink { ReaderSettingsView() } label: {
                    settingsRow(title: "Reader", subtitle: "Reading mode, background & display", icon: "book")
                }
                .buttonStyle(.plain)

                NavigationLink { DownloadsSettingsView() } label: {
                    settingsRow(title: "Downloads", subtitle: "Network & offline storage", icon: "arrow.down.circle")
                }
                .buttonStyle(.plain)

                NavigationLink { TrackersView() } label: {
                    settingsRow(title: "Tracking", subtitle: "AniList, MyAnimeList & Shikimori", icon: "arrow.triangle.2.circlepath")
                }
                .buttonStyle(.plain)

                NavigationLink { BrowseSettingsView() } label: {
                    settingsRow(title: "Browse", subtitle: "Extensions & NSFW visibility", icon: "safari")
                }
                .buttonStyle(.plain)

                NavigationLink { BackupView() } label: {
                    settingsRow(title: "Data and storage", subtitle: "Backups & restore", icon: "externaldrive")
                }
                .buttonStyle(.plain)

                NavigationLink { CloudSyncSettingsView() } label: {
                    settingsRow(title: "Google Drive sync", subtitle: "Apps Script bridge & automatic sync", icon: "icloud")
                }
                .buttonStyle(.plain)

                NavigationLink { SecuritySettingsView() } label: {
                    settingsRow(title: "Security and privacy", subtitle: "App lock & incognito", icon: "lock.shield")
                }
                .buttonStyle(.plain)

                NavigationLink { AdvancedSettingsView() } label: {
                    settingsRow(title: "Advanced", subtitle: "Diagnostics & JS runtime", icon: "chevron.left.forwardslash.chevron.right")
                }
                .buttonStyle(.plain)

                NavigationLink { AboutView() } label: {
                    settingsRow(title: "About", subtitle: appVersion, icon: "info.circle")
                }
                .buttonStyle(.plain)
            }
            .padding(.vertical, 4)
        }
        .background(palette.background.ignoresSafeArea())
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func settingsRow(title: String, subtitle: String, icon: String) -> some View {
        HStack(spacing: 18) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundStyle(palette.primary)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body)
                    .foregroundStyle(palette.onSurface)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(palette.onSurfaceVariant)
            }
            Spacer()
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 15)
        .contentShape(Rectangle())
    }
}

private struct CloudSyncSettingsView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.miyomiPalette) private var palette
    @State private var writeKey = ""

    var body: some View {
        @Bindable var sync = store.cloudSync
        Form {
            Section("Apps Script bridge") {
                TextField("Deployed /exec URL", text: $sync.endpoint)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField("Write key", text: $writeKey)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            Section {
                Toggle("Automatic sync", isOn: $sync.automaticSync)
                Button {
                    sync.setWriteKey(writeKey)
                    Task { await sync.syncNow() }
                } label: {
                    HStack {
                        Text("Sync now")
                        Spacer()
                        if sync.isSyncing { ProgressView() }
                    }
                }
                .disabled(sync.isSyncing)
            }
            if let last = sync.lastSuccess {
                Section("Status") {
                    Text("Last success: \(last.formatted(date: .abbreviated, time: .shortened))")
                }
            }
            if let error = sync.statusError {
                Section {
                    Text(error).foregroundStyle(.red)
                }
            }
            Section("Hosted setup") {
                Text("Public Drive folders do not accept app uploads. The folder owner must deploy Apps Script and authorize Drive.")
                    .font(.footnote)
                    .foregroundStyle(palette.onSurfaceVariant)
            }
        }
        .onAppear { writeKey = sync.writeKey() }
        .navigationTitle("Google Drive sync")
    }
}

private struct AppearanceSettingsView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.miyomiPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        @Bindable var prefs = store.preferences
        Form {
            Section("Dark theme") {
                Picker("Mode", selection: $prefs.themeMode) {
                    ForEach(ThemeMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                Toggle("Pure black dark mode", isOn: $prefs.amoledDarkMode)
                    .tint(palette.primary)
            }

            Section("App theme") {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(AppColorTheme.allCases) { theme in
                            let preview = MiyomiTheme.palette(
                                for: colorScheme,
                                theme: theme,
                                amoled: prefs.amoledDarkMode
                            )
                            let selected = prefs.colorTheme == theme
                            Button {
                                prefs.colorTheme = theme
                            } label: {
                                VStack(spacing: 6) {
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(preview.background)
                                        .frame(width: 72, height: 108)
                                        .overlay(alignment: .topLeading) {
                                            RoundedRectangle(cornerRadius: 4)
                                                .fill(preview.primary)
                                                .frame(width: 28, height: 10)
                                                .padding(8)
                                        }
                                        .overlay(alignment: .bottom) {
                                            RoundedRectangle(cornerRadius: 6)
                                                .fill(preview.surfaceContainer)
                                                .frame(height: 22)
                                                .overlay(
                                                    Circle()
                                                        .fill(preview.primary)
                                                        .frame(width: 8, height: 8)
                                                )
                                                .padding(6)
                                        }
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .strokeBorder(selected ? preview.primary : palette.outlineVariant, lineWidth: selected ? 2.5 : 1)
                                        )
                                    Text(theme.displayName)
                                        .font(.caption2.weight(selected ? .bold : .regular))
                                        .foregroundStyle(selected ? palette.primary : palette.onSurfaceVariant)
                                        .lineLimit(1)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(palette.background.ignoresSafeArea())
        .navigationTitle("Appearance")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct PlayerSettingsView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.miyomiPalette) private var palette

    var body: some View {
        @Bindable var prefs = store.preferences
        Form {
            Section("Gestures & seek") {
                Stepper("Double-tap rewind: \(prefs.rewindSeconds)s", value: $prefs.rewindSeconds, in: 5...30)
                Stepper("Double-tap forward: \(prefs.forwardSeconds)s", value: $prefs.forwardSeconds, in: 5...60, step: 5)
            }
            Section("Playback") {
                Toggle("Auto-play next episode", isOn: $prefs.autoPlayNextEpisode)
                    .tint(palette.primary)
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
                    .tint(palette.primary)
            }
        }
        .scrollContentBackground(.hidden)
        .background(palette.background.ignoresSafeArea())
        .navigationTitle("Player")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct ReaderSettingsView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.miyomiPalette) private var palette

    var body: some View {
        @Bindable var prefs = store.preferences
        Form {
            Picker("Reading mode", selection: $prefs.readingMode) {
                ForEach(ReadingMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
            Picker("Background color", selection: $prefs.readerBackground) {
                ForEach(ReaderBackground.allCases) { bg in
                    Text(bg.displayName).tag(bg)
                }
            }
            Toggle("Keep screen awake", isOn: $prefs.keepScreenOn)
                .tint(palette.primary)
        }
        .scrollContentBackground(.hidden)
        .background(palette.background.ignoresSafeArea())
        .navigationTitle("Reader")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct DownloadsSettingsView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.miyomiPalette) private var palette

    var body: some View {
        @Bindable var prefs = store.preferences
        Form {
            Toggle("Only on Wi-Fi", isOn: $prefs.wifiOnlyDownloads)
                .tint(palette.primary)
        }
        .scrollContentBackground(.hidden)
        .background(palette.background.ignoresSafeArea())
        .navigationTitle("Downloads")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct BrowseSettingsView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.miyomiPalette) private var palette

    var body: some View {
        @Bindable var prefs = store.preferences
        Form {
            Toggle("Show 18+ sources & extensions", isOn: $prefs.showNSFW)
                .tint(palette.primary)
            Toggle(isOn: $prefs.allowInsecureJsHttp) {
                VStack(alignment: .leading) {
                    Text("Allow HTTP source requests")
                    Text("Allow JavaScript sources to use unencrypted HTTP. Only enable for sources you trust.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .tint(palette.primary)
        }
        .scrollContentBackground(.hidden)
        .background(palette.background.ignoresSafeArea())
        .navigationTitle("Browse")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct SecuritySettingsView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.miyomiPalette) private var palette

    var body: some View {
        @Bindable var prefs = store.preferences
        Form {
            Toggle("App lock (Face ID / Passcode)", isOn: $prefs.appLockEnabled)
                .tint(palette.primary)
            Toggle("Incognito mode", isOn: $prefs.incognitoMode)
                .tint(palette.primary)
        }
        .scrollContentBackground(.hidden)
        .background(palette.background.ignoresSafeArea())
        .navigationTitle("Security and privacy")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct AdvancedSettingsView: View {
    @Environment(\.miyomiPalette) private var palette
    @State private var jsCheckResult: String?

    var body: some View {
        Form {
            Section("Diagnostics") {
                Button("Test JavaScriptCore Runtime") {
                    do {
                        let runtime = try JSRuntime()
                        let value = try runtime.evaluate("'JavaScriptCore OK (' + (21 * 2) + ')'")
                        jsCheckResult = value?.toString() ?? "Empty result"
                    } catch {
                        jsCheckResult = "Error: \(error.localizedDescription)"
                    }
                }
                if let jsCheckResult {
                    Text(jsCheckResult)
                        .font(.footnote.monospaced())
                        .foregroundStyle(.secondary)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(palette.background.ignoresSafeArea())
        .navigationTitle("Advanced")
        .navigationBarTitleDisplayMode(.inline)
    }
}
