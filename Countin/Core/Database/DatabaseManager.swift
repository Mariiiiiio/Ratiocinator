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
        config.label = "Countin"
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

    // MARK: - File Path

    static func databaseFileURL() throws -> URL {
        let appSupportURL = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let dir = appSupportURL.appendingPathComponent("Countin", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("countin.sqlite")
    }

    // MARK: - In-Memory (for tests)

    static func makeInMemory() throws -> DatabaseManager {
        let manager = DatabaseManager()
        var config = Configuration()
        config.label = "CountinTest"
        manager.pool = try DatabaseQueue(configuration: config)
        try DatabaseMigrations.migrate(manager.pool)
        return manager
    }
}
