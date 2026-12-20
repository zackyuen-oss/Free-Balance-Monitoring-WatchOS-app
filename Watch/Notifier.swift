import Foundation
import UserNotifications

enum Notifier {
    static let fallCategory = "POSSIBLE_FALL"
    static let actionOK = "IM_OK"
    static let actionCall = "CALL_CONTACT"

    static func requestAuthorization() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    /// "I'm OK" always; "Call my contact" only when a contact with a valid number is set.
    static func registerCategories() {
        var actions = [UNNotificationAction(identifier: actionOK, title: "I'm OK", options: [])]
        if EmergencyContact.current?.telURL != nil {
            actions.append(UNNotificationAction(identifier: actionCall, title: "Call my contact", options: [.foreground]))
        }
        let category = UNNotificationCategory(identifier: fallCategory, actions: actions,
                                              intentIdentifiers: [], options: [])
        UNUserNotificationCenter.current().setNotificationCategories([category])
    }

    static func send(title: String, body: String, category: String? = nil,
                     identifier: String = UUID().uuidString, delay: TimeInterval = 1,
                     urgent: Bool = false) {
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        c.sound = .default
        if let category { c.categoryIdentifier = category }
        if urgent { c.interruptionLevel = .timeSensitive }    // add the Time Sensitive Notifications capability
        let req = UNNotificationRequest(
            identifier: identifier,
            content: c,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(1, delay), repeats: false))
        UNUserNotificationCenter.current().add(req)
    }
}
