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
    var currentMonthPreview: MonthlyReportRecord?
    var latestMonthlyReport: MonthlyReportRecord?
    var isLoading = false
    var error: String?

    private let svc = AnalyticsService.shared
    private let reportService = MonthlyReportService.shared
    private let reportRepo = MonthlyReportRepository()

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            async let totalTask    = svc.totalSpending(in: range)
            async let breakdownTask = svc.breakdownByCategory(in: range)
            async let dailyTask    = svc.dailySpending(in: range)
            async let merchantsTask = svc.topMerchants(in: range, limit: 10)
            async let deltaTask    = svc.compareToPrevious(in: range)
            async let previewTask  = reportService.previewCurrentMonth()
            async let reportTask   = reportRepo.latest()

            (total, breakdown, daily, topMerchants, delta) = try await
                (totalTask, breakdownTask, dailyTask, merchantsTask, deltaTask)
            currentMonthPreview = try await previewTask
            latestMonthlyReport = try await reportTask
        } catch {
            self.error = error.localizedDescription
        }
    }
}
