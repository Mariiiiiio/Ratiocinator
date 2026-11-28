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
    var filterKind: KindFilter = .all { didSet { Task { await load() } } }
    var filterTag: String? = nil { didSet { Task { await load() } } }
    var availableTags: [String] = []
    var searchText: String = "" { didSet { if searchText != oldValue { Task { await load() } } } }

    private var offset = 0
    private var loadGeneration = 0
    private let pageSize = 50
    private let repo = TransactionRepository()
    private let catRepo = CategoryRepository()

    enum MonthFilter: Identifiable, Hashable {
        case current, last, all
        case month(year: Int, month: Int)

        /// Cases shown as fixed entries in the filter menu; `.month` entries are
        /// generated dynamically from recent months.
        static let basicCases: [MonthFilter] = [.current, .last, .all]

        var id: String {
            switch self {
            case .current: return "current"
            case .last:    return "last"
            case .all:     return "all"
            case .month(let y, let m): return "month-\(y)-\(m)"
            }
        }

        var displayName: String {
            displayName(locale: AppLanguage.currentLocale)
        }

        func displayName(locale: Locale) -> String {
            switch self {
            case .current: return locale.ratiocinatorUsesEnglish ? "This Month" : "本月"
            case .last:    return locale.ratiocinatorUsesEnglish ? "Last Month" : "上個月"
            case .all:     return locale.ratiocinatorUsesEnglish ? "All" : "全部"
            case .month(let y, let m):
                return locale.ratiocinatorUsesEnglish ? "\(y)/\(m)" : "\(y) 年 \(m) 月"
            }
        }
    }

    enum KindFilter: String, CaseIterable, Identifiable {
        case all, expense, income
        var id: String { rawValue }

        /// TransactionType raw values for the SQL type IN filter; nil = no filter.
        var typeRawValues: [String]? {
            switch self {
            case .all:     return nil
            case .expense: return ["expense", "creditCardCharge", "fee"]
            case .income:  return ["income", "refund"]
            }
        }

        func displayName(locale: Locale) -> String {
            switch self {
            case .all:     return locale.ratiocinatorUsesEnglish ? "All Types" : "全部類型"
            case .expense: return locale.ratiocinatorUsesEnglish ? "Expenses" : "支出"
            case .income:  return locale.ratiocinatorUsesEnglish ? "Income" : "收入"
            }
        }
    }

    /// True if any filter is non-default (used to badge the toolbar icon).
    var hasActiveFilter: Bool {
        filterMonth != .current || filterCategoryId != nil || filterKind != .all || filterTag != nil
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
        loadGeneration += 1
        let generation = loadGeneration
        do {
            if categories.isEmpty {
                categories = (try? await catRepo.findOrdered()) ?? []
            }
            availableTags = (try? await repo.recentTags(limit: 15)) ?? []
            let (start, end) = monthBounds(for: filterMonth)
            let results = try await repo.findFiltered(
                from: start,
                to: end,
                categoryId: filterCategoryId,
                types: filterKind.typeRawValues,
                search: trimmedSearch,
                tag: filterTag,
                limit: pageSize,
                offset: 0
            )
            // A newer load (e.g. next search keystroke) superseded this one.
            guard generation == loadGeneration else { return }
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
                types: filterKind.typeRawValues,
                search: trimmedSearch,
                tag: filterTag,
                limit: pageSize,
                offset: offset
            )
            transactions.append(contentsOf: results)
            hasMore = results.count == pageSize
            offset += results.count
        } catch {}
        isLoading = false
    }

    private var trimmedSearch: String? {
        let t = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    func refresh() async {
        await load()
    }

    func clearFilters() {
        filterMonth = .current
        filterCategoryId = nil
        filterKind = .all
        filterTag = nil
    }

    /// One-shot setup for drill-in navigation. The didSet-triggered loads
    /// these assignments fire are superseded by the caller's final load()
    /// via the generation guard.
    func applyInitialFilters(categoryId: String?, search: String?, month: MonthFilter?) {
        if let categoryId { filterCategoryId = categoryId }
        if let search { searchText = search }
        if let month { filterMonth = month }
    }

    /// The 12 most recent months (starting from this month) for the
    /// "choose month" submenu in the filter.
    var recentMonthFilters: [MonthFilter] {
        let cal = Calendar.current
        let now = Date()
        return (0..<12).compactMap { back in
            guard let d = cal.date(byAdding: .month, value: -back, to: now) else { return nil }
            let comps = cal.dateComponents([.year, .month], from: d)
            guard let y = comps.year, let m = comps.month else { return nil }
            return .month(year: y, month: m)
        }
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
        case .month(let year, let month):
            guard let start = cal.date(from: DateComponents(year: year, month: month, day: 1)),
                  let interval = cal.dateInterval(of: .month, for: start) else {
                return (nil, nil)
            }
            return (interval.start, interval.end)
        }
    }
}
