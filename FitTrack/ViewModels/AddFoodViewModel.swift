import Foundation
import Observation

/// Form state for the Add Food sheet.
@Observable
final class AddFoodViewModel {
    var meal: MealType
    var name = ""
    var caloriesText = ""
    var proteinText = ""
    var carbsText = ""
    var fatText = ""
    var saveAsFavorite = false
    /// "manual" or "claude" (filled by a meal estimate).
    var source = "manual"
    /// Name of the last food logged, shown in the confirmation banner.
    var lastLoggedName: String?

    init(meal: MealType = .suggested()) {
        self.meal = meal
    }

    private func value(_ text: String) -> Double { max(0, Units.parse(text) ?? 0) }

    var protein: Double { value(proteinText) }
    var carbs: Double { value(carbsText) }
    var fat: Double { value(fatText) }

    /// Typed calories, or calories worked out from the macros if left blank.
    var calories: Double {
        if let typed = Units.parse(caloriesText) { return max(0, typed) }
        return MacroTotals(protein: protein, carbs: carbs, fat: fat).caloriesFromMacros
    }

    var caloriesAreEstimatedFromMacros: Bool {
        Units.parse(caloriesText) == nil && calories > 0
    }

    var macros: MacroTotals {
        MacroTotals(calories: calories.rounded(), protein: protein, carbs: carbs, fat: fat)
    }

    var canLog: Bool { calories > 0 }

    /// Fills the form from a saved food so it can be tweaked before logging.
    func fill(from item: FoodItem) {
        name = item.name
        caloriesText = Units.editable(item.calories, decimals: 0)
        proteinText = Units.editable(item.proteinG)
        carbsText = Units.editable(item.carbsG)
        fatText = Units.editable(item.fatG)
        saveAsFavorite = item.isFavorite
    }

    func reset() {
        name = ""
        caloriesText = ""
        proteinText = ""
        carbsText = ""
        fatText = ""
        saveAsFavorite = false
        source = "manual"
    }
}
