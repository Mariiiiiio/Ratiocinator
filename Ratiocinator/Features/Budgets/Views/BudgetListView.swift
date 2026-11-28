import SwiftUI

struct BudgetListView: View {
    @State private var vm = BudgetListViewModel()
    @State private var editTarget: Budget?
    @State private var showAdd = false

    var body: some View {
        Group {
            if vm.progresses.isEmpty && !vm.isLoading {
                ContentUnavailableView {
                    Label("尚無預算", systemImage: "target")
                } description: {
                    Text("為任一分類設定每月預算，超支會在 Dashboard 提醒你")
                } actions: {
                    Button("新增預算") { showAdd = true }
                        .buttonStyle(.borderedProminent)
                        .tint(DesignTokens.Color.accent)
                }
            } else {
                List {
                    ForEach(vm.progresses) { progress in
                        ZStack {
                            // NavigationLink hidden behind the row so the chevron
                            // doesn't disturb the progress-bar layout.
                            NavigationLink(destination: BudgetDetailView(budget: progress.budget)) {
                                EmptyView()
                            }
                            .opacity(0)

                            BudgetProgressBar(progress: progress)
                                .padding(.vertical, DesignTokens.Spacing.xs)
                        }
                        .swipeActions(edge: .leading) {
                            Button {
                                editTarget = progress.budget
                            } label: {
                                Label("編輯", systemImage: "pencil")
                            }
                            .tint(DesignTokens.Color.accent)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                Task { await vm.delete(id: progress.id) }
                                HapticFeedback.warning.play()
                            } label: {
                                Label("刪除", systemImage: "trash")
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .navigationTitle("預算")
        .onReceive(NotificationCenter.default.publisher(for: .ratiocinatorTransactionsChanged)) { _ in
            Task { await vm.load() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .ratiocinatorBudgetsChanged)) { _ in
            Task { await vm.load() }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showAdd = true
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .task { await vm.load() }
        .onAppear { Task { await vm.load() } }
        .refreshable { await vm.load() }
        .sheet(isPresented: $showAdd) {
            BudgetEditView(editing: nil) { _ in
                Task { await vm.load() }
            }
        }
        .sheet(item: $editTarget) { target in
            BudgetEditView(editing: target) { _ in
                Task { await vm.load() }
            }
        }
    }
}
