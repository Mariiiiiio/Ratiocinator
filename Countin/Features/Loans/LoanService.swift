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

    /// Record a (partial or full) repayment against a loan, decrementing its
    /// outstanding balance and settling it once fully repaid. Returns the
    /// updated loan, or nil if the loan was not found / amount was non-positive.
    @discardableResult
    func recordRepayment(loanId: String, amount: Double) async throws -> Loan? {
        guard amount > 0, let loan = try await repo.findById(loanId) else { return nil }
        return try await repo.update(loan.applyingRepayment(amount))
    }
}
