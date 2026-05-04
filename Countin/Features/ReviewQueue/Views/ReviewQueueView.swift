import SwiftUI

struct ReviewQueueView: View {
    @Environment(AppState.self) private var appState
    @State private var vm = ReviewQueueViewModel()

    var body: some View {
        NavigationStack {
            Group {
                if vm.isLoading {
                    ProgressView("載入中...")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if vm.items.isEmpty {
                    ContentUnavailableView(
                        "無待確認項目",
                        systemImage: "checkmark.circle.fill",
                        description: Text("所有交易已確認，系統運作正常")
                    )
                } else {
                    List {
                        Section {
                            Text("以下交易需要您確認分類是否正確。低辨識度或疑似重複的交易會在此顯示。")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }

                        ForEach(vm.items, id: \.id) { item in
                            NavigationLink(destination: ReviewItemDetailView(item: item, vm: vm)) {
                                ReviewQueueRowView(item: item)
                            }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    Task { await vm.reject(item) }
                                } label: {
                                    Label("忽略", systemImage: "xmark.circle")
                                }
                            }
                            .swipeActions(edge: .leading) {
                                Button {
                                    Task { await vm.approve(item) }
                                } label: {
                                    Label("確認", systemImage: "checkmark.circle")
                                }
                                .tint(.green)
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("待確認（\(vm.items.count)）")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: { Task { await vm.load() } }) {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
            .task { await vm.load() }
            .overlay(alignment: .bottom) {
                if let msg = vm.successMessage {
                    Text(msg)
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Color.black.opacity(0.75))
                        .clipShape(Capsule())
                        .padding(.bottom, 20)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .onAppear {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                                vm.successMessage = nil
                            }
                        }
                }
            }
            .animation(.easeInOut(duration: 0.3), value: vm.successMessage)
        }
    }
}

// MARK: - Row View

struct ReviewQueueRowView: View {
    let item: ReviewQueueItem

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: reasonIcon)
                    .foregroundColor(reasonColor)
                Text(item.reason.displayName)
                    .font(.caption.weight(.semibold))
                    .foregroundColor(reasonColor)
                Spacer()
                Text(item.createdAt.shortDateString)
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            if let detail = item.reasonDetail {
                Text(detail)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private var reasonIcon: String {
        switch item.reason {
        case .lowConfidence:    return "questionmark.circle"
        case .duplicateSuspect: return "arrow.triangle.2.circlepath"
        case .unknownType:      return "exclamationmark.triangle"
        case .parseError:       return "xmark.circle"
        case .missingAccount:   return "creditcard.trianglebadge.exclamationmark"
        }
    }

    private var reasonColor: Color {
        switch item.reason {
        case .lowConfidence:    return .orange
        case .duplicateSuspect: return .yellow
        case .unknownType:      return .red
        case .parseError:       return .red
        case .missingAccount:   return .blue
        }
    }
}
