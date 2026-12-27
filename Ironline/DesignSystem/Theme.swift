import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

public enum IronlineTheme {
    // MARK: - Brand Accent (Restrained Functional Electric Lime)

    public static let limeHex: UInt = 0xBFFF2E
    public static let limeLightModeTextHex: UInt = 0x3F6E00

    public static let accent = Color.adaptive(dark: 0xBFFF2E, light: 0x487A00)
    public static let accentFill = Color(hex: 0xBFFF2E)
    public static let accentInk = Color(hex: 0x0A0B0D)
    public static let accentSoft = Color.adaptive(dark: 0x1E280B, light: 0xEAF5CA)

    // MARK: - Receding Neutral Surfaces (Dark-First + Calm Light Parity)

    public static let background = Color.adaptive(dark: 0x0A0B0D, light: 0xF7F7F5)
    public static let surface = Color.adaptive(dark: 0x131519, light: 0xFFFFFF)
    public static let surfaceElevated = Color.adaptive(dark: 0x1C1F26, light: 0xEFEFE9)
    public static let surfaceInput = Color.adaptive(dark: 0x181B21, light: 0xF0F1EC)
    public static let border = Color.adaptive(dark: 0x23262E, light: 0xE2E4DE)
    public static let borderStrong = Color.adaptive(dark: 0x323743, light: 0xC8CCC2)

    /// Crisp 0.5pt hairline divider color for list-first V2 layouts.
    public static let hairline = Color.adaptive(dark: 0x22252D, light: 0xE4E6E0)

    // MARK: - Typography Ink

    public static let textPrimary = Color.adaptive(dark: 0xF3F4F6, light: 0x111315)
    public static let textSecondary = Color.adaptive(dark: 0x949BA8, light: 0x5A616D)
    public static let textTertiary = Color.adaptive(dark: 0x7D8594, light: 0x5F6672)

    // MARK: - Semantic Status (Muted, Non-Competing)

    public static let success = Color.adaptive(dark: 0x34D399, light: 0x0E7E50)
    public static let successSoft = Color.adaptive(dark: 0x0E241B, light: 0xDEF4EA)
    public static let warning = Color.adaptive(dark: 0xF5A623, light: 0xA86400)
    public static let warningSoft = Color.adaptive(dark: 0x291D09, light: 0xFDF0D5)
    public static let danger = Color.adaptive(dark: 0xF25C62, light: 0xC02A30)
    public static let dangerSoft = Color.adaptive(dark: 0x2B1214, light: 0xFCE4E5)
    public static let info = Color.adaptive(dark: 0x45C7F2, light: 0x007196)
    public static let infoSoft = Color.adaptive(dark: 0x0C222B, light: 0xDCF3FA)

    // MARK: - Radii & Spacing

    public static let cornerRadiusSmall: CGFloat = 8
    public static let cornerRadiusMedium: CGFloat = 12
    public static let cornerRadiusLarge: CGFloat = 16

    public static let spacingXS: CGFloat = 4
    public static let spacingS: CGFloat = 8
    public static let spacingM: CGFloat = 12
    public static let spacingL: CGFloat = 16
    public static let spacingXL: CGFloat = 24

    public static let minTouchTarget: CGFloat = 44

    // MARK: - Dynamic Type & Numeric Fonts

    public static func heroNumber(_ size: CGFloat = 38) -> Font {
        .system(size: size, weight: .bold, design: .rounded).monospacedDigit()
    }

    public static func metricNumber(_ size: CGFloat = 22) -> Font {
        .system(size: size, weight: .semibold, design: .rounded).monospacedDigit()
    }

    public static func tabularBody(_ weight: Font.Weight = .medium) -> Font {
        .system(.body, design: .rounded).weight(weight).monospacedDigit()
    }

    public static let screenTitle = Font.largeTitle.weight(.bold)
    public static let sectionTitle = Font.headline
    public static let cardTitle = Font.body.weight(.semibold)
    public static let captionLabel = Font.caption.weight(.semibold)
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
