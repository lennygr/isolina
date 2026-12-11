import Foundation
import UserNotifications

/// "Your pet fell asleep": a local notification when the last scheduled Live
/// Activity reaches its 8 hours. Tapping it opens the app, which wakes the pet.
enum WakeNotification {
    static let identifier = "isolina.wake"

    static func schedule(at date: Date, petName: String) async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
        }
        let content = UNMutableNotificationContent()
        content.title = String(localized: "\(petName) is napping 💤")
        content.body = String(localized: "Tap to wake \(petName) up: back in the island in a blink.")
        content.sound = .default
        content.threadIdentifier = "isolina"
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(60, date.timeIntervalSinceNow), repeats: false)
        try? await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
    }

    static func cancel() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
    }
}
