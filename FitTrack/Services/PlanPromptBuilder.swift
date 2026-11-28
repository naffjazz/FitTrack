import Foundation

/// Recent training data summarized for the prompt.
struct TrainingHistorySummary {
    var lines: [String]                // one line per exercise performance
    var plannedSessions: Int
    var completedSessions: Int
    var healthKitWorkouts: Int
    var weightTrend: String?           // filled in by Phase 4

    var adherencePercent: Int {
        plannedSessions > 0 ? Int((Double(completedSessions) / Double(plannedSessions) * 100).rounded()) : 0
    }

    static let empty = TrainingHistorySummary(lines: [], plannedSessions: 0, completedSessions: 0, healthKitWorkouts: 0)
}

/// Builds the prompts for plan generation, weekly adjustment and repair.
enum PlanPromptBuilder {
    static let systemPrompt = """
    You are an experienced strength and conditioning coach writing a one-week training plan for a \
    single person who will follow it in a phone app. Your answer must be a plan that is safe, \
    realistic for their experience and equipment, and fits the session length.

    Programming rules by goal:
    - fat_loss: resistance training to keep muscle (mostly compound lifts, moderate volume, 1–3 reps in \
    reserve) plus conditioning: a short finisher (intervals or steady cardio, 8–20 minutes) on most days. \
    Use the conditioning field for it.
    - muscle_gain: hypertrophy with progressive overload. About 10–20 hard sets per muscle group per \
    week, compounds at 5–10 reps and accessories at 8–15 reps, 0–3 reps in reserve. Conditioning is \
    optional and short.
    - recomp: hypertrophy-focused resistance training like muscle_gain, at slightly lower volume, plus \
    1–2 short conditioning pieces in the week.
    - maintenance: balanced full-body strength with light conditioning.

    General rules:
    - Use only the equipment available. "Bodyweight only" means no external load: targetWeightKg must \
    be null. "Home equipment" means dumbbells, bands, a bench and a pull-up bar.
    - Beginners: simple, stable exercise variations, full-body or upper/lower splits, 2–4 sets. \
    Advanced lifters can handle more volume and specialization.
    - Fit each session in the stated time, including warm-up and rest. Count roughly 2–3 minutes per \
    working set including rest.
    - Rest: 120–180 s for heavy compounds, 60–90 s for accessories, 30–60 s for core.
    - targetWeightKg: base it on the person's logged weights when available (progress using double \
    progression: if every set reached the top of the rep range, add about 2.5–5%; if they missed the \
    bottom of the range, keep or reduce by about 5%). With no history, use null and say in notes how \
    to choose a starting weight (e.g. "pick a weight you could lift 2 more times").
    - Weekdays are numbers: 1 = Sunday, 2 = Monday, … 7 = Saturday. Create exactly one day for each \
    training weekday given, and avoid hard sessions on the same muscles on back-to-back days.
    - Keep notes short and practical (form cues, tempo, substitutions).
    - changesFromLastWeek: for a first plan, write "First week". For an adjustment, list the main \
    changes and why, in two to four short sentences.
    """

    static func generationPrompt(profile: PlanProfileSnapshot, history: TrainingHistorySummary) -> String {
        """
        Write my training plan for this week.

        \(profileBlock(profile))

        \(historyBlock(history))
        """
    }

    static func adjustmentPrompt(profile: PlanProfileSnapshot, currentPlan: WeeklyPlan,
                                 history: TrainingHistorySummary) -> String {
        let planJSON = (try? String(data: JSONEncoder.pretty.encode(currentPlan), encoding: .utf8)) ?? "{}"
        return """
        It's time for my weekly check-in. Adjust last week's plan for the coming week using what I \
        actually did. Apply progressive overload where I hit my targets, ease off where I struggled, \
        and if my adherence was low, make the plan easier to stick to (fewer exercises or shorter \
        sessions) rather than harder. Keep the same overall structure unless there's a good reason.

        \(profileBlock(profile))

        \(historyBlock(history))

        Last week's plan:
        \(planJSON)
        """
    }

    static func repairPrompt(original: String, plan: WeeklyPlan, problems: [String]) -> String {
        let planJSON = (try? String(data: JSONEncoder.pretty.encode(plan), encoding: .utf8)) ?? "{}"
        return """
        \(original)

        A previous draft of this plan broke these rules:
        \(problems.map { "- \($0)" }.joined(separator: "\n"))

        Previous draft:
        \(planJSON)

        Return a corrected plan that fixes every problem above.
        """
    }

    private static func profileBlock(_ p: PlanProfileSnapshot) -> String {
        let goal: String = switch p.goalType {
        case .loseFat: "fat_loss"
        case .gainMuscle: "muscle_gain"
        case .recomp: "recomp"
        case .maintain: "maintenance"
        }
        let days = p.trainingWeekdays.map { "\($0) (\(Calendar(identifier: .gregorian).weekdaySymbols[$0 - 1]))" }
        return """
        About me:
        - \(p.age)-year-old \(p.sex.rawValue), \(Int(p.heightCm)) cm, \(String(format: "%.1f", p.weightKg)) kg; goal weight \(String(format: "%.1f", p.goalWeightKg)) kg
        - Goal: \(goal)
        - Training experience: \(p.experience.rawValue)
        - Equipment: \(p.equipment.label)
        - Training weekdays: \(days.joined(separator: ", "))
        - Session length: \(p.sessionMinutes) minutes
        - Nutrition: \(p.calorieTarget) kcal/day, \(p.proteinTargetG) g protein
        """
    }

    private static func historyBlock(_ h: TrainingHistorySummary) -> String {
        var text = "Recent training (last 14 days):\n"
        if h.lines.isEmpty {
            text += "- No workouts logged in the app yet.\n"
        } else {
            text += h.lines.map { "- \($0)" }.joined(separator: "\n") + "\n"
        }
        if h.plannedSessions > 0 {
            text += "- Adherence last 7 days: \(h.completedSessions)/\(h.plannedSessions) planned sessions (\(h.adherencePercent)%)\n"
        }
        if h.healthKitWorkouts > 0 {
            text += "- Other workouts recorded in Apple Health in the last 7 days: \(h.healthKitWorkouts)\n"
        }
        if let trend = h.weightTrend {
            text += "- Body weight trend: \(trend)\n"
        }
        return text
    }
}

extension JSONEncoder {
    static var pretty: JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }
}
