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
        let explicit = splits.filter(\.isActive)
        if !explicit.isEmpty {
            return explicit
        }
        if let fallback = splits
            .filter({ !$0.sortedDays.isEmpty })
            .sorted(by: { lhs, rhs in
                if lhs.sortOrder != rhs.sortOrder { return lhs.sortOrder < rhs.sortOrder }
                return lhs.createdAt < rhs.createdAt
            })
            .first {
            return [fallback]
        }
        return []
    }

    private var otherSplits: [WorkoutSplit] {
        let activeIDs = Set(activeSplits.map(\.id))
        return splits.filter { !activeIDs.contains($0.id) }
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
                            actionTitle: "Create split",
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
                                            Label("Set as active rotation", systemImage: "checkmark.circle")
                                        }

                                        Button {
                                            HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                                            _ = WorkoutSessionService.duplicateSplit(split, context: modelContext)
                                        } label: {
                                            Label("Duplicate split", systemImage: "doc.on.doc")
                                        }

                                        Divider()

                                        Button(role: .destructive) {
                                            HapticsManager.shared.destructive(enabled: hapticsEnabled)
                                            splitPendingDelete = split
                                        } label: {
                                            Label("Delete split", systemImage: "trash")
                                        }
                                    }
                            }
                        } header: {
                            Text("Other splits")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(IronlineTheme.textSecondary)
                                .textCase(nil)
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
            .contentMargins(.bottom, 104, for: .scrollContent)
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
                    Label("New split", systemImage: "plus")
                }
                .tint(IronlineTheme.accent)
                .accessibilityLabel("Create new workout split")
                .accessibilityIdentifier("routines.createSplit")
            }
        }
        .sheet(isPresented: $showingCreateSplitSheet) {
            NavigationStack {
                SplitFormSheet(
                    title: "New split",
                    hapticsEnabled: hapticsEnabled
                ) { name, description, isActive in
                    createSplit(name: name, description: description, isActive: isActive)
                }
            }
            .presentationDetents([.medium, .large])
        }
        .confirmationDialog(
            "Delete split?",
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
                        Text("Add routines")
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
                                Label("Start workout", systemImage: "play.fill")
                            }

                            Button {
                                selectedDayForEditor = day
                            } label: {
                                Label("Edit routine", systemImage: "pencil")
                            }
                        }
                }
            }
        } header: {
            HStack(alignment: .center, spacing: IronlineTheme.spacingS) {
                Text(split.name)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(IronlineTheme.textSecondary)
                    .lineLimit(1)
                    .textCase(nil)

                Spacer(minLength: IronlineTheme.spacingS)

                NavigationLink {
                    SplitDetailView(split: split, onStartWorkout: onStartWorkout)
                } label: {
                    Text("Edit split")
                        .font(.system(size: 14, weight: .medium))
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
        let exerciseLabel = exerciseCount == 1 ? "exercise" : "exercises"
        let setCount = day.routineExercises.reduce(0) { $0 + $1.targetSets }
        let setLabel = setCount == 1 ? "set" : "sets"
        let subtitle = isUpNext
            ? "Next · \(exerciseCount) \(exerciseLabel) · \(setCount) \(setLabel)"
            : "\(exerciseCount) \(exerciseLabel) · \(setCount) \(setLabel)"

        return HStack(spacing: IronlineTheme.spacingM) {
            Text("\(position)")
                .font(.subheadline.weight(isUpNext ? .semibold : .medium).monospacedDigit())
                .foregroundStyle(isUpNext ? IronlineTheme.accent : IronlineTheme.textTertiary)
                .frame(width: 20, alignment: .center)

            VStack(alignment: .leading, spacing: 3) {
                Text(day.name)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(IronlineTheme.textPrimary)
                    .lineLimit(1)

                Text(subtitle)
                    .font(.subheadline)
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
                        .frame(width: isUpNext ? 36 : 34, height: isUpNext ? 36 : 34)
                    Image(systemName: "play.fill")
                        .font(.system(size: isUpNext ? 12 : 11, weight: .semibold))
                        .foregroundStyle(isUpNext ? IronlineTheme.accentInk : IronlineTheme.textSecondary)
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
        .padding(.vertical, 3)
    }

    private func otherSplitRow(_ split: WorkoutSplit) -> some View {
        let routineCount = split.days.count
        let exerciseCount = split.days.reduce(0) { $0 + $1.routineExercises.count }
        let routineLabel = routineCount == 1 ? "routine" : "routines"
        let exerciseLabel = exerciseCount == 1 ? "exercise" : "exercises"

        return NavigationLink {
            SplitDetailView(split: split, onStartWorkout: onStartWorkout)
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(split.name)
                    .font(.body.weight(.medium))
                    .foregroundStyle(IronlineTheme.textPrimary)
                    .lineLimit(1)

                Text("\(routineCount) \(routineLabel) · \(exerciseCount) \(exerciseLabel)")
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
