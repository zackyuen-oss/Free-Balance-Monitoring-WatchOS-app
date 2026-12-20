import Foundation
import WatchKit

enum Refresh { static let id = "gait-refresh" }

/// The always-on loop: arm recorder -> read new samples -> analyse -> compare with baseline
/// -> store -> alert -> sync to iPhone. Runs from background refreshes and when the app opens.
@MainActor
final class MonitoringPipeline: ObservableObject {
    static let shared = MonitoringPipeline()

    struct Summary {
        var boutsToday = 0
        var walkingMinutesToday = 0.0
        var stumblesToday = 0
        var flagsToday = 0
        var lastCadence: Double?
        var baselineBouts = 0
        var lastRun: Date?
    }

    @Published var summary = Summary()
    @Published var isWorking = false
    let available = PassiveRecorder.isAvailable

    private let recorder = PassiveRecorder()
    private let store = WatchStore.shared

    func start() async {
        await Notifier.requestAuthorization()
        await runCycle(budget: 45)
        Self.scheduleNextRefresh()
    }

    /// `budget` caps how long one cycle may run (background refreshes only get a few seconds).
    func runCycle(budget: TimeInterval = 10) async {
        guard available, !isWorking else { return }
        isWorking = true
        defer { isWorking = false; refreshSummary() }

        recorder.armIfNeeded()
        FallResponder.shared.checkUnanswered()
        let began = Date()
        guard var cursor = store.lastProcessed else { store.lastProcessed = began; return }
        cursor = max(cursor, began.addingTimeInterval(-3 * 24 * 3600))     // recorder keeps ~3 days
        let limit = began.addingTimeInterval(-90)

        while limit.timeIntervalSince(cursor) > 120, Date().timeIntervalSince(began) < budget {
            let from = cursor
            let end = min(cursor.addingTimeInterval(1800), limit)           // 30-minute chunks
            let samples = await Task.detached(priority: .utility) { [recorder] in
                recorder.samples(from: from, to: end)
            }.value
            let result = GaitAnalyzer.analyze(samples)
            if let next = result.coveredUntil {
                process(result)
                cursor = next
            } else if end < limit {
                cursor = end                                                // gap / no data: skip ahead
            } else {
                break                                                       // wait for more data
            }
            store.lastProcessed = cursor
        }
        syncToPhone()
    }

    static func scheduleNextRefresh(afterMinutes m: Double = 30) {
        WKApplication.shared().scheduleBackgroundRefresh(
            withPreferredDate: Date().addingTimeInterval(m * 60),
            userInfo: Refresh.id as NSString) { _ in }
    }

    // MARK: - Processing

    private func process(_ r: AnalysisResult) {
        let history = store.snap.bouts
        var events = r.events
        var bouts = r.bouts
        for i in bouts.indices {
            let reasons = BaselineModel.evaluate(bouts[i], history: history)
            if !reasons.isEmpty {
                bouts[i].flagged = true
                events.append(GaitEvent(date: bouts[i].start, kind: .unsteadyWalking,
                                        detail: reasons.joined(separator: "; ")))
            }
        }
        store.add(bouts: bouts, events: events)
        alert(for: events)
    }

    private func alert(for new: [GaitEvent]) {
        if let fall = new.first(where: { $0.kind == .possibleFall }),
           fall.date.timeIntervalSinceNow > -3 * 3600, cooledDown("fall", 15 * 60) {
            FallResponder.shared.raiseAlert(for: fall)
        }
        let recent = store.snap.events.filter { $0.date > Date().addingTimeInterval(-24 * 3600) }
        if recent.filter({ $0.kind == .unsteadyWalking }).count >= 3, cooledDown("unsteady", 12 * 3600) {
            Notifier.send(
                title: "Walking less steady today",
                body: "Your walking has been less steady than usual several times today. Take care, and mention it to your doctor if it continues.")
        }
        if recent.filter({ $0.kind == .stumble }).count >= 3, cooledDown("stumbles", 12 * 3600) {
            Notifier.send(
                title: "Several stumbles today",
                body: "A few stumbles were recorded today. Take extra care on stairs and uneven ground.")
        }
    }

    private func cooledDown(_ key: String, _ seconds: TimeInterval) -> Bool {
        let k = "lastAlert.\(key)"
        if let last = UserDefaults.standard.object(forKey: k) as? Date,
           Date().timeIntervalSince(last) < seconds { return false }
        UserDefaults.standard.set(Date(), forKey: k)
        return true
    }

    func syncToPhone() {
        let p = store.snap.pending
        guard !p.bouts.isEmpty || !p.events.isEmpty else { return }
        if SyncManager.shared.send(p) { store.clearPending() }
    }

    func refreshSummary() {
        let today = Calendar.current.startOfDay(for: Date())
        let bouts = store.snap.bouts.filter { $0.start >= today }
        let events = store.snap.events.filter { $0.date >= today }
        summary = Summary(
            boutsToday: bouts.count,
            walkingMinutesToday: bouts.reduce(0) { $0 + $1.duration } / 60,
            stumblesToday: events.filter { $0.kind == .stumble }.count,
            flagsToday: events.filter { $0.kind == .unsteadyWalking || $0.kind == .possibleFall }.count,
            lastCadence: store.snap.bouts.last?.cadenceSPM,
            baselineBouts: store.snap.bouts.count,
            lastRun: Date())
    }
}
