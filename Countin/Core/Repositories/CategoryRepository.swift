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
}
