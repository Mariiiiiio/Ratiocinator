<div align="center">

<img src="docs/assets/icon.png" width="120" alt="Ratiocinator app icon">

<h1>Ratiocinator<br><sub>Personal budgeting &amp; cash-flow forecasting for iPhone</sub></h1>

<sub>*ra·ti·o·ci·na·tor* — Latin for "one who keeps the accounts"</sub>

**Let your money speak for itself**

A local-first iOS personal finance app — manual entry at the core, fast capture channels × cash-flow stress test × investment tracking



![Platform](https://img.shields.io/badge/platform-iOS%2017%2B-blue)
![Swift](https://img.shields.io/badge/Swift-6.0-orange?logo=swift)
![UI](https://img.shields.io/badge/UI-SwiftUI-purple)
![Database](https://img.shields.io/badge/database-GRDB%20(local--first)-green)
![License](https://img.shields.io/badge/license-MIT-yellow)

**[🌐 Website](https://mariiiiiio.github.io/Ratiocinator/en/)** · [Architecture](docs/ARCHITECTURE.en.md) · [Install](#-install-on-your-iphone) · **English** · [中文](README.zh-TW.md)


<br>

<img src="docs/assets/screens/en/01-dashboard.jpg" width="19%" alt="Overview"> <img src="docs/assets/screens/en/03-add.jpg" width="19%" alt="Quick entry"> <img src="docs/assets/screens/en/04-stress.jpg" width="19%" alt="Stress test"> <img src="docs/assets/screens/en/05-analytics.jpg" width="19%" alt="Analytics"> <img src="docs/assets/screens/en/06-investments.jpg" width="19%" alt="Investments">

<sub>Overview · Quick entry · Stress test · Analytics · Investments (demo data on the simulator)</sub>

</div>

## ✨ Features
### 📒 Budgeting module

| Features | Description | 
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

## 📲 Install on your iPhone
Ratiocinator isn't on the App Store yet. You can install it on your iPhone with your own Mac and a free Apple ID.

**You need**: a Mac with Xcode 16 or later, an iPhone on iOS 17 or later, and an Apple ID (a free one works)

1. Get the source: click **Code → Download ZIP** at the top right and unzip it, or use `git clone`
2. Install [XcodeGen](https://github.com/yonaskolb/XcodeGen) and generate the project:
   ```bash
   brew install xcodegen
   cd Ratiocinator
   xcodegen generate
   open Ratiocinator.xcodeproj
   ```
3. Create an iOS app in the [Firebase Console](https://console.firebase.google.com) with bundle ID `com.ratiocinator.app`, download its `GoogleService-Info.plist` into the `Ratiocinator/` folder, then replace `com.googleusercontent.apps.…` in `project.yml` and `Ratiocinator/App/Info.plist` with the `REVERSED_CLIENT_ID` from that plist
4. Connect your iPhone with a cable and select it at the top of Xcode (the first time, turn on **Settings → Privacy & Security → Developer Mode** on the iPhone)
5. **Signing & Capabilities** → set Team to your Apple ID → press **⌘R** to install
6. On first launch, go to **Settings → General → VPN & Device Management** on the iPhone and trust your developer account

> Apps installed with a free Apple ID need reinstalling every 7 days. For automatic refreshes, use [AltStore](https://altstore.io) or [SideStore](https://sidestore.io).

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
Ratiocinator/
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
RatiocinatorWidget/      # Home-screen widget (reads the same App Group database)
docs/               # Architecture docs and the product website (GitHub Pages)
```

**Stack**: SwiftUI · `@Observable` MVVM · GRDB (local-first) · App Intents · BGTaskScheduler · Vision OCR · UserNotifications · Swift Charts

## 🔒 Privacy

- **Local-first**: all records live in a GRDB database on the device and never pass through a third-party server
- Quote lookups send **only the ticker symbol**, never personal data
- Screenshot scanning runs entirely on-device with Vision; photos never leave the phone
- CloudKit sync (once enabled) writes to the user's **private database**, which the developer cannot read

## 🗺 Roadmap

- [ ] CloudKit private-database sync (engine ready)
- [ ] More automatic capture channels
- [ ] Home-screen widget

## 📄 License

[MIT](LICENSE)
