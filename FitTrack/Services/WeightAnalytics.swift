import Foundation

struct WeightPoint: Identifiable, Hashable {
    var date: Date
    var kg: Double
    var id: Date { date }
}

/// Pure weight math: daily averages, 7-day moving average, goal line, trend.
enum WeightAnalytics {
    /// One point per day (average of that day's readings), sorted by date.
    static func dailyAverages(_ readings: [(date: Date, kg: Double)], calendar: Calendar = .current) -> [WeightPoint] {
        let grouped = Dictionary(grouping: readings) { calendar.startOfDay(for: $0.date) }
        return grouped.map { day, values in
            WeightPoint(date: day, kg: values.map(\.kg).reduce(0, +) / Double(values.count))
        }
        .sorted { $0.date < $1.date }
    }

    /// Trailing 7-day moving average: each day averages the readings from the 7 days ending that day.
    static func movingAverage(_ daily: [WeightPoint], windowDays: Int = 7, calendar: Calendar = .current) -> [WeightPoint] {
        daily.map { point in
            let windowStart = calendar.date(byAdding: .day, value: -(windowDays - 1), to: point.date) ?? point.date
            let window = daily.filter { $0.date >= windowStart && $0.date <= point.date }
            return WeightPoint(date: point.date, kg: window.map(\.kg).reduce(0, +) / Double(window.count))
        }
    }

    /// Straight line from the first reading to the goal weight on the target date.
    static func goalLine(start: WeightPoint?, goalKg: Double, targetDate: Date) -> [WeightPoint] {
        guard let start, targetDate > start.date else { return [] }
        return [start, WeightPoint(date: targetDate, kg: goalKg)]
    }

    /// Change in the moving average per week over the last `days` days.
    static func weeklyRate(_ average: [WeightPoint], days: Int = 14, calendar: Calendar = .current) -> Double? {
        guard let last = average.last,
              let cutoff = calendar.date(byAdding: .day, value: -days, to: last.date),
              let first = average.first(where: { $0.date >= cutoff }),
              last.date > first.date else { return nil }
        let weeks = last.date.timeIntervalSince(first.date) / (7 * 86_400)
        guard weeks >= 0.5 else { return nil }
        return (last.kg - first.kg) / weeks
    }

    /// Moving-average value closest to (on or before) a date.
    static func value(on date: Date, in average: [WeightPoint]) -> Double? {
        average.last(where: { $0.date <= date })?.kg
    }
}
