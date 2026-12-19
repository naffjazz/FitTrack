import Foundation
import SwiftData

/// Per-day record: water, manual check-offs and a HealthKit snapshot.
@Model
final class DailyLog {
    /// Start of the day this log covers (local time).
    var dayStart: Date = Date.now
    var waterGlasses: Int = 0
    var manualWorkoutDone: Bool = false
    /// Set when a workout session is finished in the app (Phase 3).
    var appWorkoutCompleted: Bool = false
    /// Goal UUIDs the user ticked by hand.
    var manualGoalIDs: [UUID] = []

    // HealthKit snapshot (refreshed while the app is open)
    var steps: Double = 0
    var activeEnergyKcal: Double = 0
    var healthKitWorkoutCount: Int = 0
    var healthKitWorkoutMinutes: Double = 0
    var healthSyncedAt: Date?

    /// Cached result used for the streak.
    var allGoalsMet: Bool = false

    init(dayStart: Date) {
        self.dayStart = dayStart
    }

    var workoutDone: Bool { healthKitWorkoutCount > 0 || manualWorkoutDone || appWorkoutCompleted }

    func isManuallyChecked(_ goal: GoalDefinition) -> Bool { manualGoalIDs.contains(goal.uuid) }

    func toggleManual(_ goal: GoalDefinition) {
        if let i = manualGoalIDs.firstIndex(of: goal.uuid) {
            manualGoalIDs.remove(at: i)
        } else {
            manualGoalIDs.append(goal.uuid)
        }
    }
}
