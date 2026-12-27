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

    @State private var showingCreateSheet = false
    @State private var editingExercise: Exercise?
    @State private var viewingExercise: Exercise?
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

    private var customCount: Int {
        exercises.filter(\.isCustom).count
    }

    private var hasActiveFilters: Bool {
        selectedMuscle != nil || selectedEquipment != nil || customOnly || !trimmedSearch.isEmpty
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
                searchAndFilterHeader

                if filteredExercises.isEmpty {
                    Spacer()
                    emptyState
                        .padding(.horizontal, IronlineTheme.spacingL)
                    Spacer()
                } else {
                    List {
                        Section {
                            ForEach(filteredExercises) { exercise in
                                exerciseRow(exercise)
                                    .listRowBackground(IronlineTheme.background)
                                    .listRowSeparatorTint(IronlineTheme.border.opacity(0.6))
                                    .listRowInsets(EdgeInsets(
                                        top: 6,
                                        leading: IronlineTheme.spacingL,
                                        bottom: 6,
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
                                            Label("View Details", systemImage: "info.circle")
                                        }

                                        if exercise.isCustom {
                                            Button {
                                                editingExercise = exercise
                                            } label: {
                                                Label("Edit Exercise", systemImage: "pencil")
                                            }

                                            Button(role: .destructive) {
                                                exercisePendingDelete = exercise
                                            } label: {
                                                Label("Delete Exercise", systemImage: "trash")
                                            }
                                        }
                                    }
                            }
                        } header: {
                            HStack {
                                Text(resultsHeaderText)
                                    .font(IronlineTheme.captionLabel)
                                    .foregroundStyle(IronlineTheme.textSecondary)
                                Spacer()
                                if mode.isMultiSelect && !selectedExerciseIDs.isEmpty {
                                    Button("Clear Selection") {
                                        HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                                        selectedExerciseIDs.removeAll()
                                    }
                                    .font(IronlineTheme.captionLabel)
                                    .foregroundStyle(IronlineTheme.accent)
                                }
                            }
                            .textCase(nil)
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .contentMargins(.bottom, mode.isMultiSelect ? 96 : 24, for: .scrollContent)
                }
            }

            if mode.isMultiSelect {
                multiSelectFooter
            }
        }
        .navigationTitle(mode.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(mode.isPicker ? .inline : .large)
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
        .sheet(item: $viewingExercise) { exercise in
            NavigationStack {
                ExerciseDetailSheet(
                    exercise: exercise,
                    hapticsEnabled: hapticsEnabled,
                    onEdit: exercise.isCustom ? {
                        viewingExercise = nil
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                            editingExercise = exercise
                        }
                    } : nil,
                    onDelete: exercise.isCustom ? {
                        viewingExercise = nil
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                            exercisePendingDelete = exercise
                        }
                    } : nil
                )
            }
            .presentationDetents([.medium, .large])
        }
        .confirmationDialog(
            "Delete Custom Exercise?",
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

    private var resultsHeaderText: String {
        let count = filteredExercises.count
        let noun = count == 1 ? "exercise" : "exercises"
        if mode.isMultiSelect && !selectedExerciseIDs.isEmpty {
            return "\(count) \(noun) • \(selectedExerciseIDs.count) selected"
        }
        return "\(count) \(noun)"
    }

    private var searchAndFilterHeader: some View {
        VStack(spacing: IronlineTheme.spacingS) {
            HStack(spacing: IronlineTheme.spacingS) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(IronlineTheme.textTertiary)

                TextField("Search exercises, muscles, equipment", text: $searchText)
                    .foregroundStyle(IronlineTheme.textPrimary)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif

                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                        HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(IronlineTheme.textTertiary)
                    }
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: IronlineTheme.minTouchTarget)
            .background(
                RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall, style: .continuous)
                    .fill(IronlineTheme.surfaceInput)
            )
            .overlay(
                RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall, style: .continuous)
                    .stroke(IronlineTheme.border, lineWidth: 1)
            )
            .padding(.horizontal, IronlineTheme.spacingL)
            .padding(.top, IronlineTheme.spacingS)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: IronlineTheme.spacingS) {
                    if hasActiveFilters {
                        Button {
                            HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                            searchText = ""
                            selectedMuscle = nil
                            selectedEquipment = nil
                            customOnly = false
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "xmark")
                                    .font(.system(size: 11, weight: .bold))
                                Text("Clear")
                                    .font(IronlineTheme.captionLabel)
                            }
                            .foregroundStyle(IronlineTheme.danger)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 34)
                            .background(
                                Capsule()
                                    .fill(IronlineTheme.dangerSoft)
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                        customOnly.toggle()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "star.fill")
                                .font(.system(size: 10, weight: .bold))
                            Text("Custom (\(customCount))")
                                .font(IronlineTheme.captionLabel)
                        }
                        .foregroundStyle(customOnly ? IronlineTheme.accentInk : IronlineTheme.textPrimary)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 34)
                        .background(
                            Capsule()
                                .fill(customOnly ? IronlineTheme.accentFill : IronlineTheme.surfaceElevated)
                        )
                        .overlay(
                            Capsule()
                                .stroke(customOnly ? Color.clear : IronlineTheme.border, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)

                    ForEach(MuscleGroup.allCases) { muscle in
                        let isSelected = selectedMuscle == muscle
                        Button {
                            HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                            selectedMuscle = isSelected ? nil : muscle
                        } label: {
                            Text(muscle.rawValue)
                                .font(IronlineTheme.captionLabel)
                                .foregroundStyle(isSelected ? IronlineTheme.accentInk : IronlineTheme.textSecondary)
                                .padding(.horizontal, 12)
                                .frame(minHeight: 34)
                                .background(
                                    Capsule()
                                        .fill(isSelected ? IronlineTheme.accentFill : IronlineTheme.surfaceElevated)
                                )
                                .overlay(
                                    Capsule()
                                        .stroke(isSelected ? Color.clear : IronlineTheme.border, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, IronlineTheme.spacingL)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: IronlineTheme.spacingS) {
                    ForEach(Equipment.allCases) { equipment in
                        let isSelected = selectedEquipment == equipment
                        Button {
                            HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                            selectedEquipment = isSelected ? nil : equipment
                        } label: {
                            Text(equipment.rawValue)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(isSelected ? IronlineTheme.background : IronlineTheme.textSecondary)
                                .padding(.horizontal, 10)
                                .frame(minHeight: 30)
                                .background(
                                    Capsule()
                                        .fill(isSelected ? IronlineTheme.info : IronlineTheme.surface)
                                )
                                .overlay(
                                    Capsule()
                                        .stroke(isSelected ? Color.clear : IronlineTheme.border, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, IronlineTheme.spacingL)
            }
            .padding(.bottom, IronlineTheme.spacingS)

            Divider()
                .overlay(IronlineTheme.border.opacity(0.6))
        }
        .background(IronlineTheme.background)
    }

    private func exerciseRow(_ exercise: Exercise) -> some View {
        let isSelected = selectedExerciseIDs.contains(exercise.id)
        return Button {
            handleTap(on: exercise)
        } label: {
            HStack(spacing: IronlineTheme.spacingM) {
                ZStack {
                    RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall, style: .continuous)
                        .fill(isSelected ? IronlineTheme.accentSoft : IronlineTheme.surfaceElevated)
                        .frame(width: 44, height: 44)
                    Image(systemName: exercise.muscleGroup.iconName)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(isSelected ? IronlineTheme.accent : IronlineTheme.textSecondary)
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(exercise.name)
                            .font(IronlineTheme.cardTitle)
                            .foregroundStyle(IronlineTheme.textPrimary)
                            .multilineTextAlignment(.leading)
                            .lineLimit(2)

                        if exercise.isCustom {
                            InlineBadge(text: "Custom", color: IronlineTheme.accent)
                        }
                    }

                    HStack(spacing: 6) {
                        Text(exercise.muscleGroup.rawValue)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(IronlineTheme.textSecondary)
                        Text("•")
                            .foregroundStyle(IronlineTheme.textTertiary)
                        Text(exercise.equipment.rawValue)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(IronlineTheme.textSecondary)
                        if exercise.defaultRestSeconds > 0 {
                            Text("•")
                                .foregroundStyle(IronlineTheme.textTertiary)
                            Text(UnitConverter.formatDuration(exercise.defaultRestSeconds))
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(IronlineTheme.textTertiary)
                        }
                    }
                    .lineLimit(1)

                    if !exercise.secondaryMuscles.isEmpty {
                        Text("Secondary: \(exercise.secondaryMuscles.map(\.shortName).joined(separator: ", "))")
                            .font(.system(size: 11, weight: .regular))
                            .foregroundStyle(IronlineTheme.textTertiary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 8)

                trailingAccessory(isSelected: isSelected)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium, style: .continuous)
                    .fill(isSelected ? IronlineTheme.accentSoft.opacity(0.65) : IronlineTheme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium, style: .continuous)
                    .stroke(isSelected ? IronlineTheme.accent.opacity(0.75) : IronlineTheme.border, lineWidth: 1)
            )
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
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(IronlineTheme.textTertiary)
        case .pickSingle:
            Image(systemName: "plus.circle.fill")
                .font(.system(size: 24))
                .foregroundStyle(IronlineTheme.accent)
        case .pickMultiple:
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(isSelected ? IronlineTheme.accent : IronlineTheme.borderStrong)
        }
    }

    private var multiSelectFooter: some View {
        VStack(spacing: 0) {
            Divider().overlay(IronlineTheme.border)
            HStack {
                PrimaryActionButton(
                    title: selectedExerciseIDs.isEmpty
                        ? "Select Exercises"
                        : "Add \(selectedExerciseIDs.count) \(selectedExerciseIDs.count == 1 ? "Exercise" : "Exercises")",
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

    private var emptyState: some View {
        EmptyStateView(
            icon: "dumbbell",
            title: hasActiveFilters ? "No matching exercises" : "No exercises yet",
            message: hasActiveFilters
                ? "Try clearing your search or filters, or create a custom exercise."
                : "Create your first custom exercise to start building routines.",
            actionTitle: hasActiveFilters ? "Clear Filters" : "New Custom Exercise",
            action: {
                HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                if hasActiveFilters {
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

            ScrollView {
                VStack(alignment: .leading, spacing: IronlineTheme.spacingL) {
                    CardContainer {
                        VStack(alignment: .leading, spacing: IronlineTheme.spacingM) {
                            HStack(spacing: IronlineTheme.spacingM) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall, style: .continuous)
                                        .fill(IronlineTheme.accentSoft)
                                        .frame(width: 52, height: 52)
                                    Image(systemName: exercise.muscleGroup.iconName)
                                        .font(.system(size: 22, weight: .semibold))
                                        .foregroundStyle(IronlineTheme.accent)
                                }

                                VStack(alignment: .leading, spacing: 4) {
                                    Text(exercise.name)
                                        .font(IronlineTheme.sectionTitle)
                                        .foregroundStyle(IronlineTheme.textPrimary)
                                    HStack(spacing: 6) {
                                        InlineBadge(text: exercise.muscleGroup.rawValue, color: IronlineTheme.accent)
                                        InlineBadge(text: exercise.equipment.rawValue, color: IronlineTheme.info)
                                        if exercise.isCustom {
                                            InlineBadge(text: "Custom", color: IronlineTheme.warning)
                                        }
                                    }
                                }
                            }

                            Divider().overlay(IronlineTheme.border)

                            HStack {
                                Label("Default Rest", systemImage: "timer")
                                    .font(.subheadline)
                                    .foregroundStyle(IronlineTheme.textSecondary)
                                Spacer()
                                Text(UnitConverter.formatDuration(exercise.defaultRestSeconds))
                                    .font(IronlineTheme.tabularBody(.semibold))
                                    .foregroundStyle(IronlineTheme.textPrimary)
                            }

                            if !exercise.secondaryMuscles.isEmpty {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("Secondary Muscles")
                                        .font(IronlineTheme.captionLabel)
                                        .foregroundStyle(IronlineTheme.textSecondary)
                                    ScrollView(.horizontal, showsIndicators: false) {
                                        HStack(spacing: 6) {
                                            ForEach(exercise.secondaryMuscles) { muscle in
                                                ChipTag(text: muscle.rawValue)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    CardContainer {
                        VStack(alignment: .leading, spacing: IronlineTheme.spacingS) {
                            Text("Instructions & Notes")
                                .font(IronlineTheme.cardTitle)
                                .foregroundStyle(IronlineTheme.textPrimary)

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
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    if exercise.isCustom {
                        VStack(spacing: IronlineTheme.spacingS) {
                            if let onEdit {
                                SecondaryActionButton(title: "Edit Custom Exercise", icon: "pencil") {
                                    HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                                    onEdit()
                                }
                            }
                            if let onDelete {
                                Button(role: .destructive) {
                                    HapticsManager.shared.destructive(enabled: hapticsEnabled)
                                    onDelete()
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: "trash")
                                        Text("Delete Custom Exercise")
                                            .fontWeight(.semibold)
                                    }
                                    .foregroundStyle(IronlineTheme.danger)
                                    .frame(maxWidth: .infinity, minHeight: IronlineTheme.minTouchTarget)
                                    .background(
                                        RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium, style: .continuous)
                                            .fill(IronlineTheme.dangerSoft)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(IronlineTheme.spacingL)
            }
        }
        .navigationTitle("Exercise Details")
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

                    Picker("Primary Muscle", selection: $primaryMuscle) {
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
                }
                .listRowBackground(IronlineTheme.surface)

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
                                    .frame(maxWidth: .infinity, minHeight: 36)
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
                    Text("Secondary Muscles (Optional)")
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
                        "Rest: \(UnitConverter.formatDuration(defaultRestSeconds))",
                        value: $defaultRestSeconds,
                        in: 0...600,
                        step: 15
                    )
                    .font(IronlineTheme.tabularBody(.medium))
                } header: {
                    Text("Default Rest Timer")
                }
                .listRowBackground(IronlineTheme.surface)

                Section {
                    TextEditor(text: $instructions)
                        .frame(minHeight: 110)
                        .foregroundStyle(IronlineTheme.textPrimary)
                } header: {
                    Text("Instructions / Setup Cues")
                }
                .listRowBackground(IronlineTheme.surface)
            }
            .scrollContentBackground(.hidden)
        }
        .navigationTitle(existingExercise == nil ? "New Custom Exercise" : "Edit Exercise")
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
