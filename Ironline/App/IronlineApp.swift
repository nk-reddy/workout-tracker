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
    @Environment(\.scenePhase) private var scenePhase

    @Query private var preferencesList: [AppPreferences]
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var sessions: [WorkoutSession]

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
                reconcileActiveTimerAndLiveActivity()
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active {
                    reconcileActiveTimerAndLiveActivity()
                }
            }
    }

    private func seedIfNeeded() {
        guard !didSeed else { return }
        didSeed = true
        let prefs = WorkoutSessionService.fetchPreferences(context: modelContext)
        SeedLibrary.seedIfNeeded(context: modelContext, preferences: prefs)
    }

    private func reconcileActiveTimerAndLiveActivity() {
        guard let active = WorkoutSessionService.activeSession(from: sessions) else { return }
        let prefs = WorkoutSessionService.fetchPreferences(context: modelContext)
        if RestTimerEngine.reconcileFinishedIfNeeded(session: active, now: Date()) {
            WorkoutSessionService.saveContext(modelContext)
            HapticsManager.shared.timerFinished(enabled: prefs.hapticsEnabled)
            SoundManager.shared.playTimerFinished(enabled: prefs.soundEnabled)
        }
        LiveActivityService.shared.startOrUpdate(
            session: active,
            enabled: prefs.liveActivityEnabled
        )
    }
}
