import Foundation

/// A week of training as returned by Claude. Mirrors `WorkoutPlanSchema.schema` exactly.
struct WeeklyPlan: Codable, Equatable {
    var planName: String
    var goalFocus: String
    var summary: String
    var progressionNotes: String
    var changesFromLastWeek: String
    var days: [PlanDay]
}

struct PlanDay: Codable, Equatable, Identifiable {
    /// Calendar weekday: 1 = Sunday … 7 = Saturday.
    var weekday: Int
    var title: String
    var focus: String
    var estimatedMinutes: Int
    var warmup: String
    var exercises: [PlanExercise]
    var conditioning: Conditioning?

    var id: Int { weekday }

    var weekdayName: String { Calendar.current.weekdaySymbols[(weekday - 1 + 7) % 7] }
    var shortWeekdayName: String { Calendar.current.shortWeekdaySymbols[(weekday - 1 + 7) % 7] }
}

struct PlanExercise: Codable, Equatable, Identifiable, Hashable {
    var name: String
    var category: String
    var sets: Int
    var repsLow: Int
    var repsHigh: Int
    var restSeconds: Int
    /// Suggested working weight in kg; nil for bodyweight or when no history exists.
    var targetWeightKg: Double?
    /// Reps in reserve to aim for on working sets.
    var rir: Int
    var notes: String

    var id: String { name }

    var repsText: String { repsLow == repsHigh ? "\(repsLow)" : "\(repsLow)–\(repsHigh)" }
    var prescription: String { "\(sets) × \(repsText) · rest \(Self.formatRest(restSeconds))" }

    static func formatRest(_ seconds: Int) -> String {
        seconds >= 60 ? "\(seconds / 60):\(String(format: "%02d", seconds % 60))" : "\(seconds)s"
    }
}

struct Conditioning: Codable, Equatable, Hashable {
    var type: String
    var durationMinutes: Int
    var details: String
}
