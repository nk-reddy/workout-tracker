import SwiftUI
import SwiftData

/// Focus identifier passed up to ActiveWorkoutView so the keyboard toolbar can adjust values, advance, or dismiss smoothly.
public enum ActiveFieldFocus: Hashable {
    case weight(UUID)
    case reps(UUID)
}

/// Calm, full-width, hairline-separated exercise logging section sitting directly on IronlineTheme.background.
public struct ExerciseLogCard: View {
    public let exercise: SessionExercise
    public let session: WorkoutSession
    public let preferences: AppPreferences
    public let allSessions: [WorkoutSession]
    public var focusedField: FocusState<ActiveFieldFocus?>.Binding
    public let highlightedSetID: UUID?
    public let onSubstitute: () -> Void
    public let onReorder: () -> Void
    public let onRequestRemove: () -> Void
    public let onSetCompleted: (_ exercise: SessionExercise, _ set: LoggedSet, _ newPRs: [PRType]) -> Void
    public let onSetUnchecked: ((_ exercise: SessionExercise, _ set: LoggedSet) -> Void)?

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
        highlightedSetID: UUID? = nil,
        onSubstitute: @escaping () -> Void,
        onReorder: @escaping () -> Void,
        onRequestRemove: @escaping () -> Void,
        onSetCompleted: @escaping (_ exercise: SessionExercise, _ set: LoggedSet, _ newPRs: [PRType]) -> Void,
        onSetUnchecked: ((_ exercise: SessionExercise, _ set: LoggedSet) -> Void)? = nil
    ) {
        self.exercise = exercise
        self.session = session
        self.preferences = preferences
        self.allSessions = allSessions
        self.focusedField = focusedField
        self.highlightedSetID = highlightedSetID
        self.onSubstitute = onSubstitute
        self.onReorder = onReorder
        self.onRequestRemove = onRequestRemove
        self.onSetCompleted = onSetCompleted
        self.onSetUnchecked = onSetUnchecked
    }

    private var sortedSets: [LoggedSet] {
        exercise.sortedSets
    }

    private var trimmedNote: String {
        exercise.notes.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var customRestSubtitle: String? {
        guard exercise.restSeconds != preferences.defaultRestSeconds else { return nil }
        return exercise.restSeconds == 0
            ? "Auto-rest off"
            : "\(UnitConverter.formatCountdown(exercise.restSeconds)) rest"
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: IronlineTheme.spacingS) {
            headerSection
                .padding(.horizontal, IronlineTheme.spacingL)

            tableHeader
                .padding(.horizontal, IronlineTheme.spacingL)
                .padding(.top, 2)

            VStack(spacing: 2) {
                ForEach(sortedSets, id: \.id) { loggedSet in
                    LoggedSetRow(
                        loggedSet: loggedSet,
                        equipment: exercise.equipment,
                        workingSetIndex: workingSetOrdinal(for: loggedSet),
                        preferences: preferences,
                        canDelete: exercise.sets.count > 1,
                        canApplyWeightToRemaining: sortedSets.contains(where: { $0.setNumber > loggedSet.setNumber && !$0.isCompleted }),
                        isNextUp: loggedSet.id == highlightedSetID,
                        focusedField: focusedField,
                        onToggleComplete: {
                            handleToggleCompletion(loggedSet)
                        },
                        onDelete: {
                            handleDeleteSet(loggedSet)
                        },
                        onDuplicate: {
                            handleDuplicateSet(loggedSet)
                        },
                        onApplyWeightToRemaining: {
                            handleApplyWeightToRemaining(from: loggedSet)
                        }
                    )
                }
            }
            .padding(.horizontal, IronlineTheme.spacingS)

            addSetButton
                .padding(.horizontal, IronlineTheme.spacingL)
        }
        .padding(.vertical, IronlineTheme.spacingL)
        .opacity(exercise.isSkipped ? 0.52 : 1.0)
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

    // MARK: - Quiet Header

    private var headerSection: some View {
        HStack(alignment: .center, spacing: IronlineTheme.spacingS) {
            VStack(alignment: .leading, spacing: 3) {
                Text(exercise.exerciseNameSnapshot)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(exercise.isSkipped ? IronlineTheme.textSecondary : IronlineTheme.textPrimary)
                    .strikethrough(exercise.isSkipped)
                    .fixedSize(horizontal: false, vertical: true)

                if !trimmedNote.isEmpty {
                    Button {
                        draftNote = exercise.notes
                        showingNoteSheet = true
                    } label: {
                        Text(trimmedNote)
                            .font(.caption)
                            .italic()
                            .foregroundStyle(IronlineTheme.textSecondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    .buttonStyle(.plain)
                }

                if let subFrom = exercise.substitutedFromName, !subFrom.isEmpty {
                    Text("Swapped from \(subFrom)")
                        .font(.caption)
                        .foregroundStyle(IronlineTheme.textTertiary)
                        .lineLimit(1)
                }

                if exercise.isSkipped {
                    Text("Skipped")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(IronlineTheme.warning)
                } else if let customRest = customRestSubtitle {
                    Text(customRest)
                        .font(.caption2)
                        .foregroundStyle(IronlineTheme.textTertiary)
                }
            }

            Spacer(minLength: 8)

            Menu {
                Button {
                    draftNote = exercise.notes
                    showingNoteSheet = true
                } label: {
                    Label(trimmedNote.isEmpty ? "Add Note" : "Edit Note", systemImage: "note.text")
                }

                Button {
                    HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
                    showingRestSheet = true
                } label: {
                    Label(
                        exercise.restSeconds == 0
                            ? "Rest Duration (Off)"
                            : "Rest Duration (\(UnitConverter.formatCountdown(exercise.restSeconds)))",
                        systemImage: "timer"
                    )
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
                    Label(
                        exercise.isSkipped ? "Unskip Exercise" : "Skip Exercise",
                        systemImage: exercise.isSkipped ? "arrow.uturn.backward" : "forward"
                    )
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
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(IronlineTheme.textTertiary)
                    .frame(width: 44, height: 44, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Options for \(exercise.exerciseNameSnapshot)")
        }
    }

    // MARK: - 5-Column Header (Set | Prev | lb/kg | Reps | ✓)

    private var tableHeader: some View {
        HStack(spacing: 8) {
            Text("Set")
                .frame(width: 36, alignment: .center)
            Text("Prev")
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(preferences.weightUnit.symbol)
                .frame(width: 74, alignment: .center)
            Text("Reps")
                .frame(width: 62, alignment: .center)
            Image(systemName: "checkmark")
                .frame(width: 44, alignment: .center)
                .accessibilityHidden(true)
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(IronlineTheme.textTertiary)
    }

    private var addSetButton: some View {
        Button {
            HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
            _ = WorkoutSessionService.addSet(to: exercise, context: modelContext)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(IronlineTheme.accent)
                Text("Add set")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(IronlineTheme.textSecondary)
            }
            .frame(minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add set to \(exercise.exerciseNameSnapshot)")
    }

    // MARK: - Actions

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
            } else {
                HapticsManager.shared.setCompleted(enabled: preferences.hapticsEnabled)
            }
            onSetCompleted(exercise, loggedSet, result.newPRs)
        } else {
            HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
            onSetUnchecked?(exercise, loggedSet)
        }
    }

    private func handleApplyWeightToRemaining(from sourceSet: LoggedSet) {
        guard !sourceSet.isDeleted && sourceSet.modelContext != nil else { return }
        HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
        for set in sortedSets where set.setNumber > sourceSet.setNumber && !set.isCompleted && !set.isDeleted {
            set.weightKg = sourceSet.weightKg
        }
        WorkoutSessionService.saveContext(modelContext)
    }

    private func handleDeleteSet(_ loggedSet: LoggedSet) {
        if case let .weight(id) = focusedField.wrappedValue, id == loggedSet.id {
            focusedField.wrappedValue = nil
        } else if case let .reps(id) = focusedField.wrappedValue, id == loggedSet.id {
            focusedField.wrappedValue = nil
        }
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
}

// MARK: - Set Row

private struct LoggedSetRow: View {
    let loggedSet: LoggedSet
    let equipment: Equipment
    let workingSetIndex: Int
    let preferences: AppPreferences
    let canDelete: Bool
    let canApplyWeightToRemaining: Bool
    let isNextUp: Bool
    var focusedField: FocusState<ActiveFieldFocus?>.Binding
    let onToggleComplete: () -> Void
    let onDelete: () -> Void
    let onDuplicate: () -> Void
    let onApplyWeightToRemaining: () -> Void

    @Environment(\.modelContext) private var modelContext

    @State private var weightText: String = ""
    @State private var repsText: String = ""
    @State private var lastSyncedWeightText: String = ""
    @State private var lastSyncedRepsText: String = ""
    @State private var isEditingWeight = false
    @State private var isEditingReps = false
    @State private var didEditWeight = false
    @State private var didEditReps = false
    @State private var dragOffset: CGFloat = 0

    private var hasPrevious: Bool {
        loggedSet.previousWeightKg != nil && loggedSet.previousReps != nil
    }

    private var isWeightFocused: Bool {
        focusedField.wrappedValue == .weight(loggedSet.id)
    }

    private var isRepsFocused: Bool {
        focusedField.wrappedValue == .reps(loggedSet.id)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ZStack(alignment: .trailing) {
                if canDelete && dragOffset < -8 {
                    Button(role: .destructive) {
                        withAnimation(.spring(duration: 0.25)) { dragOffset = 0 }
                        onDelete()
                    } label: {
                        Image(systemName: "trash.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 60, height: 42)
                            .background(IronlineTheme.danger, in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall, style: .continuous))
                    }
                    .accessibilityLabel("Delete set")
                    .buttonStyle(.plain)
                    .padding(.trailing, IronlineTheme.spacingS)
                }

                rowContent
                    .offset(x: dragOffset)
                    .gesture(swipeToDeleteGesture)
            }

            if loggedSet.isCompleted && !loggedSet.achievedPRTypes.isEmpty {
                HStack(spacing: 4) {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(IronlineTheme.accent)
                    Text(loggedSet.achievedPRTypes.map(\.rawValue).joined(separator: " · "))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(IronlineTheme.accent)
                }
                .padding(.leading, 52)
                .padding(.bottom, 4)
                .transition(.opacity)
            }
        }
        .onAppear(perform: syncFromModel)
        .onDisappear {
            flushPendingEdits(save: true)
        }
        .onChange(of: focusedField.wrappedValue) { oldFocus, newFocus in
            let wasWeight = oldFocus == .weight(loggedSet.id)
            let isNowWeight = newFocus == .weight(loggedSet.id)
            let wasReps = oldFocus == .reps(loggedSet.id)
            let isNowReps = newFocus == .reps(loggedSet.id)
            if isNowWeight && !wasWeight {
                didEditWeight = false
            }
            if isNowReps && !wasReps {
                didEditReps = false
            }
            isEditingWeight = isNowWeight
            isEditingReps = isNowReps
            if wasWeight && !isNowWeight {
                if didEditWeight {
                    commitWeight(save: true)
                }
                didEditWeight = false
                syncWeightText()
            }
            if wasReps && !isNowReps {
                if didEditReps {
                    commitReps(save: true)
                }
                didEditReps = false
                syncRepsText()
            }
        }
        .onChange(of: loggedSet.weightKg) { _, newKg in
            guard !loggedSet.isDeleted else { return }
            let currentDisplay = UnitConverter.displayWeight(newKg, in: preferences.weightUnit)
            let cleaned = weightText.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespacesAndNewlines)
            let typedDisplay = cleaned.isEmpty ? 0 : (Double(cleaned) ?? -1)
            if !isEditingWeight || abs(currentDisplay - typedDisplay) > 0.01 {
                syncWeightText()
            }
        }
        .onChange(of: loggedSet.actualReps) { _, newReps in
            guard !loggedSet.isDeleted else { return }
            let cleaned = repsText.trimmingCharacters(in: .whitespacesAndNewlines)
            let typedReps = cleaned.isEmpty ? 0 : (Int(cleaned) ?? -1)
            if !isEditingReps || newReps != typedReps {
                syncRepsText()
            }
        }
        .onChange(of: preferences.weightUnitRaw) { _, _ in
            guard !loggedSet.isDeleted else { return }
            syncWeightText()
        }
        .contextMenu {
            Menu("Set Type") {
                ForEach(SetType.allCases) { type in
                    Button {
                        guard !loggedSet.isDeleted && loggedSet.modelContext != nil else { return }
                        HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
                        loggedSet.setType = type
                        WorkoutSessionService.saveContext(modelContext)
                    } label: {
                        Label(type.rawValue, systemImage: loggedSet.setType == type ? "checkmark" : "circle")
                    }
                }
            }

            if canApplyWeightToRemaining {
                Button {
                    flushPendingEdits(save: false)
                    onApplyWeightToRemaining()
                } label: {
                    Label("Apply weight to remaining", systemImage: "arrow.down.to.line")
                }
            }

            if hasPrevious {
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
                    Label("Remove Set", systemImage: "trash")
                }
            }
        }
    }

    private var rowContent: some View {
        let isHighlighted = isNextUp && !loggedSet.isCompleted
        let weightPlaceholder = equipment == .bodyweight ? "BW" : "0"

        return HStack(spacing: 8) {
            // Set badge (native menu for direct 1-tap set type selection)
            Menu {
                ForEach(SetType.allCases) { type in
                    Button {
                        guard !loggedSet.isDeleted && loggedSet.modelContext != nil else { return }
                        HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
                        loggedSet.setType = type
                        WorkoutSessionService.saveContext(modelContext)
                    } label: {
                        if loggedSet.setType == type {
                            Label(type.rawValue, systemImage: "checkmark")
                        } else {
                            Text(type.rawValue)
                        }
                    }
                }
            } label: {
                setBadgeView
                    .frame(width: 36, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Set type \(loggedSet.setType.rawValue). Tap to change.")

            // Prev performance (tap to copy previous weight & reps into current row)
            Button {
                applyPreviousPerformance()
            } label: {
                Text(previousLabel)
                    .font(.system(size: 13, weight: .medium, design: .rounded).monospacedDigit())
                    .foregroundStyle(hasPrevious ? IronlineTheme.textSecondary : IronlineTheme.textTertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!hasPrevious)
            .accessibilityLabel(hasPrevious ? "Previous \(previousLabel). Tap to copy." : previousLabel)

            // Weight inline input (74pt, borderless tinted, Copper ring only on focus)
            TextField(
                "",
                text: $weightText,
                prompt: Text(weightPlaceholder)
                    .font(.system(.callout, design: .rounded).weight(.regular))
                    .italic()
                    .foregroundStyle(IronlineTheme.textTertiary)
            )
            #if os(iOS)
            .keyboardType(.decimalPad)
            #endif
            .multilineTextAlignment(.center)
            .font(IronlineTheme.tabularBody(.bold))
            .foregroundStyle(loggedSet.isCompleted ? IronlineTheme.textSecondary : IronlineTheme.textPrimary)
            .frame(width: 74, height: 38)
            .background(
                IronlineTheme.surfaceInput,
                in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall, style: .continuous)
            )
            .overlay {
                if isWeightFocused {
                    RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall, style: .continuous)
                        .strokeBorder(IronlineTheme.accent, lineWidth: 1.5)
                }
            }
            .focused(focusedField, equals: .weight(loggedSet.id))
            .onChange(of: weightText) { _, newVal in
                guard isEditingWeight, newVal != lastSyncedWeightText else { return }
                didEditWeight = true
                let cleaned = newVal
                    .replacingOccurrences(of: ",", with: ".")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !cleaned.isEmpty {
                    commitWeight(raw: newVal, save: false)
                }
            }
            .accessibilityLabel("Weight in \(preferences.weightUnit.symbol)")
            .accessibilityIdentifier("set.weight.\(workingSetIndex)")

            // Reps inline input (62pt, borderless tinted, Copper ring only on focus)
            TextField(
                "",
                text: $repsText,
                prompt: Text("0")
                    .font(.system(.callout, design: .rounded).weight(.regular))
                    .italic()
                    .foregroundStyle(IronlineTheme.textTertiary)
            )
            #if os(iOS)
            .keyboardType(.numberPad)
            #endif
            .multilineTextAlignment(.center)
            .font(IronlineTheme.tabularBody(.bold))
            .foregroundStyle(loggedSet.isCompleted ? IronlineTheme.textSecondary : IronlineTheme.textPrimary)
            .frame(width: 62, height: 38)
            .background(
                IronlineTheme.surfaceInput,
                in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall, style: .continuous)
            )
            .overlay {
                if isRepsFocused {
                    RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall, style: .continuous)
                        .strokeBorder(IronlineTheme.accent, lineWidth: 1.5)
                }
            }
            .focused(focusedField, equals: .reps(loggedSet.id))
            .onChange(of: repsText) { _, newVal in
                guard isEditingReps, newVal != lastSyncedRepsText else { return }
                didEditReps = true
                let cleaned = newVal.trimmingCharacters(in: .whitespacesAndNewlines)
                if !cleaned.isEmpty {
                    commitReps(raw: newVal, save: false)
                }
            }
            .accessibilityLabel("Reps completed")
            .accessibilityIdentifier("set.reps.\(workingSetIndex)")

            // Completion check (44x44 ergonomic target; Copper fill when completed, clear circle when incomplete)
            Button {
                flushPendingEdits(save: false)
                onToggleComplete()
            } label: {
                ZStack {
                    if loggedSet.isCompleted {
                        Circle()
                            .fill(IronlineTheme.accentFill)
                            .frame(width: 28, height: 28)

                        Image(systemName: "checkmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(IronlineTheme.accentInk)
                    } else {
                        Circle()
                            .strokeBorder(IronlineTheme.borderStrong, lineWidth: 1.5)
                            .frame(width: 28, height: 28)
                    }
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .animation(.spring(response: 0.22, dampingFraction: 0.7), value: loggedSet.isCompleted)
            .accessibilityLabel(loggedSet.isCompleted ? "Mark set incomplete" : "Complete set")
            .accessibilityIdentifier("set.complete.\(loggedSet.sessionExercise?.sortOrder ?? 0).\(loggedSet.setNumber)")
        }
        .padding(.horizontal, IronlineTheme.spacingS)
        .overlay(alignment: .leading) {
            if isHighlighted {
                Capsule(style: .continuous)
                    .fill(IronlineTheme.accentFill)
                    .frame(width: 2.5, height: 26)
                    .padding(.leading, 1)
            }
        }
        .animation(.easeOut(duration: 0.18), value: isNextUp)
        .animation(.easeOut(duration: 0.18), value: loggedSet.isCompleted)
    }

    private var setBadgeView: some View {
        let label: String
        let textColor: Color
        let bgColor: Color

        switch loggedSet.setType {
        case .working:
            label = "\(workingSetIndex)"
            textColor = loggedSet.isCompleted ? IronlineTheme.textSecondary : (isNextUp ? IronlineTheme.accent : IronlineTheme.textSecondary)
            bgColor = .clear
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
            .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
            .foregroundStyle(textColor)
            .frame(width: 26, height: 26)
            .background(bgColor, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
    }

    private var previousLabel: String {
        guard let prevKg = loggedSet.previousWeightKg, let prevReps = loggedSet.previousReps else {
            return "—"
        }
        if prevKg <= 0 {
            return equipment == .bodyweight ? "BW × \(prevReps)" : "0 × \(prevReps)"
        }
        let formatted = UnitConverter.formatWeight(prevKg, unit: preferences.weightUnit, includeUnit: false)
        return "\(formatted) × \(prevReps)"
    }

    private var swipeToDeleteGesture: some Gesture {
        DragGesture(minimumDistance: 24)
            .onChanged { value in
                guard canDelete else { return }
                guard abs(value.translation.width) > abs(value.translation.height) * 1.4 else { return }
                if value.translation.width < 0 {
                    dragOffset = max(-74, value.translation.width)
                }
            }
            .onEnded { value in
                guard canDelete else { return }
                withAnimation(.spring(duration: 0.25)) {
                    dragOffset = value.translation.width < -48 ? -68 : 0
                }
            }
    }

    private func applyPreviousPerformance() {
        guard !loggedSet.isDeleted && loggedSet.modelContext != nil else { return }
        guard let prevKg = loggedSet.previousWeightKg, let prevReps = loggedSet.previousReps else { return }
        HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
        loggedSet.weightKg = prevKg
        loggedSet.actualReps = prevReps
        didEditWeight = false
        didEditReps = false
        syncFromModel()
        WorkoutSessionService.saveContext(modelContext)
    }

    private func syncFromModel() {
        guard !loggedSet.isDeleted && loggedSet.modelContext != nil else { return }
        syncWeightText()
        syncRepsText()
    }

    private func syncWeightText() {
        guard !loggedSet.isDeleted && loggedSet.modelContext != nil else { return }
        let display = UnitConverter.displayWeight(loggedSet.weightKg, in: preferences.weightUnit)
        let formatted = display <= 0 ? "" : formatCompactNumber(display)
        lastSyncedWeightText = formatted
        weightText = formatted
    }

    private func syncRepsText() {
        guard !loggedSet.isDeleted && loggedSet.modelContext != nil else { return }
        let formatted = loggedSet.actualReps > 0 ? "\(loggedSet.actualReps)" : ""
        lastSyncedRepsText = formatted
        repsText = formatted
    }

    private func flushPendingEdits(save: Bool) {
        guard !loggedSet.isDeleted && loggedSet.modelContext != nil else { return }
        var didMutate = false
        if didEditWeight {
            commitWeight(save: false)
            didEditWeight = false
            didMutate = true
        }
        if didEditReps {
            commitReps(save: false)
            didEditReps = false
            didMutate = true
        }
        if save && didMutate {
            WorkoutSessionService.saveContext(modelContext)
        }
    }

    private func commitWeight(raw: String? = nil, save: Bool) {
        guard !loggedSet.isDeleted && loggedSet.modelContext != nil else { return }
        let cleaned = (raw ?? weightText)
            .replacingOccurrences(of: ",", with: ".")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.isEmpty {
            if loggedSet.weightKg != 0 {
                loggedSet.weightKg = 0
            }
        } else if let value = Double(cleaned), value.isFinite, value >= 0 {
            let clampedDisplay = min(5000, value)
            let kg = UnitConverter.storageKg(clampedDisplay, from: preferences.weightUnit)
            if abs(loggedSet.weightKg - kg) > 0.0001 {
                loggedSet.weightKg = kg
            }
        }
        if save {
            WorkoutSessionService.saveContext(modelContext)
        }
    }

    private func commitReps(raw: String? = nil, save: Bool) {
        guard !loggedSet.isDeleted && loggedSet.modelContext != nil else { return }
        let cleaned = (raw ?? repsText).trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.isEmpty {
            if loggedSet.actualReps != 0 {
                loggedSet.actualReps = 0
            }
        } else if let value = Int(cleaned), value >= 0 {
            let clamped = min(999, value)
            if loggedSet.actualReps != clamped {
                loggedSet.actualReps = clamped
            }
        }
        if save {
            WorkoutSessionService.saveContext(modelContext)
        }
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

// MARK: - Exercise Rest Duration Sheet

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
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(IronlineTheme.textSecondary)
                    Text(exercise.restSeconds == 0 ? "Off" : UnitConverter.formatCountdown(exercise.restSeconds))
                        .font(IronlineTheme.heroNumber(52))
                        .foregroundStyle(IronlineTheme.accent)
                }
                .padding(.top, IronlineTheme.spacingM)

                LazyVGrid(
                    columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())],
                    spacing: IronlineTheme.spacingS
                ) {
                    ForEach(presets, id: \.self) { seconds in
                        let isSelected = exercise.restSeconds == seconds
                        Button {
                            HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
                            exercise.restSeconds = seconds
                            WorkoutSessionService.saveContext(modelContext)
                            dismiss()
                        } label: {
                            Text(seconds == 0 ? "Off" : (seconds >= 60 && seconds % 60 == 0 ? "\(seconds / 60)m" : "\(seconds)s"))
                                .font(.system(size: 15, weight: .semibold, design: .rounded).monospacedDigit())
                                .foregroundStyle(isSelected ? IronlineTheme.accentInk : IronlineTheme.textPrimary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 46)
                                .background(
                                    isSelected ? IronlineTheme.accentFill : IronlineTheme.surfaceElevated,
                                    in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall, style: .continuous)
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
                        .font(.body.weight(.medium))
                        .foregroundStyle(IronlineTheme.textPrimary)
                }
                .padding(IronlineTheme.spacingM)
                .background(IronlineTheme.surface, in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium, style: .continuous))

                Spacer()
            }
            .padding(IronlineTheme.spacingL)
            .background(IronlineTheme.background.ignoresSafeArea())
            .navigationTitle("Rest Duration")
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

// MARK: - Exercise Note Sheet

private struct ExerciseNoteSheet: View {
    let title: String
    @Binding var note: String
    let onSave: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: IronlineTheme.spacingM) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(IronlineTheme.textSecondary)

                TextEditor(text: $note)
                    .scrollContentBackground(.hidden)
                    .padding(IronlineTheme.spacingM)
                    .frame(minHeight: 140)
                    .background(IronlineTheme.surface, in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium, style: .continuous))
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
                    .fontWeight(.semibold)
                    .foregroundStyle(IronlineTheme.accent)
                }
            }
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }
}
