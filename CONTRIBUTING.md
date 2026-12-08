# Contributing to Halation

感謝你對 **Halation** 的興趣與貢獻！

## 開發規範

1. **分支命名**：所有變更請從 `main` 切出 feature 分支，格式為 `<type>/<short-desc>`（例如 `feat/filter-engine`、`fix/camera-orientation`、`ci/update-runner`）。
2. **Commit 訊息**：請使用 `[<type>]: <description>` 格式（例如 `[feat]: add separable gaussian blur metal kernel`）。
3. **Pull Request 審查**：所有 PR 必須通過 GitHub Actions `xcode-27`（macOS 27）CI 編譯與單元測試。
4. **授權合規**：本專案採用 **MPL 2.0** 授權；任何新增的第三方素材（如 `.cube` LUT、字型）必須具備明確的商用相容授權（MPL 2.0 / MIT / Apache 2.0 / SIL OFL），並於 `NOTICE` 中註明出處。
