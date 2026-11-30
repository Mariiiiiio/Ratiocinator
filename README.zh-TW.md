<div align="center">

<img src="docs/assets/icon.png" width="120" alt="Ratiocinator app icon">

<h1>Ratiocinator<br><sub>iPhone 個人記帳與現金流預測 App</sub></h1>

<sub>*ra·ti·o·ci·na·tor* — 拉丁文「記帳的人、計算者」</sub>

**讓你的資金自己說話**

iOS 個人理財 App — 手動記帳為核心，快速入帳管道 × 現金流壓力測試 × 投資追蹤


![Platform](https://img.shields.io/badge/platform-iOS%2017%2B-blue)
![Swift](https://img.shields.io/badge/Swift-6.0-orange?logo=swift)
![UI](https://img.shields.io/badge/UI-SwiftUI-purple)
![Database](https://img.shields.io/badge/database-GRDB%20(local--first)-green)
![License](https://img.shields.io/badge/license-MIT-yellow)

**[🌐 產品網站](https://mariiiiiio.github.io/Ratiocinator/)** · [系統架構](docs/ARCHITECTURE.md) · [安裝到 iPhone](#-安裝到-iphone) · [English](README.md) · **中文**


<br>

<img src="docs/assets/screens/01-dashboard.jpg" width="19%" alt="總覽"> <img src="docs/assets/screens/03-add.jpg" width="19%" alt="記一筆"> <img src="docs/assets/screens/04-stress.jpg" width="19%" alt="壓力測試"> <img src="docs/assets/screens/05-analytics.jpg" width="19%" alt="分析"> <img src="docs/assets/screens/06-investments.jpg" width="19%" alt="投資">

<sub>總覽 · 記一筆 · 壓力測試 · 分析 · 投資（模擬器示範資料）</sub>

</div>

<h2> ✨ 功能特色</h2>

### 📒 記帳模組

| 特色 | 說明 |
|---|---|
| ⚡️ **記一筆** | 3 秒完成記帳：計算機鍵盤、分類快選、商家自動建議、釘選範本、重複交易提醒、儲存並再記 |
| 📷 **截圖自動記帳** | 背景掃描當日刷卡通知截圖（Vision OCR），自動判別收入/支出，同截圖不重複入帳 |
| 🧾 **電子發票掃描** | QR 掃描自動帶入金額 |
| 💳 **刷卡自動化** | Apple Pay 消費透過捷徑「交易」自動化直接入帳（內建設定教學） |
| 🔔 **通知回覆記帳** | 每日提醒通知直接回覆「全家 咖啡 65」，不開 App 即入帳 |
| 🗣 **Siri / 捷徑** | App Intents 快速記帳與查詢 |
| 📊 **總覽與分析** | 餘額/本月結餘、分類佔比、支出趨勢、熱門商家、金額隱私遮罩 |
| 🎯 **預算** | 每月預算（自訂重置日）、花費/目標/超出顯示、超支通知 |
| 🔁 **訂閱與固定收入** | 週期扣款與發薪自動入帳、試用到期提醒 |
| 📅 **月報** | 每月自動產生收支報告與數據化分析 |
| 🤝 **借還款** | 借出/借入獨立帳本，不污染收支分析 |
| ⚖️ **帳務校正** | 一鍵把帳面餘額校正為實際餘額 |

### 🧯 財務壓力測試

> 把記帳資料變成三個可執行的答案

- **現在可以花多少** — 90 天現金流預測（固定收入、訂閱、借還款到期、歷史日常消費估算）
- **何時可能缺錢** — 現金首次跌破緊急預備金的日期
- **現在該做什麼** — 大額消費前模擬：🟢 安全 / 🟡 需要注意 / 🔴 高風險
- 存支出時自動評估，有影響即時跳出**資金影響提醒**

### 📈 理財模組

- 台股 / 美股 / 港股 / 日股 / 加密貨幣即時報價，代號搜尋自動帶入名稱與幣別
- 平均成本法持倉損益（未實現 / 已實現），外幣以即時匯率換算彙總
- 交易日誌：記錄進場理由、停損與目標價，平倉後回頭檢討
- 資產總覽一頁看清市值與損益

### 🌐 平台

- 繁體中文 / English 雙語介面
- 顯示幣別可切換（NT$ / $ / ¥ / € / HK$ / CN¥ / £ / ₩）
- 深色模式、Dynamic Type、首次啟動導覽、Firebase 登入

## 📲 安裝到 iPhone

Ratiocinator 目前沒有上架 App Store，用你自己的 Mac 和免費 Apple ID 就能裝到 iPhone 上。

**你需要**：一台裝有 Xcode 16 以上的 Mac、iOS 17 以上的 iPhone、一個 Apple ID（免費即可）

1. 下載原始碼：點右上角 **Code → Download ZIP** 並解壓縮，或使用 `git clone`
2. 安裝 [XcodeGen](https://github.com/yonaskolb/XcodeGen) 並產生專案檔：
   ```bash
   brew install xcodegen
   cd Ratiocinator
   xcodegen generate
   open Ratiocinator.xcodeproj
   ```
3. 到 [Firebase Console](https://console.firebase.google.com) 建立 iOS App（Bundle ID 填 `com.ratiocinator.app`），下載 `GoogleService-Info.plist` 放到 `Ratiocinator/` 資料夾；再把 `project.yml` 與 `Ratiocinator/App/Info.plist` 裡的 `com.googleusercontent.apps.…` 換成 plist 中的 `REVERSED_CLIENT_ID`
4. 用傳輸線接上 iPhone，在 Xcode 上方選擇你的 iPhone（第一次需在 iPhone 的 **設定 → 隱私權與安全性 → 開發者模式** 開啟）
5. **Signing & Capabilities** → Team 選你的 Apple ID → 按 **⌘R** 安裝
6. 第一次開啟時，到 iPhone 的 **設定 → 一般 → VPN 與裝置管理** 信任你的開發者帳號

> 免費 Apple ID 安裝的 App 每 7 天需要重新安裝一次。想要自動續簽，可以改用 [AltStore](https://altstore.io) 或 [SideStore](https://sidestore.io)。

## 🏗 架構

```mermaid
flowchart LR
    subgraph Entry[入口]
        UI[SwiftUI App]
        Intents[Siri / App Intents]
        Notif[通知回覆]
        BG[BGTask 截圖掃描]
        Widget[WidgetKit]
    end
    subgraph Features[Features 垂直切片]
        V[View] --> VM[@Observable ViewModel] --> S[Service]
    end
    subgraph Core
        Repo[Repositories<br/>CRUD · 變更通知 · 同步佇列]
        DB[(GRDB SQLite<br/>App Group)]
        Sync[CloudKit Sync<br/>尚未啟用]
    end
    UI --> V
    Intents & Notif & BG --> S
    S --> Repo --> DB
    Widget -->|唯讀| DB
    Repo -.-> Sync
    S -->|代號| Yahoo[Yahoo Finance]
    S --> Vision[Vision OCR 裝置端]
    UI --> Firebase[Firebase Auth]
```

完整架構圖、分層職責與資料流：**[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)**

```
Ratiocinator/
├── App/            # 進入點、AppState、AppDelegate
├── Core/
│   ├── Database/   # GRDB 設定與版本遷移
│   ├── Models/     # 領域模型（交易/預算/訂閱/借還款/持倉/交易日誌…）
│   ├── Repositories/ # 資料存取層（變更通知 + 同步鉤子）
│   ├── Sync/       # CloudKit 引擎（已接線，暫時停用）
│   └── Security/   # Keychain、AES-GCM 工具
├── Features/       # 16 個垂直功能切片（View + ViewModel + Service）
├── UI/             # DesignTokens、共用元件、雙模組主題
└── Shared/         # 擴充、常數、工具
RatiocinatorWidget/      # 桌面小工具（讀取同一個 App Group 資料庫）
docs/               # 架構文件與產品網站（GitHub Pages）
```

**技術棧**：SwiftUI · `@Observable` MVVM · GRDB（本地優先）· App Intents · BGTaskScheduler · Vision OCR · UserNotifications · Swift Charts

## 🔒 隱私

- **本地優先**:所有記帳資料存於裝置上的 GRDB 資料庫,不經任何第三方伺服器
- 投資報價查詢只送出**股票代號**,不含任何個人資料
- 截圖掃描完全在裝置上以 Vision 進行,照片不離開手機
- CloudKit 同步(未來啟用時)寫入使用者**私人資料庫**,開發者無法讀取

## 🗺 Roadmap

- [ ] CloudKit 私人資料庫同步(引擎已就緒，待功能開發)
- [ ] 更多入帳自動化管道
- [ ] Widget 桌面小工具

## 📄 License

[MIT](LICENSE)
