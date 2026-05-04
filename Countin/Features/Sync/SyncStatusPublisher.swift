import Foundation
import Observation

@Observable
@MainActor
final class SyncStatusPublisher {
    static let shared = SyncStatusPublisher()

    var state: SyncState = .idle
    var lastSyncDate: Date?
    var progress: Double = 0   // 0.0 – 1.0
    var pendingReviewCount: Int = 0

    private init() {}

    enum SyncState: Equatable {
        case idle
        case syncing
        case completed(newItems: Int)
        case failed(message: String)

        var isLoading: Bool {
            self == .syncing
        }

        var displayText: String {
            switch self {
            case .idle:                return "點此立即同步"
            case .syncing:             return "同步中..."
            case .completed(let n):    return n > 0 ? "已新增 \(n) 筆交易" : "已是最新"
            case .failed(let msg):     return "失敗：\(msg)"
            }
        }
    }

    func beginSync() {
        state = .syncing
        progress = 0
    }

    func updateProgress(_ value: Double) {
        progress = value
    }

    func completeSync(newItems: Int) {
        state = .completed(newItems: newItems)
        progress = 1.0
        lastSyncDate = Date()
    }

    func failSync(message: String) {
        state = .failed(message: message)
    }

    func reset() {
        state = .idle
        progress = 0
    }
}
