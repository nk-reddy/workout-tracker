import SwiftUI
import SwiftData

public struct HistoryView: View {
    public enum DisplayMode: String, CaseIterable, Identifiable {
        case list = "List"
        case calendar = "Calendar"

        public var id: String { rawValue }
    }

    @Query private var completedSessions: [WorkoutSession]
    @Query private var preferencesList: [AppPreferences]

    @State private var displayMode: DisplayMode = .list
    @State private var searchText: String = ""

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

    private struct MonthGroup: Identifiable {
        let id: String
        let title: String
        let sessions: [WorkoutSession]
    }

    private var groupedSessions: [MonthGroup] {
        let calendar = Calendar.current
        let formatter = DateFormatter()
        formatter.dateFormat = "MMMM yyyy"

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
                    title: formatter.string(from: monthDate),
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
        NavigationStack {
            VStack(spacing: 0) {
                headerControls
                    .padding(.horizontal, IronlineTheme.spacingL)
                    .padding(.top, IronlineTheme.spacingS)
                    .padding(.bottom, IronlineTheme.spacingM)

                if sortedCompletedSessions.isEmpty {
                    ScrollView {
                        EmptyStateView(
                            icon: "clock.arrow.circlepath",
                            title: "No Completed Workouts Yet",
                            message: "Finish your first workout session to see your training log, calendar streaks, and detailed breakdowns here."
                        )
                        .padding(.top, 48)
                    }
                } else {
                    switch displayMode {
                    case .list:
                        listContent
                    case .calendar:
                        ScrollView {
                            HistoryCalendarView(
                                sessions: filteredSessions,
                                unit: unit,
                                hapticsEnabled: preferences.hapticsEnabled
                            )
                            .padding(.horizontal, IronlineTheme.spacingL)
                            .padding(.bottom, IronlineTheme.spacingXL + 72)
                        }
                    }
                }
            }
            .background(IronlineTheme.background.ignoresSafeArea())
            .navigationTitle("History")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.large)
            #endif
        }
    }

    private var headerControls: some View {
        VStack(spacing: IronlineTheme.spacingM) {
            modeToggle

            if !sortedCompletedSessions.isEmpty {
                searchBar
            }
        }
    }

    private var modeToggle: some View {
        HStack(spacing: 4) {
            ForEach(DisplayMode.allCases) { mode in
                let isSelected = displayMode == mode
                Button {
                    guard displayMode != mode else { return }
                    HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                        displayMode = mode
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: mode == .list ? "list.bullet" : "calendar")
                            .font(.system(size: 13, weight: .semibold))
                        Text(mode.rawValue)
                            .font(.system(size: 14, weight: .semibold))
                    }
                    .foregroundStyle(isSelected ? IronlineTheme.accentInk : IronlineTheme.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .background(
                        RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall, style: .continuous)
                            .fill(isSelected ? IronlineTheme.accentFill : Color.clear)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium, style: .continuous)
                .fill(IronlineTheme.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium, style: .continuous)
                        .strokeBorder(IronlineTheme.border, lineWidth: 1)
                )
        )
    }

    private var searchBar: some View {
        HStack(spacing: IronlineTheme.spacingS) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(IronlineTheme.textTertiary)

            TextField("Search workouts or exercises", text: $searchText)
                .font(.system(size: 15))
                .foregroundStyle(IronlineTheme.textPrimary)
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(IronlineTheme.textTertiary)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, IronlineTheme.spacingM)
        .frame(minHeight: IronlineTheme.minTouchTarget)
        .background(
            RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium, style: .continuous)
                .fill(IronlineTheme.surfaceInput)
                .overlay(
                    RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium, style: .continuous)
                        .strokeBorder(IronlineTheme.border, lineWidth: 1)
                )
        )
    }

    private var listContent: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: IronlineTheme.spacingL) {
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
                    .padding(.top, 32)
                } else {
                    ForEach(groupedSessions) { group in
                        VStack(alignment: .leading, spacing: IronlineTheme.spacingS) {
                            SectionHeader(
                                group.title,
                                subtitle: "\(group.sessions.count) \(group.sessions.count == 1 ? "workout" : "workouts")"
                            )
                            .padding(.top, 4)

                            ForEach(group.sessions, id: \.id) { session in
                                NavigationLink {
                                    WorkoutDetailView(session: session)
                                } label: {
                                    HistoryWorkoutRowCard(session: session, unit: unit)
                                }
                                .buttonStyle(IronlinePressStyle(pressedScale: 0.985))
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, IronlineTheme.spacingL)
            .padding(.bottom, IronlineTheme.spacingXL + 72)
        }
    }

    private func sessionDate(_ session: WorkoutSession) -> Date {
        session.finishedAt ?? session.startedAt
    }
}

struct HistoryWorkoutRowCard: View {
    let session: WorkoutSession
    let unit: WeightUnit

    private var dateLabel: String {
        let date = session.finishedAt ?? session.startedAt
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE, MMM d · h:mm a"
        return formatter.string(from: date)
    }

    private var prCount: Int {
        session.exercises.reduce(0) { partial, exercise in
            partial + exercise.sets.reduce(0) { $0 + $1.achievedPRTypes.count }
        }
    }

    private var performedExerciseCount: Int {
        session.exercises.filter { $0.completedSetCount > 0 }.count
    }

    var body: some View {
        CardContainer(padding: IronlineTheme.spacingM + 2, cornerRadius: IronlineTheme.cornerRadiusLarge) {
            VStack(alignment: .leading, spacing: IronlineTheme.spacingS + 2) {
                HStack(alignment: .top, spacing: IronlineTheme.spacingS) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(session.name.isEmpty ? "Workout" : session.name)
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(IronlineTheme.textPrimary)
                            .lineLimit(1)

                        Text(dateLabel)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(IronlineTheme.textSecondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 8)

                    if prCount > 0 {
                        InlineBadge(
                            "\(prCount) PR\(prCount == 1 ? "" : "s")",
                            icon: "trophy.fill",
                            foreground: IronlineTheme.accentInk,
                            background: IronlineTheme.accentFill
                        )
                    }

                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(IronlineTheme.textTertiary)
                        .padding(.top, 2)
                }

                if let splitName = session.sourceSplitNameSnapshot, !splitName.isEmpty {
                    ChipTag(splitName, icon: "list.bullet.rectangle", color: IronlineTheme.textSecondary)
                }

                Divider()
                    .overlay(IronlineTheme.border)

                HStack(spacing: IronlineTheme.spacingM) {
                    statItem(icon: "clock", value: UnitConverter.formatDuration(session.durationSeconds()))
                    statItem(
                        icon: "dumbbell",
                        value: "\(performedExerciseCount) ex · \(session.completedSetCount) sets"
                    )
                    Spacer(minLength: 4)
                    Text(UnitConverter.formatVolume(session.totalVolumeKg, unit: unit, compact: true))
                        .font(IronlineTheme.tabularBody(.bold))
                        .foregroundStyle(IronlineTheme.accent)
                        .lineLimit(1)
                }
            }
        }
    }

    private func statItem(icon: String, value: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(IronlineTheme.textTertiary)
            Text(value)
                .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(IronlineTheme.textSecondary)
                .lineLimit(1)
        }
    }
}
