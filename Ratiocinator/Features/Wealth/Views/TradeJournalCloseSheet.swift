import SwiftUI

/// 出場後覆盤：結果、有沒有照計畫、當時的情緒、這一單學到什麼。
struct TradeJournalCloseSheet: View {
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss

    let entry: TradeJournalEntry
    var onComplete: (() -> Void)?

    @State private var result: TradeJournalEntry.Result = .profit
    @State private var followedPlan = true
    @State private var emotion: TradeJournalEntry.Emotion = .calm
    @State private var lessonsLearned = ""
    @State private var isSaving = false
    @State private var error: String?

    private let repo = TradeJournalRepository()

    var body: some View {
        NavigationStack {
            Form {
                Section(locale.ratiocinatorUsesEnglish ? "Result" : "結果：獲利／虧損／打平") {
                    Picker("", selection: $result) {
                        ForEach(TradeJournalEntry.Result.allCases) { r in
                            Text(r.displayName(locale: locale)).tag(r)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                Section(locale.ratiocinatorUsesEnglish ? "Followed the plan?" : "有沒有照計畫執行？") {
                    Toggle(locale.ratiocinatorUsesEnglish ? "Followed plan" : "有照計畫執行", isOn: $followedPlan)
                }
                Section(locale.ratiocinatorUsesEnglish ? "Emotion at the time" : "當時的情緒") {
                    Picker("", selection: $emotion) {
                        ForEach(TradeJournalEntry.Emotion.allCases) { e in
                            Text(e.displayName(locale: locale)).tag(e)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                Section(locale.ratiocinatorUsesEnglish ? "What did you learn?" : "這一單學到什麼") {
                    TextField(locale.ratiocinatorUsesEnglish ? "Optional" : "選填", text: $lessonsLearned, axis: .vertical)
                        .lineLimit(3...6)
                }
            }
            .navigationTitle(locale.ratiocinatorUsesEnglish ? "Close Out" : "結算")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(locale.ratiocinatorUsesEnglish ? "Cancel" : "取消") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(locale.ratiocinatorUsesEnglish ? "Save" : "儲存") {
                        Task { await save() }
                    }
                    .disabled(isSaving)
                }
            }
            .alert(locale.ratiocinatorUsesEnglish ? "Save Failed" : "儲存失敗", isPresented: errorBinding) {
                Button(locale.ratiocinatorUsesEnglish ? "OK" : "好") { error = nil }
            } message: { Text(error ?? "") }
        }
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        do {
            let trimmed = lessonsLearned.trimmingCharacters(in: .whitespacesAndNewlines)
            _ = try await repo.close(
                id: entry.id, result: result, followedPlan: followedPlan,
                emotion: emotion, lessonsLearned: trimmed.isEmpty ? nil : trimmed)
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
