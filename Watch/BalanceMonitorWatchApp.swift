import SwiftUI
import WatchKit
import UserNotifications

final class AppDelegate: NSObject, WKApplicationDelegate, UNUserNotificationCenterDelegate {
    func applicationDidFinishLaunching() {
        UNUserNotificationCenter.current().delegate = self
        Notifier.registerCategories()
    }

    // Show alerts even when the app is open.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    // Buttons on the fall alert.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse) async {
        switch response.actionIdentifier {
        case Notifier.actionOK: await FallResponder.shared.confirmOK()
        case Notifier.actionCall: await FallResponder.shared.callContact()
        default: break      // tapping the alert itself opens the app, which shows the same two buttons
        }
    }
}

@main
struct BalanceMonitorWatchApp: App {
    @WKApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    init() { _ = SyncManager.shared }

    var body: some Scene {
        WindowGroup { MonitorView() }
            .backgroundTask(.appRefresh(Refresh.id)) {
                await MonitoringPipeline.shared.runCycle()
                await MonitoringPipeline.scheduleNextRefresh()
            }
    }
}
