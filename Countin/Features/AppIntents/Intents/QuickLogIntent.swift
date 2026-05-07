import AppIntents
import Foundation

/// Convenience-mode shortcut: one sentence in, one transaction out.
///
/// Examples:
/// - "全家 咖啡 45" → expense, merchant=全家, items=咖啡, amount=45
/// - "薪資 50000" → income, source=薪資, amount=50000
struct QuickLogIntent: AppIntent {
    static let title: LocalizedStringResource = "快速記帳"

    static let description = IntentDescription(
        "用一句話快速記帳，例如「全家 咖啡 45」或「薪資 50000」。時間會自動設定為現在。",
        categoryName: "記帳"
    )

    static let openAppWhenRun: Bool = false

    @Parameter(
        title: "記帳內容",
        description: "例如：全家 咖啡 45、薪資 50000",
        requestValueDialog: "請輸入這筆紀錄，例如：全家 咖啡 45"
    )
    var text: String

    static var parameterSummary: some ParameterSummary {
        Summary("快速記帳：\(\.$text)")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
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

        let repo = TransactionRepository()
        _ = try await repo.create(tx)

        let amountText = Int(parsed.amount).formatted()
        let nameText = parsed.sourceName.map { "\($0) " } ?? ""
        let typeText = parsed.type == .income ? "收入" : "支出"
        let dialog = "已記錄\(typeText)：\(nameText)NT$\(amountText)"

        return .result(dialog: IntentDialog(LocalizedStringResource(stringLiteral: dialog)))
    }
}
