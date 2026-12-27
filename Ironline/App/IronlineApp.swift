import SwiftData
import SwiftUI

@main
public struct IronlineApp: App {
    public let container: ModelContainer
    private let storeLoadError: String?

    public init() {
        let isUITesting = ProcessInfo.processInfo.arguments.contains("-UITesting")
        if isUITesting {
            // Reset rotation override keys so UI tests run in complete isolation.
            for key in UserDefaults.standard.dictionaryRepresentation().keys
            where key.hasPrefix("ironline.rotation.override.") {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
        do {
            container = try IronlineSchema.makeContainer(inMemory: isUITesting)
            storeLoadError = nil
        } catch {
            let description = error.localizedDescription
            print("Ironline: Failed to open persistent store (\(description)).")
            storeLoadError = description
            do {
                container = try IronlineSchema.makeContainer(inMemory: true)
            } catch {
                fatalError("Ironline: Unable to initialize SwiftData container: \(error)")
            }
        }
    }

    public var body: some Scene {
        WindowGroup {
            if let storeLoadError {
                StoreRecoveryView(errorMessage: storeLoadError)
            } else {
                IronlineRootContainer()
            }
        }
        .modelContainer(container)
    }
}

private struct StoreRecoveryView: View {
    let errorMessage: String

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 36, weight: .light))
                .foregroundStyle(IronlineTheme.warning)
            Text("Unable to Open Local Data")
                .font(.headline)
                .foregroundStyle(IronlineTheme.textPrimary)
            Text("Ironline paused launching to avoid overwriting your saved workouts. Restart the app or update to the latest version.\n\nDetails: \(errorMessage)")
                .font(.subheadline)
                .foregroundStyle(IronlineTheme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(IronlineTheme.background.ignoresSafeArea())
    }
}

private struct IronlineRootContainer: View {
    @Environment(\.modelContext) private var modelContext

    @Query private var preferencesList: [AppPreferences]

    @State private var didSeed = false

    private var preferences: AppPreferences {
        preferencesList.first ?? AppPreferences()
    }

    var body: some View {
        RootTabView()
            .preferredColorScheme(preferences.themeMode.colorScheme)
            .tint(IronlineTheme.accent)
            .onAppear {
                seedIfNeeded()
            }
    }

    private func seedIfNeeded() {
        guard !didSeed else { return }
        didSeed = true
        let prefs = WorkoutSessionService.fetchPreferences(context: modelContext)
        SeedLibrary.seedIfNeeded(context: modelContext, preferences: prefs)
        #if DEBUG
        DebugPreviewFixtures.seedPopulatedHistoryIfRequested(context: modelContext)
        #endif
    }
}
