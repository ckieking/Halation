# Halation

**Halation** 是一款為 iOS 打造的純粹復古底片拍攝相機 App，專注於真實底片光學高光溢散（Halation）、3D LUT 色彩風格、亮度權重有機顆粒，以及結合擬真復古機身與 iOS 原生 Liquid Glass 設計語言的操作體驗。

## 核心特色

- **混合式底片濾鏡管線**：3D LUT (`.cube`) 色彩映射 + 自訂 Metal Shader 光學特效（Linear RGB 高光提取、分離式高斯模糊 Halation、有機顆粒、暗角、邊緣色差、漏光與 LED 日期印記）。
- **Hybrid 參數控制策略**：主畫面保留拿起來就能拍的直覺底片機操作，點開進階抽屜可即時微調光學參數並一鍵還原。
- **擬真復古機身 + Liquid Glass**：融合金屬拉絲與荔枝皮革質感機身，並於懸浮控制層與相簿瀏覽器採用 iOS 原生 `GlassEffectContainer` 與 `.glassEffect()`。
- **純淨隱私設計**：僅請求相機與相簿讀寫權限（支援 Limited Photo Access），不申請麥克風、定位或跨 App 追蹤。

## 非 Mac 環境開發與 CI 驗證

本專案使用 **XcodeGen**（`project.yml`）進行宣告式專案管理，並透過 **GitHub Actions (`xcode-27` / macOS 27)** 自動產生 `.xcodeproj`、執行 `xcodebuild` 編譯與離屏 Metal / XCTest 單元測試。

## 開源授權

本專案採用 **Mozilla Public License 2.0 (MPL 2.0)** 授權，詳見 [LICENSE](LICENSE) 與 [NOTICE](NOTICE)。
