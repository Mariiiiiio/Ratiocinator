import Foundation
import Observation

@Observable
@MainActor
final class AnalyticsViewModel {
    var range: AnalyticsTimeRange = .thisMonth
    var scope: AnalyticsService.Scope = .expense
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
    private var loadGeneration = 0

    func load() async {
        isLoading = true
        defer { isLoading = false }
        // GRDB 6's async reads ignore Task cancellation, so a load "cancelled"
        // by .task(id:) still completes and would write stale results over the
        // newer range's data (out-of-order array swaps under the charts are
        // the rapid-switching crash recipe). Only the newest load may publish.
        loadGeneration += 1
        let generation = loadGeneration
        do {
            async let totalTask    = svc.totalSpending(in: range, scope: scope)
            async let breakdownTask = svc.breakdownByCategory(in: range, scope: scope)
            async let dailyTask    = svc.dailySpending(in: range, scope: scope)
            async let merchantsTask = svc.topMerchants(in: range, limit: 10, scope: scope)
            async let deltaTask    = svc.compareToPrevious(in: range, scope: scope)
            async let previewTask  = reportService.previewCurrentMonth()
            async let reportTask   = reportRepo.latest()

            let results = try await (totalTask, breakdownTask, dailyTask, merchantsTask, deltaTask)
            let preview = try await previewTask
            let report = try await reportTask

            guard generation == loadGeneration else { return }
            (total, breakdown, daily, topMerchants, delta) = results
            currentMonthPreview = preview
            latestMonthlyReport = report
        } catch {
            guard generation == loadGeneration else { return }
            self.error = error.localizedDescription
        }
    }
}
