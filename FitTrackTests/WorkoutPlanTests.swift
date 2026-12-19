import XCTest
@testable import FitTrack

final class WorkoutPlanTests: XCTestCase {
    private let profile = PlanProfileSnapshot(
        age: 30, sex: .male, heightCm: 180, weightKg: 85, goalWeightKg: 80, goalType: .loseFat,
        experience: .intermediate, equipment: .gym, trainingWeekdays: [2, 4, 6], sessionMinutes: 60,
        calorieTarget: 2300, proteinTargetG: 176)

    /// A response shaped exactly like the schema, as the API would return it.
    private let sampleJSON = """
    {"planName":"Strength + Conditioning","goalFocus":"fat_loss","summary":"Three full-body days.",
     "progressionNotes":"Add 2.5 kg when you hit the top of the range.","changesFromLastWeek":"First week",
     "days":[
      {"weekday":2,"title":"Full Body A","focus":"Squat + push","estimatedMinutes":55,"warmup":"5 min bike",
       "exercises":[{"name":"Back Squat","category":"compound","sets":3,"repsLow":6,"repsHigh":8,"restSeconds":150,
                     "targetWeightKg":null,"rir":2,"notes":"Pick a weight you could lift 2 more times."}],
       "conditioning":{"type":"Bike intervals","durationMinutes":10,"details":"30s hard / 60s easy"}},
      {"weekday":4,"title":"Full Body B","focus":"Hinge + pull","estimatedMinutes":55,"warmup":"5 min row",
       "exercises":[{"name":"Romanian Deadlift","category":"compound","sets":3,"repsLow":8,"repsHigh":10,"restSeconds":120,
                     "targetWeightKg":60,"rir":2,"notes":""}],"conditioning":null},
      {"weekday":6,"title":"Full Body C","focus":"Press + legs","estimatedMinutes":50,"warmup":"5 min walk",
       "exercises":[{"name":"Bench Press","category":"compound","sets":3,"repsLow":6,"repsHigh":10,"restSeconds":150,
                     "targetWeightKg":70,"rir":1,"notes":""}],"conditioning":null}
     ]}
    """

    private func decode() throws -> WeeklyPlan {
        try JSONDecoder().decode(WeeklyPlan.self, from: Data(sampleJSON.utf8))
    }

    func testDecodesSchemaShapedJSON() throws {
        let plan = try decode()
        XCTAssertEqual(plan.days.count, 3)
        XCTAssertNil(plan.days[0].exercises[0].targetWeightKg)
        XCTAssertEqual(plan.days[0].conditioning?.durationMinutes, 10)
        XCTAssertNil(plan.days[1].conditioning)
    }

    func testValidPlanHasNoProblems() throws {
        XCTAssertEqual(WorkoutPlanValidator.problems(in: try decode(), profile: profile), [])
    }

    func testWrongWeekdaysFlagged() throws {
        var plan = try decode()
        plan.days.removeLast()
        XCTAssertFalse(WorkoutPlanValidator.problems(in: plan, profile: profile).isEmpty)
    }

    func testBadRepsAndLongSessionFlagged() throws {
        var plan = try decode()
        plan.days[0].exercises[0].repsLow = 12
        plan.days[0].exercises[0].repsHigh = 8
        plan.days[1].estimatedMinutes = 120
        let problems = WorkoutPlanValidator.problems(in: plan, profile: profile)
        XCTAssertTrue(problems.contains { $0.contains("reps range") })
        XCTAssertTrue(problems.contains { $0.contains("estimatedMinutes") })
    }

    func testBodyweightPlanRejectsExternalLoad() throws {
        var bw = profile
        bw.equipment = .bodyweight
        let problems = WorkoutPlanValidator.problems(in: try decode(), profile: bw)
        XCTAssertTrue(problems.contains { $0.contains("bodyweight") })
    }

    func testSchemaIsSerializableAndStrict() throws {
        let schema = WorkoutPlanSchema.schema(allowedWeekdays: [6, 2, 4])
        let data = try JSONSerialization.data(withJSONObject: schema)
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(text.contains("\"additionalProperties\":false"))
        XCTAssertTrue(text.contains("[2,4,6]"))
    }

    func testPromptMentionsGoalAndEquipment() {
        let prompt = PlanPromptBuilder.generationPrompt(profile: profile, history: .empty)
        XCTAssertTrue(prompt.contains("fat_loss"))
        XCTAssertTrue(prompt.contains("Full gym"))
        XCTAssertTrue(prompt.contains("No workouts logged"))
    }
}
