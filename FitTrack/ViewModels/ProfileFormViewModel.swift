import Foundation
import Observation
import SwiftData

/// Draft state for onboarding and the Settings profile editor.
/// Numeric fields are strings so a value is never lost when Save is tapped mid-edit.
@Observable
final class ProfileFormViewModel {
    private(set) var units: UnitSystem = .imperial
    var ageText = ""
    var sex: Sex = .male
    var heightCmText = ""
    var heightFeet = 5
    var heightInches = 9
    var weightText = ""
    var goalWeightText = ""
    var targetDate: Date = Calendar.current.date(byAdding: .weekOfYear, value: 16, to: .now) ?? .now
    var activity: ActivityLevel = .moderate
    var experience: TrainingExperience = .beginner
    var equipment: Equipment = .gym
    var trainingWeekdays: Set<Int> = [2, 4, 6]
    var sessionMinutes = 45

    private var chosenGoalType: GoalType?

    init(profile: UserProfile? = nil) {
        guard let p = profile else { return }
        units = p.unitSystem
        ageText = String(p.age)
        sex = p.sex
        setHeight(cm: p.heightCm)
        weightText = Units.editable(Units.displayWeight(kg: p.currentWeightKg, units: units))
        goalWeightText = Units.editable(Units.displayWeight(kg: p.goalWeightKg, units: units))
        targetDate = p.targetDate
        activity = p.activityLevel
        experience = p.experience
        equipment = p.equipment
        trainingWeekdays = Set(p.trainingWeekdays)
        sessionMinutes = p.sessionMinutes
        chosenGoalType = p.goalType
    }

    // MARK: Parsed values (metric)

    var age: Int? {
        guard let a = Int(ageText.trimmingCharacters(in: .whitespaces)), (13...100).contains(a) else { return nil }
        return a
    }

    var heightCm: Double? {
        let cm = units == .metric ? Units.parse(heightCmText) : Units.cm(feet: heightFeet, inches: heightInches)
        guard let cm, (120...230).contains(cm) else { return nil }
        return cm
    }

    var weightKg: Double? { parsedWeight(weightText) }
    var goalWeightKg: Double? { parsedWeight(goalWeightText) }

    private func parsedWeight(_ text: String) -> Double? {
        guard let v = Units.parse(text) else { return nil }
        let kg = Units.kg(fromDisplay: v, units: units)
        return (30...300).contains(kg) ? kg : nil
    }

    /// The user's explicit choice, otherwise inferred from the weights.
    var goalType: GoalType {
        get {
            if let chosenGoalType { return chosenGoalType }
            guard let w = weightKg, let g = goalWeightKg else { return .loseFat }
            return NutritionCalculator.suggestedGoalType(currentKg: w, goalKg: g)
        }
        set { chosenGoalType = newValue }
    }

    var validationErrors: [String] {
        var errors: [String] = []
        if age == nil { errors.append("Enter an age between 13 and 100.") }
        if heightCm == nil { errors.append("Enter a valid height.") }
        if weightKg == nil { errors.append("Enter your current weight.") }
        if goalWeightKg == nil { errors.append("Enter your goal weight.") }
        if trainingWeekdays.isEmpty { errors.append("Pick at least one training day.") }
        return errors
    }

    var isValid: Bool { validationErrors.isEmpty }

    var inputs: NutritionInputs? {
        guard let age, let heightCm, let weightKg, let goalWeightKg else { return nil }
        return NutritionInputs(sex: sex, age: age, heightCm: heightCm, weightKg: weightKg,
                               goalWeightKg: goalWeightKg, targetDate: targetDate,
                               activity: activity, experience: experience, goalType: goalType)
    }

    var plan: NutritionPlan? { inputs.map { NutritionCalculator.plan(for: $0) } }

    // MARK: Plain-language warnings

    var warnings: [String] {
        guard let plan else { return [] }
        var list: [String] = []
        let perWeek = { (kg: Double) in Units.formatWeight(kg: abs(kg), units: self.units) }
        if plan.goalDirectionMismatch {
            list.append(goalType == .loseFat
                        ? "Your goal weight isn't below your current weight. Pick a lower goal or a different goal type."
                        : "Your goal weight isn't above your current weight. Pick a higher goal or a different goal type.")
        }
        if plan.targetDateInPast {
            list.append("Your target date is today or in the past.")
        }
        if plan.isRateCapped {
            list.append("Hitting your goal by this date needs \(perWeek(plan.requestedKgPerWeek))/week. The safe limit is \(perWeek(plan.maxSafeKgPerWeek))/week, so your target uses that instead.")
        }
        if plan.calorieFloorApplied {
            list.append("Your calories are held at the \(sex.calorieFloor) kcal minimum. That means about \(perWeek(plan.plannedKgPerWeek))/week.")
        }
        if let date = plan.suggestedTargetDate {
            list.append("At a safe pace you'd reach your goal around \(date.formatted(date: .abbreviated, time: .omitted)).")
        }
        return list
    }

    func applySuggestedDate() {
        if let date = plan?.suggestedTargetDate { targetDate = date }
    }

    // MARK: Units

    func setUnits(_ newUnits: UnitSystem) {
        guard newUnits != units else { return }
        let cm = heightCm
        let w = weightKg
        let g = goalWeightKg
        units = newUnits
        if let cm { setHeight(cm: cm) }
        if let w { weightText = Units.editable(Units.displayWeight(kg: w, units: newUnits)) }
        if let g { goalWeightText = Units.editable(Units.displayWeight(kg: g, units: newUnits)) }
    }

    private func setHeight(cm: Double) {
        heightCmText = String(Int(cm.rounded()))
        let fi = Units.feetInches(fromCm: cm)
        heightFeet = fi.feet
        heightInches = fi.inches
    }

    // MARK: Save

    /// Creates or updates the profile and recalculates targets. Returns nil if invalid.
    @MainActor
    @discardableResult
    func save(into context: ModelContext, existing: UserProfile?) -> UserProfile? {
        guard isValid, let age, let heightCm, let weightKg, let goalWeightKg else { return nil }
        let profile = existing ?? UserProfile()
        profile.age = age
        profile.sex = sex
        profile.heightCm = heightCm
        profile.currentWeightKg = weightKg
        profile.goalWeightKg = goalWeightKg
        profile.targetDate = targetDate
        profile.activityLevel = activity
        profile.experience = experience
        profile.equipment = equipment
        profile.goalType = goalType
        profile.trainingWeekdays = trainingWeekdays.sorted()
        profile.sessionMinutes = sessionMinutes
        profile.unitSystem = units
        profile.recalculateTargets()
        if existing == nil { context.insert(profile) }
        try? context.save()
        return profile
    }
}
