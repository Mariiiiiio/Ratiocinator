import Foundation
import Observation

@Observable
final class AppState {
    // MARK: - Authentication
    var isAuthenticated: Bool = false
    var currentUserEmail: String = ""

    // MARK: - Sync Status
    var syncState: SyncState = .idle
    var lastSyncDate: Date?
    var pendingReviewCount: Int = 0

    // MARK: - Navigation
    var selectedTab: Tab = .dashboard

    // MARK: - Enums
    enum Tab: Int {
        case dashboard = 0
        case transactions = 1
        case reviewQueue = 2
        case settings = 3
    }

    enum SyncState: Equatable {
        case idle
        case syncing(progress: Double)
        case completed(newItems: Int)
        case failed(message: String)

        var displayText: String {
            switch self {
            case .idle: return ""
            case .syncing: return "同步中..."
            case .completed(let n):
                return n > 0 ? "已同步 \(n) 筆新交易" : "已是最新"
            case .failed(let msg): return "同步失敗：\(msg)"
            }
        }

        var isLoading: Bool {
            if case .syncing = self { return true }
            return false
        }
    }
}

// MARK: - Notification Names
extension Notification.Name {
    static let oauthCallbackReceived = Notification.Name("oauthCallbackReceived")
    static let syncCompleted = Notification.Name("syncCompleted")
    static let reviewQueueUpdated = Notification.Name("reviewQueueUpdated")
}
