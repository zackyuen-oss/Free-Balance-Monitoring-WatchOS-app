import Foundation
import HealthKit

/// Reads Apple's own passive walking metrics (computed by the iPhone) for the doctor report.
@MainActor
final class HealthReader: ObservableObject {
    @Published var steadiness: [DailyValue] = []      // %
    @Published var asymmetry: [DailyValue] = []       // %
    @Published var doubleSupport: [DailyValue] = []   // %
    @Published var speed: [DailyValue] = []           // m/s
    @Published var falls = 0

    private let store = HKHealthStore()

    func load(days: Int) async {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let ids: [HKQuantityTypeIdentifier] = [
            .appleWalkingSteadiness, .walkingAsymmetryPercentage,
            .walkingDoubleSupportPercentage, .walkingSpeed, .numberOfTimesFallen
        ]
        let read: Set<HKObjectType> = Set(ids.map { HKQuantityType($0) as HKObjectType })
        do { try await store.requestAuthorization(toShare: [], read: read) } catch { return }

        steadiness = await daily(.appleWalkingSteadiness, unit: .percent(), option: .discreteAverage, days: days, scale: 100)
        asymmetry = await daily(.walkingAsymmetryPercentage, unit: .percent(), option: .discreteAverage, days: days, scale: 100)
        doubleSupport = await daily(.walkingDoubleSupportPercentage, unit: .percent(), option: .discreteAverage, days: days, scale: 100)
        speed = await daily(.walkingSpeed, unit: HKUnit.meter().unitDivided(by: .second()), option: .discreteAverage, days: days)
        let f = await daily(.numberOfTimesFallen, unit: .count(), option: .cumulativeSum, days: days)
        falls = Int(f.reduce(0) { $0 + $1.value })
    }

    private func daily(_ id: HKQuantityTypeIdentifier, unit: HKUnit, option: HKStatisticsOptions,
                       days: Int, scale: Double = 1) async -> [DailyValue] {
        let type = HKQuantityType(id)
        let end = Date()
        let start = Calendar.current.date(byAdding: .day, value: -days,
                                          to: Calendar.current.startOfDay(for: end))!
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end)
        return await withCheckedContinuation { cont in
            let q = HKStatisticsCollectionQuery(quantityType: type, quantitySamplePredicate: predicate,
                                                options: option, anchorDate: start,
                                                intervalComponents: DateComponents(day: 1))
            q.initialResultsHandler = { _, results, _ in
                var out: [DailyValue] = []
                results?.enumerateStatistics(from: start, to: end) { stat, _ in
                    let quantity = option.contains(.cumulativeSum) ? stat.sumQuantity() : stat.averageQuantity()
                    if let quantity {
                        out.append(DailyValue(date: stat.startDate, value: quantity.doubleValue(for: unit) * scale))
                    }
                }
                cont.resume(returning: out)
            }
            store.execute(q)
        }
    }
}
