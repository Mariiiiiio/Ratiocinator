import SwiftUI

/// Large numeric display + custom calculator keypad. Adding a transaction is
/// the most-used flow in the app; this field is the entry point.
///
/// This behaves like a receipt-totaling keypad, not a generic calculator:
/// `146 + 36` immediately publishes `182`, and the user can save without
/// pressing equals. The expression stays visible so the typed amount never
/// feels like it disappeared.
struct AmountField: View {
    @Binding var amount: Double

    @State private var entryText: String = "0"
    @State private var expression: [Token] = []
    @State private var justApplied: Bool = false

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

    private enum Token {
        case number(Decimal)
        case op(Op)
    }

    var body: some View {
        VStack(spacing: DesignTokens.Spacing.lg) {
            HStack {
                if !expressionPreview.isEmpty {
                    Text(expressionPreview)
                        .font(DesignTokens.Typography.body)
                        .foregroundStyle(DesignTokens.Color.textTertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                Spacer()
            }
            .frame(height: 22)
            .padding(.horizontal, DesignTokens.Spacing.xl)

            Text(displayText)
                .font(DesignTokens.Typography.amountHero(size: 56))
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText())
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.horizontal, DesignTokens.Spacing.xl)

            keypad
                .padding(.horizontal, DesignTokens.Spacing.lg)

            if hasExpression {
                applyResultButton
                    .padding(.horizontal, DesignTokens.Spacing.lg)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.85), value: hasExpression)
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
                backspaceKey
                opKey(.add)
            }
        }
    }

    private func digitKey(_ digit: String) -> some View {
        key(label: digit, action: { pressDigit(digit) })
    }

    private func opKey(_ op: Op) -> some View {
        Button {
            HapticFeedback.selection.play()
            pressOp(op)
        } label: {
            Text(op.symbol)
                .font(.title2.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(lastOp == op ? DesignTokens.Color.accent : DesignTokens.Color.surfaceElevated)
                .foregroundStyle(lastOp == op ? .white : DesignTokens.Color.accent)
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

    private var backspaceKey: some View {
        Button {
            HapticFeedback.selection.play()
            pressBackspace()
        } label: {
            Image(systemName: "delete.left")
                .font(.title2.weight(.medium))
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(DesignTokens.Color.surfaceElevated)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input, style: .continuous))
        }
        .buttonStyle(.pressable)
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                HapticFeedback.warning.play()
                clearAll()
            }
        )
    }

    private var applyResultButton: some View {
        Button {
            HapticFeedback.selection.play()
            applyResult()
        } label: {
            Text("= \(displayText)")
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .background(DesignTokens.Color.accent)
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input, style: .continuous))
        }
        .buttonStyle(.pressable)
    }

    // MARK: - Actions

    private func pressDigit(_ digit: String) {
        if justApplied {
            expression.removeAll()
            entryText = digit
            justApplied = false
        } else if entryText == "0" {
            entryText = digit
        } else if entryText.count < 12 {
            entryText += digit
        }
        publishAmount()
    }

    private func pressDecimal() {
        if justApplied {
            expression.removeAll()
            entryText = "0."
            justApplied = false
        } else if !entryText.contains(".") {
            entryText += "."
        }
        publishAmount()
    }

    private func pressBackspace() {
        if justApplied {
            clearAll()
        } else if entryText.count > 1 {
            entryText.removeLast()
            publishAmount()
        } else if entryText != "0" {
            entryText = "0"
            publishAmount()
        } else if !expression.isEmpty {
            expression.removeLast()
            if let last = expression.last, case .number(let number) = last {
                entryText = formatted(number)
                expression.removeLast()
            }
            publishAmount()
        }
    }

    private func pressOp(_ op: Op) {
        justApplied = false

        if entryText != "0" || expression.isEmpty || entryText.contains(".") {
            expression.append(.number(parsedEntry))
            entryText = "0"
        }

        if let last = expression.last, case .op = last {
            expression.removeLast()
        }
        expression.append(.op(op))
        publishAmount()
    }

    private func applyResult() {
        let result = evaluatedAmount
        expression.removeAll()
        entryText = formatted(result)
        justApplied = true
        publishAmount()
    }

    private func clearAll() {
        expression.removeAll()
        entryText = "0"
        justApplied = false
        publishAmount()
    }

    // MARK: - Helpers

    private var hasExpression: Bool {
        expression.contains { token in
            if case .op = token { return true }
            return false
        }
    }

    private var lastOp: Op? {
        guard case .op(let op)? = expression.last else { return nil }
        return op
    }

    private var parsedEntry: Decimal {
        Decimal(string: entryText, locale: Locale(identifier: "en_US_POSIX")) ?? 0
    }

    private var displayText: String {
        formatted(evaluatedAmount)
    }

    private var expressionPreview: String {
        guard hasExpression else { return "" }
        var parts = expression.map { token -> String in
            switch token {
            case .number(let number): return formatted(number)
            case .op(let op): return op.symbol
            }
        }
        if shouldShowEntryInPreview {
            parts.append(formatted(parsedEntry))
        }
        return parts.joined(separator: " ")
    }

    private var shouldShowEntryInPreview: Bool {
        guard hasExpression else { return false }
        return entryText != "0" || entryText.contains(".")
    }

    private var evaluatedAmount: Decimal {
        var tokens = expression
        if shouldShowEntryInPreview || tokens.isEmpty {
            tokens.append(.number(parsedEntry))
        }
        return evaluate(tokens)
    }

    private func evaluate(_ tokens: [Token]) -> Decimal {
        var currentOp: Op?
        var total: Decimal?

        for token in tokens {
            switch token {
            case .number(let number):
                guard let running = total, let op = currentOp else {
                    total = number
                    continue
                }
                total = apply(op, lhs: running, rhs: number)
                currentOp = nil
            case .op(let op):
                currentOp = op
            }
        }

        return total ?? 0
    }

    private func apply(_ op: Op, lhs: Decimal, rhs: Decimal) -> Decimal {
        switch op {
        case .add:
            return lhs + rhs
        case .subtract:
            return lhs - rhs
        case .multiply:
            return lhs * rhs
        case .divide:
            guard rhs != 0 else { return lhs }
            return NSDecimalNumber(decimal: lhs)
                .dividing(by: NSDecimalNumber(decimal: rhs))
                .decimalValue
        }
    }

    private func formatted(_ value: Decimal) -> String {
        let number = NSDecimalNumber(decimal: value)
        if number.doubleValue.truncatingRemainder(dividingBy: 1) == 0 {
            return String(number.int64Value)
        }

        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 2
        formatter.usesGroupingSeparator = false
        return formatter.string(from: number) ?? "\(number.doubleValue)"
    }

    private func publishAmount() {
        amount = max(0, NSDecimalNumber(decimal: evaluatedAmount).doubleValue)
    }

    private func syncDisplayFromExternalAmount(_ value: Double) {
        guard expression.isEmpty else { return }
        guard abs(NSDecimalNumber(decimal: parsedEntry).doubleValue - value) > 0.0001 else { return }
        entryText = formatted(Decimal(value < 0 ? 0 : value))
        justApplied = false
    }
}
