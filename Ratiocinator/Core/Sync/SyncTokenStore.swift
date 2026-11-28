import CloudKit
import Foundation

/// Persists the per-zone `CKServerChangeToken` that drives delta-sync.
///
/// CloudKit's change-token API: pass last-known token in
/// `CKFetchRecordZoneChangesOperation`; server returns only records changed since.
/// Persist the new token after a successful pull. Reset to nil to force a full re-fetch
/// (used after sign-out or "clear local data & re-sync").
final class SyncTokenStore: @unchecked Sendable {

    static let shared = SyncTokenStore()

    private let defaults = UserDefaults.standard
    private let prefix = "com.ratiocinator.sync.changeToken."

    private init() {}

    func token(forZone zoneID: CKRecordZone.ID) -> CKServerChangeToken? {
        let key = prefix + zoneID.zoneName
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? NSKeyedUnarchiver.unarchivedObject(
            ofClass: CKServerChangeToken.self,
            from: data
        )
    }

    func setToken(_ token: CKServerChangeToken?, forZone zoneID: CKRecordZone.ID) {
        let key = prefix + zoneID.zoneName
        guard let token else {
            defaults.removeObject(forKey: key)
            return
        }
        do {
            let data = try NSKeyedArchiver.archivedData(
                withRootObject: token,
                requiringSecureCoding: true
            )
            defaults.set(data, forKey: key)
        } catch {
            AppLogger.app.error("Failed to archive CKServerChangeToken: \(error.localizedDescription)")
        }
    }

    func reset() {
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix(prefix) {
            defaults.removeObject(forKey: key)
        }
    }
}
