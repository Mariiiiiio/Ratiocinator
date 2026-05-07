import CloudKit
import Foundation

/// CloudKit record-type names, kept as constants so misspellings get caught at compile time.
enum CKRecordType {
    static let transaction  = "Transaction"
    static let category     = "Category"
    static let account      = "Account"
    static let card         = "Card"
    static let budget       = "Budget"
    static let subscription = "Subscription"
    static let fixedIncome  = "FixedIncome"
}

// MARK: - DBTransaction

extension DBTransaction: SyncableRecord {
    static var ckRecordType: String { CKRecordType.transaction }

    var rowID: String { id }

    func toCKRecord(in zoneID: CKRecordZone.ID, existingRecordID: CKRecord.ID? = nil) -> CKRecord {
        let recordID = existingRecordID ?? CKRecord.ID(recordName: id, zoneID: zoneID)
        let record = CKRecord(recordType: Self.ckRecordType, recordID: recordID)
        record["amount"]            = amount as CKRecordValue
        record["currency"]          = currency as CKRecordValue
        record["type"]              = type.rawValue as CKRecordValue
        record["direction"]         = direction.rawValue as CKRecordValue
        record["transactionDate"]   = transactionDate as CKRecordValue
        record["createdAt"]         = createdAt as CKRecordValue
        record["updatedAt"]         = updatedAt as CKRecordValue
        record["isConfirmed"]       = (isConfirmed ? 1 : 0) as CKRecordValue
        record["isManuallyEdited"]  = (isManuallyEdited ? 1 : 0) as CKRecordValue
        record["contentHash"]       = contentHash as CKRecordValue
        if let merchantName { record["merchantName"] = merchantName as CKRecordValue }
        if let description { record["description"] = description as CKRecordValue }
        if let items { record["items"] = items as CKRecordValue }
        if let categoryId { record["categoryId"] = categoryId as CKRecordValue }
        if let accountId { record["accountId"] = accountId as CKRecordValue }
        if let cardId { record["cardId"] = cardId as CKRecordValue }
        if let bankCode { record["bankCode"] = bankCode as CKRecordValue }
        if let cardLast4 { record["cardLast4"] = cardLast4 as CKRecordValue }
        if let confidenceScore { record["confidenceScore"] = confidenceScore as CKRecordValue }
        if let parsingTier { record["parsingTier"] = parsingTier.rawValue as CKRecordValue }
        if let pairedTransferId { record["pairedTransferId"] = pairedTransferId as CKRecordValue }
        if let tagsJson { record["tagsJson"] = tagsJson as CKRecordValue }
        return record
    }

    static func fromCKRecord(_ record: CKRecord) throws -> DBTransaction {
        guard let amount = record["amount"] as? Double,
              let currency = record["currency"] as? String,
              let typeRaw = record["type"] as? String,
              let type = TransactionType(rawValue: typeRaw),
              let directionRaw = record["direction"] as? String,
              let direction = TransactionDirection(rawValue: directionRaw),
              let transactionDate = record["transactionDate"] as? Date,
              let contentHash = record["contentHash"] as? String
        else { throw CKMapperError.missingRequiredField(record: record.recordType) }

        var tx = DBTransaction(
            id: record.recordID.recordName,
            accountId: record["accountId"] as? String,
            cardId: record["cardId"] as? String,
            categoryId: record["categoryId"] as? String,
            type: type,
            amount: amount,
            currency: currency,
            direction: direction,
            merchantName: record["merchantName"] as? String,
            description: record["description"] as? String,
            items: record["items"] as? String,
            transactionDate: transactionDate,
            isConfirmed: ((record["isConfirmed"] as? Int) ?? 0) == 1,
            confidenceScore: record["confidenceScore"] as? Double,
            parsingTier: (record["parsingTier"] as? String).flatMap(ParsingTier.init(rawValue:)),
            contentHash: contentHash,
            bankCode: record["bankCode"] as? String,
            cardLast4: record["cardLast4"] as? String
        )
        tx.isManuallyEdited = ((record["isManuallyEdited"] as? Int) ?? 0) == 1
        tx.pairedTransferId = record["pairedTransferId"] as? String
        tx.tagsJson = record["tagsJson"] as? String
        if let createdAt = record["createdAt"] as? Date { tx.createdAt = createdAt }
        if let updatedAt = record["updatedAt"] as? Date { tx.updatedAt = updatedAt }
        return tx
    }
}

// MARK: - Category

extension Category: SyncableRecord {
    static var ckRecordType: String { CKRecordType.category }

    var rowID: String { id }

    func toCKRecord(in zoneID: CKRecordZone.ID, existingRecordID: CKRecord.ID? = nil) -> CKRecord {
        let recordID = existingRecordID ?? CKRecord.ID(recordName: id, zoneID: zoneID)
        let record = CKRecord(recordType: Self.ckRecordType, recordID: recordID)
        record["name"]      = name as CKRecordValue
        record["isSystem"]  = (isSystem ? 1 : 0) as CKRecordValue
        record["sortOrder"] = sortOrder as CKRecordValue
        record["createdAt"] = createdAt as CKRecordValue
        if let icon { record["icon"] = icon as CKRecordValue }
        if let colorHex { record["colorHex"] = colorHex as CKRecordValue }
        if let transactionType { record["transactionType"] = transactionType as CKRecordValue }
        if let parentId { record["parentId"] = parentId as CKRecordValue }
        return record
    }

    static func fromCKRecord(_ record: CKRecord) throws -> Category {
        guard let name = record["name"] as? String,
              let createdAt = record["createdAt"] as? Date
        else { throw CKMapperError.missingRequiredField(record: record.recordType) }

        return Category(
            id: record.recordID.recordName,
            name: name,
            icon: record["icon"] as? String,
            colorHex: record["colorHex"] as? String,
            transactionType: record["transactionType"] as? String,
            parentId: record["parentId"] as? String,
            isSystem: ((record["isSystem"] as? Int) ?? 1) == 1,
            sortOrder: (record["sortOrder"] as? Int) ?? 0,
            createdAt: createdAt
        )
    }
}

// MARK: - Budget

extension Budget: SyncableRecord {
    static var ckRecordType: String { CKRecordType.budget }

    var rowID: String { id }

    func toCKRecord(in zoneID: CKRecordZone.ID, existingRecordID: CKRecord.ID? = nil) -> CKRecord {
        let recordID = existingRecordID ?? CKRecord.ID(recordName: id, zoneID: zoneID)
        let record = CKRecord(recordType: Self.ckRecordType, recordID: recordID)
        record["monthlyAmount"]   = monthlyAmount as CKRecordValue
        record["resetDayOfMonth"] = resetDayOfMonth as CKRecordValue
        record["resetHour"]       = resetHour as CKRecordValue
        record["resetMinute"]     = resetMinute as CKRecordValue
        record["createdAt"]       = createdAt as CKRecordValue
        record["updatedAt"]       = updatedAt as CKRecordValue
        if let categoryId { record["categoryId"] = categoryId as CKRecordValue }
        return record
    }

    static func fromCKRecord(_ record: CKRecord) throws -> Budget {
        guard let monthlyAmount = record["monthlyAmount"] as? Double,
              let createdAt = record["createdAt"] as? Date,
              let updatedAt = record["updatedAt"] as? Date
        else { throw CKMapperError.missingRequiredField(record: record.recordType) }

        return Budget(
            id: record.recordID.recordName,
            categoryId: record["categoryId"] as? String,
            monthlyAmount: monthlyAmount,
            resetDayOfMonth: (record["resetDayOfMonth"] as? Int) ?? 1,
            resetHour: (record["resetHour"] as? Int) ?? 0,
            resetMinute: (record["resetMinute"] as? Int) ?? 0,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }
}

// MARK: - Subscription

extension Subscription: SyncableRecord {
    static var ckRecordType: String { CKRecordType.subscription }

    var rowID: String { id }

    func toCKRecord(in zoneID: CKRecordZone.ID, existingRecordID: CKRecord.ID? = nil) -> CKRecord {
        let recordID = existingRecordID ?? CKRecord.ID(recordName: id, zoneID: zoneID)
        let record = CKRecord(recordType: Self.ckRecordType, recordID: recordID)
        record["name"]       = name as CKRecordValue
        record["amount"]     = amount as CKRecordValue
        record["currency"]   = currency as CKRecordValue
        record["cycle"]      = cycle.rawValue as CKRecordValue
        record["billingDay"] = billingDay as CKRecordValue
        record["status"]     = status.rawValue as CKRecordValue
        record["startedAt"]  = startedAt as CKRecordValue
        record["createdAt"]  = createdAt as CKRecordValue
        record["updatedAt"]  = updatedAt as CKRecordValue
        if let billingMonth { record["billingMonth"] = billingMonth as CKRecordValue }
        if let categoryId { record["categoryId"] = categoryId as CKRecordValue }
        if let trialEndsAt { record["trialEndsAt"] = trialEndsAt as CKRecordValue }
        if let cancelledAt { record["cancelledAt"] = cancelledAt as CKRecordValue }
        if let lastBilledAt { record["lastBilledAt"] = lastBilledAt as CKRecordValue }
        if let notes { record["notes"] = notes as CKRecordValue }
        if let websiteUrl { record["websiteUrl"] = websiteUrl as CKRecordValue }
        return record
    }

    static func fromCKRecord(_ record: CKRecord) throws -> Subscription {
        guard let name = record["name"] as? String,
              let amount = record["amount"] as? Double,
              let currency = record["currency"] as? String,
              let cycleRaw = record["cycle"] as? String,
              let cycle = Cycle(rawValue: cycleRaw),
              let statusRaw = record["status"] as? String,
              let status = Status(rawValue: statusRaw),
              let startedAt = record["startedAt"] as? Date,
              let createdAt = record["createdAt"] as? Date,
              let updatedAt = record["updatedAt"] as? Date
        else { throw CKMapperError.missingRequiredField(record: record.recordType) }

        return Subscription(
            id: record.recordID.recordName,
            name: name,
            amount: amount,
            currency: currency,
            cycle: cycle,
            billingDay: (record["billingDay"] as? Int) ?? 1,
            billingMonth: record["billingMonth"] as? Int,
            categoryId: record["categoryId"] as? String,
            trialEndsAt: record["trialEndsAt"] as? Date,
            status: status,
            startedAt: startedAt,
            cancelledAt: record["cancelledAt"] as? Date,
            lastBilledAt: record["lastBilledAt"] as? Date,
            notes: record["notes"] as? String,
            websiteUrl: record["websiteUrl"] as? String,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }
}

// MARK: - FixedIncome

extension FixedIncome: SyncableRecord {
    static var ckRecordType: String { CKRecordType.fixedIncome }

    var rowID: String { id }

    func toCKRecord(in zoneID: CKRecordZone.ID, existingRecordID: CKRecord.ID? = nil) -> CKRecord {
        let recordID = existingRecordID ?? CKRecord.ID(recordName: id, zoneID: zoneID)
        let record = CKRecord(recordType: Self.ckRecordType, recordID: recordID)
        record["name"]      = name as CKRecordValue
        record["amount"]    = amount as CKRecordValue
        record["currency"]  = currency as CKRecordValue
        record["payday"]    = payday as CKRecordValue
        record["status"]    = status.rawValue as CKRecordValue
        record["startedAt"] = startedAt as CKRecordValue
        record["createdAt"] = createdAt as CKRecordValue
        record["updatedAt"] = updatedAt as CKRecordValue
        if let categoryId { record["categoryId"] = categoryId as CKRecordValue }
        if let endedAt { record["endedAt"] = endedAt as CKRecordValue }
        if let lastPostedAt { record["lastPostedAt"] = lastPostedAt as CKRecordValue }
        if let notes { record["notes"] = notes as CKRecordValue }
        return record
    }

    static func fromCKRecord(_ record: CKRecord) throws -> FixedIncome {
        guard let name = record["name"] as? String,
              let amount = record["amount"] as? Double,
              let currency = record["currency"] as? String,
              let statusRaw = record["status"] as? String,
              let status = Status(rawValue: statusRaw),
              let startedAt = record["startedAt"] as? Date,
              let createdAt = record["createdAt"] as? Date,
              let updatedAt = record["updatedAt"] as? Date
        else { throw CKMapperError.missingRequiredField(record: record.recordType) }

        return FixedIncome(
            id: record.recordID.recordName,
            name: name,
            amount: amount,
            currency: currency,
            payday: (record["payday"] as? Int) ?? 1,
            categoryId: record["categoryId"] as? String,
            status: status,
            startedAt: startedAt,
            endedAt: record["endedAt"] as? Date,
            lastPostedAt: record["lastPostedAt"] as? Date,
            notes: record["notes"] as? String,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }
}

// MARK: - Errors

enum CKMapperError: LocalizedError {
    case missingRequiredField(record: String)

    var errorDescription: String? {
        switch self {
        case .missingRequiredField(let r):
            return "CloudKit record '\(r)' is missing a required field"
        }
    }
}
