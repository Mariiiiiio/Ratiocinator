import SwiftUI

/// Record a buy/sell. From the portfolio it can target an existing holding or a
/// brand-new instrument; from a holding's detail the instrument is fixed.
struct AddTradeView: View {
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @Environment(\.moduleAccent) private var accent

    let presetHolding: Holding?
    var onComplete: (() -> Void)?

    @State private var holdings: [Holding] = []
    @State private var selectedHoldingId: String?   // nil = new instrument
    @State private var symbol = ""
    @State private var name = ""
    @State private var assetType: Holding.AssetType = .stock
    @State private var currency = "TWD"
    @State private var searchQuery = ""
    @State private var searchResults: [SymbolSearchResult] = []
    @State private var searchTask: Task<Void, Never>?

    @State private var side: InvestmentTrade.Side = .buy
    @State private var quantity: Double = 0
    @State private var price: Double = 0
    @State private var fee: Double = 0
    @State private var date = Date()
    @State private var note = ""
    @State private var isSaving = false
    @State private var error: String?

    private let holdingRepo = HoldingRepository()
    private let service = InvestmentService.shared

    init(presetHolding: Holding? = nil, onComplete: (() -> Void)? = nil) {
        self.presetHolding = presetHolding
        self.onComplete = onComplete
    }

    private var isNew: Bool { presetHolding == nil && selectedHoldingId == nil }
    private var canSave: Bool {
        guard quantity > 0, price > 0, !isSaving else { return false }
        if presetHolding != nil || selectedHoldingId != nil { return true }
        return !symbol.trimmingCharacters(in: .whitespaces).isEmpty
            && !name.trimmingCharacters(in: .whitespaces).isEmpty
    }
    private var total: Double {
        side == .buy ? quantity * price + fee : quantity * price - fee
    }
    private var tradeCurrency: String {
        if let preset = presetHolding { return preset.currency }
        if let id = selectedHoldingId, let h = holdings.first(where: { $0.id == id }) { return h.currency }
        return currency
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: DesignTokens.Spacing.lg) {
                    sidePicker
                    instrumentSection
                    numbersSection
                    totalPreview
                }
                .padding(.horizontal, DesignTokens.Spacing.lg)
                .padding(.bottom, 120)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) { saveBar }
            .navigationTitle(locale.ratiocinatorUsesEnglish ? "Record Trade" : "記錄交易")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(locale.ratiocinatorUsesEnglish ? "Cancel" : "取消") { dismiss() }
                }
            }
            .task { await bootstrap() }
            .onDisappear { searchTask?.cancel() }
            .alert(locale.ratiocinatorUsesEnglish ? "Save Failed" : "儲存失敗", isPresented: errorBinding) {
                Button(locale.ratiocinatorUsesEnglish ? "OK" : "好") { error = nil }
            } message: { Text(error ?? "") }
        }
    }

    private var sidePicker: some View {
        Picker("", selection: $side) {
            ForEach(InvestmentTrade.Side.allCases) { s in
                Text(s.displayName(locale: locale)).tag(s)
            }
        }
        .pickerStyle(.segmented)
        .padding(.top, DesignTokens.Spacing.sm)
    }

    @ViewBuilder
    private var instrumentSection: some View {
        if let preset = presetHolding {
            field(label: locale.ratiocinatorUsesEnglish ? "Instrument" : "標的", icon: "chart.line.uptrend.xyaxis") {
                boxed { Text("\(preset.name) (\(preset.symbol))") }
            }
        } else {
            field(label: locale.ratiocinatorUsesEnglish ? "Instrument" : "標的", icon: "chart.line.uptrend.xyaxis") {
                Menu {
                    ForEach(holdings) { h in
                        Button("\(h.name) (\(h.symbol))") { selectedHoldingId = h.id }
                    }
                    Button(locale.ratiocinatorUsesEnglish ? "＋ New instrument" : "＋ 新增標的") { selectedHoldingId = nil }
                } label: {
                    boxed {
                        HStack {
                            Text(selectedLabel).foregroundStyle(DesignTokens.Color.textPrimary)
                            Spacer()
                            Image(systemName: "chevron.up.chevron.down").font(.caption).foregroundStyle(DesignTokens.Color.textTertiary)
                        }
                    }
                }
            }
            if isNew {
                field(label: locale.ratiocinatorUsesEnglish ? "Search (auto-fills name/type/price)" : "搜尋標的（自動帶出名稱/類型/現價）", icon: "magnifyingglass") {
                    VStack(spacing: 0) {
                        TextField(locale.ratiocinatorUsesEnglish ? "Symbol or name, e.g. 2330 / AAPL / BTC" : "代號或名稱，如 2330 / AAPL / BTC", text: $searchQuery)
                            .textInputAutocapitalization(.never)
                            .padding(DesignTokens.Spacing.md)
                            .onChange(of: searchQuery) { _, q in scheduleSearch(q) }
                        if !searchResults.isEmpty {
                            ForEach(searchResults.prefix(6)) { result in
                                Divider()
                                Button { applySearch(result) } label: {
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
                field(label: locale.ratiocinatorUsesEnglish ? "Symbol" : "代號", icon: "number") {
                    TextField(locale.ratiocinatorUsesEnglish ? "e.g. 2330 / VOO / BTC" : "如：2330 / VOO / BTC", text: $symbol)
                        .textInputAutocapitalization(.characters)
                        .padding(DesignTokens.Spacing.md).background(DesignTokens.Color.surfaceElevated)
                        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
                }
                field(label: locale.ratiocinatorUsesEnglish ? "Name" : "名稱", icon: "textformat") {
                    TextField(locale.ratiocinatorUsesEnglish ? "e.g. TSMC" : "如：台積電", text: $name)
                        .padding(DesignTokens.Spacing.md).background(DesignTokens.Color.surfaceElevated)
                        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
                }
                field(label: locale.ratiocinatorUsesEnglish ? "Type" : "類型", icon: "square.stack.3d.up") {
                    Picker("", selection: $assetType) {
                        ForEach(Holding.AssetType.allCases) { Text($0.displayName(locale: locale)).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
            }
        }
    }

    private var numbersSection: some View {
        VStack(spacing: DesignTokens.Spacing.md) {
            numberField(label: locale.ratiocinatorUsesEnglish ? "Quantity" : "數量", icon: "number.square", value: $quantity)
            numberField(label: locale.ratiocinatorUsesEnglish ? "Price" : "價格", icon: "tag", value: $price)
            numberField(label: locale.ratiocinatorUsesEnglish ? "Fee" : "手續費", icon: "percent", value: $fee)
            field(label: locale.ratiocinatorUsesEnglish ? "Date" : "日期", icon: "calendar") {
                DatePicker("", selection: $date, displayedComponents: .date)
                    .labelsHidden().frame(maxWidth: .infinity, alignment: .leading)
                    .padding(DesignTokens.Spacing.md).background(DesignTokens.Color.surfaceElevated)
                    .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
            }
            field(label: locale.ratiocinatorUsesEnglish ? "Note (optional)" : "備註（選填）", icon: "note.text") {
                TextField("", text: $note)
                    .padding(DesignTokens.Spacing.md).background(DesignTokens.Color.surfaceElevated)
                    .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
            }
        }
    }

    private var totalPreview: some View {
        HStack {
            Text(side == .buy ? (locale.ratiocinatorUsesEnglish ? "Total cost" : "投入成本")
                              : (locale.ratiocinatorUsesEnglish ? "Net proceeds" : "回收金額"))
                .font(.subheadline).foregroundStyle(DesignTokens.Color.textSecondary)
            Spacer()
            Text(total.money(tradeCurrency, locale: locale))
                .font(DesignTokens.Typography.amountInline())
                .foregroundStyle(DesignTokens.Color.textPrimary)
        }
        .padding(DesignTokens.Spacing.md)
        .background(DesignTokens.Color.surfaceElevated)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
    }

    private var saveBar: some View {
        Button { Task { await save() } } label: {
            Text(locale.ratiocinatorUsesEnglish ? "Save Trade" : "儲存交易")
                .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity).frame(height: 50)
                .background(canSave ? accent : DesignTokens.Color.surfaceElevated)
                .foregroundStyle(canSave ? .white : DesignTokens.Color.textTertiary)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
        }
        .buttonStyle(.pressable).disabled(!canSave)
        .padding(.horizontal, DesignTokens.Spacing.lg).padding(.vertical, DesignTokens.Spacing.md)
    }

    // MARK: - Helpers

    private var selectedLabel: String {
        if let id = selectedHoldingId, let h = holdings.first(where: { $0.id == id }) {
            return "\(h.name) (\(h.symbol))"
        }
        return locale.ratiocinatorUsesEnglish ? "New instrument" : "新增標的"
    }

    private func numberField(label: String, icon: String, value: Binding<Double>) -> some View {
        field(label: label, icon: icon) {
            TextField("0", value: value, format: .number)
                .keyboardType(.decimalPad)
                .padding(DesignTokens.Spacing.md).background(DesignTokens.Color.surfaceElevated)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
        }
    }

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

    private func boxed<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(DesignTokens.Spacing.md)
            .background(DesignTokens.Color.surfaceElevated)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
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

    private func applySearch(_ r: SymbolSearchResult) {
        symbol = r.symbol
        name = r.name
        assetType = r.assetType
        searchResults = []
        searchQuery = ""
        HapticFeedback.selection.play()
        Task { @MainActor in
            if let quote = try? await QuoteService.shared.fetchPrice(symbol: r.symbol), quote.price > 0 {
                if price == 0 { price = quote.price }
                if !quote.currency.isEmpty { currency = quote.currency }
            }
        }
    }

    private func bootstrap() async {
        if presetHolding == nil {
            do {
                holdings = try await holdingRepo.findAll()
                selectedHoldingId = holdings.first?.id   // default to first existing, else new
            } catch { self.error = error.localizedDescription }
        }
    }

    private func save() async {
        guard canSave else { return }
        isSaving = true
        defer { isSaving = false }
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let noteOrNil = trimmedNote.isEmpty ? nil : trimmedNote
        do {
            if let preset = presetHolding {
                try await service.recordTrade(holdingId: preset.id, side: side, quantity: quantity, price: price, fee: fee, date: date, note: noteOrNil)
            } else if let id = selectedHoldingId {
                try await service.recordTrade(holdingId: id, side: side, quantity: quantity, price: price, fee: fee, date: date, note: noteOrNil)
            } else {
                try await service.recordTradeForNewHolding(
                    symbol: symbol.trimmingCharacters(in: .whitespaces).uppercased(),
                    name: name.trimmingCharacters(in: .whitespaces),
                    assetType: assetType, currency: currency.isEmpty ? "TWD" : currency,
                    side: side, quantity: quantity, price: price, fee: fee, date: date, note: noteOrNil)
            }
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
