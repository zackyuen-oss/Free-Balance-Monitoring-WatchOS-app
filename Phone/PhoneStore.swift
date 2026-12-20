import Foundation

/// Long-term history on the iPhone (what the doctor report is built from).
@MainActor
final class PhoneStore: ObservableObject {
    static let shared = PhoneStore()

    @Published private(set) var bouts: [WalkingBout] = []
    @Published private(set) var events: [GaitEvent] = []

    private struct Snapshot: Codable { var bouts: [WalkingBout]; var events: [GaitEvent] }
    private let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("gait.json")

    init() {
        if let data = try? Data(contentsOf: url),
           let s = try? JSONDecoder().decode(Snapshot.self, from: data) {
            bouts = s.bouts
            events = s.events
        }
    }

    func merge(_ p: SyncPayload) {
        let boutIDs = Set(bouts.map(\.id)), eventIDs = Set(events.map(\.id))
        bouts += p.bouts.filter { !boutIDs.contains($0.id) }
        events += p.events.filter { !eventIDs.contains($0.id) }
        bouts.sort { $0.start < $1.start }
        events.sort { $0.date > $1.date }
        if let data = try? JSONEncoder().encode(Snapshot(bouts: bouts, events: events)) {
            try? data.write(to: url, options: .atomic)
        }
    }
}
