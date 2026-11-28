import SwiftUI
import VisionKit

/// Camera sheet that scans the left QR on a 統一發票 and returns the parsed
/// result. Falls back to a message on devices without DataScanner support
/// (e.g. the simulator).
struct EInvoiceScannerView: View {
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss

    let onResult: (EInvoiceParseResult) -> Void

    var body: some View {
        NavigationStack {
            Group {
                if DataScannerViewController.isSupported && DataScannerViewController.isAvailable {
                    ScannerRepresentable { payload in
                        if let parsed = EInvoiceParser.parse(payload) {
                            HapticFeedback.success.play()
                            onResult(parsed)
                            dismiss()
                        }
                    }
                    .ignoresSafeArea()
                } else {
                    ContentUnavailableView(
                        locale.ratiocinatorUsesEnglish ? "Camera Unavailable" : "無法使用相機",
                        systemImage: "camera",
                        description: Text(locale.ratiocinatorUsesEnglish
                                          ? "QR scanning needs a device with a camera."
                                          : "發票掃描需要具備相機的裝置。")
                    )
                }
            }
            .navigationTitle(locale.ratiocinatorUsesEnglish ? "Scan Invoice" : "掃描發票")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Text(locale.ratiocinatorUsesEnglish
                     ? "Aim at the LEFT QR code on the invoice."
                     : "對準發票左側的 QR Code。")
                    .font(.footnote)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
                    .padding(DesignTokens.Spacing.md)
                    .frame(maxWidth: .infinity)
                    .background(.regularMaterial)
            }
        }
    }
}

private struct ScannerRepresentable: UIViewControllerRepresentable {
    let onQR: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr])],
            qualityLevel: .fast,
            isHighlightingEnabled: true
        )
        scanner.delegate = context.coordinator
        try? scanner.startScanning()
        return scanner
    }

    func updateUIViewController(_ uiViewController: DataScannerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onQR: onQR) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onQR: (String) -> Void
        init(onQR: @escaping (String) -> Void) { self.onQR = onQR }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            for item in addedItems {
                if case .barcode(let barcode) = item, let payload = barcode.payloadStringValue {
                    onQR(payload)
                }
            }
        }
    }
}
