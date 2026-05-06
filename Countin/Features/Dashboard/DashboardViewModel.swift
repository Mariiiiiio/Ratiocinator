import Foundation
import Observation

@Observable
@MainActor
final class DashboardViewModel {

    var monthlyExpenses: Double = 0
    var recentTransactions: [DBTransaction] = []
    var dailySpending: [(date: String, total: Double)] = []
    var budgetProgresses: [BudgetService.BudgetProgress] = []
    var categories: [Category] = []
    var subscriptions: [SubscriptionService.ActiveSubscription] = []
    var subscriptionMonthlyTotal: Double = 0
    var isLoading = false
    var error: String?

    private let transactionRepo = TransactionRepository()
    private let categoryRepo = CategoryRepository()
    private let budgetService = BudgetService.shared
    private let subscriptionService = SubscriptionService.shared

    /// Lookup map for resolving a transaction's category in views.
    var categoriesById: [String: Category] {
        Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0) })
    }

    func load() async {
        isLoading = true
        error = nil
        do {
            async let expenses = transactionRepo.currentMonthExpenses()
            async let recent   = transactionRepo.findConfirmed(limit: 10)
            async let daily    = transactionRepo.dailySpendingThisMonth()
            async let budgets  = budgetService.currentMonthProgress()
            async let cats     = categoryRepo.findOrdered()
            async let subs     = subscriptionService.activeSubscriptions()
            async let subTotal = subscriptionService.currentMonthlyTotal()

            (monthlyExpenses, recentTransactions) = try await (expenses, recent)
            dailySpending = try await daily
            budgetProgresses = try await budgets
            categories = try await cats
            subscriptions = try await subs
            subscriptionMonthlyTotal = try await subTotal
        } catch {
            self.error = error.localizedDescription
        }
        isLoading = false
    }
}
