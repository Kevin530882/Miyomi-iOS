import Foundation
import Observation

@Observable
final class AppPreferences {
    private let defaults: UserDefaults

    var themeMode: ThemeMode {
        didSet { defaults.set(themeMode.rawValue, forKey: Keys.themeMode) }
    }
    var incognitoMode: Bool {
        didSet { defaults.set(incognitoMode, forKey: Keys.incognitoMode) }
    }
    var appLockEnabled: Bool {
        didSet { defaults.set(appLockEnabled, forKey: Keys.appLockEnabled) }
    }
    var showNSFW: Bool {
        didSet { defaults.set(showNSFW, forKey: Keys.showNSFW) }
    }
    var wifiOnlyDownloads: Bool {
        didSet { defaults.set(wifiOnlyDownloads, forKey: Keys.wifiOnlyDownloads) }
    }
    var keepScreenOn: Bool {
        didSet { defaults.set(keepScreenOn, forKey: Keys.keepScreenOn) }
    }

    // Player preferences (matching Miyomi Android defaults: -5s / +15s / 90%).
    var rewindSeconds: Int {
        didSet { defaults.set(rewindSeconds, forKey: Keys.rewindSeconds) }
    }
    var forwardSeconds: Int {
        didSet { defaults.set(forwardSeconds, forKey: Keys.forwardSeconds) }
    }
    var completionThreshold: Double {
        didSet { defaults.set(completionThreshold, forKey: Keys.completionThreshold) }
    }
    var autoPlayNextEpisode: Bool {
        didSet { defaults.set(autoPlayNextEpisode, forKey: Keys.autoPlayNextEpisode) }
    }
    var defaultPlaybackSpeed: Double {
        didSet { defaults.set(defaultPlaybackSpeed, forKey: Keys.defaultPlaybackSpeed) }
    }

    // Reader preferences.
    var readingMode: ReadingMode {
        didSet { defaults.set(readingMode.rawValue, forKey: Keys.readingMode) }
    }
    var readerBackground: ReaderBackground {
        didSet { defaults.set(readerBackground.rawValue, forKey: Keys.readerBackground) }
    }

    // Per-tab unseen Updates timestamps (Round 4 section 15.6).
    var lastSeenVideoUpdates: Date {
        didSet { defaults.set(lastSeenVideoUpdates.timeIntervalSince1970, forKey: Keys.lastSeenVideoUpdates) }
    }
    var lastSeenComicUpdates: Date {
        didSet { defaults.set(lastSeenComicUpdates.timeIntervalSince1970, forKey: Keys.lastSeenComicUpdates) }
    }

    // Global Search persisted filter state (Round 5 section 16.3).
    var globalSearchPinnedOnly: Bool {
        didSet { defaults.set(globalSearchPinnedOnly, forKey: Keys.globalSearchPinnedOnly) }
    }
    var globalSearchHasResultsOnly: Bool {
        didSet { defaults.set(globalSearchHasResultsOnly, forKey: Keys.globalSearchHasResultsOnly) }
    }

    // Selected active home video source.
    var selectedVideoSourceId: String? {
        didSet { defaults.set(selectedVideoSourceId, forKey: Keys.selectedVideoSourceId) }
    }

    private enum Keys {
        static let themeMode = "pref_theme_mode"
        static let incognitoMode = "pref_incognito_mode"
        static let appLockEnabled = "pref_app_lock_enabled"
        static let showNSFW = "pref_show_nsfw"
        static let wifiOnlyDownloads = "pref_wifi_only_downloads"
        static let keepScreenOn = "pref_keep_screen_on"
        static let rewindSeconds = "pref_rewind_seconds"
        static let forwardSeconds = "pref_forward_seconds"
        static let completionThreshold = "pref_completion_threshold"
        static let autoPlayNextEpisode = "pref_autoplay_next"
        static let defaultPlaybackSpeed = "pref_playback_speed"
        static let readingMode = "pref_reading_mode"
        static let readerBackground = "pref_reader_background"
        static let lastSeenVideoUpdates = "pref_last_seen_video_updates"
        static let lastSeenComicUpdates = "pref_last_seen_comic_updates"
        static let globalSearchPinnedOnly = "pref_global_search_pinned_only"
        static let globalSearchHasResultsOnly = "pref_global_search_has_results_only"
        static let selectedVideoSourceId = "pref_selected_video_source_id"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.themeMode = ThemeMode(rawValue: defaults.string(forKey: Keys.themeMode) ?? "") ?? .system
        self.incognitoMode = defaults.bool(forKey: Keys.incognitoMode)
        self.appLockEnabled = defaults.bool(forKey: Keys.appLockEnabled)
        self.showNSFW = defaults.bool(forKey: Keys.showNSFW)
        self.wifiOnlyDownloads = defaults.object(forKey: Keys.wifiOnlyDownloads) as? Bool ?? false
        self.keepScreenOn = defaults.object(forKey: Keys.keepScreenOn) as? Bool ?? true
        self.rewindSeconds = defaults.object(forKey: Keys.rewindSeconds) as? Int ?? 5
        self.forwardSeconds = defaults.object(forKey: Keys.forwardSeconds) as? Int ?? 15
        self.completionThreshold = defaults.object(forKey: Keys.completionThreshold) as? Double ?? 0.90
        self.autoPlayNextEpisode = defaults.object(forKey: Keys.autoPlayNextEpisode) as? Bool ?? true
        self.defaultPlaybackSpeed = defaults.object(forKey: Keys.defaultPlaybackSpeed) as? Double ?? 1.0
        self.readingMode = ReadingMode(rawValue: defaults.string(forKey: Keys.readingMode) ?? "") ?? .vertical
        self.readerBackground = ReaderBackground(rawValue: defaults.string(forKey: Keys.readerBackground) ?? "") ?? .black

        let now = Date().timeIntervalSince1970
        let vSeen = defaults.object(forKey: Keys.lastSeenVideoUpdates) as? Double ?? now
        let cSeen = defaults.object(forKey: Keys.lastSeenComicUpdates) as? Double ?? now
        self.lastSeenVideoUpdates = Date(timeIntervalSince1970: vSeen)
        self.lastSeenComicUpdates = Date(timeIntervalSince1970: cSeen)
        if defaults.object(forKey: Keys.lastSeenVideoUpdates) == nil {
            defaults.set(vSeen, forKey: Keys.lastSeenVideoUpdates)
        }
        if defaults.object(forKey: Keys.lastSeenComicUpdates) == nil {
            defaults.set(cSeen, forKey: Keys.lastSeenComicUpdates)
        }

        self.globalSearchPinnedOnly = defaults.bool(forKey: Keys.globalSearchPinnedOnly)
        self.globalSearchHasResultsOnly = defaults.bool(forKey: Keys.globalSearchHasResultsOnly)
        self.selectedVideoSourceId = defaults.string(forKey: Keys.selectedVideoSourceId)
    }
}
