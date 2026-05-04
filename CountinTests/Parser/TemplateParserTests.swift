import XCTest
@testable import Countin

final class TemplateParserTests: XCTestCase {

    private var parser: TemplateParser!

    override func setUp() {
        super.setUp()
        parser = TemplateParser()
    }

    // MARK: - Amount Parsing

    func test_parseAmount_NTD_withCommas() {
        XCTAssertEqual(parser.parseAmount("NT$1,299"), 1299)
    }

    func test_parseAmount_NTD_noSymbol() {
        XCTAssertEqual(parser.parseAmount("1,500"), 1500)
    }

    func test_parseAmount_withDecimal() {
        XCTAssertEqual(parser.parseAmount("NT$99.90"), 99.90)
    }

    func test_parseAmount_invalidString() {
        XCTAssertNil(parser.parseAmount("not a number"))
    }

    // MARK: - Esun Template Parsing

    func test_esun_creditCard_fullMatch() {
        let db = try! TestDatabaseHelper.makeInMemory()
        let repo = ParserTemplateRepository(db: db)

        // Load templates from bundle
        guard let url = Bundle(for: type(of: self)).url(
            forResource: "esun_templates", withExtension: "json"
        ) ?? Bundle.main.url(
            forResource: "esun_templates", withExtension: "json",
            subdirectory: "Templates"
        ) else {
            XCTSkip("Template file not available in test bundle")
        }

        let data = try! Data(contentsOf: url)
        let bundle = try! JSONDecoder().decode(BankTemplateBundle.self, from: data)
        let templates = bundle.templates.map { entry in
            ParserTemplate(
                id: entry.id,
                bankCode: bundle.bankCode,
                bankName: bundle.bankName,
                templateName: entry.name,
                senderPattern: bundle.senderPatterns.first ?? "",
                subjectPattern: entry.subjectPattern,
                bodyPatternsJson: (try? String(data: JSONEncoder().encode(entry.bodyPatterns), encoding: .utf8)) ?? "[]",
                fieldMappingsJson: (try? String(data: JSONEncoder().encode(entry.fieldMappings), encoding: .utf8)) ?? "{}",
                transactionType: entry.transactionType,
                priority: entry.priority ?? 0,
                isActive: true,
                version: 1,
                successCount: 0,
                failCount: 0,
                createdAt: Date(),
                updatedAt: Date()
            )
        }
        parser.loadTemplates(templates)

        let body = """
        親愛的玉山銀行貴賓您好，

        您的玉山Visa信用卡(卡號末四碼：1234)於2026/04/07 14:32
        在 APPLE.COM/BILL 消費金額：NT$299
        如有疑問請洽客服中心。
        """

        let result = parser.parse(
            body: body,
            subject: "玉山信用卡消費通知",
            fromAddress: "noreply@email.esunbank.com.tw",
            bankCode: "esun",
            receivedAt: Date()
        )

        XCTAssertNotNil(result)
        XCTAssertEqual(result?.amount, 299)
        XCTAssertEqual(result?.cardLast4, "1234")
        XCTAssertEqual(result?.transactionType, .creditCardCharge)
        XCTAssertGreaterThanOrEqual(result?.confidenceScore ?? 0, 0.7)
        XCTAssertEqual(result?.parsingTier, .template)
    }
}
