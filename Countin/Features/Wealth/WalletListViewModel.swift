import Foundation
import Observation

@Observable
@MainActor
final class WalletListViewModel {
    var accounts: [Account] = []
    var totalAssets: Double = 0
    var isLoading = false
    var error: String?

    private let repo = AccountRepository()

    /// Accounts grouped by type, in `AccountType.allCases` order, skipping
    /// empty groups.
    var byType: [(type: AccountType, accounts: [Account])] {
        AccountType.allCases.compactMap { type in
            let items = accounts.filter { $0.accountType == type }
            return items.isEmpty ? nil : (type, items)
        }
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            async let all = repo.findAll()
            async let total = repo.totalAssets()
            (accounts, totalAssets) = try await (all, total)
        } catch {
            self.error = error.localizedDescription
        }
    }

    func delete(id: String) async {
        do {
            try await repo.delete(id)
            await load()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
