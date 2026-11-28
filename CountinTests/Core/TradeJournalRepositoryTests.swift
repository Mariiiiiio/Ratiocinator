import XCTest
@testable import Countin

final class TradeJournalRepositoryTests: XCTestCase {

    func test_findAllOrdered_newestFirst() async throws {
        let db = try DatabaseManager.makeInMemory()
        let repo = TradeJournalRepository(db: db)
        let older = TradeJournalEntry(symbol: "2330", name: "台積電", entryPrice: 100,
                                       createdAt: Date(timeIntervalSince1970: 1_000))
        let newer = TradeJournalEntry(symbol: "AAPL", name: "Apple", entryPrice: 200,
                                       createdAt: Date(timeIntervalSince1970: 2_000))
        _ = try await repo.create(older)
        _ = try await repo.create(newer)

        let all = try await repo.findAllOrdered()
        XCTAssertEqual(all.map(\.symbol), ["AAPL", "2330"])
    }

    func test_close_writesPostExitFieldsAtomically() async throws {
        let db = try DatabaseManager.makeInMemory()
        let repo = TradeJournalRepository(db: db)
        let entry = TradeJournalEntry(symbol: "2330", name: "台積電", entryPrice: 100, stopLoss: 90, target1: 120)
        _ = try await repo.create(entry)

        let closed = try await repo.close(
            id: entry.id, result: .loss, followedPlan: false, emotion: .fear, lessonsLearned: "太早進場")

        XCTAssertEqual(closed?.result, .loss)
        XCTAssertEqual(closed?.followedPlan, false)
        XCTAssertEqual(closed?.emotion, .fear)
        XCTAssertNotNil(closed?.closedAt)

        // Persisted, not just returned in-memory.
        let reloaded = try await repo.findById(entry.id)
        XCTAssertEqual(reloaded?.result, .loss)
        XCTAssertTrue(reloaded?.isClosed ?? false)
    }

    func test_close_unknownId_returnsNil() async throws {
        let db = try DatabaseManager.makeInMemory()
        let repo = TradeJournalRepository(db: db)
        let result = try await repo.close(
            id: "missing", result: .breakeven, followedPlan: true, emotion: nil, lessonsLearned: nil)
        XCTAssertNil(result)
    }
}
