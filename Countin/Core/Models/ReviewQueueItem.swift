import Foundation
import GRDB

enum ReviewReason: String, Codable, CaseIterable, Sendable {
    case lowConfidence   = "lowConfidence"
    case duplicateSuspect = "duplicateSuspect"
    case unknownType     = "unknownType"
    case parseError      = "parseError"
    case missingAccount  = "missingAccount"

    var displayName: String {
        switch self {
        case .lowConfidence:    return "辨識信心低"
        case .duplicateSuspect: return "疑似重複"
        case .unknownType:      return "交易類型不明"
        case .parseError:       return "解析失敗"
        case .missingAccount:   return "帳戶未設定"
        }
    }
}

enum ReviewStatus: String, Codable, Sendable {
    case pending  = "pending"
    case approved = "approved"
    case rejected = "rejected"
    case edited   = "edited"
}

struct ReviewQueueItem: Codable, FetchableRecord, PersistableRecord, Identifiable, Sendable {
    static let databaseTableName = "reviewQueue"

    var id: String
    var transactionId: String?
    var eventId: String?
    var reason: ReviewReason
    var reasonDetail: String?
    var suggestedDataJson: String?  // JSON of ParsedTransactionData
    var priority: Int
    var status: ReviewStatus
    var resolvedAt: Date?
    var resolution: String?
    var createdAt: Date

    init(
        id: String = UUID().uuidString,
        transactionId: String? = nil,
        eventId: String? = nil,
        reason: ReviewReason,
        reasonDetail: String? = nil,
        suggestedDataJson: String? = nil,
        priority: Int = 0
    ) {
        self.id = id
        self.transactionId = transactionId
        self.eventId = eventId
        self.reason = reason
        self.reasonDetail = reasonDetail
        self.suggestedDataJson = suggestedDataJson
        self.priority = priority
        self.status = .pending
        self.createdAt = Date()
    }
}
