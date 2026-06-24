import Foundation
import Observation

@Observable
@MainActor
final class DashboardViewModel {

    var monthlyExpenses: Double = 0
    var monthlyIncome: Double = 0
    var cumulativeSurplus: Double = 0
    var recentTransactions: [DBTransaction] = []
    var budgetProgresses: [BudgetService.BudgetProgress] = []
    var categories: [Category] = []
    var subscriptions: [SubscriptionService.ActiveSubscription] = []
    var subscriptionMonthlyTotal: Double = 0
    var fixedIncomes: [FixedIncomeService.ActiveFixedIncome] = []
    var fixedIncomeMonthlyTotal: Double = 0
    var loanReceivable: Double = 0
    var loanPayable: Double = 0
    var outstandingLoans: [Loan] = []
    var isLoading = false
    var error: String?

    var remainingThisMonth: Double {
        monthlyIncome - monthlyExpenses
    }

    private let transactionRepo = TransactionRepository()
    private let categoryRepo = CategoryRepository()
    private let budgetService = BudgetService.shared
    private let subscriptionService = SubscriptionService.shared
    private let fixedIncomeService = FixedIncomeService.shared
    private let loanRepo = LoanRepository()
    private let loanService = LoanService.shared

    /// Lookup map for resolving a transaction's category in views.
    var categoriesById: [String: Category] {
        Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0) })
    }

    func load() async {
        isLoading = true
        error = nil
        do {
            async let expenses = transactionRepo.currentMonthExpenses()
            async let income   = transactionRepo.currentMonthIncome()
            async let surplus  = transactionRepo.cumulativeSurplus()
            async let recent   = transactionRepo.findConfirmed(limit: 10)
            async let budgets  = budgetService.currentMonthProgress()
            async let cats     = categoryRepo.findOrdered()
            async let subs     = subscriptionService.activeSubscriptions()
            async let subTotal = subscriptionService.currentMonthlyTotal()
            async let incomes  = fixedIncomeService.activeIncomes()
            async let incomeTotal = fixedIncomeService.currentMonthlyTotal()
            async let loanSummary = loanService.summary()
            async let loansOutstanding = loanRepo.findOutstanding()

            (monthlyExpenses, monthlyIncome, cumulativeSurplus, recentTransactions) = try await (expenses, income, surplus, recent)
            budgetProgresses = try await budgets
            categories = try await cats
            subscriptions = try await subs
            subscriptionMonthlyTotal = try await subTotal
            fixedIncomes = try await incomes
            fixedIncomeMonthlyTotal = try await incomeTotal
            let loans = try await loanSummary
            loanReceivable = loans.receivable
            loanPayable = loans.payable
            outstandingLoans = try await loansOutstanding
        } catch {
            self.error = error.localizedDescription
        }
        isLoading = false
    }
}
