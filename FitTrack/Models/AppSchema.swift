import SwiftData

enum AppSchema {
    /// Every SwiftData model in the app. Add new models here.
    static let models: [any PersistentModel.Type] = [
        UserProfile.self,
        FoodEntry.self,
        FoodItem.self,
        GoalDefinition.self,
        DailyLog.self,
        WorkoutPlan.self,
        WorkoutSession.self,
        WeightEntry.self,
    ]
}
