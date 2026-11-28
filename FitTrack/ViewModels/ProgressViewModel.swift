import Foundation
import Observation
import SwiftData

/// Chart data and weekly summary for the Progress tab.
@MainActor
@Observable
final class ProgressViewModel {
    enum Range: String, CaseIterable, Identifiable {
        case month = "1M", quarter = "3M", half = "6M", all = "All"
        var id: String { rawValue }
        var days: Int? {
            switch self {
            case .month: 30
            case .quarter: 90
            case .half: 180
            case .all: nil
            }
        }
    }

    var range: Range = .quarter
    private(set) var summary: WeeklySummary?
    private(set) var isImporting = false

    /// Converts stored kg readings into chart series for the selected range.
    func series(from entries: [WeightEntry], profile: UserProfile)
        -> (raw: [WeightPoint], average: [WeightPoint], goal: [WeightPoint]) {
        let units = profile.unitSystem
        let daily = WeightAnalytics.dailyAverages(entries.map { (date: $0.date, kg: $0.kg) })
        // Average over all data so the line is correct at the left edge of the range.
        let average = WeightAnalytics.movingAverage(daily)
        let cutoff = range.days.flatMap { Calendar.current.date(byAdding: .day, value: -$0, to: .now) } ?? .distantPast
        let convert = { (p: WeightPoint) in WeightPoint(date: p.date, kg: Units.displayWeight(kg: p.kg, units: units)) }

        let visibleAverage = average.filter { $0.date >= cutoff }
        let goal = WeightAnalytics.goalLine(start: visibleAverage.first ?? average.last,
                                            goalKg: profile.goalWeightKg, targetDate: profile.targetDate)
        return (daily.filter { $0.date >= cutoff }.map(convert), visibleAverage.map(convert), goal.map(convert))
    }

    func refresh(context: ModelContext, profile: UserProfile, health: HealthDataProviding) async {
        isImporting = true
        await WeightRepository(context: context).importFromHealth(health, profile: profile)
        isImporting = false
        summary = WeeklySummaryBuilder.build(context: context, profile: profile)
    }

    func rebuildSummary(context: ModelContext, profile: UserProfile) {
        summary = WeeklySummaryBuilder.build(context: context, profile: profile)
    }
}
