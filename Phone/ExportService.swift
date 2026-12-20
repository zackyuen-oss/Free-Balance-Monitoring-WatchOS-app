import Foundation

// MARK: - Tabular model shared by CSV and Excel

enum Cell {
    case text(String)
    case number(Double)
    case date(Date)      // date and time
    case day(Date)       // date only
    case empty
}

struct Table {
    let name: String          // sheet name (max 31 chars) / file name part
    let header: [String]
    let rows: [[Cell]]
}

enum ExportTables {
    static func summary(_ d: ReportData) -> Table {
        func num(_ v: Double?) -> Cell { v.map { Cell.number($0) } ?? .empty }
        var rows: [[Cell]] = [
            [.text("Period start"), .day(d.start)],
            [.text("Period end"), .day(d.end)],
            [.text("Generated"), .date(Date())],
            [.text("Walking bouts"), .number(Double(d.bouts.count))],
            [.text("Walking time (min)"), .number(d.walkingMinutes)],
            [.text("Average cadence (steps/min)"), num(d.avgCadence)],
            [.text("Average step-time variability (%)"), num(d.avgStepCV)],
            [.text("Stumbles"), .number(Double(d.stumbles))],
            [.text("Unsteady episodes"), .number(Double(d.unsteadyEpisodes))],
            [.text("Possible falls"), .number(Double(d.possibleFalls))],
            [.text("Falls logged in Apple Health"), .number(Double(d.fallsLoggedInHealth))],
            [.text("Average Apple Walking Steadiness (%)"), num(d.avgSteadiness)]
        ]
        for o in d.observations { rows.append([.text("Point to discuss"), .text(o)]) }
        rows.append([.text("Note"), .text("Wellness information from wrist accelerometer data. Not a medical device and not a diagnosis.")])
        return Table(name: "Summary", header: ["Item", "Value"], rows: rows)
    }

    static func bouts(_ d: ReportData) -> Table {
        Table(name: "Walking bouts",
              header: ["Start", "Duration (s)", "Cadence (steps/min)", "Step-time variability (%)",
                       "Step regularity", "Stride regularity", "Symmetry", "RMS accel (g)",
                       "Jerk RMS (g/s)", "Stumbles", "Flagged unusual"],
              rows: d.bouts.map { b in
                  [.date(b.start), .number(b.duration), .number(b.cadenceSPM), .number(b.stepTimeCV),
                   .number(b.stepRegularity), .number(b.strideRegularity), .number(b.symmetry),
                   .number(b.rmsAccel), .number(b.jerkRMS), .number(Double(b.stumbleCount)),
                   .text(b.flagged ? "Yes" : "No")]
              })
    }

    static func events(_ d: ReportData) -> Table {
        Table(name: "Events",
              header: ["Date", "Type", "Detail"],
              rows: d.events.sorted { $0.date > $1.date }.map {
                  [.date($0.date), .text($0.kind.title), .text($0.detail)]
              })
    }

    static func daily(_ d: ReportData) -> Table {
        let cal = Calendar.current
        func byDay(_ v: [DailyValue]) -> [Date: Double] {
            Dictionary(v.map { (cal.startOfDay(for: $0.date), $0.value) }, uniquingKeysWith: { a, _ in a })
        }
        let st = byDay(d.steadiness), asy = byDay(d.asymmetry)
        let ds = byDay(d.doubleSupport), sp = byDay(d.speed)
        let days = Set(st.keys).union(asy.keys).union(ds.keys).union(sp.keys).sorted()
        func c(_ v: Double?) -> Cell { v.map { Cell.number($0) } ?? .empty }
        return Table(name: "Daily health",
                     header: ["Day", "Walking steadiness (%)", "Walking asymmetry (%)",
                              "Double support (%)", "Walking speed (m/s)"],
                     rows: days.map { [.day($0), c(st[$0]), c(asy[$0]), c(ds[$0]), c(sp[$0])] })
    }
}

// MARK: - Export entry points

@MainActor
enum ExportService {
    private static var stamp: String {
        let f = DateFormatter(); f.dateFormat = "yyyyMMdd"
        return f.string(from: Date())
    }

    /// One CSV per table (bouts, events, daily health). UTF-8 with BOM so Excel reads it correctly.
    static func csvFiles(for d: ReportData) -> [URL] {
        [ExportTables.bouts(d), ExportTables.events(d), ExportTables.daily(d)].compactMap { t in
            let name = t.name.lowercased().replacingOccurrences(of: " ", with: "_")
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("Balance_\(name)_\(stamp).csv")
            let text = "\u{FEFF}" + csv(t)
            do { try text.write(to: url, atomically: true, encoding: .utf8); return url } catch { return nil }
        }
    }

    /// One .xlsx workbook with four sheets: Summary, Walking bouts, Events, Daily health.
    static func xlsx(for d: ReportData) -> URL? {
        let data = XLSXWriter.workbook(sheets: [
            ExportTables.summary(d), ExportTables.bouts(d), ExportTables.events(d), ExportTables.daily(d)
        ])
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Balance_report_\(stamp).xlsx")
        do { try data.write(to: url, options: .atomic); return url } catch { return nil }
    }

    // MARK: CSV

    static func csv(_ t: Table) -> String {
        let iso = ISO8601DateFormatter()
        iso.timeZone = .current
        let dayFmt = DateFormatter()
        dayFmt.dateFormat = "yyyy-MM-dd"

        func quote(_ s: String) -> String {
            guard s.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) else { return s }
            return "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        func field(_ c: Cell) -> String {
            switch c {
            case .text(let s): return quote(s)
            case .number(let v): return v.isFinite ? String(round(v * 10000) / 10000) : ""
            case .date(let d): return iso.string(from: d)
            case .day(let d): return dayFmt.string(from: d)
            case .empty: return ""
            }
        }
        var lines = [t.header.map(quote).joined(separator: ",")]
        for row in t.rows { lines.append(row.map(field).joined(separator: ",")) }
        return lines.joined(separator: "\r\n") + "\r\n"
    }
}
