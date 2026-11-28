import Foundation

extension Locale {
    var ratiocinatorUsesEnglish: Bool {
        identifier.lowercased().hasPrefix("en")
    }
}

extension AppLanguage {
    static var current: AppLanguage {
        AppLanguage(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? system.rawValue) ?? .system
    }

    static var currentLocale: Locale {
        current.locale ?? .current
    }
}

extension String {
    func localizedCategoryName(locale: Locale) -> String {
        guard locale.ratiocinatorUsesEnglish else { return self }
        switch self {
        case "全部支出": return "All Expenses"
        case "未分類": return "Uncategorized"
        case "未知": return "Unknown"
        case "未知商家": return "Unknown Merchant"
        case "消費", "購物": return "Shopping"
        case "餐飲", "飲食": return "Food"
        case "交通": return "Transport"
        case "娛樂": return "Entertainment"
        case "帳單": return "Bills"
        case "水電費": return "Utilities"
        case "醫療": return "Medical"
        case "訂閱", "訂閱費", "訂閱服務": return "Subscriptions"
        case "薪資", "薪水": return "Salary"
        case "收入": return "Income"
        case "接案收入", "接案": return "Freelance"
        case "投資收益", "配息": return "Investment Income"
        case "退款": return "Refund"
        case "轉帳": return "Transfer"
        case "家人轉帳": return "Family Transfer"
        case "其他": return "Other"
        default: return self
        }
    }
}

extension Category {
    func displayName(locale: Locale) -> String {
        name.localizedCategoryName(locale: locale)
    }
}

extension TransactionType {
    func displayName(locale: Locale) -> String {
        guard locale.ratiocinatorUsesEnglish else { return displayName }
        switch self {
        case .expense: return "Expense"
        case .income: return "Income"
        case .internalTransfer: return "Transfer"
        case .investmentDeposit: return "Investment Deposit"
        case .investmentWithdraw: return "Investment Withdrawal"
        case .creditCardCharge: return "Card Charge"
        case .creditCardPayment: return "Card Payment"
        case .refund: return "Refund"
        case .fee: return "Fee"
        case .withdrawal: return "Withdrawal"
        case .balanceAdjustment: return "Balance Adjustment"
        case .unknown: return "Unknown"
        }
    }
}

extension Subscription.Cycle {
    func displayName(locale: Locale) -> String {
        guard locale.ratiocinatorUsesEnglish else { return displayName }
        switch self {
        case .weekly: return "Weekly"
        case .monthly: return "Monthly"
        case .quarterly: return "Quarterly"
        case .yearly: return "Yearly"
        }
    }
}

extension Subscription.Status {
    func displayName(locale: Locale) -> String {
        guard locale.ratiocinatorUsesEnglish else { return displayName }
        switch self {
        case .active: return "Active"
        case .paused: return "Paused"
        case .cancelled: return "Cancelled"
        }
    }
}

extension FixedIncome.Status {
    func displayName(locale: Locale) -> String {
        guard locale.ratiocinatorUsesEnglish else { return displayName }
        switch self {
        case .active: return "Active"
        case .paused: return "Paused"
        case .ended: return "Ended"
        }
    }
}

extension AccountType {
    func displayName(locale: Locale) -> String {
        guard locale.ratiocinatorUsesEnglish else { return displayName }
        switch self {
        case .checking:   return "Checking"
        case .savings:    return "Savings"
        case .investment: return "Investment"
        case .cash:       return "Cash"
        case .eWallet:    return "E-Wallet"
        }
    }
}

extension Holding.AssetType {
    func displayName(locale: Locale) -> String {
        guard locale.ratiocinatorUsesEnglish else { return displayName }
        switch self {
        case .stock:  return "Stock"
        case .etf:    return "ETF"
        case .fund:   return "Fund"
        case .crypto: return "Crypto"
        case .other:  return "Other"
        }
    }
}

extension InvestmentTrade.Side {
    func displayName(locale: Locale) -> String {
        guard locale.ratiocinatorUsesEnglish else { return displayName }
        switch self {
        case .buy:  return "Buy"
        case .sell: return "Sell"
        }
    }
}

extension Loan.Kind {
    func displayName(locale: Locale) -> String {
        guard locale.ratiocinatorUsesEnglish else { return displayName }
        switch self {
        case .lend:   return "Lent"
        case .borrow: return "Borrowed"
        }
    }
}

extension Loan.Status {
    func displayName(locale: Locale) -> String {
        guard locale.ratiocinatorUsesEnglish else { return displayName }
        switch self {
        case .outstanding: return "Outstanding"
        case .settled:     return "Settled"
        }
    }
}

enum RatiocinatorL10n {
    static func itemCount(_ count: Int, singular: String, plural: String, zhUnit: String, locale: Locale) -> String {
        if locale.ratiocinatorUsesEnglish {
            return "\(count) \(count == 1 ? singular : plural)"
        }
        return "\(count) \(zhUnit)"
    }

    static func daysLabel(_ days: Int, locale: Locale) -> String {
        if locale.ratiocinatorUsesEnglish {
            if days == 0 { return "Today" }
            if days == 1 { return "Tomorrow" }
            if days < 0 { return "Overdue" }
            return "\(days) days"
        }
        if days == 0 { return "今天" }
        if days == 1 { return "明天" }
        if days < 0 { return "過期" }
        return "\(days) 天"
    }
}

extension TradeJournalEntry.Decision {
    func displayName(locale: Locale) -> String {
        guard locale.ratiocinatorUsesEnglish else { return displayName }
        switch self {
        case .enter: return "Entered"
        case .skip:  return "Skipped"
        }
    }
}

extension TradeJournalEntry.Result {
    func displayName(locale: Locale) -> String {
        guard locale.ratiocinatorUsesEnglish else { return displayName }
        switch self {
        case .profit:    return "Profit"
        case .loss:      return "Loss"
        case .breakeven: return "Breakeven"
        }
    }
}

extension TradeJournalEntry.Emotion {
    func displayName(locale: Locale) -> String {
        guard locale.ratiocinatorUsesEnglish else { return displayName }
        switch self {
        case .greed:      return "Greed"
        case .fear:       return "Fear"
        case .impatience: return "Impatience"
        case .calm:       return "Calm"
        }
    }
}
