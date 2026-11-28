import Foundation
import UserNotifications

/// Schedules local reminders for outstanding loans with a due date:
///   1. One day before the due date.
///   2. On the due date itself.
///
/// Same cancel-and-rebuild strategy as SubscriptionNotificationService —
/// every loan mutation (and app startup) cancels all `loan-due-*` requests
/// and rebuilds them from the current outstanding set.
final class LoanNotificationService: @unchecked Sendable {

    static let shared = LoanNotificationService()

    private let center = UNUserNotificationCenter.current()
    private let repo = LoanRepository()
    private let duePrefix = "loan-due-"

    private init() {}

    /// Cancel and re-schedule all loan due-date notifications.
    /// Permission is requested lazily — if denied, the service silently no-ops.
    func reschedule() async {
        let granted = await ensurePermission()
        guard granted else { return }

        await cancelExisting()

        let outstanding = (try? await repo.findOutstanding()) ?? []
        for loan in outstanding {
            await scheduleDueReminders(loan)
        }
    }

    // MARK: - Private

    private func ensurePermission() async -> Bool {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: return true
        case .denied: return false
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        @unknown default: return false
        }
    }

    private func cancelExisting() async {
        let pending = await center.pendingNotificationRequests()
        let toCancel = pending
            .map(\.identifier)
            .filter { $0.hasPrefix(duePrefix) }
        if !toCancel.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: toCancel)
        }
    }

    private func scheduleDueReminders(_ loan: Loan) async {
        guard let due = loan.dueDate else { return }
        let cal = Calendar.current
        let hour = ReminderSettings.hour

        let amount = loan.outstandingAmount.twdString
        let (dayBeforeTitle, dueDayTitle): (String, String) = {
            switch loan.kind {
            case .lend:
                return ("\(loan.counterparty) 的還款明天到期", "\(loan.counterparty) 的還款今天到期")
            case .borrow:
                return ("欠 \(loan.counterparty) 的款項明天到期", "欠 \(loan.counterparty) 的款項今天到期")
            }
        }()
        let body = loan.kind == .lend ? "待收款 \(amount)" : "待付款 \(amount)"

        if let dayBefore = cal.date(byAdding: .day, value: -1, to: due) {
            await schedule(
                identifier: "\(duePrefix)\(loan.id)-before",
                title: dayBeforeTitle,
                body: body,
                at: cal.date(bySettingHour: hour, minute: 0, second: 0, of: dayBefore) ?? dayBefore
            )
        }
        await schedule(
            identifier: "\(duePrefix)\(loan.id)-due",
            title: dueDayTitle,
            body: body,
            at: cal.date(bySettingHour: hour, minute: 0, second: 0, of: due) ?? due
        )
    }

    private func schedule(identifier: String, title: String, body: String, at triggerDate: Date) async {
        guard triggerDate > Date() else { return }

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.threadIdentifier = "ratiocinator.loan"

        let trigger = UNCalendarNotificationTrigger(
            dateMatching: Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: triggerDate),
            repeats: false
        )
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        do {
            try await center.add(request)
        } catch {
            AppLogger.app.error("Schedule loan reminder failed: \(error.localizedDescription)")
        }
    }
}
