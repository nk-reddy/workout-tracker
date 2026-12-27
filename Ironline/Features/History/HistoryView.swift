import SwiftUI
import SwiftData

public struct HistoryView: View {
    public enum DisplayMode: String, CaseIterable, Identifiable {
        case log = "Log"
        case calendar = "Calendar"
        case progress = "Progress"

        public var id: String { rawValue }
    }

    @Query private var completedSessions: [WorkoutSession]
    @Query private var preferencesList: [AppPreferences]

    @State private var displayMode: DisplayMode = .log
    @State private var searchText: String = ""
    @State private var isSearchPresented: Bool = false

    public init() {
        let completedRaw = SessionStatus.completed.rawValue
        _completedSessions = Query(
            filter: #Predicate<WorkoutSession> { $0.statusRaw == completedRaw },
            sort: \WorkoutSession.startedAt,
            order: .reverse
        )
    }

    private var preferences: AppPreferences {
        preferencesList.first ?? AppPreferences()
    }

    private var unit: WeightUnit {
        preferences.weightUnit
    }

    private var sortedCompletedSessions: [WorkoutSession] {
        completedSessions.sorted { sessionDate($0) > sessionDate($1) }
    }

    private var filteredSessions: [WorkoutSession] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return sortedCompletedSessions }

        return sortedCompletedSessions.filter { session in
            if session.name.lowercased().contains(query) { return true }
            if let split = session.sourceSplitNameSnapshot, split.lowercased().contains(query) { return true }
            if let day = session.sourceDayNameSnapshot, day.lowercased().contains(query) { return true }
            if session.notes.lowercased().contains(query) { return true }
            return session.exercises.contains { $0.exerciseNameSnapshot.lowercased().contains(query) }
        }
    }

    private var searchPrompt: String {
        switch displayMode {
        case .progress:
            return "Search exercises"
        case .log, .calendar:
            return "Search workouts or exercises"
        }
    }

    private struct MonthGroup: Identifiable {
        let id: String
        let title: String
        let sessions: [WorkoutSession]
    }

    private static let monthFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMMM yyyy"
        return formatter
    }()

    private var groupedSessions: [MonthGroup] {
        let calendar = Calendar.current

        var groups: [String: (title: String, sortDate: Date, sessions: [WorkoutSession])] = [:]

        for session in filteredSessions {
            let date = sessionDate(session)
            let components = calendar.dateComponents([.year, .month], from: date)
            let key = "\(components.year ?? 0)-\(components.month ?? 0)"
            let monthDate = calendar.date(from: components) ?? date

            if var existing = groups[key] {
                existing.sessions.append(session)
                groups[key] = existing
            } else {
                groups[key] = (
                    title: Self.monthFormatter.string(from: monthDate),
                    sortDate: monthDate,
                    sessions: [session]
                )
            }
        }

        return groups
            .sorted { $0.value.sortDate > $1.value.sortDate }
            .map { MonthGroup(id: $0.key, title: $0.value.title, sessions: $0.value.sessions) }
    }

    public var body: some View {
        Group {
            if sortedCompletedSessions.isEmpty {
                ScrollView {
                    EmptyStateView(
                        icon: "clock.arrow.circlepath",
                        title: "No Completed Workouts Yet",
                        message: "Finish your first workout to see your training log here."
                    )
                    .padding(.top, 56)
                }
            } else {
                VStack(spacing: 0) {
                    modePicker
                        .padding(.horizontal, IronlineTheme.spacingL)
                        .padding(.top, IronlineTheme.spacingS)
                        .padding(.bottom, IronlineTheme.spacingM)

                    switch displayMode {
                    case .log:
                        logContent
                    case .calendar:
                        ScrollView {
                            HistoryCalendarView(
                                sessions: filteredSessions,
                                unit: unit,
                                hapticsEnabled: preferences.hapticsEnabled
                            )
                            .padding(.bottom, 104)
                        }
                    case .progress:
                        IronlineProgressView(embedded: true, externalSearchText: $searchText)
                    }
                }
                .modifier(
                    OptionalSearchableModifier(
                        isEnabled: displayMode != .calendar && (isSearchPresented || !searchText.isEmpty),
                        text: $searchText,
                        isPresented: $isSearchPresented,
                        prompt: searchPrompt
                    )
                )
            }
        }
        .background(IronlineTheme.background.ignoresSafeArea())
        .navigationTitle("History")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            #if os(iOS)
            if !sortedCompletedSessions.isEmpty && displayMode != .calendar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                        isSearchPresented.toggle()
                    } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(searchText.isEmpty ? IronlineTheme.textPrimary : IronlineTheme.accent)
                    }
                    .accessibilityLabel("Search")
                    .accessibilityHint(displayMode == .progress ? "Search exercises" : "Search workouts or exercises")
                    .accessibilityIdentifier("history.search")
                }
            }
            #endif
        }
        .onChange(of: displayMode) { _, newMode in
            if newMode == .calendar {
                isSearchPresented = false
            }
            HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
        }
    }

    private var modePicker: some View {
        Picker("View", selection: $displayMode) {
            ForEach(DisplayMode.allCases) { mode in
                Text(mode.rawValue).tag(mode)
            }
        }
        .pickerStyle(.segmented)
    }

    private var logContent: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if filteredSessions.isEmpty {
                    EmptyStateView(
                        icon: "magnifyingglass",
                        title: "No Matching Workouts",
                        message: "No completed workouts match \"\(searchText)\". Try a different workout or exercise name.",
                        actionTitle: "Clear Search",
                        actionIcon: "xmark"
                    ) {
                        searchText = ""
                    }
                    .padding(.top, 40)
                } else {
                    ForEach(groupedSessions) { group in
                        Section {
                            ForEach(Array(group.sessions.enumerated()), id: \.element.id) { index, session in
                                NavigationLink {
                                    WorkoutDetailView(session: session)
                                } label: {
                                    HistoryWorkoutRow(session: session, unit: unit)
                                        .padding(.horizontal, IronlineTheme.spacingL)
                                }
                                .buttonStyle(.plain)

                                if index < group.sessions.count - 1 {
                                    HairlineDivider(leadingInset: IronlineTheme.spacingL)
                                }
                            }
                        } header: {
                            HStack(alignment: .firstTextBaseline) {
                                Text(group.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(IronlineTheme.textSecondary)
                                Spacer()
                                Text("\(group.sessions.count) \(group.sessions.count == 1 ? "workout" : "workouts")")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(IronlineTheme.textTertiary)
                            }
                            .padding(.horizontal, IronlineTheme.spacingL)
                            .padding(.top, IronlineTheme.spacingL)
                            .padding(.bottom, IronlineTheme.spacingS)
                            .background(IronlineTheme.background)
                        }

                        HairlineDivider()
                    }
                }
            }
            .padding(.bottom, 104)
        }
    }

    private func sessionDate(_ session: WorkoutSession) -> Date {
        session.finishedAt ?? session.startedAt
    }
}

private struct OptionalSearchableModifier: ViewModifier {
    let isEnabled: Bool
    @Binding var text: String
    @Binding var isPresented: Bool
    let prompt: String

    func body(content: Content) -> some View {
        #if os(iOS)
        if isEnabled {
            content.searchable(
                text: $text,
                isPresented: $isPresented,
                prompt: prompt
            )
        } else {
            content
        }
        #else
        if isEnabled {
            content.searchable(text: $text, prompt: prompt)
        } else {
            content
        }
        #endif
    }
}

struct HistoryWorkoutRow: View {
    let session: WorkoutSession
    let unit: WeightUnit

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE, MMM d · h:mm a"
        return formatter
    }()

    private var dateLabel: String {
        let date = session.finishedAt ?? session.startedAt
        return Self.dateFormatter.string(from: date)
    }

    private var prCount: Int {
        session.exercises.reduce(0) { partial, exercise in
            partial + exercise.sets.reduce(0) { $0 + $1.achievedPRTypes.count }
        }
    }

    private var exerciseAndSetSummary: String {
        let exerciseCount = session.exercises.filter { $0.completedSetCount > 0 }.count
        let setCount = session.completedSetCount
        let exerciseWord = exerciseCount == 1 ? "exercise" : "exercises"
        let setWord = setCount == 1 ? "set" : "sets"
        return "\(exerciseCount) \(exerciseWord) · \(setCount) \(setWord)"
    }

    private var volumeSummaryLabel: String {
        if session.totalVolumeKg > 0 {
            return UnitConverter.formatVolume(session.totalVolumeKg, unit: unit, compact: true)
        } else if session.completedSetCount > 0 {
            return "Bodyweight"
        } else {
            return "No sets logged"
        }
    }

    var body: some View {
        HStack(alignment: .center, spacing: IronlineTheme.spacingM) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(session.name.isEmpty ? "Workout" : session.name)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(IronlineTheme.textPrimary)
                        .lineLimit(1)

                    if prCount > 0 {
                        Image(systemName: "trophy.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(IronlineTheme.accent)
                            .accessibilityLabel("\(prCount) personal \(prCount == 1 ? "record" : "records")")
                    }
                }

                Text(dateLabel)
                    .font(.caption)
                    .foregroundStyle(IronlineTheme.textSecondary)
                    .lineLimit(1)

                Text(exerciseAndSetSummary)
                    .font(.caption)
                    .foregroundStyle(IronlineTheme.textTertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: IronlineTheme.spacingS)

            VStack(alignment: .trailing, spacing: 3) {
                Text(volumeSummaryLabel)
                    .font(IronlineTheme.tabularBody(.semibold))
                    .foregroundStyle(session.totalVolumeKg > 0 ? IronlineTheme.textPrimary : IronlineTheme.textSecondary)
                    .lineLimit(1)

                Text(UnitConverter.formatDuration(session.durationSeconds()))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(IronlineTheme.textTertiary)
                    .lineLimit(1)
            }

            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(IronlineTheme.textTertiary)
        }
        .padding(.vertical, IronlineTheme.spacingM)
        .contentShape(Rectangle())
    }
}
