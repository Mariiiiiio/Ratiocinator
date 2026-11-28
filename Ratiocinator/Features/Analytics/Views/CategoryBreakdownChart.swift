import Charts
import SwiftUI

/// Donut chart showing share-of-spending by category for the selected range.
/// Tap a slice to surface its name + amount in the centre overlay.
struct CategoryBreakdownChart: View {
    @Environment(\.locale) private var locale

    let breakdown: [AnalyticsService.CategoryTotal]
    /// Drill-in: legend row tap → open the filtered transaction list.
    var onDrill: ((AnalyticsService.CategoryTotal) -> Void)? = nil

    @State private var selectedAngle: Double?
    @State private var selectedId: String?

    private var total: Double { breakdown.reduce(0) { $0 + $1.total } }

    private var selectedSlice: AnalyticsService.CategoryTotal? {
        guard let id = selectedId else { return nil }
        return breakdown.first { $0.id == id }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            HStack {
                Text("分類佔比")
                    .font(.headline)
                Spacer()
                Text(RatiocinatorL10n.itemCount(breakdown.count, singular: "category", plural: "categories", zhUnit: "類", locale: locale))
                    .font(.caption)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
            }

            if breakdown.isEmpty {
                emptyState
            } else {
                chart
                legend
            }
        }
        .cardStyle()
    }

    private var emptyState: some View {
        Text("此區間尚無支出")
            .font(.subheadline)
            .foregroundStyle(DesignTokens.Color.textSecondary)
            .frame(maxWidth: .infinity, minHeight: 160)
    }

    private var chart: some View {
        Chart(breakdown) { slice in
            SectorMark(
                angle: .value("金額", slice.total),
                innerRadius: .ratio(0.65),
                angularInset: 1.5
            )
            .foregroundStyle(Color(hex: slice.colorHex ?? "#AAAAAA"))
            .opacity(selectedId == nil || selectedId == slice.id ? 1 : 0.3)
        }
        .frame(height: 180)
        .chartAngleSelection(value: $selectedAngle)
        .onChange(of: selectedAngle) { _, newValue in
            updateSelection(angle: newValue)
        }
        // Crash guard: a stale angle selection resolved against a freshly
        // replaced (possibly smaller/empty) sector layout is a known Swift
        // Charts precondition crash. Drop the selection whenever data swaps.
        .onChange(of: breakdown) { _, _ in
            selectedAngle = nil
            selectedId = nil
        }
        .overlay {
            VStack(spacing: 2) {
                if let s = selectedSlice {
                    Text(s.name.localizedCategoryName(locale: locale))
                        .font(.caption)
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                    Text(s.total.twdString(locale: locale))
                        .font(DesignTokens.Typography.amountInline(size: 18))
                } else {
                    Text("總計")
                        .font(.caption)
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                    Text(total.twdString(locale: locale))
                        .font(DesignTokens.Typography.amountInline(size: 18))
                }
            }
        }
    }

    private var legend: some View {
        VStack(spacing: DesignTokens.Spacing.xs) {
            ForEach(breakdown.prefix(5)) { slice in
                Button {
                    onDrill?(slice)
                } label: {
                    HStack(spacing: DesignTokens.Spacing.sm) {
                        Circle()
                            .fill(Color(hex: slice.colorHex ?? "#AAAAAA"))
                            .frame(width: 10, height: 10)
                        Text(slice.name.localizedCategoryName(locale: locale))
                            .font(.subheadline)
                        Spacer()
                        if total > 0 {
                            Text("\(Int(slice.total / total * 100))%")
                                .font(.caption)
                                .foregroundStyle(DesignTokens.Color.textSecondary)
                        }
                        Text(slice.total.twdString(locale: locale))
                            .font(DesignTokens.Typography.amountInline(size: 14))
                            .foregroundStyle(DesignTokens.Color.textPrimary)
                        if onDrill != nil {
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(DesignTokens.Color.textTertiary)
                        }
                    }
                }
                .buttonStyle(.plain)
                .disabled(onDrill == nil)
            }
            if breakdown.count > 5 {
                Text(locale.ratiocinatorUsesEnglish
                     ? "+ \(breakdown.count - 5) more categories"
                     : "+ \(breakdown.count - 5) 個其他分類")
                    .font(.caption)
                    .foregroundStyle(DesignTokens.Color.textTertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func updateSelection(angle: Double?) {
        guard let angle, !breakdown.isEmpty, total > 0 else { selectedId = nil; return }
        var cumulative: Double = 0
        for slice in breakdown {
            cumulative += slice.total
            if angle <= cumulative {
                selectedId = slice.id
                HapticFeedback.selection.play()
                return
            }
        }
        selectedId = nil
    }
}
