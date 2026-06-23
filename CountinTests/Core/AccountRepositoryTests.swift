import XCTest
@testable import Countin

final class AccountRepositoryTests: XCTestCase {

    // Proves the v15 migration dropped the broken userId→users FK: inserts now succeed.
    func test_insertAndQuery_activeAccountsAndTotal() async throws {
        let db = try DatabaseManager.makeInMemory()

        try await db.write { db in
            try Account(bankName: "現金", accountType: .cash, currentBalance: 1_000).insert(db)
            try Account(bankName: "玉山", accountType: .checking, currentBalance: 5_000).insert(db)
            var inactive = Account(bankName: "舊帳戶", accountType: .savings, currentBalance: 9_999)
            inactive.isActive = false
            try inactive.insert(db)
        }

        let repo = AccountRepository(db: db)
        let active = try await repo.findActive()
        XCTAssertEqual(active.count, 2)
        // totalAssets counts only active accounts.
        let total = try await repo.totalAssets()
        XCTAssertEqual(total, 6_000)
    }
}
