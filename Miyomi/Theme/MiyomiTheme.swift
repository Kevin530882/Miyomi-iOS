import SwiftUI

enum MiyomiTheme {
    /// Miyomi brand yellow (#F4C542).
    static let accent = Color(hex: 0xF4C542)

    /// Charcoal dark brand surface (#17191C).
    static let darkSurface = Color(hex: 0x17191C)

    /// Off-white light brand surface (#FAFAF8).
    static let lightSurface = Color(hex: 0xFAFAF8)
}

extension Color {
    init(hex: UInt32, opacity: Double = 1.0) {
        let red = Double((hex >> 16) & 0xFF) / 255.0
        let green = Double((hex >> 8) & 0xFF) / 255.0
        let blue = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: opacity)
    }
}
