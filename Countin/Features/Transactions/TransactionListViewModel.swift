import Foundation
import Observation

@Observable
@MainActor
final class TransactionListViewModel {
    var transactions: [DBTransaction] = []
    var categories: [Category] = []
    var isLoading = false
    var hasMore = false

    var filterMonth: MonthFilter = .current { didSet { Task { await load() } } }
    var filterCategoryId: String? = nil { didSet { Task { await load() } } }

    private var offset = 0
    private let pageSize = 50
    private let repo = TransactionRepository()
    private let catRepo = CategoryRepository()

    enum MonthFilter: String, CaseIterable, Identifiable {
        case current, last, all
        var id: String { rawValue }
        var displayName: String {
            displayName(locale: AppLanguage.currentLocale)
        }

        func displayName(locale: Locale) -> String {
            switch self {
            case .current: return locale.countinUsesEnglish ? "This Month" : "本月"
            case .last:    return locale.countinUsesEnglish ? "Last Month" : "上個月"
            case .all:     return locale.countinUsesEnglish ? "All" : "全部"
            }
        }
    }

    /// True if any filter is non-default (used to badge the toolbar icon).
    var hasActiveFilter: Bool {
        filterMonth != .current || filterCategoryId != nil
    }

    /// Lookup helper for TransactionRowView's category-aware rendering.
    func category(for tx: DBTransaction) -> Category? {
        guard let id = tx.categoryId else { return nil }
        return categories.first { $0.id == id }
    }

    var groupedTransactions: [String: [DBTransaction]] {
        Dictionary(grouping: transactions) { tx in
            tx.transactionDate.monthDayString
        }
    }

    var filterDescription: String {
        var parts: [String] = []
        if let id = filterCategoryId, let cat = categories.first(where: { $0.id == id }) {
            parts.append(cat.name)
        }
        if filterMonth != .current {
            parts.append(filterMonth.displayName)
        }
        return parts.isEmpty ? "" : parts.joined(separator: " · ")
    }

    func load() async {
        isLoading = true
        offset = 0
        do {
            if categories.isEmpty {
                categories = (try? await catRepo.findOrdered()) ?? []
            }
            let (start, end) = monthBounds(for: filterMonth)
            let results = try await repo.findFiltered(
                from: start,
                to: end,
                categoryId: filterCategoryId,
                limit: pageSize,
                offset: 0
            )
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
            let (start, end) = monthBounds(for: filterMonth)
            let results = try await repo.findFiltered(
                from: start,
                to: end,
                categoryId: filterCategoryId,
                limit: pageSize,
                offset: offset
            )
            transactions.append(contentsOf: results)
            hasMore = results.count == pageSize
            offset += results.count
        } catch {}
        isLoading = false
    }

    func refresh() async {
        await load()
    }

    func clearFilters() {
        filterMonth = .current
        filterCategoryId = nil
    }

    // MARK: - Optimistic mutations (used by swipe actions + UndoToast)

    func removeOptimistic(_ id: String) -> DBTransaction? {
        guard let removed = transactions.first(where: { $0.id == id }) else { return nil }
        transactions.removeAll { $0.id == id }
        return removed
    }

    func restore(_ tx: DBTransaction) {
        guard !transactions.contains(where: { $0.id == tx.id }) else { return }
        transactions.append(tx)
        transactions.sort { $0.transactionDate > $1.transactionDate }
    }

    func commitDelete(_ id: String) async {
        do { try await repo.delete(id) }
        catch { AppLogger.ui.error("commitDelete failed: \(error.localizedDescription)") }
    }

    // MARK: - Helpers

    private func monthBounds(for filter: MonthFilter) -> (Date?, Date?) {
        let cal = Calendar.current
        let now = Date()
        switch filter {
        case .current:
            let interval = cal.dateInterval(of: .month, for: now)
            return (interval?.start, interval?.end)
        case .last:
            guard let lastMonth = cal.date(byAdding: .month, value: -1, to: now),
                  let interval = cal.dateInterval(of: .month, for: lastMonth) else {
                return (nil, nil)
            }
            return (interval.start, interval.end)
        case .all:
            return (nil, nil)
        }
    }
}
