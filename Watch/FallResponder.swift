import Foundation
import WatchKit
import UserNotifications

/// Handles the "possible fall" check-in: alert -> reminders -> "I'm OK" / "Call my contact".
/// Every outcome is logged as an event so it appears in the doctor report.
@MainActor
final class FallResponder: ObservableObject {
    static let shared = FallResponder()

    struct Pending: Codable { var eventID: UUID; var fallAt: Date; var raisedAt: Date }

    @Published private(set) var pending: Pending?

    private let key = "fall.pending"
    private let reminderMinutes: [Double] = [2, 5]
    private let giveUpAfter: TimeInterval = 10 * 60
    private var reminderIDs: [String] { reminderMinutes.indices.map { "fall.reminder.\($0 + 1)" } }

    init() {
        if let data = UserDefaults.standard.data(forKey: key) {
            pending = try? JSONDecoder().decode(Pending.self, from: data)
        }
    }

    var contact: EmergencyContact? { EmergencyContact.current }

    // MARK: - Raise

    func raiseAlert(for fall: GaitEvent) {
        pending = Pending(eventID: fall.id, fallAt: fall.date, raisedAt: Date())
        persist()
        Notifier.registerCategories()

        let time = fall.date.formatted(date: .omitted, time: .shortened)
        let hint = contact.map { "Tap Call to reach \($0.name)." } ?? "Add an emergency contact in the iPhone app."
        Notifier.send(title: "Possible fall: are you OK?",
                      body: "A hard impact followed by stillness was recorded at \(time). \(hint)",
                      category: Notifier.fallCategory, identifier: "fall.initial", urgent: true)

        let ask = contact.map { "Please confirm you're OK, or call \($0.name)." } ?? "Please confirm you're OK."
        for (i, minutes) in reminderMinutes.enumerated() {
            Notifier.send(title: "Are you OK?",
                          body: "\(ask) If you need urgent help, call your local emergency number.",
                          category: Notifier.fallCategory, identifier: reminderIDs[i],
                          delay: minutes * 60, urgent: true)
        }
    }

    // MARK: - Responses

    func confirmOK() {
        resolve("Confirmed OK on the watch")
    }

    func callContact() {
        guard let c = contact, let url = c.telURL else { return }
        // Opens the Phone app with the number ready; watchOS may ask for one more tap to place the call.
        WKApplication.shared().openSystemURL(url)
        resolve("Chose to call \(c.name)")
    }

    /// Called from each background cycle: if nobody answered, record that.
    func checkUnanswered() {
        guard let p = pending, Date().timeIntervalSince(p.raisedAt) > giveUpAfter else { return }
        clearNotifications()
        log("No response to the fall check (waited \(Int(giveUpAfter / 60)) minutes)")
        pending = nil
        persist()
        MonitoringPipeline.shared.syncToPhone()
    }

    // MARK: - Internals

    private func resolve(_ detail: String) {
        clearNotifications()
        guard pending != nil else { return }
        log(detail)
        pending = nil
        persist()
        MonitoringPipeline.shared.syncToPhone()
    }

    private func log(_ detail: String) {
        WatchStore.shared.add(bouts: [], events: [GaitEvent(date: Date(), kind: .fallResponse, detail: detail)])
    }

    private func clearNotifications() {
        let ids = ["fall.initial"] + reminderIDs
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }

    private func persist() {
        if let p = pending, let data = try? JSONEncoder().encode(p) {
            UserDefaults.standard.set(data, forKey: key)
        } else {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }
}
