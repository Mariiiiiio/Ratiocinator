import Foundation
import UserNotifications

final class MonthlyReportNotificationService: @unchecked Sendable {
    static let shared = MonthlyReportNotificationService()

    private let center = UNUserNotificationCenter.current()

    private init() {}

    func notifyGenerated(_ report: MonthlyReportRecord) async throws {
        guard await ensurePermission() else { return }
        guard !hasNotified(report) else { return }

        let content = UNMutableNotificationContent()
        content.title = "\(report.year) 年 \(report.month) 月月報已產生"
        content.body = "收入 \(report.incomeTotal.twdString)，支出 \(report.expenseTotal.twdString)，結餘 \(report.surplus.twdString)"
        content.sound = .default
        content.threadIdentifier = "ratiocinator.monthlyReport"

        let request = UNNotificationRequest(
            identifier: "monthly-report-\(report.year)-\(report.month)",
            content: content,
            trigger: nil
        )

        try await center.add(request)
        markNotified(report)
    }

    /// Schedules a monthly reminder to open Ratiocinator. The app still generates
    /// the report on launch; this reminder is the reliable nudge.
    func scheduleNextMonthlyReminder(now: Date = Date()) async {
        guard await ensurePermission() else { return }

        let cal = Calendar.current
        guard let nextMonth = cal.date(byAdding: .month, value: 1, to: now),
              let nextMonthStart = cal.dateInterval(of: .month, for: nextMonth)?.start,
              let triggerDate = cal.date(bySettingHour: ReminderSettings.hour, minute: 0, second: 0, of: nextMonthStart),
              triggerDate > now else {
            return
        }

        center.removePendingNotificationRequests(withIdentifiers: ["monthly-report-reminder"])

        let content = UNMutableNotificationContent()
        content.title = "Ratiocinator 月報時間"
        content.body = "打開 Ratiocinator 查看上個月的收入、支出、結餘與重點分析。"
        content.sound = .default
        content.threadIdentifier = "ratiocinator.monthlyReport"

        let trigger = UNCalendarNotificationTrigger(
            dateMatching: cal.dateComponents([.year, .month, .day, .hour, .minute], from: triggerDate),
            repeats: false
        )
        let request = UNNotificationRequest(
            identifier: "monthly-report-reminder",
            content: content,
            trigger: trigger
        )
        try? await center.add(request)
    }

    private func ensurePermission() async -> Bool {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .denied:
            return false
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        @unknown default:
            return false
        }
    }

    private func hasNotified(_ report: MonthlyReportRecord) -> Bool {
        UserDefaults.standard.bool(forKey: storageKey(report))
    }

    private func markNotified(_ report: MonthlyReportRecord) {
        UserDefaults.standard.set(true, forKey: storageKey(report))
    }

    private func storageKey(_ report: MonthlyReportRecord) -> String {
        "com.ratiocinator.monthlyReport.notified.\(report.year)-\(report.month)"
    }
}
