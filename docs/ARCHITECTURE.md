# Ratiocinator 架構

**中文** · [English](ARCHITECTURE.en.md)

## 整體架構圖

```mermaid
flowchart TB
    subgraph Entry["入口"]
        UI["SwiftUI App<br/>RatiocinatorApp · AppLockGate"]
        Intents["Siri / 捷徑<br/>App Intents"]
        Notif["通知回覆記帳<br/>UNNotification"]
        BG["背景截圖掃描<br/>BGTaskScheduler"]
        URL["URL Scheme<br/>ratiocinator://add"]
        Widget["RatiocinatorWidget<br/>WidgetKit"]
    end

    subgraph Auth["登入"]
        AuthC["AuthCoordinator"] --> FAS["FirebaseAuthService<br/>Google Sign-In"]
    end

    subgraph App["主畫面 MainTabView（雙模組）"]
        direction LR
        subgraph Ledger["📒 記帳模組"]
            Dash["Dashboard"]
            Tx["Transactions<br/>記一筆 · 截圖 · 發票"]
            Budget["Budgets"]
            Sub["Subscriptions"]
            FI["FixedIncomes"]
            Loan["Loans 借還款"]
            Rep["Reports 月報"]
            Ana["Analytics"]
            Stress["StressTest<br/>90 天現金流"]
            Adj["Adjustment 帳務校正"]
        end
        subgraph Wealth["📈 理財模組"]
            Inv["Investments / Holdings"]
            Journal["Trade Journal"]
            NW["Net Worth Snapshot"]
        end
        Settings["Settings<br/>CSV · 備份 · App Lock"]
    end

    subgraph Pattern["每個 Feature 切片"]
        direction LR
        V["View"] --> VM["@Observable ViewModel"] --> S["Service<br/>業務邏輯 · 通知排程"]
    end

    subgraph Core["Core"]
        Repo["Repositories<br/>CRUD + 變更通知 + 同步鉤子"]
        Models["Models<br/>GRDB Record"]
        DB["DatabaseManager<br/>GRDB DatabasePool + Migrations"]
        Sync["CloudKitSyncEngine<br/>SyncQueue（目前停用）"]
        Sec["Security<br/>Keychain · AES-GCM"]
        Backup["BackupService"]
    end

    subgraph Storage["裝置儲存"]
        SQLite[("SQLite<br/>App Group: group.com.ratiocinator.app")]
        KC[("Keychain")]
    end

    subgraph External["外部服務"]
        Firebase["Firebase Auth"]
        Yahoo["Yahoo Finance<br/>報價 / 代號搜尋"]
        Vision["Vision OCR<br/>（裝置端）"]
        Photos["照片圖庫"]
        CK["iCloud CloudKit<br/>私人資料庫"]
    end

    UI --> AuthC
    AuthC -->|signedIn| App
    URL --> Tx
    Intents --> S
    Notif --> S
    BG --> S

    App -.-> Pattern
    S --> Repo
    Repo --> Models
    Repo --> DB
    Repo -.->|enqueue| Sync
    DB --> SQLite
    Widget -->|唯讀| SQLite
    Sec --> KC
    Backup --> DB

    FAS --> Firebase
    S -->|QuoteService| Yahoo
    S -->|PaymentScreenshotParser| Vision
    S -->|ScreenshotInboxService| Photos
    Sync -.-> CK
```

## 分層說明

| 層 | 位置 | 職責 |
|---|---|---|
| 入口 | `Ratiocinator/App/`、`Features/AppIntents/`、`RatiocinatorWidget/` | App 啟動、Firebase 設定、通知與背景任務註冊、Siri/捷徑、Widget |
| Feature | `Ratiocinator/Features/<Name>/` | 垂直切片：`Views/` + `@Observable` ViewModel + Service |
| Repository | `Ratiocinator/Core/Repositories/` | 唯一碰資料庫的地方；寫入後發 `NotificationCenter` 事件並排入 CloudKit 佇列 |
| 資料庫 | `Ratiocinator/Core/Database/` | GRDB `DatabasePool`，檔案放 App Group 讓 Widget 共用；`DatabaseMigrations` 管版本 |
| 同步 | `Ratiocinator/Core/Sync/` | CloudKit 引擎已接線，`isCloudKitAvailable = false` 暫時停用 |
| UI | `Ratiocinator/UI/` | DesignTokens、共用元件、雙模組主題 |

## 資料流範例：截圖自動記帳

```mermaid
sequenceDiagram
    participant BG as BGTaskScheduler
    participant Inbox as ScreenshotInboxService
    participant Photos as 照片圖庫
    participant OCR as PaymentScreenshotParser (Vision)
    participant Repo as TransactionRepository
    participant DB as SQLite

    BG->>Inbox: 觸發 screenshotScan
    Inbox->>Photos: 讀取當日截圖
    Inbox->>OCR: 辨識文字
    OCR-->>Inbox: 金額 / 商家 / 收入或支出
    Inbox->>Repo: create(DBTransaction)（同截圖去重）
    Repo->>DB: write
    Repo-->>Inbox: ratiocinatorTransactionsChanged
```
