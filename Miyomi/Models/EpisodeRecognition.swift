import Foundation

/// Mirrors Miyomi Android's EpisodeRecognition.kt ordering and season labeling rules.
enum EpisodeRecognition {
    private static let sxeRegex = try? NSRegularExpression(
        pattern: #"(?i)\bS(?:eason\s*)?(\d{1,3})\s*[-._ ]?\s*E(?:p(?:isode)?)?\s*(\d{1,4}(?:\.\d+)?)"#
    )
    private static let xRegex = try? NSRegularExpression(
        pattern: #"(?i)\b(\d{1,2})\s*x\s*(\d{1,4}(?:\.\d+)?)"#
    )
    private static let seasonRegex = try? NSRegularExpression(
        pattern: #"(?i)\b(?:season|s)\s*(\d{1,3})\b"#
    )
    private static let episodeRegex = try? NSRegularExpression(
        pattern: #"(?i)(?:episode|ep\.?|ch\.?|chapter|#)\s*(\d{1,4}(?:\.\d+)?)"#
    )
    private static let trailingNumberRegex = try? NSRegularExpression(
        pattern: #"(?<!\d)(\d{1,4}(?:\.\d+)?)(?!\d)"#
    )

    static func parse(name: String) -> (season: Int?, episode: Double?) {
        let range = NSRange(name.startIndex..., in: name)

        if let match = sxeRegex?.firstMatch(in: name, range: range),
           let sStr = substring(name, match.range(at: 1)),
           let eStr = substring(name, match.range(at: 2)) {
            return (Int(sStr), Double(eStr))
        }

        if let match = xRegex?.firstMatch(in: name, range: range),
           let sStr = substring(name, match.range(at: 1)),
           let eStr = substring(name, match.range(at: 2)) {
            return (Int(sStr), Double(eStr))
        }

        var season: Int?
        if let sMatch = seasonRegex?.firstMatch(in: name, range: range),
           let sStr = substring(name, sMatch.range(at: 1)) {
            season = Int(sStr)
        }

        var episode: Double?
        if let eMatch = episodeRegex?.firstMatch(in: name, range: range),
           let eStr = substring(name, eMatch.range(at: 1)) {
            episode = Double(eStr)
        } else if let last = trailingNumberRegex?.matches(in: name, range: range).last,
                  let eStr = substring(name, last.range(at: 1)) {
            episode = Double(eStr)
        }

        return (season, episode)
    }

    static func sortEpisodes(_ episodes: [EpisodeItem], ascending: Bool) -> [EpisodeItem] {
        episodes.sorted { lhs, rhs in
            let lParsed = parse(name: lhs.name)
            let rParsed = parse(name: rhs.name)

            let lSeason = lhs.seasonNumber ?? lParsed.season ?? 1
            let rSeason = rhs.seasonNumber ?? rParsed.season ?? 1
            if lSeason != rSeason {
                return ascending ? lSeason < rSeason : lSeason > rSeason
            }

            let lEp = lhs.episodeNumber ?? lParsed.episode ?? Double.greatestFiniteMagnitude
            let rEp = rhs.episodeNumber ?? rParsed.episode ?? Double.greatestFiniteMagnitude
            if lEp != rEp {
                return ascending ? lEp < rEp : lEp > rEp
            }

            return ascending ? lhs.name < rhs.name : lhs.name > rhs.name
        }
    }

    static func sortChapters(_ chapters: [ChapterItem], ascending: Bool) -> [ChapterItem] {
        chapters.sorted { lhs, rhs in
            let lNum = lhs.chapterNumber ?? parse(name: lhs.name).episode ?? Double.greatestFiniteMagnitude
            let rNum = rhs.chapterNumber ?? parse(name: rhs.name).episode ?? Double.greatestFiniteMagnitude
            if lNum != rNum {
                return ascending ? lNum < rNum : lNum > rNum
            }
            return ascending ? lhs.name < rhs.name : lhs.name > rhs.name
        }
    }

    /// Ambiguous, blank, duplicate, or series-equal labels display as "Season N"
    /// using stored watching order (matching Miyomi Round 4 section 15.4).
    static func seasonDisplayName(
        seasonTitle: String,
        seriesTitle: String,
        order: Int,
        allTitles: [String]
    ) -> String {
        let trimmed = seasonTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = trimmed.lowercased()
        let seriesNormalized = seriesTitle.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let duplicates = allTitles.filter {
            $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == normalized
        }.count

        if trimmed.isEmpty || normalized == seriesNormalized || duplicates > 1 {
            return "Season \(max(1, order))"
        }
        return trimmed
    }

    static func formatTime(_ seconds: Double) -> String {
        guard seconds.isFinite && seconds >= 0 else { return "00:00" }
        let total = Int(seconds.rounded(.down))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
    }

    private static func substring(_ text: String, _ nsRange: NSRange) -> String? {
        guard let range = Range(nsRange, in: text) else { return nil }
        return String(text[range])
    }
}
