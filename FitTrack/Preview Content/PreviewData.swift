import Foundation
import SwiftData

/// In-memory sample data so every SwiftUI preview has something to show.
@MainActor
enum PreviewData {
    static let container: ModelContainer = {
        do {
            let config = ModelConfiguration(isStoredInMemoryOnly: true)
            let container = try ModelContainer(for: Schema(AppSchema.models), configurations: [config])
            seed(container.mainContext)
            return container
        } catch {
            fatalError("Preview container failed: \(error)")
        }
    }()

    static var profile: UserProfile {
        let descriptor = FetchDescriptor<UserProfile>()
        if let existing = try? container.mainContext.fetch(descriptor).first { return existing }
        let p = makeProfile()
        container.mainContext.insert(p)
        return p
    }

    static func makeProfile() -> UserProfile {
        let p = UserProfile()
        p.age = 32
        p.sex = .male
        p.heightCm = 180
        p.currentWeightKg = 88
        p.goalWeightKg = 80
        p.targetDate = Calendar.current.date(byAdding: .weekOfYear, value: 14, to: .now) ?? .now
        p.activityLevel = .moderate
        p.experience = .intermediate
        p.equipment = .gym
        p.goalType = .loseFat
        p.trainingWeekdays = [2, 3, 5, 6]
        p.sessionMinutes = 60
        p.unitSystem = .imperial
        p.recalculateTargets()
        return p
    }

    private static func seed(_ context: ModelContext) {
        let profile = makeProfile()
        context.insert(profile)

        for goal in GoalDefinition.defaults(waterGlasses: profile.waterGoalGlasses) {
            context.insert(goal)
        }
        let cal = Calendar.current
        let todayStart = cal.startOfDay(for: .now)
        for offset in 1...4 {
            guard let day = cal.date(byAdding: .day, value: -offset, to: todayStart) else { continue }
            let log = DailyLog(dayStart: day)
            log.allGoalsMet = true
            log.waterGlasses = 8
            log.steps = 9000
            context.insert(log)
        }
        // Six weeks of slightly noisy, gently falling weights.
        for offset in stride(from: 42, through: 0, by: -1) {
            guard let day = cal.date(byAdding: .day, value: -offset, to: todayStart),
                  offset % 3 != 1 else { continue }
            let trend = 88.0 - Double(42 - offset) * 0.07
            let noise = sin(Double(offset) * 1.7) * 0.4
            context.insert(WeightEntry(date: day.addingTimeInterval(7 * 3600), kg: trend + noise))
        }

        let today = DailyLog(dayStart: todayStart)
        today.waterGlasses = 3
        today.steps = 6420
        today.activeEnergyKcal = 410
        context.insert(today)

        let foods: [(String, Double, Double, Double, Double, MealType, Bool)] = [
            ("Greek yogurt + berries", 230, 20, 28, 4, .breakfast, true),
            ("Coffee with milk", 60, 3, 5, 3, .breakfast, true),
            ("Chicken burrito bowl", 720, 48, 75, 24, .lunch, false),
            ("Protein shake", 160, 30, 4, 2, .snack, true),
            ("Salmon, rice & broccoli", 640, 42, 60, 22, .dinner, false),
        ]
        let now = Date.now
        for (i, f) in foods.enumerated() {
            let item = FoodItem(name: f.0, calories: f.1, proteinG: f.2, carbsG: f.3, fatG: f.4,
                                meal: f.5, isFavorite: f.6)
            item.useCount = 3 + i
            item.lastUsedAt = now.addingTimeInterval(Double(-i) * 3600)
            context.insert(item)
            // Log the first four today.
            if i < 4 {
                context.insert(FoodEntry(name: f.0, calories: f.1, proteinG: f.2, carbsG: f.3, fatG: f.4,
                                         meal: f.5, date: now.addingTimeInterval(Double(-i) * 1800)))
            }
        }
    }
}
