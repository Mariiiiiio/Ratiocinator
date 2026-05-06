import Foundation

/// Handles first-launch seeding and recurring startup tasks.
final class AppStartupService: @unchecked Sendable {
    static let shared = AppStartupService()

    private init() {}

    func bootstrap() async throws {
        try DatabaseManager.shared.setup()
        // Refresh subscription billing reminders on every cold start so the
        // local notification queue stays current even when the app hasn't been
        // opened for weeks.
        Task { await SubscriptionNotificationService.shared.reschedule() }
        AppLogger.app.info("App bootstrap complete")
    }
}
