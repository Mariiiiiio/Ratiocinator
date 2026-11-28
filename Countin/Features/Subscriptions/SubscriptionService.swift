import Foundation

/// Aggregations + computed views for subscriptions: monthly equivalent total,
/// upcoming renewals, sorted active list.
final class SubscriptionService: @unchecked Sendable {

    static let shared = SubscriptionService()

    private let repo: SubscriptionRepository
    private let catRepo: CategoryRepository

    init(
        repo: SubscriptionRepository = SubscriptionRepository(),
        catRepo: CategoryRepository = CategoryRepository()
    ) {
        self.repo = repo
        self.catRepo = catRepo
    }

    struct ActiveSubscription: Identifiable, Sendable {
        let subscription: Subscription
        let category: Category?
        let nextBillingDate: Date?

        var id: String { subscription.id }

        /// Days until the next billing date. Returns nil if no upcoming charge.
        var daysUntilBilling: Int? {
            guard let next = nextBillingDate else { return nil }
            let cal = Calendar.current
            let components = cal.dateComponents([.day], from: cal.startOfDay(for: Date()),
                                                to: cal.startOfDay(for: next))
            return components.day
        }
    }

    /// Active subscriptions sorted by upcoming-billing-date ascending.
    func activeSubscriptions() async throws -> [ActiveSubscription] {
        let subs = try await repo.findActive()
        guard !subs.isEmpty else { return [] }
        let cats = try await catRepo.findOrdered()
        let catMap = Dictionary(uniqueKeysWithValues: cats.map { ($0.id, $0) })

        let now = Date()
        let result = subs.map { sub -> ActiveSubscription in
            ActiveSubscription(
                subscription: sub,
                category: sub.categoryId.flatMap { catMap[$0] },
                nextBillingDate: sub.nextBillingDate(after: now)
            )
        }

        return result.sorted { lhs, rhs in
            switch (lhs.nextBillingDate, rhs.nextBillingDate) {
            case (let l?, let r?): return l < r
            case (_?, nil):        return true
            case (nil, _?):        return false
            default:               return lhs.subscription.name < rhs.subscription.name
            }
        }
    }

    /// All subscriptions (active + paused + cancelled).
    func allSubscriptions() async throws -> [ActiveSubscription] {
        let subs = try await repo.findAll()
        guard !subs.isEmpty else { return [] }
        let cats = try await catRepo.findOrdered()
        let catMap = Dictionary(uniqueKeysWithValues: cats.map { ($0.id, $0) })
        let now = Date()
        return subs.map { sub in
            ActiveSubscription(
                subscription: sub,
                category: sub.categoryId.flatMap { catMap[$0] },
                nextBillingDate: sub.nextBillingDate(after: now)
            )
        }
    }

    /// Sum of monthly-equivalent costs across active subscriptions.
    func currentMonthlyTotal() async throws -> Double {
        let actives = try await repo.findActive()
        return actives.reduce(0) { $0 + $1.monthlyEquivalent }
    }

    // MARK: - Auto-billing → transactions

    /// Catches up any active subscriptions whose billing dates have passed
    /// since the last logged charge. Idempotent: each billing date is logged
    /// at most once thanks to the `lastBilledAt` checkpoint.
    ///
    /// Called on cold start (AppStartupService) and after subscription
    /// mutations. Capped at 24 iterations per subscription so a stale
    /// `startedAt` years in the past doesn't create thousands of rows.
    func processBillings(now: Date = Date()) async {
        let subs: [Subscription]
        do {
            subs = try await repo.findActive()
        } catch {
            AppLogger.app.error("processBillings: load failed: \(error.localizedDescription)")
            return
        }
        let txRepo = TransactionRepository()

        for sub in subs {
            await processBillingsForSubscription(sub, now: now, txRepo: txRepo)
        }
    }

    private func processBillingsForSubscription(
        _ sub: Subscription,
        now: Date,
        txRepo: TransactionRepository
    ) async {
        guard !sub.isInTrial else { return }

        var checkpoint = sub.lastBilledAt ?? sub.startedAt
        var newCheckpoint: Date?
        var loggedCount = 0

        if sub.lastBilledAt == nil,
           let scheduledBilling = sub.billingDateInCurrentMonthIfDayHasArrived(on: now) {
            let transactionDate = scheduledBilling > now ? now : scheduledBilling
            guard await logBilling(
                sub,
                transactionDate: transactionDate,
                checkpointDate: scheduledBilling,
                txRepo: txRepo
            ) else { return }
            checkpoint = scheduledBilling
            newCheckpoint = scheduledBilling
            loggedCount += 1
        }

        for _ in 0..<24 {
            guard let nextBilling = sub.nextBillingDate(after: checkpoint),
                  nextBilling <= now else {
                break
            }

            // Skip billing dates that pre-date when the user started tracking.
            // This protects against a user setting startedAt = a future date or
            // creating a subscription mid-cycle.
            guard nextBilling >= sub.startedAt else {
                checkpoint = nextBilling
                continue
            }

            guard await logBilling(
                sub,
                transactionDate: nextBilling,
                checkpointDate: nextBilling,
                txRepo: txRepo
            ) else { return }
            loggedCount += 1

            checkpoint = nextBilling
            newCheckpoint = nextBilling
        }

        // Persist the new checkpoint so we don't double-log.
        if let newCheckpoint {
            do {
                var updated = sub
                updated.lastBilledAt = newCheckpoint
                _ = try await repo.update(updated)
                AppLogger.app.info("processBillings: logged \(loggedCount) charges for \(sub.name); checkpoint → \(newCheckpoint)")
            } catch {
                AppLogger.app.error("processBillings: failed to persist checkpoint for \(sub.name): \(error.localizedDescription)")
            }
        }
    }

    private func logBilling(
        _ sub: Subscription,
        transactionDate: Date,
        checkpointDate: Date,
        txRepo: TransactionRepository
    ) async -> Bool {
        do {
            let tx = DBTransaction(
                categoryId: sub.categoryId,
                type: .expense,
                amount: sub.amount,
                currency: sub.currency,
                direction: .debit,
                merchantName: sub.name,
                description: "訂閱費",
                transactionDate: transactionDate,
                isConfirmed: true,
                confidenceScore: 1.0,
                parsingTier: .manual,
                contentHash: "subscription:\(sub.id):\(Int(checkpointDate.timeIntervalSince1970))"
            )
            _ = try await txRepo.create(tx)
            return true
        } catch {
            AppLogger.app.error("processBillings: failed to log \(sub.name) for \(transactionDate): \(error.localizedDescription)")
            return false
        }
    }
}
