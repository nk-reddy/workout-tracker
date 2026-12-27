import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

public enum IronlineTheme {
    // MARK: - Brand Palette

    public static let limeHex: UInt = 0xC6FF2E
    public static let limeLightModeTextHex: UInt = 0x3E6B00

    public static let accent = Color.adaptive(dark: 0xC6FF2E, light: 0x4A7D00)
    public static let accentFill = Color(hex: 0xC6FF2E)
    public static let accentInk = Color(hex: 0x0B0C0E)
    public static let accentSoft = Color.adaptive(dark: 0x222D0D, light: 0xEAF6C7)

    // MARK: - Surfaces

    public static let background = Color.adaptive(dark: 0x0B0C0E, light: 0xF5F6F3)
    public static let surface = Color.adaptive(dark: 0x14161A, light: 0xFFFFFF)
    public static let surfaceElevated = Color.adaptive(dark: 0x1C1F26, light: 0xECEEE8)
    public static let surfaceInput = Color.adaptive(dark: 0x191C22, light: 0xF1F3EE)
    public static let border = Color.adaptive(dark: 0x272B34, light: 0xD7DCD2)
    public static let borderStrong = Color.adaptive(dark: 0x383E4B, light: 0xBDC5B6)

    // MARK: - Typography Ink

    public static let textPrimary = Color.adaptive(dark: 0xF4F6F8, light: 0x111315)
    public static let textSecondary = Color.adaptive(dark: 0x9AA3B2, light: 0x56606C)
    public static let textTertiary = Color.adaptive(dark: 0x677080, light: 0x7A8390)

    // MARK: - Semantic Status

    public static let success = Color.adaptive(dark: 0x34E399, light: 0x0F8A57)
    public static let successSoft = Color.adaptive(dark: 0x0F2B20, light: 0xDDF7EB)
    public static let warning = Color.adaptive(dark: 0xFFB020, light: 0xB86B00)
    public static let warningSoft = Color.adaptive(dark: 0x2E2109, light: 0xFFF1D6)
    public static let danger = Color.adaptive(dark: 0xFF5A5F, light: 0xC8282D)
    public static let dangerSoft = Color.adaptive(dark: 0x2F1315, light: 0xFDE4E5)
    public static let info = Color.adaptive(dark: 0x38D4FF, light: 0x007599)
    public static let infoSoft = Color.adaptive(dark: 0x0D2630, light: 0xDCF5FC)

    // MARK: - Radii & Spacing

    public static let cornerRadiusSmall: CGFloat = 10
    public static let cornerRadiusMedium: CGFloat = 14
    public static let cornerRadiusLarge: CGFloat = 20

    public static let spacingXS: CGFloat = 4
    public static let spacingS: CGFloat = 8
    public static let spacingM: CGFloat = 12
    public static let spacingL: CGFloat = 16
    public static let spacingXL: CGFloat = 24

    public static let minTouchTarget: CGFloat = 44

    // MARK: - Fonts

    public static func heroNumber(_ size: CGFloat = 42) -> Font {
        .system(size: size, weight: .bold, design: .rounded).monospacedDigit()
    }

    public static func metricNumber(_ size: CGFloat = 22) -> Font {
        .system(size: size, weight: .bold, design: .rounded).monospacedDigit()
    }

    public static func tabularBody(_ weight: Font.Weight = .semibold) -> Font {
        .system(size: 16, weight: weight, design: .rounded).monospacedDigit()
    }

    public static let screenTitle = Font.system(size: 30, weight: .bold, design: .default)
    public static let sectionTitle = Font.system(size: 18, weight: .bold, design: .default)
    public static let cardTitle = Font.system(size: 16, weight: .semibold, design: .default)
    public static let captionLabel = Font.system(size: 12, weight: .semibold, design: .default)
}

public extension Color {
    init(hex: UInt, alpha: Double = 1.0) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: alpha
        )
    }

    static func adaptive(dark: UInt, light: UInt, alpha: Double = 1.0) -> Color {
        #if canImport(UIKit)
        return Color(UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255.0,
                green: CGFloat((hex >> 8) & 0xFF) / 255.0,
                blue: CGFloat(hex & 0xFF) / 255.0,
                alpha: alpha
            )
        })
        #else
        return Color(hex: dark, alpha: alpha)
        #endif
    }
}

public extension ThemeMode {
    var colorScheme: ColorScheme? {
        switch self {
        case .dark: return .dark
        case .light: return .light
        case .system: return nil
        }
    }
}
