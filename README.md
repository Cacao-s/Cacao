<p align="center">
  <img src="docs/store/icon-512.png" alt="Cacao 圖示" width="128">
</p>

# Cacao 零用錢

孩子的第一個存錢筒。爸爸媽媽和孩子用同一個 App 管理零用錢，從小練習存錢與規劃。

- **存款與錢包**：存款由父母保管，錢包是孩子手上的錢，每一筆收入與支出都有紀錄。
- **常態零用錢**：定期自動入帳，可以暫停、調整金額。
- **儲蓄目標**：孩子自己設定想買的東西，存款依序填進目標。
- **任務獎勵**：父母出任務、設定獎勵，驗收後自動入帳。
- **成長紀錄**：每年存了多少、完成幾個任務，一年一年看得見。

有多種主題，支援繁體中文與英文。iPhone 和 Android 的備份檔可以互相匯入。

## 隱私

不用註冊、沒有廣告，核心功能完全離線。資料只存在你的手機；你可以選擇備份到自己的 Google 雲端硬碟，或匯出成備份檔。詳見[隱私權政策](https://cacao-s.github.io/Cacao/privacy/)。

## 安裝

支援 iOS 17 以上的 iPhone、Android 8 以上的手機。兩個版本都還沒有公開下載：iPhone 版準備送 App Store 審查，Android 版在 Google Play 內部測試。

網站：<https://cacao-s.github.io/Cacao/>

## 開發

Android 版需要 Android SDK 和 Python 3。Mac 另外需要 [mise](https://mise.jdx.dev/)，JDK 17 由它安裝；Windows 要自己裝 JDK 17，並把下面的 `make` 換成 `.\make.ps1`。

```bash
make setup    # 準備 JDK，檢查 Android SDK
make run      # 安裝到連線的裝置並啟動
make check    # CI 會跑的全部檢查，push 前先跑
make          # 列出所有指令
```

iOS 版只能在 Mac 上開發，需要 Xcode 27 和 mise（XcodeGen 由它安裝）。

```bash
make ios-run      # 安裝到模擬器並啟動
make ios-check    # iOS 的 CI 檢查：格式、單元測試、建置
```

| 目錄 | 內容 |
|---|---|
| [android/](android/) | Android App（Kotlin、Jetpack Compose） |
| [ios/](ios/) | iOS App（Swift、SwiftUI） |
| [shared/](shared/) | 兩個平台共用的資料庫 schema、翻譯、主題、測試案例 |
| [tools/](tools/) | 程式碼產生、CI、端對端測試 |
| [infra/](infra/) | Google 雲端備份用的雲端設定（Terraform） |
| [docs/](docs/) | 網站：首頁與隱私權政策，由 GitHub Pages 發布 |

## 贊助

贊助完全自願，不會解鎖任何功能。除了 Ko-fi，也可以用 [USDT 或 BTC](https://linzeyan.github.io/zh-tw/support/)。

<a href="https://ko-fi.com/C7A32D2NFU"><img height="36" src="https://storage.ko-fi.com/cdn/kofi6.png?v=6" alt="Buy Me a Coffee at ko-fi.com"></a>
