import Foundation

/// Per-row sync state. Stored as a string column on every synced table.
///
/// Lifecycle:
///   `.local`        → row was created/updated; sync engine has not run yet
///   `.pendingPush`  → enqueued in `syncQueue`; awaiting CloudKit upload
///   `.synced`       → CloudKit upload succeeded; recordID + changeTag persisted
///   `.conflicted`   → server-side change tag mismatch; awaits manual or automatic resolution
enum SyncStatus: String, Sendable, Codable {
    case local
    case pendingPush
    case synced
    case conflicted
}
