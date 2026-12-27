#if canImport(ActivityKit) && canImport(WidgetKit) && os(iOS)
import ActivityKit
import SwiftUI
import WidgetKit

private enum WidgetPalette {
    static let lime = Color(red: 0xBF / 255.0, green: 0xFF / 255.0, blue: 0x2E / 255.0)
    static let background = Color(red: 0x0A / 255.0, green: 0x0B / 255.0, blue: 0x0D / 255.0)
    static let surface = Color(red: 0x13 / 255.0, green: 0x15 / 255.0, blue: 0x19 / 255.0)
    static let textPrimary = Color(red: 0xF3 / 255.0, green: 0xF4 / 255.0, blue: 0xF6 / 255.0)
    static let textSecondary = Color(red: 0x94 / 255.0, green: 0x9B / 255.0, blue: 0xA8 / 255.0)
    static let pausedAmber = Color(red: 0xF5 / 255.0, green: 0xA6 / 255.0, blue: 0x23 / 255.0)
}

private func formatSeconds(_ seconds: Int) -> String {
    let safe = max(0, seconds)
    let minutes = safe / 60
    let remainder = safe % 60
    return String(format: "%d:%02d", minutes, remainder)
}

private func timerRange(for state: RestTimerAttributes.ContentState) -> ClosedRange<Date> {
    let duration = TimeInterval(max(1, state.totalDurationSeconds))
    let end = state.endDate
    let start = end.addingTimeInterval(-duration)
    return start < end ? start...end : end...end.addingTimeInterval(1)
}

private func pausedProgress(for state: RestTimerAttributes.ContentState) -> Double {
    let total = Double(max(1, state.totalDurationSeconds))
    let remaining = Double(max(0, state.pausedRemainingSeconds ?? 0))
    return min(max(remaining / total, 0), 1)
}

struct RestTimerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RestTimerAttributes.self) { context in
            LockScreenRestTimerView(state: context.state)
                .activityBackgroundTint(WidgetPalette.background)
                .activitySystemActionForegroundColor(WidgetPalette.lime)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 5) {
                            Image(systemName: context.state.isPaused ? "pause.circle.fill" : "timer")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(context.state.isPaused ? WidgetPalette.pausedAmber : WidgetPalette.lime)
                            Text(context.state.workoutName)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(WidgetPalette.textSecondary)
                                .lineLimit(1)
                        }
                        Text(context.state.exerciseName)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(WidgetPalette.textPrimary)
                            .lineLimit(1)
                    }
                    .padding(.leading, 4)
                }

                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        CountdownReadout(
                            state: context.state,
                            font: .system(size: 24, weight: .bold, design: .rounded).monospacedDigit()
                        )
                        Text(context.state.isPaused ? "PAUSED" : "REST")
                            .font(.system(size: 10, weight: .bold))
                            .tracking(0.8)
                            .foregroundStyle(context.state.isPaused ? WidgetPalette.pausedAmber : WidgetPalette.lime)
                    }
                    .padding(.trailing, 4)
                }

                DynamicIslandExpandedRegion(.center) {
                    EmptyView()
                }

                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 6) {
                        RestProgressTrack(state: context.state)
                        HStack {
                            Label(
                                "\(context.state.completedSets)/\(max(context.state.totalSets, context.state.completedSets)) sets",
                                systemImage: "checkmark.circle.fill"
                            )
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(WidgetPalette.textSecondary)
                            Spacer()
                            Text(context.state.isPaused ? "Tap to resume" : "Ironline")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(WidgetPalette.textSecondary.opacity(0.85))
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.top, 4)
                }
            } compactLeading: {
                Image(systemName: context.state.isPaused ? "pause.fill" : "timer")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(context.state.isPaused ? WidgetPalette.pausedAmber : WidgetPalette.lime)
                    .padding(.leading, 2)
            } compactTrailing: {
                CountdownReadout(
                    state: context.state,
                    font: .system(size: 13, weight: .bold, design: .rounded).monospacedDigit()
                )
                .frame(minWidth: 38, alignment: .trailing)
                .padding(.trailing, 2)
            } minimal: {
                Image(systemName: context.state.isPaused ? "pause.fill" : "timer")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(context.state.isPaused ? WidgetPalette.pausedAmber : WidgetPalette.lime)
            }
            .keylineTint(context.state.isPaused ? WidgetPalette.pausedAmber : WidgetPalette.lime)
        }
    }
}

private struct LockScreenRestTimerView: View {
    let state: RestTimerAttributes.ContentState

    private var accentColor: Color {
        state.isPaused ? WidgetPalette.pausedAmber : WidgetPalette.lime
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: state.isPaused ? "pause.circle.fill" : "timer")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(accentColor)
                    Text("IRONLINE")
                        .font(.system(size: 11, weight: .heavy))
                        .tracking(1.0)
                        .foregroundStyle(accentColor)
                }

                Text("•")
                    .foregroundStyle(WidgetPalette.textSecondary.opacity(0.5))

                Text(state.workoutName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(WidgetPalette.textSecondary)
                    .lineLimit(1)

                Spacer()

                Text("\(state.completedSets)/\(max(state.totalSets, state.completedSets)) SETS")
                    .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(WidgetPalette.textPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(WidgetPalette.surface))
            }

            HStack(alignment: .lastTextBaseline, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.isPaused ? "REST PAUSED" : "RESTING")
                        .font(.system(size: 11, weight: .bold))
                        .tracking(0.6)
                        .foregroundStyle(accentColor)
                    Text(state.exerciseName)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(WidgetPalette.textPrimary)
                        .lineLimit(1)
                }

                Spacer()

                CountdownReadout(
                    state: state,
                    font: .system(size: 34, weight: .bold, design: .rounded).monospacedDigit()
                )
            }

            RestProgressTrack(state: state)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }
}

private struct CountdownReadout: View {
    let state: RestTimerAttributes.ContentState
    let font: Font

    var body: some View {
        if state.isPaused {
            Text(formatSeconds(state.pausedRemainingSeconds ?? 0))
                .font(font)
                .foregroundStyle(WidgetPalette.pausedAmber)
                .multilineTextAlignment(.trailing)
        } else {
            Text(timerInterval: timerRange(for: state), countsDown: true)
                .font(font)
                .foregroundStyle(WidgetPalette.lime)
                .multilineTextAlignment(.trailing)
        }
    }
}

private struct RestProgressTrack: View {
    let state: RestTimerAttributes.ContentState

    var body: some View {
        if state.isPaused {
            ProgressView(value: pausedProgress(for: state), total: 1.0)
                .progressViewStyle(.linear)
                .tint(WidgetPalette.pausedAmber)
                .background(WidgetPalette.surface)
                .clipShape(Capsule())
        } else {
            ProgressView(timerInterval: timerRange(for: state), countsDown: true) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
            .progressViewStyle(.linear)
            .tint(WidgetPalette.lime)
            .background(WidgetPalette.surface)
            .clipShape(Capsule())
        }
    }
}
#endif
