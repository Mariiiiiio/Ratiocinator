import Foundation

/// Domain logic for the 借還款 (lending/borrowing) feature: outstanding totals
/// for the dashboard summary and recording repayments. Loans are a standalone
/// ledger and never post income/expense transactions.
final class LoanService: @unchecked Sendable {
    static let shared = LoanService()

    private let repo: LoanRepository

    init(repo: LoanRepository = LoanRepository()) {
        self.repo = repo
    }

    /// Outstanding receivable (待收款) and payable (待付款) totals.
    struct Summary: Sendable {
        let receivable: Double
        let payable: Double
    }

    func summary() async throws -> Summary {
        let totals = try await repo.totals()
        return Summary(receivable: totals.receivable, payable: totals.payable)
    }

    /// Record a (partial or full) repayment against a loan: writes a history
    /// row (何時、還多少) and decrements the outstanding balance atomically,
    /// settling the loan once fully repaid. Returns the updated loan, or nil
    /// if the loan was not found / amount was non-positive.
    @discardableResult
    func recordRepayment(loanId: String, amount: Double, date: Date = Date(), note: String? = nil) async throws -> Loan? {
        guard amount > 0 else { return nil }
        return try await repo.recordRepayment(loanId: loanId, amount: amount, date: date, note: note)
    }

    /// Repayment history for a loan, newest first.
    func repayments(loanId: String) async throws -> [LoanRepayment] {
        try await repo.repayments(loanId: loanId)
    }
}
