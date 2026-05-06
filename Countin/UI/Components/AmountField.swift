import SwiftUI

/// Large numeric display + custom calculator keypad. Adding a transaction is
/// the most-used flow in the app; this field is the entry point.
///
/// Why a custom keypad rather than the default `keyboardType: .decimalPad`?
/// 1. Inline operators (+, −, ×, ÷) so `150 + 35` works without leaving the field
/// 2. Larger touch targets, calculator-style ergonomics
/// 3. Always-visible — no keyboard show/hide animation noise
///
/// `amount` is updated live as the user types. When operators are pressed,
/// the previous value is kept in `accumulator` and committed when `=` is
/// pressed, when an additional operator is pressed, or when the parent saves.
struct AmountField: View {
    @Binding var amount: Double

    @State private var displayText: String = "0"
    @State private var accumulator: Double = 0
    @State private var pendingOp: Op?
    @State private var justEvaluated: Bool = false

    enum Op {
        case add, subtract, multiply, divide
        var symbol: String {
            switch self {
            case .add:      return "+"
            case .subtract: return "−"
            case .multiply: return "×"
            case .divide:   return "÷"
            }
        }
    }

    var body: some View {
        VStack(spacing: DesignTokens.Spacing.lg) {
            // Display
            HStack {
                if let pendingOp {
                    Text("\(formatted(accumulator)) \(pendingOp.symbol)")
                        .font(DesignTokens.Typography.body)
                        .foregroundStyle(DesignTokens.Color.textTertiary)
                }
                Spacer()
            }
            .padding(.horizontal, DesignTokens.Spacing.xl)

            Text(displayText)
                .font(DesignTokens.Typography.amountHero(size: 56))
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.horizontal, DesignTokens.Spacing.xl)

            // Keypad
            keypad
                .padding(.horizontal, DesignTokens.Spacing.lg)
        }
        .onAppear {
            syncDisplayFromExternalAmount(amount)
        }
        .onChange(of: amount) { _, newValue in
            syncDisplayFromExternalAmount(newValue)
        }
    }

    // MARK: - Keypad

    private var keypad: some View {
        Grid(horizontalSpacing: DesignTokens.Spacing.sm, verticalSpacing: DesignTokens.Spacing.sm) {
            GridRow {
                digitKey("7"); digitKey("8"); digitKey("9"); opKey(.divide)
            }
            GridRow {
                digitKey("4"); digitKey("5"); digitKey("6"); opKey(.multiply)
            }
            GridRow {
                digitKey("1"); digitKey("2"); digitKey("3"); opKey(.subtract)
            }
            GridRow {
                key(label: ".", action: pressDecimal)
                digitKey("0")
                key(label: "⌫", action: pressBackspace)
                opKey(.add)
            }
        }
    }

    private func digitKey(_ digit: String) -> some View {
        key(label: digit, action: { pressDigit(digit) })
    }

    private func opKey(_ op: Op) -> some View {
        Button {
            pressOp(op)
        } label: {
            Text(op.symbol)
                .font(.title2.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(pendingOp == op ? DesignTokens.Color.accent : DesignTokens.Color.surfaceElevated)
                .foregroundStyle(pendingOp == op ? .white : DesignTokens.Color.accent)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input, style: .continuous))
        }
        .buttonStyle(.pressable)
    }

    private func key(label: String, action: @escaping () -> Void) -> some View {
        Button(action: {
            HapticFeedback.selection.play()
            action()
        }) {
            Text(label)
                .font(.title2.weight(.medium))
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(DesignTokens.Color.surfaceElevated)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input, style: .continuous))
        }
        .buttonStyle(.pressable)
    }

    // MARK: - Actions

    private func pressDigit(_ digit: String) {
        if justEvaluated {
            displayText = digit
            justEvaluated = false
        } else if displayText == "0" {
            displayText = digit
        } else if displayText.count < 12 {
            displayText += digit
        }
        publishAmount()
    }

    private func pressDecimal() {
        if justEvaluated {
            displayText = "0."
            justEvaluated = false
        } else if !displayText.contains(".") {
            displayText += "."
        }
        publishAmount()
    }

    private func pressBackspace() {
        if justEvaluated || displayText.count <= 1 {
            displayText = "0"
            justEvaluated = false
        } else {
            displayText.removeLast()
        }
        publishAmount()
    }

    private func pressOp(_ op: Op) {
        let current = parsedDisplay
        if let pending = pendingOp {
            accumulator = apply(pending, lhs: accumulator, rhs: current)
        } else {
            accumulator = current
        }
        pendingOp = op
        displayText = "0"
        justEvaluated = false
        publishAmount()
    }

    /// Commits any pending operator. Call this from the parent before reading `amount`.
    func evaluate() {
        if let pending = pendingOp {
            let result = apply(pending, lhs: accumulator, rhs: parsedDisplay)
            displayText = formatted(result)
            accumulator = 0
            pendingOp = nil
            justEvaluated = true
            publishAmount()
        }
    }

    // MARK: - Helpers

    private var parsedDisplay: Double { Double(displayText) ?? 0 }

    private func apply(_ op: Op, lhs: Double, rhs: Double) -> Double {
        switch op {
        case .add:      return lhs + rhs
        case .subtract: return lhs - rhs
        case .multiply: return lhs * rhs
        case .divide:   return rhs == 0 ? lhs : lhs / rhs
        }
    }

    private func formatted(_ value: Double) -> String {
        if value.truncatingRemainder(dividingBy: 1) == 0 {
            return String(Int64(value))
        }
        return String(value)
    }

    private func publishAmount() {
        // While typing, surface the *current* display value so the parent can
        // disable Save until > 0. The parent calls `evaluate()` before save
        // to commit any pending operator.
        let live = parsedDisplay
        let total: Double
        if let pending = pendingOp {
            total = apply(pending, lhs: accumulator, rhs: live)
        } else {
            total = live
        }
        amount = total
    }

    private func syncDisplayFromExternalAmount(_ value: Double) {
        guard pendingOp == nil else { return }
        guard abs(parsedDisplay - value) > 0.0001 else { return }
        displayText = formatted(max(0, value))
        accumulator = 0
        justEvaluated = false
    }
}
