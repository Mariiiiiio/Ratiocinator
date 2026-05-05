import Foundation
@preconcurrency import GRDB

/// A monthly spending cap, optionally scoped to a single category.
/// `categoryId == nil` means a total-spending cap across all expense categories.
///
/// Period is implicit: always the current calendar month. Weekly / custom
/// periods are deferred to a future iteration to keep the UX simple.
struct Budget: Codable, FetchableRecord, PersistableRecord, Identifiable, Sendable {
    static let databaseTableName = "budgets"

    var id: String
    var categoryId: String?
    var monthlyAmount: Double
    var createdAt: Date
    var updatedAt: Date

    init(
        id: String = UUID().uuidString,
        categoryId: String? = nil,
        monthlyAmount: Double,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.categoryId = categoryId
        self.monthlyAmount = monthlyAmount
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

extension Budget {
    static let category = belongsTo(Category.self)
}
