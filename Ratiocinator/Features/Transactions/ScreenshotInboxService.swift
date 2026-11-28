import BackgroundTasks
import Foundation
import Photos
import UserNotifications

/// A payment screenshot found in the photo library, parsed and ready to import.
struct ScreenshotCandidate: Identifiable, Sendable {
    let assetLocalIdentifier: String
    let parse: PaymentScreenshotResult

    var id: String { assetLocalIdentifier }
    /// UNIQUE contentHash → the same screenshot can never be imported twice.
    var contentHash: String { "screenshot:\(assetLocalIdentifier)" }
}

/// 相簿自動偵測刷卡截圖：on foreground, scan screenshots taken since the last
/// check, OCR them with `PaymentScreenshotParser`, and offer a one-tap import.
@MainActor
final class ScreenshotInboxService {

    static let shared = ScreenshotInboxService()

    static let enabledKey = "ratiocinator.screenshotAutoScan"
    static let scanHourKey = "ratiocinator.screenshotScanHour"
    static let defaultScanHour = 21
    private static let lastScanDayKey = "ratiocinator.screenshotLastScanDay"
    /// Must match BGTaskSchedulerPermittedIdentifiers in project.yml.
    nonisolated static let bgTaskIdentifier = "com.ratiocinator.app.screenshotScan"
    // ponytail: 20 screenshots per scan keeps OCR under ~2s; raise if users
    // batch more than that between app opens.
    private static let scanLimit = 20

    private var isScanning = false

    private init() {}

    var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: Self.enabledKey)
    }

    /// User-chosen daily scan hour (每日掃描時間), default 21:00.
    var scanHour: Int {
        UserDefaults.standard.object(forKey: Self.scanHourKey) as? Int ?? Self.defaultScanHour
    }

    /// Foreground catch-up gate: the background task is best-effort (iOS
    /// decides the actual run time), so opening the app after `scanHour`
    /// also triggers the scan — at most once per day either way.
    func shouldScanNow() -> Bool {
        guard isEnabled, isAuthorized, !isScanning else { return false }
        let cal = Calendar.current
        let now = Date()
        if let lastDay = UserDefaults.standard.object(forKey: Self.lastScanDayKey) as? Date,
           cal.isDate(lastDay, inSameDayAs: now) {
            return false
        }
        return cal.component(.hour, from: now) >= scanHour
    }

    // MARK: - Background task (BGTaskScheduler)

    /// Register the background scan handler. Must run before app launch
    /// finishes (called from AppDelegate).
    nonisolated static func registerBackgroundTask() {
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: bgTaskIdentifier, using: nil
        ) { task in
            nonisolated(unsafe) let task = task
            let work = Task { @MainActor in
                _ = await ScreenshotInboxService.shared.scanAndAutoImport()
                ScreenshotInboxService.shared.scheduleNextBackgroundScan()
                task.setTaskCompleted(success: true)
            }
            task.expirationHandler = { work.cancel() }
        }
    }

    /// Ask iOS to run the scan in the background at the next `scanHour`.
    /// Best-effort: the system picks the actual moment (usually within an
    /// hour or two for a daily-used app); the foreground catch-up covers
    /// the days it doesn't run.
    func scheduleNextBackgroundScan() {
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.bgTaskIdentifier)
        guard isEnabled else { return }

        let cal = Calendar.current
        let now = Date()
        var next = cal.date(bySettingHour: scanHour, minute: 0, second: 0, of: now) ?? now
        if next <= now {
            next = cal.date(byAdding: .day, value: 1, to: next) ?? next
        }

        let request = BGProcessingTaskRequest(identifier: Self.bgTaskIdentifier)
        request.earliestBeginDate = next
        request.requiresNetworkConnectivity = false
        request.requiresExternalPower = false
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            // Simulator / unavailable — foreground catch-up still works.
            AppLogger.app.error("BG scan schedule failed: \(error.localizedDescription)")
        }
    }

    /// Scan and record everything found, no confirmation step. Returns the
    /// number of transactions written; posts a summary notification so the
    /// user can review what was auto-logged.
    /// Pass `from`/`to` for a manual custom range; nil = 今日（自動排程用）.
    func scanAndAutoImport(from customStart: Date? = nil, to customEnd: Date? = nil) async -> Int {
        let candidates = await scanNewScreenshots(from: customStart, to: customEnd)
        guard !candidates.isEmpty else { return 0 }
        let imported = (try? await importCandidates(candidates)) ?? 0
        if imported > 0 {
            await notifyAutoImported(imported)
        }
        return imported
    }

    private func notifyAutoImported(_ count: Int) async {
        guard await ensureNotificationPermission() else { return }
        let content = UNMutableNotificationContent()
        content.title = "已自動記錄 \(count) 筆刷卡截圖"
        content.body = "來自刷卡通知截圖，點開 Ratiocinator 檢查金額與分類是否正確。"
        content.sound = .default
        content.threadIdentifier = "ratiocinator.screenshotScan"
        let request = UNNotificationRequest(
            identifier: "screenshot-imported-\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        try? await UNUserNotificationCenter.current().add(request)
    }

    private func ensureNotificationPermission() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: return true
        case .denied: return false
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        @unknown default: return false
        }
    }

    var isAuthorized: Bool {
        switch PHPhotoLibrary.authorizationStatus(for: .readWrite) {
        case .authorized, .limited: return true
        default: return false
        }
    }

    func requestAuthorization() async -> Bool {
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        return status == .authorized || status == .limited
    }

    /// Payment-looking screenshots in the given range, deduped against
    /// already-imported ones. Returns [] when disabled/unauthorized/re-entered.
    /// Range defaults to 今日（自動排程）；手動掃描可傳自訂起訖。
    func scanNewScreenshots(from customStart: Date? = nil, to customEnd: Date? = nil) async -> [ScreenshotCandidate] {
        guard isEnabled, isAuthorized, !isScanning else { return [] }
        isScanning = true
        defer { isScanning = false }
        try? DatabaseManager.shared.setup()

        // 預設限縮為當日；重複執行靠 contentHash（照片 ID）防重複記帳。
        let isCustomRange = customStart != nil || customEnd != nil
        let start = customStart ?? Calendar.current.startOfDay(for: Date())
        let end = customEnd ?? Date()
        let options = PHFetchOptions()
        options.predicate = NSPredicate(
            format: "(mediaSubtypes & %d) != 0 AND creationDate >= %@ AND creationDate <= %@",
            PHAssetMediaSubtype.photoScreenshot.rawValue, start as NSDate, end as NSDate
        )
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.fetchLimit = Self.scanLimit

        let fetch = PHAsset.fetchAssets(with: .image, options: options)
        guard fetch.count > 0 else {
            if !isCustomRange { markScanned() }
            return []
        }

        var assets: [PHAsset] = []
        fetch.enumerateObjects { asset, _, _ in assets.append(asset) }

        let repo = TransactionRepository()
        var candidates: [ScreenshotCandidate] = []
        for asset in assets {
            guard let data = await imageData(for: asset) else { continue }
            // 守門：要有金額 + 交易證據關鍵字才自動記錄，
            // 避免廣告/聊天截圖裡的「199元」被當成消費。
            guard let parse = try? await PaymentScreenshotParser.parse(imageData: data),
                  parse.amount != nil, parse.looksLikeTransaction else { continue }
            let candidate = ScreenshotCandidate(
                assetLocalIdentifier: asset.localIdentifier,
                parse: parse
            )
            // Skip anything imported in an earlier scan. (try? flattened:
            // a query error counts as "not imported" and shows the row again.)
            let existing: DBTransaction? = (try? await repo.findByContentHash(candidate.contentHash)) ?? nil
            if existing == nil {
                candidates.append(candidate)
            }
        }
        // 自訂範圍的手動掃描不算「今天掃過」— 不影響晚上的自動排程補掃。
        if !isCustomRange { markScanned() }
        return candidates
    }

    private func markScanned() {
        UserDefaults.standard.set(Date(), forKey: Self.lastScanDayKey)
    }

    /// Persist the selected candidates as confirmed expenses (管道: screenshot).
    func importCandidates(_ selected: [ScreenshotCandidate]) async throws -> Int {
        try DatabaseManager.shared.setup()
        let repo = TransactionRepository()
        var imported = 0
        for candidate in selected {
            let parse = candidate.parse
            guard let amount = parse.amount else { continue }
            let type: TransactionType = parse.isIncome ? .income : .expense
            let categoryId = ClassificationService.shared.classify(
                merchantName: parse.merchantName, type: type
            )
            let tx = DBTransaction(
                categoryId: categoryId,
                type: type,
                amount: amount,
                currency: "TWD",
                direction: parse.isIncome ? .credit : .debit,
                merchantName: parse.merchantName,
                transactionDate: parse.date ?? Date(),
                isConfirmed: true,
                confidenceScore: nil,
                parsingTier: .screenshot,
                contentHash: candidate.contentHash,
                cardLast4: parse.cardLast4
            )
            _ = try await repo.create(tx)
            imported += 1
        }
        return imported
    }

    // MARK: - PhotoKit

    private func imageData(for asset: PHAsset) async -> Data? {
        await withCheckedContinuation { continuation in
            let options = PHImageRequestOptions()
            options.isNetworkAccessAllowed = true
            options.deliveryMode = .highQualityFormat
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { data, _, _, _ in
                continuation.resume(returning: data)
            }
        }
    }
}
