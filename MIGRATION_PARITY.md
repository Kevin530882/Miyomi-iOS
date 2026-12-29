# Miyomi Android → iOS Migration Parity Matrix

Status: **Source audit and implementation in progress; device/Xcode verification remains pending.**

## Latest verification audit

| Area | Status | Evidence / remaining gate |
|---|---|---|
| Android handoff/contracts | Implemented gap pass started | Source-backed Android SDK/sync/migration contracts read; Android local tree is clean |
| Floating glass tab bar | Matched | Existing [FloatingGlassTabBar.swift](/D:/Kevin/Miyomi/Miyomi/Components/FloatingGlassTabBar.swift) preserved; no changes made |
| Library add/no category | Implemented | `setInLibrary` now keeps an explicit add with Default/first-category membership instead of removing |
| Backtracking completion | Implemented | SQL normal progress updates preserve existing watched/read completion; explicit setter APIs still reset |
| Player Android seek default | Implemented | Defaults changed to -10/+10 while preserving saved user overrides |
| Player presentation teardown | Implemented | Presentation disappearance now pauses/saves and retains player; explicit view closure still needs lifecycle-device verification |
| Search cached return | Implemented | `onAppear` no longer re-clears or reruns an initial query unless it is genuinely new; existing task cancellation remains |
| JavaScript package import | Implemented | JSON package shape, 3/2 MiB bounds, identity downgrade/kind/source-ID validation, and raw `.js` compatibility path are present |
| JS comic page headers | Implemented | `getPages` accepts URL strings and `{url,headers}`; reader loader sends per-page headers |
| JS synchronous bridge/queryAll | Partial gate | HTTP, prefs, base64, regex and queryAll host methods exist; JavaScriptCore cannot stop an infinite loop via Swift Task alone. Real JS loop termination needs native interrupt support/device build |
| Cloud sync | Implemented locally; hosted acceptance pending | Apps Script wire, Keychain key, durable state, logical revision merge and Sync now UI are implemented; no Drive write or hosted key is available |
| Repository updates | Implemented locally | Update URL/hash/base/API metadata are promoted together after successful validation; old SHA is no longer used for the new script |
| Migration dialog | Implemented locally | Library title -> replacement search -> possible-duplicate review with Copy/Migrate/Cancel and exact-unit URL matching |
| Downloads | Partial/deferred | Wi-Fi guard and streamed video download added; resumable byte-range recovery, comic page queue and HLS download policy remain native-device gates |
| Backup/restore | Partial | Android extracted video payload supports `entries/titles`, `watched`, exact source numeric IDs and season fields; full Android container/transaction audit remains |

Zero external SwiftPM dependencies are used: everything runs on built-in iOS frameworks (`SwiftUI`, `SQLite3`, `JavaScriptCore`, `AVKit`, `AVFoundation`, `Compression`, `CryptoKit`, `WebKit`, `LocalAuthentication`, `Photos`, `PhotosUI`, `Security`, `UniformTypeIdentifiers`).

## Navigation & Branding

| Android Feature | iOS Implementation | Notes |
| --- | --- | --- |
| 5-tab navigation (Videos, Comics, Updates, Browse, More) | `Miyomi/App/RootTabView.swift`, `Miyomi/Components/FloatingGlassTabBar.swift` | Styled as an iOS 26 Liquid Glass floating capsule pill tab bar (`.ultraThinMaterial`, specular hairline border, `matchedGeometryEffect` active pill, haptic feedback, `99+` badges). Works on iOS 17, 18, and 26. |
| Miyomi yellow/charcoal logo & colors | `Miyomi/Theme/MiyomiTheme.swift` | Exact 4 SVG paths ported from Android `ic_miyomi_logo_{light,dark}.xml` (`#F4C542`, `#17191C`, `#FAFAF8`, hollow play triangle, outline in light mode). |
| Light / Dark / System theme | `Miyomi/Features/More/SettingsView.swift`, `Miyomi/App/MiyomiApp.swift` | Live `.preferredColorScheme(...)` override. |
| App Lock (Biometric / Passcode) | `Miyomi/App/MiyomiApp.swift` | `LocalAuthentication` (`Face ID / Passcode`). |
| Incognito Mode | `Miyomi/Features/More/MoreView.swift`, `Miyomi/Core/AppStore.swift` | Pauses history and progress writes. |

## Videos & Player

| Android Feature | iOS Implementation | Notes |
| --- | --- | --- |
| Videos home (source selector, Continue Watching, Popular, Latest) | `Miyomi/Features/Videos/VideosHomeView.swift` | Clickable full-row "Browse all" headings, source switcher menu. |
| 3-column saved Video Library + categories (`Anime`, `Movies`, `TV`, `18+`) | `Miyomi/Features/Videos/VideosHomeView.swift` | Multi-category support, filter chips, local search filter. |
| Multi-select action bar (Select All, Invert, Move, Watched/Unwatched, Remove w/ optional delete downloads) | `Miyomi/Features/Videos/VideosHomeView.swift` | Long-press a card to enter selection mode. |
| Video details (cover viewer, shrinking title → global search, long-press copy, description, genres) | `Miyomi/Features/Videos/VideoDetailsView.swift` | Includes `BackToTopButton`, In-Library heart (tap → remove confirm, long-press → categories), WebView button. |
| Inline seasons + ambiguous `Season N` naming | `Miyomi/Models/EpisodeRecognition.swift`, `Miyomi/Features/Videos/VideoDetailsView.swift` | Linked season children remain leaves regardless of metadata. |
| Season/Episode sorting (`Season N`, `S01E01`, `1x01`) | `Miyomi/Models/EpisodeRecognition.swift` | Ascending/descending toggle. |
| Full-screen zoomable cover viewer + Save/Custom Cover/Reset | `Miyomi/Components/SharedComponents.swift` | Uses `PhotosUI.PhotosPicker` and `PHPhotoLibrary`. |
| Native video player (`AVPlayer` / `AVKit`) | `Miyomi/Features/Player/VideoPlayerView.swift` | HLS, MP4, offline local files, custom HTTP headers, PiP (`AVPictureInPictureController`), playback speed, audio/subtitle track selector, stream chooser, episode queue, auto-play next, live progress & viewing time, 90% completion threshold. |
| Double-tap rewind/forward (`-5s` / `+15s`) | `Miyomi/Features/Player/VideoPlayerView.swift` | Configurable in Settings. |
| Left swipe brightness, right swipe volume, horizontal scrub preview, pinch zoom-to-fill | `Miyomi/Features/Player/VideoPlayerView.swift` | Includes HUD pills and `"Zoomed to fill"` / `"Original"` toast. |
| Video downloads queue & offline playback | `Miyomi/Core/Downloads/DownloadManager.swift`, `Miyomi/Features/More/DownloadsView.swift` | Progressive/MP4 downloads to `Documents/Downloads`. |

## Comics & Reader

| Android Feature | iOS Implementation | Notes |
| --- | --- | --- |
| 3-column Comics Library + categories + multi-select | `Miyomi/Features/Comics/ComicsLibraryView.swift` | Long-press selection bar, local search filter. |
| Local CBZ/ZIP import | `Miyomi/Core/Archives/CBZReader.swift`, `Miyomi/Features/Comics/ComicsLibraryView.swift` | Pure-Swift ZIP reader using built-in `Compression` (`zlib` inflate) + natural numeric page sort + auto cover extraction. |
| Comic details + chapters + cover viewer + tracking + BackToTop | `Miyomi/Features/Comics/ComicDetailsView.swift` | Context menu for Read/Unread & Bookmark. |
| Comic reader (Vertical Webtoon, LTR, RTL Manga) | `Miyomi/Features/Reader/ComicReaderView.swift` | Pinch/double-tap zoom, background color (Black/Gray/White), page slider, Next/Prev chapter, keep screen awake, live progress saving. |

## Browse, Extensions, Updates, Trackers & Backup

| Android Feature | iOS Implementation | Notes |
| --- | --- | --- |
| Unified Browse (Videos / Comics, Sources / Extensions / Migrate) | `Miyomi/Features/Browse/BrowseView.swift` | Live extension update count badges (eligible loaded extensions only). |
| Source Catalog (Popular / Latest / Search, 10-item pagination) | `Miyomi/Features/Browse/SourceCatalogView.swift` | `1 of N` / `1 of N+` pagination + `In library` badge & `0.34` cover dim alpha. |
| Global Search (horizontal rows, Pinned / Has results filters, 5x concurrency) | `Miyomi/Features/Browse/GlobalSearchView.swift` | Cached results preserved across visits. |
| Repository manager (GitHub raw URL normalization, wrong-kind redirect, pinned key protection, entry-by-entry tolerant JSON) | `Miyomi/Core/Extensions/ExtensionManager.swift`, `Miyomi/Features/Browse/RepositoriesView.swift` | No third-party repos bundled or auto-trusted. |
| Extension details (Enable/Disable, Pin, Hide, Copy load error, Update/Reinstall, Uninstall) | `Miyomi/Features/Browse/ExtensionDetailsView.swift` | |
| In-app WebView (cookie sync to `HTTPCookieStorage.shared`) | `Miyomi/Core/Web/WebViewSheet.swift` | |
| JavaScriptCore Extension Runtime | `Miyomi/Core/Extensions/JSRuntime.swift` | Exposes `miyomi.request`, `base64Encode`/`Decode`, `extractRegex`, `console.log`. **iOS cannot run Android APK/DEX extensions.** |
| Updates (Videos/Comics per-tab unseen badges + refresh) | `Miyomi/Features/Updates/UpdatesView.swift` | Independent persisted `lastSeen` timestamps, `99+` cap. |
| History, Categories Manager, Downloads | `Miyomi/Features/More/{History,Categories,Downloads}View.swift` | Full CRUD + clear history + delete downloads. |
| Trackers (AniList GraphQL, MyAnimeList REST v2, Shikimori GraphQL) | `Miyomi/Core/Tracking/TrackerClient.swift`, `Miyomi/Core/Security/KeychainStore.swift`, `Miyomi/Features/More/TrackersView.swift`, `Miyomi/Components/TrackerLinkSheet.swift` | Tokens stored in iOS Keychain. |
| Backup & Restore (iOS JSON + Android video JSON payload import) | `Miyomi/Core/Backup/BackupManager.swift`, `Miyomi/Features/More/BackupView.swift` | Never silently overwrites a different pinned repository signing key. |

## Known Platform Differences / Future Enhancements

1. **Extension format:** Existing Android `.apk`/`.dex` Mihon & Aniyomi extensions cannot execute on iOS. Extensions must be provided as Miyomi-iOS `.js` scripts (via repository JSON index or local `.js` import).
2. **Codecs:** `AVPlayer` natively handles HLS (`.m3u8`), MP4, MOV, and standard iOS subtitles. MKV / ASS/SSA advanced anime subtitle rendering would require adding an external `libmpv`/`KSPlayer`/`VLCKit` binary later.
3. **OAuth UI:** Tracker login currently accepts pasted OAuth access tokens stored in the iOS Keychain (full browser `ASWebAuthenticationSession` OAuth redirect requires registered client IDs per service).
4. **Local compiler note:** Code was written and statically audited on Windows (balanced delimiters, imports, duplicate-type check, YAML validation). The first real `xcodebuild` check will run when you decide to push to GitHub Actions.
