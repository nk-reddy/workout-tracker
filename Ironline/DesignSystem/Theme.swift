import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

public enum IronlineTheme {
    // MARK: - Brand Accent (Burnished Copper — Warm, Restrained, Crafted)

    public static let accent = Color.adaptive(dark: 0xD9743B, light: 0xA34818)
    public static let accentFill = Color.adaptive(dark: 0xD9743B, light: 0xB8541E)
    /// High-contrast ink for primary copper buttons (dark obsidian on #D9743B; white on #B8541E).
    public static let accentInk = Color.adaptive(dark: 0x111113, light: 0xFFFFFF)
    public static let accentSoft = Color.adaptive(dark: 0x261C16, light: 0xF5EBE4)

    // MARK: - Warm Neutral Surfaces (Obsidian Dark / Paper Light)

    public static let background = Color.adaptive(dark: 0x111113, light: 0xF7F6F3)
    public static let surface = Color.adaptive(dark: 0x1B1B1F, light: 0xFFFFFF)
    public static let surfaceElevated = Color.adaptive(dark: 0x25252B, light: 0xEFEDE8)
    public static let surfaceInput = Color.adaptive(dark: 0x232328, light: 0xF1EFEA)
    public static let border = Color.adaptive(dark: 0x2A2A31, light: 0xE8E5DF)
    public static let borderStrong = Color.adaptive(dark: 0x686872, light: 0x8C8880)

    /// Crisp 0.5pt warm hairline separator.
    public static let hairline = Color.adaptive(dark: 0x28282E, light: 0xE8E5DF)

    // MARK: - Typography Ink (Warm Neutrals, WCAG AA Verified)

    public static let textPrimary = Color.adaptive(dark: 0xF4F2EE, light: 0x161514)
    public static let textSecondary = Color.adaptive(dark: 0xA6A29B, light: 0x55524D)
    public static let textTertiary = Color.adaptive(dark: 0x918D86, light: 0x696660)

    // MARK: - Semantic Status (Muted Sage / Brick / Warm Amber)

    public static let success = Color.adaptive(dark: 0x3BA572, light: 0x1F7A4F)
    public static let successSoft = Color.adaptive(dark: 0x152720, light: 0xE3F2EB)
    public static let warning = Color.adaptive(dark: 0xD89B3C, light: 0x9E6608)
    public static let warningSoft = Color.adaptive(dark: 0x292114, light: 0xFBF1DF)
    public static let danger = Color.adaptive(dark: 0xD95C5C, light: 0xB83B3B)
    public static let dangerSoft = Color.adaptive(dark: 0x2A1818, light: 0xFBE9E9)
    public static let info = Color.adaptive(dark: 0x6B9AC4, light: 0x2F6490)
    public static let infoSoft = Color.adaptive(dark: 0x18212A, light: 0xE8F0F7)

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

    // MARK: - Native Typography & Tabular Numerals

    public static func heroNumber(_ size: CGFloat = 36) -> Font {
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
    public static let captionLabel = Font.caption.weight(.medium)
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
