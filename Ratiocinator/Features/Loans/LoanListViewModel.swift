import Foundation
import Observation

@Observable
@MainActor
final class LoanListViewModel {
    var loans: [Loan] = []
    var receivable: Double = 0   // 待收款
    var payable: Double = 0      // 待付款
    var isLoading = false
    var error: String?

    private let repo = LoanRepository()
    private let service = LoanService.shared

    var lendOutstanding: [Loan] { loans.filter { $0.kind == .lend && $0.status == .outstanding } }
    var borrowOutstanding: [Loan] { loans.filter { $0.kind == .borrow && $0.status == .outstanding } }
    var settled: [Loan] { loans.filter { $0.status == .settled } }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            async let all = repo.findAll()
            async let sum = service.summary()
            let (loadedLoans, summary) = try await (all, sum)
            loans = loadedLoans
            receivable = summary.receivable
            payable = summary.payable
        } catch {
            self.error = error.localizedDescription
        }
    }

    func delete(id: String) async {
        do {
            try await repo.delete(id)
            await load()
        } catch {
            self.error = error.localizedDescription
        }
    }

    func recordRepayment(loanId: String, amount: Double) async {
        do {
            _ = try await service.recordRepayment(loanId: loanId, amount: amount)
            await load()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
