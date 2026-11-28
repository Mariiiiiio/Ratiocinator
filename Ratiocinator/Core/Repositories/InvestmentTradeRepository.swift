import Foundation
import GRDB

final class InvestmentTradeRepository: Repository, @unchecked Sendable {
    typealias Model = InvestmentTrade

    let db: DatabaseManager

    init(db: DatabaseManager = .shared) {
        self.db = db
    }

    func findAll() async throws -> [InvestmentTrade] {
        try await db.read { db in
            try InvestmentTrade.order(Column("tradeDate").desc).fetchAll(db)
        }
    }

    func findForHolding(_ holdingId: String) async throws -> [InvestmentTrade] {
        try await db.read { db in
            try InvestmentTrade
                .filter(Column("holdingId") == holdingId)
                .order(Column("tradeDate").desc)
                .fetchAll(db)
        }
    }

    // MARK: - Sync hooks
    // ponytail: CloudKit enqueue deferred (sync off); add recordType+mapper when re-enabled

    func create(_ model: InvestmentTrade) async throws -> InvestmentTrade {
        try await db.write { db in try model.insert(db) }
        await Self.postChanged(object: model.id)
        return model
    }

    func update(_ model: InvestmentTrade) async throws -> InvestmentTrade {
        var updated = model
        updated.updatedAt = Date()
        let snapshot = updated
        try await db.write { db in try snapshot.update(db) }
        await Self.postChanged(object: snapshot.id)
        return snapshot
    }

    func delete(_ id: String) async throws {
        try await db.write { db in _ = try InvestmentTrade.deleteOne(db, key: id) }
        await Self.postChanged(object: id)
    }

    @MainActor
    private static func postChanged(object: String) {
        NotificationCenter.default.post(name: .ratiocinatorInvestmentsChanged, object: object)
    }
}
