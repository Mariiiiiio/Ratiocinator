import SwiftUI

/// Horizontal scrolling chip strip for category selection. Used inside the
/// AddTransaction sheet. The categories are pre-sorted by the parent
/// (e.g. recency × frequency in production; sortOrder for v1).
struct CategoryPicker: View {
    let categories: [Category]
    @Binding var selectedId: String?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DesignTokens.Spacing.sm) {
                ForEach(categories) { category in
                    CategoryChip(
                        category: category,
                        isSelected: selectedId == category.id
                    ) {
                        selectedId = category.id
                    }
                }
            }
            .padding(.horizontal, DesignTokens.Spacing.lg)
        }
        .scrollIndicators(.hidden)
    }
}
