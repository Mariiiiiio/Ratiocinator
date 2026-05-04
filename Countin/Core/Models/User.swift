import Foundation
import GRDB

struct User: Codable, FetchableRecord, PersistableRecord, Identifiable, Sendable {
    static let databaseTableName = "users"

    var id: String
    var email: String
    var displayName: String?
    var gmailSyncEnabled: Bool
    var lastSyncAt: Date?
    var createdAt: Date
    var updatedAt: Date

    init(
        id: String = UUID().uuidString,
        email: String,
        displayName: String? = nil,
        gmailSyncEnabled: Bool = true
    ) {
        self.id = id
        self.email = email
        self.displayName = displayName
        self.gmailSyncEnabled = gmailSyncEnabled
        self.lastSyncAt = nil
        let now = Date()
        self.createdAt = now
        self.updatedAt = now
    }
}
