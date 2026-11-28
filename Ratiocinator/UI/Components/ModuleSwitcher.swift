import SwiftUI

/// Binance-style pill switcher between the 記帳 and 理財 modules. The selected
/// segment is highlighted by an accent capsule that springs between positions
/// via `matchedGeometryEffect`, giving a tactile "switch" feel.
struct ModuleSwitcher: View {
    @Binding var selection: AppState.Module
    @Environment(\.locale) private var locale
    @Namespace private var highlight

    var body: some View {
        HStack(spacing: 0) {
            segment(.accounting, label: locale.ratiocinatorUsesEnglish ? "Accounting" : "記帳", icon: "list.bullet.rectangle.fill")
            segment(.finance, label: locale.ratiocinatorUsesEnglish ? "Finance" : "理財", icon: "chart.line.uptrend.xyaxis")
        }
        .padding(3)
        .background(Capsule().fill(DesignTokens.Color.surfaceElevated))
        .frame(maxWidth: 280)
        // Compact control: cap Dynamic Type like a native segmented control so
        // it stays a usable pill at accessibility text sizes.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private func segment(_ module: AppState.Module, label: String, icon: String) -> some View {
        let isSelected = selection == module
        return Button {
            guard !isSelected else { return }
            HapticFeedback.selection.play()
            withAnimation(DesignTokens.Motion.spring) { selection = module }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.caption.weight(.semibold))
                Text(label).font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(isSelected ? .white : DesignTokens.Color.textSecondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .background {
                if isSelected {
                    Capsule()
                        .fill(module == .finance ? DesignTokens.Color.financeAccent : DesignTokens.Color.accent)
                        .matchedGeometryEffect(id: "moduleHighlight", in: highlight)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
