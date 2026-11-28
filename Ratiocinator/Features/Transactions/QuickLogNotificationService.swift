import Foundation
import UserNotifications

/// 每日記帳提醒 + 通知直接回覆記帳。
///
/// The daily reminder carries a `UNTextInputNotificationAction`: the user
/// types「全家 咖啡 65」on the notification and the reply is parsed by
/// `QuickTransactionParser` and saved without opening the app. Parse/save
/// failures are reported back as a follow-up local notification (there is
/// no other UI in the reply context).
final class QuickLogNotificationService: @unchecked Sendable {

    static let shared = QuickLogNotificationService()

    static let enabledKey = "ratiocinator.quickLogReminder"
    static let categoryIdentifier = "ratiocinator.quickLog"
    static let replyActionIdentifier = "ratiocinator.quickLog.reply"
    private let requestIdentifier = "quicklog-daily"

    private let center = UNUserNotificationCenter.current()

    private init() {}

    var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: Self.enabledKey)
    }

    /// Register the reply category. Call once at launch (idempotent).
    func registerCategory() {
        let reply = UNTextInputNotificationAction(
            identifier: Self.replyActionIdentifier,
            title: "記一筆",
            options: [],
            textInputButtonTitle: "記帳",
            textInputPlaceholder: "全家 咖啡 65"
        )
        let category = UNNotificationCategory(
            identifier: Self.categoryIdentifier,
            actions: [reply],
            intentIdentifiers: []
        )
        center.setNotificationCategories([category])
    }

    /// Re-schedule (or cancel) the daily reminder to match the toggle +
    /// `ReminderSettings.hour`. Permission is requested lazily.
    func reschedule() async {
        center.removePendingNotificationRequests(withIdentifiers: [requestIdentifier])
        guard isEnabled, await ensurePermission() else { return }

        let content = UNMutableNotificationContent()
        content.title = "今天記帳了嗎？"
        content.body = "直接回覆這則通知就能記一筆，例如「全家 咖啡 65」。"
        content.sound = .default
        content.categoryIdentifier = Self.categoryIdentifier
        content.threadIdentifier = Self.categoryIdentifier

        var comps = DateComponents()
        comps.hour = ReminderSettings.hour
        comps.minute = 0
        let request = UNNotificationRequest(
            identifier: requestIdentifier,
            content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
        )
        do {
            try await center.add(request)
        } catch {
            AppLogger.app.error("Schedule quick-log reminder failed: \(error.localizedDescription)")
        }
    }

    /// Parse a notification reply and persist the transaction.
    /// Runs while the app may be backgrounded — sets up the DB itself.
    func handleReply(_ text: String) async {
        do {
            try DatabaseManager.shared.setup()
            let parsed = try QuickTransactionParser.parse(text)
            let tx = DBTransaction(
                categoryId: parsed.categoryId,
                type: parsed.type,
                amount: parsed.amount,
                currency: "TWD",
                direction: parsed.direction,
                merchantName: parsed.sourceName,
                description: parsed.note,
                items: parsed.items,
                transactionDate: Date(),
                isConfirmed: true,
                confidenceScore: 1.0,
                parsingTier: .manual,
                contentHash: UUID().uuidString
            )
            _ = try await TransactionRepository().create(tx)
            await notifySuccess(parsed)
        } catch {
            await notifyFailure(reason: error.localizedDescription, originalText: text)
        }
    }

    /// Quiet confirmation so the user can trust the money was recorded.
    private func notifySuccess(_ parsed: QuickTransactionParseResult) async {
        let content = UNMutableNotificationContent()
        let nameText = parsed.sourceName.map { "\($0) " } ?? ""
        content.title = "已記錄"
        content.body = "\(nameText)\(parsed.type == .income ? "收入" : "消費") NT$\(Int(parsed.amount).formatted())"
        content.threadIdentifier = Self.categoryIdentifier
        let request = UNNotificationRequest(
            identifier: "quicklog-success-\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        try? await center.add(request)
    }

    /// Reply couldn't be parsed/saved — tell the user via a local notification.
    private func notifyFailure(reason: String, originalText: String) async {
        let content = UNMutableNotificationContent()
        content.title = "記帳失敗"
        content.body = "「\(originalText)」：\(reason)"
        content.sound = .default
        content.threadIdentifier = Self.categoryIdentifier
        let request = UNNotificationRequest(
            identifier: "quicklog-failure-\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        try? await center.add(request)
    }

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
}
