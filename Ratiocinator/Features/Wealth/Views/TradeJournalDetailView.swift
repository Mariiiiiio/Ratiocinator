import SwiftUI

/// 交易日誌詳情：入場前的完整評估，進行中的可「結算」寫入出場後覆盤。
struct TradeJournalDetailView: View {
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss

    let entry: TradeJournalEntry
    var onChanged: (() -> Void)?

    @State private var showClose = false

    var body: some View {
        List {
            preEntrySection
            if entry.isClosed {
                postExitSection
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("\(entry.name) (\(entry.symbol))")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(locale.ratiocinatorUsesEnglish ? "Done" : "完成") { dismiss() }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if !entry.isClosed && entry.decision == .enter {
                closeButton.background(DesignTokens.Color.surfaceBackground.opacity(0.95))
            }
        }
        .sheet(isPresented: $showClose) {
            TradeJournalCloseSheet(entry: entry) {
                onChanged?()
                dismiss()
            }
        }
    }

    private var preEntrySection: some View {
        Section(locale.ratiocinatorUsesEnglish ? "Pre-Entry" : "入場前") {
            LabeledContent(locale.ratiocinatorUsesEnglish ? "Decision" : "決策") {
                Text(entry.decision.displayName(locale: locale))
            }
            LabeledContent(locale.ratiocinatorUsesEnglish ? "Entry Price" : "入場價") {
                Text(entry.entryPrice.money(entry.currency, locale: locale))
            }
            if let stop = entry.stopLoss {
                LabeledContent(locale.ratiocinatorUsesEnglish ? "Stop Loss" : "止蝕價") {
                    Text(stop.money(entry.currency, locale: locale))
                }
            }
            if let t1 = entry.target1 {
                LabeledContent(locale.ratiocinatorUsesEnglish ? "Target 1" : "目標價 1") {
                    Text(t1.money(entry.currency, locale: locale))
                }
            }
            if let t2 = entry.target2 {
                LabeledContent(locale.ratiocinatorUsesEnglish ? "Target 2" : "目標價 2") {
                    Text(t2.money(entry.currency, locale: locale))
                }
            }
            if let ratio = entry.riskRewardRatio1 {
                LabeledContent(locale.ratiocinatorUsesEnglish ? "Risk : Reward" : "風險回報比") {
                    Text(String(format: "1 : %.1f", ratio))
                }
            }
            if let size = entry.suggestedPositionSize {
                LabeledContent(locale.ratiocinatorUsesEnglish ? "Suggested Shares" : "建議倉位") {
                    Text(String(format: "%.0f", size))
                }
            }
            if let support = entry.keySupport {
                LabeledContent(locale.ratiocinatorUsesEnglish ? "Support" : "支撐") {
                    Text(support.money(entry.currency, locale: locale))
                }
            }
            if let resistance = entry.keyResistance {
                LabeledContent(locale.ratiocinatorUsesEnglish ? "Resistance" : "壓力") {
                    Text(resistance.money(entry.currency, locale: locale))
                }
            }
            if let news = entry.entryReasonNews, !news.isEmpty {
                LabeledContent(locale.ratiocinatorUsesEnglish ? "News Reason" : "消息面理由") { Text(news) }
            }
            if let tech = entry.entryReasonTechnical, !tech.isEmpty {
                LabeledContent(locale.ratiocinatorUsesEnglish ? "Technical Reason" : "技術面理由") { Text(tech) }
            }
            LabeledContent(locale.ratiocinatorUsesEnglish ? "Evaluated At" : "評估時間") {
                Text(entry.createdAt.formatted(date: .abbreviated, time: .shortened))
            }
        }
    }

    private var postExitSection: some View {
        Section(locale.ratiocinatorUsesEnglish ? "Post-Exit" : "出場後") {
            if let result = entry.result {
                LabeledContent(locale.ratiocinatorUsesEnglish ? "Result" : "結果") {
                    Text(result.displayName(locale: locale))
                }
            }
            if let followed = entry.followedPlan {
                LabeledContent(locale.ratiocinatorUsesEnglish ? "Followed Plan" : "有沒有照計畫執行") {
                    Text(followed
                         ? (locale.ratiocinatorUsesEnglish ? "Yes" : "有")
                         : (locale.ratiocinatorUsesEnglish ? "No" : "沒有"))
                }
            }
            if let emotion = entry.emotion {
                LabeledContent(locale.ratiocinatorUsesEnglish ? "Emotion" : "當時的情緒") {
                    Text(emotion.displayName(locale: locale))
                }
            }
            if let lessons = entry.lessonsLearned, !lessons.isEmpty {
                LabeledContent(locale.ratiocinatorUsesEnglish ? "Lessons Learned" : "這一單學到什麼") { Text(lessons) }
            }
            if let closedAt = entry.closedAt {
                LabeledContent(locale.ratiocinatorUsesEnglish ? "Closed At" : "結算時間") {
                    Text(closedAt.formatted(date: .abbreviated, time: .shortened))
                }
            }
        }
    }

    private var closeButton: some View {
        Button {
            showClose = true
        } label: {
            Text(locale.ratiocinatorUsesEnglish ? "Close Out & Review" : "結算並覆盤")
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity).frame(height: 50)
                .background(DesignTokens.Color.accent)
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
        }
        .buttonStyle(.pressable)
        .padding(.horizontal, DesignTokens.Spacing.lg)
        .padding(.vertical, DesignTokens.Spacing.md)
    }
}
