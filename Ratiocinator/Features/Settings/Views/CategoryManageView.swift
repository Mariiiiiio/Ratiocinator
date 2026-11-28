import SwiftUI

/// 分類管理 — list, add, edit and delete transaction categories from Settings.
/// System categories can be edited (icon/color/name) but not deleted; deleting
/// a custom category re-points its transactions to 未分類 and drops its budget.
struct CategoryManageView: View {
    @Environment(\.locale) private var locale

    @State private var categories: [Category] = []
    @State private var editTarget: Category?
    @State private var showAdd = false
    @State private var error: String?

    private let repo = CategoryRepository()

    var body: some View {
        List {
            section(titleZh: "支出分類", titleEn: "Expense Categories", type: "expense")
            section(titleZh: "收入分類", titleEn: "Income Categories", type: "income")
            othersSection
        }
        .scrollContentBackground(.hidden)
        .navigationTitle(locale.ratiocinatorUsesEnglish ? "Categories" : "分類管理")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showAdd = true
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .task { await load() }
        .sheet(isPresented: $showAdd, onDismiss: { Task { await load() } }) {
            CategoryEditView(editing: nil)
        }
        .sheet(item: $editTarget, onDismiss: { Task { await load() } }) { target in
            CategoryEditView(editing: target)
        }
        .alert("操作失敗", isPresented: .init(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("好") { error = nil }
        } message: {
            Text(error ?? "")
        }
    }

    private func categories(ofType type: String?) -> [Category] {
        categories.filter { $0.transactionType == type }
    }

    @ViewBuilder
    private func section(titleZh: String, titleEn: String, type: String) -> some View {
        let items = categories(ofType: type)
        if !items.isEmpty {
            Section(locale.ratiocinatorUsesEnglish ? titleEn : titleZh) {
                ForEach(items) { category in
                    row(category)
                }
            }
        }
    }

    /// Categories with a nil/other transactionType (transfer, adjustment, …).
    @ViewBuilder
    private var othersSection: some View {
        let items = categories.filter { $0.transactionType != "expense" && $0.transactionType != "income" }
        if !items.isEmpty {
            Section(locale.ratiocinatorUsesEnglish ? "Other" : "其他") {
                ForEach(items) { category in
                    row(category)
                }
            }
        }
    }

    private func row(_ category: Category) -> some View {
        Button {
            editTarget = category
        } label: {
            HStack(spacing: DesignTokens.Spacing.md) {
                ZStack {
                    Circle()
                        .fill(Color(hex: category.color).opacity(0.15))
                        .frame(width: 34, height: 34)
                    Image(systemName: category.sfSymbol)
                        .font(.footnote)
                        .foregroundStyle(Color(hex: category.color))
                }
                Text(category.displayName(locale: locale))
                    .foregroundStyle(DesignTokens.Color.textPrimary)
                Spacer()
                if category.isSystem {
                    Text(locale.ratiocinatorUsesEnglish ? "System" : "系統")
                        .font(.caption2)
                        .padding(.horizontal, DesignTokens.Spacing.sm)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(DesignTokens.Color.surfaceElevated))
                        .foregroundStyle(DesignTokens.Color.textTertiary)
                }
            }
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if !category.isSystem {
                Button(role: .destructive) {
                    Task {
                        do {
                            try await repo.deleteAndReassign(category.id)
                            HapticFeedback.success.play()
                            await load()
                        } catch {
                            self.error = error.localizedDescription
                            HapticFeedback.error.play()
                        }
                    }
                } label: {
                    Label("刪除", systemImage: "trash")
                }
            }
        }
    }

    private func load() async {
        categories = (try? await repo.findOrdered()) ?? []
    }
}

// MARK: - Add / Edit sheet

struct CategoryEditView: View {
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss

    let editing: Category?

    @State private var name = ""
    @State private var transactionType = "expense"
    @State private var icon = "tag"
    @State private var colorHex = "#F4A536"
    @State private var isSaving = false
    @State private var error: String?

    private let repo = CategoryRepository()

    private static let icons = [
        "tag", "cart", "fork.knife", "cup.and.saucer", "car", "bus", "fuelpump",
        "house", "bolt", "drop", "wifi", "phone", "tv", "gamecontroller",
        "gift", "bag", "tshirt", "pawprint", "heart", "cross.case", "pills",
        "book", "graduationcap", "airplane", "tram", "bicycle", "dumbbell",
        "music.note", "film", "camera", "scissors", "wrench.and.screwdriver",
        "banknote", "creditcard", "chart.line.uptrend.xyaxis", "briefcase"
    ]
    private static let colors = [
        "#F4A536", "#F25C5C", "#3FAA6E", "#5B8FCF", "#9B59B6", "#F39C12",
        "#1796B4", "#E67E22", "#2ECC71", "#E84393", "#636E72", "#00B894"
    ]

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSaving
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(locale.ratiocinatorUsesEnglish ? "Name" : "名稱") {
                    TextField(locale.ratiocinatorUsesEnglish ? "e.g. Pets" : "如：毛小孩", text: $name)
                }

                if editing == nil {
                    Section(locale.ratiocinatorUsesEnglish ? "Type" : "類型") {
                        Picker("", selection: $transactionType) {
                            Text(locale.ratiocinatorUsesEnglish ? "Expense" : "支出").tag("expense")
                            Text(locale.ratiocinatorUsesEnglish ? "Income" : "收入").tag("income")
                        }
                        .pickerStyle(.segmented)
                    }
                }

                Section(locale.ratiocinatorUsesEnglish ? "Icon" : "圖示") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 44))], spacing: DesignTokens.Spacing.sm) {
                        ForEach(Self.icons, id: \.self) { symbol in
                            Button {
                                icon = symbol
                                HapticFeedback.selection.play()
                            } label: {
                                Image(systemName: symbol)
                                    .frame(width: 40, height: 40)
                                    .background(
                                        Circle().fill(icon == symbol
                                                      ? Color(hex: colorHex).opacity(0.2)
                                                      : DesignTokens.Color.surfaceElevated)
                                    )
                                    .overlay(
                                        Circle().strokeBorder(icon == symbol ? Color(hex: colorHex) : .clear, lineWidth: 1.5)
                                    )
                                    .foregroundStyle(icon == symbol ? Color(hex: colorHex) : DesignTokens.Color.textSecondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, DesignTokens.Spacing.xs)
                }

                Section(locale.ratiocinatorUsesEnglish ? "Color" : "顏色") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 44))], spacing: DesignTokens.Spacing.sm) {
                        ForEach(Self.colors, id: \.self) { hex in
                            Button {
                                colorHex = hex
                                HapticFeedback.selection.play()
                            } label: {
                                Circle()
                                    .fill(Color(hex: hex))
                                    .frame(width: 34, height: 34)
                                    .overlay(
                                        Circle().strokeBorder(.white, lineWidth: colorHex == hex ? 3 : 0)
                                    )
                                    .shadow(color: .black.opacity(colorHex == hex ? 0.25 : 0), radius: 3)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, DesignTokens.Spacing.xs)
                }
            }
            .navigationTitle(editing == nil
                             ? (locale.ratiocinatorUsesEnglish ? "New Category" : "新增分類")
                             : (locale.ratiocinatorUsesEnglish ? "Edit Category" : "編輯分類"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(editing == nil ? "儲存" : "更新") {
                        Task { await save() }
                    }
                    .disabled(!canSave)
                }
            }
            .task {
                if let editing {
                    name = editing.name
                    transactionType = editing.transactionType ?? "expense"
                    icon = editing.sfSymbol
                    colorHex = editing.color
                }
            }
            .alert("儲存失敗", isPresented: .init(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("好") { error = nil }
            } message: {
                Text(error ?? "")
            }
        }
    }

    private func save() async {
        guard canSave else { return }
        isSaving = true
        defer { isSaving = false }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            if var updated = editing {
                updated.name = trimmed
                updated.icon = icon
                updated.colorHex = colorHex
                _ = try await repo.update(updated)
            } else {
                let sortOrder = try await repo.nextSortOrder()
                let new = Category(
                    id: "cat_custom_\(UUID().uuidString.prefix(8).lowercased())",
                    name: trimmed,
                    icon: icon,
                    colorHex: colorHex,
                    transactionType: transactionType,
                    parentId: nil,
                    isSystem: false,
                    sortOrder: sortOrder,
                    createdAt: Date()
                )
                _ = try await repo.create(new)
            }
            HapticFeedback.success.play()
            dismiss()
        } catch {
            self.error = error.localizedDescription
            HapticFeedback.error.play()
        }
    }
}
