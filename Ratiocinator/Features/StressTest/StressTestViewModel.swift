import Foundation
import Observation

@Observable
@MainActor
final class StressTestViewModel {
    var projection: CashFlowProjection?
    var assessment: StressAssessment?
    var testAmountText: String = ""
    var isLoading = false
    var error: String?

    private let service = CashFlowProjectionService.shared

    var testAmount: Double? {
        let v = Double(testAmountText.trimmingCharacters(in: .whitespaces))
        return (v ?? 0) > 0 ? v : nil
    }

    func load(emergencyFund: Double) async {
        isLoading = true
        defer { isLoading = false }
        do {
            projection = try await service.loadProjection()
            runTest(emergencyFund: emergencyFund)   // refresh if an amount is already entered
        } catch {
            self.error = error.localizedDescription
        }
    }

    func runTest(emergencyFund: Double) {
        guard let projection, let amount = testAmount else { assessment = nil; return }
        assessment = projection.assess(purchase: amount, emergencyFund: emergencyFund)
    }

    // 3 actionable outputs (no hypothetical purchase).
    func safeToSpend(emergencyFund: Double) -> Double { projection?.safeToSpend(emergencyFund: emergencyFund) ?? 0 }
    func firstShortfall(emergencyFund: Double) -> Date? { projection?.firstShortfall(emergencyFund: emergencyFund) }
}
