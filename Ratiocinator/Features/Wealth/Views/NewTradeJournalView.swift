import SwiftUI

/// 選股 → 抓即時報價（= 針對當下的入場價）→ 填止損/目標，風險回報比與建議
/// 倉位隨輸入即時算出 → 記錄要不要入場。消息面/技術面理由是自由文字欄，
/// 留給你自己填（或先在對話裡問過再貼進來）— App 不假裝知道你不知道的事。
struct NewTradeJournalView: View {
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @Environment(\.moduleAccent) private var accent

    var onComplete: (() -> Void)?

    @State private var symbol = ""
    @State private var name = ""
    @State private var currency = "TWD"
    @State private var searchQuery = ""
    @State private var searchResults: [SymbolSearchResult] = []
    @State private var searchTask: Task<Void, Never>?
    @State private var isFetchingQuote = false

    @State private var entryPrice: Double = 0
    @State private var stopLoss: Double = 0
    @State private var target1: Double = 0
    @State private var target2: Double = 0
    @State private var keySupport: Double = 0
    @State private var keyResistance: Double = 0
    @State private var maxLossAmount: Double = 0
    @State private var entryReasonNews = ""
    @State private var entryReasonTechnical = ""

    @State private var isSaving = false
    @State private var error: String?

    private let repo = TradeJournalRepository()

    private var hasInstrument: Bool { !symbol.trimmingCharacters(in: .whitespaces).isEmpty && entryPrice > 0 }
    private var canSave: Bool { hasInstrument && !isSaving }

    private var riskRewardRatio1: Double? {
        stopLoss > 0 && target1 > 0
            ? TradeJournalEntry.riskRewardRatio(entry: entryPrice, stop: stopLoss, target: target1)
            : nil
    }
    private var suggestedPositionSize: Double? {
        stopLoss > 0 && maxLossAmount > 0
            ? TradeJournalEntry.suggestedPositionSize(maxLossAmount: maxLossAmount, entry: entryPrice, stop: stopLoss)
            : nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: DesignTokens.Spacing.lg) {
                    instrumentSection
                    if hasInstrument {
                        reasonsSection
                        levelsSection
                        riskSection
                        decisionButtons
                    }
                }
                .padding(.horizontal, DesignTokens.Spacing.lg)
                .padding(.bottom, 40)
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(locale.ratiocinatorUsesEnglish ? "New Trade Journal" : "新增交易日誌")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(locale.ratiocinatorUsesEnglish ? "Cancel" : "取消") { dismiss() }
                }
            }
            .onDisappear { searchTask?.cancel() }
            .alert(locale.ratiocinatorUsesEnglish ? "Save Failed" : "儲存失敗", isPresented: errorBinding) {
                Button(locale.ratiocinatorUsesEnglish ? "OK" : "好") { error = nil }
            } message: { Text(error ?? "") }
        }
    }

    // MARK: - Sections

    private var instrumentSection: some View {
        VStack(spacing: DesignTokens.Spacing.md) {
            field(label: locale.ratiocinatorUsesEnglish ? "Search a stock" : "搜尋股票", icon: "magnifyingglass") {
                VStack(spacing: 0) {
                    TextField(locale.ratiocinatorUsesEnglish ? "Symbol or name, e.g. 2330 / AAPL" : "代號或名稱，如 2330 / AAPL",
                              text: $searchQuery)
                        .textInputAutocapitalization(.never)
                        .padding(DesignTokens.Spacing.md)
                        .onChange(of: searchQuery) { _, q in scheduleSearch(q) }
                    if !searchResults.isEmpty {
                        ForEach(searchResults.prefix(6)) { result in
                            Divider()
                            Button { Task { await applySearch(result) } } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(result.symbol).font(.subheadline.weight(.medium))
                                        Text(result.name).font(.caption).foregroundStyle(DesignTokens.Color.textSecondary).lineLimit(1)
                                    }
                                    Spacer()
                                    Text(result.assetType.displayName(locale: locale))
                                        .font(.caption2).foregroundStyle(DesignTokens.Color.textTertiary)
                                }
                                .contentShape(Rectangle())
                                .padding(.horizontal, DesignTokens.Spacing.md)
                                .padding(.vertical, DesignTokens.Spacing.sm)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .background(DesignTokens.Color.surfaceElevated)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
            }

            if hasInstrument {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(name) (\(symbol))").font(.subheadline.weight(.semibold))
                        Text(locale.ratiocinatorUsesEnglish ? "Live price at evaluation time" : "評估當下的即時報價")
                            .font(.caption2).foregroundStyle(DesignTokens.Color.textTertiary)
                    }
                    Spacer()
                    if isFetchingQuote {
                        ProgressView()
                    } else {
                        Text(entryPrice.money(currency, locale: locale))
                            .font(DesignTokens.Typography.amountInline())
                    }
                }
                .padding(DesignTokens.Spacing.md)
                .background(accent.opacity(0.1))
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
            }
        }
    }

    private var reasonsSection: some View {
        VStack(spacing: DesignTokens.Spacing.md) {
            field(label: locale.ratiocinatorUsesEnglish ? "Entry Reason (News)" : "入場理由（消息面）", icon: "newspaper") {
                TextField(locale.ratiocinatorUsesEnglish ? "Optional" : "選填", text: $entryReasonNews, axis: .vertical)
                    .lineLimit(1...3)
                    .padding(DesignTokens.Spacing.md).background(DesignTokens.Color.surfaceElevated)
                    .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
            }
            field(label: locale.ratiocinatorUsesEnglish ? "Entry Reason (Technical)" : "入場理由（技術面）", icon: "chart.xyaxis.line") {
                TextField(locale.ratiocinatorUsesEnglish ? "Optional" : "選填", text: $entryReasonTechnical, axis: .vertical)
                    .lineLimit(1...3)
                    .padding(DesignTokens.Spacing.md).background(DesignTokens.Color.surfaceElevated)
                    .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
            }
        }
    }

    private var levelsSection: some View {
        VStack(spacing: DesignTokens.Spacing.md) {
            HStack(spacing: DesignTokens.Spacing.md) {
                numberField(label: locale.ratiocinatorUsesEnglish ? "Support" : "支撐", icon: "arrow.down.to.line", value: $keySupport)
                numberField(label: locale.ratiocinatorUsesEnglish ? "Resistance" : "壓力", icon: "arrow.up.to.line", value: $keyResistance)
            }
            numberField(label: locale.ratiocinatorUsesEnglish ? "Stop Loss" : "止蝕價", icon: "xmark.octagon", value: $stopLoss)
            HStack(spacing: DesignTokens.Spacing.md) {
                numberField(label: locale.ratiocinatorUsesEnglish ? "Target 1" : "目標價 1", icon: "target", value: $target1)
                numberField(label: locale.ratiocinatorUsesEnglish ? "Target 2" : "目標價 2", icon: "target", value: $target2)
            }
        }
    }

    private var riskSection: some View {
        VStack(spacing: DesignTokens.Spacing.md) {
            numberField(label: locale.ratiocinatorUsesEnglish ? "Max Loss Amount" : "最大虧損金額", icon: "shield", value: $maxLossAmount)

            VStack(spacing: DesignTokens.Spacing.sm) {
                riskRow(
                    label: locale.ratiocinatorUsesEnglish ? "Risk : Reward" : "風險回報比",
                    value: riskRewardRatio1.map { String(format: "1 : %.1f", $0) }
                        ?? (locale.ratiocinatorUsesEnglish ? "Fill stop & target 1" : "填止損與目標價 1"),
                    warn: (riskRewardRatio1 ?? 0) > 0 && riskRewardRatio1! < 2
                )
                riskRow(
                    label: locale.ratiocinatorUsesEnglish ? "Suggested Shares" : "建議倉位（股數）",
                    value: suggestedPositionSize.map { String(format: "%.0f", $0) }
                        ?? (locale.ratiocinatorUsesEnglish ? "Fill stop & max loss" : "填止損與最大虧損金額"),
                    warn: false
                )
            }
            .padding(DesignTokens.Spacing.md)
            .background(DesignTokens.Color.surfaceElevated)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
        }
    }

    private func riskRow(label: String, value: String, warn: Bool) -> some View {
        HStack {
            Text(label).font(.subheadline).foregroundStyle(DesignTokens.Color.textSecondary)
            Spacer()
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(warn ? DesignTokens.Color.expense : DesignTokens.Color.textPrimary)
        }
    }

    /// 「要不要入場」— 永遠是你：兩個對等按鈕，沒有預設值替你決定。
    private var decisionButtons: some View {
        VStack(spacing: DesignTokens.Spacing.sm) {
            HStack(spacing: DesignTokens.Spacing.md) {
                Button { Task { await save(decision: .skip) } } label: {
                    Text(locale.ratiocinatorUsesEnglish ? "Skip" : "不入場")
                        .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity).frame(height: 50)
                        .background(DesignTokens.Color.surfaceElevated)
                        .foregroundStyle(DesignTokens.Color.textPrimary)
                        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
                }
                .buttonStyle(.pressable).disabled(!canSave)

                Button { Task { await save(decision: .enter) } } label: {
                    Text(locale.ratiocinatorUsesEnglish ? "Enter" : "入場")
                        .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity).frame(height: 50)
                        .background(canSave ? accent : DesignTokens.Color.surfaceElevated)
                        .foregroundStyle(canSave ? .white : DesignTokens.Color.textTertiary)
                        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
                }
                .buttonStyle(.pressable).disabled(!canSave)
            }
            Text(locale.ratiocinatorUsesEnglish
                 ? "This decision is always yours — saved either way as a record."
                 : "要不要入場永遠是你的決定 — 不管選哪個都會存成紀錄。")
                .font(.caption2)
                .foregroundStyle(DesignTokens.Color.textTertiary)
        }
    }

    // MARK: - Helpers

    private func field<Content: View>(label: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.caption)
                Text(label).font(.caption.weight(.medium))
            }
            .foregroundStyle(DesignTokens.Color.textSecondary)
            content()
        }
    }

    private func numberField(label: String, icon: String, value: Binding<Double>) -> some View {
        field(label: label, icon: icon) {
            TextField("0", value: value, format: .number)
                .keyboardType(.decimalPad)
                .padding(DesignTokens.Spacing.md).background(DesignTokens.Color.surfaceElevated)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
        }
    }

    private func scheduleSearch(_ q: String) {
        searchTask?.cancel()
        let query = q.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { searchResults = []; return }
        searchTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled else { return }
            searchResults = (try? await QuoteService.shared.search(query)) ?? []
        }
    }

    private func applySearch(_ r: SymbolSearchResult) async {
        symbol = r.symbol
        name = r.name
        searchResults = []
        searchQuery = ""
        HapticFeedback.selection.play()
        isFetchingQuote = true
        defer { isFetchingQuote = false }
        if let quote = try? await QuoteService.shared.fetchPrice(symbol: r.symbol), quote.price > 0 {
            entryPrice = quote.price
            if !quote.currency.isEmpty { currency = quote.currency }
        }
    }

    private func save(decision: TradeJournalEntry.Decision) async {
        guard canSave else { return }
        isSaving = true
        defer { isSaving = false }
        let entry = TradeJournalEntry(
            symbol: symbol.trimmingCharacters(in: .whitespaces).uppercased(),
            name: name.trimmingCharacters(in: .whitespaces),
            currency: currency,
            entryReasonNews: entryReasonNews.trimmingCharacters(in: .whitespacesAndNewlines).nonEmptyOrNil,
            entryReasonTechnical: entryReasonTechnical.trimmingCharacters(in: .whitespacesAndNewlines).nonEmptyOrNil,
            keySupport: keySupport > 0 ? keySupport : nil,
            keyResistance: keyResistance > 0 ? keyResistance : nil,
            entryPrice: entryPrice,
            stopLoss: stopLoss > 0 ? stopLoss : nil,
            target1: target1 > 0 ? target1 : nil,
            target2: target2 > 0 ? target2 : nil,
            maxLossAmount: maxLossAmount > 0 ? maxLossAmount : nil,
            decision: decision
        )
        do {
            _ = try await repo.create(entry)
            HapticFeedback.success.play()
            onComplete?()
            dismiss()
        } catch {
            self.error = error.localizedDescription
            HapticFeedback.error.play()
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding(get: { error != nil }, set: { if !$0 { error = nil } })
    }
}

private extension String {
    var nonEmptyOrNil: String? { isEmpty ? nil : self }
}
