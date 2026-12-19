import Foundation
import SwiftData

/// A stored weekly plan. The plan body is kept as validated JSON.
@Model
final class WorkoutPlan {
    var uuid: UUID = UUID()
    var createdAt: Date = Date.now
    var isActive: Bool = false
    /// "generated" or "adjusted".
    var source: String = "generated"
    var planData: Data = Data()

    init(plan: WeeklyPlan, source: String, isActive: Bool) {
        self.planData = (try? JSONEncoder().encode(plan)) ?? Data()
        self.source = source
        self.isActive = isActive
    }

    var plan: WeeklyPlan? { try? JSONDecoder().decode(WeeklyPlan.self, from: planData) }

    /// Plans are due for a check-in a week after they were made.
    var isDueForAdjustment: Bool {
        Date.now.timeIntervalSince(createdAt) >= 7 * 86_400
    }
}
