import Foundation
import GRDB

/// Daily automatic backup of the whole SQLite database into Documents/Backups,
/// visible in the Files app (UIFileSharingEnabled) — the free-tier answer to
/// "CloudKit is off, where's my backup?". One `VACUUM INTO` per day on
/// startup, newest 7 kept. Restoring = copying a backup over the live DB with
/// the app closed (or re-importing via CSV); no in-app restore UI.
/// // ponytail: no in-app restore flow — add one if users actually ask.
final class BackupService: @unchecked Sendable {

    static let shared = BackupService()

    static let keepCount = 7

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    static var backupDirectory: URL? {
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return nil
        }
        return docs.appendingPathComponent("Backups", isDirectory: true)
    }

    /// Write today's backup if it doesn't exist yet, then prune old ones.
    /// Errors are logged, never thrown — backup must not block startup.
    func backupIfNeeded(now: Date = Date()) async {
        guard let dir = Self.backupDirectory else { return }
        let dayKey = Self.dayFormatter.string(from: now)
        let target = dir.appendingPathComponent("ratiocinator-\(dayKey).sqlite")
        let fm = FileManager.default

        guard !fm.fileExists(atPath: target.path) else { return }
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            // VACUUM INTO produces a compact, consistent single-file snapshot
            // even while the pool is in WAL mode. It refuses to run inside a
            // transaction, so this must NOT go through the transactional write.
            try await DatabaseManager.shared.writeWithoutTransaction { db in
                try db.execute(sql: "VACUUM INTO ?", arguments: [target.path])
            }
            prune(in: dir)
            AppLogger.database.info("Backup written: \(target.lastPathComponent)")
        } catch {
            AppLogger.database.error("Backup failed: \(error.localizedDescription)")
        }
    }

    /// Keep the newest `keepCount` ratiocinator-*.sqlite files, delete the rest.
    private func prune(in dir: URL) {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return }
        let backups = files
            .filter { $0.lastPathComponent.hasPrefix("ratiocinator-") && $0.pathExtension == "sqlite" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }   // name embeds the date
        for stale in backups.dropFirst(Self.keepCount) {
            try? fm.removeItem(at: stale)
        }
    }
}
