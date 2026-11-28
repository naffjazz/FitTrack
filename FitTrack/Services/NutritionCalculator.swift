import Foundation

struct NutritionInputs: Equatable {
    var sex: Sex
    var age: Int
    var heightCm: Double
    var weightKg: Double
    var goalWeightKg: Double
    var targetDate: Date
    var activity: ActivityLevel
    var experience: TrainingExperience
    var goalType: GoalType
}

struct NutritionPlan: Equatable {
    var bmr: Double
    var tdee: Double
    var calorieTarget: Int
    var proteinG: Int
    var carbsG: Int
    var fatG: Int

    /// Weekly change your dates ask for (kg/week, negative = loss).
    var requestedKgPerWeek: Double
    /// Weekly change the calorie target actually produces after safety limits.
    var plannedKgPerWeek: Double
    /// Max safe weekly change for this goal (kg/week, always positive).
    var maxSafeKgPerWeek: Double

    /// True when the goal date needs a faster rate than the safe limit.
    var isRateCapped: Bool
    /// True when the 1,500 / 1,200 kcal floor raised the target.
    var calorieFloorApplied: Bool
    /// Earliest safe date to reach the goal weight, when the requested date is too soon.
    var suggestedTargetDate: Date?
    /// True when the goal weight points the opposite way to the goal type.
    var goalDirectionMismatch: Bool
    /// True when the target date is today or in the past.
    var targetDateInPast: Bool

    var needsWarning: Bool {
        isRateCapped || calorieFloorApplied || goalDirectionMismatch || targetDateInPast
    }
}

/// Calorie and macro math. Pure functions so it can be unit-tested.
///
/// References:
///  - BMR: Mifflin-St Jeor (1990).
///  - Rate of loss ≤ ~1% body weight/week: Helms et al. 2014 (PMID 24864135) recommend 0.5–1%/week.
///  - Rate of gain 0.25–0.5%/week by experience: Iraki et al. 2019 (PMID 31247944).
///  - Protein: ~1.6 g/kg is where gains plateau on average, upper 95% CI ≈ 2.2 g/kg
///    (Morton et al. 2018, PMID 28698222); ISSN 1.4–2.0 g/kg (Jäger et al. 2017, PMID 28642676);
///    higher (≈2.2+ g/kg) helps preserve lean mass in a deficit (Helms 2014).
///  - Fat: 20–35% of calories, kept ≥ 0.5 g/kg (Iraki 2019).
enum NutritionCalculator {
    /// Energy content of body-weight change, kcal per kg (≈3,500 kcal/lb).
    static let kcalPerKg: Double = 7700
    static let maxLossPercentPerWeek: Double = 1.0
    /// Recomp runs a small deficit (when trying to lose) or maintenance.
    static let recompDeficitFraction: Double = 0.10

    static func bmr(sex: Sex, age: Int, heightCm: Double, weightKg: Double) -> Double {
        let base = 10 * weightKg + 6.25 * heightCm - 5 * Double(age)
        return base + (sex == .male ? 5 : -161)
    }

    /// Goal type implied by the weights, used as the default in onboarding.
    static func suggestedGoalType(currentKg: Double, goalKg: Double) -> GoalType {
        let diff = goalKg - currentKg
        if diff <= -1 { return .loseFat }
        if diff >= 1 { return .gainMuscle }
        return .maintain
    }

    static func plan(for input: NutritionInputs, today: Date = .now, calendar: Calendar = .current) -> NutritionPlan {
        let bmr = Self.bmr(sex: input.sex, age: input.age, heightCm: input.heightCm, weightKg: input.weightKg)
        let tdee = bmr * input.activity.multiplier
        let floor = Double(input.sex.calorieFloor)

        let startOfToday = calendar.startOfDay(for: today)
        let startOfTarget = calendar.startOfDay(for: input.targetDate)
        let days = calendar.dateComponents([.day], from: startOfToday, to: startOfTarget).day ?? 0
        let targetDateInPast = days <= 0
        let weeks = max(Double(days), 7) / 7  // treat past/near dates as one week

        let weightDelta = input.goalWeightKg - input.weightKg   // negative = lose
        var requested = 0.0
        var maxSafe = 0.0
        var mismatch = false
        var rawTarget = tdee

        switch input.goalType {
        case .loseFat:
            maxSafe = input.weightKg * maxLossPercentPerWeek / 100
            if weightDelta < 0 {
                requested = weightDelta / weeks
            } else {
                mismatch = true
            }
            let planned = max(requested, -maxSafe)
            rawTarget = tdee + planned * kcalPerKg / 7
        case .gainMuscle:
            maxSafe = input.weightKg * input.experience.maxGainPercentPerWeek / 100
            if weightDelta > 0 {
                requested = weightDelta / weeks
            } else {
                mismatch = true
            }
            let planned = min(requested, maxSafe)
            rawTarget = tdee + planned * kcalPerKg / 7
        case .recomp:
            rawTarget = weightDelta < 0 ? tdee * (1 - recompDeficitFraction) : tdee
        case .maintain:
            rawTarget = tdee
        }

        let floorApplied = rawTarget < floor
        let target = max(rawTarget, floor)
        let planned = (target - tdee) * 7 / kcalPerKg

        let isGoalRateBased = input.goalType == .loseFat || input.goalType == .gainMuscle
        let rateCapped = isGoalRateBased && !mismatch && abs(requested) > maxSafe + 1e-9

        // Suggest a later date when the requested date can't be met safely.
        var suggested: Date?
        if isGoalRateBased && !mismatch && (rateCapped || floorApplied || targetDateInPast) {
            let achievable = abs(planned)
            if achievable > 0.01 {
                let weeksNeeded = abs(weightDelta) / achievable
                let daysNeeded = Int((weeksNeeded * 7).rounded(.up))
                suggested = calendar.date(byAdding: .day, value: daysNeeded, to: startOfToday)
            }
        }

        let calories = Int((target / 10).rounded() * 10)
        let macros = macroSplit(calories: Double(calories), input: input)

        return NutritionPlan(
            bmr: bmr, tdee: tdee, calorieTarget: calories,
            proteinG: macros.protein, carbsG: macros.carbs, fatG: macros.fat,
            requestedKgPerWeek: requested, plannedKgPerWeek: planned, maxSafeKgPerWeek: maxSafe,
            isRateCapped: rateCapped, calorieFloorApplied: floorApplied,
            suggestedTargetDate: suggested, goalDirectionMismatch: mismatch,
            targetDateInPast: targetDateInPast)
    }

    /// Protein first, then fat, carbs fill the rest.
    static func macroSplit(calories: Double, input: NutritionInputs) -> (protein: Int, carbs: Int, fat: Int) {
        // When cutting, base protein on goal weight: a closer proxy for lean mass
        // and avoids over-shooting for people with more weight to lose.
        let proteinPerKg: Double
        let proteinRefKg: Double
        switch input.goalType {
        case .loseFat:
            proteinPerKg = 2.2
            proteinRefKg = min(input.weightKg, input.goalWeightKg)
        case .recomp:
            proteinPerKg = 2.0
            proteinRefKg = min(input.weightKg, max(input.goalWeightKg, input.weightKg * 0.9))
        case .gainMuscle:
            proteinPerKg = 1.8
            proteinRefKg = input.weightKg
        case .maintain:
            proteinPerKg = 1.6
            proteinRefKg = input.weightKg
        }
        // Keep protein ≤ 40% of calories so very low targets stay balanced.
        let protein = min(proteinPerKg * proteinRefKg, calories * 0.40 / 4)

        let fatFloor = 0.5 * input.weightKg
        var fat = max(calories * 0.27 / 9, fatFloor)
        var carbs = (calories - protein * 4 - fat * 9) / 4

        // Keep at least ~50 g carbs for training by trimming fat toward its floor.
        let minCarbs = 50.0
        if carbs < minCarbs {
            fat = max(fatFloor, (calories - protein * 4 - minCarbs * 4) / 9)
            carbs = max(0, (calories - protein * 4 - fat * 9) / 4)
        }
        return (Int(protein.rounded()), Int(carbs.rounded()), Int(fat.rounded()))
    }
}
