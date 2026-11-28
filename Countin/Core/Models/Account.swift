import Foundation
@preconcurrency import GRDB

// MARK: - Account Type

enum AccountType: String, Codable, CaseIterable, Sendable {
    case checking = "checking"           // 活期帳戶
    case savings = "savings"             // 定存/儲蓄帳戶
    case investment = "investment"       // 投資帳戶（券商）
    case cash = "cash"                   // 現金
    case eWallet = "eWallet"             // 電子錢包（街口/LinePay）

    var displayName: String {
        switch self {
        case .checking:   return "活期帳戶"
        case .savings:    return "儲蓄帳戶"
        case .investment: return "投資帳戶"
        case .cash:       return "現金"
        case .eWallet:    return "電子錢包"
        }
    }

    /// Whether balance is counted towards net worth
    var countsTowardNetWorth: Bool { true }

    /// Whether this is a liquid cash-equivalent account
    var isLiquid: Bool {
        switch self {
        case .checking, .cash, .eWallet: return true
        case .savings, .investment:      return false
        }
    }
}

// MARK: - Account Model

struct Account: Codable, FetchableRecord, PersistableRecord, Identifiable, Sendable {
    static let databaseTableName = "accounts"

    /// Single-user device: every account belongs to one local owner.
    /// // ponytail: 'local' constant; real identity only when multi-user/cloud matters
    static let localUserId = "local"

    var id: String
    var userId: String
    var bankCode: String
    var bankName: String
    var accountNumberEncrypted: Data?
    var accountNumberNonce: Data?
    var accountNumberMasked: String?       // e.g. "****5678"
    var accountType: AccountType
    var currency: String
    var currentBalance: Double
    var isActive: Bool
    var sortOrder: Int
    var notes: String?
    var createdAt: Date
    var updatedAt: Date

    init(
        id: String = UUID().uuidString,
        userId: String = Account.localUserId,
        bankCode: String = "",
        bankName: String,
        accountNumberMasked: String? = nil,
        accountType: AccountType,
        currency: String = "TWD",
        currentBalance: Double = 0
    ) {
        self.id = id
        self.userId = userId
        self.bankCode = bankCode
        self.bankName = bankName
        self.accountNumberMasked = accountNumberMasked
        self.accountType = accountType
        self.currency = currency
        self.currentBalance = currentBalance
        self.isActive = true
        self.sortOrder = 0
        let now = Date()
        self.createdAt = now
        self.updatedAt = now
    }
}

// MARK: - Associations

extension Account {
    static let cards = hasMany(Card.self)
    static let transactions = hasMany(DBTransaction.self)
    var cards: QueryInterfaceRequest<Card> { request(for: Account.cards) }
}
