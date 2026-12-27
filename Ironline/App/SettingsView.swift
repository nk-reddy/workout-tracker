import SwiftData
import SwiftUI
import UniformTypeIdentifiers

#if canImport(UIKit)
import UIKit
#endif

#if canImport(UserNotifications)
import UserNotifications
#endif

public struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase

    @Query private var preferencesList: [AppPreferences]
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var allSessions: [WorkoutSession]

    @State private var notificationStatus: NotificationPermissionState = .checking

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

    private enum NotificationPermissionState {
        case checking
        case authorized
        case notDetermined
        case denied
        case unavailable
    }

    private let restPresets = [30, 45, 60, 90, 120, 150, 180, 240, 300]
    private static let maxImportBytes = 50 * 1024 * 1024

    public init() {}

    private var preferences: AppPreferences {
        preferencesList.first ?? AppPreferences()
    }

    private var completedSessions: [WorkoutSession] {
        allSessions.filter { $0.status == .completed }
    }

    private var restTimerOptions: [Int] {
        let current = preferences.defaultRestSeconds
        if restPresets.contains(current) {
            return restPresets
        }
        return (restPresets + [current]).sorted()
    }

    private var appVersionString: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    public var body: some View {
        NavigationStack {
            Form {
                trainingSection
                feedbackSection
                dataSection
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
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active {
                    Task {
                        await refreshNotificationStatus()
                    }
                }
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
                    let nsError = error as NSError
                    if nsError.domain == NSCocoaErrorDomain && nsError.code == NSUserCancelledError {
                        return
                    }
                    presentAlert(
                        title: "Import Failed",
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
        .preferredColorScheme(preferences.themeMode.colorScheme)
    }

    // MARK: - Sections

    private var trainingSection: some View {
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
                    Text(unit.symbol).tag(unit)
                }
            }

            Picker("Default Rest Timer", selection: Binding(
                get: { preferences.defaultRestSeconds },
                set: { newValue in
                    preferences.defaultRestSeconds = newValue
                    WorkoutSessionService.saveContext(modelContext)
                    HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                }
            )) {
                ForEach(restTimerOptions, id: \.self) { seconds in
                    Text(UnitConverter.formatCountdown(seconds)).tag(seconds)
                }
            }

            Picker("Appearance", selection: Binding(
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
            .accessibilityIdentifier("settings.appearance")
        } header: {
            Text("Training")
        } footer: {
            Text("Weights are stored in kg internally so switching between lb and kg never loses precision.")
        }
        .listRowBackground(IronlineTheme.surface)
        .tint(IronlineTheme.accent)
    }

    private var feedbackSection: some View {
        Section("Feedback") {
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
            .tint(IronlineTheme.accent)

            if notificationStatus == .notDetermined {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Rest Notifications")
                            .foregroundStyle(IronlineTheme.textPrimary)
                        Text("Not yet enabled")
                            .font(.caption)
                            .foregroundStyle(IronlineTheme.textSecondary)
                    }
                    Spacer()
                    Button("Enable") {
                        Task {
                            let granted = await NotificationService.shared.requestAuthorization()
                            if granted {
                                preferences.notificationsEnabled = true
                                WorkoutSessionService.saveContext(modelContext)
                            }
                            await refreshNotificationStatus()
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(IronlineTheme.accent)
                    .buttonStyle(.borderless)
                }
            } else {
                Toggle("Rest Notifications", isOn: Binding(
                    get: { preferences.notificationsEnabled },
                    set: { newValue in
                        preferences.notificationsEnabled = newValue
                        WorkoutSessionService.saveContext(modelContext)
                        if !newValue {
                            NotificationService.shared.cancelRestTimerNotifications()
                        }
                    }
                ))
                .tint(IronlineTheme.accent)

                if preferences.notificationsEnabled && notificationStatus == .denied {
                    Button {
                        openAppSettings()
                    } label: {
                        HStack {
                            Text("Notification Permission")
                                .foregroundStyle(IronlineTheme.textSecondary)
                            Spacer()
                            Text("Denied in Settings")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(IronlineTheme.warning)
                            Image(systemName: "arrow.up.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(IronlineTheme.warning)
                        }
                    }
                }
            }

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
            .tint(IronlineTheme.accent)

            Toggle("Keep Screen Awake", isOn: Binding(
                get: { preferences.keepScreenAwakeDuringWorkout },
                set: { newValue in
                    preferences.keepScreenAwakeDuringWorkout = newValue
                    WorkoutSessionService.saveContext(modelContext)
                }
            ))
            .tint(IronlineTheme.accent)
        }
        .listRowBackground(IronlineTheme.surface)
    }

    private var dataSection: some View {
        Section {
            Button {
                prepareJSONExport()
            } label: {
                Label("Export JSON Backup", systemImage: "arrow.up.doc")
                    .foregroundStyle(IronlineTheme.textPrimary)
            }

            Button {
                isShowingImporter = true
            } label: {
                Label("Restore JSON Backup", systemImage: "arrow.down.doc")
                    .foregroundStyle(IronlineTheme.textPrimary)
            }

            Button {
                prepareCSVExport()
            } label: {
                Label("Export CSV History", systemImage: "tablecells")
                    .foregroundStyle(completedSessions.isEmpty ? IronlineTheme.textTertiary : IronlineTheme.textPrimary)
            }
            .disabled(completedSessions.isEmpty)
        } header: {
            Text("Data")
        } footer: {
            Text("\(completedSessions.count) completed \(completedSessions.count == 1 ? "workout" : "workouts") stored locally on this device.")
        }
        .listRowBackground(IronlineTheme.surface)
    }

    private var aboutSection: some View {
        Section {
            HStack {
                Text("Version")
                Spacer()
                Text(appVersionString)
                    .font(IronlineTheme.tabularBody(.medium))
                    .foregroundStyle(IronlineTheme.textSecondary)
            }
        } header: {
            Text("About")
        } footer: {
            Text("Offline & local-only. Ironline stores all workouts, routines, and records on this device with no account or tracking.")
        }
        .listRowBackground(IronlineTheme.surface)
    }

    // MARK: - Helpers

    private func openAppSettings() {
        #if canImport(UIKit)
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
        #endif
    }

    private func refreshNotificationStatus() async {
        #if canImport(UserNotifications)
        let status = await NotificationService.shared.authorizationStatus()
        switch status {
        case .authorized, .provisional, .ephemeral:
            notificationStatus = .authorized
        case .denied:
            notificationStatus = .denied
        case .notDetermined:
            notificationStatus = .notDetermined
        @unknown default:
            notificationStatus = .unavailable
        }
        #else
        notificationStatus = .unavailable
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
            if mode == .replace {
                LiveActivityService.shared.end()
                NotificationService.shared.cancelRestTimerNotifications()
            }
            HapticsManager.shared.prAchieved(enabled: preferences.hapticsEnabled)
            presentAlert(
                title: "Restore Complete",
                message: "Restored \(summary.exercisesRestored) exercises, \(summary.splitsRestored) splits, and \(summary.sessionsRestored) workouts."
            )
        } catch {
            presentAlert(title: "Restore Failed", message: error.localizedDescription)
        }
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
