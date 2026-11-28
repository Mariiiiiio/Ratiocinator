import Foundation
import GRDB

struct DailySnapshot: Codable, FetchableRecord, PersistableRecord, Identifiable, Sendable {
    static let databaseTableName = "dailySnapshots"

    var id: String
    var userId: String
    var snapshotDate: String     // YYYY-MM-DD
    var totalAssets: Double
    var totalLiabilities: Double
    var netWorth: Double
    var cashBalance: Double
    var investmentBalance: Double
    var creditOutstanding: Double
    var accountBreakdownJson: String?
    var createdAt: Date

    init(
        id: String = UUID().uuidString,
        userId: String,
        snapshotDate: String,
        totalAssets: Double,
        totalLiabilities: Double,
        netWorth: Double,
        cashBalance: Double,
        investmentBalance: Double,
        creditOutstanding: Double
    ) {
        self.id = id
        self.userId = userId
        self.snapshotDate = snapshotDate
        self.totalAssets = totalAssets
        self.totalLiabilities = totalLiabilities
        self.netWorth = netWorth
        self.cashBalance = cashBalance
        self.investmentBalance = investmentBalance
        self.creditOutstanding = creditOutstanding
        self.createdAt = Date()
    }
}
