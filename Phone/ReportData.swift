import Foundation

struct DailyValue: Identifiable, Hashable {
    let id = UUID()
    let date: Date
    let value: Double
}

private func mean(_ x: [Double]) -> Double? { x.isEmpty ? nil : x.reduce(0, +) / Double(x.count) }

struct ReportData {
    var days: Int
    var start: Date
    var end: Date
    var bouts: [WalkingBout]
    var events: [GaitEvent]
    var steadiness: [DailyValue]
    var asymmetry: [DailyValue]
    var doubleSupport: [DailyValue]
    var speed: [DailyValue]
    var fallsLoggedInHealth: Int

    var walkingMinutes: Double { bouts.reduce(0) { $0 + $1.duration } / 60 }
    var avgCadence: Double? { mean(bouts.map(\.cadenceSPM)) }
    var avgStepCV: Double? { mean(bouts.map(\.stepTimeCV)) }
    var avgSteadiness: Double? { mean(steadiness.map(\.value)) }
    var stumbles: Int { events.filter { $0.kind == .stumble }.count }
    var unsteadyEpisodes: Int { events.filter { $0.kind == .unsteadyWalking }.count }
    var possibleFalls: Int { events.filter { $0.kind == .possibleFall }.count }

    static func steadinessLabel(_ pct: Double) -> String {
        // Apple's published ranges: OK 52-100, Low 21-51, Very Low 0-20
        pct >= 52 ? "OK" : (pct >= 21 ? "Low" : "Very Low")
    }

    var dailyStepCV: [DailyValue] {
        let cal = Calendar.current
        let groups = Dictionary(grouping: bouts) { cal.startOfDay(for: $0.start) }
        return groups
            .map { DailyValue(date: $0.key, value: $0.value.map(\.stepTimeCV).reduce(0, +) / Double($0.value.count)) }
            .sorted { $0.date < $1.date }
    }

    /// Plain-language points a clinician can skim. Descriptive only, no diagnosis.
    var observations: [String] {
        var out: [String] = []
        let mid = start.addingTimeInterval(end.timeIntervalSince(start) / 2)
        let a = bouts.filter { $0.start < mid }, b = bouts.filter { $0.start >= mid }
        if a.count >= 5, b.count >= 5,
           let cvA = mean(a.map(\.stepTimeCV)), let cvB = mean(b.map(\.stepTimeCV)),
           let cadA = mean(a.map(\.cadenceSPM)), let cadB = mean(b.map(\.cadenceSPM)) {
            let cvChange = cvA > 0 ? (cvB - cvA) / cvA * 100 : 0
            let cadChange = cadA > 0 ? (cadB - cadA) / cadA * 100 : 0
            if abs(cvChange) >= 15 {
                out.append("Step-time variability \(cvChange > 0 ? "rose" : "fell") about \(Int(abs(cvChange)))% in the second half of the period.")
            }
            if abs(cadChange) >= 10 {
                out.append("Walking cadence \(cadChange > 0 ? "rose" : "fell") about \(Int(abs(cadChange)))% in the second half of the period.")
            }
        }
        if stumbles > 0 { out.append("\(stumbles) possible stumble\(stumbles == 1 ? "" : "s") recorded.") }
        if unsteadyEpisodes > 0 { out.append("\(unsteadyEpisodes) walking bout\(unsteadyEpisodes == 1 ? "" : "s") were less steady than this person's own usual pattern.") }
        if possibleFalls > 0 { out.append("\(possibleFalls) possible fall event\(possibleFalls == 1 ? "" : "s") flagged for review (impact followed by stillness).") }
        if fallsLoggedInHealth > 0 { out.append("Apple Health logged \(fallsLoggedInHealth) fall\(fallsLoggedInHealth == 1 ? "" : "s") in this period.") }
        if let s = avgSteadiness { out.append("Average Apple Walking Steadiness was \(Int(s))% (\(Self.steadinessLabel(s))).") }
        if out.isEmpty { out.append("No notable changes were detected in this period.") }
        return out
    }
}
