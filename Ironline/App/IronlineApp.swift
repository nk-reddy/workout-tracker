import SwiftData
import SwiftUI

@main
public struct IronlineApp: App {
    public let container: ModelContainer

    public init() {
        do {
            container = try IronlineSchema.makeContainer()
        } catch {
            // Fall back to an in-memory container rather than crashing on launch if migration fails.
            print("Ironline: Failed to open persistent store (\(error)); falling back to in-memory store.")
            do {
                container = try IronlineSchema.makeContainer(inMemory: true)
            } catch {
                fatalError("Ironline: Unable to initialize SwiftData container: \(error)")
            }
        }
    }

    public var body: some Scene {
        WindowGroup {
            IronlineRootContainer()
        }
        .modelContainer(container)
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
    }
}
