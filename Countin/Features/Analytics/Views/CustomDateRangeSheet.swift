import SwiftUI

/// Sheet to pick an arbitrary `(start, end)` for analytics. End must be ≥ start.
struct CustomDateRangeSheet: View {
    let initialStart: Date
    let initialEnd: Date
    let onApply: (Date, Date) -> Void

    @State private var start: Date
    @State private var end: Date
    @Environment(\.dismiss) private var dismiss

    init(
        initialStart: Date = Calendar.current.date(byAdding: .day, value: -29, to: Date()) ?? Date(),
        initialEnd: Date = Date(),
        onApply: @escaping (Date, Date) -> Void
    ) {
        self.initialStart = initialStart
        self.initialEnd = initialEnd
        self.onApply = onApply
        self._start = State(initialValue: initialStart)
        self._end = State(initialValue: initialEnd)
    }

    private var isValid: Bool { end >= start }

    var body: some View {
        NavigationStack {
            Form {
                Section("區間") {
                    DatePicker("開始", selection: $start, in: ...Date(), displayedComponents: .date)
                    DatePicker("結束", selection: $end, in: start...Date(), displayedComponents: .date)
                }

                Section {
                    quickRangeRow("過去 7 天", days: 6)
                    quickRangeRow("過去 30 天", days: 29)
                    quickRangeRow("過去 90 天", days: 89)
                }
            }
            .navigationTitle("自訂時間")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("套用") {
                        HapticFeedback.success.play()
                        onApply(start, end)
                        dismiss()
                    }
                    .disabled(!isValid)
                }
            }
        }
    }

    private func quickRangeRow(_ label: String, days: Int) -> some View {
        Button {
            HapticFeedback.selection.play()
            let cal = Calendar.current
            end = Date()
            start = cal.date(byAdding: .day, value: -days, to: end) ?? end
        } label: {
            HStack {
                Text(LocalizedStringKey(label))
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(DesignTokens.Color.textTertiary)
            }
        }
        .foregroundStyle(DesignTokens.Color.textPrimary)
    }
}
