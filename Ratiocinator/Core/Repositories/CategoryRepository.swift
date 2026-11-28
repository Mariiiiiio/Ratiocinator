import Foundation
import GRDB

final class CategoryRepository: Repository, @unchecked Sendable {
    typealias Model = Category

    let db: DatabaseManager

    init(db: DatabaseManager = .shared) {
        self.db = db
    }

    // MARK: - Queries

    /// Categories sorted by `sortOrder` — used for the Add UI picker and
    /// the management list view.
    func findOrdered() async throws -> [Category] {
        try await db.read { db in
            try Category.order(Column("sortOrder")).fetchAll(db)
        }
    }

    /// Categories of a specific transaction type (e.g. only expense categories
    /// when adding an expense).
    func find(forType type: String) async throws -> [Category] {
        try await db.read { db in
            try Category
                .filter(Column("transactionType") == type)
                .order(Column("sortOrder"))
                .fetchAll(db)
        }
    }

    func findByName(_ name: String) async throws -> Category? {
        try await db.read { db in
            try Category.filter(Column("name") == name).fetchOne(db)
        }
    }

    // MARK: - Sync hooks

    func create(_ model: Category) async throws -> Category {
        try await db.write { db in
            try model.insert(db)
        }
        await CloudKitSyncEngine.shared.enqueueUpsert(
            recordType: .category,
            rowId: model.id,
            table: "categories"
        )
        return model
    }

    func update(_ model: Category) async throws -> Category {
        try await db.write { db in
            try model.update(db)
        }
        await CloudKitSyncEngine.shared.enqueueUpsert(
            recordType: .category,
            rowId: model.id,
            table: "categories"
        )
        return model
    }

    func delete(_ id: String) async throws {
        try await db.write { db in
            _ = try Category.deleteOne(db, key: id)
        }
        await CloudKitSyncEngine.shared.enqueueDelete(recordType: .category, rowId: id)
    }

    /// Delete a (non-system) category and clean up its references in one write:
    /// transactions fall back to 未分類 (NULL), and any budget scoped to the
    /// category is removed with it.
    func deleteAndReassign(_ id: String) async throws {
        try await db.write { db in
            try db.execute(sql: "UPDATE transactions SET categoryId = NULL WHERE categoryId = ?", arguments: [id])
            try db.execute(sql: "DELETE FROM budgets WHERE categoryId = ?", arguments: [id])
            _ = try Category.deleteOne(db, key: id)
        }
        await CloudKitSyncEngine.shared.enqueueDelete(recordType: .category, rowId: id)
        await MainActor.run {
            NotificationCenter.default.post(name: .ratiocinatorTransactionsChanged, object: id)
            NotificationCenter.default.post(name: .ratiocinatorBudgetsChanged, object: id)
        }
    }

    /// Next sortOrder after the current maximum (new categories append last).
    func nextSortOrder() async throws -> Int {
        try await db.read { db in
            let max = try Int.fetchOne(db, sql: "SELECT COALESCE(MAX(sortOrder), 0) FROM categories") ?? 0
            return max + 1
        }
    }
}
