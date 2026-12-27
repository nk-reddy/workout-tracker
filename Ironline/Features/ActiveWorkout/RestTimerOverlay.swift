import SwiftUI
import SwiftData

/// Shared helper to keep rest notifications and Live Activity synchronized with persisted session timer state.
@MainActor
enum RestTimerSync {
    static func sync(session: WorkoutSession, preferences: AppPreferences, now: Date = Date()) {
        let snapshot = RestTimerEngine.snapshot(for: session, now: now)
        switch snapshot.status {
        case .running:
            if let endDate = snapshot.endDate, endDate > now {
                NotificationService.shared.scheduleRestTimerNotification(
                    endsAt: endDate,
                    exerciseName: snapshot.exerciseName ?? session.name,
                    enabled: preferences.notificationsEnabled
                )
            } else {
                NotificationService.shared.cancelRestTimerNotifications()
            }
            LiveActivityService.shared.startOrUpdate(
                session: session,
                enabled: preferences.liveActivityEnabled
            )
        case .paused:
            NotificationService.shared.cancelRestTimerNotifications()
            LiveActivityService.shared.startOrUpdate(
                session: session,
                enabled: preferences.liveActivityEnabled
            )
        case .finished:
            NotificationService.shared.cancelRestTimerNotifications()
            LiveActivityService.shared.startOrUpdate(
                session: session,
                enabled: preferences.liveActivityEnabled
            )
        case .idle:
            NotificationService.shared.cancelRestTimerNotifications()
            LiveActivityService.shared.end()
        }
    }
}

/// Sticky compact rest timer bar pinned to the bottom of ActiveWorkoutView when a timer is active, paused, or finished.
public struct RestTimerBar: View {
    public let session: WorkoutSession
    public let preferences: AppPreferences
    public let onExpand: () -> Void

    @Environment(\.modelContext) private var modelContext

    public init(
        session: WorkoutSession,
        preferences: AppPreferences,
        onExpand: @escaping () -> Void
    ) {
        self.session = session
        self.preferences = preferences
        self.onExpand = onExpand
    }

    public var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            let snapshot = RestTimerEngine.snapshot(for: session, now: context.date)
            if snapshot.status != .idle {
                barContent(snapshot: snapshot, now: context.date)
            }
        }
    }

    private func barContent(snapshot: RestTimerSnapshot, now: Date) -> some View {
        let accentColor: Color = {
            switch snapshot.status {
            case .running: return IronlineTheme.accent
            case .paused: return IronlineTheme.warning
            case .finished: return IronlineTheme.success
            case .idle: return IronlineTheme.accent
            }
        }()

        let statusText: String = {
            switch snapshot.status {
            case .running: return "RESTING"
            case .paused: return "PAUSED"
            case .finished: return "REST COMPLETE"
            case .idle: return ""
            }
        }()

        let progressFraction: Double = {
            switch snapshot.status {
            case .finished: return 1.0
            default: return min(max(snapshot.progress, 0), 1)
            }
        }()

        return VStack(spacing: 0) {
            // Subtle progress strip across the top edge of the sticky bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Rectangle()
                        .fill(IronlineTheme.border)
                    Rectangle()
                        .fill(accentColor)
                        .frame(width: max(0, geo.size.width * progressFraction))
                        .animation(.linear(duration: 0.2), value: progressFraction)
                }
            }
            .frame(height: 3)

            HStack(spacing: IronlineTheme.spacingS) {
                // Tappable body expands full RestTimerOverlay
                Button {
                    HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
                    onExpand()
                } label: {
                    HStack(spacing: IronlineTheme.spacingM) {
                        ZStack {
                            Circle()
                                .fill(accentColor.opacity(0.16))
                                .frame(width: 40, height: 40)
                            Image(systemName: snapshot.status == .finished ? "checkmark" : (snapshot.status == .paused ? "pause.fill" : "timer"))
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(accentColor)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(snapshot.status == .finished ? "0:00" : UnitConverter.formatCountdown(snapshot.remainingSeconds))
                                    .font(IronlineTheme.metricNumber(22))
                                    .foregroundStyle(snapshot.status == .finished ? IronlineTheme.success : IronlineTheme.textPrimary)
                                    .contentTransition(.numericText())

                                Text(statusText)
                                    .font(.system(size: 10, weight: .bold))
                                    .tracking(0.6)
                                    .foregroundStyle(accentColor)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(accentColor.opacity(0.15), in: Capsule())
                            }

                            Text(snapshot.exerciseName ?? "Tap for controls")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(IronlineTheme.textSecondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open rest timer, \(UnitConverter.formatCountdown(snapshot.remainingSeconds)) remaining")

                // Inline quick controls (>= 44pt targets)
                if snapshot.status != .finished {
                    Button {
                        adjust(by: -15, now: now)
                    } label: {
                        Text("-15")
                            .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(IronlineTheme.textPrimary)
                            .frame(minWidth: 44, minHeight: 44)
                            .background(IronlineTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Subtract 15 seconds")

                    Button {
                        adjust(by: 15, now: now)
                    } label: {
                        Text("+15")
                            .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(IronlineTheme.textPrimary)
                            .frame(minWidth: 44, minHeight: 44)
                            .background(IronlineTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add 15 seconds")

                    Button {
                        togglePauseResume(status: snapshot.status, now: now)
                    } label: {
                        Image(systemName: snapshot.status == .running ? "pause.fill" : "play.fill")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(snapshot.status == .running ? IronlineTheme.textPrimary : IronlineTheme.accentInk)
                            .frame(width: 44, height: 44)
                            .background(
                                snapshot.status == .running ? IronlineTheme.surfaceElevated : IronlineTheme.accentFill,
                                in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(snapshot.status == .running ? "Pause rest timer" : "Resume rest timer")
                }

                Button {
                    skip(now: now)
                } label: {
                    Image(systemName: snapshot.status == .finished ? "checkmark" : "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(snapshot.status == .finished ? IronlineTheme.accentInk : IronlineTheme.textSecondary)
                        .frame(width: 44, height: 44)
                        .background(
                            snapshot.status == .finished ? IronlineTheme.accentFill : IronlineTheme.surfaceElevated,
                            in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(snapshot.status == .finished ? "Dismiss rest timer" : "Skip rest timer")
            }
            .padding(.horizontal, IronlineTheme.spacingM)
            .padding(.vertical, IronlineTheme.spacingS)
        }
        .background(IronlineTheme.surface)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(IronlineTheme.border.opacity(0.6))
                .frame(height: 0.5)
        }
        .shadow(color: Color.black.opacity(0.35), radius: 14, y: -4)
    }

    private func adjust(by seconds: Int, now: Date) {
        HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
        RestTimerEngine.adjust(session: session, bySeconds: seconds, now: now)
        WorkoutSessionService.saveContext(modelContext)
        RestTimerSync.sync(session: session, preferences: preferences, now: now)
    }

    private func togglePauseResume(status: TimerStatus, now: Date) {
        HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
        if status == .running {
            RestTimerEngine.pause(session: session, now: now)
        } else {
            RestTimerEngine.resume(session: session, now: now)
        }
        WorkoutSessionService.saveContext(modelContext)
        RestTimerSync.sync(session: session, preferences: preferences, now: now)
    }

    private func skip(now: Date) {
        HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
        RestTimerEngine.skip(session: session, now: now)
        WorkoutSessionService.saveContext(modelContext)
        RestTimerSync.sync(session: session, preferences: preferences, now: now)
    }
}

/// Full-height sheet rest timer with large countdown ring, huge thumb-friendly adjustments, and playback controls.
public struct RestTimerOverlay: View {
    public let session: WorkoutSession
    public let preferences: AppPreferences

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    public init(session: WorkoutSession, preferences: AppPreferences) {
        self.session = session
        self.preferences = preferences
    }

    public var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            let snapshot = RestTimerEngine.snapshot(for: session, now: context.date)
            overlayContent(snapshot: snapshot, now: context.date)
        }
        .background(IronlineTheme.background.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func overlayContent(snapshot: RestTimerSnapshot, now: Date) -> some View {
        let accentColor: Color = {
            switch snapshot.status {
            case .running: return IronlineTheme.accentFill
            case .paused: return IronlineTheme.warning
            case .finished: return IronlineTheme.success
            case .idle: return IronlineTheme.accentFill
            }
        }()

        let statusBadge: (text: String, color: Color) = {
            switch snapshot.status {
            case .running: return ("RESTING", IronlineTheme.accent)
            case .paused: return ("PAUSED", IronlineTheme.warning)
            case .finished: return ("TIME'S UP", IronlineTheme.success)
            case .idle: return ("READY", IronlineTheme.textSecondary)
            }
        }()

        let ringProgress: Double = {
            switch snapshot.status {
            case .finished: return 1.0
            case .idle: return 0.0
            default: return min(max(snapshot.progress, 0), 1)
            }
        }()

        return VStack(spacing: 0) {
            // Top bar
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("REST TIMER")
                        .font(.system(size: 11, weight: .bold))
                        .tracking(1.1)
                        .foregroundStyle(IronlineTheme.textTertiary)
                    Text(snapshot.exerciseName ?? session.name)
                        .font(IronlineTheme.sectionTitle)
                        .foregroundStyle(IronlineTheme.textPrimary)
                        .lineLimit(1)
                }

                Spacer()

                Button {
                    HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
                    dismiss()
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(IronlineTheme.textPrimary)
                        .frame(width: 44, height: 44)
                        .background(IronlineTheme.surfaceElevated, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Minimize rest timer")
            }
            .padding(.horizontal, IronlineTheme.spacingL)
            .padding(.top, IronlineTheme.spacingXL)

            Spacer(minLength: IronlineTheme.spacingL)

            // Large countdown ring
            ZStack {
                RingProgressView(
                    progress: ringProgress,
                    lineWidth: 16,
                    tint: accentColor,
                    trackColor: IronlineTheme.surfaceElevated
                )
                .frame(width: 268, height: 268)

                VStack(spacing: IronlineTheme.spacingS) {
                    Text(statusBadge.text)
                        .font(.system(size: 11, weight: .bold))
                        .tracking(1.2)
                        .foregroundStyle(statusBadge.color)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(statusBadge.color.opacity(0.14), in: Capsule())

                    Text(snapshot.status == .finished ? "0:00" : UnitConverter.formatCountdown(snapshot.remainingSeconds))
                        .font(IronlineTheme.heroNumber(64))
                        .foregroundStyle(snapshot.status == .finished ? IronlineTheme.success : IronlineTheme.textPrimary)
                        .contentTransition(.numericText())

                    if snapshot.status == .running, let endDate = snapshot.endDate {
                        Label {
                            Text("Ends \(endDate.formatted(date: .omitted, time: .shortened))")
                                .monospacedDigit()
                        } icon: {
                            Image(systemName: "bell.fill")
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(IronlineTheme.textSecondary)
                    } else {
                        Text("Target \(UnitConverter.formatCountdown(snapshot.totalDurationSeconds))")
                            .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(IronlineTheme.textSecondary)
                    }
                }
            }

            Spacer(minLength: IronlineTheme.spacingXL)

            // Adjustment pill buttons (huge thumb targets)
            VStack(spacing: IronlineTheme.spacingM) {
                Text("ADJUST TIME")
                    .font(.system(size: 11, weight: .bold))
                    .tracking(0.9)
                    .foregroundStyle(IronlineTheme.textTertiary)

                HStack(spacing: IronlineTheme.spacingS) {
                    adjustPill(label: "-30s", delta: -30, now: now)
                    adjustPill(label: "-15s", delta: -15, now: now)
                    adjustPill(label: "+15s", delta: 15, now: now)
                    adjustPill(label: "+30s", delta: 30, now: now)
                }
            }
            .padding(.horizontal, IronlineTheme.spacingL)

            Spacer(minLength: IronlineTheme.spacingL)

            // Primary controls
            VStack(spacing: IronlineTheme.spacingM) {
                HStack(spacing: IronlineTheme.spacingM) {
                    Button {
                        restart(now: now)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 16, weight: .bold))
                            Text("Restart")
                                .font(.system(size: 16, weight: .semibold))
                        }
                        .foregroundStyle(IronlineTheme.textPrimary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(IronlineTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium))
                        .overlay(
                            RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium)
                                .stroke(IronlineTheme.border, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)

                    if snapshot.status != .finished {
                        Button {
                            togglePauseResume(status: snapshot.status, now: now)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: snapshot.status == .running ? "pause.fill" : "play.fill")
                                    .font(.system(size: 16, weight: .bold))
                                Text(snapshot.status == .running ? "Pause" : (snapshot.status == .paused ? "Resume" : "Start"))
                                    .font(.system(size: 16, weight: .bold))
                            }
                            .foregroundStyle(snapshot.status == .running ? IronlineTheme.textPrimary : IronlineTheme.accentInk)
                            .frame(maxWidth: .infinity)
                            .frame(height: 54)
                            .background(
                                snapshot.status == .running ? IronlineTheme.surfaceElevated : IronlineTheme.accentFill,
                                in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium)
                                    .stroke(snapshot.status == .running ? IronlineTheme.borderStrong : Color.clear, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                Button {
                    skipAndDismiss(now: now)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: snapshot.status == .finished ? "checkmark.circle.fill" : "forward.end.fill")
                            .font(.system(size: 16, weight: .bold))
                        Text(snapshot.status == .finished ? "Back to Workout" : "Skip Rest")
                            .font(.system(size: 17, weight: .bold))
                    }
                    .foregroundStyle(snapshot.status == .finished ? IronlineTheme.accentInk : IronlineTheme.textPrimary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(
                        snapshot.status == .finished ? IronlineTheme.accentFill : IronlineTheme.surface,
                        in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium)
                            .stroke(snapshot.status == .finished ? Color.clear : IronlineTheme.borderStrong, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, IronlineTheme.spacingL)
            .padding(.bottom, IronlineTheme.spacingXL)
        }
    }

    private func adjustPill(label: String, delta: Int, now: Date) -> some View {
        Button {
            HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
            RestTimerEngine.adjust(session: session, bySeconds: delta, now: now)
            WorkoutSessionService.saveContext(modelContext)
            RestTimerSync.sync(session: session, preferences: preferences, now: now)
        } label: {
            Text(label)
                .font(.system(size: 16, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(delta > 0 ? IronlineTheme.accent : IronlineTheme.textPrimary)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(
                    delta > 0 ? IronlineTheme.accentSoft : IronlineTheme.surfaceElevated,
                    in: Capsule()
                )
                .overlay(
                    Capsule()
                        .stroke(delta > 0 ? IronlineTheme.accent.opacity(0.35) : IronlineTheme.border, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(delta > 0 ? "Add \(delta) seconds" : "Subtract \(-delta) seconds")
    }

    private func togglePauseResume(status: TimerStatus, now: Date) {
        HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
        switch status {
        case .running:
            RestTimerEngine.pause(session: session, now: now)
        case .paused:
            RestTimerEngine.resume(session: session, now: now)
        case .idle, .finished:
            let duration = max(15, session.timerDurationSeconds > 0 ? session.timerDurationSeconds : preferences.defaultRestSeconds)
            RestTimerEngine.start(session: session, durationSeconds: duration, exercise: nil, now: now)
        }
        WorkoutSessionService.saveContext(modelContext)
        RestTimerSync.sync(session: session, preferences: preferences, now: now)
    }

    private func restart(now: Date) {
        HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
        RestTimerEngine.restart(session: session, now: now)
        WorkoutSessionService.saveContext(modelContext)
        RestTimerSync.sync(session: session, preferences: preferences, now: now)
    }

    private func skipAndDismiss(now: Date) {
        HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
        RestTimerEngine.skip(session: session, now: now)
        WorkoutSessionService.saveContext(modelContext)
        RestTimerSync.sync(session: session, preferences: preferences, now: now)
        dismiss()
    }
}
