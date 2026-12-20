import SwiftUI
import Charts

/// Printable one-page summary for a clinician. Always rendered in light mode.
struct ReportView: View {
    let data: ReportData

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Walking & balance report").font(.title.bold())
            Text("Period: \(data.start.formatted(date: .abbreviated, time: .omitted)) to \(data.end.formatted(date: .abbreviated, time: .omitted))  |  Generated \(Date().formatted(date: .abbreviated, time: .shortened))")
                .font(.caption).foregroundStyle(.secondary)
            Divider()

            Grid(alignment: .leading, horizontalSpacing: 28, verticalSpacing: 10) {
                GridRow {
                    item("Walking bouts", "\(data.bouts.count)")
                    item("Walking time", "\(Int(data.walkingMinutes)) min")
                    item("Avg cadence", data.avgCadence.map { "\(Int($0)) steps/min" } ?? "n/a")
                }
                GridRow {
                    item("Avg step-time variability", data.avgStepCV.map { String(format: "%.1f %%", $0) } ?? "n/a")
                    item("Stumbles", "\(data.stumbles)")
                    item("Unsteady episodes", "\(data.unsteadyEpisodes)")
                }
                GridRow {
                    item("Possible falls", "\(data.possibleFalls)")
                    item("Falls in Apple Health", "\(data.fallsLoggedInHealth)")
                    item("Apple Walking Steadiness", data.avgSteadiness.map { "\(Int($0))% (\(ReportData.steadinessLabel($0)))" } ?? "n/a")
                }
            }

            Text("Points to discuss").font(.headline)
            ForEach(data.observations, id: \.self) { Text("• \($0)").font(.callout) }

            if !data.dailyStepCV.isEmpty {
                Text("Step-time variability by day (lower = steadier)").font(.headline)
                Chart(data.dailyStepCV) {
                    LineMark(x: .value("Day", $0.date), y: .value("Variability %", $0.value))
                    PointMark(x: .value("Day", $0.date), y: .value("Variability %", $0.value))
                }
                .frame(height: 130)
            }

            if !data.steadiness.isEmpty {
                Text("Apple Walking Steadiness by day (%)").font(.headline)
                Chart(data.steadiness) {
                    LineMark(x: .value("Day", $0.date), y: .value("Steadiness %", $0.value))
                }
                .chartYScale(domain: 0...100)
                .frame(height: 130)
            }

            if !data.events.isEmpty {
                Text("Recorded events").font(.headline)
                ForEach(Array(data.events.sorted { $0.date > $1.date }.prefix(25))) { e in
                    HStack(alignment: .top) {
                        Text(e.date.formatted(date: .abbreviated, time: .shortened)).font(.caption).frame(width: 120, alignment: .leading)
                        Text(e.kind.title).font(.caption.weight(.semibold)).frame(width: 110, alignment: .leading)
                        Text(e.detail).font(.caption)
                    }
                }
            }

            Divider()
            Text("Generated from wrist-worn accelerometer data by a consumer wellness app. It is not a medical device and does not diagnose or predict falls. Wrist-based gait measures are approximate and are affected by arm swing, carried items and walking aids. Please interpret together with a clinical assessment.")
                .font(.caption2).foregroundStyle(.secondary)
        }
        .padding(32)
        .frame(width: 612, alignment: .leading)
        .background(Color.white)
        .foregroundStyle(Color.black)
        .environment(\.colorScheme, .light)
    }

    private func item(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.headline)
        }
    }
}

@MainActor
enum ReportGenerator {
    /// Renders the report to a PDF in the temp folder (single tall page).
    static func pdf(for data: ReportData) -> URL? {
        let renderer = ImageRenderer(content: ReportView(data: data))
        let f = DateFormatter(); f.dateFormat = "yyyyMMdd"
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Balance_Report_\(f.string(from: Date())).pdf")
        var ok = false
        renderer.render { size, draw in
            var box = CGRect(origin: .zero, size: size)
            guard let ctx = CGContext(url as CFURL, mediaBox: &box, nil) else { return }
            ctx.beginPDFPage(nil)
            draw(ctx)
            ctx.endPDFPage()
            ctx.closePDF()
            ok = true
        }
        return ok ? url : nil
    }
}
