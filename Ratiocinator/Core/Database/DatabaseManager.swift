import Foundation
import GRDB

/// Central database access point using GRDB DatabasePool.
/// Thread-safe: multiple concurrent reads, serialised writes.
final class DatabaseManager: @unchecked Sendable {

    static let shared = DatabaseManager()

    private(set) var pool: (any DatabaseWriter)!

    private init() {}

    // MARK: - Setup

    func setup() throws {
        if pool != nil { return }

        let databaseURL = try Self.databaseFileURL()

        var config = Configuration()
        config.label = "Ratiocinator"
        config.maximumReaderCount = 5

        config.prepareDatabase { db in
            db.trace { AppLogger.database.debug("\($0)") }
        }

        pool = try DatabasePool(path: databaseURL.path, configuration: config)
        try DatabaseMigrations.migrate(pool)

        AppLogger.database.info("Database ready at: \(databaseURL.path)")
    }

    // MARK: - Convenience Read/Write

    func read<T: Sendable>(_ block: @Sendable @escaping (Database) throws -> T) async throws -> T {
        try await pool.read(block)
    }

    func write<T: Sendable>(_ block: @Sendable @escaping (Database) throws -> T) async throws -> T {
        try await pool.write(block)
    }

    /// For statements that can't run inside a transaction (VACUUM INTO).
    func writeWithoutTransaction<T: Sendable>(_ block: @Sendable @escaping (Database) throws -> T) async throws -> T {
        try await pool.writeWithoutTransaction(block)
    }

    // MARK: - File Path

    /// App Group identifier shared with the widget extension.
    static let appGroupId = "group.com.ratiocinator.app"

    /// Preferred location is the App Group container (so the widget can read
    /// the ledger); falls back to the legacy App Support path when the app
    /// group entitlement is unavailable (e.g. signing without the capability).
    /// An existing legacy database is moved into the container once.
    static func databaseFileURL() throws -> URL {
        let legacyURL = try legacyDatabaseFileURL()

        guard let container = FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroupId) else {
            return legacyURL
        }
        let dir = container.appendingPathComponent("Ratiocinator", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let groupURL = dir.appendingPathComponent("ratiocinator.sqlite")

        // One-time migration: move the old database (and its WAL sidecars).
        let fm = FileManager.default
        if !fm.fileExists(atPath: groupURL.path), fm.fileExists(atPath: legacyURL.path) {
            for suffix in ["", "-wal", "-shm"] {
                let from = legacyURL.path + suffix
                let to = groupURL.path + suffix
                if fm.fileExists(atPath: from) {
                    try? fm.moveItem(atPath: from, toPath: to)
                }
            }
        }
        return groupURL
    }

    private static func legacyDatabaseFileURL() throws -> URL {
        let appSupportURL = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let dir = appSupportURL.appendingPathComponent("Ratiocinator", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("ratiocinator.sqlite")
    }

    // MARK: - In-Memory (for tests)

    static func makeInMemory() throws -> DatabaseManager {
        let manager = DatabaseManager()
        var config = Configuration()
        config.label = "RatiocinatorTest"
        manager.pool = try DatabaseQueue(configuration: config)
        try DatabaseMigrations.migrate(manager.pool)
        return manager
    }
}
