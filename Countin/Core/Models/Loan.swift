import Foundation
@preconcurrency import GRDB

/// A personal loan the user tracks manually: money lent to someone (a
/// receivable, 待收款) or borrowed from someone (a payable, 待付款).
///
/// Loans are their own ledger — they are NOT income/expense transactions, so
/// they never distort spending analysis. The user records repayments, which
/// decrement `outstandingAmount` until the loan is settled.
/// // ponytail: loans self-contained; post neutral cash transactions once 我的錢包/accounts exist
struct Loan: Codable, FetchableRecord, PersistableRecord, Identifiable, Sendable {
    static let databaseTableName = "loans"

    /// Direction of the loan, from the user's perspective.
    enum Kind: String, Codable, Sendable, CaseIterable, Identifiable {
        case lend    // 借出：我把錢借給別人 → 待收款
        case borrow  // 借入：我跟別人借錢   → 待付款
        var id: String { rawValue }
        var displayName: String {
            switch self {
            case .lend:   return "借出"
            case .borrow: return "借入"
            }
        }
    }

    enum Status: String, Codable, Sendable, CaseIterable, Identifiable {
        case outstanding  // 未結清
        case settled      // 已結清
        var id: String { rawValue }
        var displayName: String {
            switch self {
            case .outstanding: return "未結清"
            case .settled:     return "已結清"
            }
        }
    }

    var id: String
    var kind: Kind
    var counterparty: String       // 借貸對象
    var principal: Double          // 原始借貸金額
    var outstandingAmount: Double  // 尚未收回 / 償還的金額
    var currency: String
    var loanDate: Date
    var dueDate: Date?             // 預計還款日期（選填）
    var note: String?
    var status: Status
    var createdAt: Date
    var updatedAt: Date

    init(
        id: String = UUID().uuidString,
        kind: Kind,
        counterparty: String,
        principal: Double,
        outstandingAmount: Double? = nil,
        currency: String = "TWD",
        loanDate: Date = Date(),
        dueDate: Date? = nil,
        note: String? = nil,
        status: Status = .outstanding,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.kind = kind
        self.counterparty = counterparty
        self.principal = principal
        self.outstandingAmount = outstandingAmount ?? principal
        self.currency = currency
        self.loanDate = loanDate
        self.dueDate = dueDate
        self.note = note
        self.status = status
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    /// Past its expected repayment date and still open.
    var isOverdue: Bool {
        guard status == .outstanding, let dueDate else { return false }
        return dueDate < Date()
    }

    /// Days until the expected repayment date (negative = overdue). nil when no
    /// due date or already settled.
    func daysUntilDue(from now: Date = Date()) -> Int? {
        guard status == .outstanding, let dueDate else { return nil }
        let cal = Calendar.current
        return cal.dateComponents([.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: dueDate)).day
    }

    /// Pure repayment application: a copy with `outstandingAmount` reduced by
    /// `amount` (floored at 0) and `status` flipped to `.settled` once fully
    /// repaid. Bumps `updatedAt`. Kept pure so it's unit-testable without a DB.
    func applyingRepayment(_ amount: Double, now: Date = Date()) -> Loan {
        var copy = self
        copy.outstandingAmount = max(0, outstandingAmount - max(0, amount))
        if copy.outstandingAmount <= 0.005 {
            copy.outstandingAmount = 0
            copy.status = .settled
        }
        copy.updatedAt = now
        return copy
    }
}
