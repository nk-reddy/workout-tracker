import SwiftData
import SwiftUI

public struct RoutineDayEditorView: View {
    @Bindable public var day: WorkoutDay
    public var onStartWorkout: ((WorkoutDay) -> Void)?

    @Environment(\.modelContext) private var modelContext
    @Query private var preferencesList: [AppPreferences]

    @State private var showingExercisePicker = false
    @State private var editingExercise: RoutineExercise?
    @State private var exercisePendingDelete: RoutineExercise?
    @State private var isReordering = false
    @State private var targetDurationEnabled = false
    @State private var targetDurationMinutes = 60

    private let durationPresets = [30, 45, 60, 75, 90]

    public init(
        day: WorkoutDay,
        onStartWorkout: ((WorkoutDay) -> Void)? = nil
    ) {
        self.day = day
        self.onStartWorkout = onStartWorkout
    }

    private var preferences: AppPreferences? {
        preferencesList.first
    }

    private var unit: WeightUnit {
        preferences?.weightUnit ?? .lb
    }

    private var hapticsEnabled: Bool {
        preferences?.hapticsEnabled ?? true
    }

    private var sortedExercises: [RoutineExercise] {
        day.sortedExercises
    }

    private var totalTargetSets: Int {
        sortedExercises.reduce(0) { $0 + $1.targetSets }
    }

    private var estimatedDurationSeconds: Int {
        sortedExercises.reduce(0) { total, item in
            let workSeconds = item.targetSets * 40
            let restTotal = item.targetSets * item.restSeconds
            return total + workSeconds + restTotal
        }
    }

    public var body: some View {
        ZStack {
            IronlineTheme.background.ignoresSafeArea()

            List {
                if let onStartWorkout {
                    Section {
                        PrimaryActionButton(
                            title: "Start \(day.name.isEmpty ? "Workout" : day.name)",
                            icon: "play.fill"
                        ) {
                            HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                            onStartWorkout(day)
                        }
                        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    }
                }

                // MARK: Day Details
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Day Name")
                            .font(IronlineTheme.captionLabel)
                            .foregroundStyle(IronlineTheme.textSecondary)
                        TextField("e.g., Push A", text: $day.name)
                            .font(IronlineTheme.cardTitle)
                            .foregroundStyle(IronlineTheme.textPrimary)
                            .onChange(of: day.name) { _, _ in
                                touchAndSave()
                            }
                    }
                    .padding(.vertical, 4)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Notes")
                            .font(IronlineTheme.captionLabel)
                            .foregroundStyle(IronlineTheme.textSecondary)
                        TextField("Optional focus cues or warm-up notes", text: $day.notes, axis: .vertical)
                            .lineLimit(2...4)
                            .foregroundStyle(IronlineTheme.textPrimary)
                            .onChange(of: day.notes) { _, _ in
                                touchAndSave()
                            }
                    }
                    .padding(.vertical, 4)

                    VStack(alignment: .leading, spacing: 10) {
                        Toggle(isOn: $targetDurationEnabled) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Target Duration")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(IronlineTheme.textPrimary)
                                Text("Informational pacing goal")
                                    .font(.caption)
                                    .foregroundStyle(IronlineTheme.textTertiary)
                            }
                        }
                        .tint(IronlineTheme.accent)
                        .onChange(of: targetDurationEnabled) { _, enabled in
                            HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                            if enabled {
                                let initial = day.targetDurationMinutes ?? targetDurationMinutes
                                targetDurationMinutes = max(15, min(180, initial))
                                day.targetDurationMinutes = targetDurationMinutes
                            } else {
                                day.targetDurationMinutes = nil
                            }
                            touchAndSave()
                        }

                        if targetDurationEnabled {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(durationPresets, id: \.self) { minutes in
                                        let isSelected = targetDurationMinutes == minutes
                                        Button {
                                            HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                                            targetDurationMinutes = minutes
                                            day.targetDurationMinutes = minutes
                                            touchAndSave()
                                        } label: {
                                            Text("\(minutes) min")
                                                .font(IronlineTheme.captionLabel)
                                                .foregroundStyle(isSelected ? IronlineTheme.accentInk : IronlineTheme.textSecondary)
                                                .padding(.horizontal, 12)
                                                .frame(minHeight: 34)
                                                .background(
                                                    Capsule()
                                                        .fill(isSelected ? IronlineTheme.accentFill : IronlineTheme.surfaceElevated)
                                                )
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }

                            Stepper(
                                "\(targetDurationMinutes) min",
                                value: $targetDurationMinutes,
                                in: 15...180,
                                step: 5
                            )
                            .font(IronlineTheme.tabularBody(.medium))
                            .onChange(of: targetDurationMinutes) { _, newValue in
                                if targetDurationEnabled {
                                    day.targetDurationMinutes = newValue
                                    touchAndSave()
                                }
                            }
                        }
                    }
                    .padding(.vertical, 4)

                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Scheduled Days")
                                .font(IronlineTheme.captionLabel)
                                .foregroundStyle(IronlineTheme.textSecondary)
                            Spacer()
                            if !day.scheduledWeekdays.isEmpty {
                                Text(day.scheduledWeekdays.map(\.shortName).joined(separator: ", "))
                                    .font(.caption)
                                    .foregroundStyle(IronlineTheme.accent)
                            } else {
                                Text("Flexible")
                                    .font(.caption)
                                    .foregroundStyle(IronlineTheme.textTertiary)
                            }
                        }

                        HStack(spacing: 6) {
                            ForEach(Weekday.mondayFirst) { weekday in
                                let isSelected = day.scheduledWeekdays.contains(weekday)
                                Button {
                                    toggleWeekday(weekday)
                                } label: {
                                    Text(weekday.shortName)
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(isSelected ? IronlineTheme.accentInk : IronlineTheme.textSecondary)
                                        .frame(maxWidth: .infinity, minHeight: IronlineTheme.minTouchTarget - 4)
                                        .background(
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .fill(isSelected ? IronlineTheme.accentFill : IronlineTheme.surfaceElevated)
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .stroke(isSelected ? Color.clear : IronlineTheme.border, lineWidth: 1)
                                        )
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(weekday.fullName)
                                .accessibilityAddTraits(isSelected ? .isSelected : [])
                            }
                        }
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text("Day Details")
                        .foregroundStyle(IronlineTheme.textSecondary)
                }
                .listRowBackground(IronlineTheme.surface)
                .listRowSeparatorTint(IronlineTheme.border.opacity(0.6))

                // MARK: Exercises
                Section {
                    if sortedExercises.isEmpty {
                        VStack(spacing: IronlineTheme.spacingM) {
                            EmptyStateView(
                                icon: "figure.strengthtraining.traditional",
                                title: "No exercises yet",
                                message: "Add exercises from the library to prescribe sets, reps, target weight, and rest time.",
                                actionTitle: "Add Exercises",
                                action: {
                                    HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                                    showingExercisePicker = true
                                }
                            )
                        }
                        .padding(.vertical, IronlineTheme.spacingS)
                        .listRowBackground(IronlineTheme.surface)
                    } else {
                        ForEach(sortedExercises) { routineExercise in
                            routineExerciseRow(routineExercise)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    guard !isReordering else { return }
                                    HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                                    editingExercise = routineExercise
                                }
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    Button(role: .destructive) {
                                        exercisePendingDelete = routineExercise
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }

                                    Button {
                                        HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                                        editingExercise = routineExercise
                                    } label: {
                                        Label("Configure", systemImage: "slider.horizontal.3")
                                    }
                                    .tint(IronlineTheme.info)
                                }
                                .contextMenu {
                                    Button {
                                        editingExercise = routineExercise
                                    } label: {
                                        Label("Edit Target & Rest", systemImage: "slider.horizontal.3")
                                    }
                                    Button(role: .destructive) {
                                        exercisePendingDelete = routineExercise
                                    } label: {
                                        Label("Remove Exercise", systemImage: "trash")
                                    }
                                }
                                .listRowBackground(IronlineTheme.surface)
                                .listRowSeparatorTint(IronlineTheme.border.opacity(0.6))
                        }
                        .onMove(perform: moveExercises)
                        .onDelete(perform: deleteExercises)

                        Button {
                            HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                            showingExercisePicker = true
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "plus.circle.fill")
                                    .font(.system(size: 18, weight: .semibold))
                                Text("Add Exercises")
                                    .font(.subheadline.weight(.semibold))
                                Spacer()
                            }
                            .foregroundStyle(IronlineTheme.accent)
                            .frame(minHeight: IronlineTheme.minTouchTarget - 6)
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(IronlineTheme.surface)
                    }
                } header: {
                    HStack {
                        Text("Exercises (\(sortedExercises.count))")
                            .foregroundStyle(IronlineTheme.textSecondary)
                        Spacer()
                        if !sortedExercises.isEmpty {
                            Text("\(totalTargetSets) sets • ~\(UnitConverter.formatDuration(estimatedDurationSeconds))")
                                .font(.caption)
                                .foregroundStyle(IronlineTheme.textTertiary)
                        }
                    }
                    .textCase(nil)
                } footer: {
                    if !sortedExercises.isEmpty {
                        Text("Tap any exercise to configure sets, rep range, target weight, rest duration, and notes. Use Reorder to drag-and-drop.")
                            .foregroundStyle(IronlineTheme.textTertiary)
                    }
                }
            }
            #if os(iOS)
            .listStyle(.insetGrouped)
            .environment(\.editMode, .constant(isReordering ? .active : .inactive))
            #endif
            .scrollContentBackground(.hidden)
        }
        .navigationTitle(day.name.isEmpty ? "Edit Day" : day.name)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            if !sortedExercises.isEmpty {
                ToolbarItem(placement: .primaryAction) {
                    Button(isReordering ? "Done" : "Reorder") {
                        HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                        withAnimation {
                            isReordering.toggle()
                        }
                    }
                    .tint(IronlineTheme.accent)
                }
            }
        }
        .onAppear {
            if let existing = day.targetDurationMinutes {
                targetDurationEnabled = true
                targetDurationMinutes = existing
            } else {
                targetDurationEnabled = false
                targetDurationMinutes = preferences?.defaultTargetDurationMinutes ?? 60
            }
        }
        .onDisappear {
            let trimmed = day.name.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                day.name = "Workout Day"
            } else if trimmed != day.name {
                day.name = trimmed
            }
            touchAndSave()
        }
        .sheet(isPresented: $showingExercisePicker) {
            NavigationStack {
                ExerciseLibraryView(
                    mode: .pickMultiple(title: "Add Exercises") { selected in
                        addExercises(selected)
                    },
                    hapticsEnabled: hapticsEnabled
                )
            }
        }
        .sheet(item: $editingExercise) { item in
            NavigationStack {
                RoutineExerciseConfigSheet(
                    routineExercise: item,
                    unit: unit,
                    hapticsEnabled: hapticsEnabled,
                    onSave: {
                        touchAndSave()
                    },
                    onDelete: {
                        removeExercise(item)
                    }
                )
            }
            .presentationDetents([.large])
        }
        .confirmationDialog(
            "Remove Exercise?",
            isPresented: Binding(
                get: { exercisePendingDelete != nil },
                set: { if !$0 { exercisePendingDelete = nil } }
            ),
            titleVisibility: .visible,
            presenting: exercisePendingDelete
        ) { exercise in
            Button("Remove \"\(exercise.exerciseNameSnapshot)\"", role: .destructive) {
                removeExercise(exercise)
            }
            Button("Cancel", role: .cancel) {
                exercisePendingDelete = nil
            }
        } message: { _ in
            Text("This only updates the routine template. Past workout logs are preserved.")
        }
    }

    private func routineExerciseRow(_ item: RoutineExercise) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(IronlineTheme.surfaceElevated)
                        .frame(width: 34, height: 34)
                    Text("\(item.sortOrder + 1)")
                        .font(IronlineTheme.tabularBody(.bold))
                        .foregroundStyle(IronlineTheme.accent)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(item.exerciseNameSnapshot)
                        .font(IronlineTheme.cardTitle)
                        .foregroundStyle(IronlineTheme.textPrimary)

                    Text("\(item.muscleGroup.rawValue) • \(item.equipment.rawValue)")
                        .font(.caption)
                        .foregroundStyle(IronlineTheme.textSecondary)
                }

                Spacer()

                if !isReordering {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(IronlineTheme.textTertiary)
                        .padding(.top, 4)
                }
            }

            HStack(spacing: 8) {
                ChipTag(text: "\(item.targetSets) × \(item.repRangeLabel)")

                if let targetKg = item.targetWeightKg, targetKg > 0 {
                    ChipTag(
                        text: UnitConverter.formatWeight(targetKg, unit: unit, includeUnit: true),
                        isSelected: true
                    )
                }

                ChipTag(
                    text: UnitConverter.formatDuration(item.restSeconds),
                    icon: "timer"
                )
            }

            if !item.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(item.notes)
                    .font(.caption)
                    .foregroundStyle(IronlineTheme.textTertiary)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 6)
    }

    private func toggleWeekday(_ weekday: Weekday) {
        HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
        var current = Set(day.scheduledWeekdays)
        if current.contains(weekday) {
            current.remove(weekday)
        } else {
            current.insert(weekday)
        }
        day.scheduledWeekdays = Array(current)
        touchAndSave()
    }

    private func addExercises(_ selected: [Exercise]) {
        guard !selected.isEmpty else { return }
        var nextOrder = (day.routineExercises.map(\.sortOrder).max() ?? -1) + 1
        let defaultRest = preferences?.defaultRestSeconds ?? 90

        for exercise in selected {
            let item = RoutineExercise(
                exerciseID: exercise.id,
                exerciseNameSnapshot: exercise.name,
                muscleGroup: exercise.muscleGroup,
                equipment: exercise.equipment,
                sortOrder: nextOrder,
                targetSets: 3,
                targetRepsMin: 8,
                targetRepsMax: 12,
                targetWeightKg: nil,
                restSeconds: exercise.defaultRestSeconds > 0 ? exercise.defaultRestSeconds : defaultRest,
                notes: "",
                workoutDay: day
            )
            modelContext.insert(item)
            day.routineExercises.append(item)
            nextOrder += 1
        }
        reindexAndSave()
    }

    private func moveExercises(from source: IndexSet, to destination: Int) {
        var updated = sortedExercises
        updated.move(fromOffsets: source, toOffset: destination)
        for (index, item) in updated.enumerated() {
            item.sortOrder = index
        }
        touchAndSave()
    }

    private func deleteExercises(at offsets: IndexSet) {
        let current = sortedExercises
        for index in offsets {
            let item = current[index]
            day.routineExercises.removeAll { $0.id == item.id }
            modelContext.delete(item)
        }
        HapticsManager.shared.destructive(enabled: hapticsEnabled)
        reindexAndSave()
    }

    private func removeExercise(_ item: RoutineExercise) {
        HapticsManager.shared.destructive(enabled: hapticsEnabled)
        day.routineExercises.removeAll { $0.id == item.id }
        modelContext.delete(item)
        exercisePendingDelete = nil
        reindexAndSave()
    }

    private func reindexAndSave() {
        for (index, item) in day.sortedExercises.enumerated() {
            item.sortOrder = index
        }
        touchAndSave()
    }

    private func touchAndSave() {
        day.updatedAt = Date()
        day.split?.updatedAt = Date()
        WorkoutSessionService.saveContext(modelContext)
    }
}

// MARK: - Routine Exercise Configuration Sheet

private struct RoutineExerciseConfigSheet: View {
    @Bindable var routineExercise: RoutineExercise
    let unit: WeightUnit
    let hapticsEnabled: Bool
    let onSave: () -> Void
    let onDelete: () -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var targetSets: Int
    @State private var targetRepsMin: Int
    @State private var targetRepsMax: Int
    @State private var targetWeightText: String
    @State private var restSeconds: Int
    @State private var notes: String
    @State private var showDeleteConfirm = false

    private let setPresets = [2, 3, 4, 5]
    private let repPresets: [(Int, Int)] = [(5, 5), (6, 8), (8, 12), (10, 15), (12, 15), (15, 20)]
    private let restPresets = [30, 60, 90, 120, 150, 180]

    init(
        routineExercise: RoutineExercise,
        unit: WeightUnit,
        hapticsEnabled: Bool,
        onSave: @escaping () -> Void,
        onDelete: @escaping () -> Void
    ) {
        self.routineExercise = routineExercise
        self.unit = unit
        self.hapticsEnabled = hapticsEnabled
        self.onSave = onSave
        self.onDelete = onDelete

        _targetSets = State(initialValue: routineExercise.targetSets)
        _targetRepsMin = State(initialValue: routineExercise.targetRepsMin)
        _targetRepsMax = State(initialValue: routineExercise.targetRepsMax)
        _restSeconds = State(initialValue: routineExercise.restSeconds)
        _notes = State(initialValue: routineExercise.notes)

        if let weightKg = routineExercise.targetWeightKg, weightKg > 0 {
            let display = UnitConverter.displayWeight(weightKg, in: unit)
            _targetWeightText = State(initialValue: Self.cleanNumberString(display))
        } else {
            _targetWeightText = State(initialValue: "")
        }
    }

    private static func cleanNumberString(_ value: Double) -> String {
        let rounded = (value * 100).rounded() / 100
        if rounded.truncatingRemainder(dividingBy: 1) == 0 {
            return String(Int(rounded))
        }
        return String(format: "%g", rounded)
    }

    private var parsedWeightKg: Double? {
        let normalized = targetWeightText
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        guard !normalized.isEmpty, let value = Double(normalized), value.isFinite, value > 0 else {
            return nil
        }
        return UnitConverter.storageKg(value, from: unit)
    }

    var body: some View {
        ZStack {
            IronlineTheme.background.ignoresSafeArea()

            Form {
                Section {
                    HStack(spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(IronlineTheme.accentSoft)
                                .frame(width: 42, height: 42)
                            Image(systemName: routineExercise.muscleGroup.iconName)
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(IronlineTheme.accent)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(routineExercise.exerciseNameSnapshot)
                                .font(IronlineTheme.cardTitle)
                                .foregroundStyle(IronlineTheme.textPrimary)
                            Text("\(routineExercise.muscleGroup.rawValue) • \(routineExercise.equipment.rawValue)")
                                .font(.caption)
                                .foregroundStyle(IronlineTheme.textSecondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .listRowBackground(IronlineTheme.surface)

                // Target Sets
                Section {
                    HStack(spacing: 8) {
                        ForEach(setPresets, id: \.self) { count in
                            let selected = targetSets == count
                            Button {
                                HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                                targetSets = count
                            } label: {
                                Text("\(count)")
                                    .font(IronlineTheme.tabularBody(.bold))
                                    .foregroundStyle(selected ? IronlineTheme.accentInk : IronlineTheme.textPrimary)
                                    .frame(maxWidth: .infinity, minHeight: 38)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(selected ? IronlineTheme.accentFill : IronlineTheme.surfaceElevated)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Stepper("Target Sets: \(targetSets)", value: $targetSets, in: 1...20)
                        .font(IronlineTheme.tabularBody(.medium))
                } header: {
                    Text("Sets")
                }
                .listRowBackground(IronlineTheme.surface)

                // Rep Range
                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(repPresets, id: \.0) { minRep, maxRep in
                                let selected = targetRepsMin == minRep && targetRepsMax == maxRep
                                let label = minRep == maxRep ? "\(minRep)" : "\(minRep)-\(maxRep)"
                                Button {
                                    HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                                    targetRepsMin = minRep
                                    targetRepsMax = maxRep
                                } label: {
                                    Text(label)
                                        .font(IronlineTheme.captionLabel)
                                        .foregroundStyle(selected ? IronlineTheme.accentInk : IronlineTheme.textPrimary)
                                        .padding(.horizontal, 12)
                                        .frame(minHeight: 34)
                                        .background(
                                            Capsule()
                                                .fill(selected ? IronlineTheme.accentFill : IronlineTheme.surfaceElevated)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Stepper("Min Reps: \(targetRepsMin)", value: $targetRepsMin, in: 1...100)
                        .font(IronlineTheme.tabularBody(.medium))
                        .onChange(of: targetRepsMin) { _, newMin in
                            if targetRepsMax < newMin {
                                targetRepsMax = newMin
                            }
                        }

                    Stepper("Max Reps: \(targetRepsMax)", value: $targetRepsMax, in: targetRepsMin...100)
                        .font(IronlineTheme.tabularBody(.medium))
                } header: {
                    Text("Rep Range")
                }
                .listRowBackground(IronlineTheme.surface)

                // Target Weight
                Section {
                    HStack {
                        Text("Weight (\(unit.symbol))")
                            .foregroundStyle(IronlineTheme.textSecondary)
                        Spacer()
                        TextField("Optional", text: $targetWeightText)
                            .multilineTextAlignment(.trailing)
                            .font(IronlineTheme.tabularBody(.semibold))
                            .foregroundStyle(IronlineTheme.textPrimary)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                            .frame(width: 110)

                        if !targetWeightText.isEmpty {
                            Button {
                                HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                                targetWeightText = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(IronlineTheme.textTertiary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } header: {
                    Text("Target Weight (Optional)")
                } footer: {
                    Text("Saved internally in kilograms and shown in your selected unit (\(unit.symbol)). Leave blank to auto-prefill from your last session.")
                        .foregroundStyle(IronlineTheme.textTertiary)
                }
                .listRowBackground(IronlineTheme.surface)

                // Rest Duration
                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(restPresets, id: \.self) { seconds in
                                let selected = restSeconds == seconds
                                Button {
                                    HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                                    restSeconds = seconds
                                } label: {
                                    Text(UnitConverter.formatDuration(seconds))
                                        .font(IronlineTheme.captionLabel)
                                        .foregroundStyle(selected ? IronlineTheme.accentInk : IronlineTheme.textPrimary)
                                        .padding(.horizontal, 12)
                                        .frame(minHeight: 36)
                                        .background(
                                            Capsule()
                                                .fill(selected ? IronlineTheme.accentFill : IronlineTheme.surfaceElevated)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 2)
                    }

                    Stepper(
                        "Rest: \(UnitConverter.formatDuration(restSeconds))",
                        value: $restSeconds,
                        in: 0...600,
                        step: 15
                    )
                    .font(IronlineTheme.tabularBody(.medium))
                } header: {
                    Text("Rest Duration")
                }
                .listRowBackground(IronlineTheme.surface)

                // Notes
                Section {
                    TextEditor(text: $notes)
                        .frame(minHeight: 88)
                        .foregroundStyle(IronlineTheme.textPrimary)
                } header: {
                    Text("Exercise Notes / Cues")
                }
                .listRowBackground(IronlineTheme.surface)

                // Destructive
                Section {
                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        HStack {
                            Spacer()
                            Label("Remove From Day", systemImage: "trash")
                                .fontWeight(.semibold)
                            Spacer()
                        }
                    }
                    .foregroundStyle(IronlineTheme.danger)
                }
                .listRowBackground(IronlineTheme.dangerSoft)
            }
            .scrollContentBackground(.hidden)
        }
        .navigationTitle("Configure Exercise")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    dismiss()
                }
                .foregroundStyle(IronlineTheme.textSecondary)
            }

            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    applyChanges()
                    dismiss()
                }
                .fontWeight(.bold)
                .tint(IronlineTheme.accent)
            }
        }
        .confirmationDialog(
            "Remove Exercise?",
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("Remove \"\(routineExercise.exerciseNameSnapshot)\"", role: .destructive) {
                onDelete()
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This only updates the routine template. Past workout logs are preserved.")
        }
    }

    private func applyChanges() {
        HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
        routineExercise.targetSets = max(1, targetSets)
        routineExercise.targetRepsMin = max(1, targetRepsMin)
        routineExercise.targetRepsMax = max(routineExercise.targetRepsMin, targetRepsMax)
        routineExercise.targetWeightKg = parsedWeightKg
        routineExercise.restSeconds = max(0, restSeconds)
        routineExercise.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        onSave()
    }
}
