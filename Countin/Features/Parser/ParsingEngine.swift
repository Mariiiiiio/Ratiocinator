import Foundation

/// Three-tier parsing pipeline orchestrator.
/// Tier 1 (Template) → Tier 2 (RuleEngine) → Tier 3 (Keyword)
final class ParsingEngine: @unchecked Sendable {

    static let shared = ParsingEngine()

    private let templateParser = TemplateParser()
    private let ruleEngineParser = RuleEngineParser()
    private let keywordParser = KeywordParser()
    private let templateRepo = ParserTemplateRepository()

    private var templatesLoaded = false

    private init() {}

    // MARK: - Load Templates

    func loadTemplatesIfNeeded() async {
        guard !templatesLoaded else { return }
        do {
            let templates = try await templateRepo.findActive()
            templateParser.loadTemplates(templates)
            templatesLoaded = true
            AppLogger.parser.info("Loaded \(templates.count) parser templates")
        } catch {
            AppLogger.parser.error("Failed to load parser templates: \(error)")
        }
    }

    // MARK: - Parse

    func parse(
        body: String,
        subject: String,
        fromAddress: String,
        bankCode: String?,
        receivedAt: Date
    ) -> ParserResult? {
        // Tier 1: Template matching
        if let result = templateParser.parse(
            body: body,
            subject: subject,
            fromAddress: fromAddress,
            bankCode: bankCode,
            receivedAt: receivedAt
        ) {
            AppLogger.parser.debug("Tier 1 match: \(result.templateId ?? "?") confidence=\(result.confidenceScore)")
            return result
        }

        // Tier 2: Rule engine
        if let result = ruleEngineParser.parse(
            body: body,
            subject: subject,
            fromAddress: fromAddress,
            bankCode: bankCode,
            receivedAt: receivedAt
        ) {
            AppLogger.parser.debug("Tier 2 match: confidence=\(result.confidenceScore)")
            return result
        }

        // Tier 3: Keyword extraction
        if let result = keywordParser.parse(
            body: body,
            subject: subject,
            fromAddress: fromAddress,
            bankCode: bankCode,
            receivedAt: receivedAt
        ) {
            AppLogger.parser.debug("Tier 3 match: confidence=\(result.confidenceScore)")
            return result
        }

        AppLogger.parser.warning("No parsing tier matched for message from: \(fromAddress)")
        return nil
    }
}
