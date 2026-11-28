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
    
    @Parameter(
        title: "類別",
        description: "從消費或收入類別中選一個"
    )
    var category: TransactionCategoryEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("快速記帳：\(\.$text)") {
            \.$category
        }
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        try DatabaseManager.shared.setup()

        let parsed = try QuickTransactionParser.parse(text)
        let categoryRepo = CategoryRepository()
        let allCategories = try await categoryRepo.findOrdered()
        guard !allCategories.isEmpty else {
            throw QuickLogIntentError.noCategoriesAvailable
        }

        let entities = allCategories.map(TransactionCategoryEntity.init(from:))
        let chosenEntity: TransactionCategoryEntity
        if let category {
            chosenEntity = category
        } else {
            chosenEntity = try await $category.requestDisambiguation(
                among: entities,
                dialog: "請選擇類別（消費或收入）"
            )
        }

        guard let chosenCategory = allCategories.first(where: { $0.id == chosenEntity.id }) else {
            throw QuickLogIntentError.categoryNotFound
        }

        let isIncome = chosenCategory.transactionType == TransactionType.income.rawValue
        let txType: TransactionType = isIncome ? .income : .expense
        let direction: TransactionDirection = isIncome ? .credit : .debit

        let tx = DBTransaction(
            categoryId: chosenCategory.id,
            type: txType,
            amount: parsed.amount,
            currency: "TWD",
            direction: direction,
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
        let typeText = isIncome ? "收入" : "支出"
        let dialog = "已記錄\(typeText)（\(chosenCategory.name)）：\(nameText)NT$\(amountText)"

        return .result(dialog: IntentDialog(LocalizedStringResource(stringLiteral: dialog)))
    }
}

enum QuickLogIntentError: LocalizedError {
    case noCategoriesAvailable
    case categoryNotFound

    var errorDescription: String? {
        switch self {
        case .noCategoriesAvailable:
            return "沒有可選擇的類別，請先到「設定 → 類別」新增"
        case .categoryNotFound:
            return "找不到所選的類別"
        }
    }
}
