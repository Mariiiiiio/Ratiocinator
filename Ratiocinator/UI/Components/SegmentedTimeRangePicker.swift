import SwiftUI

/// Compact segmented control for analytics time-range selection. Built custom
/// (rather than `Picker(...).pickerStyle(.segmented)`) so we can apply the
/// design system's accent color, animations, and haptics consistently.
///
/// The trailing "自訂" chip opens a date-range picker sheet. When the user
/// applies a custom range, `selection` is set to `.custom(start:end:)` and the
/// chip displays the formatted range (e.g. "5/1 – 5/15").
struct SegmentedTimeRangePicker: View {
    @Environment(\.locale) private var locale
    @Binding var selection: AnalyticsTimeRange
    @State private var showCustomSheet = false

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DesignTokens.Spacing.xs) {
                ForEach(AnalyticsTimeRange.presets, id: \.id) { range in
                    chip(label: range.displayName(locale: locale), isSelected: selection == range) {
                        guard selection != range else { return }
                        HapticFeedback.selection.play()
                        withAnimation(DesignTokens.Motion.microSpring) {
                            selection = range
                        }
                    }
                }

                customChip
            }
            .padding(.horizontal, DesignTokens.Spacing.lg)
        }
        .scrollIndicators(.hidden)
        .sheet(isPresented: $showCustomSheet) {
            customSheet
        }
    }

    private var customChip: some View {
        chip(
            label: selection.isCustom ? selection.displayName(locale: locale) : (locale.ratiocinatorUsesEnglish ? "Custom" : "自訂"),
            isSelected: selection.isCustom,
            icon: "calendar"
        ) {
            showCustomSheet = true
        }
    }

    private func chip(
        label: String,
        isSelected: Bool,
        icon: String? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            action()
        } label: {
            HStack(spacing: 4) {
                if let icon {
                    Image(systemName: icon).font(.caption.weight(.semibold))
                }
                Text(label)
                    .font(.subheadline.weight(.medium))
            }
            .padding(.horizontal, DesignTokens.Spacing.md)
            .padding(.vertical, DesignTokens.Spacing.sm)
            .background(
                Capsule().fill(
                    isSelected
                    ? DesignTokens.Color.accent
                    : DesignTokens.Color.surfaceElevated
                )
            )
            .foregroundStyle(isSelected ? .white : DesignTokens.Color.textPrimary)
        }
        .buttonStyle(.pressable)
    }

    private var customSheet: some View {
        let (initStart, initEnd): (Date, Date) = {
            if case .custom(let s, let e) = selection { return (s, e) }
            let cal = Calendar.current
            let end = Date()
            let start = cal.date(byAdding: .day, value: -29, to: end) ?? end
            return (start, end)
        }()
        return CustomDateRangeSheet(initialStart: initStart, initialEnd: initEnd) { s, e in
            withAnimation(DesignTokens.Motion.microSpring) {
                selection = .custom(start: s, end: e)
            }
        }
    }
}
