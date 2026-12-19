import XCTest
@testable import FitTrack

final class NutritionCalculatorTests: XCTestCase {
    private let calendar = Calendar(identifier: .gregorian)
    private let today = Date(timeIntervalSince1970: 1_767_225_600) // 2026-01-01

    private func inputs(sex: Sex = .male, age: Int = 30, heightCm: Double = 180, weightKg: Double = 90,
                        goalKg: Double = 80, weeks: Int = 20, activity: ActivityLevel = .moderate,
                        experience: TrainingExperience = .beginner, goal: GoalType = .loseFat) -> NutritionInputs {
        NutritionInputs(sex: sex, age: age, heightCm: heightCm, weightKg: weightKg, goalWeightKg: goalKg,
                        targetDate: calendar.date(byAdding: .day, value: weeks * 7, to: today)!,
                        activity: activity, experience: experience, goalType: goal)
    }

    func testMifflinStJeor() {
        // 10*90 + 6.25*180 - 5*30 + 5 = 1880
        XCTAssertEqual(NutritionCalculator.bmr(sex: .male, age: 30, heightCm: 180, weightKg: 90), 1880, accuracy: 0.01)
        // 10*60 + 6.25*165 - 5*30 - 161 = 1320.25
        XCTAssertEqual(NutritionCalculator.bmr(sex: .female, age: 30, heightCm: 165, weightKg: 60), 1320.25, accuracy: 0.01)
    }

    func testModerateLossWithinSafeRate() {
        // 10 kg over 20 weeks = 0.5 kg/week (< 0.9 kg cap)
        let plan = NutritionCalculator.plan(for: inputs(), today: today, calendar: calendar)
        XCTAssertEqual(plan.tdee, 1880 * 1.55, accuracy: 0.01)
        XCTAssertFalse(plan.isRateCapped)
        XCTAssertFalse(plan.calorieFloorApplied)
        XCTAssertNil(plan.suggestedTargetDate)
        // 2914 - 550 = 2364 -> rounded to 2360
        XCTAssertEqual(plan.calorieTarget, 2360)
        XCTAssertEqual(plan.plannedKgPerWeek, -0.5, accuracy: 0.01)
    }

    func testAggressiveLossIsCappedAndSuggestsLaterDate() {
        // 10 kg in 5 weeks = 2 kg/week; cap is 1% of 90 = 0.9 kg/week
        let plan = NutritionCalculator.plan(for: inputs(weeks: 5), today: today, calendar: calendar)
        XCTAssertTrue(plan.isRateCapped)
        XCTAssertEqual(plan.maxSafeKgPerWeek, 0.9, accuracy: 0.001)
        XCTAssertEqual(plan.plannedKgPerWeek, -0.9, accuracy: 0.01)
        let suggested = try XCTUnwrap(plan.suggestedTargetDate)
        let days = calendar.dateComponents([.day], from: today, to: suggested).day!
        XCTAssertEqual(Double(days), 78, accuracy: 2) // 10 / 0.9 ≈ 11.1 weeks
    }

    func testCalorieFloorForWomen() {
        let input = inputs(sex: .female, age: 45, heightCm: 155, weightKg: 58, goalKg: 50, weeks: 8,
                           activity: .sedentary)
        let plan = NutritionCalculator.plan(for: input, today: today, calendar: calendar)
        XCTAssertEqual(plan.calorieTarget, 1200)
        XCTAssertTrue(plan.calorieFloorApplied)
        XCTAssertNotNil(plan.suggestedTargetDate)
    }

    func testCalorieFloorForMen() {
        let input = inputs(age: 60, heightCm: 165, weightKg: 70, goalKg: 60, weeks: 6, activity: .sedentary)
        let plan = NutritionCalculator.plan(for: input, today: today, calendar: calendar)
        XCTAssertGreaterThanOrEqual(plan.calorieTarget, 1500)
    }

    func testGainIsCappedByExperience() {
        let input = inputs(weightKg: 70, goalKg: 80, weeks: 10, experience: .advanced, goal: .gainMuscle)
        let plan = NutritionCalculator.plan(for: input, today: today, calendar: calendar)
        XCTAssertTrue(plan.isRateCapped)
        XCTAssertEqual(plan.maxSafeKgPerWeek, 0.175, accuracy: 0.001) // 0.25% of 70
        XCTAssertGreaterThan(Double(plan.calorieTarget), plan.tdee)
    }

    func testDirectionMismatchFlagged() {
        let plan = NutritionCalculator.plan(for: inputs(goalKg: 95), today: today, calendar: calendar)
        XCTAssertTrue(plan.goalDirectionMismatch)
        XCTAssertEqual(Double(plan.calorieTarget), (plan.tdee / 10).rounded() * 10, accuracy: 0.1)
    }

    func testMacrosAddUpToCalories() {
        for goal in GoalType.allCases {
            let plan = NutritionCalculator.plan(for: inputs(goal: goal), today: today, calendar: calendar)
            let kcal = Double(plan.proteinG * 4 + plan.carbsG * 4 + plan.fatG * 9)
            XCTAssertEqual(kcal, Double(plan.calorieTarget), accuracy: 15, "\(goal)")
        }
    }

    func testFatLossProteinUsesGoalWeight() {
        let plan = NutritionCalculator.plan(for: inputs(), today: today, calendar: calendar)
        XCTAssertEqual(plan.proteinG, 176) // 2.2 g/kg × 80 kg
    }

    func testSuggestedGoalType() {
        XCTAssertEqual(NutritionCalculator.suggestedGoalType(currentKg: 90, goalKg: 80), .loseFat)
        XCTAssertEqual(NutritionCalculator.suggestedGoalType(currentKg: 70, goalKg: 75), .gainMuscle)
        XCTAssertEqual(NutritionCalculator.suggestedGoalType(currentKg: 70, goalKg: 70.5), .maintain)
    }
}

final class UnitsTests: XCTestCase {
    func testWeightRoundTrip() {
        let kg = Units.kg(fromDisplay: 180, units: .imperial)
        XCTAssertEqual(kg, 81.65, accuracy: 0.01)
        XCTAssertEqual(Units.displayWeight(kg: kg, units: .imperial), 180, accuracy: 0.001)
    }

    func testHeight() {
        XCTAssertEqual(Units.cm(feet: 5, inches: 10), 177.8, accuracy: 0.01)
        let fi = Units.feetInches(fromCm: 177.8)
        XCTAssertEqual(fi.feet, 5)
        XCTAssertEqual(fi.inches, 10)
    }

    func testParseAcceptsComma() {
        XCTAssertEqual(Units.parse("72,5"), 72.5)
        XCTAssertNil(Units.parse(""))
        XCTAssertNil(Units.parse("abc"))
    }
}
