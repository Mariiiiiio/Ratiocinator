import GRDB
import SwiftUI
import WidgetKit

// MARK: - Data

/// Minimal read-only view of the shared ledger for the widget.
/// Intentionally does NOT share the app's repository layer (that would drag
/// notifications/CloudKit/etc. into the extension) — three small SQL reads
/// against the App Group database are all a glanceable widget needs.
/// // ponytail: budget periods approximated as calendar months here; the app's
/// custom reset-day windows only matter in-app.
struct WidgetLedger {
    struct BudgetBar: Identifiable {
        let id: String
        let name: String
        let spent: Double
        let limit: Double
        var ratio: Double { limit > 0 ? min(2, spent / limit) : 0 }
        var isOver: Bool { spent > limit }
    }

    var monthExpenses: Double = 0
    var monthIncome: Double = 0
    var budgets: [BudgetBar] = []

    static func load() -> WidgetLedger {
        guard let container = FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: "group.com.ratiocinator.app") else {
            return WidgetLedger()
        }
        let path = container
            .appendingPathComponent("Ratiocinator", isDirectory: true)
            .appendingPathComponent("ratiocinator.sqlite").path
        guard FileManager.default.fileExists(atPath: path) else { return WidgetLedger() }

        var config = Configuration()
        config.readonly = true
        guard let db = try? DatabasePool(path: path, configuration: config) else {
            return WidgetLedger()
        }

        let cal = Calendar.current
        guard let interval = cal.dateInterval(of: .month, for: Date()) else { return WidgetLedger() }

        var result = WidgetLedger()
        try? db.read { db in
            result.monthExpenses = try Double.fetchOne(
                db,
                sql: """
                    SELECT COALESCE(SUM(amount), 0) FROM transactions
                    WHERE type IN ('expense','creditCardCharge','fee') AND isConfirmed = 1
                      AND transactionDate >= ? AND transactionDate < ?
                """,
                arguments: [interval.start, interval.end]
            ) ?? 0
            result.monthIncome = try Double.fetchOne(
                db,
                sql: """
                    SELECT COALESCE(SUM(amount), 0) FROM transactions
                    WHERE type IN ('income','refund') AND isConfirmed = 1
                      AND transactionDate >= ? AND transactionDate < ?
                """,
                arguments: [interval.start, interval.end]
            ) ?? 0
            let rows = try Row.fetchAll(
                db,
                sql: """
                    SELECT b.id AS id,
                           COALESCE(c.name, '全部支出') AS name,
                           b.monthlyAmount AS limitAmount,
                           COALESCE((
                               SELECT SUM(t.amount) FROM transactions t
                               WHERE t.isConfirmed = 1
                                 AND t.type IN ('expense','creditCardCharge','fee')
                                 AND t.transactionDate >= ? AND t.transactionDate < ?
                                 AND (b.categoryId IS NULL OR t.categoryId = b.categoryId)
                           ), 0) AS spent
                    FROM budgets b
                    LEFT JOIN categories c ON c.id = b.categoryId
                """,
                arguments: [interval.start, interval.end]
            )
            result.budgets = rows.map {
                BudgetBar(id: $0["id"] ?? "", name: $0["name"] ?? "", spent: $0["spent"] ?? 0, limit: $0["limitAmount"] ?? 0)
            }
            .sorted { $0.ratio > $1.ratio }
        }
        return result
    }
}

// MARK: - Timeline

struct LedgerEntry: TimelineEntry {
    let date: Date
    let ledger: WidgetLedger
}

struct LedgerProvider: TimelineProvider {
    func placeholder(in context: Context) -> LedgerEntry {
        LedgerEntry(date: Date(), ledger: WidgetLedger(
            monthExpenses: 12_345, monthIncome: 50_000,
            budgets: [.init(id: "b", name: "餐飲", spent: 3_200, limit: 6_000)]
        ))
    }

    func getSnapshot(in context: Context, completion: @escaping (LedgerEntry) -> Void) {
        completion(LedgerEntry(date: Date(), ledger: WidgetLedger.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LedgerEntry>) -> Void) {
        let entry = LedgerEntry(date: Date(), ledger: WidgetLedger.load())
        let next = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date()
        completion(Timeline(entries: [entry], policy: .after(next)))
    }
}

// MARK: - Views

/// Widget follows the SYSTEM locale (the in-app language setting lives in the
/// app's UserDefaults, not the shared container) — acceptable for glanceable text.
private let isEnglish = Locale.current.identifier.hasPrefix("en")

private func twd(_ value: Double) -> String {
    let f = NumberFormatter()
    f.numberStyle = .currency
    f.currencyCode = "TWD"
    f.currencySymbol = "NT$"
    f.maximumFractionDigits = 0
    return f.string(from: NSNumber(value: value)) ?? "NT$\(Int(value))"
}

struct RatiocinatorWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: LedgerEntry

    private let expenseColor = Color(red: 0.95, green: 0.36, blue: 0.36)
    private let incomeColor = Color(red: 0.25, green: 0.67, blue: 0.43)
    private let accent = Color(red: 0.96, green: 0.65, blue: 0.21)

    var body: some View {
        switch family {
        case .accessoryInline:
            // Lock screen one-liner.
            Text(isEnglish ? "Spent \(twd(entry.ledger.monthExpenses))" : "支出 \(twd(entry.ledger.monthExpenses))")
                .widgetURL(URL(string: "ratiocinator://add"))
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text(isEnglish ? "This Month" : "本月支出")
                    .font(.caption2)
                Text(twd(entry.ledger.monthExpenses))
                    .font(.headline.weight(.bold))
                    .monospacedDigit()
                if let top = entry.ledger.budgets.first {
                    Text("\(top.name) \(Int(top.ratio * 100))%")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .containerBackground(.background, for: .widget)
            .widgetURL(URL(string: "ratiocinator://add"))
        default:
            homeScreenBody
        }
    }

    private var homeScreenBody: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(isEnglish ? "Spent This Month" : "本月支出")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Image(systemName: "chart.pie.fill")
                    .font(.caption)
                    .foregroundStyle(accent)
            }
            Text(twd(entry.ledger.monthExpenses))
                .font(.system(.title2, design: .rounded).weight(.bold))
                .monospacedDigit()
                .foregroundStyle(expenseColor)
                .minimumScaleFactor(0.6)
                .lineLimit(1)

            if family == .systemMedium {
                HStack(spacing: 4) {
                    Text(isEnglish ? "Income" : "收入")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(twd(entry.ledger.monthIncome))
                        .font(.caption2.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(incomeColor)
                }
            }

            if !entry.ledger.budgets.isEmpty {
                Spacer(minLength: 2)
                ForEach(entry.ledger.budgets.prefix(family == .systemMedium ? 3 : 1)) { budget in
                    budgetRow(budget)
                }
            } else {
                Spacer()
            }
        }
        .containerBackground(.background, for: .widget)
        .widgetURL(URL(string: "ratiocinator://add"))   // tap anywhere → 記一筆
    }

    private func budgetRow(_ budget: WidgetLedger.BudgetBar) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(budget.name)
                    .font(.caption2)
                    .lineLimit(1)
                Spacer()
                Text("\(Int(budget.ratio * 100))%")
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(budget.isOver ? expenseColor : .secondary)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.quaternary)
                    Capsule()
                        .fill(budget.isOver ? expenseColor : (budget.ratio >= 0.8 ? accent : incomeColor))
                        .frame(width: max(3, geo.size.width * min(1, budget.ratio)))
                }
            }
            .frame(height: 4)
        }
    }
}

// MARK: - Widget

@main
struct RatiocinatorWidgetBundle: WidgetBundle {
    var body: some Widget {
        RatiocinatorWidget()
    }
}

struct RatiocinatorWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "RatiocinatorWidget", provider: LedgerProvider()) { entry in
            RatiocinatorWidgetView(entry: entry)
        }
        .configurationDisplayName(isEnglish ? "Monthly Spending" : "本月支出")
        .description(isEnglish
                     ? "This month's spending and budget progress. Tap to log an expense."
                     : "本月支出總額與預算進度，點擊直接記一筆。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryInline, .accessoryRectangular])
    }
}
