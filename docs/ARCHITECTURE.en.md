# Ratiocinator Architecture

[中文](ARCHITECTURE.md) · **English**

## System overview

```mermaid
flowchart TB
    subgraph Entry["Entry points"]
        UI["SwiftUI App<br/>RatiocinatorApp · AppLockGate"]
        Intents["Siri / Shortcuts<br/>App Intents"]
        Notif["Notification reply<br/>UNNotification"]
        BG["Background screenshot scan<br/>BGTaskScheduler"]
        URL["URL Scheme<br/>ratiocinator://add"]
        Widget["RatiocinatorWidget<br/>WidgetKit"]
    end

    subgraph Auth["Sign-in"]
        AuthC["AuthCoordinator"] --> FAS["FirebaseAuthService<br/>Google Sign-In"]
    end

    subgraph App["MainTabView (two modules)"]
        direction LR
        subgraph Ledger["📒 Budgeting"]
            Dash["Dashboard"]
            Tx["Transactions<br/>quick entry · screenshots · e-invoices"]
            Budget["Budgets"]
            Sub["Subscriptions"]
            FI["FixedIncomes"]
            Loan["Loans"]
            Rep["Monthly Reports"]
            Ana["Analytics"]
            Stress["StressTest<br/>90-day cash flow"]
            Adj["Balance Adjustment"]
        end
        subgraph Wealth["📈 Investing"]
            Inv["Investments / Holdings"]
            Journal["Trade Journal"]
            NW["Net Worth Snapshot"]
        end
        Settings["Settings<br/>CSV · backup · App Lock"]
    end

    subgraph Pattern["Every feature slice"]
        direction LR
        V["View"] --> VM["@Observable ViewModel"] --> S["Service<br/>business logic · notification scheduling"]
    end

    subgraph Core["Core"]
        Repo["Repositories<br/>CRUD + change events + sync hooks"]
        Models["Models<br/>GRDB Record"]
        DB["DatabaseManager<br/>GRDB DatabasePool + Migrations"]
        Sync["CloudKitSyncEngine<br/>SyncQueue (currently disabled)"]
        Sec["Security<br/>Keychain · AES-GCM"]
        Backup["BackupService"]
    end

    subgraph Storage["On-device storage"]
        SQLite[("SQLite<br/>App Group: group.com.ratiocinator.app")]
        KC[("Keychain")]
    end

    subgraph External["External services"]
        Firebase["Firebase Auth"]
        Yahoo["Yahoo Finance<br/>quotes / ticker search"]
        Vision["Vision OCR<br/>(on-device)"]
        Photos["Photo library"]
        CK["iCloud CloudKit<br/>private database"]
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
    Widget -->|read-only| SQLite
    Sec --> KC
    Backup --> DB

    FAS --> Firebase
    S -->|QuoteService| Yahoo
    S -->|PaymentScreenshotParser| Vision
    S -->|ScreenshotInboxService| Photos
    Sync -.-> CK
```

## Layers

| Layer | Location | Responsibility |
|---|---|---|
| Entry | `Ratiocinator/App/`, `Features/AppIntents/`, `RatiocinatorWidget/` | App launch, Firebase setup, notification and background-task registration, Siri/Shortcuts, widget |
| Feature | `Ratiocinator/Features/<Name>/` | Vertical slice: `Views/` + `@Observable` ViewModel + Service |
| Repository | `Ratiocinator/Core/Repositories/` | The only layer that touches the database; posts `NotificationCenter` events after writes and enqueues CloudKit pushes |
| Database | `Ratiocinator/Core/Database/` | GRDB `DatabasePool`; the file lives in the App Group so the widget can share it; `DatabaseMigrations` handles schema versions |
| Sync | `Ratiocinator/Core/Sync/` | CloudKit engine is wired up but disabled via `isCloudKitAvailable = false` |
| UI | `Ratiocinator/UI/` | DesignTokens, shared components, dual-module theme |

## Data flow example: screenshot logging

```mermaid
sequenceDiagram
    participant BG as BGTaskScheduler
    participant Inbox as ScreenshotInboxService
    participant Photos as Photo library
    participant OCR as PaymentScreenshotParser (Vision)
    participant Repo as TransactionRepository
    participant DB as SQLite

    BG->>Inbox: fire screenshotScan
    Inbox->>Photos: read today's screenshots
    Inbox->>OCR: recognise text
    OCR-->>Inbox: amount / merchant / income or expense
    Inbox->>Repo: create(DBTransaction) (deduped per screenshot)
    Repo->>DB: write
    Repo-->>Inbox: ratiocinatorTransactionsChanged
```
