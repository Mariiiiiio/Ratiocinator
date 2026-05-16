import AppIntents
import Foundation

/// Structured quick-log: ask for shop / item / amount up front, then prompt
/// the user with a category picker (both expense and income categories appear
/// in one menu). The chosen category's `transactionType` determines whether
/// the resulting record is an expense or an income.
///
/// UX flow when run from Shortcuts / Siri:
///   1. 商店?     → "全家"
///   2. 品項?     → "咖啡"
///   3. 金額?     → 45
///   4. (menu)    → 餐飲 / 交通 / 薪資 / 紅利 / ...
///   5. ✓ "已記錄消費 餐飲：全家 咖啡 NT$45"
struct QuickLogPickCategoryIntent: AppIntent {
    static let title: LocalizedStringResource = "快速記帳（選類別）"

    static let description = IntentDescription(
        "輸入商店、品項、金額之後，再從消費或收入類別中挑一個。類別會自動決定這筆是支出或收入。",
        categoryName: "記帳"
    )

    static let openAppWhenRun: Bool = false

    @Parameter(
        title: "商店",
        description: "店名或來源（沒有就輸入「無」）",
        requestValueDialog: "在哪裡？例如：全家、薪資"
    )
    var merchant: String

    @Parameter(
        title: "品項",
        description: "買了什麼或收入項目（沒有就輸入「無」）",
        requestValueDialog: "品項是？例如：咖啡、加班費"
    )
    var item: String

    @Parameter(
        title: "金額",
        description: "NT$ 金額",
        controlStyle: .field,
        requestValueDialog: "金額是多少？"
    )
    var amount: Double

    @Parameter(
        title: "類別",
        description: "從消費或收入類別中選一個"
    )
    var category: TransactionCategoryEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("在 \(\.$merchant) 記 \(\.$amount) 元 \(\.$item)") {
            \.$category
        }
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard amount > 0 else {
            throw QuickLogPickCategoryError.invalidAmount
        }

        try DatabaseManager.shared.setup()

        let categoryRepo = CategoryRepository()
        let allCategories = try await categoryRepo.findOrdered()
        guard !allCategories.isEmpty else {
            throw QuickLogPickCategoryError.noCategoriesAvailable
        }
        let entities = allCategories.map(TransactionCategoryEntity.init(from:))

        let chosenEntity: TransactionCategoryEntity
        if let provided = category {
            chosenEntity = provided
        } else {
            chosenEntity = try await $category.requestDisambiguation(
                among: entities,
                dialog: "請選擇類別（消費或收入）"
            )
        }

        guard let chosenCategory = allCategories.first(where: { $0.id == chosenEntity.id }) else {
            throw QuickLogPickCategoryError.categoryNotFound
        }

        let isIncome = chosenCategory.transactionType == TransactionType.income.rawValue
        let txType: TransactionType = isIncome ? .income : .expense
        let direction: TransactionDirection = isIncome ? .credit : .debit

        let cleanedMerchant = Self.cleaned(merchant)
        let cleanedItem = Self.cleaned(item)

        let tx = DBTransaction(
            categoryId: chosenCategory.id,
            type: txType,
            amount: amount,
            currency: "TWD",
            direction: direction,
            merchantName: cleanedMerchant,
            description: nil,
            items: cleanedItem,
            transactionDate: Date(),
            isConfirmed: true,
            confidenceScore: 1.0,
            parsingTier: .manual,
            contentHash: UUID().uuidString
        )

        let txRepo = TransactionRepository()
        _ = try await txRepo.create(tx)

        let amountText = Int(amount).formatted()
        let typeText = isIncome ? "收入" : "消費"
        let merchantText = cleanedMerchant.map { "\($0) " } ?? ""
        let itemText = cleanedItem.map { "\($0) " } ?? ""
        let dialog = "已記錄\(typeText)（\(chosenCategory.name)）：\(merchantText)\(itemText)NT$\(amountText)"

        return .result(dialog: IntentDialog(LocalizedStringResource(stringLiteral: dialog)))
    }

    /// Trims whitespace and converts "無" / "no" / "none" placeholders to nil so
    /// users can skip the field by saying "無" instead of leaving it visibly blank.
    private static func cleaned(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        let placeholders: Set<String> = ["無", "沒有", "no", "none", "skip", "跳過"]
        if placeholders.contains(trimmed.lowercased()) { return nil }
        return trimmed
    }
}

enum QuickLogPickCategoryError: LocalizedError {
    case invalidAmount
    case noCategoriesAvailable
    case categoryNotFound

    var errorDescription: String? {
        switch self {
        case .invalidAmount:         return "金額必須大於 0"
        case .noCategoriesAvailable: return "沒有可選擇的類別，請先到「設定 → 類別」新增"
        case .categoryNotFound:      return "找不到所選的類別"
        }
    }
}
