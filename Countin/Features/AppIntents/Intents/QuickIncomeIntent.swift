import AppIntents
import Foundation

/// Convenience-mode shortcut for income: amount + source/description, date = now.
struct QuickIncomeIntent: AppIntent {
    static let title: LocalizedStringResource = "快速記收入"

    static let description = IntentDescription(
        "快速記錄一筆收入，時間會自動設定為現在。",
        categoryName: "記帳"
    )

    static let openAppWhenRun: Bool = false

    @Parameter(title: "金額", controlStyle: .field)
    var amount: Double

    @Parameter(
        title: "收入來源說明",
        description: "例如：薪資、接案收入、配息",
        requestValueDialog: "這筆收入來源是什麼？"
    )
    var sourceDescription: String?

    static var parameterSummary: some ParameterSummary {
        Summary("快速記下 \(\.$amount) 元收入") {
            \.$sourceDescription
        }
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        try DatabaseManager.shared.setup()

        guard amount > 0 else {
            return .result(dialog: IntentDialog("金額需大於 0。"))
        }

        let trimmed = sourceDescription?.trimmingCharacters(in: .whitespacesAndNewlines)
        let source = (trimmed?.isEmpty == false) ? (trimmed ?? "收入") : "收入"
        let categoryId = ClassificationService.shared.classify(merchantName: source, type: .income)

        let tx = DBTransaction(
            categoryId: categoryId,
            type: .income,
            amount: amount,
            currency: "TWD",
            direction: .credit,
            merchantName: source,
            transactionDate: Date(),
            isConfirmed: true,
            confidenceScore: 1.0,
            parsingTier: .manual,
            contentHash: UUID().uuidString
        )

        let repo = TransactionRepository()
        _ = try await repo.create(tx)

        let amountText = Int(amount).formatted()
        return .result(dialog: IntentDialog(
            LocalizedStringResource(stringLiteral: "已記錄收入：\(source) NT$\(amountText)")
        ))
    }
}
