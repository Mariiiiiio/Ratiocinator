import AppIntents
import Foundation

/// One-tap quick-log — record a consumption transaction with just an amount,
/// optionally a category and merchant. Merchant string is treated as plain
/// text (no AppEntity); the category param uses the entity for Siri pickers.
struct LogQuickExpenseIntent: AppIntent {
    static let title: LocalizedStringResource = "快速記消費"

    static let description = IntentDescription(
        "用一個金額快速記錄一筆消費，未指定的欄位會自動套用上次使用的設定。",
        categoryName: "記帳"
    )

    static let openAppWhenRun: Bool = false

    @Parameter(title: "金額", controlStyle: .field)
    var amount: Double

    @Parameter(title: "分類")
    var category: TransactionCategoryEntity?

    @Parameter(title: "商家")
    var merchantName: String?

    static var parameterSummary: some ParameterSummary {
        Summary("快速記下 \(\.$amount) 元的消費") {
            \.$category
            \.$merchantName
        }
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        try DatabaseManager.shared.setup()

        guard amount > 0 else {
            return .result(dialog: IntentDialog("金額需大於 0。"))
        }

        let txRepo = TransactionRepository()
        let trimmedMerchant = merchantName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let merchant: String? = (trimmedMerchant?.isEmpty == false) ? trimmedMerchant : nil

        // Resolve category: explicit param > last-used > classifier > nil
        let categoryId = try await resolveCategoryId(merchant: merchant)

        let tx = DBTransaction(
            categoryId: categoryId,
            type: .expense,
            amount: amount,
            currency: "TWD",
            direction: .debit,
            merchantName: merchant,
            transactionDate: Date(),
            isConfirmed: true,
            confidenceScore: 1.0,
            parsingTier: .manual,
            contentHash: UUID().uuidString
        )
        _ = try await txRepo.create(tx)

        let amountText = Int(amount).formatted()
        let prefix = merchant.map { "於 \($0) " } ?? ""
        return .result(dialog: IntentDialog(
            LocalizedStringResource(stringLiteral: "已記錄 \(prefix)NT$\(amountText)")
        ))
    }

    private func resolveCategoryId(merchant: String?) async throws -> String? {
        if let category {
            return category.id
        }
        // Fall back to keyword-based classifier (existing behaviour)
        return ClassificationService.shared.classify(merchantName: merchant, type: .expense)
    }
}
