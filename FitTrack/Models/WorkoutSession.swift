import Foundation
import SwiftData

struct SetLog: Codable, Equatable, Identifiable {
    var id = UUID()
    var weightKg: Double?
    var reps: Int?
    var done = false
}

struct ExerciseLog: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var targetSets: Int
    var repsLow: Int
    var repsHigh: Int
    var restSeconds: Int
    var targetWeightKg: Double?
    var notes: String
    var sets: [SetLog]

    var completedSets: [SetLog] { sets.filter(\.done) }

    /// Plain summary for prompts and history, e.g. "60kg×10, 60kg×9".
    var performedSummary: String {
        let done = completedSets
        guard !done.isEmpty else { return "not done" }
        return done.map { set in
            let w = set.weightKg.map { "\(Units.editable($0))kg" } ?? "BW"
            return "\(w)×\(set.reps ?? 0)"
        }.joined(separator: ", ")
    }
}

/// One workout performed in the app.
@Model
final class WorkoutSession {
    var uuid: UUID = UUID()
    var planID: UUID?
    var weekday: Int = 1
    var title: String = ""
    var startedAt: Date = Date.now
    var completedAt: Date?
    var exercisesData: Data = Data()

    init(planID: UUID?, day: PlanDay, exercises: [ExerciseLog]) {
        self.planID = planID
        self.weekday = day.weekday
        self.title = day.title
        self.exercisesData = (try? JSONEncoder().encode(exercises)) ?? Data()
    }

    var exercises: [ExerciseLog] {
        get { (try? JSONDecoder().decode([ExerciseLog].self, from: exercisesData)) ?? [] }
        set { exercisesData = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }

    var isCompleted: Bool { completedAt != nil }

    var completedSetCount: Int { exercises.reduce(0) { $0 + $1.completedSets.count } }
    var totalSetCount: Int { exercises.reduce(0) { $0 + $1.sets.count } }
}
