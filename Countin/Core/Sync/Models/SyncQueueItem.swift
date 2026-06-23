import Foundation
@preconcurrency import GRDB

/// Persistent queue entry for a pending CloudKit push. Drained by `SyncQueue`
/// when the network is reachable and the user is signed in.
struct SyncQueueItem: Codable, FetchableRecord, PersistableRecord, Identifiable, Sendable {
    static let databaseTableName = "syncQueue"

    enum RecordType: String, Codable, Sendable {
        case transaction
        case category
        case account
        case card
        case budget
        case subscription
        case fixedIncome
        case loan
    }

    enum Operation: String, Codable, Sendable {
        case upsert
        case delete
    }

    var id: String
    var recordType: RecordType
    var rowId: String
    var operation: Operation
    var payload: Data?
    var createdAt: Date
    var retryCount: Int
    var lastError: String?

    init(
        id: String = UUID().uuidString,
        recordType: RecordType,
        rowId: String,
        operation: Operation,
        payload: Data? = nil
    ) {
        self.id = id
        self.recordType = recordType
        self.rowId = rowId
        self.operation = operation
        self.payload = payload
        self.createdAt = Date()
        self.retryCount = 0
        self.lastError = nil
    }
}
