import Foundation

#if canImport(UIKit)
import UIKit
#endif

@MainActor
public final class HapticsManager {
    public static let shared = HapticsManager()

    #if canImport(UIKit)
    private let lightGenerator = UIImpactFeedbackGenerator(style: .light)
    private let mediumGenerator = UIImpactFeedbackGenerator(style: .medium)
    private let heavyGenerator = UIImpactFeedbackGenerator(style: .heavy)
    private let selectionGenerator = UISelectionFeedbackGenerator()
    private let notificationGenerator = UINotificationFeedbackGenerator()
    #endif

    private init() {}

    public func setCompleted(enabled: Bool = true) {
        guard enabled else { return }
        #if canImport(UIKit)
        mediumGenerator.prepare()
        mediumGenerator.impactOccurred(intensity: 0.85)
        #endif
    }

    public func prAchieved(enabled: Bool = true) {
        guard enabled else { return }
        #if canImport(UIKit)
        notificationGenerator.prepare()
        notificationGenerator.notificationOccurred(.success)
        heavyGenerator.prepare()
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(120))
            self?.heavyGenerator.impactOccurred(intensity: 0.7)
        }
        #endif
    }

    public func timerFinished(enabled: Bool = true) {
        guard enabled else { return }
        #if canImport(UIKit)
        notificationGenerator.prepare()
        notificationGenerator.notificationOccurred(.warning)
        heavyGenerator.prepare()
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(180))
            self?.heavyGenerator.impactOccurred(intensity: 0.9)
        }
        #endif
    }

    public func buttonTap(enabled: Bool = true) {
        guard enabled else { return }
        #if canImport(UIKit)
        selectionGenerator.prepare()
        selectionGenerator.selectionChanged()
        #endif
    }

    public func destructive(enabled: Bool = true) {
        guard enabled else { return }
        #if canImport(UIKit)
        notificationGenerator.prepare()
        notificationGenerator.notificationOccurred(.warning)
        #endif
    }

    public func lightImpact(enabled: Bool = true) {
        guard enabled else { return }
        #if canImport(UIKit)
        lightGenerator.prepare()
        lightGenerator.impactOccurred(intensity: 0.6)
        #endif
    }
}
