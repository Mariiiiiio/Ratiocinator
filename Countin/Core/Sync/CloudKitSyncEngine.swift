import CloudKit
import Foundation
@preconcurrency import GRDB

/// Top-level orchestrator for bi-directional CloudKit sync.
///
/// Responsibilities:
///   - Bootstrap on sign-in: ensure custom zone exists, register silent-push subscription
///   - Push: drain `SyncQueue` to the user's Private DB
///   - Pull: fetch zone changes via `CKFetchRecordZoneChangesOperation`, merge into GRDB
///   - Handle silent pushes from `AppDelegate.didReceiveRemoteNotification`
///
/// Conflict policy: last-write-wins by record (CloudKit's `recordChangeTag` provides
/// optimistic concurrency; on mismatch we accept the server version).
@MainActor
final class CloudKitSyncEngine {

    static let shared = CloudKitSyncEngine()

    // MARK: - Configuration

    static let containerID = "iCloud.com.countin.app"
    static let zoneName = "CountinZone"

    private let container: CKContainer
    private let database: CKDatabase
    private let zoneID: CKRecordZone.ID
    private let subscriptions: CloudKitSubscriptionManager
    private let tokenStore = SyncTokenStore.shared
    private let queue = SyncQueue()
    private let publisher = SyncStatusPublisher.shared
    private let dbManager = DatabaseManager.shared
    private let zoneCreatedKey = "com.countin.sync.zoneCreated"

    private init() {
        let container = CKContainer(identifier: Self.containerID)
        self.container = container
        self.database = container.privateCloudDatabase
        self.zoneID = CKRecordZone.ID(zoneName: Self.zoneName, ownerName: CKCurrentUserDefaultName)
        self.subscriptions = CloudKitSubscriptionManager(database: database)
    }

    // MARK: - Bootstrap

    /// First-time setup after sign-in: ensure the custom zone exists, register
    /// silent-push subscription, perform an initial pull. Idempotent.
    func bootstrap() async {
        publisher.beginSync()
        do {
            try await ensureZone()
            try await subscriptions.registerIfNeeded()
            try await pull()
            try await drainQueue()
            publisher.completeSync()
        } catch {
            AppLogger.app.error("CloudKit bootstrap failed: \(error.localizedDescription)")
            publisher.failSync(error.localizedDescription)
        }
    }

    // MARK: - Push

    /// Mark a row as pending and enqueue for upload. Repository helpers call this.
    func enqueueUpsert(recordType: SyncQueueItem.RecordType, rowId: String, table: String) async {
        do {
            try await dbManager.pool.write { db in
                try db.execute(
                    sql: "UPDATE \(table) SET syncStatus = 'pendingPush' WHERE id = ?",
                    arguments: [rowId]
                )
            }
            try await queue.enqueueUpsert(recordType: recordType, rowId: rowId)
            publisher.setPendingCount((try? await queue.count()) ?? 0)
        } catch {
            AppLogger.app.error("Failed to enqueue upsert: \(error.localizedDescription)")
        }
    }

    func enqueueDelete(recordType: SyncQueueItem.RecordType, rowId: String) async {
        do {
            try await queue.enqueueDelete(recordType: recordType, rowId: rowId)
            publisher.setPendingCount((try? await queue.count()) ?? 0)
        } catch {
            AppLogger.app.error("Failed to enqueue delete: \(error.localizedDescription)")
        }
    }

    /// Drain the queue. Best-effort: failures get retried on next sync trigger.
    func drainQueue() async throws {
        let items = try await queue.pending(limit: 200)
        guard !items.isEmpty else { return }

        var recordsToSave: [CKRecord] = []
        var recordIDsToDelete: [CKRecord.ID] = []
        var processedItemIDs: [String] = []

        for item in items {
            do {
                switch item.operation {
                case .upsert:
                    if let record = try await buildRecord(for: item) {
                        recordsToSave.append(record)
                        processedItemIDs.append(item.id)
                    }
                case .delete:
                    recordIDsToDelete.append(CKRecord.ID(recordName: item.rowId, zoneID: zoneID))
                    processedItemIDs.append(item.id)
                }
            } catch {
                try? await queue.recordFailure(id: item.id, error: error.localizedDescription)
            }
        }

        if recordsToSave.isEmpty && recordIDsToDelete.isEmpty { return }

        try await modifyRecords(save: recordsToSave, delete: recordIDsToDelete)

        // Mark synced, persist record metadata, dequeue
        for record in recordsToSave {
            try await persistSyncedMetadata(record: record)
        }
        for id in processedItemIDs {
            try await queue.remove(id: id)
        }
        publisher.setPendingCount((try? await queue.count()) ?? 0)
    }

    // MARK: - Pull

    func pull() async throws {
        let token = tokenStore.token(forZone: zoneID)
        let config = CKFetchRecordZoneChangesOperation.ZoneConfiguration()
        config.previousServerChangeToken = token

        var changedRecords: [CKRecord] = []
        var deletedRecordIDs: [CKRecord.ID] = []
        var newToken: CKServerChangeToken?

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let op = CKFetchRecordZoneChangesOperation(
                recordZoneIDs: [zoneID],
                configurationsByRecordZoneID: [zoneID: config]
            )
            op.recordWasChangedBlock = { _, result in
                if case .success(let record) = result {
                    changedRecords.append(record)
                }
            }
            op.recordWithIDWasDeletedBlock = { id, _ in
                deletedRecordIDs.append(id)
            }
            op.recordZoneFetchResultBlock = { _, result in
                if case .success(let r) = result {
                    newToken = r.serverChangeToken
                }
            }
            op.fetchRecordZoneChangesResultBlock = { result in
                switch result {
                case .success: continuation.resume()
                case .failure(let error): continuation.resume(throwing: error)
                }
            }
            self.database.add(op)
        }

        try await applyRemoteChanges(changedRecords: changedRecords, deletedIDs: deletedRecordIDs)
        if let newToken {
            tokenStore.setToken(newToken, forZone: zoneID)
        }
    }

    // MARK: - Silent push handler

    func handleSilentPush(_ userInfo: [AnyHashable: Any]) async {
        do {
            try await pull()
            try await drainQueue()
        } catch {
            AppLogger.app.error("Silent-push sync failed: \(error.localizedDescription)")
        }
    }

    // MARK: - Sign-out / wipe

    /// Resets local sync metadata (tokens, subscription flag). Use on sign-out.
    /// Does NOT delete CloudKit data — that's a separate explicit "delete account" flow.
    func resetLocalSyncState() async {
        tokenStore.reset()
        try? await subscriptions.unregister()
    }

    // MARK: - Private

    private func ensureZone() async throws {
        if UserDefaults.standard.bool(forKey: zoneCreatedKey) { return }

        let zone = CKRecordZone(zoneID: zoneID)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let op = CKModifyRecordZonesOperation(recordZonesToSave: [zone], recordZoneIDsToDelete: nil)
            op.modifyRecordZonesResultBlock = { result in
                switch result {
                case .success:
                    UserDefaults.standard.set(true, forKey: self.zoneCreatedKey)
                    continuation.resume()
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
            self.database.add(op)
        }
    }

    private func buildRecord(for item: SyncQueueItem) async throws -> CKRecord? {
        switch item.recordType {
        case .transaction:
            let row: DBTransaction? = try await dbManager.pool.read { db in
                try DBTransaction.fetchOne(db, key: item.rowId)
            }
            guard let row else { return nil }
            let existingID: CKRecord.ID? = try await loadExistingRecordID(table: "transactions", rowId: item.rowId)
            return row.toCKRecord(in: zoneID, existingRecordID: existingID)
        case .category:
            let row: Category? = try await dbManager.pool.read { db in
                try Category.fetchOne(db, key: item.rowId)
            }
            guard let row else { return nil }
            let existingID: CKRecord.ID? = try await loadExistingRecordID(table: "categories", rowId: item.rowId)
            return row.toCKRecord(in: zoneID, existingRecordID: existingID)
        case .budget:
            let row: Budget? = try await dbManager.pool.read { db in
                try Budget.fetchOne(db, key: item.rowId)
            }
            guard let row else { return nil }
            let existingID: CKRecord.ID? = try await loadExistingRecordID(table: "budgets", rowId: item.rowId)
            return row.toCKRecord(in: zoneID, existingRecordID: existingID)
        case .subscription:
            let row: Subscription? = try await dbManager.pool.read { db in
                try Subscription.fetchOne(db, key: item.rowId)
            }
            guard let row else { return nil }
            let existingID: CKRecord.ID? = try await loadExistingRecordID(table: "subscriptions", rowId: item.rowId)
            return row.toCKRecord(in: zoneID, existingRecordID: existingID)
        case .account, .card:
            // Account/Card mappers wired in Phase 3 once manual UI populates them.
            return nil
        }
    }

    private func loadExistingRecordID(table: String, rowId: String) async throws -> CKRecord.ID? {
        let recordName: String? = try await dbManager.pool.read { db in
            try String.fetchOne(
                db,
                sql: "SELECT cloudKitRecordID FROM \(table) WHERE id = ?",
                arguments: [rowId]
            )
        }
        guard let recordName, !recordName.isEmpty else { return nil }
        return CKRecord.ID(recordName: recordName, zoneID: zoneID)
    }

    private func modifyRecords(save: [CKRecord], delete: [CKRecord.ID]) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let op = CKModifyRecordsOperation(recordsToSave: save, recordIDsToDelete: delete)
            op.savePolicy = .changedKeys  // last-write-wins on conflict
            op.modifyRecordsResultBlock = { result in
                switch result {
                case .success: continuation.resume()
                case .failure(let error): continuation.resume(throwing: error)
                }
            }
            self.database.add(op)
        }
    }

    private func persistSyncedMetadata(record: CKRecord) async throws {
        let table = tableName(for: record.recordType)
        guard let table else { return }
        try await dbManager.pool.write { db in
            try db.execute(
                sql: """
                    UPDATE \(table)
                    SET syncStatus = 'synced',
                        cloudKitRecordID = ?,
                        cloudKitChangeTag = ?,
                        lastSyncedAt = ?
                    WHERE id = ?
                """,
                arguments: [
                    record.recordID.recordName,
                    record.recordChangeTag,
                    Date(),
                    record.recordID.recordName
                ]
            )
        }
    }

    private func applyRemoteChanges(changedRecords: [CKRecord], deletedIDs: [CKRecord.ID]) async throws {
        for record in changedRecords {
            do {
                switch record.recordType {
                case CKRecordType.transaction:
                    let model = try DBTransaction.fromCKRecord(record)
                    try await upsert(model, table: "transactions", changeTag: record.recordChangeTag)
                case CKRecordType.category:
                    let model = try Category.fromCKRecord(record)
                    try await upsert(model, table: "categories", changeTag: record.recordChangeTag)
                case CKRecordType.budget:
                    let model = try Budget.fromCKRecord(record)
                    try await upsert(model, table: "budgets", changeTag: record.recordChangeTag)
                case CKRecordType.subscription:
                    let model = try Subscription.fromCKRecord(record)
                    try await upsert(model, table: "subscriptions", changeTag: record.recordChangeTag)
                default:
                    AppLogger.app.warning("Unknown CK record type: \(record.recordType)")
                }
            } catch {
                AppLogger.app.error("Failed to apply remote change for \(record.recordID.recordName): \(error.localizedDescription)")
            }
        }

        for recordID in deletedIDs {
            // We don't know the table from a recordID alone — try each.
            try await deleteIfExists(rowId: recordID.recordName)
        }
    }

    private func upsert<T: PersistableRecord & Sendable>(_ model: T, table: String, changeTag: String?) async throws {
        try await dbManager.pool.write { db in
            try model.save(db)
            try db.execute(
                sql: """
                    UPDATE \(table)
                    SET syncStatus = 'synced',
                        cloudKitRecordID = id,
                        cloudKitChangeTag = ?,
                        lastSyncedAt = ?
                """,
                arguments: [changeTag, Date()]
            )
        }
    }

    private func deleteIfExists(rowId: String) async throws {
        try await dbManager.pool.write { db in
            for table in ["transactions", "categories", "accounts", "cards", "budgets", "subscriptions"] {
                try db.execute(
                    sql: "DELETE FROM \(table) WHERE id = ?",
                    arguments: [rowId]
                )
            }
        }
    }

    private func tableName(for recordType: String) -> String? {
        switch recordType {
        case CKRecordType.transaction:  return "transactions"
        case CKRecordType.category:     return "categories"
        case CKRecordType.account:      return "accounts"
        case CKRecordType.card:         return "cards"
        case CKRecordType.budget:       return "budgets"
        case CKRecordType.subscription: return "subscriptions"
        default:                        return nil
        }
    }
}
