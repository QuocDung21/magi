# Magi

Ứng dụng macOS Menu Bar nhẹ (native Swift / SwiftUI) cho **Apple Magic Mouse**: mở khóa cử chỉ đa điểm, thao tác tùy chỉnh, tốc độ con trỏ riêng, hiển thị pin và âm thanh click khi đeo tai nghe.

## Tính năng chính

- **Cử chỉ đa điểm:**
  - Chạm 1 ngón (nhấp trái), chạm 1 ngón chia vùng trái/phải, chạm 2 ngón (nhấp phải), chạm hoặc bấm 3 ngón / vùng giữa (nhấp giữa).
  - Giữ 2 ngón kéo chuột trái (Two-Finger Left Drag).
  - Vuốt 2 ngón trái/phải: chuyển Desktop khi cửa sổ đang toàn màn hình, tự bật bảng chọn ứng dụng (App Switcher, hỗ trợ vuốt 1 ngón / 2 ngón để chọn) khi ở cửa sổ thường; vuốt 1 ngón vẫn giữ Quay lại / Tiến tới mặc định của macOS.
  - Vuốt 3 ngón chuyển Desktop, Mission Control, App Exposé.
  - Chụm/mở 2 ngón thu phóng (có cơ chế chống xung đột với nhấp đúp), chụm/mở 3 ngón mở Launchpad / hiện Desktop.
  - Gán lại hành động hoặc phím tắt riêng cho từng cử chỉ.
- **Thao tác tùy chỉnh (Custom Gestures):**
  - Tự vẽ và lưu mẫu thao tác cảm ứng trên bề mặt Magic Mouse rồi gán hành động có sẵn, phím tắt, mở ứng dụng hoặc mở URL.
  - Tách biệt hoàn toàn, chỉ chạy khi không bị cử chỉ mặc định tiêu thụ.
- **Tốc độ con trỏ riêng cho Magic Mouse:**
  - Tăng tốc vượt giới hạn mặc định của macOS (`0.5 – 6.0`) qua IOKit HID mà không ghi đè cài đặt hệ thống, điều chỉnh nhanh ngay trên Menu Bar.
  - Có thể dùng độc lập mà **không cần cấp quyền Trợ năng** khi tắt các cử chỉ.
  - Tự khôi phục tốc độ gốc khi chuyển sang chuột khác / thoát app và tự áp dụng lại sau khi đánh thức máy, mở khóa màn hình hoặc chuột ngủ Bluetooth.
- **Hiển thị pin Magic Mouse:** Đọc trực tiếp từ IOKit, hiển thị `%` pin trên Menu Bar và cửa sổ Cài đặt.
- **Tiếng click khi đeo tai nghe:** 5 kiểu âm thanh tổng hợp nhẹ trong RAM kèm thanh chỉnh âm lượng (`5% – 100%`), chỉ phát khi đang dùng tai nghe (3.5mm, AirPods/Bluetooth, USB headset) và tự tắt khi dùng loa ngoài.
- **Song ngữ & Giám sát tài nguyên:** Đổi ngôn ngữ trực tiếp (Tiếng Việt / English / Theo hệ thống) không cần khởi động lại; hướng dẫn 3 bước lần đầu kèm mô phỏng chạm 35 FPS; giám sát RAM/CPU và cảnh báo khi chạy song song bản Dev / Release.

## Yêu cầu hệ thống

- macOS 15.0+ (Apple Silicon `arm64`)
- Xcode 27+ (khi build từ mã nguồn)
- Apple Magic Mouse (1, 2 Lightning hoặc USB-C)
- Quyền **Trợ năng (Accessibility)** khi bật cử chỉ hoặc tiếng click tai nghe *(không bắt buộc nếu chỉ dùng tốc độ con trỏ)*

## Cài đặt & Build

```bash
# Build bản Dev (com.sasuke.Magi.dev — icon DEV riêng, hỗ trợ InjectionNext)
./scripts/build.sh dev

# Build bản Release (com.sasuke.Magi)
./scripts/build.sh rl

# Chạy toàn bộ unit tests (80 tests)
./scripts/build.sh test

# Đóng gói bản Beta (.xcarchive + .dmg + .zip + .sha256 vào dist/)
./scripts/release-beta.sh
```

## Cấu trúc dự án

- `Magi/Models/` — Cấu hình & ngôn ngữ (`GestureSettings`), hành động (`GestureAction`), thao tác tùy chỉnh (`CustomGesture`), môi trường Dev/Release (`AppEnvironment`)
- `Magi/Services/` — Cầu nối `MultitouchSupport` (`MultitouchBridge`), nhận diện cử chỉ (`GestureEngine`), so khớp thao tác tùy chỉnh (`CustomGestureMatcher`), `CGEventTap` (`EventTapManager`), thực thi (`ActionExecutor`), bảng chọn ứng dụng (`AppSwitcherHUDController`), tốc độ con trỏ (`CursorSpeedController`, `MagicMouseSpeedManager`), pin (`BatteryService`), tiếng click tai nghe (`ClickSoundService`), phát hiện xung đột (`SiblingInstanceMonitor`), giám sát RAM/CPU (`ResourceMonitor`)
- `Magi/Views/` — `MenuBarView`, `SettingsView` (tách tab trong `Views/Settings/`), `OnboardingView`, `CustomGestureRecorderSheet`, `TouchVisualizerView`, `BatteryBadgeView`, `ActionMappingControl`
- `docs/notes/` — Ghi chú thiết kế & phân tích kỹ thuật nội bộ
- `MagiTests/` — Unit tests, RAM/CPU performance tests, memory leak tests và stress scenarios
