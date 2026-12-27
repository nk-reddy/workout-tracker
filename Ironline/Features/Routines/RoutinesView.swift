import SwiftData
import SwiftUI

public struct RoutinesView: View {
    public var onStartWorkout: (WorkoutDay) -> Void

    @Environment(\.modelContext) private var modelContext
    @Query(sort: \WorkoutSplit.sortOrder) private var splits: [WorkoutSplit]
    @Query(filter: #Predicate<Exercise> { !$0.isArchived }) private var activeExercises: [Exercise]
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var allSessions: [WorkoutSession]
    @Query private var preferencesList: [AppPreferences]

    @State private var showingCreateSplitSheet = false
    @State private var splitPendingDelete: WorkoutSplit?
    @State private var selectedDayForEditor: WorkoutDay?

    public init(onStartWorkout: @escaping (WorkoutDay) -> Void = { _ in }) {
        self.onStartWorkout = onStartWorkout
    }

    private var hapticsEnabled: Bool {
        preferencesList.first?.hapticsEnabled ?? true
    }

    private var completedSessions: [WorkoutSession] {
        allSessions.filter { $0.status == .completed }
    }

    private var nextUpDayID: UUID? {
        WorkoutSessionService.nextRotationWorkoutDay(
            from: splits,
            history: completedSessions
        )?.id
    }

    private var activeSplits: [WorkoutSplit] {
        splits.filter(\.isActive)
    }

    private var otherSplits: [WorkoutSplit] {
        splits.filter { !$0.isActive }
    }

    public var body: some View {
        ZStack {
            IronlineTheme.background.ignoresSafeArea()

            List {
                if splits.isEmpty {
                    Section {
                        EmptyStateView(
                            icon: "list.bullet.rectangle.portrait",
                            title: "No splits yet",
                            message: "Create a rotation like Push / Pull / Legs or Upper / Lower to start training.",
                            actionTitle: "Create Split",
                            actionIcon: "plus",
                            action: {
                                HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                                showingCreateSplitSheet = true
                            }
                        )
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    }
                } else {
                    ForEach(activeSplits) { split in
                        activeSplitSection(split)
                    }

                    if !otherSplits.isEmpty {
                        Section {
                            ForEach(otherSplits) { split in
                                otherSplitRow(split)
                                    .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                        Button {
                                            activateSplit(split)
                                        } label: {
                                            Label("Activate", systemImage: "checkmark.circle")
                                        }
                                        .tint(IronlineTheme.accent)
                                    }
                                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                        Button(role: .destructive) {
                                            HapticsManager.shared.destructive(enabled: hapticsEnabled)
                                            splitPendingDelete = split
                                        } label: {
                                            Label("Delete", systemImage: "trash")
                                        }

                                        Button {
                                            HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                                            _ = WorkoutSessionService.duplicateSplit(split, context: modelContext)
                                        } label: {
                                            Label("Duplicate", systemImage: "doc.on.doc")
                                        }
                                        .tint(IronlineTheme.info)
                                    }
                                    .contextMenu {
                                        Button {
                                            activateSplit(split)
                                        } label: {
                                            Label("Set as Active Rotation", systemImage: "checkmark.circle")
                                        }

                                        Button {
                                            HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                                            _ = WorkoutSessionService.duplicateSplit(split, context: modelContext)
                                        } label: {
                                            Label("Duplicate Split", systemImage: "doc.on.doc")
                                        }

                                        Divider()

                                        Button(role: .destructive) {
                                            HapticsManager.shared.destructive(enabled: hapticsEnabled)
                                            splitPendingDelete = split
                                        } label: {
                                            Label("Delete Split", systemImage: "trash")
                                        }
                                    }
                            }
                        } header: {
                            Text("Other Splits")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(IronlineTheme.textSecondary)
                        }
                    }
                }

                // Single compact row to Exercise Library
                Section {
                    NavigationLink {
                        ExerciseLibraryView(mode: .browse, hapticsEnabled: hapticsEnabled)
                    } label: {
                        HStack(spacing: IronlineTheme.spacingM) {
                            Image(systemName: "books.vertical")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(IronlineTheme.textSecondary)
                                .frame(width: 24)

                            Text("Exercise Library")
                                .font(.body.weight(.medium))
                                .foregroundStyle(IronlineTheme.textPrimary)

                            Spacer()

                            Text("\(activeExercises.count)")
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(IronlineTheme.textTertiary)
                        }
                        .frame(minHeight: 36)
                    }
                }
                .listRowBackground(IronlineTheme.surface)
                .listRowSeparatorTint(IronlineTheme.hairline)
            }
            #if os(iOS)
            .listStyle(.insetGrouped)
            #endif
            .scrollContentBackground(.hidden)
            .contentMargins(.bottom, 88, for: .scrollContent)
        }
        .navigationTitle("Routines")
        .navigationDestination(item: $selectedDayForEditor) { day in
            RoutineDayEditorView(day: day, onStartWorkout: onStartWorkout)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                    showingCreateSplitSheet = true
                } label: {
                    Label("New Split", systemImage: "plus")
                }
                .tint(IronlineTheme.accent)
                .accessibilityLabel("Create new workout split")
                .accessibilityIdentifier("routines.createSplit")
            }
        }
        .sheet(isPresented: $showingCreateSplitSheet) {
            NavigationStack {
                SplitFormSheet(
                    title: "New Split",
                    hapticsEnabled: hapticsEnabled
                ) { name, description, isActive in
                    createSplit(name: name, description: description, isActive: isActive)
                }
            }
            .presentationDetents([.medium, .large])
        }
        .confirmationDialog(
            "Delete Split?",
            isPresented: Binding(
                get: { splitPendingDelete != nil },
                set: { if !$0 { splitPendingDelete = nil } }
            ),
            titleVisibility: .visible,
            presenting: splitPendingDelete
        ) { split in
            Button("Delete \"\(split.name)\"", role: .destructive) {
                deleteSplit(split)
            }
            Button("Cancel", role: .cancel) {
                splitPendingDelete = nil
            }
        } message: { _ in
            Text("Deleting this split removes its routine templates. Past completed workouts stay intact.")
        }
    }

    // MARK: - Sections & Rows

    private func activeSplitSection(_ split: WorkoutSplit) -> some View {
        let days = split.sortedDays
        let upNextID = nextUpDayID

        return Section {
            if days.isEmpty {
                NavigationLink {
                    SplitDetailView(split: split, onStartWorkout: onStartWorkout)
                } label: {
                    HStack(spacing: IronlineTheme.spacingS) {
                        Image(systemName: "plus.circle")
                            .foregroundStyle(IronlineTheme.accent)
                        Text("Add routine days")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(IronlineTheme.textSecondary)
                    }
                    .frame(minHeight: 36)
                }
                .listRowBackground(IronlineTheme.surface)
                .listRowSeparatorTint(IronlineTheme.hairline)
            } else {
                ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                    rotationDayRow(day, position: index + 1, isUpNext: day.id == upNextID)
                        .listRowBackground(IronlineTheme.surface)
                        .listRowSeparatorTint(IronlineTheme.hairline)
                        .swipeActions(edge: .leading, allowsFullSwipe: true) {
                            Button {
                                HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                                onStartWorkout(day)
                            } label: {
                                Label("Start", systemImage: "play.fill")
                            }
                            .tint(IronlineTheme.accent)
                        }
                        .contextMenu {
                            Button {
                                HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                                onStartWorkout(day)
                            } label: {
                                Label("Start Workout", systemImage: "play.fill")
                            }

                            Button {
                                selectedDayForEditor = day
                            } label: {
                                Label("Edit Routine", systemImage: "pencil")
                            }
                        }
                }
            }
        } header: {
            HStack(alignment: .center, spacing: IronlineTheme.spacingS) {
                Text(split.name)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(IronlineTheme.textSecondary)
                    .lineLimit(1)

                Spacer(minLength: IronlineTheme.spacingS)

                NavigationLink {
                    SplitDetailView(split: split, onStartWorkout: onStartWorkout)
                } label: {
                    Text("Edit Split")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(IronlineTheme.accent)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .textCase(nil)
            }
        }
    }

    private func rotationDayRow(_ day: WorkoutDay, position: Int, isUpNext: Bool) -> some View {
        let exerciseCount = day.routineExercises.count
        let setCount = day.routineExercises.reduce(0) { $0 + $1.targetSets }

        return HStack(spacing: IronlineTheme.spacingM) {
            Text("\(position)")
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(isUpNext ? IronlineTheme.accent : IronlineTheme.textTertiary)
                .frame(width: 20, alignment: .center)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(day.name)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(IronlineTheme.textPrimary)
                        .lineLimit(1)

                    if isUpNext {
                        Circle()
                            .fill(IronlineTheme.accentFill)
                            .frame(width: 6, height: 6)
                            .accessibilityHidden(true)

                        Text("Up Next")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(IronlineTheme.accent)
                    }
                }

                Text("\(exerciseCount) ex · \(setCount) \(setCount == 1 ? "set" : "sets")")
                    .font(.caption)
                    .foregroundStyle(IronlineTheme.textSecondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                onStartWorkout(day)
            } label: {
                ZStack {
                    Circle()
                        .fill(isUpNext ? IronlineTheme.accentFill : IronlineTheme.surfaceElevated)
                        .frame(width: 34, height: 34)
                    Image(systemName: "play.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(isUpNext ? IronlineTheme.accentInk : IronlineTheme.textPrimary)
                        .offset(x: 1)
                }
                .frame(width: IronlineTheme.minTouchTarget, height: IronlineTheme.minTouchTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Start \(day.name)")
        }
        .contentShape(Rectangle())
        .onTapGesture {
            HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
            selectedDayForEditor = day
        }
        .padding(.vertical, 2)
    }

    private func otherSplitRow(_ split: WorkoutSplit) -> some View {
        let dayCount = split.days.count
        let exerciseCount = split.days.reduce(0) { $0 + $1.routineExercises.count }

        return NavigationLink {
            SplitDetailView(split: split, onStartWorkout: onStartWorkout)
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(split.name)
                    .font(.body.weight(.medium))
                    .foregroundStyle(IronlineTheme.textPrimary)
                    .lineLimit(1)

                Text("\(dayCount) \(dayCount == 1 ? "day" : "days") · \(exerciseCount) ex")
                    .font(.caption)
                    .foregroundStyle(IronlineTheme.textSecondary)
            }
            .padding(.vertical, 2)
        }
        .listRowBackground(IronlineTheme.surface)
        .listRowSeparatorTint(IronlineTheme.hairline)
    }

    // MARK: - Actions

    private func createSplit(name: String, description: String, isActive: Bool) {
        if isActive {
            for existing in splits where existing.isActive {
                existing.isActive = false
                existing.updatedAt = Date()
            }
        }
        let nextOrder = (splits.map(\.sortOrder).max() ?? -1) + 1
        let split = WorkoutSplit(
            name: name,
            splitDescription: description,
            isActive: isActive,
            sortOrder: nextOrder
        )
        modelContext.insert(split)
        WorkoutSessionService.saveContext(modelContext)
    }

    private func activateSplit(_ split: WorkoutSplit) {
        HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
        for existing in splits {
            let shouldBeActive = existing.id == split.id
            if existing.isActive != shouldBeActive {
                existing.isActive = shouldBeActive
                existing.updatedAt = Date()
            }
        }
        WorkoutSessionService.saveContext(modelContext)
    }

    private func deleteSplit(_ split: WorkoutSplit) {
        HapticsManager.shared.destructive(enabled: hapticsEnabled)
        modelContext.delete(split)
        WorkoutSessionService.saveContext(modelContext)
        splitPendingDelete = nil
    }
}
