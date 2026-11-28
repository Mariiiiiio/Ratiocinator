import CloudKit
import Foundation

/// A model that can be projected to and reconstructed from a CloudKit `CKRecord`.
///
/// One conforming type per synced table. The mapper pattern keeps CloudKit-specific
/// concerns (record types, field naming, CKAsset handling) out of the domain models.
protocol SyncableRecord: Sendable {
    /// CloudKit record type name (e.g. "Transaction"). Conventionally PascalCase.
    static var ckRecordType: String { get }

    /// The `id` column on the GRDB row — stable across devices.
    var rowID: String { get }

    /// Build a `CKRecord` from this model. If `recordID` is provided (from a previous
    /// sync), the record updates that server-side row; otherwise a new one is created.
    func toCKRecord(in zoneID: CKRecordZone.ID, existingRecordID: CKRecord.ID?) -> CKRecord

    /// Reconstruct this model from a fetched CKRecord. Throws if required fields are missing.
    static func fromCKRecord(_ record: CKRecord) throws -> Self
}
