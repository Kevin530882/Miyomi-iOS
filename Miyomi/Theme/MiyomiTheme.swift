import SwiftUI

enum ThemeMode: String, CaseIterable, Identifiable, Codable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

enum MiyomiTheme {
    /// Miyomi brand yellow (#F4C542).
    static let accent = Color(hex: 0xF4C542)

    /// Darker amber tint for readable text/icons over light frosted glass.
    static let accentOnLight = Color(hex: 0xB88200)

    /// Charcoal dark brand surface (#17191C).
    static let darkSurface = Color(hex: 0x17191C)

    /// Off-white light brand surface (#FAFAF8).
    static let lightSurface = Color(hex: 0xFAFAF8)

    /// Matches Android BrowseFavoriteCoverAlpha.
    static let libraryCoverDimAlpha: Double = 0.34

    /// Bottom padding reserve so scroll content clears the floating pill tab bar.
    static let floatingTabBarClearance: CGFloat = 92

    static func adaptiveAccent(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? accent : accentOnLight
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1.0) {
        let red = Double((hex >> 16) & 0xFF) / 255.0
        let green = Double((hex >> 8) & 0xFF) / 255.0
        let blue = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: opacity)
    }
}

/// Exact Miyomi logo mark ported from Android ic_miyomi_logo_{light,dark}.xml (348x307).
struct MiyomiLogoView: View {
    @Environment(\.colorScheme) private var colorScheme
    var height: CGFloat = 56

    private var width: CGFloat {
        height * (348.0 / 307.0)
    }

    var body: some View {
        Canvas { context, size in
            let scaleX = size.width / 348.0
            let scaleY = size.height / 307.0
            var transform = CGAffineTransform(translationX: 2.0 * scaleX, y: 2.0 * scaleY)
            transform = transform.scaledBy(x: scaleX, y: scaleY)

            let paths: [Path] = [
                Self.topBarPath(),
                Self.leftCurvePath(),
                Self.rightCurvePath(),
                Self.playTrianglePath()
            ]

            for (index, rawPath) in paths.enumerated() {
                let scaled = rawPath.applying(transform)
                let fillStyle = FillStyle(eoFill: index == 3)
                context.fill(scaled, with: .color(MiyomiTheme.accent), style: fillStyle)
                if colorScheme == .light {
                    context.stroke(
                        scaled,
                        with: .color(MiyomiTheme.darkSurface),
                        style: StrokeStyle(lineWidth: 4.0 * scaleX, lineJoin: .round)
                    )
                }
            }
        }
        .frame(width: width, height: height)
        .accessibilityLabel("Miyomi")
    }

    private static func topBarPath() -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 43, y: 1))
        p.addLine(to: CGPoint(x: 168, y: 1))
        p.addCurve(to: CGPoint(x: 190, y: 23), control1: CGPoint(x: 181, y: 1), control2: CGPoint(x: 190, y: 10))
        p.addCurve(to: CGPoint(x: 187, y: 35), control1: CGPoint(x: 190, y: 27), control2: CGPoint(x: 189, y: 31))
        p.addLine(to: CGPoint(x: 170, y: 77))
        p.addLine(to: CGPoint(x: 135, y: 58))
        p.addLine(to: CGPoint(x: 144, y: 40))
        p.addLine(to: CGPoint(x: 43, y: 41))
        p.addCurve(to: CGPoint(x: 34, y: 32), control1: CGPoint(x: 37, y: 41), control2: CGPoint(x: 34, y: 38))
        p.addLine(to: CGPoint(x: 34, y: 11))
        p.addCurve(to: CGPoint(x: 43, y: 1), control1: CGPoint(x: 34, y: 5), control2: CGPoint(x: 37, y: 1))
        p.closeSubpath()
        return p
    }

    private static func leftCurvePath() -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 98, y: 109))
        p.addLine(to: CGPoint(x: 98, y: 149))
        p.addCurve(to: CGPoint(x: 41, y: 207), control1: CGPoint(x: 62, y: 157), control2: CGPoint(x: 41, y: 179))
        p.addCurve(to: CGPoint(x: 65, y: 242), control1: CGPoint(x: 41, y: 229), control2: CGPoint(x: 50, y: 242))
        p.addCurve(to: CGPoint(x: 92, y: 208), control1: CGPoint(x: 81, y: 242), control2: CGPoint(x: 88, y: 227))
        p.addLine(to: CGPoint(x: 98, y: 180))
        p.addLine(to: CGPoint(x: 98, y: 216))
        p.addCurve(to: CGPoint(x: 120, y: 245), control1: CGPoint(x: 98, y: 231), control2: CGPoint(x: 106, y: 241))
        p.addCurve(to: CGPoint(x: 65, y: 281), control1: CGPoint(x: 109, y: 268), control2: CGPoint(x: 91, y: 281))
        p.addCurve(to: CGPoint(x: 0, y: 211), control1: CGPoint(x: 26, y: 281), control2: CGPoint(x: 0, y: 255))
        p.addCurve(to: CGPoint(x: 98, y: 109), control1: CGPoint(x: 0, y: 159), control2: CGPoint(x: 38, y: 119))
        p.closeSubpath()
        return p
    }

    private static func rightCurvePath() -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 253, y: 57))
        p.addLine(to: CGPoint(x: 277, y: 57))
        p.addQuadCurve(to: CGPoint(x: 287, y: 67), control: CGPoint(x: 287, y: 57))
        p.addLine(to: CGPoint(x: 285, y: 145))
        p.addCurve(to: CGPoint(x: 340, y: 179), control1: CGPoint(x: 305, y: 155), control2: CGPoint(x: 324, y: 166))
        p.addQuadCurve(to: CGPoint(x: 341, y: 193), control: CGPoint(x: 347, y: 185))
        p.addLine(to: CGPoint(x: 326, y: 212))
        p.addQuadCurve(to: CGPoint(x: 316, y: 212), control: CGPoint(x: 322, y: 217))
        p.addCurve(to: CGPoint(x: 277, y: 187), control1: CGPoint(x: 303, y: 202), control2: CGPoint(x: 290, y: 193))
        p.addCurve(to: CGPoint(x: 190, y: 301), control1: CGPoint(x: 263, y: 242), control2: CGPoint(x: 234, y: 279))
        p.addQuadCurve(to: CGPoint(x: 177, y: 299), control: CGPoint(x: 183, y: 306))
        p.addLine(to: CGPoint(x: 160, y: 278))
        p.addQuadCurve(to: CGPoint(x: 163, y: 267), control: CGPoint(x: 154, y: 271))
        p.addCurve(to: CGPoint(x: 234, y: 187), control1: CGPoint(x: 198, y: 251), control2: CGPoint(x: 222, y: 223))
        p.addLine(to: CGPoint(x: 250, y: 177))
        p.addCurve(to: CGPoint(x: 249, y: 122), control1: CGPoint(x: 272, y: 164), control2: CGPoint(x: 274, y: 137))
        p.addLine(to: CGPoint(x: 243, y: 119))
        p.addLine(to: CGPoint(x: 245, y: 66))
        p.addQuadCurve(to: CGPoint(x: 253, y: 57), control: CGPoint(x: 245, y: 57))
        p.closeSubpath()
        return p
    }

    private static func playTrianglePath() -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 115, y: 86))
        p.addCurve(to: CGPoint(x: 131, y: 77), control1: CGPoint(x: 115, y: 77), control2: CGPoint(x: 123, y: 72))
        p.addLine(to: CGPoint(x: 242, y: 141))
        p.addCurve(to: CGPoint(x: 242, y: 161), control1: CGPoint(x: 251, y: 146), control2: CGPoint(x: 251, y: 156))
        p.addLine(to: CGPoint(x: 131, y: 225))
        p.addCurve(to: CGPoint(x: 115, y: 216), control1: CGPoint(x: 123, y: 230), control2: CGPoint(x: 115, y: 225))
        p.closeSubpath()

        // Inner hollow cutout (even-odd fill rule).
        p.move(to: CGPoint(x: 138, y: 103))
        p.addLine(to: CGPoint(x: 218, y: 149))
        p.addQuadCurve(to: CGPoint(x: 218, y: 153), control: CGPoint(x: 221, y: 151))
        p.addLine(to: CGPoint(x: 138, y: 199))
        p.addQuadCurve(to: CGPoint(x: 135, y: 197), control: CGPoint(x: 135, y: 201))
        p.addLine(to: CGPoint(x: 135, y: 105))
        p.addQuadCurve(to: CGPoint(x: 138, y: 103), control: CGPoint(x: 135, y: 101))
        p.closeSubpath()
        return p
    }
}
