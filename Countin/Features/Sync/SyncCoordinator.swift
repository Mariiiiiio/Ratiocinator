import Foundation

/// Orchestrates the full sync pipeline:
/// Gmail fetch → parse → classify → dedup → save → review queue
final class SyncCoordinator: @unchecked Sendable {
    static let shared = SyncCoordinator()

    private let gmailClient = GmailAPIClient.shared
    private let parsingEngine = ParsingEngine.shared
    private let deduplicationService = DeduplicationService.shared
    private let classificationService = ClassificationService.shared
    private let eventRepo = TransactionEventRepository()
    private let transactionRepo = TransactionRepository()
    private let syncJobRepo = SyncJobRepository()
    private let reviewRepo = ReviewQueueRepository()

    private let lastSyncKey = "com.countin.lastSyncWatermark"

    private init() {}

    // MARK: - Public Entry Points

    struct SyncResult: Sendable {
        let found: Int
        let parsed: Int
        let failed: Int
        let reviewItems: Int
    }

    /// Lightweight: only fetch message metadata (used by BGAppRefreshTask)
    func performMetadataSync() async throws -> Int {
        let lastSync = lastSyncDate()
        let query = GmailAPIClient.bankNotificationQuery(afterDate: lastSync)
        let listing = try await gmailClient.listMessages(query: query, maxResults: 50)
        let messages = listing.messages ?? []

        // Check how many are new (not yet in DB)
        var newCount = 0
        for ref in messages {
            if try await !eventRepo.existsByGmailId(ref.id) {
                newCount += 1
            }
        }
        AppLogger.sync.debug("Metadata sync: \(messages.count) total, \(newCount) new")
        return newCount
    }

    /// Full sync: download, parse, classify, dedup, save
    func performFullSync(triggeredBy trigger: SyncTrigger) async throws -> SyncResult {
        // Prevent concurrent sync runs
        if let activeJob = try await syncJobRepo.findActive() {
            AppLogger.sync.warning("Sync already running (job: \(activeJob.id))")
            return SyncResult(found: 0, parsed: 0, failed: 0, reviewItems: 0)
        }

        // Create job record
        var job = SyncJob(jobType: .incremental, triggeredBy: trigger)
        job = try await syncJobRepo.create(job)
        try await syncJobRepo.markRunning(job.id)

        await MainActor.run { SyncStatusPublisher.shared.beginSync() }

        var found = 0
        var parsed = 0
        var failed = 0
        var reviewItems = 0

        do {
            // 1. Fetch new message IDs
            let lastSync = lastSyncDate()
            let query = GmailAPIClient.bankNotificationQuery(afterDate: lastSync)
            var pageToken: String? = nil
            var allMessageRefs: [GmailMessageRef] = []

            repeat {
                let listing = try await gmailClient.listMessages(
                    query: query,
                    pageToken: pageToken,
                    maxResults: 50
                )
                allMessageRefs.append(contentsOf: listing.messages ?? [])
                pageToken = listing.nextPageToken
            } while pageToken != nil && allMessageRefs.count < 200

            found = allMessageRefs.count
            await MainActor.run { SyncStatusPublisher.shared.updateProgress(0.2) }

            // 2. Filter to only new ones
            var newRefs: [GmailMessageRef] = []
            for ref in allMessageRefs {
                if try await !eventRepo.existsByGmailId(ref.id) {
                    newRefs.append(ref)
                }
            }
            AppLogger.sync.info("Full sync: \(found) found, \(newRefs.count) new to process")

            // 3. Download full messages in batches of 10
            let batches = stride(from: 0, to: newRefs.count, by: 10).map {
                Array(newRefs[$0..<min($0 + 10, newRefs.count)])
            }

            for (batchIdx, batch) in batches.enumerated() {
                let messages = try await gmailClient.getMessages(ids: batch.map(\.id))

                for message in messages {
                    do {
                        let (didParse, didReview) = try await processMessage(message, jobId: job.id)
                        if didParse { parsed += 1 }
                        if didReview { reviewItems += 1 }
                    } catch {
                        failed += 1
                        AppLogger.sync.error("Failed to process message \(message.id): \(error)")
                    }
                }

                let progressFraction = 0.2 + 0.7 * Double(batchIdx + 1) / Double(batches.count)
                await MainActor.run { SyncStatusPublisher.shared.updateProgress(progressFraction) }
            }

            // 4. Save watermark
            saveLastSyncDate(Date())
            try await syncJobRepo.markCompleted(job.id, found: found, parsed: parsed, failed: failed)

            await MainActor.run {
                SyncStatusPublisher.shared.completeSync(newItems: parsed)
            }
            AppLogger.sync.info("Sync complete: \(parsed) parsed, \(failed) failed, \(reviewItems) review items")

        } catch {
            try await syncJobRepo.markFailed(job.id, error: error.localizedDescription)
            await MainActor.run { SyncStatusPublisher.shared.failSync(message: error.localizedDescription) }
            throw error
        }

        return SyncResult(found: found, parsed: parsed, failed: failed, reviewItems: reviewItems)
    }

    // MARK: - Process Single Message

    /// Returns (wasParsed, needsReview)
    private func processMessage(_ message: GmailMessage, jobId: String) async throws -> (Bool, Bool) {
        let from = message.payload?.header("from") ?? ""
        let subject = message.payload?.header("subject") ?? ""
        let bankCode = BankConstants.bankCode(fromSender: from)
        let body = extractBody(from: message)
        let receivedAt = message.receivedDate ?? Date()

        // Save TransactionEvent
        var event = TransactionEvent(
            gmailMessageId: message.id,
            threadId: message.threadId,
            fromAddress: from,
            subject: subject,
            bodySnippet: message.snippet,
            receivedAt: receivedAt,
            bankCode: bankCode
        )

        // Encrypt body before storing
        if let bodyText = body, !bodyText.isEmpty {
            let encrypted = try EncryptionService.shared.encrypt(bodyText)
            event.bodyEncrypted = encrypted.ciphertext
            event.bodyNonce = encrypted.nonce
        }

        event = try await eventRepo.create(event)

        // Parse
        guard let bodyText = body else {
            try await eventRepo.markFailed(event.id, error: "Empty body")
            return (false, false)
        }

        let result = parsingEngine.parse(
            body: bodyText,
            subject: subject,
            fromAddress: from,
            bankCode: bankCode,
            receivedAt: receivedAt
        )

        guard let result else {
            try await eventRepo.markFailed(event.id, error: "Parsing returned nil")
            return (false, false)
        }

        // Dedup
        let isDuplicate = try await deduplicationService.checkExactDuplicate(
            contentHash: result.contentHash
        )
        if isDuplicate {
            try await eventRepo.markParsed(event.id)
            return (false, false)
        }

        // Build transaction
        let categoryId = classificationService.classify(result: result)
        var transaction = result.toTransaction(eventId: event.id, categoryId: categoryId)

        // Determine if auto-confirm or send to review
        let needsReview = result.confidenceScore < 0.7 || result.transactionType == .unknown

        transaction.isConfirmed = !needsReview
        transaction = try await transactionRepo.create(transaction)

        if needsReview {
            let item = ReviewQueueItem(
                transactionId: transaction.id,
                eventId: event.id,
                reason: result.confidenceScore < 0.7 ? .lowConfidence : .unknownType,
                reasonDetail: "信心分數：\(Int(result.confidenceScore * 100))%",
                priority: result.confidenceScore < 0.3 ? 10 : 5
            )
            _ = try await reviewRepo.create(item)
        }

        try await eventRepo.markParsed(event.id)

        // Update pending review count
        let count = try await reviewRepo.pendingCount()
        await MainActor.run { SyncStatusPublisher.shared.pendingReviewCount = count }

        return (true, needsReview)
    }

    // MARK: - Body Extraction

    private func extractBody(from message: GmailMessage) -> String? {
        guard let payload = message.payload else { return nil }
        return extractTextFromPayload(payload)
    }

    private func extractTextFromPayload(_ payload: GmailPayload) -> String? {
        // Direct body
        if let data = payload.body?.decodedData,
           let text = String(data: data, encoding: .utf8),
           !text.isEmpty {
            return HTMLParser.stripHTML(text)
        }

        // Multipart: prefer text/plain, fallback to text/html
        if let parts = payload.parts {
            if let plainPart = parts.first(where: { $0.mimeType == "text/plain" }),
               let data = plainPart.body?.decodedData,
               let text = String(data: data, encoding: .utf8) {
                return text
            }
            if let htmlPart = parts.first(where: { $0.mimeType == "text/html" }),
               let data = htmlPart.body?.decodedData,
               let text = String(data: data, encoding: .utf8) {
                return HTMLParser.stripHTML(text)
            }
            // Recursive parts
            for part in parts {
                if let text = extractTextFromPayload(part) { return text }
            }
        }
        return nil
    }

    // MARK: - Watermark

    private func lastSyncDate() -> Date? {
        guard let stored = UserDefaults.standard.object(forKey: lastSyncKey) as? Date else {
            return Calendar.current.date(byAdding: .day, value: -90, to: Date())
        }
        return stored
    }

    private func saveLastSyncDate(_ date: Date) {
        UserDefaults.standard.set(date, forKey: lastSyncKey)
    }
}

// MARK: - ParsedResult → DBTransaction

private extension ParserResult {
    func toTransaction(eventId: String, categoryId: String?) -> DBTransaction {
        DBTransaction(
            eventId: eventId,
            accountId: nil,   // matched later by account rules
            cardId: nil,
            categoryId: categoryId,
            type: transactionType,
            amount: amount,
            currency: currency,
            direction: direction,
            merchantName: merchantName,
            description: description,
            transactionDate: transactionDate,
            isConfirmed: false,
            confidenceScore: confidenceScore,
            parsingTier: parsingTier,
            contentHash: contentHash,
            bankCode: bankCode,
            cardLast4: cardLast4
        )
    }
}
