import SwiftUI
import SwiftData

/// Focus identifier passed up to ActiveWorkoutView so the keyboard toolbar can adjust weight or dismiss smoothly.
public enum ActiveFieldFocus: Hashable {
    case weight(UUID)
    case reps(UUID)
}

/// Interactive exercise logging card designed for fast, one-handed gym input.
public struct ExerciseLogCard: View {
    public let exercise: SessionExercise
    public let session: WorkoutSession
    public let preferences: AppPreferences
    public let allSessions: [WorkoutSession]
    public var focusedField: FocusState<ActiveFieldFocus?>.Binding
    public let onSubstitute: () -> Void
    public let onReorder: () -> Void
    public let onRequestRemove: () -> Void
    public let onSetCompleted: (_ exercise: SessionExercise, _ set: LoggedSet, _ newPRs: [PRType]) -> Void

    @Environment(\.modelContext) private var modelContext

    @State private var showingRestSheet = false
    @State private var showingNoteSheet = false
    @State private var draftNote = ""

    public init(
        exercise: SessionExercise,
        session: WorkoutSession,
        preferences: AppPreferences,
        allSessions: [WorkoutSession],
        focusedField: FocusState<ActiveFieldFocus?>.Binding,
        onSubstitute: @escaping () -> Void,
        onReorder: @escaping () -> Void,
        onRequestRemove: @escaping () -> Void,
        onSetCompleted: @escaping (_ exercise: SessionExercise, _ set: LoggedSet, _ newPRs: [PRType]) -> Void
    ) {
        self.exercise = exercise
        self.session = session
        self.preferences = preferences
        self.allSessions = allSessions
        self.focusedField = focusedField
        self.onSubstitute = onSubstitute
        self.onReorder = onReorder
        self.onRequestRemove = onRequestRemove
        self.onSetCompleted = onSetCompleted
    }

    private var sortedSets: [LoggedSet] {
        exercise.sortedSets
    }

    private var allCompleted: Bool {
        !exercise.sets.isEmpty && exercise.completedSetCount == exercise.sets.count
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: IronlineTheme.spacingM) {
            headerSection
            if !exercise.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                noteBanner
            }
            tableHeader
            setsList
            addSetButton
        }
        .padding(.horizontal, IronlineTheme.spacingM)
        .padding(.vertical, IronlineTheme.spacingL)
        .background(IronlineTheme.surface, in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusLarge))
        .overlay(
            RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusLarge)
                .stroke(allCompleted ? IronlineTheme.success.opacity(0.45) : IronlineTheme.border, lineWidth: 1)
        )
        .opacity(exercise.isSkipped ? 0.62 : 1.0)
        .sheet(isPresented: $showingRestSheet) {
            ExerciseRestDurationSheet(
                exercise: exercise,
                preferences: preferences
            )
        }
        .sheet(isPresented: $showingNoteSheet) {
            ExerciseNoteSheet(
                title: exercise.exerciseNameSnapshot,
                note: $draftNote,
                onSave: {
                    exercise.notes = draftNote.trimmingCharacters(in: .whitespacesAndNewlines)
                    WorkoutSessionService.saveContext(modelContext)
                }
            )
        }
    }

    private var headerSection: some View {
        HStack(alignment: .top, spacing: IronlineTheme.spacingS) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(exercise.exerciseNameSnapshot)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(exercise.isSkipped ? IronlineTheme.textSecondary : IronlineTheme.textPrimary)
                        .strikethrough(exercise.isSkipped)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let subFrom = exercise.substitutedFromName, !subFrom.isEmpty {
                    Text("Swapped from \(subFrom)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(IronlineTheme.info)
                }

                HStack(spacing: 6) {
                    InlineBadge(text: exercise.muscleGroup.shortName, tint: IronlineTheme.textSecondary)
                    InlineBadge(text: exercise.equipment.rawValue, tint: IronlineTheme.textTertiary)

                    if exercise.isSkipped {
                        InlineBadge(text: "SKIPPED", tint: IronlineTheme.warning)
                    } else {
                        Text("\(exercise.completedSetCount)/\(exercise.sets.count)")
                            .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(allCompleted ? IronlineTheme.success : IronlineTheme.textSecondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(
                                allCompleted ? IronlineTheme.successSoft : IronlineTheme.surfaceElevated,
                                in: Capsule()
                            )
                    }
                }
            }

            Spacer(minLength: 4)

            HStack(spacing: 4) {
                // Rest duration chip
                Button {
                    HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
                    showingRestSheet = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: exercise.restSeconds > 0 ? "timer" : "bell.slash")
                            .font(.system(size: 11, weight: .bold))
                        Text(exercise.restSeconds > 0 ? restChipLabel(exercise.restSeconds) : "Off")
                            .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                    }
                    .foregroundStyle(exercise.restSeconds > 0 ? IronlineTheme.accent : IronlineTheme.textTertiary)
                    .padding(.horizontal, 10)
                    .frame(minHeight: 36)
                    .background(
                        exercise.restSeconds > 0 ? IronlineTheme.accentSoft : IronlineTheme.surfaceElevated,
                        in: Capsule()
                    )
                }
                .buttonStyle(.plain)
                .frame(minHeight: IronlineTheme.minTouchTarget)
                .accessibilityLabel("Rest timer \(exercise.restSeconds) seconds. Tap to change.")

                // Overflow menu
                Menu {
                    Button {
                        draftNote = exercise.notes
                        showingNoteSheet = true
                    } label: {
                        Label(exercise.notes.isEmpty ? "Add Note" : "Edit Note", systemImage: "note.text")
                    }

                    Button {
                        HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
                        onSubstitute()
                    } label: {
                        Label("Substitute Exercise", systemImage: "arrow.left.arrow.right")
                    }

                    Button {
                        HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
                        exercise.isSkipped.toggle()
                        WorkoutSessionService.saveContext(modelContext)
                    } label: {
                        Label(exercise.isSkipped ? "Unskip Exercise" : "Skip Exercise", systemImage: exercise.isSkipped ? "arrow.uturn.backward" : "forward")
                    }

                    Button {
                        HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
                        onReorder()
                    } label: {
                        Label("Reorder Exercises", systemImage: "arrow.up.arrow.down")
                    }

                    Divider()

                    Button(role: .destructive) {
                        HapticsManager.shared.destructive(enabled: preferences.hapticsEnabled)
                        onRequestRemove()
                    } label: {
                        Label("Remove Exercise", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(IronlineTheme.textSecondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("More options for \(exercise.exerciseNameSnapshot)")
            }
        }
    }

    private var noteBanner: some View {
        Button {
            draftNote = exercise.notes
            showingNoteSheet = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "note.text")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(IronlineTheme.accent)
                Text(exercise.notes)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(IronlineTheme.textSecondary)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, IronlineTheme.spacingM)
            .padding(.vertical, IronlineTheme.spacingS)
            .background(IronlineTheme.surfaceInput, in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall))
        }
        .buttonStyle(.plain)
    }

    private var tableHeader: some View {
        HStack(spacing: 6) {
            Text("SET")
                .frame(width: 38, alignment: .center)
            Text("PREV")
                .frame(maxWidth: .infinity, alignment: .center)
            Text(preferences.weightUnit.symbol.uppercased())
                .frame(width: 72, alignment: .center)
            Text("TGT")
                .frame(width: 34, alignment: .center)
            Text("REPS")
                .frame(width: 58, alignment: .center)
            Image(systemName: "checkmark")
                .frame(width: 44, alignment: .center)
        }
        .font(.system(size: 10, weight: .bold))
        .tracking(0.6)
        .foregroundStyle(IronlineTheme.textTertiary)
        .padding(.horizontal, 2)
    }

    private var setsList: some View {
        VStack(spacing: 6) {
            ForEach(Array(sortedSets.enumerated()), id: \.element.id) { _, loggedSet in
                LoggedSetRow(
                    loggedSet: loggedSet,
                    exercise: exercise,
                    workingSetIndex: workingSetOrdinal(for: loggedSet),
                    preferences: preferences,
                    allSessions: allSessions,
                    canDelete: exercise.sets.count > 1,
                    focusedField: focusedField,
                    onToggleComplete: {
                        handleToggleCompletion(loggedSet)
                    },
                    onDelete: {
                        handleDeleteSet(loggedSet)
                    },
                    onDuplicate: {
                        handleDuplicateSet(loggedSet)
                    }
                )
            }
        }
    }

    private var addSetButton: some View {
        Button {
            HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
            _ = WorkoutSessionService.addSet(to: exercise, context: modelContext)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "plus")
                    .font(.system(size: 13, weight: .bold))
                Text("Add Set")
                    .font(.system(size: 14, weight: .semibold))
            }
            .foregroundStyle(IronlineTheme.textPrimary)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(IronlineTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall))
        }
        .buttonStyle(.plain)
    }

    private func workingSetOrdinal(for target: LoggedSet) -> Int {
        var count = 0
        for s in sortedSets {
            if s.setType == .working {
                count += 1
            }
            if s.id == target.id {
                return max(1, count)
            }
        }
        return target.setNumber
    }

    private func handleToggleCompletion(_ loggedSet: LoggedSet) {
        focusedField.wrappedValue = nil
        let result = WorkoutSessionService.toggleSetCompletion(
            loggedSet,
            in: session,
            history: allSessions,
            preferences: preferences,
            context: modelContext
        )

        if result.completed {
            if !result.newPRs.isEmpty {
                HapticsManager.shared.prAchieved(enabled: preferences.hapticsEnabled)
                SoundManager.shared.playPRAchieved(enabled: preferences.soundEnabled)
            } else {
                HapticsManager.shared.setCompleted(enabled: preferences.hapticsEnabled)
                SoundManager.shared.playSetCompleted(enabled: preferences.soundEnabled)
            }
            onSetCompleted(exercise, loggedSet, result.newPRs)
        } else {
            HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
        }
    }

    private func handleDeleteSet(_ loggedSet: LoggedSet) {
        HapticsManager.shared.destructive(enabled: preferences.hapticsEnabled)
        WorkoutSessionService.removeSet(loggedSet, from: exercise, context: modelContext)
    }

    private func handleDuplicateSet(_ loggedSet: LoggedSet) {
        HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
        let newSet = WorkoutSessionService.addSet(to: exercise, context: modelContext)
        newSet.weightKg = loggedSet.weightKg
        newSet.targetReps = loggedSet.targetReps
        newSet.actualReps = loggedSet.actualReps
        newSet.setType = loggedSet.setType
        WorkoutSessionService.saveContext(modelContext)
    }

    private func restChipLabel(_ seconds: Int) -> String {
        if seconds >= 60 && seconds % 60 == 0 {
            return "\(seconds / 60)m"
        }
        if seconds >= 60 {
            return UnitConverter.formatCountdown(seconds)
        }
        return "\(seconds)s"
    }
}

/// Individual set row with fast numeric inputs, set-type cycling, previous performance prefill, and 44x44 check button.
private struct LoggedSetRow: View {
    let loggedSet: LoggedSet
    let exercise: SessionExercise
    let workingSetIndex: Int
    let preferences: AppPreferences
    let allSessions: [WorkoutSession]
    let canDelete: Bool
    var focusedField: FocusState<ActiveFieldFocus?>.Binding
    let onToggleComplete: () -> Void
    let onDelete: () -> Void
    let onDuplicate: () -> Void

    @Environment(\.modelContext) private var modelContext

    @State private var weightText: String = ""
    @State private var repsText: String = ""
    @State private var isEditingWeight = false
    @State private var isEditingReps = false
    @State private var dragOffset: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ZStack(alignment: .trailing) {
                if canDelete && dragOffset < -8 {
                    Button(role: .destructive) {
                        withAnimation(.spring(duration: 0.25)) { dragOffset = 0 }
                        onDelete()
                    } label: {
                        Image(systemName: "trash.fill")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 64, height: 48)
                            .background(IronlineTheme.danger, in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall))
                    }
                    .buttonStyle(.plain)
                }

                rowContent
                    .offset(x: dragOffset)
                    .gesture(swipeToDeleteGesture)
            }

            if loggedSet.isCompleted && !loggedSet.achievedPRTypes.isEmpty {
                HStack(spacing: 4) {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(IronlineTheme.accent)
                    ForEach(loggedSet.achievedPRTypes) { pr in
                        Text(pr.rawValue)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(IronlineTheme.accent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(IronlineTheme.accentSoft, in: Capsule())
                    }
                }
                .padding(.leading, 44)
                .padding(.bottom, 2)
                .transition(.scale.combined(with: .opacity))
            }
        }
        .onAppear(perform: syncFromModel)
        .onChange(of: loggedSet.weightKg) { _, _ in
            if !isEditingWeight { syncWeightText() }
        }
        .onChange(of: loggedSet.actualReps) { _, _ in
            if !isEditingReps { syncRepsText() }
        }
        .onChange(of: preferences.weightUnitRaw) { _, _ in
            syncWeightText()
        }
        .contextMenu {
            Menu("Set Type") {
                ForEach(SetType.allCases) { type in
                    Button {
                        HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
                        loggedSet.setType = type
                        WorkoutSessionService.saveContext(modelContext)
                    } label: {
                        Label(type.rawValue, systemImage: loggedSet.setType == type ? "checkmark" : "circle")
                    }
                }
            }

            if loggedSet.previousWeightKg != nil || loggedSet.previousReps != nil {
                Button {
                    applyPreviousPerformance()
                } label: {
                    Label("Copy Previous", systemImage: "arrow.uturn.left")
                }
            }

            Button {
                onDuplicate()
            } label: {
                Label("Duplicate Set", systemImage: "plus.square.on.square")
            }

            if canDelete {
                Divider()
                Button(role: .destructive) {
                    onDelete()
                } label: {
                    Label("Delete Set", systemImage: "trash")
                }
            }
        }
    }

    private var rowContent: some View {
        let rowBg: Color = loggedSet.isCompleted
            ? IronlineTheme.success.opacity(0.11)
            : Color.clear

        return HStack(spacing: 6) {
            // SET badge (tap to cycle working -> warmup -> dropSet -> failure)
            Button {
                cycleSetType()
            } label: {
                setBadgeView
                    .frame(width: 38, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Set type \(loggedSet.setType.rawValue). Tap to cycle.")

            // PREV performance (tap to copy into current set)
            Button {
                applyPreviousPerformance()
            } label: {
                Text(previousLabel)
                    .font(.system(size: 12, weight: .medium, design: .rounded).monospacedDigit())
                    .foregroundStyle(IronlineTheme.textTertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .center)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(loggedSet.previousWeightKg == nil && loggedSet.previousReps == nil)

            // WEIGHT numeric input
            TextField("0", text: $weightText, onEditingChanged: { editing in
                isEditingWeight = editing
                if !editing {
                    commitWeight()
                    syncWeightText()
                }
            })
            #if os(iOS)
            .keyboardType(.decimalPad)
            #endif
            .multilineTextAlignment(.center)
            .font(IronlineTheme.tabularBody(.bold))
            .foregroundStyle(IronlineTheme.textPrimary)
            .frame(width: 72, height: 40)
            .background(
                loggedSet.isCompleted ? IronlineTheme.success.opacity(0.08) : IronlineTheme.surfaceInput,
                in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall)
            )
            .overlay(
                RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall)
                    .stroke(focusedField.wrappedValue == .weight(loggedSet.id) ? IronlineTheme.accent : IronlineTheme.border.opacity(0.6), lineWidth: 1)
            )
            .focused(focusedField, equals: .weight(loggedSet.id))
            .onChange(of: weightText) { _, newVal in
                if isEditingWeight {
                    commitWeight(raw: newVal)
                }
            }
            .accessibilityLabel("Weight in \(preferences.weightUnit.symbol)")

            // TARGET reps
            Text("\(loggedSet.targetReps)")
                .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(IronlineTheme.textSecondary)
                .frame(width: 34, height: 40)

            // REPS numeric input
            TextField("0", text: $repsText, onEditingChanged: { editing in
                isEditingReps = editing
                if !editing {
                    commitReps()
                    syncRepsText()
                }
            })
            #if os(iOS)
            .keyboardType(.numberPad)
            #endif
            .multilineTextAlignment(.center)
            .font(IronlineTheme.tabularBody(.bold))
            .foregroundStyle(IronlineTheme.textPrimary)
            .frame(width: 58, height: 40)
            .background(
                loggedSet.isCompleted ? IronlineTheme.success.opacity(0.08) : IronlineTheme.surfaceInput,
                in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall)
            )
            .overlay(
                RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall)
                    .stroke(focusedField.wrappedValue == .reps(loggedSet.id) ? IronlineTheme.accent : IronlineTheme.border.opacity(0.6), lineWidth: 1)
            )
            .focused(focusedField, equals: .reps(loggedSet.id))
            .onChange(of: repsText) { _, newVal in
                if isEditingReps {
                    commitReps(raw: newVal)
                }
            }
            .accessibilityLabel("Reps completed")

            // Completion checkmark (44x44 ergonomic target)
            Button {
                commitWeight()
                commitReps()
                onToggleComplete()
            } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall)
                        .fill(loggedSet.isCompleted ? IronlineTheme.accentFill : IronlineTheme.surfaceElevated)
                        .frame(width: 40, height: 40)
                        .overlay(
                            RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall)
                                .stroke(loggedSet.isCompleted ? Color.clear : IronlineTheme.borderStrong, lineWidth: 1)
                        )

                    Image(systemName: "checkmark")
                        .font(.system(size: 16, weight: .black))
                        .foregroundStyle(loggedSet.isCompleted ? IronlineTheme.accentInk : IronlineTheme.textTertiary)
                        .scaleEffect(loggedSet.isCompleted ? 1.0 : 0.85)
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .animation(.spring(response: 0.25, dampingFraction: 0.65), value: loggedSet.isCompleted)
            .accessibilityLabel(loggedSet.isCompleted ? "Mark set incomplete" : "Complete set")
        }
        .padding(.horizontal, 2)
        .padding(.vertical, 2)
        .background(rowBg, in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall))
        .animation(.easeInOut(duration: 0.18), value: loggedSet.isCompleted)
    }

    private var setBadgeView: some View {
        let label: String
        let textColor: Color
        let bgColor: Color

        switch loggedSet.setType {
        case .working:
            label = "\(workingSetIndex)"
            textColor = loggedSet.isCompleted ? IronlineTheme.success : IronlineTheme.textPrimary
            bgColor = loggedSet.isCompleted ? IronlineTheme.successSoft : IronlineTheme.surfaceElevated
        case .warmup:
            label = "W"
            textColor = IronlineTheme.warning
            bgColor = IronlineTheme.warningSoft
        case .dropSet:
            label = "D"
            textColor = IronlineTheme.info
            bgColor = IronlineTheme.infoSoft
        case .failure:
            label = "F"
            textColor = IronlineTheme.danger
            bgColor = IronlineTheme.dangerSoft
        }

        return Text(label)
            .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
            .foregroundStyle(textColor)
            .frame(width: 30, height: 30)
            .background(bgColor, in: RoundedRectangle(cornerRadius: 8))
    }

    private var previousLabel: String {
        guard let prevKg = loggedSet.previousWeightKg, let prevReps = loggedSet.previousReps else {
            return "—"
        }
        if prevKg <= 0 {
            return "BW × \(prevReps)"
        }
        let formatted = UnitConverter.formatWeight(prevKg, unit: preferences.weightUnit, includeUnit: false)
        return "\(formatted) × \(prevReps)"
    }

    private var swipeToDeleteGesture: some Gesture {
        DragGesture(minimumDistance: 24)
            .onChanged { value in
                guard canDelete else { return }
                // Only engage for clearly horizontal left swipes so vertical scrolling remains effortless
                guard abs(value.translation.width) > abs(value.translation.height) * 1.4 else { return }
                if value.translation.width < 0 {
                    dragOffset = max(-76, value.translation.width)
                }
            }
            .onEnded { value in
                guard canDelete else { return }
                withAnimation(.spring(duration: 0.25)) {
                    if value.translation.width < -52 {
                        dragOffset = -72
                    } else {
                        dragOffset = 0
                    }
                }
            }
    }

    private func cycleSetType() {
        HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
        let order: [SetType] = [.working, .warmup, .dropSet, .failure]
        if let idx = order.firstIndex(of: loggedSet.setType) {
            loggedSet.setType = order[(idx + 1) % order.count]
        } else {
            loggedSet.setType = .working
        }
        WorkoutSessionService.saveContext(modelContext)
    }

    private func applyPreviousPerformance() {
        guard let prevKg = loggedSet.previousWeightKg, let prevReps = loggedSet.previousReps else { return }
        HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
        loggedSet.weightKg = prevKg
        loggedSet.actualReps = prevReps
        syncFromModel()
        WorkoutSessionService.saveContext(modelContext)
    }

    private func syncFromModel() {
        syncWeightText()
        syncRepsText()
    }

    private func syncWeightText() {
        let display = UnitConverter.displayWeight(loggedSet.weightKg, in: preferences.weightUnit)
        if display <= 0 {
            weightText = ""
        } else {
            weightText = formatCompactNumber(display)
        }
    }

    private func syncRepsText() {
        repsText = loggedSet.actualReps > 0 ? "\(loggedSet.actualReps)" : ""
    }

    private func commitWeight(raw: String? = nil) {
        let cleaned = (raw ?? weightText)
            .replacingOccurrences(of: ",", with: ".")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.isEmpty {
            loggedSet.weightKg = 0
        } else if let value = Double(cleaned), value.isFinite, value >= 0 {
            loggedSet.weightKg = UnitConverter.storageKg(value, from: preferences.weightUnit)
        }
        WorkoutSessionService.saveContext(modelContext)
    }

    private func commitReps(raw: String? = nil) {
        let cleaned = (raw ?? repsText).trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.isEmpty {
            loggedSet.actualReps = 0
        } else if let value = Int(cleaned), value >= 0 {
            loggedSet.actualReps = min(999, value)
        }
        WorkoutSessionService.saveContext(modelContext)
    }

    private func formatCompactNumber(_ value: Double) -> String {
        let rounded = (value * 100).rounded() / 100
        if rounded.truncatingRemainder(dividingBy: 1) == 0 {
            return String(Int(rounded))
        }
        let s = String(format: "%.2f", rounded)
        return s.replacingOccurrences(of: #"\.?0+$"#, with: "", options: .regularExpression)
    }
}

/// Sheet to customize an exercise's auto-rest duration during an active workout.
private struct ExerciseRestDurationSheet: View {
    let exercise: SessionExercise
    let preferences: AppPreferences

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    private let presets = [0, 30, 45, 60, 90, 120, 150, 180, 240, 300]

    var body: some View {
        NavigationStack {
            VStack(spacing: IronlineTheme.spacingXL) {
                VStack(spacing: 6) {
                    Text(exercise.exerciseNameSnapshot)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(IronlineTheme.textSecondary)
                    Text(exercise.restSeconds == 0 ? "Off" : UnitConverter.formatCountdown(exercise.restSeconds))
                        .font(IronlineTheme.heroNumber(52))
                        .foregroundStyle(IronlineTheme.accent)
                }
                .padding(.top, IronlineTheme.spacingM)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: IronlineTheme.spacingS) {
                    ForEach(presets, id: \.self) { seconds in
                        let isSelected = exercise.restSeconds == seconds
                        Button {
                            HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
                            exercise.restSeconds = seconds
                            WorkoutSessionService.saveContext(modelContext)
                            dismiss()
                        } label: {
                            Text(seconds == 0 ? "Off" : (seconds >= 60 && seconds % 60 == 0 ? "\(seconds / 60)m" : "\(seconds)s"))
                                .font(.system(size: 15, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(isSelected ? IronlineTheme.accentInk : IronlineTheme.textPrimary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 48)
                                .background(
                                    isSelected ? IronlineTheme.accentFill : IronlineTheme.surfaceElevated,
                                    in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }

                Stepper(
                    value: Binding(
                        get: { exercise.restSeconds },
                        set: { newVal in
                            exercise.restSeconds = max(0, min(600, newVal))
                            WorkoutSessionService.saveContext(modelContext)
                        }
                    ),
                    in: 0...600,
                    step: 15
                ) {
                    Text("Fine tune (±15s)")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(IronlineTheme.textPrimary)
                }
                .padding(IronlineTheme.spacingM)
                .background(IronlineTheme.surface, in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium))

                Spacer()
            }
            .padding(IronlineTheme.spacingL)
            .background(IronlineTheme.background.ignoresSafeArea())
            .navigationTitle("Exercise Rest Timer")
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
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }
}

/// Simple focused note editor sheet for an exercise.
private struct ExerciseNoteSheet: View {
    let title: String
    @Binding var note: String
    let onSave: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: IronlineTheme.spacingM) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(IronlineTheme.textSecondary)

                TextEditor(text: $note)
                    .scrollContentBackground(.hidden)
                    .padding(IronlineTheme.spacingM)
                    .frame(minHeight: 140)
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
            .navigationTitle("Exercise Note")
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
