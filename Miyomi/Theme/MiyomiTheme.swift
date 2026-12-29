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

/// Exact Material 3 color themes ported from Miyomi Android.
enum AppColorTheme: String, CaseIterable, Identifiable, Codable {
    case `default`
    case catppuccin
    case tokyoNight
    case nord
    case midnightDusk
    case tako

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .default: return "Default"
        case .catppuccin: return "Catppuccin"
        case .tokyoNight: return "Tokyo Night"
        case .nord: return "Nord"
        case .midnightDusk: return "Midnight Dusk"
        case .tako: return "Tako"
        }
    }
}

/// Complete Material 3 palette mirroring Android's `MaterialTheme.colorScheme`.
struct MiyomiPalette: Equatable {
    let primary: Color
    let onPrimary: Color
    let primaryContainer: Color
    let onPrimaryContainer: Color
    let secondary: Color
    let onSecondary: Color
    let secondaryContainer: Color
    let onSecondaryContainer: Color
    let tertiary: Color
    let onTertiary: Color
    let background: Color
    let onBackground: Color
    let surface: Color
    let onSurface: Color
    let surfaceVariant: Color
    let onSurfaceVariant: Color
    let surfaceContainerLowest: Color
    let surfaceContainerLow: Color
    let surfaceContainer: Color
    let surfaceContainerHigh: Color
    let surfaceContainerHighest: Color
    let outline: Color
    let outlineVariant: Color
    let error: Color
    let onError: Color

    func withAmoled(_ enabled: Bool) -> MiyomiPalette {
        guard enabled else { return self }
        return MiyomiPalette(
            primary: primary,
            onPrimary: onPrimary,
            primaryContainer: primaryContainer,
            onPrimaryContainer: onPrimaryContainer,
            secondary: secondary,
            onSecondary: onSecondary,
            secondaryContainer: secondaryContainer,
            onSecondaryContainer: onSecondaryContainer,
            tertiary: tertiary,
            onTertiary: onTertiary,
            background: .black,
            onBackground: onBackground,
            surface: .black,
            onSurface: onSurface,
            surfaceVariant: Color(hex: 0x0C0C0C),
            onSurfaceVariant: onSurfaceVariant,
            surfaceContainerLowest: .black,
            surfaceContainerLow: Color(hex: 0x09090B),
            surfaceContainer: Color(hex: 0x0F0F12),
            surfaceContainerHigh: Color(hex: 0x16161A),
            surfaceContainerHighest: Color(hex: 0x1E1E24),
            outline: outline,
            outlineVariant: outlineVariant,
            error: error,
            onError: onError
        )
    }
}

private struct MiyomiPaletteKey: EnvironmentKey {
    static let defaultValue: MiyomiPalette = MiyomiTheme.palette(for: .dark, theme: .default, amoled: false)
}

extension EnvironmentValues {
    var miyomiPalette: MiyomiPalette {
        get { self[MiyomiPaletteKey.self] }
        set { self[MiyomiPaletteKey.self] = newValue }
    }
}

enum MiyomiTheme {
    /// Miyomi brand yellow (#F4C542) — reserved for logo mark & brand accents.
    static let accent = Color(hex: 0xF4C542)

    /// Charcoal dark brand surface (#17191C).
    static let darkSurface = Color(hex: 0x17191C)

    /// Off-white light brand surface (#FAFAF8).
    static let lightSurface = Color(hex: 0xFAFAF8)

    /// Matches Android BrowseFavoriteCoverAlpha.
    static let libraryCoverDimAlpha: Double = 0.34

    /// Bottom padding reserve so scroll content clears the floating pill tab bar.
    static let floatingTabBarClearance: CGFloat = 92

    static func adaptiveAccent(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? Color(hex: 0xB0C6FF) : Color(hex: 0x0058CA)
    }

    static func palette(for colorScheme: ColorScheme, theme: AppColorTheme, amoled: Bool) -> MiyomiPalette {
        let base: MiyomiPalette
        switch (theme, colorScheme) {
        // MARK: Default (TachiyomiColorScheme)
        case (.default, .dark):
            base = MiyomiPalette(
                primary: Color(hex: 0xB0C6FF),
                onPrimary: Color(hex: 0x002D6E),
                primaryContainer: Color(hex: 0x00429B),
                onPrimaryContainer: Color(hex: 0xD9E2FF),
                secondary: Color(hex: 0xB0C6FF),
                onSecondary: Color(hex: 0x002D6E),
                secondaryContainer: Color(hex: 0x00429B),
                onSecondaryContainer: Color(hex: 0xD9E2FF),
                tertiary: Color(hex: 0x7ADC77),
                onTertiary: Color(hex: 0x003909),
                background: Color(hex: 0x1B1B1F),
                onBackground: Color(hex: 0xE3E2E6),
                surface: Color(hex: 0x1B1B1F),
                onSurface: Color(hex: 0xE3E2E6),
                surfaceVariant: Color(hex: 0x211F26),
                onSurfaceVariant: Color(hex: 0xC5C6D0),
                surfaceContainerLowest: Color(hex: 0x1A181D),
                surfaceContainerLow: Color(hex: 0x1E1C22),
                surfaceContainer: Color(hex: 0x211F26),
                surfaceContainerHigh: Color(hex: 0x292730),
                surfaceContainerHighest: Color(hex: 0x302E38),
                outline: Color(hex: 0x8F9099),
                outlineVariant: Color(hex: 0x44464F),
                error: Color(hex: 0xFFB4AB),
                onError: Color(hex: 0x690005)
            )
        case (.default, .light):
            base = MiyomiPalette(
                primary: Color(hex: 0x0058CA),
                onPrimary: .white,
                primaryContainer: Color(hex: 0xD9E2FF),
                onPrimaryContainer: Color(hex: 0x001945),
                secondary: Color(hex: 0x0058CA),
                onSecondary: .white,
                secondaryContainer: Color(hex: 0xD9E2FF),
                onSecondaryContainer: Color(hex: 0x001945),
                tertiary: Color(hex: 0x006E1B),
                onTertiary: .white,
                background: Color(hex: 0xFEFBFF),
                onBackground: Color(hex: 0x1B1B1F),
                surface: Color(hex: 0xFEFBFF),
                onSurface: Color(hex: 0x1B1B1F),
                surfaceVariant: Color(hex: 0xF3EDF7),
                onSurfaceVariant: Color(hex: 0x44464F),
                surfaceContainerLowest: Color(hex: 0xF5F1F8),
                surfaceContainerLow: Color(hex: 0xF7F2FA),
                surfaceContainer: Color(hex: 0xF3EDF7),
                surfaceContainerHigh: Color(hex: 0xFCF7FF),
                surfaceContainerHighest: Color(hex: 0xECE6F0),
                outline: Color(hex: 0x757780),
                outlineVariant: Color(hex: 0xC5C6D0),
                error: Color(hex: 0xBA1A1A),
                onError: .white
            )

        // MARK: Catppuccin
        case (.catppuccin, .dark):
            base = MiyomiPalette(
                primary: Color(hex: 0xCBA6F7),
                onPrimary: Color(hex: 0x11111B),
                primaryContainer: Color(hex: 0xCBA6F7),
                onPrimaryContainer: Color(hex: 0x11111B),
                secondary: Color(hex: 0xB4BEFE),
                onSecondary: Color(hex: 0x11111B),
                secondaryContainer: Color(hex: 0x313244),
                onSecondaryContainer: Color(hex: 0xCBA6F7),
                tertiary: Color(hex: 0xA6E3A1),
                onTertiary: Color(hex: 0x11111B),
                background: Color(hex: 0x181825),
                onBackground: Color(hex: 0xCDD6F4),
                surface: Color(hex: 0x181825),
                onSurface: Color(hex: 0xCDD6F4),
                surfaceVariant: Color(hex: 0x1E1E2E),
                onSurfaceVariant: Color(hex: 0xCDD6F4),
                surfaceContainerLowest: Color(hex: 0x181825),
                surfaceContainerLow: Color(hex: 0x1E1E2E),
                surfaceContainer: Color(hex: 0x1E1E2E),
                surfaceContainerHigh: Color(hex: 0x1E1E2E),
                surfaceContainerHighest: Color(hex: 0x313244),
                outline: Color(hex: 0xCBA6F7),
                outlineVariant: Color(hex: 0x585B70),
                error: Color(hex: 0xF38BA8),
                onError: Color(hex: 0x11111B)
            )
        case (.catppuccin, .light):
            base = MiyomiPalette(
                primary: Color(hex: 0x8839EF),
                onPrimary: Color(hex: 0xDCE0E8),
                primaryContainer: Color(hex: 0x8839EF),
                onPrimaryContainer: Color(hex: 0xDCE0E8),
                secondary: Color(hex: 0x7287FD),
                onSecondary: Color(hex: 0xDCE0E8),
                secondaryContainer: Color(hex: 0xCDD0DA),
                onSecondaryContainer: Color(hex: 0x8839EF),
                tertiary: Color(hex: 0x40A02B),
                onTertiary: Color(hex: 0xDCE0E8),
                background: Color(hex: 0xE6E9EF),
                onBackground: Color(hex: 0x4C4F69),
                surface: Color(hex: 0xE6E9EF),
                onSurface: Color(hex: 0x4C4F69),
                surfaceVariant: Color(hex: 0xEFF1F5),
                onSurfaceVariant: Color(hex: 0x4C4F69),
                surfaceContainerLowest: Color(hex: 0xE6E9EF),
                surfaceContainerLow: Color(hex: 0xEFF1F5),
                surfaceContainer: Color(hex: 0xEFF1F5),
                surfaceContainerHigh: Color(hex: 0xEFF1F5),
                surfaceContainerHighest: Color(hex: 0xCDD0DA),
                outline: Color(hex: 0x8839EF),
                outlineVariant: Color(hex: 0xACB0BE),
                error: Color(hex: 0xD20F39),
                onError: Color(hex: 0xDCE0E8)
            )

        // MARK: Tokyo Night
        case (.tokyoNight, .dark):
            base = MiyomiPalette(
                primary: Color(hex: 0x82AAFF),
                onPrimary: Color(hex: 0x1B1D2B),
                primaryContainer: Color(hex: 0x444A73),
                onPrimaryContainer: Color(hex: 0x9AB8FF),
                secondary: Color(hex: 0x86E1FC),
                onSecondary: Color(hex: 0x1B1D2B),
                secondaryContainer: Color(hex: 0x444A73),
                onSecondaryContainer: Color(hex: 0xB2EBFF),
                tertiary: Color(hex: 0xC099FF),
                onTertiary: Color(hex: 0x1B1D2B),
                background: Color(hex: 0x222436),
                onBackground: Color(hex: 0xC8D3F5),
                surface: Color(hex: 0x222436),
                onSurface: Color(hex: 0xC8D3F5),
                surfaceVariant: Color(hex: 0x444A73),
                onSurfaceVariant: Color(hex: 0x828BB8),
                surfaceContainerLowest: Color(hex: 0x1E202F),
                surfaceContainerLow: Color(hex: 0x292C44),
                surfaceContainer: Color(hex: 0x2D304B),
                surfaceContainerHigh: Color(hex: 0x363B5D),
                surfaceContainerHighest: Color(hex: 0x3F466F),
                outline: Color(hex: 0x828BB8),
                outlineVariant: Color(hex: 0x444A73),
                error: Color(hex: 0xFFFF757F & 0xFFFFFF),
                onError: Color(hex: 0x1B1D2B)
            )
        case (.tokyoNight, .light):
            base = MiyomiPalette(
                primary: Color(hex: 0x2E7DE9),
                onPrimary: .white,
                primaryContainer: Color(hex: 0x92A6D5),
                onPrimaryContainer: Color(hex: 0x15386A),
                secondary: Color(hex: 0x007197),
                onSecondary: .white,
                secondaryContainer: Color(hex: 0xA9C6D3),
                onSecondaryContainer: Color(hex: 0x006A83),
                tertiary: Color(hex: 0x9854F1),
                onTertiary: .white,
                background: Color(hex: 0xE1E2E7),
                onBackground: Color(hex: 0x3760BF),
                surface: Color(hex: 0xE1E2E7),
                onSurface: Color(hex: 0x3760BF),
                surfaceVariant: Color(hex: 0xC4C8DA),
                onSurfaceVariant: Color(hex: 0x6172B0),
                surfaceContainerLowest: Color(hex: 0xE4E5E9),
                surfaceContainerLow: Color(hex: 0xD0D5E3),
                surfaceContainer: Color(hex: 0xC1C9DF),
                surfaceContainerHigh: Color(hex: 0xC4C8DA),
                surfaceContainerHighest: Color(hex: 0xA1A6C5),
                outline: Color(hex: 0x68709A),
                outlineVariant: Color(hex: 0xA8AECB),
                error: Color(hex: 0xF52A65),
                onError: .white
            )

        // MARK: Nord
        case (.nord, .dark):
            base = MiyomiPalette(
                primary: Color(hex: 0x88C0D0),
                onPrimary: Color(hex: 0x2E3440),
                primaryContainer: Color(hex: 0x88C0D0),
                onPrimaryContainer: Color(hex: 0x2E3440),
                secondary: Color(hex: 0x81A1C1),
                onSecondary: Color(hex: 0x2E3440),
                secondaryContainer: Color(hex: 0x506275),
                onSecondaryContainer: Color(hex: 0x88C0D0),
                tertiary: Color(hex: 0x5E81AC),
                onTertiary: .black,
                background: Color(hex: 0x2E3440),
                onBackground: Color(hex: 0xECEFF4),
                surface: Color(hex: 0x2E3440),
                onSurface: Color(hex: 0xECEFF4),
                surfaceVariant: Color(hex: 0x414C5C),
                onSurfaceVariant: Color(hex: 0xECEFF4),
                surfaceContainerLowest: Color(hex: 0x373F4D),
                surfaceContainerLow: Color(hex: 0x3E4756),
                surfaceContainer: Color(hex: 0x414C5C),
                surfaceContainerHigh: Color(hex: 0x4E5766),
                surfaceContainerHighest: Color(hex: 0x505968),
                outline: Color(hex: 0x6D717B),
                outlineVariant: Color(hex: 0x90939A),
                error: Color(hex: 0xBF616A),
                onError: Color(hex: 0x2E3440)
            )
        case (.nord, .light):
            base = MiyomiPalette(
                primary: Color(hex: 0x5E81AC),
                onPrimary: .white,
                primaryContainer: Color(hex: 0x5E81AC),
                onPrimaryContainer: .white,
                secondary: Color(hex: 0x81A1C1),
                onSecondary: Color(hex: 0x2E3440),
                secondaryContainer: Color(hex: 0x91B4D7),
                onSecondaryContainer: Color(hex: 0x2E3440),
                tertiary: Color(hex: 0x88C0D0),
                onTertiary: Color(hex: 0x2E3440),
                background: Color(hex: 0xECEFF4),
                onBackground: Color(hex: 0x2E3440),
                surface: Color(hex: 0xE5E9F0),
                onSurface: Color(hex: 0x2E3440),
                surfaceVariant: Color(hex: 0xDAE0EA),
                onSurfaceVariant: Color(hex: 0x2E3440),
                surfaceContainerLowest: Color(hex: 0xD1D7E0),
                surfaceContainerLow: Color(hex: 0xD6DCE6),
                surfaceContainer: Color(hex: 0xDAE0EA),
                surfaceContainerHigh: Color(hex: 0xE9EDF3),
                surfaceContainerHighest: Color(hex: 0xF2F4F8),
                outline: Color(hex: 0x2E3440),
                outlineVariant: Color(hex: 0xD8DEE9),
                error: Color(hex: 0xBF616A),
                onError: Color(hex: 0xECEFF4)
            )

        // MARK: Midnight Dusk
        case (.midnightDusk, .dark):
            base = MiyomiPalette(
                primary: Color(hex: 0xF02475),
                onPrimary: .white,
                primaryContainer: Color(hex: 0xBD1C5C),
                onPrimaryContainer: .white,
                secondary: Color(hex: 0xF02475),
                onSecondary: Color(hex: 0x16151D),
                secondaryContainer: Color(hex: 0x66183C),
                onSecondaryContainer: Color(hex: 0xF02475),
                tertiary: Color(hex: 0x55971C),
                onTertiary: Color(hex: 0x16151D),
                background: Color(hex: 0x16151D),
                onBackground: Color(hex: 0xE5E1E5),
                surface: Color(hex: 0x16151D),
                onSurface: Color(hex: 0xE5E1E5),
                surfaceVariant: Color(hex: 0x281624),
                onSurfaceVariant: Color(hex: 0xD6C1C4),
                surfaceContainerLowest: Color(hex: 0x221320),
                surfaceContainerLow: Color(hex: 0x251522),
                surfaceContainer: Color(hex: 0x281624),
                surfaceContainerHigh: Color(hex: 0x2D1C2A),
                surfaceContainerHighest: Color(hex: 0x2F1F2C),
                outline: Color(hex: 0x9F8C8F),
                outlineVariant: Color(hex: 0x4A363B),
                error: Color(hex: 0xFFB4AB),
                onError: Color(hex: 0x690005)
            )
        case (.midnightDusk, .light):
            base = MiyomiPalette(
                primary: Color(hex: 0xBB0054),
                onPrimary: .white,
                primaryContainer: Color(hex: 0xFFD9E1),
                onPrimaryContainer: Color(hex: 0x3F0017),
                secondary: Color(hex: 0xBB0054),
                onSecondary: .white,
                secondaryContainer: Color(hex: 0xEFBAD4),
                onSecondaryContainer: Color(hex: 0xD1377C),
                tertiary: Color(hex: 0x006638),
                onTertiary: .white,
                background: Color(hex: 0xFFFBFF),
                onBackground: Color(hex: 0x1C1B1F),
                surface: Color(hex: 0xFFFBFF),
                onSurface: Color(hex: 0x1C1B1F),
                surfaceVariant: Color(hex: 0xF9E6F1),
                onSurfaceVariant: Color(hex: 0x524346),
                surfaceContainerLowest: Color(hex: 0xDAC0CD),
                surfaceContainerLow: Color(hex: 0xE8D1DD),
                surfaceContainer: Color(hex: 0xF9E6F1),
                surfaceContainerHigh: Color(hex: 0xFCF3F8),
                surfaceContainerHighest: Color(hex: 0xFEF9FC),
                outline: Color(hex: 0x847376),
                outlineVariant: Color(hex: 0xD6C1C4),
                error: Color(hex: 0xBA1A1A),
                onError: .white
            )

        // MARK: Tako
        case (.tako, .dark):
            base = MiyomiPalette(
                primary: Color(hex: 0xF3B375),
                onPrimary: Color(hex: 0x38294E),
                primaryContainer: Color(hex: 0xF3B375),
                onPrimaryContainer: Color(hex: 0x38294E),
                secondary: Color(hex: 0xF3B375),
                onSecondary: Color(hex: 0x38294E),
                secondaryContainer: Color(hex: 0x5C4D4B),
                onSecondaryContainer: Color(hex: 0xF3B375),
                tertiary: Color(hex: 0x66577E),
                onTertiary: Color(hex: 0xF3B375),
                background: Color(hex: 0x21212E),
                onBackground: Color(hex: 0xE3E0F2),
                surface: Color(hex: 0x21212E),
                onSurface: Color(hex: 0xE3E0F2),
                surfaceVariant: Color(hex: 0x2A2A3C),
                onSurfaceVariant: Color(hex: 0xCBC4CE),
                surfaceContainerLowest: Color(hex: 0x20202E),
                surfaceContainerLow: Color(hex: 0x262636),
                surfaceContainer: Color(hex: 0x2A2A3C),
                surfaceContainerHigh: Color(hex: 0x303044),
                surfaceContainerHighest: Color(hex: 0x36364D),
                outline: Color(hex: 0x958F99),
                outlineVariant: Color(hex: 0x4A4552),
                error: Color(hex: 0xFFB4AB),
                onError: Color(hex: 0x690005)
            )
        case (.tako, .light):
            base = MiyomiPalette(
                primary: Color(hex: 0x66577E),
                onPrimary: Color(hex: 0xF3B375),
                primaryContainer: Color(hex: 0x66577E),
                onPrimaryContainer: Color(hex: 0xF3B375),
                secondary: Color(hex: 0x66577E),
                onSecondary: Color(hex: 0xF3B375),
                secondaryContainer: Color(hex: 0xC8BED0),
                onSecondaryContainer: Color(hex: 0x66577E),
                tertiary: Color(hex: 0xF3B375),
                onTertiary: Color(hex: 0x574360),
                background: Color(hex: 0xF7F5FF),
                onBackground: Color(hex: 0x1B1B22),
                surface: Color(hex: 0xF7F5FF),
                onSurface: Color(hex: 0x1B1B22),
                surfaceVariant: Color(hex: 0xE8E0EB),
                onSurfaceVariant: Color(hex: 0x49454E),
                surfaceContainerLowest: Color(hex: 0xD7D0DA),
                surfaceContainerLow: Color(hex: 0xDFD8E2),
                surfaceContainer: Color(hex: 0xE8E0EB),
                surfaceContainerHigh: Color(hex: 0xEEE6F1),
                surfaceContainerHighest: Color(hex: 0xF7EEFA),
                outline: Color(hex: 0x7A757E),
                outlineVariant: Color(hex: 0xCBC4CE),
                error: Color(hex: 0xBA1A1A),
                onError: .white
            )
        }
        return base.withAmoled(colorScheme == .dark && amoled)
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
