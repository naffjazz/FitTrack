import Foundation

/// Everything needed to decide whether a day's goals are done.
struct DayContext {
    var eaten: MacroTotals
    var targets: MacroTotals
    var calorieBudget: Double
    var steps: Double
    var waterGlasses: Int
    var workoutDone: Bool
    var isTrainingDay: Bool
    var mealsLogged: Set<MealType>
    var manualGoalIDs: Set<UUID>
}

struct GoalStatus: Identifiable {
    var goal: GoalDefinition
    var isMet: Bool
    var progress: Double    // 0…1 for the row's mini progress bar
    var detail: String
    var id: UUID { goal.uuid }
}

/// Pure rules for each goal kind. Any goal can also be ticked by hand.
enum GoalEvaluator {
    static func evaluate(_ goal: GoalDefinition, in day: DayContext) -> GoalStatus {
        let manual = day.manualGoalIDs.contains(goal.uuid)
        var met = false
        var progress = 0.0
        var detail = ""

        switch goal.kind {
        case .protein:
            let target = goal.target > 0 ? goal.target : day.targets.protein
            progress = target > 0 ? day.eaten.protein / target : 0
            met = progress >= 0.95
            detail = "\(Int(day.eaten.protein)) / \(Int(target)) g"
        case .calories:
            let budget = day.calorieBudget
            progress = budget > 0 ? day.eaten.calories / budget : 0
            // Within roughly ±10% of the budget counts as on target.
            met = progress >= 0.9 && progress <= 1.05
            detail = "\(Int(day.eaten.calories)) / \(Int(budget)) kcal"
        case .steps:
            let target = max(goal.target, 1)
            progress = day.steps / target
            met = day.steps >= target
            detail = "\(Int(day.steps).formatted()) / \(Int(target).formatted())"
        case .water:
            let target = max(goal.target, 1)
            progress = Double(day.waterGlasses) / target
            met = Double(day.waterGlasses) >= target
            detail = "\(day.waterGlasses) / \(Int(target)) glasses"
        case .workout:
            if !day.isTrainingDay && !day.workoutDone {
                met = true
                progress = 1
                detail = "Rest day"
            } else {
                met = day.workoutDone
                progress = met ? 1 : 0
                detail = met ? "Done" : "Scheduled today"
            }
        case .logMeals:
            let required: Set<MealType> = [.breakfast, .lunch, .dinner]
            let count = required.intersection(day.mealsLogged).count
            progress = Double(count) / 3
            met = count == 3
            detail = "\(count) / 3 meals"
        case .custom:
            progress = manual ? 1 : 0
            detail = ""
        }

        if manual {
            met = true
            progress = max(progress, 1)
            if goal.kind.isAutomatic { detail += detail.isEmpty ? "Checked off" : " · checked off" }
        }
        return GoalStatus(goal: goal, isMet: met, progress: min(max(progress, 0), 1), detail: detail)
    }

    static func evaluateAll(_ goals: [GoalDefinition], in day: DayContext) -> [GoalStatus] {
        goals.filter(\.isEnabled).sorted { $0.sortOrder < $1.sortOrder }.map { evaluate($0, in: day) }
    }

    /// True only when there is at least one goal and all are met.
    static func allMet(_ statuses: [GoalStatus]) -> Bool {
        !statuses.isEmpty && statuses.allSatisfy(\.isMet)
    }
}

enum StreakCalculator {
    /// Consecutive days with every goal done, ending today (or yesterday if today isn't done yet).
    static func current(metDays: Set<Date>, today: Date, calendar: Calendar = .current) -> Int {
        let todayStart = calendar.startOfDay(for: today)
        let normalized = Set(metDays.map { calendar.startOfDay(for: $0) })
        var day = normalized.contains(todayStart)
            ? todayStart
            : (calendar.date(byAdding: .day, value: -1, to: todayStart) ?? todayStart)
        var count = 0
        while normalized.contains(day) {
            count += 1
            guard let prev = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = prev
        }
        return count
    }

    static func best(metDays: Set<Date>, calendar: Calendar = .current) -> Int {
        let days = Set(metDays.map { calendar.startOfDay(for: $0) }).sorted()
        var best = 0
        var run = 0
        var previous: Date?
        for day in days {
            if let p = previous, calendar.date(byAdding: .day, value: 1, to: p) == day {
                run += 1
            } else {
                run = 1
            }
            best = max(best, run)
            previous = day
        }
        return best
    }
}

/// Calories added to the budget from Apple Watch / iPhone active energy.
enum CalorieBudget {
    static func bonus(activeEnergyKcal: Double, profile: UserProfile) -> Double {
        guard profile.addActiveCaloriesToBudget else { return 0 }
        return (activeEnergyKcal * profile.activeCalorieEatBackFraction).rounded()
    }
}
