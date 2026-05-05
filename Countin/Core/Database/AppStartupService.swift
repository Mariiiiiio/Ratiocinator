import Foundation

/// Handles first-launch seeding and recurring startup tasks.
final class AppStartupService: @unchecked Sendable {
    static let shared = AppStartupService()

    private init() {}

    func bootstrap() async throws {
        try DatabaseManager.shared.setup()
        AppLogger.app.info("App bootstrap complete")
    }
}
