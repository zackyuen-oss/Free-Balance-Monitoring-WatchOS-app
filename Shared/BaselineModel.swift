import Foundation

/// Compares a walking bout with the person's OWN recent history (robust z-scores).
/// Balance varies a lot between people, so "unusual for you" beats fixed cut-offs.
enum BaselineModel {
    static let minHistory = 20                       // bouts needed before flagging anything
    static let historyWindow: TimeInterval = 14 * 24 * 3600

    /// Returns human-readable reasons. Empty = nothing unusual (or baseline still learning).
    static func evaluate(_ bout: WalkingBout, history: [WalkingBout]) -> [String] {
        let h = history.filter {
            $0.start < bout.start && bout.start.timeIntervalSince($0.start) < historyWindow
        }
        guard h.count >= minHistory else { return [] }

        func z(_ v: Double, _ kp: KeyPath<WalkingBout, Double>) -> Double {
            let xs = h.map { $0[keyPath: kp] }
            let med = median(xs)
            let mad = median(xs.map { abs($0 - med) }) * 1.4826
            let scale = max(mad, 0.05 * abs(med), 1e-3)
            return (v - med) / scale
        }

        var reasons: [String] = []
        if z(bout.stepTimeCV, \.stepTimeCV) > 3 { reasons.append("Step timing more irregular than usual") }
        if z(bout.stepRegularity, \.stepRegularity) < -3 { reasons.append("Less rhythmic walking than usual") }
        if z(bout.cadenceSPM, \.cadenceSPM) < -3 { reasons.append("Slower cadence than usual") }
        if abs(z(bout.symmetry, \.symmetry)) > 3 { reasons.append("Left/right pattern changed") }
        if bout.stumbleCount >= 2 { reasons.append("Multiple stumbles") }

        return reasons.count >= 2 ? reasons : []
    }

    private static func median(_ x: [Double]) -> Double {
        let s = x.sorted()
        guard !s.isEmpty else { return 0 }
        return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
    }
}
