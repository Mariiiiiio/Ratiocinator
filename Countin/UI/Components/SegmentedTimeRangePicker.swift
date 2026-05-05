import SwiftUI

/// Compact segmented control for analytics time-range selection. Built custom
/// (rather than `Picker(...).pickerStyle(.segmented)`) so we can apply the
/// design system's accent color, animations, and haptics consistently.
struct SegmentedTimeRangePicker: View {
    @Binding var selection: AnalyticsTimeRange

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DesignTokens.Spacing.xs) {
                ForEach(AnalyticsTimeRange.allCases) { range in
                    Button {
                        guard selection != range else { return }
                        HapticFeedback.selection.play()
                        withAnimation(DesignTokens.Motion.microSpring) {
                            selection = range
                        }
                    } label: {
                        Text(range.displayName)
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, DesignTokens.Spacing.md)
                            .padding(.vertical, DesignTokens.Spacing.sm)
                            .background(
                                Capsule().fill(
                                    selection == range
                                    ? DesignTokens.Color.accent
                                    : DesignTokens.Color.surfaceElevated
                                )
                            )
                            .foregroundStyle(selection == range ? .white : DesignTokens.Color.textPrimary)
                    }
                    .buttonStyle(.pressable)
                }
            }
            .padding(.horizontal, DesignTokens.Spacing.lg)
        }
        .scrollIndicators(.hidden)
    }
}
