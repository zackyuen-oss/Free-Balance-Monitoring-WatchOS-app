import Foundation

/// Small on-watch store: last 30 days of bouts/events (used as the personal baseline)
/// plus anything not yet delivered to the iPhone.
@MainActor
final class WatchStore {
    static let shared = WatchStore()

    struct Snapshot: Codable {
        var bouts: [WalkingBout] = []
        var events: [GaitEvent] = []
        var pending = SyncPayload(bouts: [], events: [])
    }

    private(set) var snap = Snapshot()
    private let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("monitor.json")

    init() {
        if let data = try? Data(contentsOf: url),
           let s = try? JSONDecoder().decode(Snapshot.self, from: data) { snap = s }
    }

    var lastProcessed: Date? {
        get { UserDefaults.standard.object(forKey: "lastProcessed") as? Date }
        set { UserDefaults.standard.set(newValue, forKey: "lastProcessed") }
    }

    func add(bouts: [WalkingBout], events: [GaitEvent]) {
        snap.bouts += bouts
        snap.events += events
        snap.pending.bouts += bouts
        snap.pending.events += events
        let cutoff = Date().addingTimeInterval(-30 * 24 * 3600)
        snap.bouts.removeAll { $0.start < cutoff }
        snap.events.removeAll { $0.date < cutoff }
        save()
    }

    func clearPending() {
        snap.pending = SyncPayload(bouts: [], events: [])
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(snap) { try? data.write(to: url, options: .atomic) }
    }
}
