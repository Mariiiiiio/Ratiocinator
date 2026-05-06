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
}
