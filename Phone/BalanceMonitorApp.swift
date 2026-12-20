import SwiftUI

@main
struct BalanceMonitorApp: App {
    init() { _ = SyncManager.shared }

    var body: some Scene {
        WindowGroup { DashboardView() }
    }
}
