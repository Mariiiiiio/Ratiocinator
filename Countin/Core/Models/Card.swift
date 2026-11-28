import Foundation
@preconcurrency import GRDB

enum CardType: String, Codable, CaseIterable, Sendable {
    case visa = "visa"
    case mastercard = "mastercard"
    case jcb = "jcb"
    case unionpay = "unionpay"
    case other = "other"

    var displayName: String { rawValue.uppercased() }
}

struct Card: Codable, FetchableRecord, PersistableRecord, Identifiable, Sendable {
    static let databaseTableName = "cards"

    var id: String
    var accountId: String
    var cardName: String
    var bankCode: String
    var cardLast4: String?
    var cardType: CardType
    var creditLimit: Double?
    var billingDay: Int?          // 結帳日 (1–31)
    var paymentDueDay: Int?       // 繳款截止日 (1–31)
    var outstandingBalance: Double  // 已結帳應付款
    var pendingBalance: Double      // 刷卡中/未結帳
    var isActive: Bool
    var createdAt: Date
    var updatedAt: Date

    init(
        id: String = UUID().uuidString,
        accountId: String,
        cardName: String,
        bankCode: String,
        cardLast4: String? = nil,
        cardType: CardType = .visa,
        creditLimit: Double? = nil,
        billingDay: Int? = nil,
        paymentDueDay: Int? = nil
    ) {
        self.id = id
        self.accountId = accountId
        self.cardName = cardName
        self.bankCode = bankCode
        self.cardLast4 = cardLast4
        self.cardType = cardType
        self.creditLimit = creditLimit
        self.billingDay = billingDay
        self.paymentDueDay = paymentDueDay
        self.outstandingBalance = 0
        self.pendingBalance = 0
        self.isActive = true
        let now = Date()
        self.createdAt = now
        self.updatedAt = now
    }

    /// Total current liability (pending + outstanding)
    var totalOwed: Double { pendingBalance + outstandingBalance }
}

extension Card {
    static let account = belongsTo(Account.self)
    static let transactions = hasMany(DBTransaction.self)
}
