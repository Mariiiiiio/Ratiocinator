import SwiftUI

struct MonthlyReportListView: View {
    @Environment(\.locale) private var locale

    @State private var reports: [MonthlyReportRecord] = []
    @State private var selectedMonth = Date()
    @State private var isLoading = false
    @State private var isRecalculating = false
    @State private var showRecalculateSheet = false
    @State private var errorMessage: String?

    private let repo = MonthlyReportRepository()
    private let service = MonthlyReportService.shared

    var body: some View {
        Group {
            if reports.isEmpty && !isLoading {
                ContentUnavailableView {
                    Label("尚無月報", systemImage: "doc.text.magnifyingglass")
                } description: {
                    Text("每月 1 號會自動產生上個月報告，也可以手動重算指定月份。")
                } actions: {
                    Button("手動重算") { showRecalculateSheet = true }
                        .buttonStyle(.borderedProminent)
                        .tint(DesignTokens.Color.accent)
                }
            } else {
                List {
                    Section("歷史月報") {
                        ForEach(reports) { report in
                            NavigationLink {
                                MonthlyReportDetailView(report: report)
                            } label: {
                                reportRow(report)
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .navigationTitle("月報歷史")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showRecalculateSheet = true
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .accessibilityLabel("手動重算")
            }
        }
        .task { await load() }
        .refreshable { await load() }
        .sheet(isPresented: $showRecalculateSheet) {
            recalculateSheet
        }
        .alert("月報", isPresented: errorBinding) {
            Button("好") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func reportRow(_ report: MonthlyReportRecord) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(report.displayTitle(locale: locale))
                        .font(.headline)
                    Text(generatedAtText(report.generatedAt))
                        .font(.caption)
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                }
                Spacer()
                Text(report.surplus.compactTWD(locale: locale))
                    .font(DesignTokens.Typography.amountInline())
                    .foregroundStyle(report.surplus >= 0 ? DesignTokens.Color.income : DesignTokens.Color.expense)
            }

            HStack(spacing: DesignTokens.Spacing.sm) {
                compactMetric("收入", value: report.incomeTotal, color: DesignTokens.Color.income)
                compactMetric("支出", value: report.expenseTotal, color: DesignTokens.Color.expense)
                compactMetric("儲蓄率", value: "\(Int((report.savingsRate * 100).rounded()))%", color: DesignTokens.Color.textPrimary)
            }
        }
        .padding(.vertical, DesignTokens.Spacing.xs)
    }

    private func compactMetric(_ title: String, value: Double, color: Color) -> some View {
        compactMetric(title, value: value.compactTWD(locale: locale), color: color)
    }

    private func compactMetric(_ title: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(LocalizedStringKey(title))
                .font(.caption2)
                .foregroundStyle(DesignTokens.Color.textTertiary)
            Text(value)
                .font(.caption.weight(.semibold))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var recalculateSheet: some View {
        NavigationStack {
            Form {
                Section("選擇月份") {
                    DatePicker(
                        "月份",
                        selection: $selectedMonth,
                        in: ...Date(),
                        displayedComponents: .date
                    )
                    Text("系統只會使用你選擇日期中的年份與月份，重算後會覆蓋同月份既有月報。")
                        .font(.caption)
                        .foregroundStyle(DesignTokens.Color.textTertiary)
                }

                Section {
                    Button {
                        Task { await recalculateSelectedMonth() }
                    } label: {
                        if isRecalculating {
                            ProgressView()
                        } else {
                            Label("產生 / 重算月報", systemImage: "arrow.clockwise")
                        }
                    }
                    .disabled(isRecalculating)
                }
            }
            .navigationTitle("手動重算")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { showRecalculateSheet = false }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func generatedAtText(_ date: Date) -> String {
        let formatted = date.formatted(date: .abbreviated, time: .shortened)
        return locale.ratiocinatorUsesEnglish ? "Generated \(formatted)" : "產生於 \(formatted)"
    }

    private var errorBinding: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            reports = try await repo.recent(limit: 24)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func recalculateSelectedMonth() async {
        isRecalculating = true
        defer { isRecalculating = false }
        do {
            let comps = Calendar.current.dateComponents([.year, .month], from: selectedMonth)
            guard let year = comps.year, let month = comps.month else { return }
            _ = try await service.generate(year: year, month: month)
            await load()
            showRecalculateSheet = false
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
