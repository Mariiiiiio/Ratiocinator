import SwiftUI

/// 交易日誌清單：進行中（尚未結算）與已結算分開列，點進去看詳情與覆盤。
struct TradeJournalListView: View {
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @Environment(\.moduleAccent) private var accent

    @State private var entries: [TradeJournalEntry] = []
    @State private var showNew = false
    @State private var detailTarget: TradeJournalEntry?
    @State private var error: String?

    private let repo = TradeJournalRepository()

    private var open: [TradeJournalEntry] { entries.filter { !$0.isClosed && $0.decision == .enter } }
    private var skipped: [TradeJournalEntry] { entries.filter { $0.decision == .skip } }
    private var closed: [TradeJournalEntry] { entries.filter { $0.isClosed } }

    var body: some View {
        NavigationStack {
            Group {
                if entries.isEmpty {
                    ContentUnavailableView {
                        Label(locale.ratiocinatorUsesEnglish ? "No Journal Entries" : "尚無交易日誌", systemImage: "book.closed")
                    } description: {
                        Text(locale.ratiocinatorUsesEnglish
                             ? "Pick a stock, evaluate it right now, and log the decision."
                             : "選一檔股票，針對當下評估，並記錄你的決策。")
                    } actions: {
                        Button(locale.ratiocinatorUsesEnglish ? "New Entry" : "新增日誌") { showNew = true }
                            .buttonStyle(.borderedProminent).tint(accent)
                    }
                } else {
                    List {
                        section(title: locale.ratiocinatorUsesEnglish ? "Open" : "進行中", items: open)
                        section(title: locale.ratiocinatorUsesEnglish ? "Closed" : "已結算", items: closed)
                        section(title: locale.ratiocinatorUsesEnglish ? "Skipped" : "未入場", items: skipped)
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle(locale.ratiocinatorUsesEnglish ? "Trade Journal" : "交易日誌")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(locale.ratiocinatorUsesEnglish ? "Done" : "完成") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showNew = true } label: { Image(systemName: "plus") }
                        .accessibilityLabel(Text(locale.ratiocinatorUsesEnglish ? "New entry" : "新增日誌"))
                }
            }
            .task { await load() }
            .refreshable { await load() }
            .sheet(isPresented: $showNew) {
                NewTradeJournalView { Task { await load() } }
            }
            .sheet(item: $detailTarget) { entry in
                NavigationStack {
                    TradeJournalDetailView(entry: entry) { Task { await load() } }
                }
            }
        }
    }

    @ViewBuilder
    private func section(title: String, items: [TradeJournalEntry]) -> some View {
        if !items.isEmpty {
            Section(title) {
                ForEach(items) { entry in
                    Button { detailTarget = entry } label: { row(entry) }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                Task { await delete(entry.id) }
                            } label: { Label(locale.ratiocinatorUsesEnglish ? "Delete" : "刪除", systemImage: "trash") }
                        }
                }
            }
        }
    }

    private func row(_ entry: TradeJournalEntry) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(entry.name) (\(entry.symbol))").font(.subheadline.weight(.medium))
                Text(entry.createdAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption).foregroundStyle(DesignTokens.Color.textSecondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(entry.entryPrice.money(entry.currency, locale: locale))
                    .font(DesignTokens.Typography.amountInline(size: 14))
                if let result = entry.result {
                    Text(result.displayName(locale: locale))
                        .font(.caption2)
                        .foregroundStyle(resultColor(result))
                } else if let ratio = entry.riskRewardRatio1 {
                    Text(String(format: "1:%.1f", ratio))
                        .font(.caption2).foregroundStyle(DesignTokens.Color.textTertiary)
                }
            }
        }
        .padding(.vertical, 2)
    }

    private func resultColor(_ result: TradeJournalEntry.Result) -> Color {
        switch result {
        case .profit:    return DesignTokens.Color.income
        case .loss:      return DesignTokens.Color.expense
        case .breakeven: return DesignTokens.Color.textSecondary
        }
    }

    private func load() async {
        do { entries = try await repo.findAllOrdered() }
        catch { self.error = error.localizedDescription }
    }

    private func delete(_ id: String) async {
        do { try await repo.delete(id); await load() }
        catch { self.error = error.localizedDescription }
    }
}
