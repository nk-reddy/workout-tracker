import SwiftUI

// MARK: - Button Styles

public struct IronlinePressStyle: ButtonStyle {
    public var pressedScale: CGFloat

    public init(pressedScale: CGFloat = 0.97) {
        self.pressedScale = pressedScale
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? pressedScale : 1.0)
            .opacity(configuration.isPressed ? 0.9 : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.72), value: configuration.isPressed)
    }
}

// MARK: - CardContainer

public struct CardContainer<Content: View>: View {
    private let padding: CGFloat
    private let cornerRadius: CGFloat
    private let isElevated: Bool
    private let borderColor: Color?
    private let fillColor: Color?
    private let content: Content

    public init(
        padding: CGFloat = IronlineTheme.spacingL,
        cornerRadius: CGFloat = IronlineTheme.cornerRadiusLarge,
        isElevated: Bool = false,
        borderColor: Color? = nil,
        fillColor: Color? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.padding = padding
        self.cornerRadius = cornerRadius
        self.isElevated = isElevated
        self.borderColor = borderColor
        self.fillColor = fillColor
        self.content = content()
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                shape.fill(
                    fillColor ?? (isElevated ? IronlineTheme.surfaceElevated : IronlineTheme.surface)
                )
            )
            .overlay(
                shape.strokeBorder(borderColor ?? IronlineTheme.border, lineWidth: 1)
            )
    }
}

// MARK: - PrimaryActionButton

public struct PrimaryActionButton: View {
    private let title: String
    private let icon: String?
    private let fullWidth: Bool
    private let minHeight: CGFloat
    private let isLoading: Bool
    private let isDisabled: Bool
    private let action: () -> Void

    public init(
        _ title: String,
        icon: String? = nil,
        fullWidth: Bool = true,
        minHeight: CGFloat = 52,
        isLoading: Bool = false,
        isDisabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.icon = icon
        self.fullWidth = fullWidth
        self.minHeight = max(48, minHeight)
        self.isLoading = isLoading
        self.isDisabled = isDisabled
        self.action = action
    }

    public init(
        title: String,
        icon: String? = nil,
        fullWidth: Bool = true,
        minHeight: CGFloat = 52,
        isLoading: Bool = false,
        isDisabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.init(
            title,
            icon: icon,
            fullWidth: fullWidth,
            minHeight: minHeight,
            isLoading: isLoading,
            isDisabled: isDisabled,
            action: action
        )
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: IronlineTheme.spacingS) {
                if isLoading {
                    ProgressView()
                        .tint(IronlineTheme.accentInk)
                } else if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: .bold))
                }
                Text(title)
                    .font(.system(size: 16, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .foregroundStyle(IronlineTheme.accentInk)
            .padding(.horizontal, IronlineTheme.spacingL)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: minHeight)
            .background(
                RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium, style: .continuous)
                    .fill(isDisabled ? IronlineTheme.accentFill.opacity(0.45) : IronlineTheme.accentFill)
            )
            .contentShape(RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium, style: .continuous))
        }
        .buttonStyle(IronlinePressStyle())
        .disabled(isDisabled || isLoading)
        .accessibilityLabel(title)
    }
}

// MARK: - SecondaryActionButton

public struct SecondaryActionButton: View {
    public enum Role {
        case standard
        case accent
        case destructive
    }

    private let title: String
    private let icon: String?
    private let role: Role
    private let fullWidth: Bool
    private let minHeight: CGFloat
    private let isDisabled: Bool
    private let action: () -> Void

    public init(
        _ title: String,
        icon: String? = nil,
        role: Role = .standard,
        fullWidth: Bool = true,
        minHeight: CGFloat = 48,
        isDisabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.icon = icon
        self.role = role
        self.fullWidth = fullWidth
        self.minHeight = max(IronlineTheme.minTouchTarget, minHeight)
        self.isDisabled = isDisabled
        self.action = action
    }

    public init(
        title: String,
        icon: String? = nil,
        role: Role = .standard,
        fullWidth: Bool = true,
        minHeight: CGFloat = 48,
        isDisabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.init(
            title,
            icon: icon,
            role: role,
            fullWidth: fullWidth,
            minHeight: minHeight,
            isDisabled: isDisabled,
            action: action
        )
    }

    private var foregroundColor: Color {
        switch role {
        case .standard: return IronlineTheme.textPrimary
        case .accent: return IronlineTheme.accent
        case .destructive: return IronlineTheme.danger
        }
    }

    private var backgroundColor: Color {
        switch role {
        case .standard: return IronlineTheme.surfaceElevated
        case .accent: return IronlineTheme.accentSoft
        case .destructive: return IronlineTheme.dangerSoft
        }
    }

    private var borderColor: Color {
        switch role {
        case .standard: return IronlineTheme.borderStrong
        case .accent: return IronlineTheme.accent.opacity(0.4)
        case .destructive: return IronlineTheme.danger.opacity(0.4)
        }
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: IronlineTheme.spacingS) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 15, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, IronlineTheme.spacingL)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: minHeight)
            .background(
                RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium, style: .continuous)
                    .fill(backgroundColor)
            )
            .overlay(
                RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: 1)
            )
            .opacity(isDisabled ? 0.5 : 1.0)
            .contentShape(RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium, style: .continuous))
        }
        .buttonStyle(IronlinePressStyle())
        .disabled(isDisabled)
        .accessibilityLabel(title)
    }
}

// MARK: - MetricTile

public struct MetricTile: View {
    private let title: String
    private let value: String
    private let subtitle: String?
    private let icon: String?
    private let tint: Color
    private let showsBackground: Bool

    public init(
        title: String,
        value: String,
        subtitle: String? = nil,
        icon: String? = nil,
        tint: Color = IronlineTheme.textPrimary,
        showsBackground: Bool = true
    ) {
        self.title = title
        self.value = value
        self.subtitle = subtitle
        self.icon = icon
        self.tint = tint
        self.showsBackground = showsBackground
    }

    public init(
        label: String,
        value: String,
        subtitle: String? = nil,
        icon: String? = nil,
        tint: Color = IronlineTheme.textPrimary,
        showsBackground: Bool = true
    ) {
        self.init(
            title: label,
            value: value,
            subtitle: subtitle,
            icon: icon,
            tint: tint,
            showsBackground: showsBackground
        )
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: IronlineTheme.spacingXS) {
            HStack(spacing: 5) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(tint == IronlineTheme.textPrimary ? IronlineTheme.textSecondary : tint)
                }
                Text(title.uppercased())
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(0.5)
                    .foregroundStyle(IronlineTheme.textSecondary)
                    .lineLimit(1)
            }

            Text(value)
                .font(IronlineTheme.metricNumber(22))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(IronlineTheme.textTertiary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(showsBackground ? IronlineTheme.spacingM : 0)
        .background {
            if showsBackground {
                RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium, style: .continuous)
                    .fill(IronlineTheme.surfaceElevated)
                    .overlay(
                        RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium, style: .continuous)
                            .strokeBorder(IronlineTheme.border, lineWidth: 1)
                    )
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - ChipTag

public struct ChipTag: View {
    private let text: String
    private let icon: String?
    private let color: Color
    private let background: Color?
    private let isSelected: Bool

    public init(
        _ text: String,
        icon: String? = nil,
        color: Color = IronlineTheme.textSecondary,
        background: Color? = nil,
        isSelected: Bool = false
    ) {
        self.text = text
        self.icon = icon
        self.color = color
        self.background = background
        self.isSelected = isSelected
    }

    public init(
        text: String,
        icon: String? = nil,
        color: Color = IronlineTheme.textSecondary,
        background: Color? = nil,
        isSelected: Bool = false
    ) {
        self.init(text, icon: icon, color: color, background: background, isSelected: isSelected)
    }

    public var body: some View {
        HStack(spacing: 4) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
            }
            Text(text)
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundStyle(isSelected ? IronlineTheme.accentInk : color)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            Capsule(style: .continuous)
                .fill(isSelected ? IronlineTheme.accentFill : (background ?? IronlineTheme.surfaceElevated))
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(
                    isSelected ? IronlineTheme.accentFill : IronlineTheme.border,
                    lineWidth: 1
                )
        )
    }
}

// MARK: - SectionHeader

public struct SectionHeader<Trailing: View>: View {
    private let title: String
    private let subtitle: String?
    private let trailing: Trailing

    public init(
        _ title: String,
        subtitle: String? = nil,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing()
    }

    public var body: some View {
        HStack(alignment: .center, spacing: IronlineTheme.spacingS) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(IronlineTheme.sectionTitle)
                    .foregroundStyle(IronlineTheme.textPrimary)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(IronlineTheme.textSecondary)
                }
            }
            Spacer(minLength: IronlineTheme.spacingS)
            trailing
        }
        .accessibilityElement(children: .contain)
    }
}

public extension SectionHeader where Trailing == EmptyView {
    init(_ title: String, subtitle: String? = nil) {
        self.init(title, subtitle: subtitle) { EmptyView() }
    }

    init(title: String, subtitle: String? = nil) {
        self.init(title, subtitle: subtitle) { EmptyView() }
    }
}

public struct SectionHeaderAction: View {
    private let title: String
    private let action: () -> Void

    public init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(IronlineTheme.accent)
                .frame(minHeight: IronlineTheme.minTouchTarget)
                .contentShape(Rectangle())
        }
    }
}

public extension SectionHeader where Trailing == SectionHeaderAction {
    init(
        _ title: String,
        subtitle: String? = nil,
        actionTitle: String,
        action: @escaping () -> Void
    ) {
        self.init(title, subtitle: subtitle) {
            SectionHeaderAction(actionTitle, action: action)
        }
    }
}

// MARK: - EmptyStateView

public struct EmptyStateView: View {
    private let icon: String
    private let title: String
    private let message: String
    private let actionTitle: String?
    private let actionIcon: String?
    private let action: (() -> Void)?

    public init(
        icon: String,
        title: String,
        message: String,
        actionTitle: String? = nil,
        actionIcon: String? = nil,
        action: (() -> Void)? = nil
    ) {
        self.icon = icon
        self.title = title
        self.message = message
        self.actionTitle = actionTitle
        self.actionIcon = actionIcon
        self.action = action
    }

    public var body: some View {
        VStack(spacing: IronlineTheme.spacingM) {
            ZStack {
                Circle()
                    .fill(IronlineTheme.accentSoft)
                    .frame(width: 64, height: 64)
                Image(systemName: icon)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(IronlineTheme.accent)
            }

            VStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(IronlineTheme.textPrimary)
                    .multilineTextAlignment(.center)

                Text(message)
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(IronlineTheme.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, IronlineTheme.spacingS)

            if let actionTitle, let action {
                PrimaryActionButton(actionTitle, icon: actionIcon, fullWidth: false, action: action)
                    .padding(.top, IronlineTheme.spacingXS)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, IronlineTheme.spacingXL)
        .padding(.horizontal, IronlineTheme.spacingL)
        .accessibilityElement(children: .contain)
    }
}

// MARK: - ProgressBarView

public struct ProgressBarView: View {
    private let progress: Double
    private let height: CGFloat
    private let tint: Color
    private let trackColor: Color

    public init(
        progress: Double,
        height: CGFloat = 8,
        tint: Color = IronlineTheme.accentFill,
        trackColor: Color = IronlineTheme.surfaceElevated
    ) {
        self.progress = progress.isFinite ? min(max(progress, 0), 1) : 0
        self.height = max(2, height)
        self.tint = tint
        self.trackColor = trackColor
    }

    public init(
        progress: Double,
        height: CGFloat = 8,
        color: Color,
        trackColor: Color = IronlineTheme.surfaceElevated
    ) {
        self.init(progress: progress, height: height, tint: color, trackColor: trackColor)
    }

    public var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(trackColor)
                Capsule(style: .continuous)
                    .fill(tint)
                    .frame(width: max(progress > 0 ? height : 0, width * progress))
                    .animation(.easeOut(duration: 0.25), value: progress)
            }
        }
        .frame(height: height)
        .accessibilityLabel("Progress")
        .accessibilityValue("\(Int((progress * 100).rounded())) percent")
    }
}

// MARK: - InlineBadge

public struct InlineBadge: View {
    private let text: String
    private let icon: String?
    private let foreground: Color
    private let background: Color

    public init(
        _ text: String,
        icon: String? = nil,
        foreground: Color = IronlineTheme.accentInk,
        background: Color = IronlineTheme.accentFill
    ) {
        self.text = text
        self.icon = icon
        self.foreground = foreground
        self.background = background
    }

    public init(
        text: String,
        icon: String? = nil,
        tint: Color
    ) {
        self.init(text, icon: icon, foreground: tint, background: tint.opacity(0.16))
    }

    public init(
        text: String,
        icon: String? = nil,
        color: Color
    ) {
        self.init(text, icon: icon, foreground: color, background: color.opacity(0.16))
    }

    public var body: some View {
        HStack(spacing: 3) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .bold))
            }
            Text(text)
                .font(.system(size: 11, weight: .bold))
                .tracking(0.3)
                .lineLimit(1)
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(
            Capsule(style: .continuous)
                .fill(background)
        )
    }
}

// MARK: - RingProgressView

public struct RingProgressView: View {
    private let progress: Double
    private let lineWidth: CGFloat
    private let tint: Color
    private let trackColor: Color

    public init(
        progress: Double,
        lineWidth: CGFloat = 12,
        tint: Color = IronlineTheme.accentFill,
        trackColor: Color = IronlineTheme.surfaceElevated
    ) {
        self.progress = progress.isFinite ? min(max(progress, 0), 1) : 0
        self.lineWidth = max(2, lineWidth)
        self.tint = tint
        self.trackColor = trackColor
    }

    public init(
        progress: Double,
        lineWidth: CGFloat = 12,
        color: Color,
        trackColor: Color = IronlineTheme.surfaceElevated
    ) {
        self.init(progress: progress, lineWidth: lineWidth, tint: color, trackColor: trackColor)
    }

    public var body: some View {
        ZStack {
            Circle()
                .stroke(trackColor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            Circle()
                .trim(from: 0, to: progress)
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.25), value: progress)
        }
        .accessibilityLabel("Progress ring")
        .accessibilityValue("\(Int((progress * 100).rounded())) percent")
    }
}
