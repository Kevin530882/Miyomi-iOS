# Miyomi iOS

iOS companion app for **Miyomi** (comic reader + video player), designed to be written in **VS Code on Windows**, compiled to an unsigned `.ipa` by **GitHub Actions (`macos-latest`)**, and sideloaded/refreshed every 7 days with **Sideloadly** (or SideStore).

## Workflow

1. Edit SwiftUI code in VS Code on Windows.
2. Add or change app config/settings in `project.yml` (XcodeGen) — no manual `.xcodeproj` edits needed.
3. Push to `main` (or trigger **Build iOS (Unsigned IPA)** manually in GitHub Actions).
4. Download the `Miyomi-unsigned-ipa` artifact from the finished workflow run.
5. Sign and install `Miyomi-unsigned.ipa` onto your iPhone using **Sideloadly** with your Apple ID.

> **GitHub Actions quota tip:** On a public repo, `macos-latest` minutes are free and unlimited. On a private repo, macOS minutes count at 10x — if you keep the repo private, consider removing the `push:` trigger in `.github/workflows/build-ios.yml` and running builds via `workflow_dispatch` only.

## Project Structure

```text
Miyomi-iOS/
├── project.yml                         # XcodeGen project definition (iOS 17+)
├── .github/workflows/build-ios.yml     # CI build -> unsigned .ipa
└── Miyomi/
    ├── App/
    │   ├── MiyomiApp.swift             # @main entry point
    │   └── RootTabView.swift           # Videos, Comics, Updates, Browse, More
    ├── Theme/
    │   └── MiyomiTheme.swift           # Brand colors (#F4C542, #17191C, #FAFAF8)
    ├── Models/
    │   └── MediaModels.swift           # Core video, comic, extension, update models
    ├── Core/
    │   ├── Networking/NetworkClient.swift
    │   └── Extensions/JSRuntime.swift  # JavaScriptCore runtime foundation
    └── Features/
        ├── Videos/VideosHomeView.swift
        ├── Comics/ComicsLibraryView.swift
        ├── Updates/UpdatesView.swift
        ├── Browse/BrowseView.swift
        ├── More/MoreView.swift
        └── Player/VideoPlayerView.swift # Native AVKit/AVPlayer wrapper
```

## Planned Architecture

- **UI & State:** SwiftUI + `@Observable` (iOS 17+, avoiding SwiftData macros)
- **Persistence:** SQLite via `GRDB` (single DB for comics, videos, episodes, progress, categories)
- **Networking & Parsing:** `URLSession`, `Codable`, `SwiftSoup`
- **Video Player:** `AVKit` / `AVPlayer` (HLS, MP4, PiP, background audio)
- **Comic Reader:** SwiftUI paged/vertical reader + CBZ archive support (`ZIPFoundation`)
- **Extensions:** JavaScript plugins running inside iOS's built-in `JavaScriptCore` (iOS cannot execute Android APK/DEX extensions)
- **Tracking:** AniList, MyAnimeList, and Shikimori
