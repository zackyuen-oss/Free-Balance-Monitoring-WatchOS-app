import Foundation

struct AccelSample: Sendable {
    var t: TimeInterval   // seconds since 1970
    var x: Double         // g
    var y: Double
    var z: Double
}

struct AnalysisResult {
    var bouts: [WalkingBout] = []
    var events: [GaitEvent] = []
    /// Everything before this time has been fully analysed. Nil = not enough data yet.
    var coveredUntil: Date?
}

/// Turns raw 50 Hz wrist accelerometer data into walking bouts, gait features,
/// stumble candidates and possible-fall candidates.
///
/// IMPORTANT: every threshold in `Config` is a starting guess. Calibrate them with
/// your own recorded data (normal walks, deliberate stumbles, shuffling, sitting down).
enum GaitAnalyzer {
    static let fs = 50.0
    static let windowSeconds = 10.0
    static let lookahead = 3            // windows kept back so falls can be checked for stillness

    struct Config {
        var walkStd: ClosedRange<Double> = 0.04...1.5   // g, dynamic motion range that can be walking
        var minStepRegularity = 0.30
        var stumblePeakG = 2.0
        var stumblePeakRatio = 5.0
        var impactG = 3.5
        var stillStd = 0.03
        var minBoutWindows = 3                          // 30 s
    }

    private struct Win {
        var start: TimeInterval
        var valid = false
        var std = 0.0
        var rawStd = 0.0
        var peakDyn = 0.0
        var peakRaw = 0.0
        var peakTime = 0.0
        var walking = false
        var cadence = 0.0
        var r1 = 0.0
        var r2 = 0.0
        var jerk = 0.0
        var intervals: [Double] = []
    }

    static func analyze(_ samples: [AccelSample], config: Config = Config()) -> AnalysisResult {
        guard let first = samples.first, let last = samples.last else { return AnalysisResult() }
        let t0 = first.t
        let nFull = Int((last.t - t0) / windowSeconds)      // last partial window is dropped
        let emitCount = nFull - lookahead
        guard emitCount > 0 else { return AnalysisResult() }

        var groups = [[AccelSample]](repeating: [], count: nFull)
        for s in samples {
            let k = Int((s.t - t0) / windowSeconds)
            if k >= 0 && k < nFull { groups[k].append(s) }
        }
        let wins = groups.enumerated().map {
            analyzeWindow($0.element, start: t0 + Double($0.offset) * windowSeconds, config)
        }

        var events: [GaitEvent] = []
        var stumbleWindows = Set<Int>()

        for i in 0..<emitCount where wins[i].valid {
            let w = wins[i]

            // Possible fall: hard impact right after activity, then ~30 s of stillness.
            if w.peakRaw > config.impactG, i > 0, wins[i - 1].valid,
               wins[i - 1].std >= config.walkStd.lowerBound {
                let after = wins[(i + 1)...(i + lookahead)]
                if after.allSatisfy({ $0.valid && $0.rawStd < config.stillStd }) {
                    events.append(GaitEvent(
                        date: Date(timeIntervalSince1970: w.peakTime),
                        kind: .possibleFall,
                        detail: String(format: "Impact of %.1f g followed by about 30 s of stillness", w.peakRaw)))
                    continue
                }
            }

            // Stumble: sharp jolt in or next to walking.
            let threshold = max(config.stumblePeakG, config.stumblePeakRatio * w.std)
            let nearWalking = w.walking || (i > 0 && wins[i - 1].walking) || wins[i + 1].walking
            if w.peakDyn > threshold && nearWalking {
                stumbleWindows.insert(i)
                events.append(GaitEvent(
                    date: Date(timeIntervalSince1970: w.peakTime),
                    kind: .stumble,
                    detail: String(format: "Sudden jolt of %.1f g during walking", w.peakDyn)))
            }
        }

        var bouts: [WalkingBout] = []
        var i = 0
        while i < emitCount {
            guard wins[i].walking else { i += 1; continue }
            var j = i
            while j + 1 < emitCount && wins[j + 1].walking { j += 1 }
            if j - i + 1 >= config.minBoutWindows {
                let stumbles = stumbleWindows.filter { $0 >= i - 1 && $0 <= j + 1 }.count
                if let b = makeBout(wins[i...j], stumbles: stumbles) { bouts.append(b) }
            }
            i = j + 1
        }

        return AnalysisResult(
            bouts: bouts,
            events: events,
            coveredUntil: Date(timeIntervalSince1970: t0 + Double(emitCount) * windowSeconds))
    }

    // MARK: - Window analysis

    private static func analyzeWindow(_ g: [AccelSample], start: TimeInterval, _ c: Config) -> Win {
        var w = Win(start: start)
        guard g.count >= Int(windowSeconds * fs * 0.8) else { return w }
        w.valid = true

        let mag = g.map { ($0.x * $0.x + $0.y * $0.y + $0.z * $0.z).squareRoot() }
        w.peakRaw = mag.max() ?? 0

        let gravity = movingAverage(mag, Int(fs))                 // ~1 s window removes gravity/posture
        let dyn = zip(mag, gravity).map { $0 - $1 }
        w.rawStd = std(dyn)
        if let idx = dyn.indices.max(by: { abs(dyn[$0]) < abs(dyn[$1]) }) {
            w.peakDyn = abs(dyn[idx])
            w.peakTime = g[idx].t
        }

        let s = movingAverage(dyn, 5)
        w.std = std(s)
        guard c.walkStd.contains(w.std) else { return w }

        let n = s.count
        let mean = s.reduce(0, +) / Double(n)
        let z = s.map { $0 - mean }
        let denom = z.reduce(0) { $0 + $1 * $1 } / Double(n)
        guard denom > 1e-9 else { return w }

        func ac(_ lag: Int) -> Double {
            var sum = 0.0
            for i in 0..<(n - lag) { sum += z[i] * z[i + lag] }
            return (sum / Double(n - lag)) / denom
        }

        var stepLag = 20, stepVal = -1.0
        for lag in 20...45 {                    // 0.4 - 0.9 s per step = 67 - 150 steps/min
            let v = ac(lag)
            if v > stepVal { stepVal = v; stepLag = lag }
        }
        var strideVal = -1.0
        for lag in (stepLag * 2 - 4)...min(stepLag * 2 + 4, 95) {
            strideVal = max(strideVal, ac(lag))
        }

        w.r1 = stepVal
        w.r2 = strideVal
        w.cadence = 60 * fs / Double(stepLag)
        w.walking = stepVal >= c.minStepRegularity
        guard w.walking else { return w }

        var acc = 0.0
        for i in 1..<n { let d = (s[i] - s[i - 1]) * fs; acc += d * d }
        w.jerk = (acc / Double(n - 1)).squareRoot()

        let thr = 0.5 * w.std
        var lastPeak = -100
        var times: [Double] = []
        for i in 1..<(n - 1) where s[i] > thr && s[i] >= s[i - 1] && s[i] > s[i + 1] {
            if i - lastPeak >= 15 { times.append(g[i].t); lastPeak = i }
        }
        w.intervals = zip(times.dropFirst(), times).map { $0 - $1 }
        return w
    }

    private static func makeBout(_ ws: ArraySlice<Win>, stumbles: Int) -> WalkingBout? {
        func avg(_ kp: KeyPath<Win, Double>) -> Double {
            ws.map { $0[keyPath: kp] }.reduce(0, +) / Double(ws.count)
        }
        let intervals = ws.flatMap { $0.intervals }.filter { (0.25...1.5).contains($0) }
        guard intervals.count >= 8 else { return nil }
        let m = intervals.reduce(0, +) / Double(intervals.count)
        let cv = std(intervals) / m * 100
        let r1 = avg(\.r1), r2 = avg(\.r2)
        return WalkingBout(
            start: Date(timeIntervalSince1970: ws.first!.start),
            duration: Double(ws.count) * windowSeconds,
            cadenceSPM: avg(\.cadence),
            stepTimeCV: cv,
            stepRegularity: r1,
            strideRegularity: r2,
            symmetry: r2 > 0.05 ? min(max(r1 / r2, 0), 3) : 1,
            rmsAccel: avg(\.std),
            jerkRMS: avg(\.jerk),
            stumbleCount: stumbles)
    }

    // MARK: - Helpers

    private static func movingAverage(_ x: [Double], _ w: Int) -> [Double] {
        guard w > 1, x.count > w else { return x }
        var prefix = [0.0]
        prefix.reserveCapacity(x.count + 1)
        for v in x { prefix.append(prefix[prefix.count - 1] + v) }
        let half = w / 2
        return (0..<x.count).map { i in
            let lo = max(0, i - half), hi = min(x.count, i + half + 1)
            return (prefix[hi] - prefix[lo]) / Double(hi - lo)
        }
    }

    private static func std(_ x: [Double]) -> Double {
        guard x.count > 1 else { return 0 }
        let m = x.reduce(0, +) / Double(x.count)
        let v = x.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(x.count - 1)
        return v.squareRoot()
    }
}
