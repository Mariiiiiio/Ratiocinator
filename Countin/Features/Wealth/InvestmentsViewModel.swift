import Foundation
import Observation

@Observable
@MainActor
final class InvestmentsViewModel {
    var summaries: [InvestmentService.HoldingSummary] = []
    var totals = InvestmentService.PortfolioTotals()
    var isLoading = false
    var error: String?

    private let service = InvestmentService.shared

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let loaded = try await service.holdingsWithStats()
            summaries = loaded
            totals = service.totals(loaded)
        } catch {
            self.error = error.localizedDescription
        }
    }
}
