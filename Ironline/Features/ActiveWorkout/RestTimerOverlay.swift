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
        case .paused, .finished:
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

/// Persistent calm rest timer bar anchored inside ActiveWorkoutView's bottom safe-area inset.
/// Always visible in all timer states (idle / running / paused / finished) so layout never jumps.
public struct RestTimerBar: View {
    public let session: WorkoutSession
    public let preferences: AppPreferences
    public let targetExercise: SessionExercise?
    public var isExpanded: Bool = false
    public let onExpand: () -> Void

    @Environment(\.modelContext) private var modelContext

    public init(
        session: WorkoutSession,
        preferences: AppPreferences,
        targetExercise: SessionExercise? = nil,
        isExpanded: Bool = false,
        onExpand: @escaping () -> Void
    ) {
        self.session = session
        self.preferences = preferences
        self.targetExercise = targetExercise
        self.isExpanded = isExpanded
        self.onExpand = onExpand
    }

    private var idleDurationSeconds: Int {
        if let rest = targetExercise?.restSeconds, rest > 0 {
            return rest
        }
        return max(15, preferences.defaultRestSeconds)
    }

    public var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let snapshot = RestTimerEngine.snapshot(for: session, now: context.date)
            barContent(snapshot: snapshot, now: context.date)
        }
        .task(id: "\(session.timerStatus.rawValue)-\(isExpanded)") {
            guard !isExpanded, !session.isDeleted, session.modelContext != nil, session.timerStatus == .finished else { return }
            try? await Task.sleep(for: .seconds(4.0))
            guard !Task.isCancelled, !isExpanded, !session.isDeleted, session.modelContext != nil, session.timerStatus == .finished else { return }
            let now = Date()
            RestTimerEngine.skip(session: session, now: now)
            WorkoutSessionService.saveContext(modelContext)
            RestTimerSync.sync(session: session, preferences: preferences, now: now)
        }
    }

    private func barContent(snapshot: RestTimerSnapshot, now: Date) -> some View {
        let isActive = snapshot.status != .idle
        let progressBarColor: Color = {
            switch snapshot.status {
            case .running: return IronlineTheme.accentFill
            case .paused: return IronlineTheme.warning
            case .finished: return IronlineTheme.success
            case .idle: return .clear
            }
        }()

        // Progress depletes left-to-right while running/paused.
        let remainingFraction: Double = {
            switch snapshot.status {
            case .running:
                guard let endDate = snapshot.endDate, snapshot.totalDurationSeconds > 0 else { return 0 }
                let raw = endDate.timeIntervalSince(now)
                return min(max(raw / Double(snapshot.totalDurationSeconds), 0), 1)
            case .paused:
                return min(max(1.0 - snapshot.progress, 0), 1)
            case .finished:
                return 1.0
            case .idle:
                return 0
            }
        }()

        return VStack(spacing: 0) {
            // Crisp 0.5pt top edge separator
            Rectangle()
                .fill(IronlineTheme.hairline)
                .frame(height: 0.5)

            // 3pt rounded progress bar (track always calm surfaceElevated; active fill Copper/amber/Sage)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(IronlineTheme.surfaceElevated)
                    if isActive {
                        Capsule(style: .continuous)
                            .fill(progressBarColor)
                            .frame(width: max(3, geo.size.width * remainingFraction))
                            .animation(.linear(duration: 0.35), value: remainingFraction)
                    }
                }
            }
            .frame(height: 3)
            .padding(.horizontal, IronlineTheme.spacingL)
            .padding(.top, 8)

            Group {
                switch snapshot.status {
                case .idle:
                    idleRow(now: now)
                case .running, .paused:
                    activeRow(snapshot: snapshot, now: now)
                case .finished:
                    finishedRow(now: now)
                }
            }
            .padding(.horizontal, IronlineTheme.spacingL)
            .frame(minHeight: 52)
        }
        .background {
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                IronlineTheme.surface.opacity(0.94)
            }
            .ignoresSafeArea(edges: .bottom)
        }
    }

    private func idleRow(now: Date) -> some View {
        let duration = idleDurationSeconds
        return HStack(spacing: IronlineTheme.spacingM) {
            Button {
                HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
                onExpand()
            } label: {
                HStack(spacing: IronlineTheme.spacingS) {
                    Image(systemName: "timer")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(IronlineTheme.accent.opacity(0.85))
                    Text("Rest · \(UnitConverter.formatCountdown(duration))")
                        .font(.system(size: 15, weight: .medium, design: .rounded).monospacedDigit())
                        .foregroundStyle(IronlineTheme.textSecondary)
                }
                .frame(minHeight: IronlineTheme.minTouchTarget, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Rest timer \(UnitConverter.formatCountdown(duration)). Tap to adjust.")
            .accessibilityIdentifier("timer.idleLabel")

            Spacer()

            startRestButton(duration: duration, now: now)
        }
    }

    private func startRestButton(duration: Int, now: Date) -> some View {
        Button {
            startRest(duration: duration, now: now)
        } label: {
            Text("Start Rest")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(IronlineTheme.textPrimary)
                .padding(.horizontal, 16)
                .frame(minHeight: 36)
                .background(IronlineTheme.surfaceElevated, in: Capsule(style: .continuous))
                .frame(minHeight: IronlineTheme.minTouchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Start \(duration) second rest timer")
        .accessibilityIdentifier("timer.start")
    }

    private func activeRow(snapshot: RestTimerSnapshot, now: Date) -> some View {
        let isRunning = snapshot.status == .running
        return HStack(spacing: 6) {
            Button {
                HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
                onExpand()
            } label: {
                VStack(alignment: .leading, spacing: 0) {
                    Text(isRunning ? "Rest" : "Rest · Paused")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(isRunning ? IronlineTheme.textTertiary : IronlineTheme.warning)
                        .textCase(.uppercase)
                        .tracking(0.4)
                        .lineLimit(1)

                    Text(UnitConverter.formatCountdown(snapshot.remainingSeconds))
                        .font(.system(size: 20, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(isRunning ? IronlineTheme.textPrimary : IronlineTheme.warning)
                        .contentTransition(.numericText())
                }
                .frame(minHeight: IronlineTheme.minTouchTarget, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(
                isRunning
                    ? "Open rest timer, \(UnitConverter.formatCountdown(snapshot.remainingSeconds)) remaining"
                    : "Open rest timer, paused, \(UnitConverter.formatCountdown(snapshot.remainingSeconds)) remaining"
            )
            .accessibilityIdentifier("timer.countdown")

            Spacer(minLength: 10)

            Rectangle()
                .fill(IronlineTheme.hairline)
                .frame(width: 1, height: 22)
                .padding(.trailing, 4)
                .accessibilityHidden(true)

            Button {
                adjust(by: -15, now: now)
            } label: {
                Text("−15")
                    .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(IronlineTheme.textPrimary)
                    .padding(.horizontal, 11)
                    .frame(minWidth: 46)
                    .frame(height: 32)
                    .background(IronlineTheme.surfaceElevated, in: Capsule(style: .continuous))
                    .frame(minHeight: IronlineTheme.minTouchTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Subtract 15 seconds")
            .accessibilityIdentifier("timer.minus15")

            Button {
                adjust(by: 15, now: now)
            } label: {
                Text("+15")
                    .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(IronlineTheme.textPrimary)
                    .padding(.horizontal, 11)
                    .frame(minWidth: 46)
                    .frame(height: 32)
                    .background(IronlineTheme.surfaceElevated, in: Capsule(style: .continuous))
                    .frame(minHeight: IronlineTheme.minTouchTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add 15 seconds")
            .accessibilityIdentifier("timer.plus15")

            Button {
                togglePauseResume(status: snapshot.status, now: now)
            } label: {
                Group {
                    if isRunning {
                        Image(systemName: "pause.fill")
                            .transition(.identity)
                    } else {
                        Image(systemName: "play.fill")
                            .transition(.identity)
                    }
                }
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(IronlineTheme.textPrimary)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
                .transaction { $0.animation = nil }
            }
            .buttonStyle(.plain)
            .animation(nil, value: isRunning)
            .accessibilityLabel(isRunning ? "Pause rest timer" : "Resume rest timer")
            .accessibilityIdentifier("timer.pauseResume")

            Button {
                skip(now: now)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(IronlineTheme.textSecondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Skip rest timer")
            .accessibilityIdentifier("timer.skip")
        }
    }

    private func finishedRow(now: Date) -> some View {
        HStack(spacing: IronlineTheme.spacingM) {
            Button {
                HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
                onExpand()
            } label: {
                HStack(spacing: IronlineTheme.spacingS) {
                    Circle()
                        .fill(IronlineTheme.success)
                        .frame(width: 8, height: 8)
                    Text("Rest complete")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(IronlineTheme.textPrimary)
                }
                .frame(minHeight: IronlineTheme.minTouchTarget, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Spacer()

            startRestButton(duration: idleDurationSeconds, now: now)
        }
    }

    private func startRest(duration: Int, now: Date) {
        HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
        RestTimerEngine.start(
            session: session,
            durationSeconds: max(15, duration),
            exercise: targetExercise,
            now: now
        )
        WorkoutSessionService.saveContext(modelContext)
        RestTimerSync.sync(session: session, preferences: preferences, now: now)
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

/// Focused sheet rest timer with large countdown ring, thumb-friendly ±15/±30s adjustments, and playback controls.
public struct RestTimerOverlay: View {
    public let session: WorkoutSession
    public let preferences: AppPreferences
    public let targetExercise: SessionExercise?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var idleSelectedSeconds: Int = 90
    private let presets = [45, 60, 90, 120, 150, 180, 240, 300]

    public init(
        session: WorkoutSession,
        preferences: AppPreferences,
        targetExercise: SessionExercise? = nil
    ) {
        self.session = session
        self.preferences = preferences
        self.targetExercise = targetExercise
    }

    private var initialIdleSeconds: Int {
        if let rest = targetExercise?.restSeconds, rest > 0 {
            return rest
        }
        return max(15, preferences.defaultRestSeconds)
    }

    public var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let snapshot = RestTimerEngine.snapshot(for: session, now: context.date)
            overlayContent(snapshot: snapshot, now: context.date)
        }
        .background(IronlineTheme.background.ignoresSafeArea())
        .onAppear {
            idleSelectedSeconds = initialIdleSeconds
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func overlayContent(snapshot: RestTimerSnapshot, now: Date) -> some View {
        let isIdle = snapshot.status == .idle
        let isFinished = snapshot.status == .finished

        let ringColor: Color = {
            switch snapshot.status {
            case .running: return IronlineTheme.accentFill
            case .paused: return IronlineTheme.warning
            case .finished: return IronlineTheme.success
            case .idle: return IronlineTheme.surfaceElevated
            }
        }()

        let statusText: String = {
            switch snapshot.status {
            case .running: return "Resting"
            case .paused: return "Paused"
            case .finished: return "Rest complete"
            case .idle: return "Ready"
            }
        }()

        let statusColor: Color = {
            switch snapshot.status {
            case .running: return IronlineTheme.accent
            case .paused: return IronlineTheme.warning
            case .finished: return IronlineTheme.success
            case .idle: return IronlineTheme.textTertiary
            }
        }()

        let ringRemaining: Double = {
            switch snapshot.status {
            case .running:
                guard let endDate = snapshot.endDate, snapshot.totalDurationSeconds > 0 else { return 0 }
                return min(max(endDate.timeIntervalSince(now) / Double(snapshot.totalDurationSeconds), 0), 1)
            case .paused:
                return min(max(1.0 - snapshot.progress, 0), 1)
            case .finished:
                return 1.0
            case .idle:
                return 1.0
            }
        }()

        return VStack(spacing: 0) {
            // Slim top bar
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Rest timer")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(IronlineTheme.textTertiary)
                    Text(snapshot.exerciseName ?? targetExercise?.exerciseNameSnapshot ?? session.name)
                        .font(.headline)
                        .foregroundStyle(IronlineTheme.textPrimary)
                        .lineLimit(1)
                }

                Spacer()

                Button {
                    HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
                    dismiss()
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(IronlineTheme.textSecondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close rest timer")
            }
            .padding(.horizontal, IronlineTheme.spacingL)
            .padding(.top, IronlineTheme.spacingL)

            Spacer(minLength: IronlineTheme.spacingL)

            // Large countdown ring
            ZStack {
                RingProgressView(
                    progress: ringRemaining,
                    lineWidth: 10,
                    tint: ringColor,
                    trackColor: IronlineTheme.hairline
                )
                .frame(width: 248, height: 248)
                .accessibilityLabel("Rest timer progress")
                .accessibilityValue(
                    isIdle
                        ? UnitConverter.formatCountdown(idleSelectedSeconds)
                        : (isFinished ? "Complete" : UnitConverter.formatCountdown(snapshot.remainingSeconds))
                )

                VStack(spacing: IronlineTheme.spacingS) {
                    Text(statusText)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(statusColor)

                    Text(
                        isIdle
                            ? UnitConverter.formatCountdown(idleSelectedSeconds)
                            : (isFinished ? "0:00" : UnitConverter.formatCountdown(snapshot.remainingSeconds))
                    )
                    .font(IronlineTheme.heroNumber(60))
                    .foregroundStyle(IronlineTheme.textPrimary)
                    .contentTransition(.numericText())

                    if snapshot.status == .running, let endDate = snapshot.endDate {
                        Text("Ends \(endDate.formatted(date: .omitted, time: .shortened))")
                            .font(.caption.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(IronlineTheme.textSecondary)
                    } else if !isIdle {
                        Text("Target \(UnitConverter.formatCountdown(snapshot.totalDurationSeconds))")
                            .font(.caption.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(IronlineTheme.textSecondary)
                    }
                }
            }

            Spacer(minLength: IronlineTheme.spacingXL)

            // Quick presets when idle, or ±30/±15 adjustments when active
            if isIdle {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: IronlineTheme.spacingS) {
                        ForEach(presets, id: \.self) { seconds in
                            let isSelected = idleSelectedSeconds == seconds
                            Button {
                                HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
                                idleSelectedSeconds = seconds
                            } label: {
                                Text(seconds >= 60 && seconds % 60 == 0 ? "\(seconds / 60)m" : UnitConverter.formatCountdown(seconds))
                                    .font(.system(size: 15, weight: .semibold, design: .rounded).monospacedDigit())
                                    .foregroundStyle(isSelected ? IronlineTheme.accentInk : IronlineTheme.textPrimary)
                                    .padding(.horizontal, 18)
                                    .frame(minWidth: 64, minHeight: 46)
                                    .background(
                                        isSelected ? IronlineTheme.accentFill : IronlineTheme.surfaceElevated,
                                        in: Capsule(style: .continuous)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, IronlineTheme.spacingL)
                }
            } else {
                HStack(spacing: IronlineTheme.spacingS) {
                    adjustPill(label: "−30s", delta: -30, now: now)
                    adjustPill(label: "−15s", delta: -15, now: now)
                    adjustPill(label: "+15s", delta: 15, now: now)
                    adjustPill(label: "+30s", delta: 30, now: now)
                }
                .padding(.horizontal, IronlineTheme.spacingL)
            }

            Spacer(minLength: IronlineTheme.spacingL)

            // Primary controls
            VStack(spacing: IronlineTheme.spacingM) {
                if isIdle {
                    PrimaryActionButton("Start Rest", icon: "play.fill") {
                        HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                        RestTimerEngine.start(
                            session: session,
                            durationSeconds: max(15, idleSelectedSeconds),
                            exercise: targetExercise,
                            now: now
                        )
                        WorkoutSessionService.saveContext(modelContext)
                        RestTimerSync.sync(session: session, preferences: preferences, now: now)
                    }
                } else {
                    HStack(spacing: IronlineTheme.spacingM) {
                        SecondaryActionButton("Restart", icon: "arrow.counterclockwise") {
                            restart(now: now)
                        }

                        if !isFinished {
                            if snapshot.status == .running {
                                SecondaryActionButton("Pause", icon: "pause.fill") {
                                    togglePauseResume(status: snapshot.status, now: now)
                                }
                            } else {
                                PrimaryActionButton("Resume", icon: "play.fill") {
                                    togglePauseResume(status: snapshot.status, now: now)
                                }
                            }
                        }
                    }

                    if isFinished {
                        PrimaryActionButton("Back to workout", icon: "checkmark") {
                            skipAndDismiss(now: now)
                        }
                    } else {
                        Button {
                            skipAndDismiss(now: now)
                        } label: {
                            Text("Skip rest")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(IronlineTheme.textSecondary)
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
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
                .font(.system(size: 15, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(IronlineTheme.textPrimary)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(
                    IronlineTheme.surfaceElevated,
                    in: Capsule(style: .continuous)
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
            RestTimerEngine.start(session: session, durationSeconds: duration, exercise: targetExercise, now: now)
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
