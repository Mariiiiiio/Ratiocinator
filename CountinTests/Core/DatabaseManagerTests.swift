import XCTest
import GRDB
@testable import Countin

final class DatabaseManagerTests: XCTestCase {

    func test_inMemoryDatabase_createsAllTables() throws {
        let db = try DatabaseManager.makeInMemory()
        let tables = try db.pool.read { db in
            try String.fetchAll(db, sql: "SELECT name FROM sqlite_master WHERE type='table' ORDER BY name")
        }
        let expected = ["accounts", "cards", "categories", "dailySnapshots",
                        "parserTemplates", "reviewQueue", "syncJobs", "syncLogs",
                        "transactionEvents", "transactions", "users"]
        for table in expected {
            XCTAssertTrue(tables.contains(table), "Missing table: \(table)")
        }
    }

    func test_categorySeeding_populatesDefaultCategories() throws {
        let db = try DatabaseManager.makeInMemory()
        let count = try db.pool.read { db in
            try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM categories") ?? 0
        }
        XCTAssertGreaterThan(count, 5)
    }

    func test_userCRUD() async throws {
        let db = try DatabaseManager.makeInMemory()
        let repo = AccountRepository(db: db)

        var user = User(email: "test@example.com", displayName: "Test User")
        _ = try await db.write { db in try user.insert(db) }

        let fetched = try await db.read { db in
            try User.fetchOne(db, key: user.id)
        }
        XCTAssertNotNil(fetched)
        XCTAssertEqual(fetched?.email, "test@example.com")
    }
}
