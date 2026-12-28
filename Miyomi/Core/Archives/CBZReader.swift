import Compression
import Foundation

enum CBZError: Error, LocalizedError {
    case unreadableArchive
    case emptyArchive
    case decompressionFailed

    var errorDescription: String? {
        switch self {
        case .unreadableArchive: return "Unable to open CBZ/ZIP archive."
        case .emptyArchive: return "No image pages were found in this archive."
        case .decompressionFailed: return "Failed to decompress comic page data."
        }
    }
}

/// Zero-dependency pure-Swift ZIP/CBZ reader using iOS's built-in Compression (zlib inflate).
/// Supports Stored (0) and Deflated (8) entries and natural numeric page ordering.
enum CBZReader {
    struct Entry {
        let name: String
        let compressionMethod: UInt16
        let compressedSize: Int
        let uncompressedSize: Int
        let localHeaderOffset: Int
    }

    private static let imageExtensions: Set<String> = ["jpg", "jpeg", "png", "webp", "gif", "heic", "bmp"]

    static func listImageEntries(in fileURL: URL) throws -> [Entry] {
        let data = try Data(contentsOf: fileURL, options: .mappedIfSafe)
        let entries = try parseCentralDirectory(data)
        let images = entries.filter { entry in
            let lower = entry.name.lowercased()
            guard !lower.hasPrefix("__macosx/"), !entry.name.hasSuffix("/") else { return false }
            let ext = (lower as NSString).pathExtension
            return imageExtensions.contains(ext)
        }
        return images.sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    static func extractImageData(from fileURL: URL, entry: Entry) throws -> Data {
        let data = try Data(contentsOf: fileURL, options: .mappedIfSafe)
        let headerOffset = entry.localHeaderOffset
        guard headerOffset + 30 <= data.count,
              readUInt32(data, at: headerOffset) == 0x04034B50 else {
            throw CBZError.unreadableArchive
        }
        let fileNameLength = Int(readUInt16(data, at: headerOffset + 26))
        let extraLength = Int(readUInt16(data, at: headerOffset + 28))
        let dataStart = headerOffset + 30 + fileNameLength + extraLength
        let dataEnd = dataStart + entry.compressedSize
        guard dataEnd <= data.count else {
            throw CBZError.unreadableArchive
        }

        let slice = data.subdata(in: dataStart..<dataEnd)
        switch entry.compressionMethod {
        case 0:
            return slice
        case 8:
            return try inflateRawDeflate(slice, expectedSize: max(entry.uncompressedSize, slice.count * 4))
        default:
            throw CBZError.decompressionFailed
        }
    }

    private static func parseCentralDirectory(_ data: Data) throws -> [Entry] {
        guard data.count >= 22 else { throw CBZError.unreadableArchive }
        let searchStart = max(0, data.count - 65557)
        var eocdOffset: Int?
        var idx = data.count - 22
        while idx >= searchStart {
            if readUInt32(data, at: idx) == 0x06054B50 {
                eocdOffset = idx
                break
            }
            idx -= 1
        }
        guard let eocd = eocdOffset else { throw CBZError.unreadableArchive }

        let totalEntries = Int(readUInt16(data, at: eocd + 10))
        let cdOffset = Int(readUInt32(data, at: eocd + 16))
        var cursor = cdOffset
        var entries: [Entry] = []

        for _ in 0..<totalEntries {
            guard cursor + 46 <= data.count,
                  readUInt32(data, at: cursor) == 0x02014B50 else {
                break
            }
            let method = readUInt16(data, at: cursor + 10)
            let compressedSize = Int(readUInt32(data, at: cursor + 20))
            let uncompressedSize = Int(readUInt32(data, at: cursor + 24))
            let nameLen = Int(readUInt16(data, at: cursor + 28))
            let extraLen = Int(readUInt16(data, at: cursor + 30))
            let commentLen = Int(readUInt16(data, at: cursor + 32))
            let localOffset = Int(readUInt32(data, at: cursor + 42))

            let nameStart = cursor + 46
            let nameEnd = nameStart + nameLen
            guard nameEnd <= data.count else { break }
            let nameData = data.subdata(in: nameStart..<nameEnd)
            let name = String(data: nameData, encoding: .utf8)
                ?? String(decoding: nameData, as: UTF8.self)

            entries.append(
                Entry(
                    name: name,
                    compressionMethod: method,
                    compressedSize: compressedSize,
                    uncompressedSize: uncompressedSize,
                    localHeaderOffset: localOffset
                )
            )
            cursor = nameEnd + extraLen + commentLen
        }
        return entries
    }

    private static func inflateRawDeflate(_ compressed: Data, expectedSize: Int) throws -> Data {
        var bufferSize = max(expectedSize, 65536)
        let maxBufferSize = 64 * 1024 * 1024

        while bufferSize <= maxBufferSize {
            var output = Data(count: bufferSize)
            let decodedCount = output.withUnsafeMutableBytes { outPtr -> Int in
                compressed.withUnsafeBytes { inPtr -> Int in
                    guard let outBase = outPtr.bindMemory(to: UInt8.self).baseAddress,
                          let inBase = inPtr.bindMemory(to: UInt8.self).baseAddress else {
                        return 0
                    }
                    return compression_decode_buffer(
                        outBase,
                        bufferSize,
                        inBase,
                        compressed.count,
                        nil,
                        COMPRESSION_ZLIB
                    )
                }
            }
            if decodedCount > 0 && decodedCount < bufferSize {
                output.count = decodedCount
                return output
            }
            bufferSize *= 2
        }
        throw CBZError.decompressionFailed
    }

    private static func readUInt16(_ data: Data, at offset: Int) -> UInt16 {
        UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
    }

    private static func readUInt32(_ data: Data, at offset: Int) -> UInt32 {
        UInt32(data[offset])
            | (UInt32(data[offset + 1]) << 8)
            | (UInt32(data[offset + 2]) << 16)
            | (UInt32(data[offset + 3]) << 24)
    }
}
