import XCTest
@testable import Countin

final class LoanServiceTests: XCTestCase {

    func test_totals_splitReceivableAndPayable() async throws {
        let db = try DatabaseManager.makeInMemory()

        try await db.write { db in
            try Loan(kind: .lend, counterparty: "Alex", principal: 1_000).insert(db)
            try Loan(kind: .lend, counterparty: "Bea", principal: 500).insert(db)
            try Loan(kind: .borrow, counterparty: "Cal", principal: 400).insert(db)
            // Settled loans must not count toward outstanding totals.
            try Loan(kind: .lend, counterparty: "Dan", principal: 9_999,
                     outstandingAmount: 0, status: .settled).insert(db)
        }

        let totals = try await LoanRepository(db: db).totals()
        XCTAssertEqual(totals.receivable, 1_500)
        XCTAssertEqual(totals.payable, 400)
    }

    func test_applyingRepayment_partial_keepsOutstanding() {
        let loan = Loan(kind: .lend, counterparty: "Alex", principal: 1_000)
        let after = loan.applyingRepayment(300)
        XCTAssertEqual(after.outstandingAmount, 700)
        XCTAssertEqual(after.status, .outstanding)
    }

    func test_applyingRepayment_full_settles() {
        let loan = Loan(kind: .borrow, counterparty: "Cal", principal: 1_000)
        let after = loan.applyingRepayment(1_000)
        XCTAssertEqual(after.outstandingAmount, 0)
        XCTAssertEqual(after.status, .settled)
    }

    func test_applyingRepayment_overpayment_floorsAtZeroAndSettles() {
        let loan = Loan(kind: .lend, counterparty: "Alex", principal: 1_000)
        let after = loan.applyingRepayment(1_200)
        XCTAssertEqual(after.outstandingAmount, 0)
        XCTAssertEqual(after.status, .settled)
    }
}
