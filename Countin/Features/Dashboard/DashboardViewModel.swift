import Foundation
import Observation

@Observable
@MainActor
final class DashboardViewModel {

    var monthlyExpenses: Double = 0
    var recentTransactions: [DBTransaction] = []
    var dailySpending: [(date: String, total: Double)] = []
    var budgetProgresses: [BudgetService.BudgetProgress] = []
    var isLoading = false
    var error: String?

    private let transactionRepo = TransactionRepository()
    private let budgetService = BudgetService.shared

    func load() async {
        isLoading = true
        error = nil
        do {
            async let expenses = transactionRepo.currentMonthExpenses()
            async let recent   = transactionRepo.findConfirmed(limit: 10)
            async let daily    = transactionRepo.dailySpendingThisMonth()
            async let budgets  = budgetService.currentMonthProgress()

            (monthlyExpenses, recentTransactions) = try await (expenses, recent)
            dailySpending = try await daily
            budgetProgresses = try await budgets
        } catch {
            self.error = error.localizedDescription
        }
        isLoading = false
    }
}
