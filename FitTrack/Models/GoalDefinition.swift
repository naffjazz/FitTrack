import Foundation
import SwiftData

enum GoalKind: String, Codable, CaseIterable, Identifiable {
    case protein, calories, steps, water, workout, logMeals, custom
    var id: String { rawValue }

    var defaultTitle: String {
        switch self {
        case .protein: "Hit protein"
        case .calories: "Stay within calories"
        case .steps: "Steps"
        case .water: "Drink water"
        case .workout: "Workout done"
        case .logMeals: "Log all meals"
        case .custom: "Custom goal"
        }
    }

    var symbol: String {
        switch self {
        case .protein: "fish"
        case .calories: "flame"
        case .steps: "figure.walk"
        case .water: "drop.fill"
        case .workout: "dumbbell.fill"
        case .logMeals: "fork.knife"
        case .custom: "checkmark.seal"
        }
    }

    /// Whether the app can mark this goal done by itself.
    var isAutomatic: Bool { self != .custom }

    /// Whether `target` is editable for this kind, and its unit.
    var targetUnit: String? {
        switch self {
        case .steps: "steps"
        case .water: "glasses"
        case .protein: "g (0 = use my target)"
        default: nil
        }
    }
}

/// One item on the customizable daily checklist.
@Model
final class GoalDefinition {
    var uuid: UUID = UUID()
    var title: String = ""
    var kindRaw: String = GoalKind.custom.rawValue
    /// Kind-specific target: steps, glasses, or protein grams (0 = follow profile target).
    var target: Double = 0
    var isEnabled: Bool = true
    var sortOrder: Int = 0

    init(kind: GoalKind, title: String? = nil, target: Double = 0, isEnabled: Bool = true, sortOrder: Int = 0) {
        self.kindRaw = kind.rawValue
        self.title = title ?? kind.defaultTitle
        self.target = target
        self.isEnabled = isEnabled
        self.sortOrder = sortOrder
    }

    var kind: GoalKind {
        get { GoalKind(rawValue: kindRaw) ?? .custom }
        set { kindRaw = newValue.rawValue }
    }

    /// The checklist new users start with.
    static func defaults(waterGlasses: Int) -> [GoalDefinition] {
        [
            GoalDefinition(kind: .protein, sortOrder: 0),
            GoalDefinition(kind: .steps, title: "8k steps", target: 8000, sortOrder: 1),
            GoalDefinition(kind: .water, target: Double(waterGlasses), sortOrder: 2),
            GoalDefinition(kind: .workout, sortOrder: 3),
            GoalDefinition(kind: .logMeals, sortOrder: 4),
            GoalDefinition(kind: .calories, isEnabled: false, sortOrder: 5),
        ]
    }
}
