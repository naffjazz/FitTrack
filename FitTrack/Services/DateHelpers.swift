import Foundation

extension Calendar {
    /// Half-open range [start of day, start of next day).
    func dayRange(for date: Date) -> (start: Date, end: Date) {
        let start = startOfDay(for: date)
        let end = self.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400)
        return (start, end)
    }
}

extension Date {
    var isToday: Bool { Calendar.current.isDateInToday(self) }
}
