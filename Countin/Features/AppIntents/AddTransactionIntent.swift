import AppIntents
import Foundation

// MARK: - Transaction Type (Siri-facing)

enum SiriTransactionType: String, AppEnum {
    case expense
    case income
    case creditCardCharge

    static let typeDisplayRepresentation: TypeDisplayRepresentation =
        TypeDisplayRepresentation(name: "交易類型")

    static let caseDisplayRepresentations: [SiriTransactionType: DisplayRepresentation] = [
        .expense:          DisplayRepresentation(title: "消費"),
        .income:           DisplayRepresentation(title: "收入"),
        .creditCardCharge: DisplayRepresentation(title: "刷卡"),
    ]

    var asTransactionType: TransactionType {
        switch self {
        case .expense:          return .expense
        case .income:           return .income
        case .creditCardCharge: return .creditCardCharge
        }
    }

    var direction: TransactionDirection {
        self == .income ? .credit : .debit
    }

    var displayName: String {
        switch self {
        case .expense:          return "消費"
        case .income:           return "收入"
        case .creditCardCharge: return "刷卡"
        }
    }
}

// MARK: - Add Transaction Intent

struct AddTransactionIntent: AppIntent {
    static let title: LocalizedStringResource = "記一筆消費"

    static let description = IntentDescription(
        "在 Countin 新增一筆交易紀錄，金額與商家可透過語音或捷徑輸入。",
        categoryName: "記帳"
    )

    static let openAppWhenRun: Bool = false

    @Parameter(title: "金額", description: "這筆交易的金額", controlStyle: .field)
    var amount: Double

    @Parameter(title: "類型", default: .expense)
    var kind: SiriTransactionType

    @Parameter(title: "商家", description: "店名或備註", requestValueDialog: "這筆是在哪裡消費？")
    var merchantName: String?

    @Parameter(title: "備註")
    var note: String?

    static var parameterSummary: some ParameterSummary {
        Summary("記錄一筆 \(\.$kind) \(\.$amount) 元") {
            \.$merchantName
            \.$note
        }
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let date = Date()
        let txType = kind.asTransactionType
        let direction = kind.direction

        let contentHash = ParserResult.generateHash(
            bankCode: nil,
            amount: amount,
            date: date,
            cardLast4: nil,
            merchantName: merchantName
        )

        let categoryId = ClassificationService.shared.classify(
            merchantName: merchantName,
            type: txType
        )

        let transaction = DBTransaction(
            eventId: nil,
            accountId: nil,
            cardId: nil,
            categoryId: categoryId,
            type: txType,
            amount: amount,
            currency: "TWD",
            direction: direction,
            merchantName: merchantName,
            description: note,
            transactionDate: date,
            isConfirmed: true,
            confidenceScore: 1.0,
            parsingTier: .manual,
            contentHash: contentHash,
            bankCode: nil,
            cardLast4: nil
        )

        let repo = TransactionRepository()
        _ = try await repo.create(transaction)

        let amountText = Int(amount).formatted()
        let merchantText = merchantName.map { "於 \($0) " } ?? ""
        let message = "已記錄 \(merchantText)\(kind.displayName) NT$\(amountText)"
        let dialog = IntentDialog(LocalizedStringResource(stringLiteral: message))

        return .result(dialog: dialog)
    }
}
