import XCTest
import SwiftData
@testable import FitTrack

final class GoalEvaluatorTests: XCTestCase {
    /// SwiftData objects need a container to exist, even when they aren't saved.
    private var container: ModelContainer!

    override func setUpWithError() throws {
        container = try ModelContainer(for: GoalDefinition.self,
                                       configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }

    private func context(protein: Double = 0, steps: Double = 0, water: Int = 0, workout: Bool = false,
                         trainingDay: Bool = true, meals: Set<MealType> = [], manual: Set<UUID> = []) -> DayContext {
        DayContext(eaten: MacroTotals(calories: 1800, protein: protein, carbs: 0, fat: 0),
                   targets: MacroTotals(calories: 2000, protein: 160, carbs: 200, fat: 60),
                   calorieBudget: 2000, steps: steps, waterGlasses: water, workoutDone: workout,
                   isTrainingDay: trainingDay, mealsLogged: meals, manualGoalIDs: manual)
    }

    func testProteinUsesProfileTargetWhenZero() {
        let goal = GoalDefinition(kind: .protein)
        XCTAssertFalse(GoalEvaluator.evaluate(goal, in: context(protein: 140)).isMet)
        XCTAssertTrue(GoalEvaluator.evaluate(goal, in: context(protein: 155)).isMet) // ≥ 95%
    }

    func testSteps() {
        let goal = GoalDefinition(kind: .steps, target: 8000)
        XCTAssertFalse(GoalEvaluator.evaluate(goal, in: context(steps: 7999)).isMet)
        XCTAssertTrue(GoalEvaluator.evaluate(goal, in: context(steps: 8000)).isMet)
    }

    func testWorkoutRestDayCountsAsMet() {
        let goal = GoalDefinition(kind: .workout)
        XCTAssertTrue(GoalEvaluator.evaluate(goal, in: context(trainingDay: false)).isMet)
        XCTAssertFalse(GoalEvaluator.evaluate(goal, in: context(trainingDay: true)).isMet)
        XCTAssertTrue(GoalEvaluator.evaluate(goal, in: context(workout: true)).isMet)
    }

    func testLogMealsNeedsThreeMainMeals() {
        let goal = GoalDefinition(kind: .logMeals)
        XCTAssertFalse(GoalEvaluator.evaluate(goal, in: context(meals: [.breakfast, .lunch, .snack])).isMet)
        XCTAssertTrue(GoalEvaluator.evaluate(goal, in: context(meals: [.breakfast, .lunch, .dinner])).isMet)
    }

    func testManualCheckOverrides() {
        let goal = GoalDefinition(kind: .custom, title: "Stretch")
        XCTAssertFalse(GoalEvaluator.evaluate(goal, in: context()).isMet)
        XCTAssertTrue(GoalEvaluator.evaluate(goal, in: context(manual: [goal.uuid])).isMet)
    }

    func testAllMetRequiresAtLeastOneGoal() {
        XCTAssertFalse(GoalEvaluator.allMet([]))
    }
}

final class StreakCalculatorTests: XCTestCase {
    private let cal = Calendar(identifier: .gregorian)
    private func day(_ offset: Int, from base: Date) -> Date { cal.date(byAdding: .day, value: offset, to: base)! }

    func testStreakCountsBackFromToday() {
        let today = cal.startOfDay(for: Date(timeIntervalSince1970: 1_767_225_600))
        let met: Set<Date> = [today, day(-1, from: today), day(-2, from: today), day(-4, from: today)]
        XCTAssertEqual(StreakCalculator.current(metDays: met, today: today, calendar: cal), 3)
    }

    func testStreakNotBrokenBeforeTodayIsDone() {
        let today = cal.startOfDay(for: Date(timeIntervalSince1970: 1_767_225_600))
        let met: Set<Date> = [day(-1, from: today), day(-2, from: today)]
        XCTAssertEqual(StreakCalculator.current(metDays: met, today: today, calendar: cal), 2)
    }

    func testBestStreak() {
        let base = cal.startOfDay(for: Date(timeIntervalSince1970: 1_767_225_600))
        let met: Set<Date> = [base, day(1, from: base), day(2, from: base), day(5, from: base), day(6, from: base)]
        XCTAssertEqual(StreakCalculator.best(metDays: met, calendar: cal), 3)
    }
}
