import UIKit

/// Typed wrapper around UIKit haptic generators. Views must use this enum,
/// never raw UIImpactFeedbackGenerator. This keeps the haptic vocabulary
/// intentional — every haptic ties to a meaningful user event.
enum HapticFeedback {
    /// Subtle tick — used on number-keypad input, chip selection, item swipe-progress.
    case selection

    /// Soft bump — confirms a non-critical action like opening a sheet.
    case soft

    /// Medium impact — confirms a row tap that opens a destination.
    case medium

    /// Success notification — used after persisting a transaction.
    case success

    /// Warning — duplicate detected, budget threshold crossed.
    case warning

    /// Error — destructive action could not complete.
    case error

    @MainActor
    func play() {
        switch self {
        case .selection:
            UISelectionFeedbackGenerator().selectionChanged()
        case .soft:
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        case .medium:
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case .success:
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .warning:
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        case .error:
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }
}
