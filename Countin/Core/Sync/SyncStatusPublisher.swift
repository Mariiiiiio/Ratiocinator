import Foundation
import Observation

/// SwiftUI-observable view of the CloudKit sync engine's state. Use as
/// `SyncStatusPublisher.shared` from views; the engine writes here.
@Observable
@MainActor
final class SyncStatusPublisher {

    enum State: Sendable, Equatable {
        case idle
        case syncing
        case error(message: String)

        var isSyncing: Bool {
            if case .syncing = self { return true }
            return false
        }

        var displayText: String {
            switch self {
            case .idle:           return "已是最新"
            case .syncing:        return "同步中…"
            case .error(let msg): return "同步失敗：\(msg)"
            }
        }
    }

    static let shared = SyncStatusPublisher()

    var state: State = .idle
    var lastSyncDate: Date?
    var pendingChangeCount: Int = 0

    private init() {}

    func beginSync() {
        state = .syncing
    }

    func completeSync() {
        state = .idle
        lastSyncDate = Date()
    }

    func failSync(_ message: String) {
        state = .error(message: message)
    }

    func setPendingCount(_ count: Int) {
        pendingChangeCount = count
    }
}
