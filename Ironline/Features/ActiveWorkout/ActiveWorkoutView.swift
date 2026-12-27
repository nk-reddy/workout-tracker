import SwiftUI
import SwiftData

#if canImport(UIKit)
import UIKit
#endif

/// Hero live workout logging screen with sticky header, pacing pill, rest timer bar, PR toast, and one-handed controls.
public struct ActiveWorkoutView: View {
    public let session: WorkoutSession
    public let preferences: AppPreferences
    public let allSessions: [WorkoutSession]
    public let onDismiss: () -> Void
    public let onFinished: (WorkoutSession) -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase

    @FocusState private var focusedField: ActiveFieldFocus?

    @State private var showingAddExercises = false
    @State private var showingRestOverlay = false
    @State private var showingPacingSheet = false
    @State private var showingReorderSheet = false
    @State private var showingNotesSheet = false
    @State private var showingRenameAlert = false
    @State private var showingDiscardDialog = false
    @State private var showingEmptyFinishDialog = false

    @State private var draftTitle = ""
    @State private var draftWorkoutNotes = ""
    @State private var substituteTarget: SessionExercise?
    @State private var removeTarget: SessionExercise?

    @State private var prToast: PRToastItem?
    @State private var toastDismissTask: Task<Void, Never>?

    public init(
        session: WorkoutSession,
        preferences: AppPreferences,
        allSessions: [WorkoutSession],
        onDismiss: @escaping () -> Void,
        onFinished: @escaping (WorkoutSession) -> Void
    ) {
        self.session = session
        self.preferences = preferences
        self.allSessions = allSessions
        self.onDismiss = onDismiss
        self.onFinished = onFinished
    }

    private var sortedExercises: [SessionExercise] {
        session.sortedExercises
    }

    private var overallProgress: Double {
        let total = session.totalSetCount
        guard total > 0 else { return 0 }
        return Double(session.completedSetCount) / Double(total)
    }

    private var isTimerBarVisible: Bool {
        session.timerStatus == .running || session.timerStatus == .paused || session.timerStatus == .finished
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            IronlineTheme.background.ignoresSafeArea()

            VStack(spacing: 0) {
                stickyHeader

                ScrollView {
                    VStack(spacing: IronlineTheme.spacingM) {
                        if sortedExercises.isEmpty {
                            emptyWorkoutPrompt
                        } else {
                            ForEach(sortedExercises, id: \.id) { ex in
                                ExerciseLogCard(
                                    exercise: ex,
                                    session: session,
                                    preferences: preferences,
                                    allSessions: allSessions,
                                    focusedField: $focusedField,
                                    onSubstitute: {
                                        substituteTarget = ex
                                    },
                                    onReorder: {
                                        showingReorderSheet = true
                                    },
                                    onRequestRemove: {
                                        removeTarget = ex
                                    },
                                    onSetCompleted: { completedEx, completedSet, newPRs in
                                        handleAfterSetCompleted(
                                            exercise: completedEx,
                                            set: completedSet,
                                            newPRs: newPRs
                                        )
                                    }
                                )
                            }
                        }

                        addExerciseButton
                    }
                    .padding(.horizontal, IronlineTheme.spacingM)
                    .padding(.top, IronlineTheme.spacingM)
                    .padding(.bottom, isTimerBarVisible ? 120 : 40)
                }
                .scrollDismissesKeyboard(.interactively)
            }

            // Celebratory PR Toast Banner
            if let toast = prToast {
                VStack {
                    prToastBanner(toast)
                        .padding(.horizontal, IronlineTheme.spacingM)
                        .padding(.top, 118)
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(20)
                .allowsHitTesting(false)
            }

            // Sticky Bottom Rest Timer Bar
            if isTimerBarVisible {
                RestTimerBar(
                    session: session,
                    preferences: preferences,
                    onExpand: {
                        showingRestOverlay = true
                    }
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(10)
            }
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.82), value: isTimerBarVisible)
        .animation(.spring(response: 0.35, dampingFraction: 0.78), value: prToast?.id)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                keyboardToolbarContent
            }
        }
        .onAppear {
            updateIdleTimer(active: preferences.keepScreenAwakeDuringWorkout)
            reconcileTimer(now: .now)
            if session.timerStatus == .running || session.timerStatus == .paused {
                LiveActivityService.shared.startOrUpdate(
                    session: session,
                    enabled: preferences.liveActivityEnabled
                )
            }
        }
        .onDisappear {
            updateIdleTimer(active: false)
            toastDismissTask?.cancel()
        }
        .onChange(of: preferences.keepScreenAwakeDuringWorkout) { _, keepAwake in
            updateIdleTimer(active: keepAwake)
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                reconcileTimer(now: .now)
            }
        }
        // Rest Timer full sheet
        .sheet(isPresented: $showingRestOverlay) {
            RestTimerOverlay(session: session, preferences: preferences)
        }
        // Calm informational Pacing sheet
        .sheet(isPresented: $showingPacingSheet) {
            PacingSheet(session: session, preferences: preferences)
        }
        // Reorder exercises sheet
        .sheet(isPresented: $showingReorderSheet) {
            ReorderExercisesSheet(session: session, preferences: preferences)
        }
        // Add exercises picker
        .sheet(isPresented: $showingAddExercises) {
            NavigationStack {
                ExerciseLibraryView(
                    mode: .pickMultiple(title: "Add Exercises") { exercises in
                        for exercise in exercises {
                            _ = WorkoutSessionService.addExercise(
                                exercise,
                                to: session,
                                history: allSessions,
                                preferences: preferences,
                                context: modelContext
                            )
                        }
                        HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                    },
                    hapticsEnabled: preferences.hapticsEnabled
                )
            }
        }
        // Substitute exercise picker
        .sheet(item: $substituteTarget) { target in
            NavigationStack {
                ExerciseLibraryView(
                    mode: .pickSingle(title: "Substitute Exercise") { replacement in
                        WorkoutSessionService.substituteExercise(
                            target,
                            with: replacement,
                            history: allSessions,
                            preferences: preferences,
                            context: modelContext
                        )
                        HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                    },
                    hapticsEnabled: preferences.hapticsEnabled
                )
            }
        }
        // Workout notes editor
        .sheet(isPresented: $showingNotesSheet) {
            WorkoutNotesEditorSheet(
                title: session.name,
                notes: $draftWorkoutNotes,
                onSave: {
                    session.notes = draftWorkoutNotes.trimmingCharacters(in: .whitespacesAndNewlines)
                    WorkoutSessionService.saveContext(modelContext)
                }
            )
        }
        // Rename workout alert
        .alert("Rename Workout", isPresented: $showingRenameAlert) {
            TextField("Workout name", text: $draftTitle)
            Button("Save") {
                let trimmed = draftTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    session.name = trimmed
                    WorkoutSessionService.saveContext(modelContext)
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        // Discard workout confirmation
        .confirmationDialog(
            "Discard Workout?",
            isPresented: $showingDiscardDialog,
            titleVisibility: .visible
        ) {
            Button("Discard Workout", role: .destructive) {
                HapticsManager.shared.destructive(enabled: preferences.hapticsEnabled)
                WorkoutSessionService.discardWorkout(session, context: modelContext)
                LiveActivityService.shared.end()
                NotificationService.shared.cancelRestTimerNotifications()
                onDismiss()
            }
            Button("Keep Logging", role: .cancel) {}
        } message: {
            Text("All sets logged in this session will be permanently removed.")
        }
        // Remove exercise confirmation
        .confirmationDialog(
            "Remove \(removeTarget?.exerciseNameSnapshot ?? "Exercise")?",
            isPresented: Binding(
                get: { removeTarget != nil },
                set: { if !$0 { removeTarget = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Remove Exercise", role: .destructive) {
                if let target = removeTarget {
                    HapticsManager.shared.destructive(enabled: preferences.hapticsEnabled)
                    WorkoutSessionService.removeExercise(target, from: session, context: modelContext)
                }
                removeTarget = nil
            }
            Button("Cancel", role: .cancel) { removeTarget = nil }
        } message: {
            Text("All sets for this exercise in the current session will be removed.")
        }
        // Finishing with zero completed sets
        .confirmationDialog(
            "No Completed Sets",
            isPresented: $showingEmptyFinishDialog,
            titleVisibility: .visible
        ) {
            Button("Finish Anyway") {
                completeWorkout()
            }
            Button("Discard Workout", role: .destructive) {
                HapticsManager.shared.destructive(enabled: preferences.hapticsEnabled)
                WorkoutSessionService.discardWorkout(session, context: modelContext)
                LiveActivityService.shared.end()
                NotificationService.shared.cancelRestTimerNotifications()
                onDismiss()
            }
            Button("Keep Logging", role: .cancel) {}
        } message: {
            Text("You haven't checked off any sets yet.")
        }
    }

    // MARK: - Sticky Header

    private var stickyHeader: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let pacing = PacingEngine.snapshot(
                for: session,
                defaultRestSeconds: preferences.defaultRestSeconds,
                now: context.date
            )

            VStack(spacing: IronlineTheme.spacingS) {
                HStack(spacing: IronlineTheme.spacingS) {
                    // Minimize / hide active workout (keeps running in background via mini-bar)
                    Button {
                        focusedField = nil
                        HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
                        onDismiss()
                    } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(IronlineTheme.textPrimary)
                            .frame(width: 44, height: 44)
                            .background(IronlineTheme.surfaceElevated, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Minimize workout")

                    // Editable title + live elapsed timer
                    Button {
                        draftTitle = session.name
                        showingRenameAlert = true
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(session.name.isEmpty ? "Workout" : session.name)
                                .font(.system(size: 17, weight: .bold))
                                .foregroundStyle(IronlineTheme.textPrimary)
                                .lineLimit(1)

                            HStack(spacing: 6) {
                                Circle()
                                    .fill(IronlineTheme.accentFill)
                                    .frame(width: 6, height: 6)
                                Text(UnitConverter.formatDuration(session.durationSeconds(at: context.date)))
                                    .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
                                    .foregroundStyle(IronlineTheme.textSecondary)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Spacer(minLength: 4)

                    // Finish CTA
                    Button {
                        focusedField = nil
                        if session.completedSetCount == 0 {
                            showingEmptyFinishDialog = true
                        } else {
                            completeWorkout()
                        }
                    } label: {
                        Text("Finish")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(IronlineTheme.accentInk)
                            .padding(.horizontal, 16)
                            .frame(height: 38)
                            .background(IronlineTheme.accentFill, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .frame(minHeight: IronlineTheme.minTouchTarget)

                    // Overflow menu
                    Menu {
                        Button {
                            draftTitle = session.name
                            showingRenameAlert = true
                        } label: {
                            Label("Rename Workout", systemImage: "pencil")
                        }

                        Button {
                            draftWorkoutNotes = session.notes
                            showingNotesSheet = true
                        } label: {
                            Label(session.notes.isEmpty ? "Add Workout Notes" : "Edit Workout Notes", systemImage: "note.text")
                        }

                        Button {
                            showingReorderSheet = true
                        } label: {
                            Label("Reorder Exercises", systemImage: "arrow.up.arrow.down")
                        }
                        .disabled(sortedExercises.count < 2)

                        Button {
                            showingPacingSheet = true
                        } label: {
                            Label("Target Duration & Pacing", systemImage: "clock")
                        }

                        Divider()

                        Button(role: .destructive) {
                            showingDiscardDialog = true
                        } label: {
                            Label("Discard Workout", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.system(size: 21, weight: .semibold))
                            .foregroundStyle(IronlineTheme.textSecondary)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Workout options")
                }
                .padding(.horizontal, IronlineTheme.spacingM)

                // Informational pacing pill row
                HStack(spacing: IronlineTheme.spacingS) {
                    Button {
                        HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
                        showingPacingSheet = true
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "clock.badge.checkmark")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(IronlineTheme.accent)

                            Text("\(pacing.completedSets)/\(pacing.totalSets) sets")
                                .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(IronlineTheme.textPrimary)

                            Text("•")
                                .foregroundStyle(IronlineTheme.textTertiary)

                            Text(pacing.remainingSets == 0 ? "Complete" : "~\(max(1, Int((Double(pacing.estimatedRemainingSeconds) / 60.0).rounded())))m left")
                                .font(.system(size: 12, weight: .medium, design: .rounded).monospacedDigit())
                                .foregroundStyle(IronlineTheme.textSecondary)

                            if let target = session.targetDurationMinutes {
                                Text("•")
                                    .foregroundStyle(IronlineTheme.textTertiary)
                                Text("Goal \(target)m")
                                    .font(.system(size: 12, weight: .medium, design: .rounded).monospacedDigit())
                                    .foregroundStyle(IronlineTheme.textSecondary)
                            }

                            Spacer(minLength: 0)

                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(IronlineTheme.textTertiary)
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 34)
                        .background(IronlineTheme.surfaceElevated, in: Capsule())
                    }
                    .buttonStyle(.plain)

                    if session.timerStatus == .idle {
                        Button {
                            let duration = max(15, preferences.defaultRestSeconds)
                            RestTimerEngine.start(session: session, durationSeconds: duration, exercise: nil, now: context.date)
                            WorkoutSessionService.saveContext(modelContext)
                            RestTimerSync.sync(session: session, preferences: preferences, now: context.date)
                            HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
                        } label: {
                            Image(systemName: "timer")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(IronlineTheme.textPrimary)
                                .frame(width: 34, height: 34)
                                .background(IronlineTheme.surfaceElevated, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Start rest timer")
                    }
                }
                .padding(.horizontal, IronlineTheme.spacingM)

                // Overall workout progress bar hugging the bottom edge
                ProgressBarView(
                    progress: overallProgress,
                    height: 3,
                    tint: IronlineTheme.accentFill
                )
            }
            .padding(.top, IronlineTheme.spacingS)
            .background(IronlineTheme.surface)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(IronlineTheme.border.opacity(0.6))
                    .frame(height: 0.5)
            }
            .onChange(of: Int(context.date.timeIntervalSince1970)) { _, _ in
                reconcileTimer(now: context.date)
            }
        }
    }

    // MARK: - Content Sections

    private var emptyWorkoutPrompt: some View {
        VStack(spacing: IronlineTheme.spacingM) {
            ZStack {
                Circle()
                    .fill(IronlineTheme.accentSoft)
                    .frame(width: 60, height: 60)
                Image(systemName: "dumbbell.fill")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(IronlineTheme.accent)
            }
            Text("Ready to lift?")
                .font(IronlineTheme.sectionTitle)
                .foregroundStyle(IronlineTheme.textPrimary)
            Text("Add your first exercise to start logging sets, tracking PRs, and running rest timers.")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(IronlineTheme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, IronlineTheme.spacingM)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .background(IronlineTheme.surface, in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusLarge))
        .overlay(
            RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusLarge)
                .stroke(IronlineTheme.border, lineWidth: 1)
        )
    }

    private var addExerciseButton: some View {
        PrimaryActionButton(title: "Add Exercise", icon: "plus") {
            focusedField = nil
            HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
            showingAddExercises = true
        }
        .padding(.top, IronlineTheme.spacingS)
    }

    private func prToastBanner(_ toast: PRToastItem) -> some View {
        HStack(spacing: IronlineTheme.spacingM) {
            ZStack {
                Circle()
                    .fill(IronlineTheme.accentFill)
                    .frame(width: 38, height: 38)
                Image(systemName: "trophy.fill")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(IronlineTheme.accentInk)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("NEW PERSONAL RECORD!")
                    .font(.system(size: 10, weight: .black))
                    .tracking(0.8)
                    .foregroundStyle(IronlineTheme.accent)
                Text("\(toast.exerciseName) · \(toast.prTypes.map(\.rawValue).joined(separator: ", "))")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(IronlineTheme.textPrimary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
        .padding(IronlineTheme.spacingM)
        .background(IronlineTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium))
        .overlay(
            RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium)
                .stroke(IronlineTheme.accent.opacity(0.65), lineWidth: 1.5)
        )
        .shadow(color: Color.black.opacity(0.45), radius: 16, y: 6)
    }

    // MARK: - Keyboard Toolbar

    @ViewBuilder
    private var keyboardToolbarContent: some View {
        if case let .weight(setID) = focusedField {
            Button("-\(formatStep(preferences.weightUnit.defaultStep))") {
                stepWeight(setID: setID, deltaDisplay: -preferences.weightUnit.defaultStep)
            }
            .font(.system(size: 14, weight: .bold, design: .rounded).monospacedDigit())
            .foregroundStyle(IronlineTheme.textPrimary)

            Button("+\(formatStep(preferences.weightUnit.defaultStep))") {
                stepWeight(setID: setID, deltaDisplay: preferences.weightUnit.defaultStep)
            }
            .font(.system(size: 14, weight: .bold, design: .rounded).monospacedDigit())
            .foregroundStyle(IronlineTheme.accent)
        }

        Spacer()

        Button("Done") {
            focusedField = nil
            WorkoutSessionService.saveContext(modelContext)
        }
        .font(.system(size: 15, weight: .bold))
        .foregroundStyle(IronlineTheme.accent)
    }

    // MARK: - Actions & Helpers

    private func handleAfterSetCompleted(exercise: SessionExercise, set: LoggedSet, newPRs: [PRType]) {
        RestTimerSync.sync(session: session, preferences: preferences, now: .now)

        if !newPRs.isEmpty {
            showPRToast(exerciseName: exercise.exerciseNameSnapshot, prTypes: newPRs)
        }
    }

    private func showPRToast(exerciseName: String, prTypes: [PRType]) {
        toastDismissTask?.cancel()
        let item = PRToastItem(exerciseName: exerciseName, prTypes: prTypes)
        prToast = item
        toastDismissTask = Task {
            try? await Task.sleep(for: .seconds(3.2))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                if prToast?.id == item.id {
                    prToast = nil
                }
            }
        }
    }

    private func reconcileTimer(now: Date) {
        if RestTimerEngine.reconcileFinishedIfNeeded(session: session, now: now) {
            WorkoutSessionService.saveContext(modelContext)
            HapticsManager.shared.timerFinished(enabled: preferences.hapticsEnabled)
            SoundManager.shared.playTimerFinished(enabled: preferences.soundEnabled)
            LiveActivityService.shared.startOrUpdate(
                session: session,
                enabled: preferences.liveActivityEnabled
            )
        }
    }

    private func completeWorkout() {
        let newPRs = WorkoutSessionService.finishWorkout(
            session,
            history: allSessions,
            context: modelContext
        )
        NotificationService.shared.cancelRestTimerNotifications()
        LiveActivityService.shared.end()

        if !newPRs.isEmpty {
            HapticsManager.shared.prAchieved(enabled: preferences.hapticsEnabled)
            SoundManager.shared.playPRAchieved(enabled: preferences.soundEnabled)
        } else {
            HapticsManager.shared.setCompleted(enabled: preferences.hapticsEnabled)
        }

        onFinished(session)
    }

    private func stepWeight(setID: UUID, deltaDisplay: Double) {
        guard let targetSet = session.exercises.flatMap(\.sets).first(where: { $0.id == setID }) else { return }
        HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
        let current = UnitConverter.displayWeight(targetSet.weightKg, in: preferences.weightUnit)
        let updated = max(0, current + deltaDisplay)
        targetSet.weightKg = UnitConverter.storageKg(updated, from: preferences.weightUnit)
        WorkoutSessionService.saveContext(modelContext)
    }

    private func formatStep(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(value))" : String(format: "%.1f", value)
    }

    private func updateIdleTimer(active: Bool) {
        #if canImport(UIKit) && os(iOS)
        UIApplication.shared.isIdleTimerDisabled = active
        #endif
    }
}

private struct PRToastItem: Identifiable, Equatable {
    let id = UUID()
    let exerciseName: String
    let prTypes: [PRType]
}

/// Drag-and-drop sheet for reordering exercises in the active workout.
private struct ReorderExercisesSheet: View {
    let session: WorkoutSession
    let preferences: AppPreferences

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        NavigationStack {
            List {
                ForEach(session.sortedExercises, id: \.id) { ex in
                    HStack(spacing: IronlineTheme.spacingM) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ex.exerciseNameSnapshot)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(IronlineTheme.textPrimary)
                            Text("\(ex.muscleGroup.rawValue) · \(ex.completedSetCount)/\(ex.sets.count) sets")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(IronlineTheme.textSecondary)
                        }
                        Spacer()
                    }
                    .listRowBackground(IronlineTheme.surface)
                }
                .onMove { offsets, destination in
                    HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
                    WorkoutSessionService.moveExercises(
                        in: session,
                        fromOffsets: offsets,
                        toOffset: destination,
                        context: modelContext
                    )
                }
            }
            #if os(iOS)
            .environment(\.editMode, .constant(.active))
            #endif
            .scrollContentBackground(.hidden)
            .background(IronlineTheme.background.ignoresSafeArea())
            .navigationTitle("Reorder Exercises")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.bold)
                        .foregroundStyle(IronlineTheme.accent)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

/// Workout notes editor sheet.
private struct WorkoutNotesEditorSheet: View {
    let title: String
    @Binding var notes: String
    let onSave: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: IronlineTheme.spacingM) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(IronlineTheme.textSecondary)

                TextEditor(text: $notes)
                    .scrollContentBackground(.hidden)
                    .padding(IronlineTheme.spacingM)
                    .frame(minHeight: 160)
                    .background(IronlineTheme.surface, in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium))
                    .overlay(
                        RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium)
                            .stroke(IronlineTheme.border, lineWidth: 1)
                    )
                    .foregroundStyle(IronlineTheme.textPrimary)

                Spacer()
            }
            .padding(IronlineTheme.spacingL)
            .background(IronlineTheme.background.ignoresSafeArea())
            .navigationTitle("Workout Notes")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .foregroundStyle(IronlineTheme.textSecondary)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave()
                        dismiss()
                    }
                    .fontWeight(.bold)
                    .foregroundStyle(IronlineTheme.accent)
                }
            }
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }
}
