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

    // MARK: - Optimistic mutations (used by swipe actions + UndoToast)

    /// Removes the row from the in-memory list immediately. The actual repo
    /// delete happens after the UndoToast timer expires (caller's responsibility).
    func removeOptimistic(_ id: String) -> DBTransaction? {
        guard let removed = transactions.first(where: { $0.id == id }) else { return nil }
        transactions.removeAll { $0.id == id }
        return removed
    }

    /// Restores a previously-optimistically-removed row (UndoToast tap).
    func restore(_ tx: DBTransaction) {
        guard !transactions.contains(where: { $0.id == tx.id }) else { return }
        transactions.append(tx)
        transactions.sort { $0.transactionDate > $1.transactionDate }
    }

    /// Permanently deletes (called when UndoToast timer expires).
    func commitDelete(_ id: String) async {
        do { try await repo.delete(id) }
        catch { AppLogger.ui.error("commitDelete failed: \(error.localizedDescription)") }
    }
}
