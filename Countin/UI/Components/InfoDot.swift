import SwiftUI

/// 欄位旁的 ⓘ 說明按鈕：點擊彈出 popover 顯示說明文字，
/// 取代佔版面的 caption（設定頁瘦身用）。
struct InfoDot: View {
    let text: String
    @State private var showing = false

    var body: some View {
        Button {
            showing = true
        } label: {
            Image(systemName: "info.circle")
                .font(.subheadline)
                .foregroundStyle(DesignTokens.Color.textTertiary)
        }
        .buttonStyle(.borderless)  // List row 內才能獨立點擊，不觸發整列
        .popover(isPresented: $showing) {
            Text(text)
                .font(.footnote)
                .multilineTextAlignment(.leading)
                // popover 不會自動給內容長高：fixedSize 強制多行展開、
                // 固定寬度才會換行，否則長文被壓成一行截斷。
                .fixedSize(horizontal: false, vertical: true)
                .padding(DesignTokens.Spacing.lg)
                .frame(width: 280, alignment: .leading)
                .presentationCompactAdaptation(.popover)  // iPhone 上保持氣泡而非 sheet
        }
        .accessibilityLabel(Text("說明"))
    }
}
