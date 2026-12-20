import SwiftUI

struct MonitorView: View {
    @ObservedObject private var pipeline = MonitoringPipeline.shared
    @ObservedObject private var responder = FallResponder.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let s = pipeline.summary
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if let p = responder.pending {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Possible fall", systemImage: "exclamationmark.triangle.fill")
                            .font(.headline).foregroundStyle(.orange)
                        Text("Recorded at \(p.fallAt.formatted(date: .omitted, time: .shortened)). Are you OK?")
                            .font(.footnote)
                        Button("I'm OK") { responder.confirmOK() }
                            .buttonStyle(.borderedProminent).tint(.green)
                        if let c = responder.contact {
                            Button("Call \(c.name)") { responder.callContact() }
                                .buttonStyle(.borderedProminent).tint(.red)
                        }
                    }
                    .padding(8)
                    .background(Color.orange.opacity(0.18), in: RoundedRectangle(cornerRadius: 12))
                }

                HStack(spacing: 6) {
                    Circle().fill(pipeline.available ? Color.green : Color.orange).frame(width: 9, height: 9)
                    Text(pipeline.available ? "Monitoring" : "Not available").font(.headline)
                }

                row("Walks today", "\(s.boutsToday)")
                row("Walking time", "\(Int(s.walkingMinutesToday)) min")
                row("Stumbles", "\(s.stumblesToday)")
                row("Unsteady alerts", "\(s.flagsToday)")
                if let c = s.lastCadence { row("Last cadence", "\(Int(c)) spm") }

                if s.baselineBouts < BaselineModel.minHistory {
                    VStack(alignment: .leading, spacing: 4) {
                        ProgressView(value: Double(s.baselineBouts), total: Double(BaselineModel.minHistory))
                        Text("Learning your normal walk (\(s.baselineBouts)/\(BaselineModel.minHistory))")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                } else {
                    Text("Baseline ready").font(.caption2).foregroundStyle(.secondary)
                }

                if responder.contact == nil {
                    Text("No emergency contact set. Add one in the iPhone app.")
                        .font(.caption2).foregroundStyle(.orange)
                }

                #if DEBUG
                Button("Test fall alert") {
                    responder.raiseAlert(for: GaitEvent(date: Date(), kind: .possibleFall, detail: "Test"))
                }
                #endif

                Button(pipeline.isWorking ? "Checking..." : "Check now") {
                    Task { await pipeline.runCycle(budget: 45) }
                }
                .disabled(pipeline.isWorking)
            }
            .padding(.horizontal, 4)
        }
        .task { await pipeline.start() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await pipeline.runCycle(budget: 45) } }
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).font(.footnote).foregroundStyle(.secondary)
            Spacer()
            Text(value).font(.footnote.weight(.semibold))
        }
    }
}
