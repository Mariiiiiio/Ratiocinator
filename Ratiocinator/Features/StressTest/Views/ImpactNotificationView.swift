import SwiftUI

/// Pops up right after saving an expense that meaningfully moves your cash flow
/// (yellow / red). Shows the current situation and danger level via the shared
/// stress verdict card. Green entries never reach here — no over-notifying.
struct ImpactNotificationView: View {
    @Environment(\.locale) private var locale
    let assessment: StressAssessment
    let onDismiss: () -> Void

    private var en: Bool { locale.ratiocinatorUsesEnglish }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                    Text(en ? "This entry affects your cash flow"
                            : "這筆消費會影響你的資金狀況")
                        .font(.headline)
                    StressResultCard(assessment: assessment)
                }
                .padding(DesignTokens.Spacing.lg)
            }
            .navigationTitle(en ? "Cash-flow Check" : "資金影響提醒")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(en ? "Got it" : "知道了") { onDismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
