<div align="center">

# 💰 Countin

**讓你的資金自己說話**

iOS 個人理財 App — 手動記帳為核心，快速入帳管道 × 現金流壓力測試 × 投資追蹤

![Platform](https://img.shields.io/badge/platform-iOS%2017%2B-blue)
![Swift](https://img.shields.io/badge/Swift-6.0-orange?logo=swift)
![UI](https://img.shields.io/badge/UI-SwiftUI-purple)
![Database](https://img.shields.io/badge/database-GRDB%20(local--first)-green)
![Tests](https://img.shields.io/badge/tests-89%20passing-brightgreen)
![License](https://img.shields.io/badge/license-MIT-yellow)

</div>

---

## ✨ 功能特色

### 📒 記帳模組

| | |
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
- 資產總覽一頁看清市值與損益

### 🌐 平台

- 繁體中文 / English 雙語介面
- 顯示幣別可切換（NT$ / $ / ¥ / € / HK$ / CN¥ / £ / ₩）
- 深色模式、Dynamic Type、首次啟動導覽、Firebase 登入

---

## 📱 需求

| 項目 | 版本 |
|---|---|
| iOS | 17.0+ |
| Xcode | 16+ |
| Swift | 6.0 |

## 🚀 開始使用

```bash
git clone https://github.com/Mariiiiiio/countin-personal-assistant.git
cd countin-personal-assistant
brew install xcodegen   # 專案檔由 project.yml 產生
xcodegen generate
open Countin.xcodeproj
```

1. 到 [Firebase Console](https://console.firebase.google.com) 建立 iOS App，下載自己的 `GoogleService-Info.plist` 放到 `Countin/`（已列入 `.gitignore`）
2. 把 `project.yml` 與 `Countin/App/Info.plist` 裡的 `com.googleusercontent.apps.…` URL Scheme 換成你 plist 中的 `REVERSED_CLIENT_ID`
3. Xcode → **Signing & Capabilities** → 選擇你的 Team → **⌘R** 執行。

> 側載安裝:以 `Debug-iphoneos` 真機建置打包成 `Payload/*.app` 結構的 `.ipa`,即可透過 AltStore 匯入(免費帳號 7 天需 refresh)。

## 🏗 架構

完整架構圖與資料流請見 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)。

```
Countin/
├── App/            # 進入點、AppState、AppDelegate
├── Core/
│   ├── Database/   # GRDB 設定與 18+ 版本遷移
│   ├── Models/     # 領域模型(交易/預算/訂閱/借還款/持倉…)
│   ├── Repositories/ # 資料存取層(變更通知 + 同步鉤子)
│   ├── Sync/       # CloudKit 引擎(已接線,暫時停用)
│   └── Security/   # AES-256-GCM、Keychain
├── Features/       # 16 個垂直功能切片(View + ViewModel + Service)
├── UI/             # DesignTokens、共用元件、雙模組主題
└── Shared/         # 擴充、常數、工具
```

**技術棧**:SwiftUI · `@Observable` MVVM · GRDB(本地優先)· App Intents · BGTaskScheduler · Vision OCR · UserNotifications · Charts

## 🧪 測試

```bash
xcodebuild test -project Countin.xcodeproj -scheme Countin \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```

89 個單元測試,聚焦金流邏輯:現金流預測、壓力分級、平均成本損益、截圖解析、幣別格式化、借還款、帳務校正。

## 🔒 隱私

- **本地優先**:所有記帳資料存於裝置上的 GRDB 資料庫,不經任何第三方伺服器
- 投資報價查詢只送出**股票代號**,不含任何個人資料
- 截圖掃描完全在裝置上以 Vision 進行,照片不離開手機
- CloudKit 同步(未來啟用時)寫入使用者**私人資料庫**,開發者無法讀取

## 🗺 Roadmap

- [ ] CloudKit 私人資料庫同步(引擎已就緒,待付費開發者帳號)
- [ ] 更多入帳自動化管道
- [ ] Widget 桌面小工具

## 📄 License

[MIT](LICENSE)
