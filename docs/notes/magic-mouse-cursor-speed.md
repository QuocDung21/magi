# Task Log: Magic Mouse Per-Device Cursor Speed

- **Ngày bắt đầu:** 2026-12-11
- **Hoàn thành:** 2026-12-11
- **Trạng thái:** Hoàn thành (Done)
- **Mục tiêu:** Xây dựng tính năng điều chỉnh tốc độ con trỏ dành riêng cho Magic Mouse, áp dụng live không cần logout, hỗ trợ vượt giới hạn `3.0` của macOS (`0.5 ... 6.0`), không làm hỏng cài đặt gốc của macOS và tự khôi phục khi dùng chuột khác / ngắt kết nối / thoát ứng dụng.

---

## 1. Kết quả kiểm chứng phần cứng thực tế (`macOS 27.2.1`, Magic Mouse `0x004C:0x0323`)

- `IOHIDServiceClientSetProperty` trên `AppleMultitouchDevice` (service con trỏ thật của Magic Mouse, `UsagePage=13, Usage=12`, có `DeviceUsagePairs` gồm `(1, 1)` & `(1, 2)`): trả về `true` nhưng đọc lại `HIDMouseAcceleration` / `HIDPointerAcceleration` vẫn là `nil` → **không áp dụng được per-service**.
- `AppleDeviceManagementHIDEventService` (`UsagePage=65280`): chỉ quản lý pin/thiết bị, không xử lý con trỏ.
- `NXOpenEventStatus` / `IOHIDSetAccelerationWithKey`: deprecated và thất bại trong sandbox.
- `IOHIDEventSystemClient` loại `Admin (0)`: trả về `nil` (không đủ quyền).
- **`IOHIDEventSystemClient` loại `Simple (4)` (`IOHIDEventSystemClientCreateWithType`):**
  - Đọc/ghi live `HIDMouseAcceleration` (fixed-point `16.16`: `Int64(speed * 65536)`) thành công ngay lập tức.
  - Xác nhận set live `4.5` (`294912` — vượt mốc `3.0` macOS) và khôi phục `3.0` (`196608`) thành công.
  - Không ghi đè `NSGlobalDomain` (`com.apple.mouse.scaling`).

---

## 2. Các tệp đã tạo / cập nhật

- `Magi/Services/CursorSpeedController.swift`
  - Chuyển `SystemCursorSpeedController` sang dùng `IOHIDEventSystemClientCreateWithType(..., 4, nil)` load động qua `dlopen`/`dlsym` (fail-closed khi thiếu symbol).
  - Hỗ trợ dải `0.5 ... 6.0` (ghi live `HIDMouseAcceleration` theo fixed-point `16.16`, không ghi đè `com.apple.mouse.scaling` trong `NSGlobalDomain`).
- `Magi/Services/MagicMouseSpeedManager.swift` *(mới)*
  - `HIDMouseActivityMonitor`: theo dõi chuột đang hoạt động qua `IOHIDManager` (`.magicMouse` vs `.otherMouse`), sự kiện kết nối/ngắt kết nối, và `NSWorkspace.didWakeNotification`.
  - `MagicMouseSpeedManager`: quản lý state machine áp dụng live tốc độ riêng cho Magic Mouse, lưu `baselineSystemSpeed` (có persist dự phòng vào `UserDefaults` khi đang override), tự khôi phục khi dùng chuột khác, ngắt kết nối, tắt toggle, hoặc thoát app.
- `Magi/Models/GestureSettings.swift`
  - Thêm `magicMouseCursorSpeedEnabled` (mặc định `false`), `magicMouseCursorSpeed` (`0.5 ... 6.0`, mặc định `3.0`), `isMagicMouseCursorSpeedApplied`, và các hàm `startCursorSpeedManagement()`, `stopCursorSpeedManagement()`, `setMagicMouseCursorSpeedEnabled(_:)`, `setMagicMouseCursorSpeed(_:persist:)`.
- `Magi/MagiApp.swift`
  - Khởi động quản lý tốc độ khi `applicationDidFinishLaunching` và luôn khôi phục tốc độ gốc trong `applicationWillTerminate`.
- `Magi/Views/SettingsView.swift` & `Magi/Localizable.xcstrings`
  - Cập nhật mục **Con trỏ Magic Mouse** với công tắc bật/tắt, thanh trượt `0.5 ... 6.0` (live apply khi kéo, persist khi nhả), nhãn cảnh báo khi vượt mốc `3.0` macOS, trạng thái áp dụng trực tiếp và bản dịch tiếng Anh đầy đủ.
- `MagiTests/CursorSpeedSettingTests.swift`
  - Viết 8 unit tests kiểm tra toàn bộ luồng logic.

---

## 3. Nhật ký thực hiện & Kết quả kiểm thử

- [x] Khảo sát codebase hiện tại và chạy thực nghiệm IOKit trên phần cứng thật.
- [x] Tạo thư mục `log/` và ghi lại kế hoạch thực hiện.
- [x] Nâng cấp `CursorSpeedController.swift` sang live IOKit `IOHIDEventSystemClient`.
- [x] Triển khai `MagicMouseSpeedManager.swift` (auto-switch theo thiết bị, wake/reconnect, restore).
- [x] Cập nhật `GestureSettings.swift`, `MagiApp.swift`, `SettingsView.swift`, `Localizable.xcstrings`.
- [x] Chạy `xcodebuild test -project Magi.xcodeproj -scheme Magi -destination 'platform=macOS' -only-testing:MagiTests/CursorSpeedSettingTests`:
  - **Kết quả:** `TEST SUCCEEDED` — **8/8 tests passed** (0 failures, 0 warnings).
- [x] Thêm nút Reset (`arrow.counterclockwise`) kế bên thanh trượt tốc độ Magic Mouse để đặt lại nhanh về `3.0` (`resetMagicMouseCursorSpeed()`).
