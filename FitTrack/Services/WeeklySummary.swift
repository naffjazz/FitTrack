import Foundation
import SwiftData

struct WeeklySummary {
    var start: Date
    var end: Date
    var averageCalories: Double?      // over days with food logged
    var daysLogged: Int
    var calorieTargetDays: Int        // days within ±10% of the budget
    var allGoalsDays: Int
    var daysElapsed: Int
    var workoutsCompleted: Int
    var workoutsPlanned: Int
    var weightChangeKg: Double?       // change in the 7-day average

    var goalAdherencePercent: Int {
        daysElapsed > 0 ? Int((Double(allGoalsDays) / Double(daysElapsed) * 100).rounded()) : 0
    }
}

/// Summarizes the last 7 days (today included).
@MainActor
enum WeeklySummaryBuilder {
    static func build(context: ModelContext, profile: UserProfile, calendar: Calendar = .current) -> WeeklySummary {
        let todayStart = calendar.startOfDay(for: .now)
        let start = calendar.date(byAdding: .day, value: -6, to: todayStart) ?? todayStart
        let end = calendar.date(byAdding: .day, value: 1, to: todayStart) ?? .now

        let entries = (try? context.fetch(FetchDescriptor<FoodEntry>(
            predicate: #Predicate<FoodEntry> { $0.date >= start && $0.date < end }))) ?? []
        let logs = (try? context.fetch(FetchDescriptor<DailyLog>(
            predicate: #Predicate<DailyLog> { $0.dayStart >= start && $0.dayStart < end }))) ?? []
        let logsByDay = Dictionary(logs.map { ($0.dayStart, $0) }, uniquingKeysWith: { a, _ in a })

        let caloriesByDay = Dictionary(grouping: entries) { calendar.startOfDay(for: $0.date) }
            .mapValues { $0.reduce(0) { $0 + $1.calories } }
        let averageCalories = caloriesByDay.isEmpty
            ? nil : caloriesByDay.values.reduce(0, +) / Double(caloriesByDay.count)

        var targetDays = 0
        var planned = 0
        for offset in 0..<7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: start) else { continue }
            if profile.trainingWeekdays.contains(calendar.component(.weekday, from: day)) { planned += 1 }
            if let eaten = caloriesByDay[day] {
                let bonus = CalorieBudget.bonus(activeEnergyKcal: logsByDay[day]?.activeEnergyKcal ?? 0, profile: profile)
                let budget = Double(profile.calorieTarget) + bonus
                if eaten >= budget * 0.9 && eaten <= budget * 1.1 { targetDays += 1 }
            }
        }

        let weights = WeightRepository(context: context).all()
        let average = WeightAnalytics.movingAverage(WeightAnalytics.dailyAverages(weights.map { (date: $0.date, kg: $0.kg) }))
        var change: Double?
        if let now = WeightAnalytics.value(on: .now, in: average),
           let before = WeightAnalytics.value(on: start, in: average) {
            change = now - before
        }

        return WeeklySummary(
            start: start, end: todayStart,
            averageCalories: averageCalories, daysLogged: caloriesByDay.count,
            calorieTargetDays: targetDays,
            allGoalsDays: logs.filter(\.allGoalsMet).count,
            daysElapsed: 7,
            workoutsCompleted: logs.filter(\.workoutDone).count,
            workoutsPlanned: planned,
            weightChangeKg: change)
    }
}
