import Foundation

/// Handles first-launch seeding and recurring startup tasks.
final class AppStartupService: @unchecked Sendable {
    static let shared = AppStartupService()

    private let templateRepo = ParserTemplateRepository()
    private let parsingEngine = ParsingEngine.shared
    private let backgroundSyncManager = BackgroundSyncManager.shared
    private let tokenManager = TokenManager.shared

    private init() {}

    // MARK: - Bootstrap

    func bootstrap() async throws {
        // 1. Setup database (creates tables, runs migrations)
        try DatabaseManager.shared.setup()

        // 2. Seed parser templates from bundled JSON files
        try await seedParserTemplates()

        // 3. Load templates into parsing engine
        await parsingEngine.loadTemplatesIfNeeded()

        // 4. Schedule background tasks
        backgroundSyncManager.scheduleAppRefresh()
        backgroundSyncManager.scheduleProcessingTask()

        AppLogger.sync.info("App bootstrap complete")
    }

    // MARK: - Parser Template Seeding

    private func seedParserTemplates() async throws {
        let templateFiles = ["esun_templates", "taishin_templates", "fubon_templates",
                             "cathay_templates", "ctbc_templates"]
        for filename in templateFiles {
            guard let url = Bundle.main.url(forResource: filename, withExtension: "json",
                                             subdirectory: "Templates"),
                  let data = try? Data(contentsOf: url),
                  let bundle = try? JSONDecoder().decode(BankTemplateBundle.self, from: data)
            else {
                AppLogger.parser.warning("Template file not found: \(filename)")
                continue
            }
            try await templateRepo.upsertFromBundle(bundle)
            AppLogger.parser.info("Seeded templates for \(bundle.bankName)")
        }
    }
}
