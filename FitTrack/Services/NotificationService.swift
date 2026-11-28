import Foundation
import UserNotifications

/// Workout reminders: one local notification per upcoming training day at the chosen time.
/// Today's reminder is removed as soon as a workout is logged (Apple Health, manual or in-app).
enum NotificationService {
    private static let prefix = "workout-reminder-"
    private static let daysAhead = 14

    @discardableResult
    static func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    /// Rebuilds the pending reminders. Call on launch/foreground and after changes.
    static func sync(enabled: Bool, hour: Int, minute: Int, trainingWeekdays: [Int], workoutDoneToday: Bool,
                     calendar: Calendar = .current) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix(prefix) })
        guard enabled else { return }

        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined {
            guard await requestAuthorization() else { return }
        } else if settings.authorizationStatus == .denied {
            return
        }

        let todayStart = calendar.startOfDay(for: .now)
        for offset in 0..<daysAhead {
            guard let day = calendar.date(byAdding: .day, value: offset, to: todayStart),
                  trainingWeekdays.contains(calendar.component(.weekday, from: day)),
                  let fireDate = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day),
                  fireDate > .now else { continue }
            if offset == 0 && workoutDoneToday { continue }

            let content = UNMutableNotificationContent()
            content.title = "Workout reminder"
            content.body = "No workout logged yet today. Even a short session keeps your streak alive."
            content.sound = .default
            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            let id = prefix + fireDate.formatted(.iso8601.year().month().day())
            try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
        }
    }

    @MainActor
    static func sync(profile: UserProfile, workoutDoneToday: Bool) async {
        // Read the SwiftData model on the main actor, then hand plain values over.
        let enabled = profile.workoutRemindersEnabled
        let hour = profile.workoutReminderHour
        let minute = profile.workoutReminderMinute
        let days = profile.trainingWeekdays
        await sync(enabled: enabled, hour: hour, minute: minute, trainingWeekdays: days,
                   workoutDoneToday: workoutDoneToday)
    }
}
