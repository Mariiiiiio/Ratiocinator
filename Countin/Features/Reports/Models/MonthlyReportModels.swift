import Foundation
@preconcurrency import GRDB

struct MonthlyReportRecord: Codable, FetchableRecord, PersistableRecord, Identifiable, Sendable {
    static let databaseTableName = "monthlyReports"

    var id: String
    var year: Int
    var month: Int
    var generatedAt: Date
    var incomeTotal: Double
    var expenseTotal: Double
    var surplus: Double
    var savingsRate: Double
    var previousIncomeTotal: Double
    var previousExpenseTotal: Double
    var previousSurplus: Double
    var topCategoryName: String?
    var topCategoryAmount: Double
    var topMerchantName: String?
    var topMerchantAmount: Double
    var insightJson: String
    var snapshotJson: String
    var createdAt: Date
    var updatedAt: Date

    init(
        id: String = UUID().uuidString,
        year: Int,
        month: Int,
        generatedAt: Date = Date(),
        incomeTotal: Double,
        expenseTotal: Double,
        surplus: Double,
        savingsRate: Double,
        previousIncomeTotal: Double,
        previousExpenseTotal: Double,
        previousSurplus: Double,
        topCategoryName: String?,
        topCategoryAmount: Double,
        topMerchantName: String?,
        topMerchantAmount: Double,
        insights: [MonthlyReportInsight],
        snapshot: MonthlyReportSnapshot,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.year = year
        self.month = month
        self.generatedAt = generatedAt
        self.incomeTotal = incomeTotal
        self.expenseTotal = expenseTotal
        self.surplus = surplus
        self.savingsRate = savingsRate
        self.previousIncomeTotal = previousIncomeTotal
        self.previousExpenseTotal = previousExpenseTotal
        self.previousSurplus = previousSurplus
        self.topCategoryName = topCategoryName
        self.topCategoryAmount = topCategoryAmount
        self.topMerchantName = topMerchantName
        self.topMerchantAmount = topMerchantAmount
        self.insightJson = (try? Self.encoder.encode(insights).utf8String) ?? "[]"
        self.snapshotJson = (try? Self.encoder.encode(snapshot).utf8String) ?? "{}"
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var insights: [MonthlyReportInsight] {
        (try? Self.decoder.decode([MonthlyReportInsight].self, from: Data(insightJson.utf8))) ?? []
    }

    var snapshot: MonthlyReportSnapshot? {
        try? Self.decoder.decode(MonthlyReportSnapshot.self, from: Data(snapshotJson.utf8))
    }

    var displayTitle: String {
        "\(year) 年 \(month) 月報告"
    }

    func displayTitle(locale: Locale) -> String {
        guard locale.identifier.lowercased().hasPrefix("en") else {
            return displayTitle
        }
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = 1
        let date = Calendar.current.date(from: components) ?? Date()
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.dateFormat = "LLLL yyyy"
        return "\(formatter.string(from: date)) Report"
    }

    func previewTitle(locale: Locale) -> String {
        guard locale.identifier.lowercased().hasPrefix("en") else {
            return "\(year) 年 \(month) 月預覽"
        }
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = 1
        let date = Calendar.current.date(from: components) ?? Date()
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.dateFormat = "LLLL yyyy"
        return "\(formatter.string(from: date)) Preview"
    }

    private static let encoder = JSONEncoder()
    private static let decoder = JSONDecoder()
}

struct MonthlyReportSnapshot: Codable, Sendable {
    var periodStart: Date
    var periodEnd: Date
    var transactionCount: Int
    var incomeTransactionCount: Int
    var expenseTransactionCount: Int
    var categoryBreakdowns: [MonthlyReportCategoryBreakdown]
    var topMerchants: [MonthlyReportMerchantTotal]
    var budgetStatuses: [MonthlyReportBudgetStatus]
    var subscriptionExpenseTotal: Double
    var fixedIncomeExpectedTotal: Double
    var fixedIncomePostedTotal: Double
}

struct MonthlyReportCategoryBreakdown: Codable, Identifiable, Sendable, Hashable {
    var categoryId: String?
    var name: String
    var amount: Double
    var percentageOfExpenses: Double
    var transactionCount: Int

    var id: String { categoryId ?? name }
}

struct MonthlyReportMerchantTotal: Codable, Identifiable, Sendable, Hashable {
    var name: String
    var amount: Double
    var transactionCount: Int

    var id: String { name }
}

struct MonthlyReportBudgetStatus: Codable, Identifiable, Sendable, Hashable {
    var budgetId: String
    var categoryName: String
    var limit: Double
    var spent: Double
    var ratio: Double

    var id: String { budgetId }
    var isOverBudget: Bool { spent > limit }
}

struct MonthlyReportInsight: Codable, Identifiable, Sendable, Hashable {
    enum Kind: String, Codable, Sendable {
        case positive
        case warning
        case neutral
    }

    var id: String
    var kind: Kind
    var title: String
    var message: String
    var evidence: String

    init(
        id: String = UUID().uuidString,
        kind: Kind,
        title: String,
        message: String,
        evidence: String
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.message = message
        self.evidence = evidence
    }
}

private extension Data {
    var utf8String: String? { String(data: self, encoding: .utf8) }
}
