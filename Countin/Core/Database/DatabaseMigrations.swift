import Foundation
import GRDB

enum DatabaseMigrations {

    static func migrate(_ writer: any DatabaseWriter) throws {
        var migrator = DatabaseMigrator()

        migrator.registerMigration("v1_initial_schema") { db in
            try Self.createV1Schema(db)
        }

        migrator.registerMigration("v1_seed_categories") { db in
            try Self.seedDefaultCategories(db)
        }

        migrator.registerMigration("v2_strip_to_manual") { db in
            try Self.stripToManual(db)
        }

        migrator.registerMigration("v3_cloudkit_metadata") { db in
            try Self.addCloudKitMetadata(db)
        }

        migrator.registerMigration("v4_drop_eventId_fk") { db in
            try Self.dropEventIdFK(db)
        }

        migrator.registerMigration("v5_budgets") { db in
            try Self.addBudgetsTable(db)
        }

        migrator.registerMigration("v6_rename_expense_to_shopping") { db in
            try Self.renameExpenseToShopping(db)
        }

        migrator.registerMigration("v7_budget_reset_schedule") { db in
            try Self.addBudgetResetSchedule(db)
        }

        migrator.registerMigration("v8_transaction_items") { db in
            try Self.addTransactionItems(db)
        }

        migrator.registerMigration("v9_subscriptions") { db in
            try Self.addSubscriptionsTable(db)
        }

        migrator.registerMigration("v10_subscription_billing_log") { db in
            try db.execute(sql: "ALTER TABLE subscriptions ADD COLUMN lastBilledAt DATETIME")
        }

        migrator.registerMigration("v11_fixed_incomes") { db in
            try Self.addFixedIncomesTable(db)
        }

        migrator.registerMigration("v12_monthly_reports") { db in
            try Self.addMonthlyReportsTable(db)
        }

        migrator.registerMigration("v13_loans") { db in
            try Self.addLoansTable(db)
        }

        migrator.registerMigration("v14_adjustment_category") { db in
            try Self.seedAdjustmentCategory(db)
        }

        migrator.registerMigration("v15_accounts_drop_userid_fk") { db in
            try Self.rebuildAccountsDropUserIdFK(db)
        }

        migrator.registerMigration("v16_reclassify_adjustments") { db in
            // Existing 帳務校正 rows were posted as income/expense and polluted the
            // monthly cash-flow / analytics. Reclassify them to the dedicated
            // `balanceAdjustment` type (direction already credit/debit), which the
            // balance math counts but spending analysis excludes. Net is preserved.
            try db.execute(sql: """
                UPDATE transactions SET type = 'balanceAdjustment'
                WHERE categoryId = 'cat_adjustment'
            """)
        }

        migrator.registerMigration("v17_investments") { db in
            try Self.addInvestmentTables(db)
        }

        migrator.registerMigration("v18_carryover_and_foreign_currency") { db in
            // 預算結轉：上期剩餘/超支帶入本期額度。
            try db.execute(sql: "ALTER TABLE budgets ADD COLUMN carryoverEnabled BOOLEAN NOT NULL DEFAULT 0")
            // 外幣記帳：amount 一律存 TWD（分析口徑不變），原幣金額/幣別另存供顯示。
            try db.execute(sql: "ALTER TABLE transactions ADD COLUMN originalAmount DOUBLE")
            try db.execute(sql: "ALTER TABLE transactions ADD COLUMN originalCurrency TEXT")
        }

        migrator.registerMigration("v19_rebuild_dailySnapshots_drop_users_fk") { db in
            // dailySnapshots kept a FK to `users`, dropped in v2 — every insert
            // failed with "no such table: main.users". Rebuild without the FK
            // (same pattern as the v15 accounts rebuild).
            try db.execute(sql: "PRAGMA defer_foreign_keys = 1")
            try db.execute(sql: """
                CREATE TABLE dailySnapshots_new (
                  id TEXT PRIMARY KEY NOT NULL,
                  userId TEXT NOT NULL DEFAULT 'local',
                  snapshotDate TEXT NOT NULL,
                  totalAssets DOUBLE NOT NULL,
                  totalLiabilities DOUBLE NOT NULL,
                  netWorth DOUBLE NOT NULL,
                  cashBalance DOUBLE NOT NULL,
                  investmentBalance DOUBLE NOT NULL,
                  creditOutstanding DOUBLE NOT NULL,
                  accountBreakdownJson TEXT,
                  createdAt DATETIME NOT NULL,
                  UNIQUE(userId, snapshotDate)
                )
            """)
            try db.execute(sql: """
                INSERT INTO dailySnapshots_new
                SELECT id, COALESCE(userId, 'local'), snapshotDate, totalAssets,
                       totalLiabilities, netWorth, cashBalance, investmentBalance,
                       creditOutstanding, accountBreakdownJson, createdAt
                FROM dailySnapshots
            """)
            try db.execute(sql: "DROP TABLE dailySnapshots")
            try db.execute(sql: "ALTER TABLE dailySnapshots_new RENAME TO dailySnapshots")
        }

        migrator.registerMigration("v20_loan_repayments") { db in
            try addLoanRepaymentsTable(db)
        }

        migrator.registerMigration("v21_trade_journal") { db in
            try addTradeJournalTable(db)
        }

        try migrator.migrate(writer)
    }

    // MARK: - V21: 交易日誌

    /// 入場前評估 + 出場後覆盤，一列一次評估。不綁定 holdings（決策當下不一定
    /// 已持有），symbol/name 直接存。
    private static func addTradeJournalTable(_ db: Database) throws {
        try db.create(table: "tradeJournalEntries") { t in
            t.primaryKey("id", .text).notNull()
            t.column("symbol", .text).notNull()
            t.column("name", .text).notNull()
            t.column("currency", .text).notNull().defaults(to: "TWD")
            t.column("entryReasonNews", .text)
            t.column("entryReasonTechnical", .text)
            t.column("keySupport", .double)
            t.column("keyResistance", .double)
            t.column("entryPrice", .double).notNull()
            t.column("stopLoss", .double)
            t.column("target1", .double)
            t.column("target2", .double)
            t.column("maxLossAmount", .double)
            t.column("decision", .text).notNull().defaults(to: "enter")
            t.column("result", .text)
            t.column("followedPlan", .boolean)
            t.column("emotion", .text)
            t.column("lessonsLearned", .text)
            t.column("closedAt", .datetime)
            t.column("createdAt", .datetime).notNull()
            t.column("updatedAt", .datetime).notNull()
        }
        try db.create(index: "tradeJournal_symbol", on: "tradeJournalEntries", columns: ["symbol"])
    }

    // MARK: - V20: 還款歷史

    /// 每筆還款一列（何時、還多少）。`loans.outstandingAmount` 仍是餘額的
    /// source of truth，歷史列供詳情頁顯示。刪除借還款時 cascade 一併清掉。
    /// // ponytail: 無 CloudKit metadata 欄位 — repayments 尚未納入同步範圍
    private static func addLoanRepaymentsTable(_ db: Database) throws {
        try db.create(table: "loanRepayments") { t in
            t.primaryKey("id", .text).notNull()
            t.column("loanId", .text).notNull().indexed()
                .references("loans", onDelete: .cascade)
            t.column("amount", .double).notNull()
            t.column("repaymentDate", .datetime).notNull()
            t.column("note", .text)
            t.column("createdAt", .datetime).notNull()
        }
    }

    // MARK: - V15: Make `accounts` writable again (我的錢包)

    /// `accounts.userId` had a FK to `users`, but v2 dropped that table — so any
    /// INSERT into accounts fails the FK check. SQLite can't ALTER DROP
    /// CONSTRAINT, so we rebuild the table without the FK (userId kept as a plain
    /// column defaulting to 'local' for this single-user app). Mirrors the v4
    /// transactions rebuild. No rows exist yet, but the copy is kept for safety.
    /// // ponytail: single-user 'local' userId; real identity only when multi-user/cloud matters
    private static func rebuildAccountsDropUserIdFK(_ db: Database) throws {
        try db.execute(sql: "PRAGMA defer_foreign_keys = 1")

        try db.execute(sql: """
            CREATE TABLE accounts_new (
              id TEXT PRIMARY KEY NOT NULL,
              userId TEXT NOT NULL DEFAULT 'local',
              bankCode TEXT NOT NULL,
              bankName TEXT NOT NULL,
              accountNumberEncrypted BLOB,
              accountNumberNonce BLOB,
              accountNumberMasked TEXT,
              accountType TEXT NOT NULL,
              currency TEXT NOT NULL DEFAULT 'TWD',
              currentBalance REAL NOT NULL DEFAULT 0,
              isActive BOOLEAN NOT NULL DEFAULT 1,
              sortOrder INTEGER NOT NULL DEFAULT 0,
              notes TEXT,
              createdAt DATETIME NOT NULL,
              updatedAt DATETIME NOT NULL,
              cloudKitRecordID TEXT,
              cloudKitChangeTag TEXT,
              lastSyncedAt DATETIME,
              syncStatus TEXT NOT NULL DEFAULT 'local'
            )
        """)

        try db.execute(sql: """
            INSERT INTO accounts_new
            SELECT id, userId, bankCode, bankName, accountNumberEncrypted,
                   accountNumberNonce, accountNumberMasked, accountType, currency,
                   currentBalance, isActive, sortOrder, notes, createdAt, updatedAt,
                   cloudKitRecordID, cloudKitChangeTag, lastSyncedAt, syncStatus
            FROM accounts
        """)

        try db.execute(sql: "DROP TABLE accounts")
        try db.execute(sql: "ALTER TABLE accounts_new RENAME TO accounts")
        try db.create(index: "accounts_userId", on: "accounts", columns: ["userId"])
        try db.create(index: "accounts_syncStatus", on: "accounts", columns: ["syncStatus"])
    }

    // MARK: - V13: Loans (借還款 — lending / borrowing)

    /// Standalone ledger for money the user lent out (`kind = 'lend'`, a
    /// receivable) or borrowed (`kind = 'borrow'`, a payable). Loans do not post
    /// income/expense transactions; `outstandingAmount` is decremented as the
    /// user records repayments. Carries the standard CloudKit metadata columns.
    private static func addLoansTable(_ db: Database) throws {
        try db.create(table: "loans") { t in
            t.primaryKey("id", .text).notNull()
            t.column("kind", .text).notNull()                  // lend | borrow
            t.column("counterparty", .text).notNull()
            t.column("principal", .double).notNull()
            t.column("outstandingAmount", .double).notNull()
            t.column("currency", .text).notNull().defaults(to: "TWD")
            t.column("loanDate", .datetime).notNull()
            t.column("dueDate", .datetime)
            t.column("note", .text)
            t.column("status", .text).notNull().defaults(to: "outstanding")  // outstanding | settled
            t.column("createdAt", .datetime).notNull()
            t.column("updatedAt", .datetime).notNull()
            t.column("cloudKitRecordID", .text)
            t.column("cloudKitChangeTag", .text)
            t.column("lastSyncedAt", .datetime)
            t.column("syncStatus", .text).notNull().defaults(to: "local")
        }
        try db.create(index: "loans_status", on: "loans", columns: ["status"])
        try db.create(index: "loans_kind_status", on: "loans", columns: ["kind", "status"])
        try db.create(index: "loans_syncStatus", on: "loans", columns: ["syncStatus"])
    }

    // MARK: - V17: Investments (持倉 + 交易)

    /// `holdings` = one row per tracked instrument with a manually-maintained
    /// `currentPrice`. `investmentTrades` = the buy/sell history (source of truth
    /// for position size, cost basis and P&L). CloudKit metadata columns are
    /// present for forward-compat, but the repos don't enqueue yet (sync off).
    private static func addInvestmentTables(_ db: Database) throws {
        try db.create(table: "holdings") { t in
            t.primaryKey("id", .text).notNull()
            t.column("symbol", .text).notNull()
            t.column("name", .text).notNull()
            t.column("assetType", .text).notNull()   // stock | etf | fund | crypto | other
            t.column("currentPrice", .double).notNull().defaults(to: 0)
            t.column("currency", .text).notNull().defaults(to: "TWD")
            t.column("createdAt", .datetime).notNull()
            t.column("updatedAt", .datetime).notNull()
            t.column("cloudKitRecordID", .text)
            t.column("cloudKitChangeTag", .text)
            t.column("lastSyncedAt", .datetime)
            t.column("syncStatus", .text).notNull().defaults(to: "local")
        }
        try db.create(index: "holdings_symbol", on: "holdings", columns: ["symbol"])

        try db.create(table: "investmentTrades") { t in
            t.primaryKey("id", .text).notNull()
            t.column("holdingId", .text).notNull().references("holdings", onDelete: .cascade)
            t.column("side", .text).notNull()        // buy | sell
            t.column("quantity", .double).notNull()
            t.column("price", .double).notNull()
            t.column("fee", .double).notNull().defaults(to: 0)
            t.column("tradeDate", .datetime).notNull()
            t.column("note", .text)
            t.column("createdAt", .datetime).notNull()
            t.column("updatedAt", .datetime).notNull()
            t.column("cloudKitRecordID", .text)
            t.column("cloudKitChangeTag", .text)
            t.column("lastSyncedAt", .datetime)
            t.column("syncStatus", .text).notNull().defaults(to: "local")
        }
        try db.create(index: "investmentTrades_holding", on: "investmentTrades", columns: ["holdingId"])
        try db.create(index: "investmentTrades_date", on: "investmentTrades", columns: ["tradeDate"])
    }

    // MARK: - V14: 帳務校正 category

    /// A dedicated system category for balance-adjustment entries. Its
    /// `transactionType` is the custom value "adjustment" so it never shows in
    /// the normal expense/income category pickers (which filter on
    /// "expense"/"income"), while adjustment transactions still reference it for
    /// traceability in reports and analytics.
    private static func seedAdjustmentCategory(_ db: Database) throws {
        try db.execute(
            sql: """
                INSERT OR IGNORE INTO categories
                (id, name, icon, colorHex, transactionType, isSystem, sortOrder, createdAt)
                VALUES ('cat_adjustment', '帳務校正', 'equal.circle.fill', '#7F8C8D', 'adjustment', 1, 80, ?)
            """,
            arguments: [Date()]
        )
    }

    // MARK: - V2: Strip auto-capture tables (Phase 1 of manual pivot)

    /// Drops all tables related to email/sync/auth/parsing that are no longer needed
    /// after the pivot to manual-only accounting. CloudKit metadata columns are added
    /// in a later migration during Phase 2 (identity & sync foundation).
    private static func stripToManual(_ db: Database) throws {
        // Drop in FK-safe order: reference holders before referenced tables.
        // SQLite tolerates dropping FK targets even with foreign_keys = ON,
        // but we order defensively in case enforcement is stricter on a future runtime.
        for table in [
            "reviewQueue",          // refs transactions, transactionEvents
            "syncLogs",             // refs syncJobs
            "syncJobs",             // refs users
            "transactionEvents",    // referenced by transactions.eventId (now dangling, set to NULL on manual entries)
            "parserTemplates",
            "users"                 // referenced by accounts.userId, syncJobs.userId, dailySnapshots.userId
        ] {
            try db.execute(sql: "DROP TABLE IF EXISTS \(table)")
        }
    }

    // MARK: - V3: CloudKit metadata (Phase 2 of manual pivot)

    /// Adds CloudKit-tracking columns to every synced table and creates the
    /// syncQueue table that buffers pending pushes when offline.
    ///
    /// Each synced row carries:
    ///   - `cloudKitRecordID`  — server-side record identifier (set after first push)
    ///   - `cloudKitChangeTag` — server-side change tag for optimistic concurrency
    ///   - `lastSyncedAt`      — UTC timestamp of last successful sync
    ///   - `syncStatus`        — local|pendingPush|synced|conflicted (see SyncStatus.swift)
    private static func addCloudKitMetadata(_ db: Database) throws {
        let syncedTables = ["transactions", "categories", "accounts", "cards"]
        for table in syncedTables {
            try db.execute(sql: "ALTER TABLE \(table) ADD COLUMN cloudKitRecordID TEXT")
            try db.execute(sql: "ALTER TABLE \(table) ADD COLUMN cloudKitChangeTag TEXT")
            try db.execute(sql: "ALTER TABLE \(table) ADD COLUMN lastSyncedAt DATETIME")
            try db.execute(sql: "ALTER TABLE \(table) ADD COLUMN syncStatus TEXT NOT NULL DEFAULT 'local'")
            try db.execute(sql: "CREATE INDEX IF NOT EXISTS \(table)_syncStatus ON \(table)(syncStatus)")
        }

        try db.create(table: "syncQueue") { t in
            t.primaryKey("id", .text).notNull()
            t.column("recordType", .text).notNull()      // "transaction", "category", "account", "card"
            t.column("rowId", .text).notNull()            // FK to the row in its table
            t.column("operation", .text).notNull()        // "upsert" | "delete"
            t.column("payload", .blob)                    // optional cached CKRecord encoding
            t.column("createdAt", .datetime).notNull()
            t.column("retryCount", .integer).notNull().defaults(to: 0)
            t.column("lastError", .text)
        }
        try db.create(index: "syncQueue_recordType", on: "syncQueue", columns: ["recordType", "rowId"])
        try db.create(index: "syncQueue_createdAt", on: "syncQueue", columns: ["createdAt"])
    }

    // MARK: - V4: Drop dangling eventId FK from transactions

    /// `transactions.eventId` had a FK to `transactionEvents`, but v2 dropped that
    /// table — so any INSERT into transactions fails with "no such table".
    /// SQLite can't ALTER TABLE DROP CONSTRAINT, so we rebuild the table:
    ///   create new without eventId → copy → drop old → rename.
    /// `defer_foreign_keys = 1` permits this inside a single transaction.
    private static func dropEventIdFK(_ db: Database) throws {
        try db.execute(sql: "PRAGMA defer_foreign_keys = 1")

        try db.execute(sql: """
            CREATE TABLE transactions_new (
              id TEXT PRIMARY KEY NOT NULL,
              accountId TEXT REFERENCES accounts,
              cardId TEXT REFERENCES cards,
              categoryId TEXT REFERENCES categories,
              type TEXT NOT NULL,
              amount REAL NOT NULL,
              currency TEXT NOT NULL DEFAULT 'TWD',
              direction TEXT NOT NULL,
              merchantName TEXT,
              description TEXT,
              transactionDate DATETIME NOT NULL,
              settlementStatus TEXT NOT NULL DEFAULT 'none',
              isConfirmed INTEGER NOT NULL DEFAULT 0,
              isManuallyEdited INTEGER NOT NULL DEFAULT 0,
              confidenceScore REAL,
              parsingTier TEXT,
              contentHash TEXT NOT NULL UNIQUE,
              pairedTransferId TEXT REFERENCES transactions,
              tagsJson TEXT,
              bankCode TEXT,
              cardLast4 TEXT,
              createdAt DATETIME NOT NULL,
              updatedAt DATETIME NOT NULL,
              cloudKitRecordID TEXT,
              cloudKitChangeTag TEXT,
              lastSyncedAt DATETIME,
              syncStatus TEXT NOT NULL DEFAULT 'local'
            )
        """)

        try db.execute(sql: """
            INSERT INTO transactions_new
              (id, accountId, cardId, categoryId, type, amount, currency, direction,
               merchantName, description, transactionDate, settlementStatus,
               isConfirmed, isManuallyEdited, confidenceScore, parsingTier,
               contentHash, pairedTransferId, tagsJson, bankCode, cardLast4,
               createdAt, updatedAt, cloudKitRecordID, cloudKitChangeTag,
               lastSyncedAt, syncStatus)
            SELECT id, accountId, cardId, categoryId, type, amount, currency, direction,
                   merchantName, description, transactionDate, settlementStatus,
                   isConfirmed, isManuallyEdited, confidenceScore, parsingTier,
                   contentHash, pairedTransferId, tagsJson, bankCode, cardLast4,
                   createdAt, updatedAt, cloudKitRecordID, cloudKitChangeTag,
                   lastSyncedAt, syncStatus
            FROM transactions
        """)

        try db.execute(sql: "DROP TABLE transactions")
        try db.execute(sql: "ALTER TABLE transactions_new RENAME TO transactions")

        try db.execute(sql: "CREATE INDEX transactions_date ON transactions(transactionDate)")
        try db.execute(sql: "CREATE INDEX transactions_accountDate ON transactions(accountId, transactionDate)")
        try db.execute(sql: "CREATE INDEX transactions_confirmed ON transactions(isConfirmed)")
        try db.execute(sql: "CREATE INDEX transactions_syncStatus ON transactions(syncStatus)")
    }

    // MARK: - V5: Budgets

    /// Monthly per-category budgets. `categoryId` nullable — null means "total
    /// budget across all expense categories". `monthlyAmount` is fixed per
    /// budget; the current period is always the calendar month at query time.
    /// Includes CloudKit metadata columns so sync engine treats it like other
    /// synced tables.
    private static func addBudgetsTable(_ db: Database) throws {
        try db.create(table: "budgets") { t in
            t.primaryKey("id", .text).notNull()
            t.column("categoryId", .text).references("categories")
            t.column("monthlyAmount", .double).notNull()
            t.column("createdAt", .datetime).notNull()
            t.column("updatedAt", .datetime).notNull()
            t.column("cloudKitRecordID", .text)
            t.column("cloudKitChangeTag", .text)
            t.column("lastSyncedAt", .datetime)
            t.column("syncStatus", .text).notNull().defaults(to: "local")
        }
        // Ensure one budget per category (null categoryId stays single-instance via app logic).
        try db.create(
            index: "budgets_category_unique",
            on: "budgets",
            columns: ["categoryId"],
            options: .unique
        )
        try db.create(index: "budgets_syncStatus", on: "budgets", columns: ["syncStatus"])
    }

    // MARK: - V6: Rename "消費" → "購物" and merge with cat_shopping

    /// Per user request: the cart-icon catch-all chip should read "購物" not
    /// "消費". Since cat_shopping already exists with the same intent, merge:
    ///   1. Reassign any rows referencing cat_shopping to cat_expense
    ///   2. Delete cat_shopping
    ///   3. Rename cat_expense's display name to "購物"
    /// cat_expense keeps sortOrder=0 so it stays the first chip in the picker.
    private static func renameExpenseToShopping(_ db: Database) throws {
        // Move transactions
        try db.execute(sql: """
            UPDATE transactions SET categoryId = 'cat_expense'
            WHERE categoryId = 'cat_shopping'
        """)

        // Budget table has UNIQUE(categoryId) — if both exist, prefer the
        // cat_expense one and drop the cat_shopping one before reassigning.
        try db.execute(sql: """
            DELETE FROM budgets
            WHERE categoryId = 'cat_shopping'
              AND EXISTS (SELECT 1 FROM budgets WHERE categoryId = 'cat_expense')
        """)
        try db.execute(sql: """
            UPDATE budgets SET categoryId = 'cat_expense'
            WHERE categoryId = 'cat_shopping'
        """)

        // Clear any parentId references before deleting
        try db.execute(sql: """
            UPDATE categories SET parentId = NULL WHERE parentId = 'cat_shopping'
        """)
        try db.execute(sql: "DELETE FROM categories WHERE id = 'cat_shopping'")

        // Rename the catch-all
        try db.execute(sql: """
            UPDATE categories SET name = '購物' WHERE id = 'cat_expense'
        """)
    }

    // MARK: - V7: Budget reset schedule

    /// Per-budget reset day-of-month + time-of-day. Defaults are (day=1, 00:00)
    /// so existing budgets behave exactly as before. Useful for matching credit
    /// card billing cycles (e.g. reset on the 25th at 09:00).
    private static func addBudgetResetSchedule(_ db: Database) throws {
        try db.execute(sql: "ALTER TABLE budgets ADD COLUMN resetDayOfMonth INTEGER NOT NULL DEFAULT 1")
        try db.execute(sql: "ALTER TABLE budgets ADD COLUMN resetHour INTEGER NOT NULL DEFAULT 0")
        try db.execute(sql: "ALTER TABLE budgets ADD COLUMN resetMinute INTEGER NOT NULL DEFAULT 0")
    }

    // MARK: - V8: Transaction items

    /// Free-text field for what was bought, separate from the existing
    /// `description` / 備註 column. Most useful for grocery / multi-item
    /// receipts where the user wants to remember the contents.
    private static func addTransactionItems(_ db: Database) throws {
        try db.execute(sql: "ALTER TABLE transactions ADD COLUMN items TEXT")
    }

    // MARK: - V9: Subscriptions

    /// Manual list of recurring services the user pays for (Netflix, ChatGPT,
    /// iCloud+, etc.). Cycle is monthly or yearly; billingDay is 1-31 for
    /// monthly, 1-366 ordinal-day for yearly.
    private static func addSubscriptionsTable(_ db: Database) throws {
        try db.create(table: "subscriptions") { t in
            t.primaryKey("id", .text).notNull()
            t.column("name", .text).notNull()
            t.column("amount", .double).notNull()
            t.column("currency", .text).notNull().defaults(to: "TWD")
            t.column("cycle", .text).notNull().defaults(to: "monthly")  // monthly | yearly
            t.column("billingDay", .integer).notNull().defaults(to: 1)
            t.column("billingMonth", .integer)  // for yearly cycle: 1-12
            t.column("categoryId", .text).references("categories")
            t.column("trialEndsAt", .datetime)
            t.column("status", .text).notNull().defaults(to: "active")  // active | paused | cancelled
            t.column("startedAt", .datetime).notNull()
            t.column("cancelledAt", .datetime)
            t.column("notes", .text)
            t.column("websiteUrl", .text)
            t.column("createdAt", .datetime).notNull()
            t.column("updatedAt", .datetime).notNull()
            t.column("cloudKitRecordID", .text)
            t.column("cloudKitChangeTag", .text)
            t.column("lastSyncedAt", .datetime)
            t.column("syncStatus", .text).notNull().defaults(to: "local")
        }
        try db.create(index: "subscriptions_status", on: "subscriptions", columns: ["status"])
        try db.create(index: "subscriptions_syncStatus", on: "subscriptions", columns: ["syncStatus"])
    }

    // MARK: - V11: Fixed incomes

    /// Monthly recurring income sources. These mirror subscriptions, but post
    /// confirmed income transactions instead of expenses.
    private static func addFixedIncomesTable(_ db: Database) throws {
        try db.create(table: "fixedIncomes") { t in
            t.primaryKey("id", .text).notNull()
            t.column("name", .text).notNull()
            t.column("amount", .double).notNull()
            t.column("currency", .text).notNull().defaults(to: "TWD")
            t.column("payday", .integer).notNull().defaults(to: 1)
            t.column("categoryId", .text).references("categories")
            t.column("status", .text).notNull().defaults(to: "active")
            t.column("startedAt", .datetime).notNull()
            t.column("endedAt", .datetime)
            t.column("lastPostedAt", .datetime)
            t.column("notes", .text)
            t.column("createdAt", .datetime).notNull()
            t.column("updatedAt", .datetime).notNull()
            t.column("cloudKitRecordID", .text)
            t.column("cloudKitChangeTag", .text)
            t.column("lastSyncedAt", .datetime)
            t.column("syncStatus", .text).notNull().defaults(to: "local")
        }
        try db.create(index: "fixedIncomes_status", on: "fixedIncomes", columns: ["status"])
        try db.create(index: "fixedIncomes_syncStatus", on: "fixedIncomes", columns: ["syncStatus"])
    }

    // MARK: - V12: Monthly reports

    /// Generated report snapshots. One row per month; reports preserve the
    /// generated state even if the user later backfills older transactions.
    private static func addMonthlyReportsTable(_ db: Database) throws {
        try db.create(table: "monthlyReports") { t in
            t.primaryKey("id", .text).notNull()
            t.column("year", .integer).notNull()
            t.column("month", .integer).notNull()
            t.column("generatedAt", .datetime).notNull()
            t.column("incomeTotal", .double).notNull()
            t.column("expenseTotal", .double).notNull()
            t.column("surplus", .double).notNull()
            t.column("savingsRate", .double).notNull()
            t.column("previousIncomeTotal", .double).notNull().defaults(to: 0)
            t.column("previousExpenseTotal", .double).notNull().defaults(to: 0)
            t.column("previousSurplus", .double).notNull().defaults(to: 0)
            t.column("topCategoryName", .text)
            t.column("topCategoryAmount", .double).notNull().defaults(to: 0)
            t.column("topMerchantName", .text)
            t.column("topMerchantAmount", .double).notNull().defaults(to: 0)
            t.column("insightJson", .text).notNull()
            t.column("snapshotJson", .text).notNull()
            t.column("createdAt", .datetime).notNull()
            t.column("updatedAt", .datetime).notNull()
        }
        try db.create(
            index: "monthlyReports_year_month_unique",
            on: "monthlyReports",
            columns: ["year", "month"],
            options: .unique
        )
        try db.create(index: "monthlyReports_generatedAt", on: "monthlyReports", columns: ["generatedAt"])
    }

    // MARK: - V1 Schema

    private static func createV1Schema(_ db: Database) throws {

        // MARK: users
        try db.create(table: "users") { t in
            t.primaryKey("id", .text).notNull()
            t.column("email", .text).notNull().unique()
            t.column("displayName", .text)
            t.column("gmailSyncEnabled", .boolean).notNull().defaults(to: true)
            t.column("lastSyncAt", .datetime)
            t.column("createdAt", .datetime).notNull()
            t.column("updatedAt", .datetime).notNull()
        }

        // MARK: accounts
        try db.create(table: "accounts") { t in
            t.primaryKey("id", .text).notNull()
            t.column("userId", .text).notNull().references("users", onDelete: .cascade)
            t.column("bankCode", .text).notNull()
            t.column("bankName", .text).notNull()
            t.column("accountNumberEncrypted", .blob)
            t.column("accountNumberNonce", .blob)
            t.column("accountNumberMasked", .text)
            t.column("accountType", .text).notNull()   // checking|savings|investment|cash|eWallet
            t.column("currency", .text).notNull().defaults(to: "TWD")
            t.column("currentBalance", .double).notNull().defaults(to: 0)
            t.column("isActive", .boolean).notNull().defaults(to: true)
            t.column("sortOrder", .integer).notNull().defaults(to: 0)
            t.column("notes", .text)
            t.column("createdAt", .datetime).notNull()
            t.column("updatedAt", .datetime).notNull()
        }
        try db.create(index: "accounts_userId", on: "accounts", columns: ["userId"])

        // MARK: cards
        try db.create(table: "cards") { t in
            t.primaryKey("id", .text).notNull()
            t.column("accountId", .text).notNull().references("accounts", onDelete: .cascade)
            t.column("cardName", .text).notNull()
            t.column("bankCode", .text).notNull()
            t.column("cardLast4", .text)
            t.column("cardType", .text).notNull()  // visa|mastercard|jcb|unionpay
            t.column("creditLimit", .double)
            t.column("billingDay", .integer)
            t.column("paymentDueDay", .integer)
            t.column("outstandingBalance", .double).notNull().defaults(to: 0)
            t.column("pendingBalance", .double).notNull().defaults(to: 0)
            t.column("isActive", .boolean).notNull().defaults(to: true)
            t.column("createdAt", .datetime).notNull()
            t.column("updatedAt", .datetime).notNull()
        }
        try db.create(index: "cards_accountId", on: "cards", columns: ["accountId"])

        // MARK: categories
        try db.create(table: "categories") { t in
            t.primaryKey("id", .text).notNull()
            t.column("name", .text).notNull()
            t.column("icon", .text)         // SF Symbol name
            t.column("colorHex", .text)
            t.column("transactionType", .text)  // expense|income|transfer|investment|creditPayment
            t.column("parentId", .text).references("categories")
            t.column("isSystem", .boolean).notNull().defaults(to: true)
            t.column("sortOrder", .integer).notNull().defaults(to: 0)
            t.column("createdAt", .datetime).notNull()
        }

        // MARK: parser_templates
        try db.create(table: "parserTemplates") { t in
            t.primaryKey("id", .text).notNull()
            t.column("bankCode", .text).notNull()
            t.column("bankName", .text).notNull()
            t.column("templateName", .text).notNull()
            t.column("senderPattern", .text).notNull()
            t.column("subjectPattern", .text)
            t.column("bodyPatternsJson", .text).notNull()   // JSON array of regex strings
            t.column("fieldMappingsJson", .text).notNull()  // JSON: capture group -> field name
            t.column("transactionType", .text)
            t.column("priority", .integer).notNull().defaults(to: 0)
            t.column("isActive", .boolean).notNull().defaults(to: true)
            t.column("version", .integer).notNull().defaults(to: 1)
            t.column("successCount", .integer).notNull().defaults(to: 0)
            t.column("failCount", .integer).notNull().defaults(to: 0)
            t.column("createdAt", .datetime).notNull()
            t.column("updatedAt", .datetime).notNull()
        }
        try db.create(index: "parserTemplates_bankCode", on: "parserTemplates", columns: ["bankCode", "isActive"])

        // MARK: transaction_events (raw email data)
        try db.create(table: "transactionEvents") { t in
            t.primaryKey("id", .text).notNull()
            t.column("gmailMessageId", .text).unique()
            t.column("threadId", .text)
            t.column("fromAddress", .text).notNull()
            t.column("subject", .text)
            t.column("bodyEncrypted", .blob)
            t.column("bodyNonce", .blob)
            t.column("bodySnippet", .text)      // Plain text preview, NOT encrypted
            t.column("receivedAt", .datetime).notNull()
            t.column("bankCode", .text)
            t.column("parseStatus", .text).notNull().defaults(to: "pending")
            // pending|parsed|failed|skipped
            t.column("errorMessage", .text)
            t.column("retryCount", .integer).notNull().defaults(to: 0)
            t.column("createdAt", .datetime).notNull()
        }
        try db.create(index: "transactionEvents_parseStatus", on: "transactionEvents", columns: ["parseStatus"])
        try db.create(index: "transactionEvents_receivedAt", on: "transactionEvents", columns: ["receivedAt"])

        // MARK: transactions (confirmed records)
        try db.create(table: "transactions") { t in
            t.primaryKey("id", .text).notNull()
            t.column("eventId", .text).references("transactionEvents")
            t.column("accountId", .text).references("accounts")
            t.column("cardId", .text).references("cards")
            t.column("categoryId", .text).references("categories")
            t.column("type", .text).notNull()
            // expense|income|internalTransfer|investmentDeposit|investmentWithdraw|
            // creditCardCharge|creditCardPayment|refund|fee|withdrawal
            t.column("amount", .double).notNull()
            t.column("currency", .text).notNull().defaults(to: "TWD")
            t.column("direction", .text).notNull()  // debit|credit
            t.column("merchantName", .text)
            t.column("description", .text)
            t.column("transactionDate", .datetime).notNull()
            t.column("settlementStatus", .text).notNull().defaults(to: "none")
            // none|pending|posted|settled
            t.column("isConfirmed", .boolean).notNull().defaults(to: false)
            t.column("isManuallyEdited", .boolean).notNull().defaults(to: false)
            t.column("confidenceScore", .double)
            t.column("parsingTier", .text)  // template|ruleEngine|keyword|manual
            t.column("contentHash", .text).notNull().unique()
            t.column("pairedTransferId", .text).references("transactions")
            t.column("tagsJson", .text)
            t.column("bankCode", .text)
            t.column("cardLast4", .text)
            t.column("createdAt", .datetime).notNull()
            t.column("updatedAt", .datetime).notNull()
        }
        try db.create(index: "transactions_date", on: "transactions", columns: ["transactionDate"])
        try db.create(index: "transactions_accountDate", on: "transactions", columns: ["accountId", "transactionDate"])
        try db.create(index: "transactions_hash", on: "transactions", columns: ["contentHash"])
        try db.create(index: "transactions_confirmed", on: "transactions", columns: ["isConfirmed"])

        // MARK: review_queue
        try db.create(table: "reviewQueue") { t in
            t.primaryKey("id", .text).notNull()
            t.column("transactionId", .text).references("transactions", onDelete: .cascade)
            t.column("eventId", .text).references("transactionEvents")
            t.column("reason", .text).notNull()
            // lowConfidence|duplicateSuspect|unknownType|parseError|missingAccount
            t.column("reasonDetail", .text)
            t.column("suggestedDataJson", .text)  // JSON with parser's best guess
            t.column("priority", .integer).notNull().defaults(to: 0)
            t.column("status", .text).notNull().defaults(to: "pending")
            // pending|approved|rejected|edited
            t.column("resolvedAt", .datetime)
            t.column("resolution", .text)
            t.column("createdAt", .datetime).notNull()
        }
        try db.create(index: "reviewQueue_status", on: "reviewQueue", columns: ["status"])
        try db.create(index: "reviewQueue_priority", on: "reviewQueue", columns: ["status", "priority"])

        // MARK: sync_jobs
        try db.create(table: "syncJobs") { t in
            t.primaryKey("id", .text).notNull()
            t.column("userId", .text).references("users", onDelete: .cascade)
            t.column("jobType", .text).notNull()
            // full|incremental|metadataOnly
            t.column("triggeredBy", .text).notNull()
            // foreground|bgAppRefresh|bgProcessing|manual
            t.column("status", .text).notNull().defaults(to: "pending")
            // pending|running|completed|failed|cancelled
            t.column("startedAt", .datetime)
            t.column("completedAt", .datetime)
            t.column("messagesFound", .integer).notNull().defaults(to: 0)
            t.column("messagesParsed", .integer).notNull().defaults(to: 0)
            t.column("messagesFailed", .integer).notNull().defaults(to: 0)
            t.column("errorMessage", .text)
            t.column("checkpointJson", .text)  // resume data for interrupted jobs
            t.column("createdAt", .datetime).notNull()
        }
        try db.create(index: "syncJobs_status", on: "syncJobs", columns: ["status", "createdAt"])

        // MARK: sync_logs
        try db.create(table: "syncLogs") { t in
            t.primaryKey("id", .text).notNull()
            t.column("syncJobId", .text).references("syncJobs", onDelete: .cascade)
            t.column("level", .text).notNull()  // info|warning|error
            t.column("message", .text).notNull()
            t.column("metadataJson", .text)
            t.column("createdAt", .datetime).notNull()
        }
        try db.create(index: "syncLogs_jobId", on: "syncLogs", columns: ["syncJobId"])

        // MARK: daily_snapshots
        try db.create(table: "dailySnapshots") { t in
            t.primaryKey("id", .text).notNull()
            t.column("userId", .text).references("users", onDelete: .cascade)
            t.column("snapshotDate", .text).notNull()  // YYYY-MM-DD
            t.column("totalAssets", .double).notNull()
            t.column("totalLiabilities", .double).notNull()
            t.column("netWorth", .double).notNull()
            t.column("cashBalance", .double).notNull()
            t.column("investmentBalance", .double).notNull()
            t.column("creditOutstanding", .double).notNull()
            t.column("accountBreakdownJson", .text)
            t.column("createdAt", .datetime).notNull()
            t.uniqueKey(["userId", "snapshotDate"])
        }
    }

    // MARK: - Seed Default Categories

    private static func seedDefaultCategories(_ db: Database) throws {
        let now = Date()
        let categories: [(id: String, name: String, icon: String, color: String, type: String, order: Int)] = [
            ("cat_expense",       "消費",       "cart.fill",               "#FF4444", "expense",        0),
            ("cat_food",          "餐飲",        "fork.knife",              "#FF7744", "expense",        1),
            ("cat_transport",     "交通",        "car.fill",                "#FF9944", "expense",        2),
            ("cat_shopping",      "購物",        "bag.fill",                "#FFBB44", "expense",        3),
            ("cat_entertainment", "娛樂",        "gamecontroller.fill",     "#FFDD44", "expense",        4),
            ("cat_medical",       "醫療",        "cross.fill",              "#44BBFF", "expense",        5),
            ("cat_utility",       "水電費",      "bolt.fill",               "#4488FF", "expense",        6),
            ("cat_subscription",  "訂閱服務",    "arrow.clockwise",         "#8844FF", "expense",        7),
            ("cat_income",        "收入",        "arrow.down.circle.fill",  "#44AA44", "income",         10),
            ("cat_salary",        "薪資",        "building.2.fill",         "#44CC44", "income",         11),
            ("cat_investment_income", "投資收益", "chart.line.uptrend.xyaxis", "#44DDAA", "income",      12),
            ("cat_transfer",      "轉帳",        "arrow.left.arrow.right",  "#4488BB", "internalTransfer", 20),
            ("cat_investment",    "投資入金",    "chart.xyaxis.line",       "#8844CC", "investmentDeposit", 30),
            ("cat_credit_payment","信用卡繳款",  "creditcard.fill",         "#FF8800", "creditCardPayment", 40),
            ("cat_refund",        "退款",        "arrow.uturn.left",        "#44BBBB", "refund",         50),
            ("cat_fee",           "手續費",      "percent",                 "#999999", "fee",            60),
            ("cat_other",         "其他",        "ellipsis.circle",         "#AAAAAA", "expense",        99),
        ]
        for cat in categories {
            try db.execute(
                sql: """
                    INSERT OR IGNORE INTO categories
                    (id, name, icon, colorHex, transactionType, isSystem, sortOrder, createdAt)
                    VALUES (?, ?, ?, ?, ?, 1, ?, ?)
                """,
                arguments: [cat.id, cat.name, cat.icon, cat.color, cat.type, cat.order, now]
            )
        }
    }
}
