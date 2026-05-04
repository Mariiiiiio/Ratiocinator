import SwiftUI

struct ReviewItemDetailView: View {
    let item: ReviewQueueItem
    let vm: ReviewQueueViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var transaction: DBTransaction?

    var body: some View {
        List {
            // Reason
            Section {
                Label(item.reason.displayName, systemImage: "info.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.orange)
                if let detail = item.reasonDetail {
                    Text(detail)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            } header: {
                Text("待確認原因")
            }

            // Parsed transaction data
            if let tx = transaction {
                Section("解析結果") {
                    DetailRow(label: "金額", value: tx.displayAmount)
                    DetailRow(label: "日期", value: tx.transactionDate.shortDateString)
                    DetailRow(label: "類型", value: tx.type.displayName)
                    if let merchant = tx.merchantName {
                        DetailRow(label: "商家", value: merchant)
                    }
                    if let last4 = tx.cardLast4 {
                        DetailRow(label: "末四碼", value: last4)
                    }
                    if let score = tx.confidenceScore {
                        DetailRow(label: "辨識度", value: "\(Int(score * 100))%")
                    }
                }
            }

            // Actions
            Section {
                Button(action: {
                    Task {
                        await vm.approve(item)
                        dismiss()
                    }
                }) {
                    Label("確認為正確交易", systemImage: "checkmark.circle.fill")
                        .foregroundColor(.green)
                }

                Button(role: .destructive, action: {
                    Task {
                        await vm.reject(item)
                        dismiss()
                    }
                }) {
                    Label("忽略此筆交易", systemImage: "xmark.circle.fill")
                }
            } header: {
                Text("操作")
            }
        }
        .navigationTitle("確認交易")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if let txId = item.transactionId {
                transaction = try? await TransactionRepository().findById(txId)
            }
        }
    }
}

private struct DetailRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label).foregroundColor(.secondary)
            Spacer()
            Text(value).multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
    }
}
