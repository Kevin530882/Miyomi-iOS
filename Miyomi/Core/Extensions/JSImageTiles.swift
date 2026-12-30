import Foundation
import UIKit

/// Bounded pixel permutation. Descriptors contain data only, never executable code.
struct JSImageTiles: Codable, Hashable, Sendable {
    let type: String
    let columns: Int
    let rows: Int
    let tiles: [Int]

    func validate() throws {
        guard type == "tiles", (1...64).contains(columns), (1...64).contains(rows),
              tiles.count == columns * rows, Set(tiles) == Set(0..<tiles.count) else {
            throw JSRuntimeError.invalidReturnValue("Invalid image tile permutation")
        }
    }

    var cacheIdentity: String { "tiles:\(columns):\(rows):" + tiles.map(String.init).joined(separator: ",") }

    func apply(to image: UIImage) throws -> UIImage {
        try validate()
        guard let source = image.cgImage, source.width > 0, source.height > 0,
              Int64(source.width) * Int64(source.height) <= 32_000_000 else { throw NetworkError.payloadTooLarge }
        let width = source.width / columns, height = source.height / rows
        guard width > 0, height > 0,
              let context = CGContext(data: nil, width: width * columns, height: height * rows,
                  bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else { throw NetworkError.invalidResponse }
        context.interpolationQuality = .none
        for (index, destination) in tiles.enumerated() {
            let rect = CGRect(x: CGFloat(index % columns * width), y: CGFloat(index / columns * height), width: CGFloat(width), height: CGFloat(height))
            guard let tile = source.cropping(to: rect) else { throw NetworkError.invalidResponse }
            context.draw(tile, in: CGRect(x: CGFloat(destination % columns * width),
                y: CGFloat((rows - 1 - destination / columns) * height), width: CGFloat(width), height: CGFloat(height)))
        }
        guard let result = context.makeImage() else { throw NetworkError.invalidResponse }
        return UIImage(cgImage: result)
    }
}
