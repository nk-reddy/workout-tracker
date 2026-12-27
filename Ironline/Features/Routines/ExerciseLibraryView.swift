import SwiftData
import SwiftUI

public struct ExerciseLibraryView: View {
    public enum Mode {
        case browse
        case pickSingle(title: String = "Select Exercise", onSelect: (Exercise) -> Void)
        case pickMultiple(title: String = "Add Exercises", onSelect: ([Exercise]) -> Void)

        public var title: String {
            switch self {
            case .browse:
                return "Exercise Library"
            case .pickSingle(let title, _):
                return title
            case .pickMultiple(let title, _):
                return title
            }
        }

        public var isPicker: Bool {
            if case .browse = self { return false }
            return true
        }

        public var isMultiSelect: Bool {
            if case .pickMultiple = self { return true }
            return false
        }
    }

    public let mode: Mode
    public let hapticsEnabled: Bool
    public let dismissOnSelect: Bool

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @Query(filter: #Predicate<Exercise> { !$0.isArchived }, sort: \Exercise.name)
    private var exercises: [Exercise]

    @State private var searchText = ""
    @State private var selectedMuscle: MuscleGroup?
    @State private var selectedEquipment: Equipment?
    @State private var customOnly = false
    @State private var selectedExerciseIDs: [UUID] = []

    private enum PendingDetailAction {
        case edit(Exercise)
        case delete(Exercise)
    }

    @State private var showingCreateSheet = false
    @State private var editingExercise: Exercise?
    @State private var viewingExercise: Exercise?
    @State private var pendingDetailAction: PendingDetailAction?
    @State private var exercisePendingDelete: Exercise?

    public init(
        mode: Mode = .browse,
        hapticsEnabled: Bool = true,
        dismissOnSelect: Bool = true
    ) {
        self.mode = mode
        self.hapticsEnabled = hapticsEnabled
        self.dismissOnSelect = dismissOnSelect
    }

    private var hasActiveFilters: Bool {
        selectedMuscle != nil || selectedEquipment != nil || customOnly
    }

    private var hasActiveFiltersOrSearch: Bool {
        hasActiveFilters || !trimmedSearch.isEmpty
    }

    private var trimmedSearch: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var filteredExercises: [Exercise] {
        let query = trimmedSearch.lowercased()
        return exercises.filter { exercise in
            if customOnly && !exercise.isCustom { return false }
            if let muscle = selectedMuscle {
                let matchesPrimary = exercise.muscleGroup == muscle
                let matchesSecondary = exercise.secondaryMuscles.contains(muscle)
                if !matchesPrimary && !matchesSecondary { return false }
            }
            if let equipment = selectedEquipment, exercise.equipment != equipment {
                return false
            }
            if !query.isEmpty {
                let searchable = [
                    exercise.name,
                    exercise.muscleGroup.rawValue,
                    exercise.equipment.rawValue,
                    exercise.secondaryMuscles.map(\.rawValue).joined(separator: " ")
                ].joined(separator: " ").lowercased()
                if !searchable.contains(query) { return false }
            }
            return true
        }
    }

    private var selectedExercisesInOrder: [Exercise] {
        let lookup = Dictionary(uniqueKeysWithValues: exercises.map { ($0.id, $0) })
        return selectedExerciseIDs.compactMap { lookup[$0] }
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            IronlineTheme.background.ignoresSafeArea()

            VStack(spacing: 0) {
                compactFilterBar

                if filteredExercises.isEmpty {
                    Spacer()
                    emptyState
                        .padding(.horizontal, IronlineTheme.spacingL)
                    Spacer()
                } else {
                    List {
                        ForEach(filteredExercises) { exercise in
                            exerciseRow(exercise)
                                .listRowBackground(
                                    selectedExerciseIDs.contains(exercise.id)
                                        ? IronlineTheme.accentSoft.opacity(0.45)
                                        : IronlineTheme.background
                                )
                                .listRowSeparatorTint(IronlineTheme.hairline)
                                .listRowInsets(EdgeInsets(
                                    top: 10,
                                    leading: IronlineTheme.spacingL,
                                    bottom: 10,
                                    trailing: IronlineTheme.spacingL
                                ))
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    if exercise.isCustom {
                                        Button(role: .destructive) {
                                            HapticsManager.shared.destructive(enabled: hapticsEnabled)
                                            exercisePendingDelete = exercise
                                        } label: {
                                            Label("Delete", systemImage: "trash")
                                        }

                                        Button {
                                            HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                                            editingExercise = exercise
                                        } label: {
                                            Label("Edit", systemImage: "pencil")
                                        }
                                        .tint(IronlineTheme.info)
                                    }
                                }
                                .contextMenu {
                                    Button {
                                        viewingExercise = exercise
                                    } label: {
                                        Label("View details", systemImage: "info.circle")
                                    }

                                    if exercise.isCustom {
                                        Button {
                                            editingExercise = exercise
                                        } label: {
                                            Label("Edit exercise", systemImage: "pencil")
                                        }

                                        Button(role: .destructive) {
                                            exercisePendingDelete = exercise
                                        } label: {
                                            Label("Delete exercise", systemImage: "trash")
                                        }
                                    }
                                }
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .contentMargins(.bottom, mode.isMultiSelect ? 104 : 24, for: .scrollContent)
                }
            }

            if mode.isMultiSelect {
                multiSelectFooter
            }
        }
        .navigationTitle(mode.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(mode.isPicker ? .inline : .large)
        .toolbar(mode.isPicker ? .automatic : .hidden, for: .tabBar)
        .searchable(
            text: $searchText,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: "Search exercises"
        )
        #else
        .searchable(text: $searchText, prompt: "Search exercises")
        #endif
        .toolbar {
            if mode.isPicker {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                        dismiss()
                    }
                    .foregroundStyle(IronlineTheme.textSecondary)
                }
            }

            ToolbarItem(placement: .primaryAction) {
                Button {
                    HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                    showingCreateSheet = true
                } label: {
                    Label("New Exercise", systemImage: "plus")
                }
                .tint(IronlineTheme.accent)
                .accessibilityLabel("Create custom exercise")
            }
        }
        .sheet(isPresented: $showingCreateSheet) {
            NavigationStack {
                CreateEditExerciseSheet(
                    existingExercise: nil,
                    hapticsEnabled: hapticsEnabled
                ) { created in
                    handleNewlyCreatedExercise(created)
                }
            }
            .presentationDetents([.large])
        }
        .sheet(item: $editingExercise) { exercise in
            NavigationStack {
                CreateEditExerciseSheet(
                    existingExercise: exercise,
                    hapticsEnabled: hapticsEnabled
                ) { _ in }
            }
            .presentationDetents([.large])
        }
        .sheet(item: $viewingExercise, onDismiss: {
            guard let action = pendingDetailAction else { return }
            pendingDetailAction = nil
            switch action {
            case .edit(let exercise):
                editingExercise = exercise
            case .delete(let exercise):
                exercisePendingDelete = exercise
            }
        }) { exercise in
            NavigationStack {
                ExerciseDetailSheet(
                    exercise: exercise,
                    hapticsEnabled: hapticsEnabled,
                    onEdit: exercise.isCustom ? {
                        pendingDetailAction = .edit(exercise)
                        viewingExercise = nil
                    } : nil,
                    onDelete: exercise.isCustom ? {
                        pendingDetailAction = .delete(exercise)
                        viewingExercise = nil
                    } : nil
                )
            }
            .presentationDetents([.medium, .large])
        }
        .confirmationDialog(
            "Delete custom exercise?",
            isPresented: Binding(
                get: { exercisePendingDelete != nil },
                set: { if !$0 { exercisePendingDelete = nil } }
            ),
            titleVisibility: .visible,
            presenting: exercisePendingDelete
        ) { exercise in
            Button("Delete \"\(exercise.name)\"", role: .destructive) {
                deleteCustomExercise(exercise)
            }
            Button("Cancel", role: .cancel) {
                exercisePendingDelete = nil
            }
        } message: { _ in
            Text("Historical workouts keep their saved exercise name and records.")
        }
    }

    // MARK: - Single Compact Filter Bar

    private var compactFilterBar: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: IronlineTheme.spacingS) {
                    // Muscle Menu Picker
                    Menu {
                        Picker("Muscle", selection: $selectedMuscle) {
                            Text("All").tag(Optional<MuscleGroup>.none)
                            Divider()
                            ForEach(MuscleGroup.allCases) { muscle in
                                Text(muscle.rawValue).tag(Optional(muscle))
                            }
                        }
                    } label: {
                        filterMenuLabel(
                            title: "Muscle: \(selectedMuscle?.shortName ?? "All")",
                            isActive: selectedMuscle != nil
                        )
                    }
                    .onChange(of: selectedMuscle) { _, _ in
                        HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                    }

                    // Equipment Menu Picker
                    Menu {
                        Picker("Equipment", selection: $selectedEquipment) {
                            Text("All").tag(Optional<Equipment>.none)
                            Divider()
                            ForEach(Equipment.allCases) { equipment in
                                Text(equipment.rawValue).tag(Optional(equipment))
                            }
                        }
                    } label: {
                        filterMenuLabel(
                            title: "Equipment: \(selectedEquipment?.rawValue ?? "All")",
                            isActive: selectedEquipment != nil
                        )
                    }
                    .onChange(of: selectedEquipment) { _, _ in
                        HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                    }

                    // Custom Toggle Pill
                    Button {
                        HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                        customOnly.toggle()
                    } label: {
                        Text("Custom")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(customOnly ? IronlineTheme.accentInk : IronlineTheme.textSecondary)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 32)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(customOnly ? IronlineTheme.accentFill : IronlineTheme.surfaceInput)
                            )
                            .overlay {
                                if !customOnly {
                                    Capsule(style: .continuous)
                                        .strokeBorder(IronlineTheme.hairline, lineWidth: 0.5)
                                }
                            }
                    }
                    .buttonStyle(.plain)

                    // Clear button when filtered
                    if hasActiveFilters {
                        Button {
                            HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                            selectedMuscle = nil
                            selectedEquipment = nil
                            customOnly = false
                        } label: {
                            Text("Clear")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(IronlineTheme.danger)
                                .padding(.horizontal, 8)
                                .frame(minHeight: 32)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, IronlineTheme.spacingL)
                .padding(.vertical, IronlineTheme.spacingS)
            }

            HairlineDivider()
        }
        .background(IronlineTheme.background)
    }

    private func filterMenuLabel(title: String, isActive: Bool) -> some View {
        HStack(spacing: 4) {
            Text(title)
                .font(.caption.weight(.medium))
                .lineLimit(1)
            Image(systemName: "chevron.down")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(isActive ? IronlineTheme.accent : IronlineTheme.textTertiary)
        }
        .foregroundStyle(isActive ? IronlineTheme.accent : IronlineTheme.textPrimary)
        .padding(.horizontal, 12)
        .frame(minHeight: 32)
        .background(
            Capsule(style: .continuous)
                .fill(isActive ? IronlineTheme.accentSoft : IronlineTheme.surfaceInput)
        )
        .overlay {
            if !isActive {
                Capsule(style: .continuous)
                    .strokeBorder(IronlineTheme.hairline, lineWidth: 0.5)
            }
        }
    }

    // MARK: - Flat Hairline Row

    private func exerciseRow(_ exercise: Exercise) -> some View {
        let isSelected = selectedExerciseIDs.contains(exercise.id)

        return Button {
            handleTap(on: exercise)
        } label: {
            HStack(spacing: IronlineTheme.spacingM) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(exercise.name)
                            .font(.body.weight(.medium))
                            .foregroundStyle(IronlineTheme.textPrimary)
                            .multilineTextAlignment(.leading)
                            .lineLimit(1)

                        if exercise.isCustom {
                            Text("Custom")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(IronlineTheme.accent)
                        }
                    }

                    Text("\(exercise.muscleGroup.rawValue) · \(exercise.equipment.rawValue)")
                        .font(.caption)
                        .foregroundStyle(IronlineTheme.textSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                trailingAccessory(isSelected: isSelected)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private func trailingAccessory(isSelected: Bool) -> some View {
        switch mode {
        case .browse:
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(IronlineTheme.textTertiary)
        case .pickSingle:
            Image(systemName: "plus.circle.fill")
                .font(.system(size: 22))
                .foregroundStyle(IronlineTheme.accent)
        case .pickMultiple:
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(isSelected ? IronlineTheme.accent : IronlineTheme.borderStrong)
        }
    }

    // MARK: - Multi-Select Footer

    private var multiSelectFooter: some View {
        VStack(spacing: 0) {
            HairlineDivider()
            HStack {
                PrimaryActionButton(
                    title: selectedExerciseIDs.isEmpty
                        ? "Select exercises"
                        : "Add \(selectedExerciseIDs.count) \(selectedExerciseIDs.count == 1 ? "exercise" : "exercises")",
                    icon: "plus",
                    isDisabled: selectedExerciseIDs.isEmpty
                ) {
                    if case .pickMultiple(_, let onSelect) = mode {
                        HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                        onSelect(selectedExercisesInOrder)
                        if dismissOnSelect {
                            dismiss()
                        }
                    }
                }
            }
            .padding(.horizontal, IronlineTheme.spacingL)
            .padding(.vertical, IronlineTheme.spacingM)
            .background(IronlineTheme.background.opacity(0.96))
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        EmptyStateView(
            icon: "dumbbell",
            title: hasActiveFiltersOrSearch ? "No matching exercises" : "No exercises yet",
            message: hasActiveFiltersOrSearch
                ? "Try clearing your search or filters, or create a custom exercise."
                : "Create your first custom exercise to start building routines.",
            actionTitle: hasActiveFiltersOrSearch ? "Clear filters" : "New custom exercise",
            action: {
                HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                if hasActiveFiltersOrSearch {
                    searchText = ""
                    selectedMuscle = nil
                    selectedEquipment = nil
                    customOnly = false
                } else {
                    showingCreateSheet = true
                }
            }
        )
    }

    // MARK: - Actions

    private func handleTap(on exercise: Exercise) {
        HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
        switch mode {
        case .browse:
            viewingExercise = exercise
        case .pickSingle(_, let onSelect):
            onSelect(exercise)
            if dismissOnSelect {
                dismiss()
            }
        case .pickMultiple:
            if let index = selectedExerciseIDs.firstIndex(of: exercise.id) {
                selectedExerciseIDs.remove(at: index)
            } else {
                selectedExerciseIDs.append(exercise.id)
            }
        }
    }

    private func handleNewlyCreatedExercise(_ exercise: Exercise) {
        switch mode {
        case .browse:
            break
        case .pickSingle(_, let onSelect):
            onSelect(exercise)
            if dismissOnSelect {
                dismiss()
            }
        case .pickMultiple:
            if !selectedExerciseIDs.contains(exercise.id) {
                selectedExerciseIDs.append(exercise.id)
            }
        }
    }

    private func deleteCustomExercise(_ exercise: Exercise) {
        HapticsManager.shared.destructive(enabled: hapticsEnabled)
        selectedExerciseIDs.removeAll { $0 == exercise.id }
        modelContext.delete(exercise)
        WorkoutSessionService.saveContext(modelContext)
        exercisePendingDelete = nil
    }
}

// MARK: - Exercise Detail Sheet

private struct ExerciseDetailSheet: View {
    let exercise: Exercise
    let hapticsEnabled: Bool
    let onEdit: (() -> Void)?
    let onDelete: (() -> Void)?

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            IronlineTheme.background.ignoresSafeArea()

            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(exercise.name)
                            .font(.title3.weight(.bold))
                            .foregroundStyle(IronlineTheme.textPrimary)

                        HStack(spacing: 6) {
                            Text("\(exercise.muscleGroup.rawValue) · \(exercise.equipment.rawValue)")
                                .font(.subheadline)
                                .foregroundStyle(IronlineTheme.textSecondary)

                            if exercise.isCustom {
                                InlineBadge(text: "Custom", color: IronlineTheme.accent)
                            }
                        }
                    }
                    .padding(.vertical, 2)

                    HStack {
                        Text("Default rest")
                            .foregroundStyle(IronlineTheme.textSecondary)
                        Spacer()
                        Text(UnitConverter.formatDuration(exercise.defaultRestSeconds))
                            .font(IronlineTheme.tabularBody(.semibold))
                            .foregroundStyle(IronlineTheme.textPrimary)
                    }

                    if !exercise.secondaryMuscles.isEmpty {
                        HStack {
                            Text("Secondary")
                                .foregroundStyle(IronlineTheme.textSecondary)
                            Spacer()
                            Text(exercise.secondaryMuscles.map(\.rawValue).joined(separator: ", "))
                                .font(.subheadline)
                                .foregroundStyle(IronlineTheme.textPrimary)
                                .multilineTextAlignment(.trailing)
                        }
                    }
                }
                .listRowBackground(IronlineTheme.surface)
                .listRowSeparatorTint(IronlineTheme.hairline)

                Section {
                    if exercise.instructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text("No instructions added yet.")
                            .font(.subheadline)
                            .foregroundStyle(IronlineTheme.textTertiary)
                    } else {
                        Text(exercise.instructions)
                            .font(.body)
                            .foregroundStyle(IronlineTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } header: {
                    Text("Instructions")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(IronlineTheme.textSecondary)
                        .textCase(nil)
                }
                .listRowBackground(IronlineTheme.surface)

                if exercise.isCustom {
                    Section {
                        if let onEdit {
                            Button {
                                HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                                onEdit()
                            } label: {
                                Label("Edit custom exercise", systemImage: "pencil")
                                    .foregroundStyle(IronlineTheme.textPrimary)
                            }
                        }

                        if let onDelete {
                            Button(role: .destructive) {
                                HapticsManager.shared.destructive(enabled: hapticsEnabled)
                                onDelete()
                            } label: {
                                Label("Delete custom exercise", systemImage: "trash")
                                    .foregroundStyle(IronlineTheme.danger)
                            }
                        }
                    }
                    .listRowBackground(IronlineTheme.surface)
                    .listRowSeparatorTint(IronlineTheme.hairline)
                }
            }
            #if os(iOS)
            .listStyle(.insetGrouped)
            #endif
            .scrollContentBackground(.hidden)
        }
        .navigationTitle("Details")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
                    .tint(IronlineTheme.accent)
            }
        }
    }
}

// MARK: - Create / Edit Custom Exercise Sheet

struct CreateEditExerciseSheet: View {
    let existingExercise: Exercise?
    let hapticsEnabled: Bool
    let onSaved: (Exercise) -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var primaryMuscle: MuscleGroup
    @State private var secondaryMuscles: Set<MuscleGroup>
    @State private var equipment: Equipment
    @State private var defaultRestSeconds: Int
    @State private var instructions: String
    @State private var showNameError = false

    private let restPresets = [30, 60, 90, 120, 150, 180]

    init(
        existingExercise: Exercise?,
        hapticsEnabled: Bool,
        onSaved: @escaping (Exercise) -> Void
    ) {
        self.existingExercise = existingExercise
        self.hapticsEnabled = hapticsEnabled
        self.onSaved = onSaved

        _name = State(initialValue: existingExercise?.name ?? "")
        _primaryMuscle = State(initialValue: existingExercise?.muscleGroup ?? .chest)
        _secondaryMuscles = State(initialValue: Set(existingExercise?.secondaryMuscles ?? []))
        _equipment = State(initialValue: existingExercise?.equipment ?? .dumbbell)
        _defaultRestSeconds = State(initialValue: existingExercise?.defaultRestSeconds ?? 90)
        _instructions = State(initialValue: existingExercise?.instructions ?? "")
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        ZStack {
            IronlineTheme.background.ignoresSafeArea()

            Form {
                Section {
                    TextField("Exercise name (e.g., Cable Lateral Raise)", text: $name)
                        .foregroundStyle(IronlineTheme.textPrimary)
                        .onChange(of: name) { _, _ in
                            if showNameError && !trimmedName.isEmpty {
                                showNameError = false
                            }
                        }

                    if showNameError {
                        Text("Please enter an exercise name.")
                            .font(.caption)
                            .foregroundStyle(IronlineTheme.danger)
                    }

                    Picker("Primary muscle", selection: $primaryMuscle) {
                        ForEach(MuscleGroup.allCases) { muscle in
                            Text(muscle.rawValue).tag(muscle)
                        }
                    }
                    .onChange(of: primaryMuscle) { _, newValue in
                        secondaryMuscles.remove(newValue)
                    }

                    Picker("Equipment", selection: $equipment) {
                        ForEach(Equipment.allCases) { item in
                            Text(item.rawValue).tag(item)
                        }
                    }
                } header: {
                    Text("Basics")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(IronlineTheme.textSecondary)
                        .textCase(nil)
                }
                .listRowBackground(IronlineTheme.surface)
                .listRowSeparatorTint(IronlineTheme.hairline)

                Section {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 92), spacing: 8)],
                        alignment: .leading,
                        spacing: 8
                    ) {
                        ForEach(MuscleGroup.allCases.filter { $0 != primaryMuscle }) { muscle in
                            let selected = secondaryMuscles.contains(muscle)
                            Button {
                                HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                                if selected {
                                    secondaryMuscles.remove(muscle)
                                } else {
                                    secondaryMuscles.insert(muscle)
                                }
                            } label: {
                                Text(muscle.rawValue)
                                    .font(IronlineTheme.captionLabel)
                                    .foregroundStyle(selected ? IronlineTheme.accentInk : IronlineTheme.textSecondary)
                                    .frame(maxWidth: .infinity, minHeight: 34)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(selected ? IronlineTheme.accentFill : IronlineTheme.surfaceElevated)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text("Secondary muscles (optional)")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(IronlineTheme.textSecondary)
                        .textCase(nil)
                }
                .listRowBackground(IronlineTheme.surface)

                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(restPresets, id: \.self) { seconds in
                                let selected = defaultRestSeconds == seconds
                                Button {
                                    HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                                    defaultRestSeconds = seconds
                                } label: {
                                    Text(UnitConverter.formatDuration(seconds))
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
                        .padding(.vertical, 2)
                    }

                    Stepper(
                        "Rest: \(UnitConverter.formatDuration(defaultRestSeconds))",
                        value: $defaultRestSeconds,
                        in: 0...600,
                        step: 15
                    )
                    .font(IronlineTheme.tabularBody(.medium))
                } header: {
                    Text("Default rest")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(IronlineTheme.textSecondary)
                        .textCase(nil)
                }
                .listRowBackground(IronlineTheme.surface)
                .listRowSeparatorTint(IronlineTheme.hairline)

                Section {
                    TextField("Instructions or setup cues (optional)", text: $instructions, axis: .vertical)
                        .lineLimit(3...6)
                        .foregroundStyle(IronlineTheme.textPrimary)
                } header: {
                    Text("Instructions")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(IronlineTheme.textSecondary)
                        .textCase(nil)
                }
                .listRowBackground(IronlineTheme.surface)
            }
            .scrollContentBackground(.hidden)
        }
        .navigationTitle(existingExercise == nil ? "New custom exercise" : "Edit exercise")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                    dismiss()
                }
                .foregroundStyle(IronlineTheme.textSecondary)
            }

            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    save()
                }
                .fontWeight(.bold)
                .tint(IronlineTheme.accent)
            }
        }
    }

    private func save() {
        guard !trimmedName.isEmpty else {
            showNameError = true
            return
        }

        HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
        let orderedSecondary = MuscleGroup.allCases.filter {
            secondaryMuscles.contains($0) && $0 != primaryMuscle
        }
        let cleanedInstructions = instructions.trimmingCharacters(in: .whitespacesAndNewlines)

        if let existing = existingExercise {
            existing.name = trimmedName
            existing.muscleGroup = primaryMuscle
            existing.secondaryMuscles = orderedSecondary
            existing.equipment = equipment
            existing.defaultRestSeconds = max(0, defaultRestSeconds)
            existing.instructions = cleanedInstructions
            WorkoutSessionService.saveContext(modelContext)
            onSaved(existing)
        } else {
            let newExercise = Exercise(
                name: trimmedName,
                muscleGroup: primaryMuscle,
                secondaryMuscles: orderedSecondary,
                equipment: equipment,
                instructions: cleanedInstructions,
                defaultRestSeconds: max(0, defaultRestSeconds),
                isCustom: true
            )
            modelContext.insert(newExercise)
            WorkoutSessionService.saveContext(modelContext)
            onSaved(newExercise)
        }

        dismiss()
    }
}
