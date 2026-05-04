import Foundation
import Observation

@Observable
@MainActor
final class TransactionListViewModel {
    var transactions: [DBTransaction] = []
    var isLoading = false
    var hasMore = false
    var filterMonth: MonthFilter = .current

    private var offset = 0
    private let pageSize = 50
    private let repo = TransactionRepository()

    enum MonthFilter {
        case current, last, all
    }

    var groupedTransactions: [String: [DBTransaction]] {
        Dictionary(grouping: transactions) { tx in
            tx.transactionDate.monthDayString
        }
    }

    func load() async {
        isLoading = true
        offset = 0
        do {
            let results = try await repo.findConfirmed(limit: pageSize, offset: 0)
            transactions = results
            hasMore = results.count == pageSize
            offset = results.count
        } catch {
            AppLogger.ui.error("TransactionListVM load error: \(error)")
        }
        isLoading = false
    }

    func loadMore() async {
        guard !isLoading, hasMore else { return }
        isLoading = true
        do {
            let results = try await repo.findConfirmed(limit: pageSize, offset: offset)
            transactions.append(contentsOf: results)
            hasMore = results.count == pageSize
            offset += results.count
        } catch {}
        isLoading = false
    }

    func refresh() async {
        await load()
    }
}
