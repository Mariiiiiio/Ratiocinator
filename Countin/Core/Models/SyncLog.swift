import Foundation
import GRDB

enum LogLevel: String, Codable, Sendable {
    case info    = "info"
    case warning = "warning"
    case error   = "error"
}

struct SyncLog: Codable, FetchableRecord, PersistableRecord, Identifiable, Sendable {
    static let databaseTableName = "syncLogs"

    var id: String
    var syncJobId: String?
    var level: LogLevel
    var message: String
    var metadataJson: String?
    var createdAt: Date

    init(
        id: String = UUID().uuidString,
        syncJobId: String? = nil,
        level: LogLevel,
        message: String,
        metadata: [String: String]? = nil
    ) {
        self.id = id
        self.syncJobId = syncJobId
        self.level = level
        self.message = message
        if let meta = metadata,
           let data = try? JSONEncoder().encode(meta),
           let str = String(data: data, encoding: .utf8) {
            self.metadataJson = str
        }
        self.createdAt = Date()
    }
}
