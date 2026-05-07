import AppIntents
import Foundation

/// "再來一次" — duplicates the most recent transaction with a new id and
/// timestamp = now. Useful as an NFC-tag target ("tap your wallet to log
/// today's coffee") or a Siri voice shortcut.
struct RepeatLastTransactionIntent: AppIntent {
    static let title: LocalizedStringResource = "再來一次"

    static let description = IntentDescription(
        "複製上一筆交易並以目前時間記錄。",
        categoryName: "記帳"
    )

    static let openAppWhenRun: Bool = false

    static var parameterSummary: some ParameterSummary {
        Summary("再記一次上一筆交易")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        try DatabaseManager.shared.setup()

        let repo = TransactionRepository()
        let recents = try await repo.findConfirmed(limit: 1, offset: 0)
        guard let last = recents.first else {
            return .result(dialog: IntentDialog("找不到上一筆交易，請先在 Countin 記一筆。"))
        }

        var copy = last
        copy.id = UUID().uuidString
        copy.contentHash = UUID().uuidString
        copy.transactionDate = Date()
        copy.createdAt = Date()
        copy.updatedAt = Date()
        copy.isManuallyEdited = false

        _ = try await repo.create(copy)

        let merchantText = last.merchantName.map { "於 \($0) " } ?? ""
        let amountText = Int(last.amount).formatted()
        return .result(dialog: IntentDialog(
            LocalizedStringResource(stringLiteral: "已記錄 \(merchantText)NT$\(amountText)")
        ))
    }
}
