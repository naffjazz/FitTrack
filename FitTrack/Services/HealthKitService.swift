import Foundation
import HealthKit

struct WorkoutSummary: Identifiable, Hashable {
    var id: UUID
    var name: String
    var start: Date
    var end: Date
    var activeKcal: Double
    var minutes: Double { end.timeIntervalSince(start) / 60 }
}

struct DayActivity: Equatable {
    var steps: Double = 0
    var activeEnergyKcal: Double = 0
    var workouts: [WorkoutSummary] = []
}

struct BodyMassSample: Hashable {
    var id: UUID
    var date: Date
    var kg: Double
}

/// Read-only access to the data the app needs. Mockable for previews and tests.
protocol HealthDataProviding {
    var isAvailable: Bool { get }
    func requestAuthorization() async throws
    func activity(from start: Date, to end: Date) async throws -> DayActivity
    func bodyMass(since start: Date) async throws -> [BodyMassSample]
}

/// HealthKit wrapper. Requests read access only: workouts, steps, active energy, body mass.
final class HealthKitService: HealthDataProviding {
    static let shared = HealthKitService()
    private let store = HKHealthStore()

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    private var readTypes: Set<HKObjectType> {
        [
            HKObjectType.workoutType(),
            HKQuantityType(.stepCount),
            HKQuantityType(.activeEnergyBurned),
            HKQuantityType(.bodyMass),
        ]
    }

    /// Shows the Health permission sheet the first time. iOS never reveals whether
    /// read access was denied; denied data simply comes back empty.
    func requestAuthorization() async throws {
        guard isAvailable else { return }
        try await store.requestAuthorization(toShare: [], read: readTypes)
    }

    func activity(from start: Date, to end: Date) async throws -> DayActivity {
        guard isAvailable else { return DayActivity() }
        async let steps = cumulativeSum(.stepCount, unit: .count(), start: start, end: end)
        async let energy = cumulativeSum(.activeEnergyBurned, unit: .kilocalorie(), start: start, end: end)
        async let workouts = workouts(from: start, to: end)
        return try await DayActivity(steps: steps, activeEnergyKcal: energy, workouts: workouts)
    }

    func bodyMass(since start: Date) async throws -> [BodyMassSample] {
        guard isAvailable else { return [] }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: nil)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(.bodyMass), predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .forward)])
        let samples = try await descriptor.result(for: store)
        return samples.map { BodyMassSample(id: $0.uuid, date: $0.startDate, kg: $0.quantity.doubleValue(for: .gramUnit(with: .kilo))) }
    }

    // MARK: Private

    private func cumulativeSum(_ id: HKQuantityTypeIdentifier, unit: HKUnit, start: Date, end: Date) async throws -> Double {
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        let descriptor = HKStatisticsQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(id), predicate: predicate),
            options: .cumulativeSum)
        do {
            let stats = try await descriptor.result(for: store)
            return stats?.sumQuantity()?.doubleValue(for: unit) ?? 0
        } catch let error as HKError where error.code == .errorNoData {
            return 0
        }
    }

    private func workouts(from start: Date, to end: Date) async throws -> [WorkoutSummary] {
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout(predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .forward)])
        let workouts = try await descriptor.result(for: store)
        return workouts.map { w in
            let kcal = w.statistics(for: HKQuantityType(.activeEnergyBurned))?
                .sumQuantity()?.doubleValue(for: .kilocalorie()) ?? 0
            return WorkoutSummary(id: w.uuid, name: w.workoutActivityType.displayName,
                                  start: w.startDate, end: w.endDate, activeKcal: kcal)
        }
    }
}

/// Stand-in used by previews (and the simulator when you want fake data).
struct MockHealthData: HealthDataProviding {
    var isAvailable: Bool { true }
    func requestAuthorization() async throws {}
    func activity(from start: Date, to end: Date) async throws -> DayActivity {
        DayActivity(steps: 6420, activeEnergyKcal: 410, workouts: [
            WorkoutSummary(id: UUID(), name: "Strength training",
                           start: start.addingTimeInterval(7 * 3600),
                           end: start.addingTimeInterval(7 * 3600 + 2900), activeKcal: 260)
        ])
    }
    func bodyMass(since start: Date) async throws -> [BodyMassSample] { [] }
}

extension HKWorkoutActivityType {
    var displayName: String {
        switch self {
        case .traditionalStrengthTraining: "Strength training"
        case .functionalStrengthTraining: "Functional strength"
        case .highIntensityIntervalTraining: "HIIT"
        case .running: "Run"
        case .walking: "Walk"
        case .cycling: "Cycling"
        case .swimming: "Swim"
        case .rowing: "Rowing"
        case .elliptical: "Elliptical"
        case .stairClimbing: "Stair climbing"
        case .yoga: "Yoga"
        case .hiking: "Hike"
        case .coreTraining: "Core training"
        case .crossTraining: "Cross training"
        case .mixedCardio: "Mixed cardio"
        case .pilates: "Pilates"
        case .dance: "Dance"
        default: "Workout"
        }
    }
}
