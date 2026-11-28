import Foundation
@preconcurrency import GRDB

/// 一筆還款紀錄（何時、還了多少）。`loans.outstandingAmount` 仍是餘額的
/// source of truth，歷史列供詳情頁顯示與對帳。
struct LoanRepayment: Codable, FetchableRecord, PersistableRecord, Identifiable, Sendable {
    static let databaseTableName = "loanRepayments"

    var id: String
    var loanId: String
    var amount: Double
    var repaymentDate: Date
    var note: String?
    var createdAt: Date

    init(
        id: String = UUID().uuidString,
        loanId: String,
        amount: Double,
        repaymentDate: Date = Date(),
        note: String? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.loanId = loanId
        self.amount = amount
        self.repaymentDate = repaymentDate
        self.note = note
        self.createdAt = createdAt
    }
}
