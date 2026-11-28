import Foundation

enum Sex: String, Codable, CaseIterable, Identifiable {
    case male, female
    var id: String { rawValue }
    var label: String { self == .male ? "Male" : "Female" }
    /// Minimum daily calorie target the app will ever set.
    var calorieFloor: Int { self == .male ? 1500 : 1200 }
}

enum ActivityLevel: String, Codable, CaseIterable, Identifiable {
    case sedentary, light, moderate, active, veryActive
    var id: String { rawValue }

    var label: String {
        switch self {
        case .sedentary: "Sedentary"
        case .light: "Lightly active"
        case .moderate: "Moderately active"
        case .active: "Very active"
        case .veryActive: "Extremely active"
        }
    }

    var detail: String {
        switch self {
        case .sedentary: "Desk job, little exercise"
        case .light: "Light exercise 1–3 days/week"
        case .moderate: "Moderate exercise 3–5 days/week"
        case .active: "Hard exercise 6–7 days/week"
        case .veryActive: "Physical job plus hard training"
        }
    }

    /// Standard TDEE multipliers applied to BMR.
    var multiplier: Double {
        switch self {
        case .sedentary: 1.2
        case .light: 1.375
        case .moderate: 1.55
        case .active: 1.725
        case .veryActive: 1.9
        }
    }
}

enum TrainingExperience: String, Codable, CaseIterable, Identifiable {
    case beginner, intermediate, advanced
    var id: String { rawValue }
    var label: String { rawValue.capitalized }

    /// Max weekly weight gain (% of body weight) for a lean bulk.
    /// Iraki et al. 2019 (PMID 31247944): ~0.25–0.5 %/week, faster for novices.
    var maxGainPercentPerWeek: Double {
        switch self {
        case .beginner: 0.5
        case .intermediate: 0.375
        case .advanced: 0.25
        }
    }
}

enum Equipment: String, Codable, CaseIterable, Identifiable {
    case gym, home, bodyweight
    var id: String { rawValue }
    var label: String {
        switch self {
        case .gym: "Full gym"
        case .home: "Home equipment"
        case .bodyweight: "Bodyweight only"
        }
    }
}

enum GoalType: String, Codable, CaseIterable, Identifiable {
    case loseFat, maintain, recomp, gainMuscle
    var id: String { rawValue }
    var label: String {
        switch self {
        case .loseFat: "Lose fat"
        case .maintain: "Maintain"
        case .recomp: "Recomp"
        case .gainMuscle: "Build muscle"
        }
    }
}

enum MealType: String, Codable, CaseIterable, Identifiable {
    case breakfast, lunch, dinner, snack
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    var symbol: String {
        switch self {
        case .breakfast: "sunrise"
        case .lunch: "sun.max"
        case .dinner: "moon.stars"
        case .snack: "carrot"
        }
    }

    /// Best-guess meal for the current time of day so logging needs fewer taps.
    static func suggested(for date: Date = .now, calendar: Calendar = .current) -> MealType {
        let hour = calendar.component(.hour, from: date)
        switch hour {
        case 4..<11: return .breakfast
        case 11..<15: return .lunch
        case 17..<22: return .dinner
        default: return .snack
        }
    }
}

enum UnitSystem: String, Codable, CaseIterable, Identifiable {
    case imperial, metric
    var id: String { rawValue }
    var label: String { self == .imperial ? "Imperial (lb, ft)" : "Metric (kg, cm)" }
    var weightUnit: String { self == .imperial ? "lb" : "kg" }
}
