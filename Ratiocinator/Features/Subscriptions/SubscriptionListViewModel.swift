import Foundation
import Observation

@Observable
@MainActor
final class SubscriptionListViewModel {
    var subscriptions: [SubscriptionService.ActiveSubscription] = []
    var monthlyTotal: Double = 0
    var isLoading = false
    var error: String?

    private let svc = SubscriptionService.shared
    private let repo = SubscriptionRepository()

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            async let allTask = svc.allSubscriptions()
            async let totalTask = svc.currentMonthlyTotal()
            (subscriptions, monthlyTotal) = try await (allTask, totalTask)
        } catch {
            self.error = error.localizedDescription
        }
    }

    func delete(id: String) async {
        do {
            try await repo.delete(id)
            subscriptions.removeAll { $0.id == id }
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Convenience: active subscriptions grouped by week-of-billing for the
    /// list header — keeps "this week" / "this month" / "later" sections.
    var activeOnly: [SubscriptionService.ActiveSubscription] {
        subscriptions.filter { $0.subscription.status == .active }
    }

    var inactiveOnly: [SubscriptionService.ActiveSubscription] {
        subscriptions.filter { $0.subscription.status != .active }
    }
}
