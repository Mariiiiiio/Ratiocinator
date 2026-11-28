import Foundation

/// Handles first-launch seeding and recurring startup tasks.
final class AppStartupService: @unchecked Sendable {
    static let shared = AppStartupService()

    private init() {}

    func bootstrap() async throws {
        try DatabaseManager.shared.setup()
        // Catch up subscription billings that elapsed while the app was
        // closed, and fixed incomes whose payday has arrived.
        await SubscriptionService.shared.processBillings()
        await FixedIncomeService.shared.processPostings()
        do {
            _ = try await MonthlyReportService.shared.generateIfMissingForPreviousMonth()
        } catch {
            AppLogger.app.error("Monthly report generation failed: \(error.localizedDescription)")
        }
        Task { await SubscriptionNotificationService.shared.reschedule() }
        Task { await MonthlyReportNotificationService.shared.scheduleNextMonthlyReminder() }
        Task { await LoanNotificationService.shared.reschedule() }
        Task { await NetWorthSnapshotService.shared.takeSnapshotIfNeeded() }
        Task { await BackupService.shared.backupIfNeeded() }
        AppLogger.app.info("App bootstrap complete")
    }
}
