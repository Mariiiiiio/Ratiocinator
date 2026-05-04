import Foundation
import Observation

@Observable
@MainActor
final class DashboardViewModel {

    // MARK: - State
    var totalAssets: Double = 0
    var cashBalance: Double = 0
    var creditOutstanding: Double = 0
    var monthlyExpenses: Double = 0
    var pendingReviewCount: Int = 0
    var recentTransactions: [DBTransaction] = []
    var dailySpending: [(date: String, total: Double)] = []
    var isLoading = false
    var error: String?

    private let accountRepo = AccountRepository()
    private let cardRepo = CardRepository()
    private let transactionRepo = TransactionRepository()
    private let reviewRepo = ReviewQueueRepository()
    private let syncPublisher = SyncStatusPublisher.shared

    var lastSyncDate: Date? { syncPublisher.lastSyncDate }
    var syncState: SyncStatusPublisher.SyncState { syncPublisher.state }

    // MARK: - Load

    func loadDashboard(userId: String) async {
        isLoading = true
        error = nil
        do {
            async let assets   = accountRepo.totalAssets(userId: userId)
            async let cash     = accountRepo.totalCashBalance(userId: userId)
            async let credit   = cardRepo.totalCreditOutstanding()
            async let expenses = transactionRepo.currentMonthExpenses()
            async let recent   = transactionRepo.findConfirmed(limit: 10)
            async let review   = reviewRepo.pendingCount()
            async let daily    = transactionRepo.dailySpendingThisMonth()

            (totalAssets, cashBalance, creditOutstanding, monthlyExpenses,
             recentTransactions, pendingReviewCount) =
                try await (assets, cash, credit, expenses, recent, review)
            dailySpending = try await daily
        } catch {
            self.error = error.localizedDescription
        }
        isLoading = false
    }

    func refresh(userId: String) async {
        await loadDashboard(userId: userId)
    }

    // MARK: - Computed

    var disposableCash: Double {
        max(0, cashBalance - creditOutstanding)
    }

    var netWorth: Double { totalAssets - creditOutstanding }
}
