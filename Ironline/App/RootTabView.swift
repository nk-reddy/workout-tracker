import SwiftData
import SwiftUI

public enum IronlineTab: Hashable {
    case today
    case routines
    case history
    case progress
}

public struct RootTabView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase

    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var allSessions: [WorkoutSession]
    @Query private var preferencesList: [AppPreferences]

    @State private var selectedTab: IronlineTab = .today
    @State private var isShowingSettings = false
    @State private var activeWorkoutPresented: WorkoutSession?
    @State private var summarySession: WorkoutSession?
    @State private var pendingStartAction: PendingStartAction?
    @State private var showReplaceActiveConfirm = false

    private enum PendingStartAction {
        case day(WorkoutDay)
        case empty
    }

    public init() {}

    private var preferences: AppPreferences {
        preferencesList.first ?? WorkoutSessionService.fetchPreferences(context: modelContext)
    }

    private var activeSession: WorkoutSession? {
        WorkoutSessionService.activeSession(from: allSessions)
    }

    private var completedSessions: [WorkoutSession] {
        allSessions.filter { $0.status == .completed }
    }

    public var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack {
                TodayView(
                    onOpenSettings: { isShowingSettings = true },
                    onStartDay: { day in handleStartDay(day) },
                    onStartEmpty: { handleStartEmpty() },
                    onResumeActive: { session in openActiveWorkout(session) }
                )
            }
            .activeWorkoutMiniBar(
                session: activeSession,
                hapticsEnabled: preferences.hapticsEnabled,
                onTap: { session in openActiveWorkout(session) }
            )
            .tabItem {
                Label("Today", systemImage: "bolt.fill")
            }
            .tag(IronlineTab.today)

            NavigationStack {
                RoutinesView(
                    onStartWorkout: { day in handleStartDay(day) }
                )
            }
            .activeWorkoutMiniBar(
                session: activeSession,
                hapticsEnabled: preferences.hapticsEnabled,
                onTap: { session in openActiveWorkout(session) }
            )
            .tabItem {
                Label("Routines", systemImage: "list.bullet.rectangle.portrait.fill")
            }
            .tag(IronlineTab.routines)

            NavigationStack {
                HistoryView()
            }
            .activeWorkoutMiniBar(
                session: activeSession,
                hapticsEnabled: preferences.hapticsEnabled,
                onTap: { session in openActiveWorkout(session) }
            )
            .tabItem {
                Label("History", systemImage: "calendar")
            }
            .tag(IronlineTab.history)

            NavigationStack {
                IronlineProgressView()
            }
            .activeWorkoutMiniBar(
                session: activeSession,
                hapticsEnabled: preferences.hapticsEnabled,
                onTap: { session in openActiveWorkout(session) }
            )
            .tabItem {
                Label("Progress", systemImage: "chart.line.uptrend.xyaxis")
            }
            .tag(IronlineTab.progress)
        }
        .tint(IronlineTheme.accent)
        .sheet(isPresented: $isShowingSettings) {
            SettingsView()
        }
        .fullScreenCover(item: $activeWorkoutPresented) { session in
            ActiveWorkoutView(
                session: session,
                preferences: preferences,
                allSessions: allSessions,
                onDismiss: {
                    activeWorkoutPresented = nil
                },
                onFinished: { finishedSession in
                    activeWorkoutPresented = nil
                    summarySession = finishedSession
                }
            )
        }
        .fullScreenCover(item: $summarySession) { session in
            WorkoutSummaryView(
                session: session,
                preferences: preferences,
                allSessions: allSessions,
                onDone: {
                    summarySession = nil
                },
                onEditAgain: {
                    session.status = .active
                    session.finishedAt = nil
                    WorkoutSessionService.saveContext(modelContext)
                    summarySession = nil
                    activeWorkoutPresented = session
                },
                onDiscard: {
                    modelContext.delete(session)
                    WorkoutSessionService.saveContext(modelContext)
                    LiveActivityService.shared.end()
                    NotificationService.shared.cancelRestTimerNotifications()
                    summarySession = nil
                }
            )
        }
        .confirmationDialog(
            "Workout Already in Progress",
            isPresented: $showReplaceActiveConfirm,
            titleVisibility: .visible
        ) {
            Button("Resume Current Workout") {
                pendingStartAction = nil
                if let activeSession {
                    openActiveWorkout(activeSession)
                }
            }
            Button("Discard Current & Start New", role: .destructive) {
                guard let action = pendingStartAction else { return }
                pendingStartAction = nil
                if let existing = activeSession {
                    modelContext.delete(existing)
                    WorkoutSessionService.saveContext(modelContext)
                    LiveActivityService.shared.end()
                    NotificationService.shared.cancelRestTimerNotifications()
                }
                performStartAction(action)
            }
            Button("Cancel", role: .cancel) {
                pendingStartAction = nil
            }
        } message: {
            if let existing = activeSession {
                Text("You currently have \"\(existing.name)\" in progress. Resume it or discard it to start a new workout?")
            }
        }
        .onAppear {
            reconcileActiveSession()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                reconcileActiveSession()
            }
        }
    }

    // MARK: - Actions

    private func handleStartDay(_ day: WorkoutDay) {
        if activeSession != nil {
            pendingStartAction = .day(day)
            showReplaceActiveConfirm = true
        } else {
            performStartAction(.day(day))
        }
    }

    private func handleStartEmpty() {
        if activeSession != nil {
            pendingStartAction = .empty
            showReplaceActiveConfirm = true
        } else {
            performStartAction(.empty)
        }
    }

    private func performStartAction(_ action: PendingStartAction) {
        let prefs = preferences
        let session: WorkoutSession
        switch action {
        case .day(let day):
            session = WorkoutSessionService.startWorkout(
                from: day,
                context: modelContext,
                history: completedSessions,
                preferences: prefs
            )
        case .empty:
            session = WorkoutSessionService.startEmptyWorkout(
                name: defaultEmptyWorkoutName(),
                context: modelContext,
                preferences: prefs
            )
        }
        openActiveWorkout(session)
    }

    private func openActiveWorkout(_ session: WorkoutSession) {
        if RestTimerEngine.reconcileFinishedIfNeeded(session: session, now: Date()) {
            WorkoutSessionService.saveContext(modelContext)
            HapticsManager.shared.timerFinished(enabled: preferences.hapticsEnabled)
            SoundManager.shared.playTimerFinished(enabled: preferences.soundEnabled)
        }
        LiveActivityService.shared.startOrUpdate(
            session: session,
            enabled: preferences.liveActivityEnabled
        )
        activeWorkoutPresented = session
    }

    private func reconcileActiveSession() {
        guard let session = activeSession else { return }
        let finished = RestTimerEngine.reconcileFinishedIfNeeded(session: session, now: Date())
        if finished {
            WorkoutSessionService.saveContext(modelContext)
            HapticsManager.shared.timerFinished(enabled: preferences.hapticsEnabled)
            SoundManager.shared.playTimerFinished(enabled: preferences.soundEnabled)
        }
        LiveActivityService.shared.startOrUpdate(
            session: session,
            enabled: preferences.liveActivityEnabled
        )
    }

    private func defaultEmptyWorkoutName() -> String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<12: return "Morning Workout"
        case 12..<17: return "Afternoon Workout"
        case 17..<22: return "Evening Workout"
        default: return "Late Night Workout"
        }
    }
}

// MARK: - Persistent Active Workout Mini-Bar

private struct ActiveWorkoutMiniBarModifier: ViewModifier {
    let session: WorkoutSession?
    let hapticsEnabled: Bool
    let onTap: (WorkoutSession) -> Void

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let session {
                    ActiveWorkoutMiniBar(
                        session: session,
                        onTap: {
                            HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                            onTap(session)
                        }
                    )
                    .padding(.horizontal, IronlineTheme.spacingM)
                    .padding(.top, IronlineTheme.spacingXS)
                    .padding(.bottom, IronlineTheme.spacingS)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.85), value: session?.id)
    }
}

private extension View {
    func activeWorkoutMiniBar(
        session: WorkoutSession?,
        hapticsEnabled: Bool,
        onTap: @escaping (WorkoutSession) -> Void
    ) -> some View {
        modifier(
            ActiveWorkoutMiniBarModifier(
                session: session,
                hapticsEnabled: hapticsEnabled,
                onTap: onTap
            )
        )
    }
}

private struct ActiveWorkoutMiniBar: View {
    let session: WorkoutSession
    let onTap: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let now = context.date
            let elapsed = session.durationSeconds(at: now)
            let timer = RestTimerEngine.snapshot(for: session, now: now)

            Button(action: onTap) {
                HStack(spacing: IronlineTheme.spacingM) {
                    ZStack {
                        Circle()
                            .fill(IronlineTheme.accentFill)
                            .frame(width: 34, height: 34)
                        Image(systemName: timer.status == .running ? "timer" : "dumbbell.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(IronlineTheme.accentInk)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(session.name.isEmpty ? "Active Workout" : session.name)
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(IronlineTheme.textPrimary)
                            .lineLimit(1)

                        HStack(spacing: 8) {
                            Text(UnitConverter.formatDuration(elapsed))
                                .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                                .foregroundStyle(IronlineTheme.textSecondary)

                            Text("•")
                                .foregroundStyle(IronlineTheme.textTertiary)

                            Text("\(session.completedSetCount)/\(session.totalSetCount) sets")
                                .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                                .foregroundStyle(IronlineTheme.textSecondary)
                        }
                    }

                    Spacer(minLength: 4)

                    if timer.status == .running {
                        InlineBadge(
                            UnitConverter.formatCountdown(timer.remainingSeconds),
                            icon: "timer",
                            foreground: IronlineTheme.accentInk,
                            background: IronlineTheme.accentFill
                        )
                    } else if timer.status == .paused {
                        InlineBadge(
                            "PAUSED",
                            icon: "pause.fill",
                            foreground: IronlineTheme.warning,
                            background: IronlineTheme.warningSoft
                        )
                    } else if timer.status == .finished {
                        InlineBadge(
                            "DONE",
                            icon: "bell.fill",
                            foreground: IronlineTheme.success,
                            background: IronlineTheme.successSoft
                        )
                    }

                    Image(systemName: "chevron.up")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(IronlineTheme.accent)
                }
                .padding(.horizontal, IronlineTheme.spacingM)
                .padding(.vertical, 10)
                .frame(minHeight: 54)
                .background(
                    RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusLarge, style: .continuous)
                        .fill(IronlineTheme.surfaceElevated)
                        .shadow(color: Color.black.opacity(0.32), radius: 12, x: 0, y: 4)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusLarge, style: .continuous)
                        .strokeBorder(IronlineTheme.accent.opacity(0.45), lineWidth: 1.2)
                )
                .contentShape(RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusLarge, style: .continuous))
            }
            .buttonStyle(IronlinePressStyle(pressedScale: 0.98))
            .accessibilityLabel("Resume active workout \(session.name)")
        }
    }
}
