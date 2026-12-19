import Foundation

/// The facts about the user that plan generation and validation need.
struct PlanProfileSnapshot: Equatable {
    var age: Int
    var sex: Sex
    var heightCm: Double
    var weightKg: Double
    var goalWeightKg: Double
    var goalType: GoalType
    var experience: TrainingExperience
    var equipment: Equipment
    var trainingWeekdays: [Int]
    var sessionMinutes: Int
    var calorieTarget: Int
    var proteinTargetG: Int

    init(profile: UserProfile) {
        age = profile.age
        sex = profile.sex
        heightCm = profile.heightCm
        weightKg = profile.currentWeightKg
        goalWeightKg = profile.goalWeightKg
        goalType = profile.goalType
        experience = profile.experience
        equipment = profile.equipment
        trainingWeekdays = profile.trainingWeekdays.sorted()
        sessionMinutes = profile.sessionMinutes
        calorieTarget = profile.calorieTarget
        proteinTargetG = profile.proteinTargetG
    }

    init(age: Int, sex: Sex, heightCm: Double, weightKg: Double, goalWeightKg: Double, goalType: GoalType,
         experience: TrainingExperience, equipment: Equipment, trainingWeekdays: [Int], sessionMinutes: Int,
         calorieTarget: Int, proteinTargetG: Int) {
        self.age = age; self.sex = sex; self.heightCm = heightCm; self.weightKg = weightKg
        self.goalWeightKg = goalWeightKg; self.goalType = goalType; self.experience = experience
        self.equipment = equipment; self.trainingWeekdays = trainingWeekdays.sorted()
        self.sessionMinutes = sessionMinutes; self.calorieTarget = calorieTarget; self.proteinTargetG = proteinTargetG
    }
}

/// Strict JSON schema sent as `output_config.format`. The API guarantees the reply matches it.
/// (Numeric ranges aren't supported in these schemas, so `WorkoutPlanValidator` checks them.)
enum WorkoutPlanSchema {
    static let categories = ["compound", "isolation", "core", "conditioning", "mobility"]
    static let goalFocuses = ["fat_loss", "muscle_gain", "recomp", "maintenance"]

    static func schema(allowedWeekdays: [Int]) -> [String: Any] {
        let string: [String: Any] = ["type": "string"]
        let integer: [String: Any] = ["type": "integer"]

        let exercise: [String: Any] = [
            "type": "object",
            "additionalProperties": false,
            "required": ["name", "category", "sets", "repsLow", "repsHigh", "restSeconds", "targetWeightKg", "rir", "notes"],
            "properties": [
                "name": string,
                "category": ["type": "string", "enum": categories],
                "sets": integer,
                "repsLow": integer,
                "repsHigh": integer,
                "restSeconds": integer,
                "targetWeightKg": ["anyOf": [["type": "number"], ["type": "null"]]],
                "rir": integer,
                "notes": string,
            ],
        ]

        let conditioning: [String: Any] = [
            "anyOf": [
                [
                    "type": "object",
                    "additionalProperties": false,
                    "required": ["type", "durationMinutes", "details"],
                    "properties": ["type": string, "durationMinutes": integer, "details": string],
                ],
                ["type": "null"],
            ],
        ]

        let day: [String: Any] = [
            "type": "object",
            "additionalProperties": false,
            "required": ["weekday", "title", "focus", "estimatedMinutes", "warmup", "exercises", "conditioning"],
            "properties": [
                "weekday": ["type": "integer", "enum": allowedWeekdays.sorted()],
                "title": string,
                "focus": string,
                "estimatedMinutes": integer,
                "warmup": string,
                "exercises": ["type": "array", "items": exercise],
                "conditioning": conditioning,
            ],
        ]

        return [
            "type": "object",
            "additionalProperties": false,
            "required": ["planName", "goalFocus", "summary", "progressionNotes", "changesFromLastWeek", "days"],
            "properties": [
                "planName": string,
                "goalFocus": ["type": "string", "enum": goalFocuses],
                "summary": string,
                "progressionNotes": string,
                "changesFromLastWeek": string,
                "days": ["type": "array", "items": day],
            ],
        ]
    }
}

/// Rules the schema can't express. Returns human-readable problems (empty = valid).
enum WorkoutPlanValidator {
    static func problems(in plan: WeeklyPlan, profile: PlanProfileSnapshot) -> [String] {
        var issues: [String] = []
        let expected = Set(profile.trainingWeekdays)
        let weekdays = plan.days.map(\.weekday)

        if Set(weekdays) != expected {
            issues.append("days must cover exactly weekdays \(expected.sorted()) (got \(weekdays))")
        }
        if Set(weekdays).count != weekdays.count {
            issues.append("each weekday may appear only once")
        }
        if plan.planName.trimmingCharacters(in: .whitespaces).isEmpty {
            issues.append("planName is empty")
        }
        if !WorkoutPlanSchema.goalFocuses.contains(plan.goalFocus) {
            issues.append("goalFocus is invalid")
        }

        for day in plan.days {
            let label = day.weekdayName
            if day.exercises.isEmpty || day.exercises.count > 12 {
                issues.append("\(label): needs 1–12 exercises (has \(day.exercises.count))")
            }
            if day.estimatedMinutes <= 0 || Double(day.estimatedMinutes) > Double(profile.sessionMinutes) * 1.25 {
                issues.append("\(label): estimatedMinutes \(day.estimatedMinutes) exceeds the \(profile.sessionMinutes)-minute session")
            }
            if let c = day.conditioning, !(1...60).contains(c.durationMinutes) {
                issues.append("\(label): conditioning duration must be 1–60 minutes")
            }
            for ex in day.exercises {
                let name = ex.name.trimmingCharacters(in: .whitespaces)
                if name.isEmpty { issues.append("\(label): an exercise has no name") }
                if !(1...10).contains(ex.sets) { issues.append("\(label) \(name): sets must be 1–10") }
                if !(1...100).contains(ex.repsLow) || !(1...100).contains(ex.repsHigh) || ex.repsLow > ex.repsHigh {
                    issues.append("\(label) \(name): reps range \(ex.repsLow)–\(ex.repsHigh) is invalid")
                }
                if !(0...600).contains(ex.restSeconds) { issues.append("\(label) \(name): rest must be 0–600 s") }
                if !(0...5).contains(ex.rir) { issues.append("\(label) \(name): rir must be 0–5") }
                if let w = ex.targetWeightKg, !(0...500).contains(w) {
                    issues.append("\(label) \(name): targetWeightKg \(w) out of range")
                }
                if profile.equipment == .bodyweight, let w = ex.targetWeightKg, w > 0 {
                    issues.append("\(label) \(name): bodyweight-only plan can't use external weight")
                }
            }
            let names = day.exercises.map { $0.name.lowercased() }
            if Set(names).count != names.count {
                issues.append("\(label): exercise names must be unique within a day")
            }
        }
        return issues
    }
}
