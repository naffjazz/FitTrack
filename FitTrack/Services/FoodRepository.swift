import Foundation
import SwiftData

/// Writes for food logging. Reads happen through `@Query` in views.
@MainActor
struct FoodRepository {
    let context: ModelContext

    /// Logs a food and keeps the saved-foods list (recents/favorites) up to date.
    @discardableResult
    func log(name: String, macros: MacroTotals, meal: MealType, date: Date,
             saveAsFavorite: Bool = false, source: String = "manual") -> FoodEntry {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let entry = FoodEntry(name: trimmed.isEmpty ? "Quick add" : trimmed,
                              calories: macros.calories, proteinG: macros.protein,
                              carbsG: macros.carbs, fatG: macros.fat,
                              meal: meal, date: date, source: source)
        context.insert(entry)
        if !trimmed.isEmpty {
            upsertSavedFood(name: trimmed, macros: macros, meal: meal, favorite: saveAsFavorite)
        }
        save()
        return entry
    }

    /// One-tap re-log from a favorite or recent.
    @discardableResult
    func quickLog(_ item: FoodItem, meal: MealType, date: Date) -> FoodEntry {
        let entry = FoodEntry(name: item.name, calories: item.calories, proteinG: item.proteinG,
                              carbsG: item.carbsG, fatG: item.fatG, meal: meal,
                              date: date, source: "quick")
        context.insert(entry)
        item.lastUsedAt = .now
        item.useCount += 1
        save()
        return entry
    }

    func delete(_ entry: FoodEntry) {
        context.delete(entry)
        save()
    }

    func toggleFavorite(_ item: FoodItem) {
        item.isFavorite.toggle()
        save()
    }

    func deleteSavedFood(_ item: FoodItem) {
        context.delete(item)
        save()
    }

    func savedFood(named name: String) -> FoodItem? {
        let key = FoodItem.normalize(name)
        var descriptor = FetchDescriptor<FoodItem>(predicate: #Predicate<FoodItem> { $0.normalizedName == key })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    private func upsertSavedFood(name: String, macros: MacroTotals, meal: MealType, favorite: Bool) {
        if let existing = savedFood(named: name) {
            existing.name = name
            existing.calories = macros.calories
            existing.proteinG = macros.protein
            existing.carbsG = macros.carbs
            existing.fatG = macros.fat
            existing.defaultMealRaw = meal.rawValue
            existing.lastUsedAt = .now
            existing.useCount += 1
            if favorite { existing.isFavorite = true }
        } else {
            let item = FoodItem(name: name, calories: macros.calories, proteinG: macros.protein,
                                carbsG: macros.carbs, fatG: macros.fat, meal: meal, isFavorite: favorite)
            item.useCount = 1
            context.insert(item)
        }
    }

    private func save() {
        do { try context.save() } catch { print("FoodRepository save failed: \(error)") }
    }
}
