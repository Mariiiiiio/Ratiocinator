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
                DetailRow(label: "幣別", value: transaction.currency)
                DetailRow(label: "交易類型", value: transaction.type.displayName(locale: locale))
                if let last4 = transaction.cardLast4 {
                    DetailRow(label: "卡號末四碼", value: last4)
                }
                if let bank = transaction.bankCode.flatMap({ BankConstants.displayNames[$0] }) {
                    DetailRow(label: "銀行", value: bank)
                }
            }

            Section("狀態") {
                DetailRow(
                    label: "確認狀態",
                    value: transaction.isConfirmed
                        ? (locale.countinUsesEnglish ? "Confirmed" : "已確認")
                        : (locale.countinUsesEnglish ? "Pending" : "待確認"),
                    valueColor: transaction.isConfirmed ? .green : .orange
                )
                if let score = transaction.confidenceScore {
                    DetailRow(label: "辨識信心", value: "\(Int(score * 100))%")
                }
                if let tier = transaction.parsingTier {
                    DetailRow(label: "解析層級", value: tier.rawValue)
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
