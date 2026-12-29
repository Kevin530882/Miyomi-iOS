import Foundation
import Observation

@Observable
final class AppPreferences {
    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    var themeMode: ThemeMode {
        didSet { defaults.set(themeMode.rawValue, forKey: Keys.themeMode) }
    }
    var colorTheme: AppColorTheme {
        didSet { defaults.set(colorTheme.rawValue, forKey: Keys.colorTheme) }
    }
    var amoledDarkMode: Bool {
        didSet { defaults.set(amoledDarkMode, forKey: Keys.amoledDarkMode) }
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
    var allowInsecureJsHttp: Bool {
        didSet { defaults.set(allowInsecureJsHttp, forKey: Keys.allowInsecureJsHttp) }
    }
    var wifiOnlyDownloads: Bool {
        didSet { defaults.set(wifiOnlyDownloads, forKey: Keys.wifiOnlyDownloads) }
    }
    var keepScreenOn: Bool {
        didSet { defaults.set(keepScreenOn, forKey: Keys.keepScreenOn) }
    }

    // Player preferences (matching Miyomi Android defaults: -10s / +10s / 90%).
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
    var lastLibraryUpdateVideo: Date? {
        didSet {
            if let date = lastLibraryUpdateVideo {
                defaults.set(date.timeIntervalSince1970, forKey: Keys.lastLibraryUpdateVideo)
            } else {
                defaults.removeObject(forKey: Keys.lastLibraryUpdateVideo)
            }
        }
    }
    var lastLibraryUpdateComic: Date? {
        didSet {
            if let date = lastLibraryUpdateComic {
                defaults.set(date.timeIntervalSince1970, forKey: Keys.lastLibraryUpdateComic)
            } else {
                defaults.removeObject(forKey: Keys.lastLibraryUpdateComic)
            }
        }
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
    var lastUsedVideoSourceId: String? {
        didSet { defaults.set(lastUsedVideoSourceId, forKey: Keys.lastUsedVideoSourceId) }
    }
    var lastUsedComicSourceId: String? {
        didSet { defaults.set(lastUsedComicSourceId, forKey: Keys.lastUsedComicSourceId) }
    }

    // Android-parity display/filter/sort settings.
    var videoLibrarySettings: MediaLibraryDisplaySettings {
        didSet { persist(videoLibrarySettings, key: Keys.videoLibrarySettings) }
    }
    var comicLibrarySettings: MediaLibraryDisplaySettings {
        didSet { persist(comicLibrarySettings, key: Keys.comicLibrarySettings) }
    }
    var videoUpdatesFilters: UpdatesFilterSettings {
        didSet { persist(videoUpdatesFilters, key: Keys.videoUpdatesFilters) }
    }
    var comicUpdatesFilters: UpdatesFilterSettings {
        didSet { persist(comicUpdatesFilters, key: Keys.comicUpdatesFilters) }
    }
    var mediaNotes: [String: String] {
        didSet { persist(mediaNotes, key: Keys.mediaNotes) }
    }
    var unitFilters: [String: MediaUnitFilterSettings] {
        didSet { persist(unitFilters, key: Keys.unitFilters) }
    }

    func note(for mediaId: Int64) -> String {
        mediaNotes["\(mediaId)"] ?? ""
    }

    func setNote(_ text: String, for mediaId: Int64) {
        let key = "\(mediaId)"
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            mediaNotes.removeValue(forKey: key)
        } else {
            mediaNotes[key] = text
        }
    }

    func unitFilter(for mediaId: Int64, defaultDescending: Bool = false) -> MediaUnitFilterSettings {
        if let existing = unitFilters["\(mediaId)"] { return existing }
        var def = MediaUnitFilterSettings()
        def.descending = defaultDescending
        return def
    }

    func setUnitFilter(_ settings: MediaUnitFilterSettings, for mediaId: Int64) {
        unitFilters["\(mediaId)"] = settings
    }

    private func persist<T: Encodable>(_ value: T, key: String) {
        if let data = try? encoder.encode(value) {
            defaults.set(data, forKey: key)
        }
    }

    private static func load<T: Decodable>(_ type: T.Type, key: String, defaults: UserDefaults, decoder: JSONDecoder) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? decoder.decode(type, from: data)
    }

    private enum Keys {
        static let themeMode = "pref_theme_mode"
        static let colorTheme = "pref_color_theme"
        static let amoledDarkMode = "pref_amoled_dark_mode"
        static let incognitoMode = "pref_incognito_mode"
        static let appLockEnabled = "pref_app_lock_enabled"
        static let showNSFW = "pref_show_nsfw"
        static let allowInsecureJsHttp = "js_allow_http_sources"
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
        static let lastLibraryUpdateVideo = "pref_last_library_update_video"
        static let lastLibraryUpdateComic = "pref_last_library_update_comic"
        static let globalSearchPinnedOnly = "pref_global_search_pinned_only"
        static let globalSearchHasResultsOnly = "pref_global_search_has_results_only"
        static let selectedVideoSourceId = "pref_selected_video_source_id"
        static let lastUsedVideoSourceId = "pref_last_used_video_source_id"
        static let lastUsedComicSourceId = "pref_last_used_comic_source_id"
        static let videoLibrarySettings = "pref_video_library_settings"
        static let comicLibrarySettings = "pref_comic_library_settings"
        static let videoUpdatesFilters = "pref_video_updates_filters"
        static let comicUpdatesFilters = "pref_comic_updates_filters"
        static let mediaNotes = "pref_media_notes"
        static let unitFilters = "pref_unit_filters"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let dec = JSONDecoder()
        self.themeMode = ThemeMode(rawValue: defaults.string(forKey: Keys.themeMode) ?? "") ?? .system
        self.colorTheme = AppColorTheme(rawValue: defaults.string(forKey: Keys.colorTheme) ?? "") ?? .default
        self.amoledDarkMode = defaults.bool(forKey: Keys.amoledDarkMode)
        self.incognitoMode = defaults.bool(forKey: Keys.incognitoMode)
        self.appLockEnabled = defaults.bool(forKey: Keys.appLockEnabled)
        self.showNSFW = defaults.bool(forKey: Keys.showNSFW)
        self.allowInsecureJsHttp = defaults.bool(forKey: Keys.allowInsecureJsHttp)
        self.wifiOnlyDownloads = defaults.object(forKey: Keys.wifiOnlyDownloads) as? Bool ?? false
        self.keepScreenOn = defaults.object(forKey: Keys.keepScreenOn) as? Bool ?? true
        self.rewindSeconds = defaults.object(forKey: Keys.rewindSeconds) as? Int ?? 10
        self.forwardSeconds = defaults.object(forKey: Keys.forwardSeconds) as? Int ?? 10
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
        self.lastLibraryUpdateVideo = (defaults.object(forKey: Keys.lastLibraryUpdateVideo) as? Double).map(Date.init(timeIntervalSince1970:))
        self.lastLibraryUpdateComic = (defaults.object(forKey: Keys.lastLibraryUpdateComic) as? Double).map(Date.init(timeIntervalSince1970:))

        self.globalSearchPinnedOnly = defaults.bool(forKey: Keys.globalSearchPinnedOnly)
        self.globalSearchHasResultsOnly = defaults.bool(forKey: Keys.globalSearchHasResultsOnly)
        self.selectedVideoSourceId = defaults.string(forKey: Keys.selectedVideoSourceId)
        self.lastUsedVideoSourceId = defaults.string(forKey: Keys.lastUsedVideoSourceId)
        self.lastUsedComicSourceId = defaults.string(forKey: Keys.lastUsedComicSourceId)

        self.videoLibrarySettings = Self.load(MediaLibraryDisplaySettings.self, key: Keys.videoLibrarySettings, defaults: defaults, decoder: dec) ?? MediaLibraryDisplaySettings()
        self.comicLibrarySettings = Self.load(MediaLibraryDisplaySettings.self, key: Keys.comicLibrarySettings, defaults: defaults, decoder: dec) ?? MediaLibraryDisplaySettings()
        self.videoUpdatesFilters = Self.load(UpdatesFilterSettings.self, key: Keys.videoUpdatesFilters, defaults: defaults, decoder: dec) ?? UpdatesFilterSettings()
        self.comicUpdatesFilters = Self.load(UpdatesFilterSettings.self, key: Keys.comicUpdatesFilters, defaults: defaults, decoder: dec) ?? UpdatesFilterSettings()
        self.mediaNotes = Self.load([String: String].self, key: Keys.mediaNotes, defaults: defaults, decoder: dec) ?? [:]
        self.unitFilters = Self.load([String: MediaUnitFilterSettings].self, key: Keys.unitFilters, defaults: defaults, decoder: dec) ?? [:]
    }
}
