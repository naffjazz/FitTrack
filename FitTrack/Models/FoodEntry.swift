import Foundation
import SwiftData

/// One logged food on a specific day.
@Model
final class FoodEntry {
    var name: String = ""
    var calories: Double = 0
    var proteinG: Double = 0
    var carbsG: Double = 0
    var fatG: Double = 0
    var mealRaw: String = MealType.snack.rawValue
    var date: Date = Date.now
    /// "manual", "quick" (re-logged favorite/recent) or "claude" (AI estimate).
    var source: String = "manual"

    init(name: String, calories: Double, proteinG: Double, carbsG: Double, fatG: Double,
         meal: MealType, date: Date = .now, source: String = "manual") {
        self.name = name
        self.calories = calories
        self.proteinG = proteinG
        self.carbsG = carbsG
        self.fatG = fatG
        self.mealRaw = meal.rawValue
        self.date = date
        self.source = source
    }

    var meal: MealType {
        get { MealType(rawValue: mealRaw) ?? .snack }
        set { mealRaw = newValue.rawValue }
    }

    var macros: MacroTotals {
        MacroTotals(calories: calories, protein: proteinG, carbs: carbsG, fat: fatG)
    }
}
