import Foundation

/// Calories and macros, used for both totals and targets.
struct MacroTotals: Equatable {
    var calories: Double = 0
    var protein: Double = 0
    var carbs: Double = 0
    var fat: Double = 0

    static let zero = MacroTotals()

    static func + (lhs: MacroTotals, rhs: MacroTotals) -> MacroTotals {
        MacroTotals(calories: lhs.calories + rhs.calories,
                    protein: lhs.protein + rhs.protein,
                    carbs: lhs.carbs + rhs.carbs,
                    fat: lhs.fat + rhs.fat)
    }

    static func sum<S: Sequence>(_ items: S) -> MacroTotals where S.Element == MacroTotals {
        items.reduce(.zero, +)
    }

    /// Calories implied by the macros (4/4/9 kcal per gram).
    var caloriesFromMacros: Double { protein * 4 + carbs * 4 + fat * 9 }
}
