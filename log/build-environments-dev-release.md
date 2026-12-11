# Task Log: Split Dev & Release Build Environments

- **Ngày thực hiện:** 2026-12-11
- **Trạng thái:** Hoàn thành (Done)

---

## 1. Cấu hình tách biệt 2 môi trường

| Thành phần | Môi trường **Dev** (`Debug`) | Môi trường **Release** (`Release`) |
| :--- | :--- | :--- |
| **Xcode Scheme** | `Magi Dev` | `Magi Release` |
| **Bundle Identifier** | `com.sasuke.Magi.dev` | `com.sasuke.Magi` |
| **Display Name** | `Magi Dev` | `Magi` |
| **Swift Flags** | `DEBUG DEV` | `RELEASE` |
| **UserDefaults** | `com.sasuke.Magi.dev.plist` (độc lập) | `com.sasuke.Magi.plist` (độc lập) |
| **UI Badge** | Hiện badge `DEV` màu cam ở Menu Bar, Settings & tiêu đề cửa sổ | Ẩn badge |

---

## 2. Các tệp đã tạo / cập nhật

- `Magi.xcodeproj/project.xcproj`: tách `PRODUCT_BUNDLE_IDENTIFIER`, `INFOPLIST_KEY_CFBundleDisplayName`, và `SWIFT_ACTIVE_COMPILATION_CONDITIONS` theo `[config=Debug]` và `[config=Release]`.
- `Magi.xcodeproj/xcshareddata/xcschemes/Magi Dev.xcscheme` *(mới)* & `Magi Release.xcscheme` *(mới)* (giữ `Magi.xcscheme` để tương thích ngược).
- `Magi/Models/AppEnvironment.swift` *(mới)*: cung cấp `AppEnvironment.current`, `isDev`, `displayName`, `badgeTitle`, `bundleIdentifier`, `versionSummary`.
- `Magi/MagiApp.swift`, `Magi/Views/MenuBarView.swift`, `Magi/Views/SettingsView.swift`: hiển thị badge `DEV` và thông tin môi trường & Bundle ID trong tab Hệ thống.
- `scripts/build.sh` *(mới)*: hỗ trợ `./scripts/build.sh dev`, `./scripts/build.sh rl` (hoặc `release`), và `./scripts/build.sh test`.

---

## 3. Kết quả kiểm chứng

- Chạy `./scripts/build.sh dev && ./scripts/build.sh rl`: **cả 2 đều `BUILD SUCCEEDED`**.
- Kiểm tra `Info.plist` sau khi build bằng `plutil`:
  - `Debug/Magi.app` → `com.sasuke.Magi.dev` / `Magi Dev`
  - `Release/Magi.app` → `com.sasuke.Magi` / `Magi`
