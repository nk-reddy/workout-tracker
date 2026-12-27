import SwiftData
import SwiftUI

public struct HideActiveMiniBarPreferenceKey: PreferenceKey {
    public static var defaultValue: Bool = false
    public static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = value || nextValue()
    }
}

public extension View {
    func hidesActiveMiniBar(_ hidden: Bool = true) -> some View {
        preference(key: HideActiveMiniBarPreferenceKey.self, value: hidden)
    }
}

public enum IronlineTab: Hashable {
    case workout
    case routines
    case history
}

public struct RootTabView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase

    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var allSessions: [WorkoutSession]
    @Query private var preferencesList: [AppPreferences]

    @State private var selectedTab: IronlineTab = .workout
    @State private var isShowingSettings = false
    @State private var hiddenMiniBarTabs: Set<IronlineTab> = []
    @State private var activeWorkoutPresented: WorkoutSession?
    @State private var pendingSummarySession: WorkoutSession?
    @State private var summarySession: WorkoutSession?
    @State private var pendingReopenSession: WorkoutSession?
    @State private var pendingStartAction: PendingStartAction?
    @State private var showReplaceActiveConfirm = false

    private enum PendingStartAction {
        case day(WorkoutDay)
        case empty
    }

    public init() {}

    private var preferences: AppPreferences {
        preferencesList.first ?? AppPreferences()
    }

    private var activeSession: WorkoutSession? {
        WorkoutSessionService.activeSession(from: allSessions)
    }

    private var completedSessions: [WorkoutSession] {
        allSessions.filter { $0.status == .completed }
    }

    public var body: some View {
        rootTabView
            .tint(IronlineTheme.accent)
            .sheet(isPresented: $isShowingSettings) {
                SettingsView()
            }
            .fullScreenCover(item: $activeWorkoutPresented, onDismiss: {
                if let pending = pendingSummarySession {
                    pendingSummarySession = nil
                    summarySession = pending
                }
            }) { session in
                ActiveWorkoutView(
                    session: session,
                    preferences: preferences,
                    allSessions: allSessions,
                    onDismiss: {
                        activeWorkoutPresented = nil
                    },
                    onFinished: { finishedSession in
                        pendingSummarySession = finishedSession
                        activeWorkoutPresented = nil
                    }
                )
            }
            .fullScreenCover(item: $summarySession, onDismiss: {
                if let pending = pendingReopenSession {
                    pendingReopenSession = nil
                    activeWorkoutPresented = pending
                }
            }) { session in
                WorkoutSummaryView(
                    session: session,
                    preferences: preferences,
                    allSessions: allSessions,
                    onDone: {
                        summarySession = nil
                    },
                    onEditAgain: {
                        pendingReopenSession = session
                        summarySession = nil
                    },
                    onDiscard: {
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
                        WorkoutSessionService.discardWorkout(existing, context: modelContext)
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

    @ViewBuilder
    private var rootTabView: some View {
        let baseTabView = TabView(selection: $selectedTab) {
            tabRoot(
                .workout,
                title: "Workout",
                systemImage: "dumbbell",
                allowsMiniBar: false
            ) {
                TodayView(
                    onOpenSettings: { isShowingSettings = true },
                    onStartDay: { day in handleStartDay(day) },
                    onStartEmpty: { handleStartEmpty() },
                    onResumeActive: { session in openActiveWorkout(session) },
                    onOpenRoutines: { selectedTab = .routines }
                )
            }

            tabRoot(
                .routines,
                title: "Routines",
                systemImage: "list.bullet.rectangle",
                allowsMiniBar: true
            ) {
                RoutinesView(
                    onStartWorkout: { day in handleStartDay(day) }
                )
            }

            tabRoot(
                .history,
                title: "History",
                systemImage: "clock",
                allowsMiniBar: true
            ) {
                HistoryView()
            }
        }

        #if os(iOS)
        if #available(iOS 26.1, *) {
            baseTabView
                .tabViewBottomAccessory(
                    isEnabled: selectedTab != .workout && activeSession != nil && !hiddenMiniBarTabs.contains(selectedTab)
                ) {
                    if let session = activeSession {
                        ActiveWorkoutAccessoryBar(session: session) {
                            HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                            openActiveWorkout(session)
                        }
                    }
                }
        } else {
            baseTabView
        }
        #else
        baseTabView
        #endif
    }

    // MARK: - Shared Tab Chrome

    private func tabRoot<Content: View>(
        _ tab: IronlineTab,
        title: String,
        systemImage: String,
        allowsMiniBar: Bool,
        @ViewBuilder content: () -> Content
    ) -> some View {
        NavigationStack {
            content()
                .modifier(
                    RootInlineHeaderModifier(
                        title: title,
                        showSettings: tab == .workout,
                        settingsButton: { settingsButton }
                    )
                )
        }
        .onPreferenceChange(HideActiveMiniBarPreferenceKey.self) { isHidden in
            if isHidden {
                hiddenMiniBarTabs.insert(tab)
            } else {
                hiddenMiniBarTabs.remove(tab)
            }
        }
        .modifier(
            LegacyMiniBarInsetModifier(
                isEnabled: allowsMiniBar && selectedTab != .workout && !hiddenMiniBarTabs.contains(tab),
                session: activeSession,
                onTap: { session in
                    HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                    openActiveWorkout(session)
                }
            )
        )
        .tabItem {
            Label(title, systemImage: systemImage)
        }
        .tag(tab)
    }

    private var settingsButton: some View {
        Button {
            HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
            isShowingSettings = true
        } label: {
            Image(systemName: "gearshape")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(IronlineTheme.textPrimary)
        }
        .accessibilityLabel("Settings")
        .accessibilityIdentifier("nav.settings")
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
        let now = Date()
        if RestTimerEngine.reconcileFinishedIfNeeded(session: session, now: now) {
            WorkoutSessionService.saveContext(modelContext)
            let endedSecondsAgo = session.timerEndsAt.map { now.timeIntervalSince($0) } ?? 0
            if endedSecondsAgo <= 60 {
                HapticsManager.shared.timerFinished(enabled: preferences.hapticsEnabled)
            }
            RestTimerSync.sync(session: session, preferences: preferences, now: now)
        } else {
            LiveActivityService.shared.startOrUpdate(
                session: session,
                enabled: preferences.liveActivityEnabled
            )
        }
        activeWorkoutPresented = session
    }

    private func reconcileActiveSession() {
        guard let session = activeSession else { return }
        let now = Date()
        let finished = RestTimerEngine.reconcileFinishedIfNeeded(session: session, now: now)
        if finished {
            WorkoutSessionService.saveContext(modelContext)
            let endedSecondsAgo = session.timerEndsAt.map { now.timeIntervalSince($0) } ?? 0
            if endedSecondsAgo <= 60 {
                HapticsManager.shared.timerFinished(enabled: preferences.hapticsEnabled)
            }
            RestTimerSync.sync(session: session, preferences: preferences, now: now)
        } else {
            LiveActivityService.shared.startOrUpdate(
                session: session,
                enabled: preferences.liveActivityEnabled
            )
        }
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

// MARK: - Single-Row Inline Header Modifier

private struct RootInlineHeaderModifier<SettingsContent: View>: ViewModifier {
    let title: String
    let showSettings: Bool
    @ViewBuilder let settingsButton: () -> SettingsContent

    func body(content: Content) -> some View {
        let titled = content
            .navigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif

        #if os(iOS)
        if #available(iOS 27.2, *) {
            titled
                .toolbarTitleAlignment(.leading)
                .toolbar {
                    if showSettings {
                        ToolbarItem(placement: .topBarTrailing) {
                            settingsButton()
                        }
                    }
                }
        } else if #available(iOS 26.0, *) {
            titled
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Text(title)
                            .font(.title2.weight(.bold))
                            .foregroundStyle(IronlineTheme.textPrimary)
                            .fixedSize()
                    }
                    .sharedBackgroundVisibility(.hidden)

                    ToolbarItem(placement: .principal) {
                        Color.clear
                            .frame(width: 0, height: 0)
                            .accessibilityHidden(true)
                    }

                    if showSettings {
                        ToolbarItem(placement: .topBarTrailing) {
                            settingsButton()
                        }
                    }
                }
        } else {
            titled
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Text(title)
                            .font(.title2.weight(.bold))
                            .foregroundStyle(IronlineTheme.textPrimary)
                            .fixedSize()
                    }

                    ToolbarItem(placement: .principal) {
                        Color.clear
                            .frame(width: 0, height: 0)
                            .accessibilityHidden(true)
                    }

                    if showSettings {
                        ToolbarItem(placement: .topBarTrailing) {
                            settingsButton()
                        }
                    }
                }
        }
        #else
        titled
            .toolbar {
                if showSettings {
                    ToolbarItem(placement: .automatic) {
                        settingsButton()
                    }
                }
            }
        #endif
    }
}

// MARK: - Legacy Active Workout Inset Fallback (iOS 17–26.0)

private struct LegacyMiniBarInsetModifier: ViewModifier {
    let isEnabled: Bool
    let session: WorkoutSession?
    let onTap: (WorkoutSession) -> Void

    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 26.1, *) {
            content
        } else {
            content
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if isEnabled, let session {
                        ActiveWorkoutMiniBar(session: session) {
                            onTap(session)
                        }
                        .padding(.horizontal, IronlineTheme.spacingM)
                        .padding(.vertical, IronlineTheme.spacingS)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .animation(.spring(response: 0.28, dampingFraction: 0.88), value: session?.id)
        }
        #else
        content
        #endif
    }
}

// MARK: - Native TabView Bottom Accessory (iOS 26.1+)

#if os(iOS)
@available(iOS 26.1, *)
private struct ActiveWorkoutAccessoryBar: View {
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    let session: WorkoutSession
    let onTap: () -> Void

    private var isInline: Bool {
        placement == .inline
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let now = context.date
            let elapsed = session.durationSeconds(at: now)
            let timer = RestTimerEngine.snapshot(for: session, now: now)

            Button(action: onTap) {
                HStack(spacing: isInline ? 6 : IronlineTheme.spacingS) {
                    Circle()
                        .fill(IronlineTheme.accentFill)
                        .frame(width: 6, height: 6)

                    Text(session.name.isEmpty ? "In progress" : session.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(IronlineTheme.textPrimary)
                        .lineLimit(1)

                    Spacer(minLength: 6)

                    MiniBarDualReadout(elapsed: elapsed, timer: timer)

                    if !isInline {
                        Image(systemName: "chevron.up")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(IronlineTheme.textTertiary)
                    }
                }
                .padding(.horizontal, isInline ? 12 : IronlineTheme.spacingL)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Resume active workout \(session.name)")
            .accessibilityIdentifier("workout.minibar")
        }
    }
}
#endif

// MARK: - Fallback Capsule Active Workout Mini-Bar (iOS 17–26.0)

private struct ActiveWorkoutMiniBar: View {
    let session: WorkoutSession
    let onTap: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let now = context.date
            let elapsed = session.durationSeconds(at: now)
            let timer = RestTimerEngine.snapshot(for: session, now: now)

            Button(action: onTap) {
                HStack(spacing: IronlineTheme.spacingS) {
                    Circle()
                        .fill(IronlineTheme.accentFill)
                        .frame(width: 6, height: 6)

                    Text(session.name.isEmpty ? "In progress" : session.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(IronlineTheme.textPrimary)
                        .lineLimit(1)

                    Spacer(minLength: IronlineTheme.spacingS)

                    MiniBarDualReadout(elapsed: elapsed, timer: timer)

                    Image(systemName: "chevron.up")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(IronlineTheme.textTertiary)
                }
                .padding(.horizontal, IronlineTheme.spacingL)
                .frame(minHeight: 48)
                .background(
                    Capsule(style: .continuous)
                        .fill(.ultraThinMaterial)
                        .shadow(color: Color.black.opacity(0.14), radius: 10, x: 0, y: 3)
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(IronlineTheme.border, lineWidth: 0.75)
                )
                .contentShape(Capsule(style: .continuous))
            }
            .buttonStyle(IronlinePressStyle(pressedScale: 0.985))
            .accessibilityLabel("Resume active workout \(session.name)")
            .accessibilityIdentifier("workout.minibar")
        }
    }
}

// MARK: - Shared Dual Readout (Elapsed · Rest State)

private struct MiniBarDualReadout: View {
    let elapsed: Int
    let timer: RestTimerSnapshot

    var body: some View {
        HStack(spacing: 5) {
            Text(UnitConverter.formatDuration(elapsed))
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(IronlineTheme.textSecondary)

            switch timer.status {
            case .running:
                Text("·")
                    .font(.subheadline)
                    .foregroundStyle(IronlineTheme.textTertiary)
                Text("Rest \(UnitConverter.formatCountdown(timer.remainingSeconds))")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(IronlineTheme.accent)
            case .paused:
                Text("·")
                    .font(.subheadline)
                    .foregroundStyle(IronlineTheme.textTertiary)
                Text("Paused \(UnitConverter.formatCountdown(timer.remainingSeconds))")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(IronlineTheme.warning)
            case .finished:
                Text("·")
                    .font(.subheadline)
                    .foregroundStyle(IronlineTheme.textTertiary)
                Text("Rest done")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(IronlineTheme.success)
            case .idle:
                EmptyView()
            }
        }
        .lineLimit(1)
        .layoutPriority(1)
    }
}
