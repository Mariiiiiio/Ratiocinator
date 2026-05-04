import Foundation
import GRDB

enum SyncJobType: String, Codable, Sendable {
    case full          = "full"
    case incremental   = "incremental"
    case metadataOnly  = "metadataOnly"
}

enum SyncJobStatus: String, Codable, Sendable {
    case pending   = "pending"
    case running   = "running"
    case completed = "completed"
    case failed    = "failed"
    case cancelled = "cancelled"
}

enum SyncTrigger: String, Codable, Sendable {
    case foreground    = "foreground"
    case bgAppRefresh  = "bgAppRefresh"
    case bgProcessing  = "bgProcessing"
    case manual        = "manual"
}

struct SyncJob: Codable, FetchableRecord, PersistableRecord, Identifiable, Sendable {
    static let databaseTableName = "syncJobs"

    var id: String
    var userId: String?
    var jobType: SyncJobType
    var triggeredBy: SyncTrigger
    var status: SyncJobStatus
    var startedAt: Date?
    var completedAt: Date?
    var messagesFound: Int
    var messagesParsed: Int
    var messagesFailed: Int
    var errorMessage: String?
    var checkpointJson: String?   // JSON: resume data
    var createdAt: Date

    init(
        id: String = UUID().uuidString,
        userId: String? = nil,
        jobType: SyncJobType,
        triggeredBy: SyncTrigger
    ) {
        self.id = id
        self.userId = userId
        self.jobType = jobType
        self.triggeredBy = triggeredBy
        self.status = .pending
        self.messagesFound = 0
        self.messagesParsed = 0
        self.messagesFailed = 0
        self.createdAt = Date()
    }
}
