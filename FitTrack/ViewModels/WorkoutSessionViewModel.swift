import Foundation
import Observation
import SwiftData
import UserNotifications

/// Live state for an in-progress workout: set check-offs, weights, reps and the rest timer.
@MainActor
@Observable
final class WorkoutSessionViewModel {
    let session: WorkoutSession
    var exercises: [ExerciseLog]
    /// When the current rest period ends; nil when not resting.
    private(set) var restEndsAt: Date?
    private(set) var restDuration: Int = 0

    private let context: ModelContext
    private static let restNotificationID = "rest-timer"

    init(session: WorkoutSession, context: ModelContext) {
        self.session = session
        self.context = context
        self.exercises = session.exercises
    }

    var completedSets: Int { exercises.reduce(0) { $0 + $1.completedSets.count } }
    var totalSets: Int { exercises.reduce(0) { $0 + $1.sets.count } }
    var progress: Double { totalSets > 0 ? Double(completedSets) / Double(totalSets) : 0 }

    func lastPerformance(for exercise: ExerciseLog) -> String? {
        WorkoutRepository(context: context).lastPerformance(of: exercise.name, before: session.startedAt)?.performedSummary
    }

    // MARK: Editing

    func setWeight(_ kg: Double?, exercise: Int, set: Int) {
        exercises[exercise].sets[set].weightKg = kg
        persist()
    }

    func setReps(_ reps: Int?, exercise: Int, set: Int) {
        exercises[exercise].sets[set].reps = reps
        persist()
    }

    /// Checks a set off (filling reps with the target if blank) and starts the rest timer.
    func toggleSet(exercise e: Int, set s: Int) {
        var set = exercises[e].sets[s]
        set.done.toggle()
        if set.done && set.reps == nil { set.reps = exercises[e].repsHigh }
        exercises[e].sets[s] = set
        // Carry the weight forward to later sets that are still empty.
        if set.done, let w = set.weightKg {
            for i in (s + 1)..<exercises[e].sets.count where exercises[e].sets[i].weightKg == nil {
                exercises[e].sets[i].weightKg = w
            }
        }
        persist()
        if set.done { startRest(seconds: exercises[e].restSeconds) }
    }

    func addSet(exercise e: Int) {
        let last = exercises[e].sets.last
        exercises[e].sets.append(SetLog(weightKg: last?.weightKg, reps: nil, done: false))
        persist()
    }

    func removeSet(exercise e: Int, set s: Int) {
        guard exercises[e].sets.indices.contains(s) else { return }
        exercises[e].sets.remove(at: s)
        persist()
    }

    func finish() {
        persist()
        cancelRest()
        WorkoutRepository(context: context).finish(session)
        let profile = try? context.fetch(FetchDescriptor<UserProfile>()).first
        if let profile {
            Task { await NotificationService.sync(profile: profile, workoutDoneToday: true) }
        }
    }

    func discard() {
        cancelRest()
        WorkoutRepository(context: context).delete(session)
    }

    private func persist() {
        session.exercises = exercises
        try? context.save()
    }

    // MARK: Rest timer

    func startRest(seconds: Int) {
        guard seconds > 0 else { return }
        restDuration = seconds
        restEndsAt = Date.now.addingTimeInterval(TimeInterval(seconds))
        scheduleRestNotification()
    }

    func addRest(_ seconds: Int) {
        guard let end = restEndsAt else { return }
        restEndsAt = end.addingTimeInterval(TimeInterval(seconds))
        restDuration += seconds
        scheduleRestNotification()
    }

    func cancelRest() {
        restEndsAt = nil
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.restNotificationID])
    }

    /// Notifies if the app is in the background when rest ends.
    private func scheduleRestNotification() {
        guard let end = restEndsAt else { return }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.restNotificationID])
        let content = UNMutableNotificationContent()
        content.title = "Rest over"
        content.body = "Time for your next set."
        content.sound = .default
        let interval = max(1, end.timeIntervalSinceNow)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        center.add(UNNotificationRequest(identifier: Self.restNotificationID, content: content, trigger: trigger))
    }
}
