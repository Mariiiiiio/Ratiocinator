import Foundation

/// Maps parsed transactions to category IDs.
/// Uses a priority chain: template type → subject keywords → merchant keywords → default
final class ClassificationService: @unchecked Sendable {

    static let shared = ClassificationService()

    private init() {}

    // MARK: - Category ID Map (seeded in DatabaseMigrations)

    private static let typeToCategory: [TransactionType: String] = [
        .expense:           "cat_expense",
        .income:            "cat_income",
        .internalTransfer:  "cat_transfer",
        .investmentDeposit: "cat_investment",
        .investmentWithdraw:"cat_investment",
        .creditCardCharge:  "cat_expense",
        .creditCardPayment: "cat_credit_payment",
        .refund:            "cat_refund",
        .fee:               "cat_fee",
        .withdrawal:        "cat_transfer",
        .unknown:           "cat_other"
    ]

    // MARK: - Merchant Keyword → Sub-Category

    private static let merchantCategories: [(pattern: String, categoryId: String)] = [
        ("全聯|家樂福|大潤發|Costco|愛買",        "cat_shopping"),
        ("7-11|711|全家|萊爾富|OK便利",           "cat_shopping"),
        ("麥當勞|肯德基|漢堡王|摩斯|Burger|KFC",  "cat_food"),
        ("捷運|MRT|台鐵|高鐵|Uber|計程",          "cat_transport"),
        ("Netflix|Disney|Spotify|YouTube",        "cat_subscription"),
        ("Apple.com|Google|Microsoft",            "cat_subscription"),
        ("診所|醫院|藥局|健保",                   "cat_medical"),
        ("水費|電費|瓦斯|台電|台水",              "cat_utility"),
        ("薪資|薪水|工資",                        "cat_salary"),
    ]

    // MARK: - Classify

    func classify(result: ParserResult) -> String? {
        classify(merchantName: result.merchantName, type: result.transactionType)
    }

    func classify(merchantName: String?, type: TransactionType) -> String? {
        let baseCategory = Self.typeToCategory[type] ?? "cat_other"

        if let merchant = merchantName, !merchant.isEmpty {
            for rule in Self.merchantCategories {
                if let regex = try? NSRegularExpression(pattern: rule.pattern, options: .caseInsensitive) {
                    let range = NSRange(merchant.startIndex..., in: merchant)
                    if regex.firstMatch(in: merchant, range: range) != nil {
                        return rule.categoryId
                    }
                }
            }
        }

        return baseCategory
    }
}
