import Foundation

struct JSSubtitleCue: Equatable, Sendable {
    let start: Double
    let end: Double
    let text: String

    static func parse(_ source: String) throws -> [JSSubtitleCue] {
        let normalized = source.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        var cues: [JSSubtitleCue] = []
        for block in normalized.components(separatedBy: "\n\n") {
            let lines = block.components(separatedBy: "\n")
            guard let timingIndex = lines.firstIndex(where: { $0.contains("-->") }) else { continue }
            let times = lines[timingIndex].components(separatedBy: "-->")
            guard times.count == 2, let start = timestamp(times[0]), let end = timestamp(times[1]), end > start else {
                throw JSRuntimeError.invalidReturnValue("Invalid subtitle timing")
            }
            let text = lines.dropFirst(timingIndex + 1).joined(separator: "\n")
                .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
                .replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">")
                .replacingOccurrences(of: "&nbsp;", with: " ").replacingOccurrences(of: "&amp;", with: "&")
            if !text.isEmpty { cues.append(JSSubtitleCue(start: start, end: end, text: text)) }
            guard cues.count <= 20_000 else { throw NetworkError.payloadTooLarge }
        }
        guard !cues.isEmpty else { throw JSRuntimeError.invalidReturnValue("No supported WebVTT/SRT captions found") }
        return cues.sorted { $0.start < $1.start }
    }

    private static func timestamp(_ value: String) -> Double? {
        guard let token = value.trimmingCharacters(in: .whitespaces).split(separator: " ").first else { return nil }
        let fields = token.replacingOccurrences(of: ",", with: ".").split(separator: ":")
        guard fields.count == 2 || fields.count == 3,
              let seconds = Double(fields.last!), seconds.isFinite, seconds >= 0, seconds < 60,
              let minutes = Double(fields[fields.count - 2]), minutes >= 0, minutes < 60, minutes.rounded() == minutes else { return nil }
        let hours: Double
        if fields.count == 3 {
            guard let value = Double(fields[0]), value.isFinite, value >= 0, value.rounded() == value else { return nil }
            hours = value
        } else { hours = 0 }
        return hours * 3600 + minutes * 60 + seconds
    }

    static func load(url: URL, headers: [String: String]) async throws -> [JSSubtitleCue] {
        try await Task.detached(priority: .userInitiated) {
            let response = try ExtensionHTTP.request(url: url.absoluteString, method: "GET", headers: headers, body: nil, allowHTTP: ExtensionHTTP.allowsHTTP)
            guard response["ok"] as? Bool == true, let body = response["body"] as? String else { throw NetworkError.invalidResponse }
            return try parse(body)
        }.value
    }
}
