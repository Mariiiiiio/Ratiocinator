import AppIntents
import Foundation

/// 「交易」自動化專用：Apple Pay 刷卡觸發後自動記一筆刷卡消費。
///
/// 金額與商家都是**文字**參數 — 捷徑的文字欄位一定可以插入魔法變數
/// （數字欄位在部分 iOS 版本的自動化編輯器裡無法選變數，這正是
/// AddTransactionIntent 拿來接自動化時卡住的原因）。金額字串交給
/// PaymentScreenshotParser 解析，「NT$120」「120元」「120」都能讀。
struct LogCardPaymentIntent: AppIntent {
    static let title: LocalizedStringResource = "記刷卡（自動化）"

    static let description = IntentDescription(
        "給「交易」自動化使用：在金額欄插入「交易金額」變數、商家欄插入「商家」變數，刷卡後自動記帳。",
        categoryName: "記帳"
    )

    static let openAppWhenRun: Bool = false

    @Parameter(title: "金額（請選「交易金額」變數）")
    var amountText: String

    @Parameter(title: "商家（請選「商家」變數）")
    var merchant: String?

    static var parameterSummary: some ParameterSummary {
        Summary("記錄刷卡 \(\.$amountText)") {
            \.$merchant
        }
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        try DatabaseManager.shared.setup()

        let amount = PaymentScreenshotParser.parse(text: amountText).amount
            ?? Double(amountText.trimmingCharacters(in: .whitespaces))
        guard let amount, amount > 0 else {
            return .result(dialog: IntentDialog(LocalizedStringResource(
                stringLiteral: "沒有讀到金額，請確認「金額」欄已插入「交易金額」變數。")))
        }

        let trimmedMerchant = merchant?.trimmingCharacters(in: .whitespacesAndNewlines)
        let merchantName = (trimmedMerchant?.isEmpty ?? true) ? nil : trimmedMerchant
        let categoryId = ClassificationService.shared.classify(
            merchantName: merchantName,
            type: .creditCardCharge
        )

        let tx = DBTransaction(
            categoryId: categoryId,
            type: .creditCardCharge,
            amount: amount,
            currency: "TWD",
            direction: .debit,
            merchantName: merchantName,
            transactionDate: Date(),
            isConfirmed: true,
            confidenceScore: 1.0,
            parsingTier: .manual,
            contentHash: UUID().uuidString
        )
        _ = try await TransactionRepository().create(tx)

        let merchantText = merchantName.map { "於 \($0) " } ?? ""
        let message = "已記錄 \(merchantText)刷卡 NT$\(Int(amount).formatted())"
        return .result(dialog: IntentDialog(LocalizedStringResource(stringLiteral: message)))
    }
}
