<div align="center">

# 💰 Countin

**Let your money speak for itself**

A local-first iOS personal finance app — manual entry at the core, fast capture channels × cash-flow stress test × investment tracking

[中文](README.md) · **English**

![Platform](https://img.shields.io/badge/platform-iOS%2017%2B-blue)
![Swift](https://img.shields.io/badge/Swift-6.0-orange?logo=swift)
![UI](https://img.shields.io/badge/UI-SwiftUI-purple)
![Database](https://img.shields.io/badge/database-GRDB%20(local--first)-green)
![Tests](https://img.shields.io/badge/tests-89%20passing-brightgreen)
![License](https://img.shields.io/badge/license-MIT-yellow)

**[🌐 Website](https://mariiiiiio.github.io/countin-personal-assistant/en/)** · [Architecture](docs/ARCHITECTURE.en.md) · [Build it](#-getting-started)

<br>

<img src="docs/assets/screens/01-dashboard.jpg" width="19%" alt="Overview"> <img src="docs/assets/screens/03-add.jpg" width="19%" alt="Quick entry"> <img src="docs/assets/screens/04-stress.jpg" width="19%" alt="Stress test"> <img src="docs/assets/screens/05-analytics.jpg" width="19%" alt="Analytics"> <img src="docs/assets/screens/06-investments.jpg" width="19%" alt="Investments">

<sub>Overview · Quick entry · Stress test · Analytics · Investments (demo data on the simulator, UI in Traditional Chinese; English is also supported)</sub>

</div>

---

## ✨ Features

### 📒 Budgeting module

| | |
|---|---|
| ⚡️ **Quick entry** | Log in 3 seconds: calculator keypad, category chips, merchant suggestions, pinned templates, repeat-transaction hints, save-and-add-another |
| 📷 **Screenshot logging** | Scans today's card-payment screenshots in the background (Vision OCR), detects income vs. expense, never logs the same screenshot twice |
| 🧾 **E-invoice scanning** | Scan a Taiwan e-invoice QR code to fill in the amount |
| 💳 **Card-payment automation** | Apple Pay payments are logged through a Shortcuts "Transaction" automation (setup guide in the app) |
| 🔔 **Reply to log** | Reply to the daily reminder with "FamilyMart coffee 65" and it's logged without opening the app |
| 🗣 **Siri / Shortcuts** | App Intents for quick logging and spending queries |
| 📊 **Overview & analytics** | Balance and monthly net, category breakdown, spending trends, top merchants, privacy mask for amounts |
| 🎯 **Budgets** | Monthly budgets (custom reset day), spent / target / over display, overspend alerts |
| 🔁 **Subscriptions & fixed income** | Recurring charges and paydays post automatically, trial-ending reminders |
| 📅 **Monthly reports** | An income and spending report generated every month |
| 🤝 **Loans** | Separate ledgers for money lent and borrowed, so they never skew spending analysis |
| ⚖️ **Balance adjustment** | Match your book balance to your real balance in one tap |

### 🧯 Cash-flow stress test

> Turns your records into three actionable answers

- **How much can I spend right now?** — a 90-day cash-flow forecast (fixed income, subscriptions, loan due dates, and estimated day-to-day spending from history)
- **When could I run short?** — the first date your cash drops below your emergency fund
- **What should I do now?** — simulate a big purchase first: 🟢 safe / 🟡 be careful / 🔴 high risk
- Every new expense is checked automatically, with a **cash impact alert** when it matters

### 📈 Investing module

- Live quotes for Taiwan / US / Hong Kong / Japan stocks and crypto; ticker search fills in name and currency
- Position P&L with average cost (unrealised / realised), foreign holdings converted at live FX rates
- Trade journal: record entry reasons, stop-loss and targets, then review after closing
- Portfolio overview with market value and P&L on one page

### 🌐 Platform

- Traditional Chinese / English interface
- Switchable display currency (NT$ / $ / ¥ / € / HK$ / CN¥ / £ / ₩)
- Dark mode, Dynamic Type, first-launch onboarding, Firebase sign-in

---

## 📱 Requirements

| | Version |
|---|---|
| iOS | 17.0+ |
| Xcode | 16+ |
| Swift | 6.0 |

## 🚀 Getting started

```bash
git clone https://github.com/Mariiiiiio/countin-personal-assistant.git
cd countin-personal-assistant
brew install xcodegen   # the Xcode project is generated from project.yml
xcodegen generate
open Countin.xcodeproj
```

1. Create an iOS app in the [Firebase Console](https://console.firebase.google.com), download your own `GoogleService-Info.plist` and put it in `Countin/` (it is git-ignored)
2. Replace the `com.googleusercontent.apps.…` URL scheme in `project.yml` and `Countin/App/Info.plist` with the `REVERSED_CLIENT_ID` from your plist
3. Xcode → **Signing & Capabilities** → choose your team → **⌘R**

> Sideloading: build for a device (`Debug-iphoneos`), package it as a `Payload/*.app` `.ipa`, and import it with AltStore (free accounts need a refresh every 7 days).

## 🏗 Architecture

```mermaid
flowchart LR
    subgraph Entry
        UI[SwiftUI App]
        Intents[Siri / App Intents]
        Notif[Notification reply]
        BG[BGTask screenshot scan]
        Widget[WidgetKit]
    end
    subgraph Features[Feature slices]
        V[View] --> VM[@Observable ViewModel] --> S[Service]
    end
    subgraph Core
        Repo[Repositories<br/>CRUD · change events · sync queue]
        DB[(GRDB SQLite<br/>App Group)]
        Sync[CloudKit Sync<br/>not enabled yet]
    end
    UI --> V
    Intents & Notif & BG --> S
    S --> Repo --> DB
    Widget -->|read-only| DB
    Repo -.-> Sync
    S -->|ticker only| Yahoo[Yahoo Finance]
    S --> Vision[Vision OCR on-device]
    UI --> Firebase[Firebase Auth]
```

Full diagrams, layer responsibilities and data flow: **[docs/ARCHITECTURE.en.md](docs/ARCHITECTURE.en.md)**

```
Countin/
├── App/            # Entry point, AppState, AppDelegate
├── Core/
│   ├── Database/   # GRDB setup and migrations
│   ├── Models/     # Domain models (transactions, budgets, subscriptions, loans, holdings, trade journal…)
│   ├── Repositories/ # Data access (change events + sync hooks)
│   ├── Sync/       # CloudKit engine (wired, currently disabled)
│   └── Security/   # Keychain, AES-GCM helpers
├── Features/       # 16 vertical feature slices (View + ViewModel + Service)
├── UI/             # DesignTokens, shared components, dual-module theme
└── Shared/         # Extensions, constants, utilities
CountinWidget/      # Home-screen widget (reads the same App Group database)
docs/               # Architecture docs and the product website (GitHub Pages)
```

**Stack**: SwiftUI · `@Observable` MVVM · GRDB (local-first) · App Intents · BGTaskScheduler · Vision OCR · UserNotifications · Swift Charts

## 🧪 Tests

```bash
xcodebuild test -project Countin.xcodeproj -scheme Countin \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```

89 unit tests focused on money logic: cash-flow projection, stress grading, average-cost P&L, screenshot parsing, currency formatting, loans and balance adjustment.

## 🔒 Privacy

- **Local-first**: all records live in a GRDB database on the device and never pass through a third-party server
- Quote lookups send **only the ticker symbol**, never personal data
- Screenshot scanning runs entirely on-device with Vision; photos never leave the phone
- CloudKit sync (once enabled) writes to the user's **private database**, which the developer cannot read

## 🗺 Roadmap

- [ ] CloudKit private-database sync (engine ready, waiting on a paid developer account)
- [ ] More automatic capture channels
- [ ] Home-screen widget

## 📄 License

[MIT](LICENSE)
