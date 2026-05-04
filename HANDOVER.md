# Countin — 跨裝置交接文件

> **最後更新**：2026-05-04
> **目的**：在另一台裝置接續開發時，這份文件包含**完整現況、決策脈絡、待辦事項、所有已知陷阱**。
> **入口檔案**：`project.yml`（XcodeGen）、`Countin/App/CountinApp.swift`、本檔案

---

## 1. 專案速覽

| 項目 | 值 |
|---|---|
| **App 名稱** | Countin（個人記帳助理） |
| **Bundle ID** | `com.countin.app` |
| **平台** | iOS 17+ |
| **語言** | Swift 6.0（嚴格並行檢查 strict concurrency） |
| **UI** | SwiftUI + `@Observable` |
| **DB** | GRDB 6.29.3（SQLite）+ AES-256-GCM 加密 |
| **建置工具** | XcodeGen 2.45.3（從 `project.yml` 產生 `.xcodeproj`） |
| **目標市場** | 台灣（玉山、台新、CTBC、富邦、國泰世華等銀行） |

---

## 2. 已完成功能總覽

### 2.1 Auth（Google OAuth）
- `GoogleSignIn` 7.1.0 + 自訂 `ASWebAuthenticationSession` 雙路徑
- 真實 Client ID 已填入（`931488794562-61c71gc5sebn1n9da93j4rhbmnu2h2jl`）
- URL Scheme 已配置於 `Info.plist`、`project.yml`、`AuthService.swift`
- Login UI：`LoginView.swift`（漸層背景、隱私說明、權限述敘）

### 2.2 Database（GRDB）
- `DatabaseManager`：`pool: (any DatabaseWriter)!`，支援 `DatabasePool`（生產）+ `DatabaseQueue`（測試）
- `DatabaseMigrations.migrate(_ writer: any DatabaseWriter)`：v1 schema + 預設分類種子
- 11 張表：`users`, `accounts`, `cards`, `categories`, `parserTemplates`, `transactionEvents`, `transactions`, `reviewQueue`, `syncJobs`, `syncLogs`, `dailySnapshots`

### 2.3 三層解析引擎（ParsingEngine）
- **Tier 1**：`TemplateParser` — 銀行寄件者 + body regex 範本
- **Tier 2**：`RuleEngineParser` — 通用規則
- **Tier 3**：`KeywordParser` — fallback 關鍵字擷取
- 每筆解析結果回傳 `ParserResult`（amount, merchantName, transactionType, confidenceScore, contentHash...）

### 2.4 Sync 管線
- `SyncCoordinator.performFullSync(triggeredBy:)`：fetch → parse → classify → dedup → save → review queue
- `BackgroundSyncManager`：BGTaskScheduler 註冊 + `@MainActor` handlers，`MainActor.assumeIsolated` 包裝
- 兩個 BGTask：
  - `com.countin.sync.refresh`（BGAppRefreshTask，~30 秒，僅 metadata fetch）
  - `com.countin.sync.process`（BGProcessingTask，要充電，完整下載+解析）

### 2.5 AppIntents（最新加入）
- `AddTransactionIntent`：四參數 Intent（amount、kind、merchantName、note）
- `SiriTransactionType`：AppEnum 三種類型（消費/收入/刷卡）
- `CountinShortcuts`：AppShortcutsProvider，預設 5 組 Siri 片語
- 寫入時自動走 `ClassificationService.classify(merchantName:type:)`、`TransactionRepository.create()`
- **能力**：Siri 語音、Spotlight 搜尋、Shortcuts 自動化（含 Wallet-opens 觸發器）

### 2.6 UI 主畫面
- `MainTabView`：Tab 容器（Dashboard / Transactions / Review / Settings）
- `DashboardView`：當月支出、近期交易
- `TransactionListView` + `TransactionDetailView`：列表與細節
- `ReviewQueueView` + `ReviewItemDetailView`：低信心交易人工審核

---

## 3. 架構關鍵決策（重要！）

### 3.1 為什麼放棄「Gmail 為主」改走「電子發票載具 API」
**討論結論於 2026-05-04 session：**
- 台灣多數銀行**消費通知用 push notification 不寄 email**
- iOS 沙盒**禁止第三方 App 讀取其他 App 的通知**（這是硬限制，無解）
- 評估過 Apple Wallet、Wallet Orders、App Store Server API、Siri 讀通知功能 → **全部沒有公開 API 能讀使用者跨商家的金融資料**
- **唯一合法且高覆蓋率的被動資料源**：**財政部電子發票載具 API**
- 詳細決策過程見 git log + 對話紀錄

### 3.2 多通道輸入架構（最終定案）

```
┌────────────────────────────────────────────────────────────────┐
│  目標：90%+ 消費自動或半自動記錄                                  │
└────────────────────────────────────────────────────────────────┘
         │
         ├─ 被動（背景、零動作）
         │   │
         │   ├─ 電子發票載具 API           ← 主力，~60%（待做 P1）
         │   └─ Gmail 月對帳單 PDF         ← ~20%（已做 Gmail 同步，PDF 解析待做）
         │
         ├─ 半主動（系統提示、補資訊）
         │   │
         │   ├─ Wallet-opens + AppIntent   ← ~10%（AppIntent 已完成，使用者自配 Shortcut）
         │   ├─ Share Extension + OCR     ← ~5%（待做 P3）
         │   └─ Siri 語音輸入              ← ~3%（已完成）
         │
         └─ 主動（手動）
             └─ 手動輸入                    ← ~2%（UI 待補）
```

### 3.3 Swift 6 嚴格並行檢查的常見修法
- GRDB 模型：`@preconcurrency import GRDB` 解 BelongsTo/HasMany 警告
- `@MainActor` 隔離預設值：移除 stored property，改 inline `SyncStatusPublisher.shared`
- AppIntent `static var` → 改 `static let`（協定要求 `var` 但 Swift 6 強制 immutable）
- BGTask handlers：`@MainActor` 標註 + `MainActor.assumeIsolated` 在 register closure 內

---

## 4. 重要檔案地圖

```
project.yml                              ← XcodeGen 配置入口
Countin/
├── App/
│   ├── CountinApp.swift                 ← @main entry
│   ├── AppDelegate.swift                ← BGTaskScheduler 註冊
│   ├── Info.plist                       ← URL schemes、BG modes、GIDClientID
│   └── Countin.entitlements             ← keychain access groups
├── Core/
│   ├── Database/
│   │   ├── DatabaseManager.swift        ← (any DatabaseWriter)! pool
│   │   └── DatabaseMigrations.swift     ← v1 schema + seeds
│   ├── Models/                          ← @preconcurrency GRDB
│   │   ├── DBTransaction.swift
│   │   ├── TransactionEvent.swift
│   │   ├── Account.swift, Card.swift, Category.swift
│   ├── Repositories/                    ← Repository protocol + 7 個實作
│   └── Security/EncryptionService.swift ← AES-256-GCM
├── Features/
│   ├── AppIntents/                      ← 🆕 最新功能
│   │   ├── AddTransactionIntent.swift
│   │   └── CountinShortcuts.swift
│   ├── Auth/                            ← Google OAuth
│   ├── Sync/
│   │   ├── SyncCoordinator.swift
│   │   ├── BackgroundSyncManager.swift  ← @MainActor handlers
│   │   ├── GmailAPIClient.swift
│   │   └── SyncStatusPublisher.swift    ← @Observable @MainActor
│   ├── Parser/
│   │   ├── ParsingEngine.swift          ← 三層 orchestrator
│   │   ├── TemplateParser.swift
│   │   ├── RuleEngineParser.swift
│   │   ├── KeywordParser.swift
│   │   ├── ClassificationService.swift  ← 🆕 加了 classify(merchantName:type:)
│   │   └── DeduplicationService.swift
│   ├── Dashboard/, Transactions/, ReviewQueue/
└── Shared/
    └── Constants/BankConstants.swift    ← 銀行 sender 規則
```

---

## 5. 在新裝置上接手的步驟

### 5.1 Clone & 環境準備

```bash
git clone <你的 GitHub repo URL>
cd "Countin Personal Assistant"

# 安裝 XcodeGen（用 brew）
brew install xcodegen

# 重新產生 Xcode 專案（每次拉新 commit 都做一次比較保險）
xcodegen generate

# 用 Xcode 開啟
open Countin.xcodeproj
```

### 5.2 Xcode 內第一次設定

1. **Signing & Capabilities** → 選擇你的 Apple Developer Team
2. SPM 會自動下載 GRDB + GoogleSignIn（首次約 1~2 分鐘）
3. 按 ⌘B 建置 → 應該 0 errors（如有 build error 通常是 Swift 6 並行檢查，參考 §3.3）
4. ⌘R 跑模擬器或實機

### 5.3 測試 AppIntents 的順序

1. 先 ⌘R 跑一次 App（哪怕只開首頁立刻關掉，iOS 才會索引 AppShortcuts）
2. 等 10~30 秒
3. 開「捷徑」App → 「App」分頁找 Countin → 應該看到「記一筆消費」
4. Spotlight 下拉打「記一筆」→ 看到 Countin 建議
5. Siri 對手機說「在 Countin 記一筆」（**真機才穩，模擬器不可靠**）

---

## 6. 待辦事項（按優先級）

### 🔴 P0 — 解封建置阻塞
- [ ] **設定 Apple Developer Team**（在新裝置上必做，每台裝置都要）
- [ ] **驗證 App 可在實機 ⌘R 跑起來**（簽章 + Provisioning Profile）

### 🟠 P1 — 電子發票載具 API（最大價值）
- [ ] 申請財政部電子發票 AppID / AppKey（[https://www.einvoice.nat.gov.tw](https://www.einvoice.nat.gov.tw)）
- [ ] 寫個最小可行測試腳本驗證手機條碼能拉到資料
- [ ] 設計 `EInvoiceClient.swift` + `EInvoiceRepository`
- [ ] 在 DB 加 v2 migration：新增 `eInvoices` 表 + 設定使用者載具 ID 的欄位
- [ ] 餵發票 JSON 給 `ParsingEngine` 當 Tier 0（結構化資料、跳過正則）

### 🟡 P2 — Gmail PDF 對帳單解析
- [ ] `PDFKit` 解析月結信用卡 PDF
- [ ] 銀行 PDF 範本（玉山、台新、中信至少各一）
- [ ] 整合進現有 `SyncCoordinator`

### 🟡 P3 — Share Extension + OCR
- [ ] 重構共用程式碼到 `CountinKit` framework target
- [ ] 設定 App Group `group.com.countin.app`
- [ ] DB 路徑遷移到 App Group container（含一次性遷移舊資料）
- [ ] 新增 `CountinShareExtension` target
- [ ] Vision OCR 處理截圖 → ParsingEngine

### 🟢 P4 — 增強 AppIntents
- [ ] `TransactionCategoryEntity: AppEntity`，讓 Siri 可以選分類（不只三大類）
- [ ] `QueryTransactionsIntent`：「Siri，這個月花了多少？」
- [ ] 中文數字辨識（「三百五」→ 350）

---

## 7. 已知陷阱 / 雷區

| 陷阱 | 說明 | 解法 |
|---|---|---|
| 加新 Swift 檔案後 Xcode 沒看到 | XcodeGen 沒重新產生 | `xcodegen generate` |
| Swift 6 `static var` 報並行警告 | strict concurrency | 改 `static let` |
| GRDB Sendable 警告 | 關聯型別非 Sendable | `@preconcurrency import GRDB` |
| BGTask handler 並行警告 | `task` 跨 actor 邊界 | `@MainActor` + `MainActor.assumeIsolated` |
| AppIntent 在 Siri 找不到 | App 沒被執行過 | ⌘R 跑一次再等 30 秒 |
| 模擬器啟動失敗 | Xcode simulator daemon 偶發 | 重啟模擬器 / Erase All / 改用實機 |
| 簡化 GoogleSignIn 而誤刪 | Auth flow 兩條路徑共用 | 不要動 `AuthService.swift` 的 `callbackURLScheme` |

---

## 8. 對話脈絡關鍵節點

依時間排序，方便回顧為什麼做了某些決定：

1. **設定 OAuth Client ID** → 取得真實 ID 替換 PLACEHOLDER
2. **Swift 6 並行錯誤逐一修復**（Card, Account, DBTransaction, TransactionEvent 都加 `@preconcurrency`）
3. **EncryptionService unused gcmNonce 警告** → 改 `_ = try AES.GCM.Nonce(data: nonce)`
4. **SyncCoordinator MainActor 預設值錯誤** → 移除 stored property
5. **PrivacySection body 重宣告** → 改名 `text`
6. **DatabaseManager / Migrations GRDB 簽章** → migrate 改 `any DatabaseWriter`，in-memory 改用 `DatabaseQueue`
7. **BackgroundSyncManager Sendable 警告** → `@MainActor` + `assumeIsolated`
8. **Build 成功** → 進入功能討論
9. **發現銀行用 push 不寄 email** → 探索 Notification 讀取（iOS 不允許）
10. **逐一排除**：Wallet API、Wallet Orders、App Store Server API、Siri 讀通知、Reddit 上的 Apple Pay 自動化教學
11. **結論**：iOS 上「真正自動」只能靠**電子發票載具 API**
12. **加 AppIntent 解 Siri 語音 + Shortcuts 自動化通道**
13. **Swift 6 `static var` 警告 → 改 `static let`**

---

## 9. 立即可繼續的下一步

> 如果你在新裝置開機後不知從哪開始，**直接從這裡開始**：

```bash
# 1. 確認可建置
cd "Countin Personal Assistant"
xcodegen generate
open Countin.xcodeproj
# 在 Xcode 設 Team，⌘B 確認 0 error

# 2. 跑起來測 AppIntent
# ⌘R 跑模擬器 / 實機，開「捷徑」App 找 Countin

# 3. 開 P1 — 電子發票載具
# 註冊 https://www.einvoice.nat.gov.tw 拿 AppID
# 開新檔案 Countin/Features/EInvoice/EInvoiceClient.swift
```

---

## 10. 環境 / 工具版本

| 工具 | 版本 |
|---|---|
| Xcode | 16+ |
| Swift | 6.0 |
| iOS Deployment Target | 17.0 |
| XcodeGen | 2.45.3 |
| GRDB | 6.29.3 |
| GoogleSignIn | 7.1.0 |
| macOS | （依本機） |

---

**有問題請翻 git log 或 §8 對話脈絡。**
