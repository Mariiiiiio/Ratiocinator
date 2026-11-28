import Foundation
import UserNotifications

/// Schedules local notifications for upcoming subscription renewals and
/// trial-ending warnings.
///
/// Strategy: on every app foreground / subscription mutation, the service
/// re-syncs all pending notification requests:
///   1. Cancel any existing `subscription-*` requests.
///   2. For each active subscription with a future nextBillingDate, schedule
///      a notification 1 day before at 09:00 local.
///   3. For each active subscription in trial (trialEndsAt > now), schedule
///      a notification 3 days before trial ends.
///
/// Identifier prefixes (`subscription-bill-` / `subscription-trial-`) make
/// the cancel-and-rebuild approach safe — we never touch other notification
/// categories.
final class SubscriptionNotificationService: @unchecked Sendable {

    static let shared = SubscriptionNotificationService()

    private let center = UNUserNotificationCenter.current()
    private let svc = SubscriptionService.shared
    private let billingPrefix = "subscription-bill-"
    private let trialPrefix = "subscription-trial-"

    private init() {}

    /// Cancel and re-schedule all subscription-related notifications.
    /// Permission is requested lazily — if denied, the service silently no-ops.
    func reschedule() async {
        let granted = await ensurePermission()
        guard granted else { return }

        await cancelExisting()

        let actives = (try? await svc.activeSubscriptions()) ?? []
        for active in actives where active.subscription.status == .active {
            await scheduleBillingReminder(active)
            await scheduleTrialReminder(active)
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
            .filter { $0.hasPrefix(billingPrefix) || $0.hasPrefix(trialPrefix) }
        if !toCancel.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: toCancel)
        }
    }

    private func scheduleBillingReminder(_ active: SubscriptionService.ActiveSubscription) async {
        guard let next = active.nextBillingDate else { return }
        let cal = Calendar.current
        guard let reminderDate = cal.date(byAdding: .day, value: -1, to: next) else { return }
        let triggerDate = cal.date(bySettingHour: ReminderSettings.hour, minute: 0, second: 0, of: reminderDate) ?? reminderDate
        guard triggerDate > Date() else { return }

        let sub = active.subscription
        let content = UNMutableNotificationContent()
        content.title = "\(sub.name) 明天扣款"
        content.body = "金額 \(sub.amount.twdString)（\(sub.cycle.displayName)）"
        content.sound = .default
        content.threadIdentifier = "ratiocinator.subscription"

        let trigger = UNCalendarNotificationTrigger(
            dateMatching: cal.dateComponents([.year, .month, .day, .hour, .minute], from: triggerDate),
            repeats: false
        )
        let request = UNNotificationRequest(
            identifier: "\(billingPrefix)\(sub.id)",
            content: content,
            trigger: trigger
        )
        do {
            try await center.add(request)
        } catch {
            AppLogger.app.error("Schedule billing reminder failed: \(error.localizedDescription)")
        }
    }

    private func scheduleTrialReminder(_ active: SubscriptionService.ActiveSubscription) async {
        let sub = active.subscription
        guard sub.isInTrial, let trialEnd = sub.trialEndsAt else { return }
        let cal = Calendar.current
        guard let reminderDate = cal.date(byAdding: .day, value: -3, to: trialEnd) else { return }
        let triggerDate = cal.date(bySettingHour: ReminderSettings.hour, minute: 0, second: 0, of: reminderDate) ?? reminderDate
        guard triggerDate > Date() else { return }

        let content = UNMutableNotificationContent()
        content.title = "\(sub.name) 試用即將結束"
        content.body = "試用 3 天後結束，確定要繼續訂閱嗎？"
        content.sound = .default
        content.threadIdentifier = "ratiocinator.subscription"

        let trigger = UNCalendarNotificationTrigger(
            dateMatching: cal.dateComponents([.year, .month, .day, .hour, .minute], from: triggerDate),
            repeats: false
        )
        let request = UNNotificationRequest(
            identifier: "\(trialPrefix)\(sub.id)",
            content: content,
            trigger: trigger
        )
        do {
            try await center.add(request)
        } catch {
            AppLogger.app.error("Schedule trial reminder failed: \(error.localizedDescription)")
        }
    }
}
