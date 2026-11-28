import Foundation
@preconcurrency import GRDB

/// Revives the dormant `dailySnapshots` table: one net-worth snapshot per day,
/// taken on app startup, so 資產總覽 can chart the trend over time.
///
/// Composition: cash (帳面餘額) + investments (市值) + loan receivables as
/// assets; loan payables as liabilities. netWorth = assets − liabilities.
final class NetWorthSnapshotService: @unchecked Sendable {

    static let shared = NetWorthSnapshotService()

    private let db: DatabaseManager

    init(db: DatabaseManager = .shared) {
        self.db = db
    }

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    /// Insert today's snapshot if one doesn't exist yet (idempotent, called
    /// from AppStartupService). Same-day values are not refreshed — the first
    /// open of the day wins. // ponytail: once/day is enough for a trend line.
    func takeSnapshotIfNeeded(now: Date = Date()) async {
        let dayKey = Self.dayFormatter.string(from: now)
        do {
            let exists = try await db.read { db in
                try Bool.fetchOne(
                    db,
                    sql: "SELECT 1 FROM dailySnapshots WHERE snapshotDate = ? AND userId = 'local' LIMIT 1",
                    arguments: [dayKey]
                ) ?? false
            }
            guard !exists else { return }

            let cash = try await TransactionRepository().cumulativeSurplus()
            let investment = (try? await InvestmentService.shared.totalMarketValue()) ?? 0
            let loans = (try? await LoanRepository().totals()) ?? (receivable: 0, payable: 0)

            let assets = cash + investment + loans.receivable
            let liabilities = loans.payable
            let snapshot = DailySnapshot(
                userId: "local",
                snapshotDate: dayKey,
                totalAssets: assets,
                totalLiabilities: liabilities,
                netWorth: assets - liabilities,
                cashBalance: cash,
                investmentBalance: investment,
                creditOutstanding: 0
            )
            try await db.write { db in
                try snapshot.insert(db)
            }
            AppLogger.app.info("NetWorth snapshot written for \(dayKey)")
        } catch {
            AppLogger.app.error("NetWorth snapshot failed: \(error.localizedDescription)")
        }
    }

    /// Snapshots for the trailing `days` window, oldest first.
    func history(days: Int = 90) async throws -> [DailySnapshot] {
        let since = Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? Date()
        let sinceKey = Self.dayFormatter.string(from: since)
        return try await db.read { db in
            try DailySnapshot
                .filter(Column("userId") == "local")
                .filter(Column("snapshotDate") >= sinceKey)
                .order(Column("snapshotDate"))
                .fetchAll(db)
        }
    }

    /// Day (start-of-day Date) for charting.
    static func day(from snapshot: DailySnapshot) -> Date? {
        dayFormatter.date(from: snapshot.snapshotDate)
    }
}
