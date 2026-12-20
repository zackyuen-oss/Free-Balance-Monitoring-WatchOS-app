import SwiftUI
import Charts

struct DashboardView: View {
    @ObservedObject private var store = PhoneStore.shared
    @StateObject private var health = HealthReader()
    @State private var days = 30
    @State private var shareItems: [URL] = []
    @State private var showShare = false
    @State private var exportError = false

    private var data: ReportData {
        let end = Date()
        let start = Calendar.current.date(byAdding: .day, value: -days, to: end)!
        return ReportData(
            days: days, start: start, end: end,
            bouts: store.bouts.filter { $0.start >= start },
            events: store.events.filter { $0.date >= start },
            steadiness: health.steadiness, asymmetry: health.asymmetry,
            doubleSupport: health.doubleSupport, speed: health.speed,
            fallsLoggedInHealth: health.falls)
    }

    var body: some View {
        let d = data
        NavigationStack {
            List {
                Section {
                    Picker("Period", selection: $days) {
                        Text("7 days").tag(7)
                        Text("30 days").tag(30)
                        Text("90 days").tag(90)
                    }
                    .pickerStyle(.segmented)
                }

                Section("Summary") {
                    LabeledContent("Walking bouts", value: "\(d.bouts.count)")
                    LabeledContent("Walking time", value: "\(Int(d.walkingMinutes)) min")
                    LabeledContent("Stumbles", value: "\(d.stumbles)")
                    LabeledContent("Unsteady episodes", value: "\(d.unsteadyEpisodes)")
                    LabeledContent("Possible falls", value: "\(d.possibleFalls)")
                    if let s = d.avgSteadiness {
                        LabeledContent("Apple Walking Steadiness", value: "\(Int(s))% (\(ReportData.steadinessLabel(s)))")
                    }
                }

                if !d.dailyStepCV.isEmpty {
                    Section("Step-time variability (lower = steadier)") {
                        Chart(d.dailyStepCV) {
                            LineMark(x: .value("Day", $0.date), y: .value("%", $0.value))
                            PointMark(x: .value("Day", $0.date), y: .value("%", $0.value))
                        }
                        .frame(height: 160)
                    }
                }

                Section("Recent events") {
                    if d.events.isEmpty {
                        Text("Nothing unusual recorded yet.").foregroundStyle(.secondary)
                    }
                    ForEach(d.events.prefix(20)) { e in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(e.kind.title).font(.subheadline.weight(.semibold))
                                Spacer()
                                Text(e.date.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Text(e.detail).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }

                Section {
                    NavigationLink {
                        ContactSettingsView()
                    } label: {
                        LabeledContent("Emergency contact", value: EmergencyContact.current?.name ?? "Not set")
                    }
                } footer: {
                    Text("Shown as a one-tap call on the watch's fall alert.")
                }

                Section {
                    Button { share([ReportGenerator.pdf(for: d)]) } label: {
                        Label("PDF report", systemImage: "doc.richtext")
                    }
                    Button { share(ExportService.csvFiles(for: d)) } label: {
                        Label("CSV files (bouts, events, daily)", systemImage: "tablecells")
                    }
                    Button { share([ExportService.xlsx(for: d)]) } label: {
                        Label("Excel workbook (.xlsx)", systemImage: "tablecells.badge.ellipsis")
                    }
                } header: {
                    Text("Export for your \(days)-day period")
                } footer: {
                    Text("Exported files are not encrypted. Share them only with people you trust. Wellness information only, not a diagnosis.")
                }
            }
            .navigationTitle("Balance")
            .task(id: days) { await health.load(days: days) }
            .sheet(isPresented: $showShare) {
                ShareSheet(items: shareItems).presentationDetents([.medium, .large])
            }
            .alert("Couldn't create the export file.", isPresented: $exportError) {
                Button("OK", role: .cancel) {}
            }
        }
    }

    private func share(_ urls: [URL?]) {
        let files = urls.compactMap { $0 }
        guard !files.isEmpty else { exportError = true; return }
        shareItems = files
        showShare = true
    }
}
