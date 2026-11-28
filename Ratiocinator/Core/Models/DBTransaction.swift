import Foundation
@preconcurrency import GRDB

// MARK: - Transaction Type

enum TransactionType: String, Codable, CaseIterable, Sendable {
    case expense             = "expense"
    case income              = "income"
    case internalTransfer    = "internalTransfer"
    case investmentDeposit   = "investmentDeposit"
    case investmentWithdraw  = "investmentWithdraw"
    case creditCardCharge    = "creditCardCharge"
    case creditCardPayment   = "creditCardPayment"
    case refund              = "refund"
    case fee                 = "fee"
    case withdrawal          = "withdrawal"
    case balanceAdjustment   = "balanceAdjustment"
    case unknown             = "unknown"

    var displayName: String {
        switch self {
        case .expense:           return "消費"
        case .income:            return "收入"
        case .internalTransfer:  return "轉帳"
        case .investmentDeposit: return "投資入金"
        case .investmentWithdraw:return "投資出金"
        case .creditCardCharge:  return "刷卡消費"
        case .creditCardPayment: return "信用卡繳款"
        case .refund:            return "退款"
        case .fee:               return "手續費"
        case .withdrawal:        return "提款"
        case .balanceAdjustment: return "帳務校正"
        case .unknown:           return "未知"
        }
    }

    /// Whether this transaction reduces net worth
    var affectsNetWorth: Bool {
        switch self {
        case .expense, .creditCardCharge, .fee:  return true
        case .income, .refund:                   return false  // increases netWorth
        case .internalTransfer, .creditCardPayment, .investmentDeposit,
             .investmentWithdraw, .withdrawal:   return false  // neutral
        case .balanceAdjustment:                 return false  // signed by direction; handled in balance math
        case .unknown:                           return false
        }
    }

    /// Direction this transaction moves money within accounts
    var isNeutralToNetWorth: Bool {
        switch self {
        case .internalTransfer, .creditCardPayment,
             .investmentDeposit, .investmentWithdraw, .withdrawal:
            return true
        default:
            return false
        }
    }
}

// MARK: - Direction

enum TransactionDirection: String, Codable, Sendable {
    case debit  = "debit"   // 支出/出帳
    case credit = "credit"  // 收入/入帳
}

// MARK: - Settlement Status

enum SettlementStatus: String, Codable, Sendable {
    case none     = "none"
    case pending  = "pending"   // 刷卡中
    case posted   = "posted"    // 已結帳
    case settled  = "settled"   // 已付款
}

// MARK: - Parsing Tier

enum ParsingTier: String, Codable, Sendable {
    case template   = "template"
    case ruleEngine = "ruleEngine"
    case keyword    = "keyword"
    case manual     = "manual"
    case screenshot = "screenshot"  // 加入管道：刷卡通知截圖 OCR 帶入
}

// MARK: - DBTransaction Model

struct DBTransaction: Codable, FetchableRecord, PersistableRecord, Identifiable, Sendable {
    static let databaseTableName = "transactions"

    var id: String
    var accountId: String?
    var cardId: String?
    var categoryId: String?
    var type: TransactionType
    var amount: Double
    var currency: String
    var direction: TransactionDirection
    var merchantName: String?
    var description: String?
    var transactionDate: Date
    var settlementStatus: SettlementStatus
    var isConfirmed: Bool
    var isManuallyEdited: Bool
    var confidenceScore: Double?
    var parsingTier: ParsingTier?
    var contentHash: String
    var pairedTransferId: String?
    var tagsJson: String?       // JSON encoded [String]
    var items: String?          // free-text list of purchased items (商品)
    var bankCode: String?
    var cardLast4: String?
    // Foreign-currency entries: `amount` is always the TWD-converted value
    // (keeps every aggregation in one currency); the original entry is kept
    // here for display (e.g. ¥1,200 → NT$260).
    var originalAmount: Double?
    var originalCurrency: String?
    var createdAt: Date
    var updatedAt: Date

    // MARK: - Computed

    var tags: [String] {
        get {
            guard let json = tagsJson,
                  let data = json.data(using: .utf8),
                  let array = try? JSONDecoder().decode([String].self, from: data)
            else { return [] }
            return array
        }
        set {
            if newValue.isEmpty {
                tagsJson = nil
            } else if let data = try? JSONEncoder().encode(newValue) {
                tagsJson = String(data: data, encoding: .utf8)
            }
        }
    }

    var displayAmount: String {
        displayAmount(locale: AppLanguage.currentLocale)
    }

    func displayAmount(locale: Locale) -> String {
        let prefix = direction == .debit ? "-" : "+"
        return "\(prefix)\(amount.twdString(locale: locale))"
    }

    /// "¥1,200"-style original-currency label for foreign entries; nil for TWD.
    var originalAmountLabel: String? {
        guard let originalAmount, let originalCurrency, originalCurrency != "TWD" else { return nil }
        return originalAmount.money(originalCurrency, locale: AppLanguage.currentLocale)
    }

    init(
        id: String = UUID().uuidString,
        accountId: String? = nil,
        cardId: String? = nil,
        categoryId: String? = nil,
        type: TransactionType,
        amount: Double,
        currency: String = "TWD",
        direction: TransactionDirection,
        merchantName: String? = nil,
        description: String? = nil,
        items: String? = nil,
        transactionDate: Date,
        isConfirmed: Bool = false,
        confidenceScore: Double? = nil,
        parsingTier: ParsingTier? = nil,
        contentHash: String,
        bankCode: String? = nil,
        cardLast4: String? = nil
    ) {
        self.id = id
        self.accountId = accountId
        self.cardId = cardId
        self.categoryId = categoryId
        self.type = type
        self.amount = amount
        self.currency = currency
        self.direction = direction
        self.merchantName = merchantName
        self.description = description
        self.items = items
        self.transactionDate = transactionDate
        self.settlementStatus = .none
        self.isConfirmed = isConfirmed
        self.isManuallyEdited = false
        self.confidenceScore = confidenceScore
        self.parsingTier = parsingTier
        self.contentHash = contentHash
        self.bankCode = bankCode
        self.cardLast4 = cardLast4
        self.originalAmount = nil
        self.originalCurrency = nil
        let now = Date()
        self.createdAt = now
        self.updatedAt = now
    }
}

// MARK: - Associations

extension DBTransaction {
    static let account = belongsTo(Account.self)
    static let card = belongsTo(Card.self)
    static let category = belongsTo(Category.self)
}
