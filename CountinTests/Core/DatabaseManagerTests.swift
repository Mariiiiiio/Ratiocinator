import XCTest
import GRDB
@testable import Countin

final class DatabaseManagerTests: XCTestCase {

    func test_inMemoryDatabase_createsAllTables() throws {
        let db = try DatabaseManager.makeInMemory()
        let tables = try db.pool.read { db in
            try String.fetchAll(db, sql: "SELECT name FROM sqlite_master WHERE type='table' ORDER BY name")
        }
        let expected = [
            "accounts",
            "budgets",
            "cards",
            "categories",
            "dailySnapshots",
            "subscriptions",
            "syncQueue",
            "transactions"
        ]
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

    func test_manualSchema_hasBudgetAndSubscriptionColumns() async throws {
        let db = try DatabaseManager.makeInMemory()

        let budgetColumns = try await db.read { db in
            try String.fetchAll(db, sql: "SELECT name FROM pragma_table_info('budgets')")
        }
        let subscriptionColumns = try await db.read { db in
            try String.fetchAll(db, sql: "SELECT name FROM pragma_table_info('subscriptions')")
        }

        XCTAssertTrue(budgetColumns.contains("resetDayOfMonth"))
        XCTAssertTrue(budgetColumns.contains("syncStatus"))
        XCTAssertTrue(subscriptionColumns.contains("lastBilledAt"))
        XCTAssertTrue(subscriptionColumns.contains("billingDay"))
    }
}
