import SwiftUI

struct TransactionDetailView: View {
    @Environment(\.locale) private var locale

    let transaction: DBTransaction
    @State private var editTarget: DBTransaction?

    var body: some View {
        List {
            Section {
                HStack {
                    Spacer()
                    VStack(spacing: 8) {
                        Text(transaction.displayAmount(locale: locale))
                            .font(.system(size: 36, weight: .bold, design: .rounded))
                            .foregroundColor(transaction.direction == .debit
                                ? AppConstants.Colors.expense
                                : AppConstants.Colors.income)
                        Text(transaction.type.displayName(locale: locale))
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                }
                .padding(.vertical, 8)
                .listRowBackground(Color.clear)
            }

            Section("交易資訊") {
                DetailRow(label: "商家名稱", value: transaction.merchantName?.localizedCategoryName(locale: locale) ?? "—")
                DetailRow(label: "交易日期", value: transaction.transactionDate.shortDateString(locale: locale))
                if let original = transaction.originalAmountLabel {
                    DetailRow(label: "原幣金額", value: original)
                }
                DetailRow(label: "幣別", value: transaction.currency)
                DetailRow(label: "交易類型", value: transaction.type.displayName(locale: locale))
                if let last4 = transaction.cardLast4 {
                    DetailRow(label: "卡號末四碼", value: last4)
                }
                if let bank = transaction.bankCode.flatMap({ BankConstants.displayNames[$0] }) {
                    DetailRow(label: "銀行", value: bank)
                }
                if !transaction.tags.isEmpty {
                    DetailRow(label: "標籤", value: transaction.tags.map { "#\($0)" }.joined(separator: " "))
                }
            }

            // Manual entries are always confirmed/1.0/manual — the old 狀態
            // section (confidence %, parsing tier) was ingestion-pipeline
            // metadata and just noise here. Only surface a pending state.
            if !transaction.isConfirmed {
                Section("狀態") {
                    DetailRow(
                        label: "確認狀態",
                        value: locale.ratiocinatorUsesEnglish ? "Pending" : "待確認",
                        valueColor: .orange
                    )
                }
            }

            if let items = transaction.items, !items.isEmpty {
                Section("商品") {
                    Text(items)
                        .font(.subheadline)
                        .foregroundColor(.primary)
                }
            }

            if let desc = transaction.description {
                Section("備註") {
                    Text(desc)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
            }
        }
        .navigationTitle("交易詳情")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("編輯") { editTarget = transaction }
            }
        }
        .sheet(item: $editTarget) { target in
            AddTransactionView(editing: target)
        }
    }
}

private struct DetailRow: View {
    let label: String
    let value: String
    var valueColor: Color = .primary

    var body: some View {
        HStack {
            Text(LocalizedStringKey(label))
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .foregroundColor(valueColor)
                .multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
    }
}
