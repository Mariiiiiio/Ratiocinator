import Foundation
import Observation

@Observable
@MainActor
final class InvestmentsViewModel {
    var summaries: [InvestmentService.HoldingSummary] = []
    var totals = InvestmentService.PortfolioTotals()
    var isLoading = false
    var isRefreshing = false
    var error: String?

    private let service = InvestmentService.shared

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let loaded = try await service.holdingsWithStats()
            summaries = loaded
            totals = await service.totalsInHomeCurrency(loaded)   // summary in home currency
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Fetch live prices for all holdings, then reload. Best-effort.
    func refresh() async {
        guard !summaries.isEmpty else { await load(); return }
        isRefreshing = true
        defer { isRefreshing = false }
        await service.refreshPrices()
        await load()
    }
}
