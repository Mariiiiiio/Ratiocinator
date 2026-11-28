import Foundation
import Observation

@Observable
@MainActor
final class BudgetListViewModel {
    var progresses: [BudgetService.BudgetProgress] = []
    var isLoading = false
    var error: String?

    private let svc = BudgetService.shared
    private let repo = BudgetRepository()

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            #if DEBUG
            await svc.debugDumpTransactions()
            #endif
            progresses = try await svc.currentMonthProgress()
        } catch {
            self.error = error.localizedDescription
        }
    }

    func delete(id: String) async {
        do {
            try await repo.delete(id)
            progresses.removeAll { $0.id == id }
        } catch {
            self.error = error.localizedDescription
        }
    }
}
