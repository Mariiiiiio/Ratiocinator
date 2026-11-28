import Foundation
@preconcurrency import GRDB

/// 交易日誌：入場前的評估（消息面/技術面理由、關鍵價位、風險回報比、建議倉位）
/// 與出場後的覆盤（結果、有沒有照計畫、情緒、學到什麼）。
///
/// 不綁定既有 Holding — 選股當下不一定已經持有，日誌是「這筆要不要做」的
/// 決策紀錄，symbol/name 直接存（同 Loan.counterparty 的作法）。
/// entryPrice 建立當下由 QuoteService 抓即時報價帶入，代表「當下評估」。
struct TradeJournalEntry: Codable, FetchableRecord, PersistableRecord, Identifiable, Sendable {
    static let databaseTableName = "tradeJournalEntries"

    /// 要不要入場 — 「永遠是你」：AI/App 只能算數字，決定權在使用者。
    enum Decision: String, Codable, Sendable, CaseIterable, Identifiable {
        case enter  // 入場
        case skip   // 不入場（仍留紀錄 — 沒做的決策也是資料）
        var id: String { rawValue }
        var displayName: String {
            switch self {
            case .enter: return "入場"
            case .skip:  return "不入場"
            }
        }
    }

    enum Result: String, Codable, Sendable, CaseIterable, Identifiable {
        case profit
        case loss
        case breakeven
        var id: String { rawValue }
        var displayName: String {
            switch self {
            case .profit:    return "獲利"
            case .loss:      return "虧損"
            case .breakeven: return "打平"
            }
        }
    }

    enum Emotion: String, Codable, Sendable, CaseIterable, Identifiable {
        case greed        // 貪婪
        case fear         // 恐懼
        case impatience    // 急躁
        case calm          // 平靜
        var id: String { rawValue }
        var displayName: String {
            switch self {
            case .greed:      return "貪婪"
            case .fear:       return "恐懼"
            case .impatience: return "急躁"
            case .calm:       return "平靜"
            }
        }
    }

    var id: String
    var symbol: String
    var name: String
    var currency: String

    // MARK: 入場前
    var entryReasonNews: String?         // 入場理由（消息面）
    var entryReasonTechnical: String?    // 入場理由（技術面）
    var keySupport: Double?              // 關鍵技術位：支撐
    var keyResistance: Double?           // 關鍵技術位：壓力
    var entryPrice: Double               // 入場價（建立當下的即時報價）
    var stopLoss: Double?                // 止蝕價
    var target1: Double?                 // 目標價 1
    var target2: Double?                 // 目標價 2
    var maxLossAmount: Double?           // 最大虧損金額（你設定）
    var decision: Decision

    // MARK: 出場後（結算前皆為 nil）
    var result: Result?
    var followedPlan: Bool?
    var emotion: Emotion?
    var lessonsLearned: String?
    var closedAt: Date?

    var createdAt: Date
    var updatedAt: Date

    var isClosed: Bool { closedAt != nil }

    init(
        id: String = UUID().uuidString,
        symbol: String,
        name: String,
        currency: String = "TWD",
        entryReasonNews: String? = nil,
        entryReasonTechnical: String? = nil,
        keySupport: Double? = nil,
        keyResistance: Double? = nil,
        entryPrice: Double,
        stopLoss: Double? = nil,
        target1: Double? = nil,
        target2: Double? = nil,
        maxLossAmount: Double? = nil,
        decision: Decision = .enter,
        result: Result? = nil,
        followedPlan: Bool? = nil,
        emotion: Emotion? = nil,
        lessonsLearned: String? = nil,
        closedAt: Date? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.symbol = symbol
        self.name = name
        self.currency = currency
        self.entryReasonNews = entryReasonNews
        self.entryReasonTechnical = entryReasonTechnical
        self.keySupport = keySupport
        self.keyResistance = keyResistance
        self.entryPrice = entryPrice
        self.stopLoss = stopLoss
        self.target1 = target1
        self.target2 = target2
        self.maxLossAmount = maxLossAmount
        self.decision = decision
        self.result = result
        self.followedPlan = followedPlan
        self.emotion = emotion
        self.lessonsLearned = lessonsLearned
        self.closedAt = closedAt
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    // MARK: - Pure calculations（不用等 DB/網路，隨輸入即時更新）

    /// 風險回報比 reward:risk，例如 2.0 代表 1:2。nil 表示止損/目標未填或
    /// 止損等於入場價（risk = 0，除不出比例）。
    static func riskRewardRatio(entry: Double, stop: Double, target: Double) -> Double? {
        let risk = abs(entry - stop)
        guard risk > 0 else { return nil }
        return abs(target - entry) / risk
    }

    /// 依「最大虧損金額 ÷ 每股風險（入場價與止損價的差）」倒推建議股數。
    static func suggestedPositionSize(maxLossAmount: Double, entry: Double, stop: Double) -> Double? {
        let risk = abs(entry - stop)
        guard risk > 0, maxLossAmount > 0 else { return nil }
        return maxLossAmount / risk
    }

    var riskRewardRatio1: Double? {
        guard let stopLoss, let target1 else { return nil }
        return Self.riskRewardRatio(entry: entryPrice, stop: stopLoss, target: target1)
    }

    var riskRewardRatio2: Double? {
        guard let stopLoss, let target2 else { return nil }
        return Self.riskRewardRatio(entry: entryPrice, stop: stopLoss, target: target2)
    }

    var suggestedPositionSize: Double? {
        guard let stopLoss, let maxLossAmount else { return nil }
        return Self.suggestedPositionSize(maxLossAmount: maxLossAmount, entry: entryPrice, stop: stopLoss)
    }

    /// Pure close-out: fills the post-exit fields, bumps updatedAt. Testable
    /// without a DB, same shape as Loan.applyingRepayment.
    func closingOut(
        result: Result,
        followedPlan: Bool,
        emotion: Emotion?,
        lessonsLearned: String?,
        now: Date = Date()
    ) -> TradeJournalEntry {
        var copy = self
        copy.result = result
        copy.followedPlan = followedPlan
        copy.emotion = emotion
        copy.lessonsLearned = lessonsLearned
        copy.closedAt = now
        copy.updatedAt = now
        return copy
    }
}
