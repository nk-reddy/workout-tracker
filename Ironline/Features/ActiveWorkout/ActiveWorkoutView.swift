import SwiftUI
import SwiftData

#if canImport(UIKit)
import UIKit
#endif

/// Calm, native-feeling V2 live workout logger: slim top bar, flat hairline-separated exercise list,
/// auto-highlighted next incomplete set, and persistent bottom rest timer bar via safeAreaInset.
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
    @State private var lastActiveExerciseID: UUID?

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

    private var nextIncompleteExercise: SessionExercise? {
        if let activeID = lastActiveExerciseID,
           let recent = sortedExercises.first(where: { $0.id == activeID && !$0.isSkipped && $0.sets.contains(where: { !$0.isCompleted }) }) {
            return recent
        }
        if let active = sortedExercises.first(where: { !$0.isSkipped && $0.sets.contains(where: { !$0.isCompleted }) }) {
            return active
        }
        return sortedExercises.first(where: { $0.sets.contains(where: { !$0.isCompleted }) })
    }

    private var nextIncompleteSetID: UUID? {
        guard let exercise = nextIncompleteExercise else { return nil }
        return exercise.sortedSets.first(where: { !$0.isCompleted })?.id
    }

    private var restTimerTargetExercise: SessionExercise? {
        nextIncompleteExercise ?? sortedExercises.last
    }

    public var body: some View {
        VStack(spacing: 0) {
            slimTopBar

            ZStack(alignment: .top) {
                ScrollView {
                    VStack(spacing: 0) {
                        if sortedExercises.isEmpty {
                            emptyWorkoutPrompt
                        } else {
                            ForEach(Array(sortedExercises.enumerated()), id: \.element.id) { index, ex in
                                ExerciseLogCard(
                                    exercise: ex,
                                    session: session,
                                    preferences: preferences,
                                    allSessions: allSessions,
                                    focusedField: $focusedField,
                                    highlightedSetID: nextIncompleteSetID,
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
                                    },
                                    onSetUnchecked: { uncheckedEx, uncheckedSet in
                                        handleAfterSetUnchecked(
                                            exercise: uncheckedEx,
                                            set: uncheckedSet
                                        )
                                    }
                                )
                                .padding(.top, index > 0 ? 12 : 0)

                                if index < sortedExercises.count - 1 {
                                    HairlineDivider(leadingInset: IronlineTheme.spacingL)
                                }
                            }
                        }

                        addExerciseButton
                    }
                    .padding(.bottom, 56)
                }
                .scrollDismissesKeyboard(.interactively)

                if let toast = prToast {
                    prToastBanner(toast)
                        .padding(.horizontal, IronlineTheme.spacingL)
                        .padding(.top, IronlineTheme.spacingS)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .allowsHitTesting(false)
                        .zIndex(20)
                }
            }
        }
        .background(IronlineTheme.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            RestTimerBar(
                session: session,
                preferences: preferences,
                targetExercise: restTimerTargetExercise,
                isExpanded: showingRestOverlay,
                onExpand: {
                    showingRestOverlay = true
                }
            )
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.8), value: prToast?.id)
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
            if !session.isDeleted && session.modelContext != nil {
                WorkoutSessionService.saveContext(modelContext)
            }
        }
        .onChange(of: focusedField) { _, newFocus in
            guard let newFocus else { return }
            let targetSetID: UUID
            switch newFocus {
            case let .weight(id), let .reps(id):
                targetSetID = id
            }
            if let owner = sortedExercises.first(where: { ex in ex.sets.contains(where: { $0.id == targetSetID }) }) {
                lastActiveExerciseID = owner.id
            }
        }
        .onChange(of: preferences.keepScreenAwakeDuringWorkout) { _, keepAwake in
            updateIdleTimer(active: keepAwake)
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                reconcileTimer(now: .now)
            } else if !session.isDeleted && session.modelContext != nil {
                WorkoutSessionService.saveContext(modelContext)
            }
        }
        .sheet(isPresented: $showingRestOverlay) {
            RestTimerOverlay(
                session: session,
                preferences: preferences,
                targetExercise: restTimerTargetExercise
            )
        }
        .sheet(isPresented: $showingReorderSheet) {
            ReorderExercisesSheet(session: session, preferences: preferences)
        }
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
        .confirmationDialog(
            "Discard Workout?",
            isPresented: $showingDiscardDialog,
            titleVisibility: .visible
        ) {
            Button("Discard Workout", role: .destructive) {
                discardWorkout()
            }
            Button("Keep Logging", role: .cancel) {}
        } message: {
            Text("All sets logged in this session will be permanently removed.")
        }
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
        .alert("No Sets Completed", isPresented: $showingEmptyFinishDialog) {
            Button("Keep Training", role: .cancel) {}
            Button("Save Empty Workout") {
                completeWorkout()
            }
            Button("Discard Workout", role: .destructive) {
                discardWorkout()
            }
        } message: {
            Text("You haven't completed any sets in this workout yet.")
        }
    }

    // MARK: - Single Slim Native Top Bar

    private var slimTopBar: some View {
        TimelineView(.periodic(from: .now, by: 1.0)) { context in
            VStack(spacing: 0) {
                HStack(spacing: IronlineTheme.spacingXS) {
                    // Leading minimize (44x44)
                    Button {
                        focusedField = nil
                        WorkoutSessionService.saveContext(modelContext)
                        HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
                        onDismiss()
                    } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(IronlineTheme.textPrimary)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Minimize workout")
                    .accessibilityIdentifier("active.minimize")

                    // Center workout title (tap to rename) + single quiet monospaced elapsed clock
                    Button {
                        draftTitle = session.name
                        showingRenameAlert = true
                    } label: {
                        VStack(spacing: 1) {
                            Text(session.name.isEmpty ? "Workout" : session.name)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(IronlineTheme.textPrimary)
                                .lineLimit(1)

                            Text(UnitConverter.formatDuration(session.durationSeconds(at: context.date)))
                                .font(.caption2.weight(.medium))
                                .monospacedDigit()
                                .foregroundStyle(IronlineTheme.textSecondary)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(session.name.isEmpty ? "Workout" : session.name), elapsed \(UnitConverter.formatDuration(session.durationSeconds(at: context.date))). Tap to rename.")

                    // Trailing compact Copper Finish button + overflow menu
                    HStack(spacing: 8) {
                        Button {
                            focusedField = nil
                            WorkoutSessionService.saveContext(modelContext)
                            if session.completedSetCount == 0 {
                                showingEmptyFinishDialog = true
                            } else {
                                completeWorkout()
                            }
                        } label: {
                            Text("Finish")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(IronlineTheme.accentInk)
                                .padding(.horizontal, 12)
                                .frame(height: 30)
                                .background(
                                    IronlineTheme.accentFill,
                                    in: Capsule(style: .continuous)
                                )
                                .frame(minHeight: IronlineTheme.minTouchTarget)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Finish workout")
                        .accessibilityIdentifier("active.finish")

                        Menu {
                            Button {
                                draftWorkoutNotes = session.notes
                                showingNotesSheet = true
                            } label: {
                                Label(
                                    session.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                        ? "Workout Notes"
                                        : "Edit Workout Notes",
                                    systemImage: "note.text"
                                )
                            }

                            Button {
                                focusedField = nil
                                showingAddExercises = true
                            } label: {
                                Label("Add Exercise", systemImage: "plus")
                            }

                            Button {
                                focusedField = nil
                                showingReorderSheet = true
                            } label: {
                                Label("Reorder Exercises", systemImage: "arrow.up.arrow.down")
                            }
                            .disabled(sortedExercises.count < 2)

                            Divider()

                            Button(role: .destructive) {
                                showingDiscardDialog = true
                            } label: {
                                Label("Discard Workout", systemImage: "trash")
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(IronlineTheme.textSecondary)
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel("Workout options")
                        .accessibilityIdentifier("active.menu")
                    }
                }
                .padding(.horizontal, IronlineTheme.spacingXS)
                .frame(minHeight: 50)

                // Crisp 2pt progress line along bottom edge
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Rectangle()
                            .fill(IronlineTheme.hairline)
                        Rectangle()
                            .fill(IronlineTheme.accentFill)
                            .frame(width: max(0, geo.size.width * min(max(overallProgress, 0), 1)))
                            .animation(.easeOut(duration: 0.25), value: overallProgress)
                    }
                }
                .frame(height: 2)
            }
            .background(IronlineTheme.background)
            .onChange(of: context.date) { _, newDate in
                if session.timerStatus == .running {
                    reconcileTimer(now: newDate)
                }
            }
        }
    }

    // MARK: - Content Sections

    private var emptyWorkoutPrompt: some View {
        EmptyStateView(
            icon: "dumbbell",
            title: "No exercises yet",
            message: "Add an exercise to start logging sets.",
            actionTitle: "Add Exercise",
            actionIcon: "plus"
        ) {
            focusedField = nil
            HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
            showingAddExercises = true
        }
        .padding(.top, IronlineTheme.spacingXL)
    }

    private var addExerciseButton: some View {
        Group {
            if !sortedExercises.isEmpty {
                VStack(spacing: 0) {
                    HairlineDivider(leadingInset: IronlineTheme.spacingL)
                    Button {
                        focusedField = nil
                        HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                        showingAddExercises = true
                    } label: {
                        HStack(spacing: IronlineTheme.spacingS) {
                            Image(systemName: "plus")
                                .font(.system(size: 14, weight: .semibold))
                            Text("Add exercise")
                                .font(.body.weight(.semibold))
                        }
                        .foregroundStyle(IronlineTheme.accent)
                        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                        .padding(.horizontal, IronlineTheme.spacingL)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func prToastBanner(_ toast: PRToastItem) -> some View {
        HStack(spacing: IronlineTheme.spacingS) {
            Image(systemName: "trophy.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(IronlineTheme.accentInk)
                .frame(width: 28, height: 28)
                .background(IronlineTheme.accentFill, in: Circle())

            VStack(alignment: .leading, spacing: 1) {
                Text("Personal record")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(IronlineTheme.accent)
                Text("\(toast.exerciseName) · \(toast.prTypes.map(\.rawValue).joined(separator: ", "))")
                    .font(.caption)
                    .foregroundStyle(IronlineTheme.textPrimary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, IronlineTheme.spacingM)
        .padding(.vertical, 10)
        .background(IronlineTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium, style: .continuous))
        .shadow(color: Color.black.opacity(0.28), radius: 12, y: 4)
    }

    // MARK: - Keyboard Toolbar

    @ViewBuilder
    private var keyboardToolbarContent: some View {
        switch focusedField {
        case let .weight(setID):
            let step = preferences.weightUnit.defaultStep
            Button("−\(formatStep(step))") {
                stepWeight(setID: setID, deltaDisplay: -step)
            }
            .font(.system(size: 14, weight: .semibold, design: .rounded).monospacedDigit())
            .foregroundStyle(IronlineTheme.textPrimary)

            Button("+\(formatStep(step))") {
                stepWeight(setID: setID, deltaDisplay: step)
            }
            .font(.system(size: 14, weight: .semibold, design: .rounded).monospacedDigit())
            .foregroundStyle(IronlineTheme.accent)

        case let .reps(setID):
            Button("−1") {
                stepReps(setID: setID, delta: -1)
            }
            .font(.system(size: 14, weight: .semibold, design: .rounded).monospacedDigit())
            .foregroundStyle(IronlineTheme.textPrimary)

            Button("+1") {
                stepReps(setID: setID, delta: 1)
            }
            .font(.system(size: 14, weight: .semibold, design: .rounded).monospacedDigit())
            .foregroundStyle(IronlineTheme.accent)

        case nil:
            EmptyView()
        }

        Spacer()

        if focusedField != nil {
            Button("Next") {
                advanceFocus()
            }
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(IronlineTheme.textPrimary)

            Button("Done") {
                focusedField = nil
                WorkoutSessionService.saveContext(modelContext)
            }
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(IronlineTheme.accent)
        }
    }

    // MARK: - Actions & Helpers

    private func advanceFocus() {
        WorkoutSessionService.saveContext(modelContext)
        switch focusedField {
        case let .weight(setID):
            focusedField = .reps(setID)

        case let .reps(setID):
            let orderedSets = sortedExercises
                .filter { !$0.isSkipped }
                .flatMap(\.sortedSets)

            if let idx = orderedSets.firstIndex(where: { $0.id == setID }) {
                let remaining = orderedSets[(idx + 1)...]
                if let nextSet = remaining.first(where: { !$0.isCompleted }) {
                    focusedField = .weight(nextSet.id)
                    return
                }
            }
            if let fallbackID = nextIncompleteSetID, fallbackID != setID {
                focusedField = .weight(fallbackID)
            } else {
                focusedField = nil
            }

        case nil:
            break
        }
    }

    private func handleAfterSetCompleted(exercise: SessionExercise, set: LoggedSet, newPRs: [PRType]) {
        lastActiveExerciseID = exercise.id
        if set.setType != .warmup && exercise.restSeconds > 0 {
            RestTimerSync.sync(session: session, preferences: preferences, now: .now)
        } else if session.timerStatus == .running || session.timerStatus == .paused {
            // Keep Live Activity set progress fresh even when completing a warm-up set.
            LiveActivityService.shared.startOrUpdate(
                session: session,
                enabled: preferences.liveActivityEnabled
            )
        }

        if !newPRs.isEmpty {
            showPRToast(exerciseName: exercise.exerciseNameSnapshot, prTypes: newPRs)
        }
    }

    private func handleAfterSetUnchecked(exercise: SessionExercise, set: LoggedSet) {
        lastActiveExerciseID = exercise.id
        if session.timerStatus == .running || session.timerStatus == .paused {
            LiveActivityService.shared.startOrUpdate(
                session: session,
                enabled: preferences.liveActivityEnabled
            )
        }
    }

    private func showPRToast(exerciseName: String, prTypes: [PRType]) {
        toastDismissTask?.cancel()
        let item = PRToastItem(exerciseName: exerciseName, prTypes: prTypes)
        prToast = item
        toastDismissTask = Task {
            try? await Task.sleep(for: .seconds(3.0))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                if prToast?.id == item.id {
                    prToast = nil
                }
            }
        }
    }

    private func reconcileTimer(now: Date) {
        guard !session.isDeleted && session.modelContext != nil else { return }
        if RestTimerEngine.reconcileFinishedIfNeeded(session: session, now: now) {
            WorkoutSessionService.saveContext(modelContext)
            HapticsManager.shared.timerFinished(enabled: preferences.hapticsEnabled)
            RestTimerSync.sync(session: session, preferences: preferences, now: now)
        }
    }

    private func completeWorkout() {
        focusedField = nil
        toastDismissTask?.cancel()
        toastDismissTask = nil
        prToast = nil
        guard !session.isDeleted && session.modelContext != nil else {
            onDismiss()
            return
        }
        let newPRs = WorkoutSessionService.finishWorkout(
            session,
            history: allSessions,
            context: modelContext
        )
        NotificationService.shared.cancelRestTimerNotifications()
        LiveActivityService.shared.end()

        if !newPRs.isEmpty {
            HapticsManager.shared.prAchieved(enabled: preferences.hapticsEnabled)
        } else {
            HapticsManager.shared.setCompleted(enabled: preferences.hapticsEnabled)
        }

        onFinished(session)
    }

    private func discardWorkout() {
        focusedField = nil
        toastDismissTask?.cancel()
        toastDismissTask = nil
        prToast = nil
        HapticsManager.shared.destructive(enabled: preferences.hapticsEnabled)
        if !session.isDeleted && session.modelContext != nil {
            WorkoutSessionService.discardWorkout(session, context: modelContext)
        }
        LiveActivityService.shared.end()
        NotificationService.shared.cancelRestTimerNotifications()
        onDismiss()
    }

    private func stepWeight(setID: UUID, deltaDisplay: Double) {
        guard let targetSet = session.exercises.flatMap(\.sets).first(where: { $0.id == setID }) else { return }
        HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
        let current = UnitConverter.displayWeight(targetSet.weightKg, in: preferences.weightUnit)
        let updated = min(5000, max(0, current + deltaDisplay))
        targetSet.weightKg = UnitConverter.storageKg(updated, from: preferences.weightUnit)
        WorkoutSessionService.saveContext(modelContext)
    }

    private func stepReps(setID: UUID, delta: Int) {
        guard let targetSet = session.exercises.flatMap(\.sets).first(where: { $0.id == setID }) else { return }
        HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
        targetSet.actualReps = max(0, min(999, targetSet.actualReps + delta))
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

// MARK: - Reorder Exercises Sheet

private struct ReorderExercisesSheet: View {
    let session: WorkoutSession
    let preferences: AppPreferences

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        NavigationStack {
            List {
                ForEach(session.sortedExercises, id: \.id) { ex in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ex.exerciseNameSnapshot)
                            .font(.body.weight(.medium))
                            .foregroundStyle(IronlineTheme.textPrimary)
                        Text("\(ex.completedSetCount)/\(ex.sets.count) sets")
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(IronlineTheme.textSecondary)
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
                        .fontWeight(.semibold)
                        .foregroundStyle(IronlineTheme.accent)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

// MARK: - Workout Notes Editor Sheet

private struct WorkoutNotesEditorSheet: View {
    let title: String
    @Binding var notes: String
    let onSave: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: IronlineTheme.spacingM) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(IronlineTheme.textSecondary)

                TextEditor(text: $notes)
                    .scrollContentBackground(.hidden)
                    .padding(IronlineTheme.spacingM)
                    .frame(minHeight: 160)
                    .background(IronlineTheme.surface, in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium, style: .continuous))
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
                    .fontWeight(.semibold)
                    .foregroundStyle(IronlineTheme.accent)
                }
            }
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }
}
