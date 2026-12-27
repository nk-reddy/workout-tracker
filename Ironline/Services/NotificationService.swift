import Foundation

#if canImport(UserNotifications)
import UserNotifications
#endif

@MainActor
public final class NotificationService {
    public static let shared = NotificationService()
    public static let restTimerIdentifier = "ironline.rest.timer"

    private init() {}

    public func requestAuthorization() async -> Bool {
        #if canImport(UserNotifications)
        do {
            return try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
        #else
        return false
        #endif
    }

    #if canImport(UserNotifications)
    public func authorizationStatus() async -> UNAuthorizationStatus {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return settings.authorizationStatus
    }
    #endif

    public func scheduleRestTimerNotification(
        endsAt: Date,
        exerciseName: String,
        enabled: Bool
    ) {
        #if canImport(UserNotifications)
        cancelRestTimerNotifications()
        guard enabled else { return }

        let interval = endsAt.timeIntervalSinceNow
        guard interval > 0.5 else { return }

        let trimmedName = exerciseName.trimmingCharacters(in: .whitespacesAndNewlines)
        let content = UNMutableNotificationContent()
        content.title = "Rest Complete"
        content.body = trimmedName.isEmpty
            ? "Time to start your next set."
            : "Ready for your next set of \(trimmedName)."
        content.sound = .default
        content.interruptionLevel = .timeSensitive
        content.categoryIdentifier = "REST_TIMER"

        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: interval,
            repeats: false
        )
        let request = UNNotificationRequest(
            identifier: Self.restTimerIdentifier,
            content: content,
            trigger: trigger
        )

        UNUserNotificationCenter.current().add(request) { _ in }
        #endif
    }

    public func cancelRestTimerNotifications() {
        #if canImport(UserNotifications)
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.restTimerIdentifier])
        center.removeDeliveredNotifications(withIdentifiers: [Self.restTimerIdentifier])
        #endif
    }
}
