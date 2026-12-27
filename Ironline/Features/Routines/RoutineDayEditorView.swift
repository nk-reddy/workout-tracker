import SwiftData
import SwiftUI

public struct RoutineDayEditorView: View {
    @Bindable public var day: WorkoutDay
    public var onStartWorkout: ((WorkoutDay) -> Void)?

    @Environment(\.modelContext) private var modelContext
    @Query private var preferencesList: [AppPreferences]

    @State private var showingExercisePicker = false
    @State private var editingExercise: RoutineExercise?
    @State private var isReordering = false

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

    public var body: some View {
        List {
            // Compact inline editable header directly on background
            Section {
                TextField("Routine name", text: $day.name)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(IronlineTheme.textPrimary)
                    .onChange(of: day.name) { _, _ in
                        touchAndSave()
                    }
                    .listRowInsets(EdgeInsets(top: 12, leading: IronlineTheme.spacingL, bottom: 10, trailing: IronlineTheme.spacingL))

                TextField("Optional note", text: $day.notes)
                    .font(.subheadline)
                    .foregroundStyle(IronlineTheme.textSecondary)
                    .onChange(of: day.notes) { _, _ in
                        touchAndSave()
                    }
                    .listRowInsets(EdgeInsets(top: 10, leading: IronlineTheme.spacingL, bottom: 10, trailing: IronlineTheme.spacingL))
            }
            .listRowBackground(IronlineTheme.background)
            .listRowSeparatorTint(IronlineTheme.hairline)

            // MARK: Exercises (Front and Center)
            Section {
                if sortedExercises.isEmpty {
                    EmptyStateView(
                        icon: "figure.strengthtraining.traditional",
                        title: "No exercises yet",
                        message: "Add exercises to set targets for sets, reps, weight, and rest.",
                        actionTitle: "Add exercise",
                        actionIcon: "plus",
                        action: {
                            HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                            showingExercisePicker = true
                        }
                    )
                    .listRowBackground(IronlineTheme.background)
                    .listRowSeparator(.hidden)
                } else {
                    ForEach(sortedExercises) { routineExercise in
                        routineExerciseRow(routineExercise)
                            .listRowInsets(EdgeInsets(top: 10, leading: IronlineTheme.spacingL, bottom: 10, trailing: IronlineTheme.spacingL))
                            .contentShape(Rectangle())
                            .onTapGesture {
                                guard !isReordering else { return }
                                HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                                editingExercise = routineExercise
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    removeExercise(routineExercise)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                            .contextMenu {
                                Button {
                                    editingExercise = routineExercise
                                } label: {
                                    Label("Configure", systemImage: "slider.horizontal.3")
                                }

                                Button(role: .destructive) {
                                    removeExercise(routineExercise)
                                } label: {
                                    Label("Remove", systemImage: "trash")
                                }
                            }
                            .listRowBackground(IronlineTheme.background)
                            .listRowSeparatorTint(IronlineTheme.hairline)
                    }
                    .onMove(perform: moveExercises)
                    .onDelete(perform: deleteExercises)

                    Button {
                        HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                        showingExercisePicker = true
                    } label: {
                        HStack(spacing: IronlineTheme.spacingS) {
                            Image(systemName: "plus")
                                .font(.system(size: 15, weight: .medium))
                            Text("Add exercise")
                                .font(.subheadline.weight(.medium))
                            Spacer()
                        }
                        .foregroundStyle(IronlineTheme.accent)
                        .frame(minHeight: 36)
                    }
                    .buttonStyle(.plain)
                    .listRowInsets(EdgeInsets(top: 10, leading: IronlineTheme.spacingL, bottom: 10, trailing: IronlineTheme.spacingL))
                    .listRowBackground(IronlineTheme.background)
                    .listRowSeparatorTint(IronlineTheme.hairline)
                }
            } header: {
                HStack(alignment: .center, spacing: IronlineTheme.spacingS) {
                    Text("Exercises (\(sortedExercises.count))")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(IronlineTheme.textSecondary)
                        .textCase(nil)
                    if !sortedExercises.isEmpty {
                        Text("· \(totalTargetSets) \(totalTargetSets == 1 ? "set" : "sets")")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(IronlineTheme.textTertiary)
                            .textCase(nil)
                    }
                    Spacer(minLength: IronlineTheme.spacingS)
                    if !sortedExercises.isEmpty && !isReordering {
                        Button("Reorder") {
                            HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                            withAnimation {
                                isReordering = true
                            }
                        }
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(IronlineTheme.accent)
                        .frame(minHeight: IronlineTheme.minTouchTarget)
                        .contentShape(Rectangle())
                        .textCase(nil)
                    }
                }
                .padding(.top, 12)
            }
            .listSectionSeparator(.hidden)
        }
        #if os(iOS)
        .listStyle(.plain)
        .environment(\.editMode, .constant(isReordering ? .active : .inactive))
        #endif
        .scrollContentBackground(.hidden)
        .background(IronlineTheme.background.ignoresSafeArea())
        .contentMargins(.bottom, 48, for: .scrollContent)
        .navigationTitle("Edit routine")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        #endif
        .hidesActiveMiniBar(true)
        .toolbar {
            if isReordering {
                ToolbarItem(placement: .primaryAction) {
                    Button("Done") {
                        HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                        withAnimation {
                            isReordering = false
                        }
                    }
                    .fontWeight(.semibold)
                    .tint(IronlineTheme.accent)
                }
            } else if let onStartWorkout {
                #if os(iOS)
                if #available(iOS 26.0, *) {
                    ToolbarItem(placement: .primaryAction) {
                        toolbarStartPill(onStartWorkout: onStartWorkout)
                    }
                    .sharedBackgroundVisibility(.hidden)
                } else {
                    ToolbarItem(placement: .primaryAction) {
                        toolbarStartPill(onStartWorkout: onStartWorkout)
                    }
                }
                #else
                ToolbarItem(placement: .primaryAction) {
                    toolbarStartPill(onStartWorkout: onStartWorkout)
                }
                #endif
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
    }

    // MARK: - Toolbar Start Pill

    private func toolbarStartPill(onStartWorkout: @escaping (WorkoutDay) -> Void) -> some View {
        Button {
            HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
            onStartWorkout(day)
        } label: {
            Text("Start")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(IronlineTheme.accentInk)
                .padding(.horizontal, 14)
                .frame(height: 30)
                .background(
                    Capsule(style: .continuous)
                        .fill(IronlineTheme.accentFill)
                )
        }
        .buttonStyle(IronlinePressStyle(pressedScale: 0.96))
        .accessibilityLabel("Start \(day.name)")
    }

    // MARK: - Row

    private func routineExerciseRow(_ item: RoutineExercise) -> some View {
        let trimmedNote = item.notes.trimmingCharacters(in: .whitespacesAndNewlines)

        return HStack(spacing: IronlineTheme.spacingM) {
            VStack(alignment: .leading, spacing: 3) {
                Text(item.exerciseNameSnapshot)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(IronlineTheme.textPrimary)
                    .lineLimit(1)

                Text(summaryLine(for: item))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(IronlineTheme.textSecondary)
                    .lineLimit(1)

                if !trimmedNote.isEmpty {
                    Text(trimmedNote)
                        .font(.caption)
                        .foregroundStyle(IronlineTheme.textTertiary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if !isReordering {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(IronlineTheme.textTertiary)
            }
        }
    }

    private func summaryLine(for item: RoutineExercise) -> String {
        let reps = item.targetRepsMin == item.targetRepsMax
            ? "\(item.targetRepsMin)"
            : "\(item.targetRepsMin)–\(item.targetRepsMax)"
        var parts = ["\(item.targetSets) × \(reps)"]

        if let targetKg = item.targetWeightKg, targetKg > 0 {
            parts.append(UnitConverter.formatWeight(targetKg, unit: unit, includeUnit: true))
        }

        if item.restSeconds > 0 {
            parts.append(formatRestCompact(item.restSeconds))
        }

        return parts.joined(separator: " · ")
    }

    // MARK: - Actions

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
                targetRepsMin: 6,
                targetRepsMax: 6,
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

private func formatRestCompact(_ seconds: Int) -> String {
    let clamped = max(0, seconds)
    let mins = clamped / 60
    let secs = clamped % 60
    if mins > 0 && secs > 0 {
        return "\(mins)m \(secs)s"
    } else if mins > 0 {
        return "\(mins)m"
    } else {
        return "\(secs)s"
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

    private struct RepPreset: Identifiable {
        let min: Int
        let max: Int
        var id: String { "\(min)-\(max)" }
    }

    private let setPresets = [2, 3, 4, 5]
    private let repPresets: [RepPreset] = [
        RepPreset(min: 3, max: 5),
        RepPreset(min: 5, max: 5),
        RepPreset(min: 6, max: 6),
        RepPreset(min: 6, max: 8),
        RepPreset(min: 8, max: 10),
        RepPreset(min: 8, max: 12),
        RepPreset(min: 10, max: 15),
        RepPreset(min: 12, max: 15)
    ]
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
                    VStack(alignment: .leading, spacing: 2) {
                        Text(routineExercise.exerciseNameSnapshot)
                            .font(.headline)
                            .foregroundStyle(IronlineTheme.textPrimary)
                        Text("\(routineExercise.muscleGroup.rawValue) · \(routineExercise.equipment.rawValue)")
                            .font(.caption)
                            .foregroundStyle(IronlineTheme.textSecondary)
                    }
                    .padding(.vertical, 2)
                }
                .listRowBackground(IronlineTheme.surface)

                // Sets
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
                                    .frame(maxWidth: .infinity, minHeight: 36)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(selected ? IronlineTheme.accentFill : IronlineTheme.surfaceElevated)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Stepper("Target sets: \(targetSets)", value: $targetSets, in: 1...20)
                        .font(IronlineTheme.tabularBody(.medium))
                } header: {
                    Text("Sets")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(IronlineTheme.textSecondary)
                        .textCase(nil)
                }
                .listRowBackground(IronlineTheme.surface)
                .listRowSeparatorTint(IronlineTheme.hairline)

                // Rep Range
                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(repPresets) { preset in
                                let selected = targetRepsMin == preset.min && targetRepsMax == preset.max
                                let label = preset.min == preset.max ? "\(preset.min)" : "\(preset.min)–\(preset.max)"
                                Button {
                                    HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                                    targetRepsMin = preset.min
                                    targetRepsMax = preset.max
                                } label: {
                                    Text(label)
                                        .font(IronlineTheme.captionLabel)
                                        .foregroundStyle(selected ? IronlineTheme.accentInk : IronlineTheme.textPrimary)
                                        .padding(.horizontal, 12)
                                        .frame(minHeight: 32)
                                        .background(
                                            Capsule()
                                                .fill(selected ? IronlineTheme.accentFill : IronlineTheme.surfaceElevated)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Stepper("Min reps: \(targetRepsMin)", value: $targetRepsMin, in: 1...100)
                        .font(IronlineTheme.tabularBody(.medium))
                        .onChange(of: targetRepsMin) { _, newMin in
                            if targetRepsMax < newMin {
                                targetRepsMax = newMin
                            }
                        }

                    Stepper("Max reps: \(targetRepsMax)", value: $targetRepsMax, in: targetRepsMin...100)
                        .font(IronlineTheme.tabularBody(.medium))
                } header: {
                    Text("Rep range")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(IronlineTheme.textSecondary)
                        .textCase(nil)
                }
                .listRowBackground(IronlineTheme.surface)
                .listRowSeparatorTint(IronlineTheme.hairline)

                // Target Weight
                Section {
                    HStack {
                        Text("Weight (\(unit.symbol))")
                            .foregroundStyle(IronlineTheme.textSecondary)
                        Spacer()
                        TextField("Auto", text: $targetWeightText)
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
                                    .frame(minWidth: 44, minHeight: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Clear target weight")
                        }
                    }
                } header: {
                    Text("Target weight (optional)")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(IronlineTheme.textSecondary)
                        .textCase(nil)
                } footer: {
                    Text("Leave blank to prefill from your last session.")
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
                                    Text(formatRestCompact(seconds))
                                        .font(IronlineTheme.captionLabel)
                                        .foregroundStyle(selected ? IronlineTheme.accentInk : IronlineTheme.textPrimary)
                                        .padding(.horizontal, 12)
                                        .frame(minHeight: 32)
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
                        "Rest: \(formatRestCompact(restSeconds))",
                        value: $restSeconds,
                        in: 0...600,
                        step: 15
                    )
                    .font(IronlineTheme.tabularBody(.medium))
                } header: {
                    Text("Rest")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(IronlineTheme.textSecondary)
                        .textCase(nil)
                }
                .listRowBackground(IronlineTheme.surface)
                .listRowSeparatorTint(IronlineTheme.hairline)

                // Pinned Notes
                Section {
                    TextField("Pinned cue or setup note", text: $notes, axis: .vertical)
                        .lineLimit(2...5)
                        .foregroundStyle(IronlineTheme.textPrimary)
                } header: {
                    Text("Notes")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(IronlineTheme.textSecondary)
                        .textCase(nil)
                }
                .listRowBackground(IronlineTheme.surface)

                // Destructive
                Section {
                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        HStack {
                            Spacer()
                            Label("Remove from day", systemImage: "trash")
                                .fontWeight(.medium)
                            Spacer()
                        }
                    }
                    .foregroundStyle(IronlineTheme.danger)
                }
                .listRowBackground(IronlineTheme.surface)
            }
            .scrollContentBackground(.hidden)
        }
        .navigationTitle("Configure exercise")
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
                    applyChanges()
                    dismiss()
                }
                .fontWeight(.bold)
                .tint(IronlineTheme.accent)
            }
        }
        .confirmationDialog(
            "Remove exercise?",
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
