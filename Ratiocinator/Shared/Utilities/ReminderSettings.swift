import Foundation

/// User-configurable hour of day (0-23) for all scheduled reminders
/// (subscription billing, trial endings, monthly report, loan due dates).
/// Defaults to 09:00. Bound to a Settings picker via @AppStorage on the same key.
enum ReminderSettings {
    static let hourKey = "ratiocinator.reminderHour"

    static var hour: Int {
        guard UserDefaults.standard.object(forKey: hourKey) != nil else { return 9 }
        return min(max(UserDefaults.standard.integer(forKey: hourKey), 0), 23)
    }
}
