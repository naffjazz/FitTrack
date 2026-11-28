import Foundation
import Observation
import SwiftData

/// Pulls HealthKit data for today (and yesterday, to finalize its streak status).
@MainActor
@Observable
final class TodayViewModel {
    private(set) var workouts: [WorkoutSummary] = []
    private(set) var isSyncing = false
    private(set) var errorMessage: String?
    private(set) var healthAvailable: Bool

    private let health: HealthDataProviding
    private let calendar = Calendar.current
    private static let requestedKey = "healthKitAuthorizationRequested"

    init(health: HealthDataProviding = HealthKitService.shared) {
        self.health = health
        self.healthAvailable = health.isAvailable
    }

    func refresh(context: ModelContext, profile: UserProfile) async {
        let repo = DailyLogRepository(context: context)
        repo.seedGoalsIfNeeded(profile: profile)
        defer {
            let done = repo.log(for: .now).workoutDone
            Task { await NotificationService.sync(profile: profile, workoutDoneToday: done) }
        }
        guard health.isAvailable else {
            repo.reevaluate(.now, profile: profile)
            return
        }

        isSyncing = true
        defer { isSyncing = false }
        do {
            if !UserDefaults.standard.bool(forKey: Self.requestedKey) {
                try await health.requestAuthorization()
                UserDefaults.standard.set(true, forKey: Self.requestedKey)
            }
            let today = calendar.dayRange(for: .now)
            let activity = try await health.activity(from: today.start, to: today.end)
            repo.apply(activity, to: repo.log(for: .now))
            workouts = activity.workouts

            if let yesterday = calendar.date(byAdding: .day, value: -1, to: today.start) {
                let range = calendar.dayRange(for: yesterday)
                let past = try await health.activity(from: range.start, to: range.end)
                repo.apply(past, to: repo.log(for: yesterday))
                repo.reevaluate(yesterday, profile: profile)
            }
            repo.reevaluate(.now, profile: profile)
            await WeightRepository(context: context).importFromHealth(health, profile: profile)
            errorMessage = nil
        } catch {
            errorMessage = "Couldn't read Apple Health: \(error.localizedDescription)"
            repo.reevaluate(.now, profile: profile)
        }
    }

    /// Asks again (e.g. from Settings). iOS only shows the sheet if access was never decided.
    func requestAccess() async {
        do {
            try await health.requestAuthorization()
            UserDefaults.standard.set(true, forKey: Self.requestedKey)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
