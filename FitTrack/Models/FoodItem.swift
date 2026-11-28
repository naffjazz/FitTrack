import Foundation
import SwiftData

/// A saved food used for one-tap re-logging (favorites and recents).
@Model
final class FoodItem {
    var name: String = ""
    /// Lowercased, trimmed name used to de-duplicate saved foods.
    var normalizedName: String = ""
    var calories: Double = 0
    var proteinG: Double = 0
    var carbsG: Double = 0
    var fatG: Double = 0
    var isFavorite: Bool = false
    var lastUsedAt: Date = Date.now
    var useCount: Int = 0
    var defaultMealRaw: String = MealType.snack.rawValue

    init(name: String, calories: Double, proteinG: Double, carbsG: Double, fatG: Double,
         meal: MealType, isFavorite: Bool = false) {
        self.name = name
        self.normalizedName = FoodItem.normalize(name)
        self.calories = calories
        self.proteinG = proteinG
        self.carbsG = carbsG
        self.fatG = fatG
        self.defaultMealRaw = meal.rawValue
        self.isFavorite = isFavorite
    }

    static func normalize(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    var macros: MacroTotals {
        MacroTotals(calories: calories, protein: proteinG, carbs: carbsG, fat: fatG)
    }
}
