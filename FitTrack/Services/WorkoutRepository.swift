import Foundation
import SwiftData

/// Reads and writes plans and sessions, and summarizes history for Claude.
@MainActor
struct WorkoutRepository {
    let context: ModelContext
    var calendar: Calendar = .current

    func activePlan() -> WorkoutPlan? {
        var descriptor = FetchDescriptor<WorkoutPlan>(predicate: #Predicate<WorkoutPlan> { $0.isActive == true },
                                                      sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    /// Saves a plan and makes it the only active one.
    @discardableResult
    func activate(_ plan: WeeklyPlan, source: String) -> WorkoutPlan {
        let all = (try? context.fetch(FetchDescriptor<WorkoutPlan>())) ?? []
        all.forEach { $0.isActive = false }
        let stored = WorkoutPlan(plan: plan, source: source, isActive: true)
        context.insert(stored)
        save()
        return stored
    }

    func sessions(since date: Date) -> [WorkoutSession] {
        let descriptor = FetchDescriptor<WorkoutSession>(
            predicate: #Predicate<WorkoutSession> { $0.startedAt >= date },
            sortBy: [SortDescriptor(\.startedAt)])
        return (try? context.fetch(descriptor)) ?? []
    }

    /// Most recent completed performance of an exercise, for "last time" hints and prefill.
    func lastPerformance(of exerciseName: String, before date: Date = .now) -> ExerciseLog? {
        var descriptor = FetchDescriptor<WorkoutSession>(
            predicate: #Predicate<WorkoutSession> { $0.completedAt != nil && $0.startedAt < date },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
        descriptor.fetchLimit = 30
        let key = exerciseName.lowercased()
        for session in (try? context.fetch(descriptor)) ?? [] {
            if let log = session.exercises.first(where: { $0.name.lowercased() == key && !$0.completedSets.isEmpty }) {
                return log
            }
        }
        return nil
    }

    /// Creates a session for a plan day, prefilled with the target or last-used weights.
    func startSession(for day: PlanDay, plan: WorkoutPlan?) -> WorkoutSession {
        let logs = day.exercises.map { ex -> ExerciseLog in
            let last = lastPerformance(of: ex.name)
            let lastWeight = last?.completedSets.compactMap(\.weightKg).max()
            let weight = ex.targetWeightKg ?? lastWeight
            let sets = (0..<ex.sets).map { _ in SetLog(weightKg: weight, reps: nil, done: false) }
            return ExerciseLog(name: ex.name, targetSets: ex.sets, repsLow: ex.repsLow, repsHigh: ex.repsHigh,
                               restSeconds: ex.restSeconds, targetWeightKg: ex.targetWeightKg,
                               notes: ex.notes, sets: sets)
        }
        let session = WorkoutSession(planID: plan?.uuid, day: day, exercises: logs)
        context.insert(session)
        save()
        return session
    }

    /// Marks a session finished and ticks "workout done" for today.
    func finish(_ session: WorkoutSession) {
        session.completedAt = .now
        DailyLogRepository(context: context).log(for: session.startedAt).appWorkoutCompleted = true
        save()
    }

    func delete(_ session: WorkoutSession) {
        context.delete(session)
        save()
    }

    /// Summary of the last 14 days for the plan prompt.
    func historySummary(profile: UserProfile, weightTrend: String? = nil) -> TrainingHistorySummary {
        let now = Date.now
        let twoWeeksAgo = calendar.date(byAdding: .day, value: -14, to: now) ?? now
        let weekAgo = calendar.date(byAdding: .day, value: -7, to: now) ?? now

        let recent = sessions(since: twoWeeksAgo).filter(\.isCompleted)
        var lines: [String] = []
        for session in recent {
            let date = session.startedAt.formatted(.dateTime.month(.abbreviated).day())
            for ex in session.exercises {
                lines.append("\(date) \(session.title) – \(ex.name) (target \(ex.targetSets)×\(ex.repsLow)-\(ex.repsHigh)): \(ex.performedSummary)")
            }
        }

        // Planned sessions in the last 7 days = training weekdays that fell in that window.
        var planned = 0
        var day = calendar.startOfDay(for: weekAgo)
        while day < calendar.startOfDay(for: now) {
            if profile.trainingWeekdays.contains(calendar.component(.weekday, from: day)) { planned += 1 }
            day = calendar.date(byAdding: .day, value: 1, to: day) ?? now
        }
        let lastWeekLogs = (try? context.fetch(FetchDescriptor<DailyLog>(
            predicate: #Predicate<DailyLog> { $0.dayStart >= weekAgo }))) ?? []
        let completedDays = lastWeekLogs.filter { $0.workoutDone && $0.dayStart < calendar.startOfDay(for: now) }.count
        let hkWorkouts = lastWeekLogs.reduce(0) { $0 + $1.healthKitWorkoutCount }

        return TrainingHistorySummary(lines: Array(lines.suffix(80)), plannedSessions: planned,
                                      completedSessions: completedDays,
                                      healthKitWorkouts: hkWorkouts, weightTrend: weightTrend)
    }

    func save() {
        do { try context.save() } catch { print("WorkoutRepository save failed: \(error)") }
    }
}
