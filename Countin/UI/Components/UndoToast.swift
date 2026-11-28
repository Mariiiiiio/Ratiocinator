import SwiftUI

/// 5-second auto-dismiss toast with a single Undo action. Used after any
/// destructive operation (swipe-to-delete, clear data) so users never face
/// modal confirm dialogs.
///
/// Lifecycle:
///   - On appear, start a 5s timer; after expiry, invoke `onCommit` and dismiss
///   - User taps Undo → invoke `onUndo`, cancel timer, dismiss
///
/// Owners typically:
///   1. Optimistically remove the item from the in-memory list
///   2. Show the toast
///   3. In `onCommit`, run the actual repository delete
///   4. In `onUndo`, restore the item
struct UndoToast: View {
    let message: String
    var duration: TimeInterval = 3
    let onUndo: () -> Void
    let onCommit: () -> Void

    @State private var remaining: TimeInterval
    @State private var task: Task<Void, Never>?

    init(message: String,
         duration: TimeInterval = 1.5,
         onUndo: @escaping () -> Void,
         onCommit: @escaping () -> Void) {
        self.message = message
        self.duration = duration
        self.onUndo = onUndo
        self.onCommit = onCommit
        self._remaining = State(initialValue: duration)
    }

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.md) {
            ProgressRingMini(progress: remaining / duration)
                .frame(width: 18, height: 18)
                .foregroundStyle(DesignTokens.Color.textSecondary)

            Text(message)
                .font(DesignTokens.Typography.footnote.weight(.medium))
                .foregroundStyle(DesignTokens.Color.textPrimary)

            Spacer(minLength: DesignTokens.Spacing.md)

            Button("復原") {
                cancel()
                HapticFeedback.medium.play()
                onUndo()
            }
            .font(DesignTokens.Typography.footnote.weight(.semibold))
            .foregroundStyle(DesignTokens.Color.accent)
            .buttonStyle(.pressable)
        }
        .padding(.horizontal, DesignTokens.Spacing.lg)
        .padding(.vertical, DesignTokens.Spacing.md)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous))
        .shadow(
            color: DesignTokens.Shadow.elevated.color,
            radius: DesignTokens.Shadow.elevated.radius,
            y: DesignTokens.Shadow.elevated.y
        )
        .padding(.horizontal, DesignTokens.Spacing.lg)
        .onAppear { start() }
        .onDisappear { task?.cancel() }
    }

    private func start() {
        task?.cancel()
        let tick: TimeInterval = 0.05
        task = Task { @MainActor in
            while remaining > 0 {
                try? await Task.sleep(nanoseconds: UInt64(tick * 1_000_000_000))
                if Task.isCancelled { return }
                remaining = max(0, remaining - tick)
            }
            if !Task.isCancelled {
                onCommit()
            }
        }
    }

    private func cancel() {
        task?.cancel()
        task = nil
    }
}

private struct ProgressRingMini: View {
    let progress: Double

    var body: some View {
        ZStack {
            Circle().stroke(.tertiary, lineWidth: 2)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(.tint, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 0.05), value: progress)
        }
    }
}
