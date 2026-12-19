import Foundation
import SwiftData

/// The single user's profile, goals and computed daily targets.
/// All measurements are stored in metric; `unitSystem` only affects display.
@Model
final class UserProfile {
    // MARK: Inputs
    var age: Int = 30
    var sexRaw: String = Sex.male.rawValue
    var heightCm: Double = 175
    var currentWeightKg: Double = 80
    var goalWeightKg: Double = 75
    var targetDate: Date = Date.now.addingTimeInterval(84 * 86_400)
    var activityRaw: String = ActivityLevel.moderate.rawValue
    var experienceRaw: String = TrainingExperience.beginner.rawValue
    var equipmentRaw: String = Equipment.gym.rawValue
    var goalTypeRaw: String = GoalType.loseFat.rawValue
    /// Calendar weekday numbers: 1 = Sunday … 7 = Saturday.
    var trainingWeekdays: [Int] = [2, 4, 6]
    var sessionMinutes: Int = 45
    var unitSystemRaw: String = UnitSystem.imperial.rawValue

    // MARK: Computed targets (refreshed whenever inputs change)
    var bmr: Double = 0
    var tdee: Double = 0
    var calorieTarget: Int = 2000
    var proteinTargetG: Int = 150
    var carbTargetG: Int = 200
    var fatTargetG: Int = 65
    var targetsUpdatedAt: Date = Date.now

    // MARK: Preferences (used by later phases)
    var addActiveCaloriesToBudget: Bool = true
    /// Share of Apple Watch active calories added back to the budget (0.5 = 50%).
    var activeCalorieEatBackFraction: Double = 0.5
    var workoutRemindersEnabled: Bool = true
    var workoutReminderHour: Int = 18
    var workoutReminderMinute: Int = 0
    var waterGlassMl: Double = 250
    var waterGoalGlasses: Int = 8

    var createdAt: Date = Date.now

    init() {}

    // MARK: Typed accessors
    var sex: Sex {
        get { Sex(rawValue: sexRaw) ?? .male }
        set { sexRaw = newValue.rawValue }
    }
    var activityLevel: ActivityLevel {
        get { ActivityLevel(rawValue: activityRaw) ?? .moderate }
        set { activityRaw = newValue.rawValue }
    }
    var experience: TrainingExperience {
        get { TrainingExperience(rawValue: experienceRaw) ?? .beginner }
        set { experienceRaw = newValue.rawValue }
    }
    var equipment: Equipment {
        get { Equipment(rawValue: equipmentRaw) ?? .gym }
        set { equipmentRaw = newValue.rawValue }
    }
    var goalType: GoalType {
        get { GoalType(rawValue: goalTypeRaw) ?? .maintain }
        set { goalTypeRaw = newValue.rawValue }
    }
    var unitSystem: UnitSystem {
        get { UnitSystem(rawValue: unitSystemRaw) ?? .imperial }
        set { unitSystemRaw = newValue.rawValue }
    }

    var trainingDaysPerWeek: Int { trainingWeekdays.count }

    var macroTargets: MacroTotals {
        MacroTotals(calories: Double(calorieTarget),
                    protein: Double(proteinTargetG),
                    carbs: Double(carbTargetG),
                    fat: Double(fatTargetG))
    }

    var nutritionInputs: NutritionInputs {
        NutritionInputs(sex: sex, age: age, heightCm: heightCm,
                        weightKg: currentWeightKg, goalWeightKg: goalWeightKg,
                        targetDate: targetDate, activity: activityLevel,
                        experience: experience, goalType: goalType)
    }

    /// Re-run the calorie math and store the new targets.
    func recalculateTargets(today: Date = .now) {
        apply(NutritionCalculator.plan(for: nutritionInputs, today: today))
    }

    func apply(_ plan: NutritionPlan) {
        bmr = plan.bmr
        tdee = plan.tdee
        calorieTarget = plan.calorieTarget
        proteinTargetG = plan.proteinG
        carbTargetG = plan.carbsG
        fatTargetG = plan.fatG
        targetsUpdatedAt = .now
    }
}
