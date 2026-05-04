# Countin — 讓你的資金自己說話

iOS 17+ 個人記帳助理，支援多通道資料擷取（Gmail / Siri 語音 / Shortcuts / 未來電子發票 + Share Extension）。

## 快速開始

```bash
brew install xcodegen
xcodegen generate
open Countin.xcodeproj
```

進 Xcode → Signing & Capabilities → 選 Team → ⌘R。

## 文件

- **[HANDOVER.md](./HANDOVER.md)** — 完整現況、待辦、雷區、跨裝置接手指南
- `project.yml` — XcodeGen 配置
- `Countin/` — App 程式碼
- `CountinTests/` — 單元測試

## 技術棧

Swift 6.0 · SwiftUI · GRDB · @Observable · AES-256-GCM · App Intents · BGTaskScheduler

## License

Private — 個人專案
