import XCTest
@testable import FitTrack

final class WeightAnalyticsTests: XCTestCase {
    private let cal = Calendar(identifier: .gregorian)
    private lazy var base = cal.startOfDay(for: Date(timeIntervalSince1970: 1_767_225_600))
    private func day(_ n: Int, hour: Int = 7) -> Date {
        cal.date(byAdding: .hour, value: hour, to: cal.date(byAdding: .day, value: n, to: base)!)!
    }

    func testDailyAveragesGroupSameDay() {
        let daily = WeightAnalytics.dailyAverages([(date: day(0, hour: 7), kg: 80), (date: day(0, hour: 20), kg: 81),
                                                   (date: day(1), kg: 79)], calendar: cal)
        XCTAssertEqual(daily.count, 2)
        XCTAssertEqual(daily[0].kg, 80.5, accuracy: 0.001)
    }

    func testMovingAverageUsesTrailingSevenDays() {
        let readings = (0..<10).map { (date: day($0), kg: 80.0 - Double($0)) }   // 80, 79, … 71
        let avg = WeightAnalytics.movingAverage(WeightAnalytics.dailyAverages(readings, calendar: cal), calendar: cal)
        XCTAssertEqual(avg[0].kg, 80, accuracy: 0.001)
        XCTAssertEqual(avg[6].kg, 77, accuracy: 0.001)       // mean of 80…74
        XCTAssertEqual(avg[9].kg, 74, accuracy: 0.001)       // mean of 77…71
    }

    func testWeeklyRate() {
        let readings = (0..<21).map { (date: day($0), kg: 90.0 - Double($0) * 0.1) }  // -0.7 kg/week
        let avg = WeightAnalytics.movingAverage(WeightAnalytics.dailyAverages(readings, calendar: cal), calendar: cal)
        XCTAssertEqual(WeightAnalytics.weeklyRate(avg, calendar: cal)!, -0.7, accuracy: 0.01)
    }

    func testGoalLine() {
        let start = WeightPoint(date: base, kg: 90)
        XCTAssertEqual(WeightAnalytics.goalLine(start: start, goalKg: 80, targetDate: day(70)).count, 2)
        XCTAssertTrue(WeightAnalytics.goalLine(start: start, goalKg: 80, targetDate: day(-1)).isEmpty)
    }
}
