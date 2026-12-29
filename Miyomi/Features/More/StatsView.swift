import SwiftUI

/// Statistics screen matching Android StatsScreenContent.kt.
struct StatsView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.miyomiPalette) private var palette

    private var videoCount: Int { store.videoLibrary.count }
    private var comicCount: Int { store.comicLibrary.count }

    private var totalEpisodes: Int {
        store.videoUnitSummaries.values.reduce(0) { $0 + $1.total }
    }
    private var watchedEpisodes: Int {
        store.videoUnitSummaries.values.reduce(0) { $0 + $1.completed }
    }
    private var watchTimeMs: Int64 {
        store.videoUnitSummaries.values.reduce(0) { $0 + $1.totalViewingTimeMs }
    }
    private var completedVideos: Int {
        store.videoLibrary.filter { $0.status == .completed }.count
    }

    private var totalChapters: Int {
        store.comicUnitSummaries.values.reduce(0) { $0 + $1.total }
    }
    private var readChapters: Int {
        store.comicUnitSummaries.values.reduce(0) { $0 + $1.completed }
    }
    private var downloadedChapters: Int {
        store.comicUnitSummaries.values.reduce(0) { $0 + $1.downloaded }
    }
    private var startedComics: Int {
        store.comicUnitSummaries.values.filter { $0.started }.count
    }
    private var localComics: Int {
        store.comicLibrary.filter { $0.sourceId == "local.cbz" }.count
    }
    private var completedComics: Int {
        store.comicLibrary.filter { $0.status == .completed }.count
    }

    private var trackedMediaCount: Int {
        Set(store.trackerLinks.map(\.mediaId)).count
    }
    private var usedTrackerServices: Int {
        Set(store.trackerLinks.map(\.service)).count
    }
    private var meanScoreText: String {
        let scored = store.trackerLinks.map(\.score).filter { $0 > 0 }
        guard !scored.isEmpty else { return "N/A" }
        let avg = scored.reduce(0, +) / Double(scored.count)
        return String(format: "%.2f ★", avg)
    }

    private var formattedWatchTime: String {
        let totalMinutes = Int(watchTimeMs / 60_000)
        guard totalMinutes > 0 else { return "0 min" }
        let days = totalMinutes / (60 * 24)
        let hours = (totalMinutes % (60 * 24)) / 60
        let mins = totalMinutes % 60
        if days > 0 { return "\(days)d \(hours)h" }
        if hours > 0 { return "\(hours)h \(mins)m" }
        return "\(mins) min"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                M3SectionCard(title: "Overview") {
                    HStack(spacing: 8) {
                        overviewStat(value: "\(videoCount + comicCount)", label: "In library", icon: "books.vertical")
                        overviewStat(value: formattedWatchTime, label: "Watch time", icon: "clock")
                        overviewStat(value: "\(completedVideos + completedComics)", label: "Completed", icon: "checkmark.seal")
                    }
                }

                M3SectionCard(title: "Videos") {
                    HStack(spacing: 8) {
                        statCell(value: "\(videoCount)", label: "In library")
                        statCell(value: "\(totalEpisodes)", label: "Episodes")
                        statCell(value: "\(watchedEpisodes)", label: "Watched")
                    }
                    overviewStat(value: formattedWatchTime, label: "Total watch time", icon: "play.rectangle")
                        .padding(.top, 6)
                }

                Text("Comics")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.onSurfaceVariant)
                    .padding(.horizontal, 24)
                    .padding(.top, 4)

                M3SectionCard(title: "Titles") {
                    HStack(spacing: 8) {
                        statCell(value: "\(comicCount)", label: "In library")
                        statCell(value: "\(startedComics)", label: "Started")
                        statCell(value: "\(localComics)", label: "Local")
                    }
                }

                M3SectionCard(title: "Chapters") {
                    HStack(spacing: 8) {
                        statCell(value: "\(totalChapters)", label: "Total")
                        statCell(value: "\(readChapters)", label: "Read")
                        statCell(value: "\(downloadedChapters)", label: "Downloaded")
                    }
                }

                M3SectionCard(title: "Trackers") {
                    HStack(spacing: 8) {
                        statCell(value: "\(trackedMediaCount)", label: "Tracked titles")
                        statCell(value: meanScoreText, label: "Mean score")
                        statCell(value: "\(usedTrackerServices)", label: "Used")
                    }
                }
            }
            .padding(.vertical, 12)
        }
        .background(palette.background.ignoresSafeArea())
        .navigationTitle("Statistics")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func overviewStat(value: String, label: String, icon: String) -> some View {
        VStack(spacing: 6) {
            Text(value)
                .font(.title3.weight(.bold))
                .foregroundStyle(palette.onSurface)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.caption)
                .foregroundStyle(palette.onSurfaceVariant)
                .multilineTextAlignment(.center)
                .lineLimit(2)
            Image(systemName: icon)
                .font(.system(size: 16))
                .foregroundStyle(palette.primary)
        }
        .frame(maxWidth: .infinity)
    }

    private func statCell(value: String, label: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.title3.weight(.bold))
                .foregroundStyle(palette.onSurface)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.caption)
                .foregroundStyle(palette.onSurfaceVariant)
                .multilineTextAlignment(.center)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity)
    }
}
