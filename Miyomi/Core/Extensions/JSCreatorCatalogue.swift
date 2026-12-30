import CryptoKit
import Foundation

/// Large public creator arrays are streamed to disk and projected before crossing JSCore.
enum JSCreatorCatalogue {
    private static let lock = NSLock()
    private static let limit = 64 * 1024 * 1024

    private struct Ranked {
        let row: [String: Any]
        let score: Double
        let index: Int
    }

    static func query(packageID: String, url: String, query: String, page: Int, order: String) throws -> [String: Any] {
        lock.lock()
        defer { lock.unlock() }
        guard ExtensionHTTP.isAllowedURL(url, allowHTTP: false), (1...100).contains(page),
              ["popular", "updated"].contains(order) else { throw JSRuntimeError.invalidReturnValue("Invalid creator catalogue query") }
        let root = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("JSCreatorCatalogues", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let key = SHA256.hash(data: Data((packageID + "\n" + url).utf8)).map { String(format: "%02x", $0) }.joined()
        let file = root.appendingPathComponent(key + ".json")
        let modified = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        if modified == nil || Date().timeIntervalSince(modified!) > 30 * 60 {
            let temporary = root.appendingPathComponent(UUID().uuidString + ".tmp")
            defer { try? FileManager.default.removeItem(at: temporary) }
            let response = try ExtensionHTTP.request(url: url, method: "GET", headers: ["Accept": "text/css"], body: nil, limit: limit, destination: temporary)
            guard response["ok"] as? Bool == true else { throw NetworkError.invalidResponse }
            try visit(file: temporary) { _, _ in }
            if FileManager.default.fileExists(atPath: file.path) {
                _ = try FileManager.default.replaceItemAt(file, withItemAt: temporary)
            } else { try FileManager.default.moveItem(at: temporary, to: file) }
        }
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var heap: [Ranked] = []
        var total = 0
        let capacity = page * 50
        let fractionalFormatter = ISO8601DateFormatter()
        fractionalFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let plainFormatter = ISO8601DateFormatter()
        plainFormatter.formatOptions = [.withInternetDateTime]
        func better(_ a: Ranked, _ b: Ranked) -> Bool { a.score == b.score ? a.index < b.index : a.score > b.score }
        try visit(file: file) { row, index in
            guard row["service"] as? String != "discord" else { return }
            let name = row["name"] as? String ?? "", publicID = row["public_id"] as? String ?? "", id = row["id"] as? String ?? ""
            guard needle.isEmpty || name.lowercased().contains(needle) || publicID.lowercased().contains(needle) || id == query.trimmingCharacters(in: .whitespacesAndNewlines) else { return }
            let value = row[order == "popular" ? "favorited" : "updated"]
            let score: Double
            if let number = value as? NSNumber { score = number.doubleValue * (order == "updated" ? 1000 : 1) }
            else if let value = value as? String {
                let date = fractionalFormatter.date(from: value) ?? plainFormatter.date(from: value)
                    ?? fractionalFormatter.date(from: value + "Z") ?? plainFormatter.date(from: value + "Z")
                score = (date?.timeIntervalSince1970 ?? 0) * 1000
            } else { score = order == "popular" ? -1 : 0 }
            let projection = row.filter { ["id", "name", "service", "public_id"].contains($0.key) }
            heap.append(Ranked(row: projection, score: score, index: index))
            var child = heap.count - 1
            while child > 0 {
                let parent = (child - 1) / 2
                if !better(heap[parent], heap[child]) { break }
                heap.swapAt(parent, child); child = parent
            }
            if heap.count > capacity {
                heap.swapAt(0, heap.count - 1); heap.removeLast()
                var parent = 0
                while parent * 2 + 1 < heap.count {
                    var child = parent * 2 + 1
                    if child + 1 < heap.count && better(heap[child], heap[child + 1]) { child += 1 }
                    if !better(heap[parent], heap[child]) { break }
                    heap.swapAt(parent, child); parent = child
                }
            }
            total += 1
        }
        return ["items": heap.sorted(by: better).dropFirst((page - 1) * 50).map { $0.row }, "hasNextPage": total > page * 50]
    }

    static func visit(file: URL, consume: ([String: Any], Int) throws -> Void) throws {
        guard let stream = InputStream(url: file) else { throw NetworkError.invalidResponse }
        stream.open()
        defer { stream.close() }
        var buffer = [UInt8](repeating: 0, count: 8192), object = Data()
        var started = false, ended = false, expectObject = true, canEnd = true
        var depth = 0, quoted = false, escaped = false, index = 0, total = 0
        while true {
            let count = stream.read(&buffer, maxLength: 8192)
            if count < 0 { throw stream.streamError ?? NetworkError.invalidResponse }
            if count == 0 { break }
            total += count
            guard total <= limit else { throw NetworkError.payloadTooLarge }
            for byte in buffer.prefix(count) {
                if depth == 0 {
                    if [9, 10, 13, 32].contains(byte) { continue }
                    if !started { guard byte == 91 else { throw NetworkError.invalidResponse }; started = true; continue }
                    guard !ended else { throw NetworkError.invalidResponse }
                    if byte == 93 && canEnd { ended = true; continue }
                    if !expectObject { guard byte == 44 else { throw NetworkError.invalidResponse }; expectObject = true; canEnd = false; continue }
                    guard byte == 123 && index < 1_000_000 else { throw NetworkError.invalidResponse }
                }
                object.append(byte)
                guard object.count <= 256 * 1024 else { throw NetworkError.payloadTooLarge }
                if quoted {
                    if escaped { escaped = false } else if byte == 92 { escaped = true } else if byte == 34 { quoted = false }
                } else {
                    if byte == 34 { quoted = true } else if byte == 123 || byte == 91 { depth += 1 } else if byte == 125 || byte == 93 { depth -= 1 }
                }
                if depth == 0 {
                    guard let row = try JSONSerialization.jsonObject(with: object) as? [String: Any],
                          let id = row["id"] as? String, !id.isEmpty,
                          let name = row["name"] as? String, !name.isEmpty,
                          let service = row["service"] as? String, !service.isEmpty else { throw NetworkError.invalidResponse }
                    try consume(row, index); index += 1; object.removeAll(keepingCapacity: true)
                    expectObject = false; canEnd = true
                }
            }
        }
        guard started && ended && depth == 0 && !quoted else { throw NetworkError.invalidResponse }
    }
}
