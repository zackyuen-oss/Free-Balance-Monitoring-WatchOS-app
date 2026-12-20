import Foundation

/// One continuous stretch of walking (>= 30 s) with gait features.
struct WalkingBout: Codable, Identifiable, Hashable {
    var id = UUID()
    var start: Date
    var duration: TimeInterval      // seconds
    var cadenceSPM: Double          // steps per minute
    var stepTimeCV: Double          // % variability of step intervals (higher = less steady)
    var stepRegularity: Double      // 0...1 autocorrelation at the step lag (higher = more rhythmic)
    var strideRegularity: Double    // 0...1 autocorrelation at the stride lag
    var symmetry: Double            // step / stride regularity, ~1 = symmetric
    var rmsAccel: Double            // g
    var jerkRMS: Double             // g/s
    var stumbleCount: Int
    var flagged: Bool = false       // unusual vs. this person's own baseline
}

enum EventKind: String, Codable {
    case stumble, unsteadyWalking, possibleFall, fallResponse

    var title: String {
        switch self {
        case .stumble: return "Stumble"
        case .unsteadyWalking: return "Unsteady walking"
        case .possibleFall: return "Possible fall"
        case .fallResponse: return "Fall check response"
        }
    }
}

struct GaitEvent: Codable, Identifiable, Hashable {
    var id = UUID()
    var date: Date
    var kind: EventKind
    var detail: String
}

/// What the watch sends to the iPhone.
struct SyncPayload: Codable {
    var bouts: [WalkingBout]
    var events: [GaitEvent]
}
