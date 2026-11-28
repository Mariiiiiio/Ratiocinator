import SwiftUI

/// 財務壓力測試 — turns the ledger into three actionable answers: how much can I
/// spend now, when might I run short, and what to do. Plus an interactive
/// "what if I buy X today?" check graded green / yellow / red.
struct StressTestView: View {
    @Environment(\.locale) private var locale
    @AppStorage("ratiocinator.emergencyFund") private var emergencyFund: Double = 0

    @State private var vm = StressTestViewModel()
    @FocusState private var amountFocused: Bool

    private var en: Bool { locale.ratiocinatorUsesEnglish }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: DesignTokens.Spacing.lg) {
                    answersCard
                    emergencyFundCard
                    testCard
                    if let a = vm.assessment { StressResultCard(assessment: a) }
                    basisNote
                }
                .padding(DesignTokens.Spacing.lg)
            }
            .navigationTitle("壓力測試")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .task { await vm.load(emergencyFund: emergencyFund) }
            .refreshable { await vm.load(emergencyFund: emergencyFund) }
            .onChange(of: emergencyFund) { _, _ in vm.runTest(emergencyFund: emergencyFund) }
            .onReceive(NotificationCenter.default.publisher(for: .ratiocinatorTransactionsChanged)) { _ in
                Task { await vm.load(emergencyFund: emergencyFund) }
            }
            .onReceive(NotificationCenter.default.publisher(for: .ratiocinatorLoansChanged)) { _ in
                Task { await vm.load(emergencyFund: emergencyFund) }
            }
        }
    }

    // MARK: - 1. Three answers

    private var answersCard: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            Text(en ? "Your money, three answers" : "把記帳變成三個答案")
                .font(.headline)

            answerRow(
                icon: "creditcard.fill",
                title: en ? "How much can I spend now" : "現在可以花多少",
                value: vm.safeToSpend(emergencyFund: emergencyFund).twdString(locale: locale),
                valueColor: DesignTokens.Color.income,
                caption: en ? "Spend up to this and the next 90 days still won't touch your emergency fund"
                            : "花到這個金額，未來 90 天仍不會動用緊急預備金")

            Divider()

            answerRow(
                icon: "calendar.badge.exclamationmark",
                title: en ? "When might I run short" : "何時可能缺錢",
                value: shortfallText,
                valueColor: vm.firstShortfall(emergencyFund: emergencyFund) == nil
                    ? DesignTokens.Color.textPrimary : DesignTokens.Color.expense,
                caption: en ? "First day cash dips below your emergency fund"
                            : "現金首次低於緊急預備金的日期")

            Divider()

            answerRow(
                icon: "lightbulb.fill",
                title: en ? "What to do now" : "現在該做什麼",
                value: nil, valueColor: .primary,
                caption: actionAdvice)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }

    private func answerRow(icon: String, title: String, value: String?, valueColor: Color, caption: String) -> some View {
        HStack(alignment: .top, spacing: DesignTokens.Spacing.md) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(DesignTokens.Color.accent)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.medium))
                if let value {
                    Text(value)
                        .font(DesignTokens.Typography.amountInline(size: 20))
                        .foregroundStyle(valueColor)
                }
                Text(caption)
                    .font(.caption)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
            }
            Spacer()
        }
    }

    // MARK: - 2. Emergency fund

    private var emergencyFundCard: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            HStack {
                Label(en ? "Emergency Fund" : "緊急預備金", systemImage: "shield.lefthalf.filled")
                    .font(.headline)
                Spacer()
                TextField("0", value: $emergencyFund, format: .number)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                    .focused($amountFocused)
                    .frame(maxWidth: 140)
                    .font(DesignTokens.Typography.amountInline())
            }
            Text(en ? "A protected layer for the unexpected — kept out of spendable cash. Stress tests treat dipping below it as high risk."
                    : "處理意外或收入中斷的獨立保護層，不算入可消費餘額。壓力測試會把低於這條線視為高風險。")
                .font(.caption)
                .foregroundStyle(DesignTokens.Color.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }

    // MARK: - 3. Test input

    private var testCard: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            Text(en ? "Stress-test a purchase" : "測試一筆消費")
                .font(.headline)
            HStack(spacing: DesignTokens.Spacing.md) {
                TextField(en ? "Amount" : "預計消費金額", text: $vm.testAmountText)
                    .keyboardType(.numberPad)
                    .focused($amountFocused)
                    .padding(.horizontal, DesignTokens.Spacing.md)
                    .frame(height: 44)
                    .background(DesignTokens.Color.surfaceElevated)
                    .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
                Button {
                    amountFocused = false
                    HapticFeedback.selection.play()
                    vm.runTest(emergencyFund: emergencyFund)
                } label: {
                    Text(en ? "Test" : "測試")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 72, height: 44)
                        .background(DesignTokens.Color.accent)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
                }
                .disabled(vm.testAmount == nil)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }

    private var basisNote: some View {
        Text(en ? "Based on your current balance, scheduled fixed income, subscriptions, loan due dates, and your 60-day average daily spending over the next 90 days."
                : "依據：目前餘額、未來 90 天的固定收入、訂閱扣款、借還款到期日，以及近 60 天的平均日常開銷。")
            .font(.caption2)
            .foregroundStyle(DesignTokens.Color.textTertiary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Text composition

    private var shortfallText: String {
        guard let d = vm.firstShortfall(emergencyFund: emergencyFund) else {
            return en ? "No shortfall in 90 days" : "未來 90 天內無缺口"
        }
        return dateString(d)
    }

    private var actionAdvice: String {
        guard let p = vm.projection else { return en ? "Add income and bills to see your runway." : "新增收入與帳單後即可預測。" }
        let safe = p.safeToSpend(emergencyFund: emergencyFund)
        if p.trough.balance < emergencyFund {
            return en ? "Necessary bills already pressure your emergency fund. Top up cash or delay big spending."
                      : "必要支出已逼近緊急預備金，建議先補足現金或延後大額消費。"
        }
        if safe <= 0 {
            return en ? "Little flexible room right now — run the test before any large purchase."
                      : "目前可彈性運用空間有限，大額消費前先用下方測試。"
        }
        return en ? "Healthy runway — about \(safe.twdString(locale: locale)) is flexible over 90 days."
                  : "現金水位健康，未來 90 天約有 \(safe.twdString(locale: locale)) 可彈性運用。"
    }

    private func dateString(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = en ? Locale(identifier: "en_US") : Locale(identifier: "zh_Hant_TW")
        f.dateFormat = en ? "MMM d" : "M月d日"
        return f.string(from: date)
    }
}
