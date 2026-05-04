import Foundation
@preconcurrency import GRDB

enum ParseStatus: String, Codable, Sendable {
    case pending  = "pending"
    case parsed   = "parsed"
    case failed   = "failed"
    case skipped  = "skipped"
}

struct TransactionEvent: Codable, FetchableRecord, PersistableRecord, Identifiable, Sendable {
    static let databaseTableName = "transactionEvents"

    var id: String
    var gmailMessageId: String?
    var threadId: String?
    var fromAddress: String
    var subject: String?
    var bodyEncrypted: Data?
    var bodyNonce: Data?
    var bodySnippet: String?      // Short plain-text preview (not encrypted)
    var receivedAt: Date
    var bankCode: String?
    var parseStatus: ParseStatus
    var errorMessage: String?
    var retryCount: Int
    var createdAt: Date

    init(
        id: String = UUID().uuidString,
        gmailMessageId: String? = nil,
        threadId: String? = nil,
        fromAddress: String,
        subject: String? = nil,
        bodySnippet: String? = nil,
        receivedAt: Date,
        bankCode: String? = nil
    ) {
        self.id = id
        self.gmailMessageId = gmailMessageId
        self.threadId = threadId
        self.fromAddress = fromAddress
        self.subject = subject
        self.bodySnippet = bodySnippet
        self.receivedAt = receivedAt
        self.bankCode = bankCode
        self.parseStatus = .pending
        self.retryCount = 0
        self.createdAt = Date()
    }
}

extension TransactionEvent {
    static let transaction = hasOne(DBTransaction.self, using: ForeignKey(["eventId"]))
}
