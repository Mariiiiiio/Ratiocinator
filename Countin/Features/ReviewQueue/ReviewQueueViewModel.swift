import Foundation
import Observation

@Observable
@MainActor
final class ReviewQueueViewModel {
    var items: [ReviewQueueItem] = []
    var isLoading = false
    var successMessage: String?

    private let reviewRepo = ReviewQueueRepository()
    private let transactionRepo = TransactionRepository()
    private let appState: AppState?

    init(appState: AppState? = nil) {
        self.appState = appState
    }

    func load() async {
        isLoading = true
        items = (try? await reviewRepo.findPending()) ?? []
        isLoading = false
    }

    func approve(_ item: ReviewQueueItem) async {
        do {
            // Confirm linked transaction
            if let txId = item.transactionId,
               var tx = try await transactionRepo.findById(txId) {
                tx.isConfirmed = true
                _ = try await transactionRepo.update(tx)
            }
            try await reviewRepo.approve(item.id)
            items.removeAll { $0.id == item.id }
            updateBadge()
            successMessage = "已確認"
        } catch {
            AppLogger.ui.error("ReviewQueue approve error: \(error)")
        }
    }

    func reject(_ item: ReviewQueueItem) async {
        do {
            // Delete linked transaction
            if let txId = item.transactionId {
                try await transactionRepo.delete(txId)
            }
            try await reviewRepo.reject(item.id)
            items.removeAll { $0.id == item.id }
            updateBadge()
            successMessage = "已忽略"
        } catch {
            AppLogger.ui.error("ReviewQueue reject error: \(error)")
        }
    }

    private func updateBadge() {
        Task {
            let count = (try? await reviewRepo.pendingCount()) ?? 0
            await MainActor.run {
                SyncStatusPublisher.shared.pendingReviewCount = count
            }
        }
    }
}
