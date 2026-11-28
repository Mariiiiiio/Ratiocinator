import Foundation
import GRDB

final class HoldingRepository: Repository, @unchecked Sendable {
    typealias Model = Holding

    let db: DatabaseManager

    init(db: DatabaseManager = .shared) {
        self.db = db
    }

    func findAll() async throws -> [Holding] {
        try await db.read { db in
            try Holding.order(Column("symbol")).fetchAll(db)
        }
    }

    func findBySymbol(_ symbol: String) async throws -> Holding? {
        try await db.read { db in
            try Holding.filter(Column("symbol") == symbol).fetchOne(db)
        }
    }

    func updatePrice(_ id: String, currentPrice: Double) async throws {
        try await db.write { db in
            try db.execute(
                sql: "UPDATE holdings SET currentPrice = ?, updatedAt = ? WHERE id = ?",
                arguments: [currentPrice, Date(), id]
            )
        }
        await Self.postChanged(object: id)
    }

    /// Update both the live price and the currency reported by the quote.
    func updateQuote(_ id: String, currentPrice: Double, currency: String) async throws {
        try await db.write { db in
            try db.execute(
                sql: "UPDATE holdings SET currentPrice = ?, currency = ?, updatedAt = ? WHERE id = ?",
                arguments: [currentPrice, currency, Date(), id]
            )
        }
        await Self.postChanged(object: id)
    }

    // MARK: - Sync hooks
    // ponytail: CloudKit enqueue deferred (sync off); add recordType+mapper when re-enabled

    func create(_ model: Holding) async throws -> Holding {
        try await db.write { db in try model.insert(db) }
        await Self.postChanged(object: model.id)
        return model
    }

    func update(_ model: Holding) async throws -> Holding {
        var updated = model
        updated.updatedAt = Date()
        let snapshot = updated
        try await db.write { db in try snapshot.update(db) }
        await Self.postChanged(object: snapshot.id)
        return snapshot
    }

    func delete(_ id: String) async throws {
        try await db.write { db in _ = try Holding.deleteOne(db, key: id) }
        await Self.postChanged(object: id)
    }

    @MainActor
    private static func postChanged(object: String) {
        NotificationCenter.default.post(name: .ratiocinatorInvestmentsChanged, object: object)
    }
}
