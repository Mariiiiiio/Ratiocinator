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

    // 還款要留下歷史列（何時、還多少、備註），且與餘額同一交易寫入。
    func test_recordRepayment_writesHistoryRow() async throws {
        let db = try DatabaseManager.makeInMemory()
        let loan = Loan(kind: .lend, counterparty: "Alex", principal: 1_000)
        try await db.write { db in try loan.insert(db) }
        let service = LoanService(repo: LoanRepository(db: db))

        let when = Date(timeIntervalSince1970: 1_700_000_000)
        let updated = try await service.recordRepayment(
            loanId: loan.id, amount: 300, date: when, note: "先還一部分")

        XCTAssertEqual(updated?.outstandingAmount, 700)
        let history = try await service.repayments(loanId: loan.id)
        XCTAssertEqual(history.count, 1)
        XCTAssertEqual(history.first?.amount, 300)
        XCTAssertEqual(history.first?.repaymentDate.timeIntervalSince1970 ?? 0,
                       when.timeIntervalSince1970, accuracy: 1)
        XCTAssertEqual(history.first?.note, "先還一部分")
    }

    // 借還款刪除時,還款歷史要 cascade 一併清掉。
    func test_deleteLoan_cascadesRepayments() async throws {
        let db = try DatabaseManager.makeInMemory()
        let loan = Loan(kind: .borrow, counterparty: "Cal", principal: 500)
        try await db.write { db in try loan.insert(db) }
        let repo = LoanRepository(db: db)
        _ = try await repo.recordRepayment(loanId: loan.id, amount: 100, date: Date(), note: nil)

        try await repo.delete(loan.id)

        let remaining = try await repo.repayments(loanId: loan.id)
        XCTAssertTrue(remaining.isEmpty)
    }
}
