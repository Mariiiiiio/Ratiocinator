import Foundation

/// Handles first-launch seeding and recurring startup tasks.
final class AppStartupService: @unchecked Sendable {
    static let shared = AppStartupService()

    private init() {}

    func bootstrap() async throws {
        try DatabaseManager.shared.setup()
        // Catch up subscription billings that elapsed while the app was
        // closed, then refresh local notification reminders for upcoming
        // renewals. Order matters: bill first so `lastBilledAt` is current
        // before notifications are scheduled.
        await SubscriptionService.shared.processBillings()
        Task { await SubscriptionNotificationService.shared.reschedule() }
        AppLogger.app.info("App bootstrap complete")
    }
}
