# iOS App

Swift 6、SwiftUI，最低 iOS 17，只支援 iPhone 直向。功能和 Android 版相同，備份檔互通。

| 目錄 | 內容 |
|---|---|
| `Cacao/Core/` | 資料庫（GRDB）、帳本計算、備份格式。沒有 UIKit，單元測試直接在 Mac 上編譯它 |
| `Cacao/App/` | 啟動、導覽、`AppModel`、Google 登入與雲端備份、示範資料（只在 Debug） |
| `Cacao/UI/` | 畫面與元件 |
| `Cacao/Generated/` | 由 `tools/codegen/` 從 `shared/` 產生，不要手改 |
| `CoreTests/` | 單元測試，包含 `shared/test-cases/` 的共用案例和 Android 備份檔還原 |
| `SnapshotTests/` | 每個畫面配每個主題的截圖比對 |
| `Packages/Lottie/` | 包住官方預先編好的 Lottie |

`Cacao.xcodeproj` 由 `project.yml` 產生，不進 git。

```bash
make ios-run        # 安裝到模擬器並啟動，SIMULATOR=名稱 換一台
make ios-test       # 單元測試（在 Mac 上跑，不用模擬器）
make ios-snapshots  # 截圖比對；RECORD=1 重錄
make ios-check      # CI 會跑的檢查
make ios-ipa        # 簽章的 App Store IPA
```

端對端測試和 Android 共用 `tools/e2e/` 的 Maestro 流程：`tools/e2e/ios.sh <模擬器 UDID> [流程…]`。

看任一個畫面，不用從頭操作：`xcrun simctl launch booted com.zeyanlin.cacao -demo goals -demoTheme starry_gold`。畫面名稱列在 `Cacao/App/Demo.swift`。
