import SwiftData
import SwiftUI

public struct TodayView: View {
    public let onOpenSettings: () -> Void
    public let onStartDay: (WorkoutDay) -> Void
    public let onStartEmpty: () -> Void
    public let onResumeActive: (WorkoutSession) -> Void

    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var allSessions: [WorkoutSession]
    @Query(sort: \WorkoutSplit.sortOrder) private var splits: [WorkoutSplit]
    @Query private var preferencesList: [AppPreferences]

    public init(
        onOpenSettings: @escaping () -> Void,
        onStartDay: @escaping (WorkoutDay) -> Void,
        onStartEmpty: @escaping () -> Void,
        onResumeActive: @escaping (WorkoutSession) -> Void
    ) {
        self.onOpenSettings = onOpenSettings
        self.onStartDay = onStartDay
        self.onStartEmpty = onStartEmpty
        self.onResumeActive = onResumeActive
    }

    private var preferences: AppPreferences {
        preferencesList.first ?? AppPreferences()
    }

    private var unit: WeightUnit {
        preferences.weightUnit
    }

    private var activeSession: WorkoutSession? {
        WorkoutSessionService.activeSession(from: allSessions)
    }

    private var completedSessions: [WorkoutSession] {
        allSessions.filter { $0.status == .completed }
    }

    private var activeSplit: WorkoutSplit? {
        splits.first(where: \.isActive) ?? splits.first
    }

    private var nextDay: WorkoutDay? {
        WorkoutSessionService.nextScheduledWorkoutDay(
            from: splits,
            history: completedSessions,
            now: Date(),
            calendar: .current
        )
    }

    private var quickStartDays: [WorkoutDay] {
        let pool: [WorkoutDay]
        if let activeSplit, !activeSplit.sortedDays.isEmpty {
            pool = activeSplit.sortedDays
        } else {
            pool = splits.flatMap(\.sortedDays)
        }
        return pool.filter { $0.id != nextDay?.id }
    }

    private var workoutsThisWeek: Int {
        AnalyticsEngine.completedThisWeek(from: completedSessions, now: Date(), calendar: .current)
    }

    private var streakWeeks: Int {
        AnalyticsEngine.currentStreakWeeks(
            from: completedSessions,
            weeklyGoal: preferences.weeklyWorkoutGoal,
            now: Date(),
            calendar: .current
        )
    }

    private var weeklyVolumeKg: Double {
        let calendar = Calendar.current
        guard let interval = calendar.dateInterval(of: .weekOfYear, for: Date()) else { return 0 }
        return completedSessions
            .filter { session in
                let date = session.finishedAt ?? session.startedAt
                return interval.contains(date)
            }
            .reduce(0) { $0 + $1.totalVolumeKg }
    }

    private var recentWorkouts: [WorkoutSession] {
        Array(completedSessions.prefix(3))
    }

    private var formattedToday: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE, MMM d"
        return formatter.string(from: Date())
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: IronlineTheme.spacingXL) {
                brandHeader

                if let activeSession {
                    activeWorkoutBanner(activeSession)
                }

                nextWorkoutSection

                quickStartSection

                thisWeekCard

                recentActivitySection
            }
            .padding(.horizontal, IronlineTheme.spacingL)
            .padding(.top, IronlineTheme.spacingS)
            .padding(.bottom, IronlineTheme.spacingXL)
        }
        .background(IronlineTheme.background.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
    }

    // MARK: - Brand Header

    private var brandHeader: some View {
        HStack(alignment: .center, spacing: IronlineTheme.spacingM) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(IronlineTheme.accentFill)
                        .frame(width: 4, height: 24)
                    Text("Ironline")
                        .font(IronlineTheme.screenTitle)
                        .foregroundStyle(IronlineTheme.textPrimary)
                }

                Text(formattedToday.uppercased())
                    .font(.system(size: 12, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(IronlineTheme.textSecondary)
                    .padding(.leading, 12)
            }

            Spacer(minLength: IronlineTheme.spacingS)

            Button {
                HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                onOpenSettings()
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(IronlineTheme.textPrimary)
                    .frame(width: IronlineTheme.minTouchTarget, height: IronlineTheme.minTouchTarget)
                    .background(
                        Circle()
                            .fill(IronlineTheme.surfaceElevated)
                    )
                    .overlay(
                        Circle()
                            .strokeBorder(IronlineTheme.border, lineWidth: 1)
                    )
            }
            .buttonStyle(IronlinePressStyle())
            .accessibilityLabel("Settings")
        }
    }

    // MARK: - Resume Active Workout Banner

    private func activeWorkoutBanner(_ session: WorkoutSession) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let now = context.date
            let elapsed = session.durationSeconds(at: now)
            let timer = RestTimerEngine.snapshot(for: session, now: now)

            Button {
                HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                onResumeActive(session)
            } label: {
                VStack(alignment: .leading, spacing: IronlineTheme.spacingM) {
                    HStack(spacing: IronlineTheme.spacingS) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(IronlineTheme.accentInk)
                                .frame(width: 8, height: 8)
                            Text("WORKOUT IN PROGRESS")
                                .font(.system(size: 11, weight: .heavy))
                                .tracking(0.8)
                        }

                        Spacer()

                        if timer.status == .running {
                            restPill(text: "REST \(UnitConverter.formatCountdown(timer.remainingSeconds))")
                        } else if timer.status == .paused {
                            restPill(text: "PAUSED \(UnitConverter.formatCountdown(timer.remainingSeconds))")
                        } else if timer.status == .finished {
                            restPill(text: "REST DONE")
                        }
                    }

                    HStack(alignment: .center, spacing: IronlineTheme.spacingM) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(session.name.isEmpty ? "Active Workout" : session.name)
                                .font(.system(size: 22, weight: .bold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)

                            HStack(spacing: IronlineTheme.spacingM) {
                                Label(UnitConverter.formatDuration(elapsed), systemImage: "clock.fill")
                                    .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())

                                Label("\(session.completedSetCount)/\(session.totalSetCount) sets", systemImage: "checkmark.circle.fill")
                                    .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                            }
                            .opacity(0.85)
                        }

                        Spacer(minLength: IronlineTheme.spacingS)

                        HStack(spacing: 4) {
                            Text("Resume")
                                .font(.system(size: 15, weight: .bold))
                            Image(systemName: "chevron.right")
                                .font(.system(size: 13, weight: .bold))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(
                            Capsule(style: .continuous)
                                .fill(IronlineTheme.accentInk.opacity(0.14))
                        )
                    }
                }
                .foregroundStyle(IronlineTheme.accentInk)
                .padding(IronlineTheme.spacingL)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusLarge, style: .continuous)
                        .fill(IronlineTheme.accentFill)
                )
                .contentShape(RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusLarge, style: .continuous))
            }
            .buttonStyle(IronlinePressStyle())
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Resume active workout \(session.name)")
        }
    }

    private func restPill(text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .heavy, design: .rounded).monospacedDigit())
            .foregroundStyle(IronlineTheme.accentFill)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(
                Capsule(style: .continuous)
                    .fill(IronlineTheme.accentInk)
            )
    }

    // MARK: - Next Scheduled Workout Hero

    @ViewBuilder
    private var nextWorkoutSection: some View {
        if let day = nextDay {
            CardContainer(
                padding: IronlineTheme.spacingL,
                borderColor: activeSession == nil ? IronlineTheme.accent.opacity(0.35) : IronlineTheme.border
            ) {
                VStack(alignment: .leading, spacing: IronlineTheme.spacingM) {
                    HStack(spacing: IronlineTheme.spacingS) {
                        InlineBadge(
                            "UP NEXT",
                            icon: "bolt.fill",
                            foreground: activeSession == nil ? IronlineTheme.accentInk : IronlineTheme.accent,
                            background: activeSession == nil ? IronlineTheme.accentFill : IronlineTheme.accentSoft
                        )

                        if let splitName = day.split?.name, !splitName.isEmpty {
                            ChipTag(splitName, color: IronlineTheme.textSecondary)
                        }

                        Spacer()

                        if let durationLabel = estimatedDurationLabel(for: day) {
                            Label(durationLabel, systemImage: "clock")
                                .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                                .foregroundStyle(IronlineTheme.textSecondary)
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(day.name)
                            .font(.system(size: 24, weight: .bold))
                            .foregroundStyle(IronlineTheme.textPrimary)

                        Text(daySummaryLine(for: day))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(IronlineTheme.textSecondary)
                    }

                    let preview = Array(day.sortedExercises.prefix(4))
                    if !preview.isEmpty {
                        VStack(spacing: 8) {
                            ForEach(preview) { item in
                                HStack(spacing: IronlineTheme.spacingS) {
                                    Circle()
                                        .fill(IronlineTheme.accent.opacity(0.75))
                                        .frame(width: 6, height: 6)
                                    Text(item.exerciseNameSnapshot)
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundStyle(IronlineTheme.textPrimary)
                                        .lineLimit(1)
                                    Spacer()
                                    Text("\(item.targetSets) × \(item.repRangeLabel)")
                                        .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
                                        .foregroundStyle(IronlineTheme.textSecondary)
                                }
                            }

                            let remaining = day.sortedExercises.count - preview.count
                            if remaining > 0 {
                                Text("+\(remaining) more \(remaining == 1 ? "exercise" : "exercises")")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(IronlineTheme.textTertiary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.leading, 14)
                            }
                        }
                        .padding(IronlineTheme.spacingM)
                        .background(
                            RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium, style: .continuous)
                                .fill(IronlineTheme.surfaceElevated)
                        )
                    }

                    if activeSession == nil {
                        PrimaryActionButton("Start Workout", icon: "play.fill") {
                            HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                            onStartDay(day)
                        }
                    } else {
                        SecondaryActionButton("Start \(day.name) Instead", icon: "play.fill", role: .accent) {
                            HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                            onStartDay(day)
                        }
                    }
                }
            }
        } else {
            CardContainer {
                EmptyStateView(
                    icon: "figure.strengthtraining.traditional",
                    title: "Ready to train",
                    message: "Start an empty session right now or create a split in the Routines tab to schedule your week.",
                    actionTitle: "Start Empty Workout",
                    actionIcon: "plus"
                ) {
                    HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                    onStartEmpty()
                }
            }
        }
    }

    // MARK: - Quick Start

    private var quickStartSection: some View {
        VStack(alignment: .leading, spacing: IronlineTheme.spacingM) {
            SectionHeader("Quick Start")

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: IronlineTheme.spacingS) {
                    Button {
                        HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                        onStartEmpty()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "plus.circle.fill")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(IronlineTheme.accent)
                            Text("Empty Workout")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(IronlineTheme.textPrimary)
                        }
                        .padding(.horizontal, 14)
                        .frame(minHeight: IronlineTheme.minTouchTarget)
                        .background(
                            Capsule(style: .continuous)
                                .fill(IronlineTheme.surfaceElevated)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(IronlineTheme.accent.opacity(0.4), lineWidth: 1)
                        )
                    }
                    .buttonStyle(IronlinePressStyle())

                    ForEach(quickStartDays) { day in
                        Button {
                            HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                            onStartDay(day)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "play.fill")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(IronlineTheme.textSecondary)
                                Text(day.name)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(IronlineTheme.textPrimary)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 14)
                            .frame(minHeight: IronlineTheme.minTouchTarget)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(IronlineTheme.surface)
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(IronlineTheme.border, lineWidth: 1)
                            )
                        }
                        .buttonStyle(IronlinePressStyle())
                    }
                }
            }
        }
    }

    // MARK: - This Week Snapshot

    private var thisWeekCard: some View {
        let goal = max(1, preferences.weeklyWorkoutGoal)
        let progress = Double(workoutsThisWeek) / Double(goal)

        return VStack(alignment: .leading, spacing: IronlineTheme.spacingM) {
            SectionHeader("This Week")

            CardContainer {
                VStack(alignment: .leading, spacing: IronlineTheme.spacingM) {
                    HStack(alignment: .firstTextBaseline) {
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            Text("\(workoutsThisWeek)")
                                .font(IronlineTheme.heroNumber(36))
                                .foregroundStyle(IronlineTheme.textPrimary)
                            Text("/ \(goal) workouts")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(IronlineTheme.textSecondary)
                        }

                        Spacer()

                        if workoutsThisWeek >= goal {
                            InlineBadge("GOAL HIT", icon: "checkmark.circle.fill")
                        } else {
                            let remaining = max(0, goal - workoutsThisWeek)
                            Text("\(remaining) left")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(IronlineTheme.textSecondary)
                        }
                    }

                    ProgressBarView(progress: progress, height: 10)

                    HStack(spacing: IronlineTheme.spacingM) {
                        MetricTile(
                            title: "Streak",
                            value: "\(streakWeeks) wk",
                            icon: "flame.fill",
                            tint: streakWeeks > 0 ? IronlineTheme.accent : IronlineTheme.textPrimary
                        )

                        MetricTile(
                            title: "Volume",
                            value: UnitConverter.formatVolume(weeklyVolumeKg, unit: unit, compact: true),
                            icon: "scalemass.fill"
                        )
                    }
                }
            }
        }
    }

    // MARK: - Recent Activity

    private var recentActivitySection: some View {
        VStack(alignment: .leading, spacing: IronlineTheme.spacingM) {
            SectionHeader("Recent Activity")

            if recentWorkouts.isEmpty {
                CardContainer {
                    HStack(spacing: IronlineTheme.spacingM) {
                        ZStack {
                            Circle()
                                .fill(IronlineTheme.surfaceElevated)
                                .frame(width: 44, height: 44)
                            Image(systemName: "clock.arrow.circlepath")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(IronlineTheme.textSecondary)
                        }

                        VStack(alignment: .leading, spacing: 3) {
                            Text("No completed workouts yet")
                                .font(IronlineTheme.cardTitle)
                                .foregroundStyle(IronlineTheme.textPrimary)
                            Text("Finish your first session to see PRs, volume trends, and history here.")
                                .font(.system(size: 13, weight: .regular))
                                .foregroundStyle(IronlineTheme.textSecondary)
                        }
                    }
                }
            } else {
                VStack(spacing: IronlineTheme.spacingS) {
                    ForEach(recentWorkouts) { session in
                        NavigationLink {
                            WorkoutDetailView(session: session)
                        } label: {
                            recentWorkoutRow(session)
                        }
                        .buttonStyle(IronlinePressStyle(pressedScale: 0.985))
                    }
                }
            }
        }
    }

    private func recentWorkoutRow(_ session: WorkoutSession) -> some View {
        let prCount = session.exercises.reduce(0) { total, ex in
            total + ex.sets.filter { !$0.achievedPRTypes.isEmpty }.count
        }
        let date = session.finishedAt ?? session.startedAt

        return CardContainer(padding: IronlineTheme.spacingM, cornerRadius: IronlineTheme.cornerRadiusMedium) {
            HStack(spacing: IronlineTheme.spacingM) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: IronlineTheme.spacingS) {
                        Text(session.name.isEmpty ? "Workout" : session.name)
                            .font(IronlineTheme.cardTitle)
                            .foregroundStyle(IronlineTheme.textPrimary)
                            .lineLimit(1)

                        if prCount > 0 {
                            InlineBadge(
                                "\(prCount) PR",
                                icon: "trophy.fill",
                                foreground: IronlineTheme.warning,
                                background: IronlineTheme.warningSoft
                            )
                        }
                    }

                    HStack(spacing: IronlineTheme.spacingM) {
                        Text(relativeDateLabel(for: date))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(IronlineTheme.textSecondary)

                        Text("•")
                            .foregroundStyle(IronlineTheme.textTertiary)

                        Text(UnitConverter.formatDuration(session.durationSeconds()))
                            .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(IronlineTheme.textSecondary)

                        Text("•")
                            .foregroundStyle(IronlineTheme.textTertiary)

                        Text(UnitConverter.formatVolume(session.totalVolumeKg, unit: unit, compact: true))
                            .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(IronlineTheme.textSecondary)
                    }
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(IronlineTheme.textTertiary)
            }
        }
    }

    // MARK: - Formatting Helpers

    private func daySummaryLine(for day: WorkoutDay) -> String {
        let count = day.sortedExercises.count
        var parts: [String] = ["\(count) \(count == 1 ? "exercise" : "exercises")"]
        let totalSets = day.sortedExercises.reduce(0) { $0 + $1.targetSets }
        if totalSets > 0 {
            parts.append("\(totalSets) sets")
        }
        if !day.scheduledWeekdays.isEmpty {
            let daysText = day.scheduledWeekdays.map(\.shortName).joined(separator: ", ")
            parts.append(daysText)
        }
        return parts.joined(separator: " • ")
    }

    private func estimatedDurationLabel(for day: WorkoutDay) -> String? {
        if let target = day.targetDurationMinutes, target > 0 {
            return "\(target) min"
        }
        let exercises = day.sortedExercises
        guard !exercises.isEmpty else { return nil }
        let totalSeconds = exercises.reduce(0) { total, item in
            let work = item.targetSets * 45
            let rest = max(0, item.targetSets - 1) * item.restSeconds
            return total + work + rest
        }
        let minutes = max(10, Int((Double(totalSeconds) / 60.0).rounded()))
        return "~\(minutes) min"
    }

    private func relativeDateLabel(for date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) {
            return "Today"
        } else if calendar.isDateInYesterday(date) {
            return "Yesterday"
        } else {
            let formatter = DateFormatter()
            formatter.dateFormat = "MMM d"
            return formatter.string(from: date)
        }
    }
}
