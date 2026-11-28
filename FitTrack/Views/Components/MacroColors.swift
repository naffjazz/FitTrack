import SwiftUI

enum MacroKind: CaseIterable {
    case calories, protein, carbs, fat

    var label: String {
        switch self {
        case .calories: "Calories"
        case .protein: "Protein"
        case .carbs: "Carbs"
        case .fat: "Fat"
        }
    }

    var unit: String { self == .calories ? "kcal" : "g" }

    var color: Color {
        switch self {
        case .calories: .green
        case .protein: .blue
        case .carbs: .orange
        case .fat: .pink
        }
    }

    func value(in totals: MacroTotals) -> Double {
        switch self {
        case .calories: totals.calories
        case .protein: totals.protein
        case .carbs: totals.carbs
        case .fat: totals.fat
        }
    }
}

extension Color {
    /// Card fill that adapts to light and dark mode.
    static let cardBackground = Color(uiColor: .secondarySystemGroupedBackground)
    static let screenBackground = Color(uiColor: .systemGroupedBackground)
}
