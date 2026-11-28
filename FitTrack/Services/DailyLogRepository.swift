import Foundation
import SwiftData

@MainActor
struct DailyLogRepository {
    let context: ModelContext
    var calendar: Calendar = .current

    /// Fetches the log for a day, creating it if needed.
    func log(for date: Date) -> DailyLog {
        let start = calendar.startOfDay(for: date)
        var descriptor = FetchDescriptor<DailyLog>(predicate: #Predicate<DailyLog> { $0.dayStart == start })
        descriptor.fetchLimit = 1
        if let existing = try? context.fetch(descriptor).first { return existing }
        let log = DailyLog(dayStart: start)
        context.insert(log)
        return log
    }

    func goals() -> [GoalDefinition] {
        let descriptor = FetchDescriptor<GoalDefinition>(sortBy: [SortDescriptor(\.sortOrder)])
        return (try? context.fetch(descriptor)) ?? []
    }

    /// Adds the default checklist the first time the app runs.
    func seedGoalsIfNeeded(profile: UserProfile) {
        let count = (try? context.fetchCount(FetchDescriptor<GoalDefinition>())) ?? 0
        guard count == 0 else { return }
        for goal in GoalDefinition.defaults(waterGlasses: profile.waterGoalGlasses) {
            context.insert(goal)
        }
        save()
    }

    func entries(on date: Date) -> [FoodEntry] {
        let range = calendar.dayRange(for: date)
        let start = range.start
        let end = range.end
        let descriptor = FetchDescriptor<FoodEntry>(predicate: #Predicate<FoodEntry> { $0.date >= start && $0.date < end })
        return (try? context.fetch(descriptor)) ?? []
    }

    func metDays() -> Set<Date> {
        let descriptor = FetchDescriptor<DailyLog>(predicate: #Predicate<DailyLog> { $0.allGoalsMet == true })
        let logs = (try? context.fetch(descriptor)) ?? []
        return Set(logs.map(\.dayStart))
    }

    /// Builds the evaluation context for any day from stored data.
    func dayContext(for date: Date, log: DailyLog, entries: [FoodEntry], profile: UserProfile) -> DayContext {
        let weekday = calendar.component(.weekday, from: date)
        let bonus = CalorieBudget.bonus(activeEnergyKcal: log.activeEnergyKcal, profile: profile)
        return DayContext(
            eaten: MacroTotals.sum(entries.map(\.macros)),
            targets: profile.macroTargets,
            calorieBudget: Double(profile.calorieTarget) + bonus,
            steps: log.steps,
            waterGlasses: log.waterGlasses,
            workoutDone: log.workoutDone,
            isTrainingDay: profile.trainingWeekdays.contains(weekday),
            mealsLogged: Set(entries.map(\.meal)),
            manualGoalIDs: Set(log.manualGoalIDs))
    }

    /// Re-evaluates a day from stored data and caches whether every goal was met.
    @discardableResult
    func reevaluate(_ date: Date, profile: UserProfile) -> [GoalStatus] {
        let log = log(for: date)
        let day = dayContext(for: date, log: log, entries: entries(on: date), profile: profile)
        let statuses = GoalEvaluator.evaluateAll(goals(), in: day)
        log.allGoalsMet = GoalEvaluator.allMet(statuses)
        save()
        return statuses
    }

    func apply(_ activity: DayActivity, to log: DailyLog) {
        log.steps = activity.steps
        log.activeEnergyKcal = activity.activeEnergyKcal
        log.healthKitWorkoutCount = activity.workouts.count
        log.healthKitWorkoutMinutes = activity.workouts.reduce(0) { $0 + $1.minutes }
        log.healthSyncedAt = .now
    }

    func save() {
        do { try context.save() } catch { print("DailyLogRepository save failed: \(error)") }
    }
}
