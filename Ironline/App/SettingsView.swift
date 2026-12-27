import SwiftData
import SwiftUI
import UniformTypeIdentifiers

#if canImport(UserNotifications)
import UserNotifications
#endif

public struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Query private var preferencesList: [AppPreferences]
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var allSessions: [WorkoutSession]

    @State private var notificationStatusLabel: String = "Checking..."
    @State private var notificationIsAuthorized = false

    @State private var exportDocument: IronlineExportDocument?
    @State private var exportContentType: UTType = .json
    @State private var exportFilename: String = "ironline-backup.json"
    @State private var isShowingExporter = false

    @State private var isShowingImporter = false
    @State private var pendingImportData: Data?
    @State private var showRestoreModeDialog = false

    @State private var statusAlertTitle = ""
    @State private var statusAlertMessage = ""
    @State private var showStatusAlert = false
    @State private var cachedJSONShareURL: URL?
    @State private var cachedCSVShareURL: URL?

    private let restPresets = [30, 60, 90, 120, 150, 180]
    private static let maxImportBytes = 50 * 1024 * 1024

    public init() {}

    private var preferences: AppPreferences {
        preferencesList.first ?? AppPreferences()
    }

    private var completedSessions: [WorkoutSession] {
        allSessions.filter { $0.status == .completed }
    }

    private var appVersionString: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    public var body: some View {
        NavigationStack {
            Form {
                unitsAndDefaultsSection
                appearanceSection
                workoutExperienceSection
                dataAndBackupsSection
                aboutSection
            }
            .scrollContentBackground(.hidden)
            .background(IronlineTheme.background.ignoresSafeArea())
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .foregroundStyle(IronlineTheme.accent)
                }
            }
            .task {
                await refreshNotificationStatus()
            }
            .fileExporter(
                isPresented: $isShowingExporter,
                document: exportDocument,
                contentType: exportContentType,
                defaultFilename: exportFilename
            ) { result in
                switch result {
                case .success:
                    HapticsManager.shared.setCompleted(enabled: preferences.hapticsEnabled)
                    presentAlert(
                        title: "Export Complete",
                        message: "Saved \(exportFilename) successfully."
                    )
                case .failure(let error):
                    presentAlert(
                        title: "Export Failed",
                        message: error.localizedDescription
                    )
                }
                exportDocument = nil
            }
            .fileImporter(
                isPresented: $isShowingImporter,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    let secured = url.startAccessingSecurityScopedResource()
                    defer {
                        if secured { url.stopAccessingSecurityScopedResource() }
                    }
                    do {
                        if let fileSize = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                           fileSize > Self.maxImportBytes {
                            presentAlert(
                                title: "File Too Large",
                                message: "Backup files must be smaller than 50 MB."
                            )
                            return
                        }
                        let data = try Data(contentsOf: url)
                        if data.count > Self.maxImportBytes {
                            presentAlert(
                                title: "File Too Large",
                                message: "Backup files must be smaller than 50 MB."
                            )
                            return
                        }
                        pendingImportData = data
                        showRestoreModeDialog = true
                    } catch {
                        presentAlert(
                            title: "Could Not Read File",
                            message: error.localizedDescription
                        )
                    }
                case .failure(let error):
                    presentAlert(
                        title: "Import Cancelled",
                        message: error.localizedDescription
                    )
                }
            }
            .confirmationDialog(
                "Restore JSON Backup",
                isPresented: $showRestoreModeDialog,
                titleVisibility: .visible
            ) {
                Button("Merge with Existing Data") {
                    runRestore(mode: .merge)
                }
                Button("Replace All Existing Data", role: .destructive) {
                    runRestore(mode: .replace)
                }
                Button("Cancel", role: .cancel) {
                    pendingImportData = nil
                }
            } message: {
                Text("Merge adds new records without deleting your current library. Replace permanently removes all local data before restoring the backup.")
            }
            .alert(statusAlertTitle, isPresented: $showStatusAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(statusAlertMessage)
            }
        }
    }

    // MARK: - Sections

    private var unitsAndDefaultsSection: some View {
        Section {
            Picker("Weight Unit", selection: Binding(
                get: { preferences.weightUnit },
                set: { newValue in
                    preferences.weightUnit = newValue
                    WorkoutSessionService.saveContext(modelContext)
                    HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                }
            )) {
                ForEach(WeightUnit.allCases) { unit in
                    Text(unit.displayName).tag(unit)
                }
            }

            VStack(alignment: .leading, spacing: IronlineTheme.spacingS) {
                HStack {
                    Text("Default Rest Timer")
                        .foregroundStyle(IronlineTheme.textPrimary)
                    Spacer()
                    Text(UnitConverter.formatCountdown(preferences.defaultRestSeconds))
                        .font(IronlineTheme.tabularBody(.bold))
                        .foregroundStyle(IronlineTheme.accent)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: IronlineTheme.spacingS) {
                        ForEach(restPresets, id: \.self) { seconds in
                            let selected = preferences.defaultRestSeconds == seconds
                            Button {
                                preferences.defaultRestSeconds = seconds
                                WorkoutSessionService.saveContext(modelContext)
                                HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                            } label: {
                                Text("\(seconds)s")
                                    .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                                    .foregroundStyle(selected ? IronlineTheme.accentInk : IronlineTheme.textPrimary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(
                                        Capsule(style: .continuous)
                                            .fill(selected ? IronlineTheme.accentFill : IronlineTheme.surfaceElevated)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Stepper(
                    "Adjust (15–300s)",
                    value: Binding(
                        get: { preferences.defaultRestSeconds },
                        set: { newValue in
                            preferences.defaultRestSeconds = min(300, max(15, newValue))
                            WorkoutSessionService.saveContext(modelContext)
                        }
                    ),
                    in: 15...300,
                    step: 15
                )
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(IronlineTheme.textSecondary)
            }
            .padding(.vertical, 4)

            Stepper(
                value: Binding(
                    get: { preferences.weeklyWorkoutGoal },
                    set: { newValue in
                        preferences.weeklyWorkoutGoal = min(14, max(1, newValue))
                        WorkoutSessionService.saveContext(modelContext)
                    }
                ),
                in: 1...14
            ) {
                HStack {
                    Text("Weekly Workout Goal")
                    Spacer()
                    Text("\(preferences.weeklyWorkoutGoal) / wk")
                        .font(IronlineTheme.tabularBody(.semibold))
                        .foregroundStyle(IronlineTheme.textSecondary)
                }
            }

            Toggle("Default Target Duration", isOn: Binding(
                get: { preferences.defaultTargetDurationMinutes != nil },
                set: { enabled in
                    preferences.defaultTargetDurationMinutes = enabled ? 60 : nil
                    WorkoutSessionService.saveContext(modelContext)
                }
            ))

            if let targetMinutes = preferences.defaultTargetDurationMinutes {
                Stepper(
                    value: Binding(
                        get: { targetMinutes },
                        set: { newValue in
                            preferences.defaultTargetDurationMinutes = min(180, max(20, newValue))
                            WorkoutSessionService.saveContext(modelContext)
                        }
                    ),
                    in: 20...180,
                    step: 5
                ) {
                    HStack {
                        Text("Target Session Length")
                        Spacer()
                        Text("\(targetMinutes) min")
                            .font(IronlineTheme.tabularBody(.semibold))
                            .foregroundStyle(IronlineTheme.textSecondary)
                    }
                }
            }
        } header: {
            Text("Units & Defaults")
        } footer: {
            Text("Weights are stored in kilograms internally, so switching between lb and kg never loses precision.")
        }
        .listRowBackground(IronlineTheme.surface)
    }

    private var appearanceSection: some View {
        Section("Appearance") {
            Picker("Theme", selection: Binding(
                get: { preferences.themeMode },
                set: { mode in
                    preferences.themeMode = mode
                    WorkoutSessionService.saveContext(modelContext)
                    HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                }
            )) {
                ForEach(ThemeMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .padding(.vertical, 2)
        }
        .listRowBackground(IronlineTheme.surface)
    }

    private var workoutExperienceSection: some View {
        Section("Workout Experience") {
            Toggle("Keep Screen Awake", isOn: Binding(
                get: { preferences.keepScreenAwakeDuringWorkout },
                set: { newValue in
                    preferences.keepScreenAwakeDuringWorkout = newValue
                    WorkoutSessionService.saveContext(modelContext)
                }
            ))

            Toggle("Haptics", isOn: Binding(
                get: { preferences.hapticsEnabled },
                set: { newValue in
                    preferences.hapticsEnabled = newValue
                    WorkoutSessionService.saveContext(modelContext)
                    if newValue {
                        HapticsManager.shared.buttonTap(enabled: true)
                    }
                }
            ))

            Toggle("Timer Sounds", isOn: Binding(
                get: { preferences.soundEnabled },
                set: { newValue in
                    preferences.soundEnabled = newValue
                    WorkoutSessionService.saveContext(modelContext)
                }
            ))

            Toggle("Live Activities", isOn: Binding(
                get: { preferences.liveActivityEnabled },
                set: { newValue in
                    preferences.liveActivityEnabled = newValue
                    WorkoutSessionService.saveContext(modelContext)
                    if !newValue {
                        LiveActivityService.shared.end()
                    } else if let active = WorkoutSessionService.activeSession(from: allSessions) {
                        LiveActivityService.shared.startOrUpdate(session: active, enabled: true)
                    }
                }
            ))

            Toggle("Rest Timer Notifications", isOn: Binding(
                get: { preferences.notificationsEnabled },
                set: { newValue in
                    preferences.notificationsEnabled = newValue
                    WorkoutSessionService.saveContext(modelContext)
                    if !newValue {
                        NotificationService.shared.cancelRestTimerNotifications()
                    } else {
                        Task {
                            _ = await NotificationService.shared.requestAuthorization()
                            await refreshNotificationStatus()
                        }
                    }
                }
            ))

            HStack {
                Text("Notification Permission")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(IronlineTheme.textSecondary)
                Spacer()
                Text(notificationStatusLabel)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(notificationIsAuthorized ? IronlineTheme.success : IronlineTheme.warning)
            }

            if !notificationIsAuthorized {
                Button {
                    Task {
                        _ = await NotificationService.shared.requestAuthorization()
                        await refreshNotificationStatus()
                    }
                } label: {
                    Label("Request Notification Permission", systemImage: "bell.badge.fill")
                        .foregroundStyle(IronlineTheme.accent)
                }
            }
        }
        .listRowBackground(IronlineTheme.surface)
    }

    private var dataAndBackupsSection: some View {
        Section {
            Button {
                prepareJSONExport()
            } label: {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Export JSON Backup")
                            .foregroundStyle(IronlineTheme.textPrimary)
                        Text("Full exercises, splits, routines, preferences & history")
                            .font(.system(size: 12))
                            .foregroundStyle(IronlineTheme.textSecondary)
                    }
                } icon: {
                    Image(systemName: "arrow.up.doc.fill")
                        .foregroundStyle(IronlineTheme.accent)
                }
            }

            if let shareURL = cachedJSONShareURL {
                ShareLink(item: shareURL) {
                    Label("Share JSON Backup", systemImage: "square.and.arrow.up")
                        .foregroundStyle(IronlineTheme.textPrimary)
                }
            }

            Button {
                isShowingImporter = true
            } label: {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Restore JSON Backup")
                            .foregroundStyle(IronlineTheme.textPrimary)
                        Text("Import with Merge or Replace confirmation")
                            .font(.system(size: 12))
                            .foregroundStyle(IronlineTheme.textSecondary)
                    }
                } icon: {
                    Image(systemName: "arrow.down.doc.fill")
                        .foregroundStyle(IronlineTheme.info)
                }
            }

            Button {
                prepareCSVExport()
            } label: {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Export CSV Workout History")
                            .foregroundStyle(IronlineTheme.textPrimary)
                        Text("Spreadsheet-ready export in \(preferences.weightUnit.symbol)")
                            .font(.system(size: 12))
                            .foregroundStyle(IronlineTheme.textSecondary)
                    }
                } icon: {
                    Image(systemName: "tablecells.fill")
                        .foregroundStyle(IronlineTheme.success)
                }
            }
            .disabled(completedSessions.isEmpty)

            if !completedSessions.isEmpty, let csvURL = cachedCSVShareURL {
                ShareLink(item: csvURL) {
                    Label("Share CSV History", systemImage: "square.and.arrow.up")
                        .foregroundStyle(IronlineTheme.textPrimary)
                }
            }
        } header: {
            Text("Data & Backups")
        } footer: {
            Text("\(completedSessions.count) completed \(completedSessions.count == 1 ? "workout" : "workouts") stored locally on this device.")
        }
        .listRowBackground(IronlineTheme.surface)
        .task(id: "\(completedSessions.count)-\(preferences.weightUnit.rawValue)") {
            refreshCachedShareURLs()
        }
    }

    private var aboutSection: some View {
        Section("About Ironline") {
            HStack {
                Text("Version")
                Spacer()
                Text(appVersionString)
                    .font(IronlineTheme.tabularBody(.medium))
                    .foregroundStyle(IronlineTheme.textSecondary)
            }

            VStack(alignment: .leading, spacing: 6) {
                Label("Offline & Private by Design", systemImage: "lock.shield.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(IronlineTheme.accent)

                Text("Ironline keeps 100% of your workouts, routines, and personal records on your iPhone using local storage. No account, no subscriptions, no ads, and zero cloud tracking.")
                    .font(.system(size: 13))
                    .foregroundStyle(IronlineTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 4)
        }
        .listRowBackground(IronlineTheme.surface)
    }

    // MARK: - Helpers

    private func refreshNotificationStatus() async {
        #if canImport(UserNotifications)
        let status = await NotificationService.shared.authorizationStatus()
        switch status {
        case .authorized, .provisional, .ephemeral:
            notificationIsAuthorized = true
            notificationStatusLabel = "Allowed"
        case .denied:
            notificationIsAuthorized = false
            notificationStatusLabel = "Denied in Settings"
        case .notDetermined:
            notificationIsAuthorized = false
            notificationStatusLabel = "Not Requested"
        @unknown default:
            notificationIsAuthorized = false
            notificationStatusLabel = "Unknown"
        }
        #else
        notificationIsAuthorized = false
        notificationStatusLabel = "Unavailable"
        #endif
    }

    private func prepareJSONExport() {
        do {
            let data = try BackupService.exportJSON(context: modelContext)
            exportDocument = IronlineExportDocument(data: data)
            exportContentType = .json
            exportFilename = "ironline-backup-\(timestampStamp()).json"
            isShowingExporter = true
        } catch {
            presentAlert(title: "Export Failed", message: error.localizedDescription)
        }
    }

    private func prepareCSVExport() {
        let csv = BackupService.exportCSV(sessions: completedSessions, unit: preferences.weightUnit)
        let data = Data(csv.utf8)
        exportDocument = IronlineExportDocument(data: data)
        exportContentType = .commaSeparatedText
        exportFilename = "ironline-history-\(timestampStamp()).csv"
        isShowingExporter = true
    }

    private func runRestore(mode: RestoreMode) {
        guard let data = pendingImportData else { return }
        pendingImportData = nil
        do {
            let summary = try BackupService.restoreJSON(data, mode: mode, context: modelContext)
            HapticsManager.shared.prAchieved(enabled: preferences.hapticsEnabled)
            presentAlert(
                title: "Restore Complete",
                message: "Restored \(summary.exercisesRestored) exercises, \(summary.splitsRestored) splits, and \(summary.sessionsRestored) workouts."
            )
        } catch {
            presentAlert(title: "Restore Failed", message: error.localizedDescription)
        }
    }

    private func refreshCachedShareURLs() {
        let stamp = timestampStamp()
        if let jsonData = try? BackupService.exportJSON(context: modelContext) {
            cachedJSONShareURL = try? temporaryBackupURL(
                filename: "ironline-backup-\(stamp).json",
                content: jsonData
            )
        }
        if !completedSessions.isEmpty {
            let csv = BackupService.exportCSV(sessions: completedSessions, unit: preferences.weightUnit)
            cachedCSVShareURL = try? temporaryBackupURL(
                filename: "ironline-history-\(stamp).csv",
                content: Data(csv.utf8)
            )
        } else {
            cachedCSVShareURL = nil
        }
    }

    private func temporaryBackupURL(filename: String, content: Data) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
        try content.write(to: url, options: .atomic)
        return url
    }

    private func timestampStamp() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date())
    }

    private func presentAlert(title: String, message: String) {
        statusAlertTitle = title
        statusAlertMessage = message
        showStatusAlert = true
    }
}

// MARK: - FileDocument Helper

private struct IronlineExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json, .commaSeparatedText] }

    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
