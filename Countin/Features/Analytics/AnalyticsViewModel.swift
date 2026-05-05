import Foundation
import Observation

@Observable
@MainActor
final class AnalyticsViewModel {
    var range: AnalyticsTimeRange = .thisMonth
    var total: Double = 0
    var delta: AnalyticsService.SpendingDelta?
    var breakdown: [AnalyticsService.CategoryTotal] = []
    var daily: [AnalyticsService.DailyTotal] = []
    var topMerchants: [AnalyticsService.MerchantTotal] = []
    var isLoading = false
    var error: String?

    private let svc = AnalyticsService.shared

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            async let totalTask    = svc.totalSpending(in: range)
            async let breakdownTask = svc.breakdownByCategory(in: range)
            async let dailyTask    = svc.dailySpending(in: range)
            async let merchantsTask = svc.topMerchants(in: range, limit: 10)
            async let deltaTask    = svc.compareToPrevious(in: range)

            (total, breakdown, daily, topMerchants, delta) = try await
                (totalTask, breakdownTask, dailyTask, merchantsTask, deltaTask)
        } catch {
            self.error = error.localizedDescription
        }
    }
}
