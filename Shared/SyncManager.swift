import Foundation
import WatchConnectivity

/// Add to BOTH targets. Watch sends batches of bouts/events; iPhone merges them into its store.
/// iPhone sends the emergency contact to the watch.
final class SyncManager: NSObject, WCSessionDelegate {
    static let shared = SyncManager()

    override init() {
        super.init()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    /// Queued, guaranteed delivery (survives the app being suspended). Returns false if not ready yet.
    @discardableResult
    func send(_ payload: SyncPayload) -> Bool {
        guard WCSession.isSupported(),
              WCSession.default.activationState == .activated,
              let data = try? JSONEncoder().encode(payload) else { return false }
        WCSession.default.transferUserInfo(["payload": data])
        return true
    }

    func session(_ session: WCSession,
                 activationDidCompleteWith activationState: WCSessionActivationState,
                 error: Error?) {
        #if os(iOS)
        if activationState == .activated { sendContact(EmergencyContact.current) }
        #endif
    }

    #if os(iOS)
    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) { session.activate() }

    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        guard let data = userInfo["payload"] as? Data,
              let payload = try? JSONDecoder().decode(SyncPayload.self, from: data) else { return }
        Task { @MainActor in PhoneStore.shared.merge(payload) }
    }

    /// Latest value wins. Pass nil to remove the contact from the watch.
    func sendContact(_ c: EmergencyContact?) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        var ctx: [String: Any] = [:]
        if let c { ctx = ["contactName": c.name, "contactNumber": c.number] }
        try? WCSession.default.updateApplicationContext(ctx)
    }
    #endif

    #if os(watchOS)
    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        if let name = applicationContext["contactName"] as? String,
           let number = applicationContext["contactNumber"] as? String {
            EmergencyContact.current = EmergencyContact(name: name, number: number)
        } else {
            EmergencyContact.current = nil
        }
        Notifier.registerCategories()
    }
    #endif
}
