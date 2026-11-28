import Foundation

final class FixedIncomeService: @unchecked Sendable {
    static let shared = FixedIncomeService()

    private let repo: FixedIncomeRepository
    private let catRepo: CategoryRepository

    init(
        repo: FixedIncomeRepository = FixedIncomeRepository(),
        catRepo: CategoryRepository = CategoryRepository()
    ) {
        self.repo = repo
        self.catRepo = catRepo
    }

    struct ActiveFixedIncome: Identifiable, Sendable {
        let income: FixedIncome
        let category: Category?
        let nextPostingDate: Date?

        var id: String { income.id }

        var daysUntilPosting: Int? {
            guard let nextPostingDate else { return nil }
            let cal = Calendar.current
            return cal.dateComponents(
                [.day],
                from: cal.startOfDay(for: Date()),
                to: cal.startOfDay(for: nextPostingDate)
            ).day
        }
    }

    func activeIncomes() async throws -> [ActiveFixedIncome] {
        let incomes = try await repo.findActive()
        guard !incomes.isEmpty else { return [] }
        let cats = try await catRepo.findOrdered()
        let catMap = Dictionary(uniqueKeysWithValues: cats.map { ($0.id, $0) })
        let now = Date()
        return incomes
            .map { income in
                ActiveFixedIncome(
                    income: income,
                    category: income.categoryId.flatMap { catMap[$0] },
                    nextPostingDate: income.nextPostingDate(after: now)
                )
            }
            .sorted { lhs, rhs in
                switch (lhs.nextPostingDate, rhs.nextPostingDate) {
                case (let l?, let r?): return l < r
                case (_?, nil):        return true
                case (nil, _?):        return false
                default:               return lhs.income.name < rhs.income.name
                }
            }
    }

    func allIncomes() async throws -> [ActiveFixedIncome] {
        let incomes = try await repo.findAll()
        guard !incomes.isEmpty else { return [] }
        let cats = try await catRepo.findOrdered()
        let catMap = Dictionary(uniqueKeysWithValues: cats.map { ($0.id, $0) })
        let now = Date()
        return incomes.map { income in
            ActiveFixedIncome(
                income: income,
                category: income.categoryId.flatMap { catMap[$0] },
                nextPostingDate: income.nextPostingDate(after: now)
            )
        }
    }

    func currentMonthlyTotal() async throws -> Double {
        let incomes = try await repo.findActive()
        return incomes.reduce(0) { $0 + $1.amount }
    }

    /// Catches up active fixed incomes whose payday has arrived. Idempotent:
    /// each monthly posting is logged at most once via `lastPostedAt`.
    func processPostings(now: Date = Date()) async {
        let incomes: [FixedIncome]
        do {
            incomes = try await repo.findActive()
        } catch {
            AppLogger.app.error("processFixedIncomePostings: load failed: \(error.localizedDescription)")
            return
        }

        let txRepo = TransactionRepository()
        for income in incomes {
            await processPosting(for: income, now: now, txRepo: txRepo)
        }
    }

    private func processPosting(
        for income: FixedIncome,
        now: Date,
        txRepo: TransactionRepository
    ) async {
        var checkpoint = income.lastPostedAt ?? income.startedAt
        var newCheckpoint: Date?
        var postedCount = 0

        if income.lastPostedAt == nil,
           let scheduledPosting = income.postingDateInCurrentMonthIfDayHasArrived(on: now) {
            let transactionDate = scheduledPosting > now ? now : scheduledPosting
            guard await logPosting(
                income,
                transactionDate: transactionDate,
                checkpointDate: scheduledPosting,
                txRepo: txRepo
            ) else { return }
            checkpoint = scheduledPosting
            newCheckpoint = scheduledPosting
            postedCount += 1
        }

        for _ in 0..<24 {
            guard let nextPosting = income.nextPostingDate(after: checkpoint),
                  nextPosting <= now else {
                break
            }

            guard nextPosting >= income.startedAt else {
                checkpoint = nextPosting
                continue
            }

            if let endedAt = income.endedAt, nextPosting > endedAt {
                break
            }

            guard await logPosting(
                income,
                transactionDate: nextPosting,
                checkpointDate: nextPosting,
                txRepo: txRepo
            ) else { return }
            checkpoint = nextPosting
            newCheckpoint = nextPosting
            postedCount += 1
        }

        if let newCheckpoint {
            do {
                try await repo.markPosted(id: income.id, lastPostedAt: newCheckpoint)
                AppLogger.app.info("processFixedIncomePostings: logged \(postedCount) income rows for \(income.name)")
            } catch {
                AppLogger.app.error("processFixedIncomePostings: checkpoint failed for \(income.name): \(error.localizedDescription)")
            }
        }
    }

    private func logPosting(
        _ income: FixedIncome,
        transactionDate: Date,
        checkpointDate: Date,
        txRepo: TransactionRepository
    ) async -> Bool {
        do {
            let tx = DBTransaction(
                categoryId: income.categoryId,
                type: .income,
                amount: income.amount,
                currency: income.currency,
                direction: .credit,
                merchantName: income.name,
                description: "固定收入",
                transactionDate: transactionDate,
                isConfirmed: true,
                confidenceScore: 1.0,
                parsingTier: .manual,
                contentHash: "fixedIncome:\(income.id):\(Int(checkpointDate.timeIntervalSince1970))"
            )
            _ = try await txRepo.create(tx)
            return true
        } catch {
            AppLogger.app.error("processFixedIncomePostings: failed to log \(income.name): \(error.localizedDescription)")
            return false
        }
    }
}
