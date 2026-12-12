# Magi

Ứng dụng macOS Menu Bar nhẹ (native Swift / SwiftUI) mở khóa cử chỉ đa điểm, tốc độ con trỏ riêng, hiển thị pin và phản hồi chạm thông minh cho **Apple Magic Mouse**.

## Tính năng chính

- **Cử chỉ đa điểm:**
  - Chạm 1 ngón (nhấp trái), chạm 1 ngón chia vùng trái/phải, chạm 2 ngón (nhấp phải), chạm hoặc bấm 3 ngón / vùng giữa (nhấp giữa).
  - Giữ 2 ngón kéo chuột trái (Two-Finger Left Drag).
  - Vuốt 2 ngón điều hướng (`⌘[` / `⌘]`), vuốt 3 ngón chuyển Desktop, Mission Control, App Exposé.
  - Chụm/mở 2 ngón thu phóng (có cơ chế chống xung đột với nhấp đúp), chụm/mở 3 ngón mở Launchpad / hiện Desktop.
  - Tùy biến hành động hoặc gán phím tắt riêng cho từng cử chỉ.
- **Tốc độ con trỏ riêng cho Magic Mouse:** Tự động áp dụng tốc độ tùy chỉnh (lên tới `6.0`) khi dùng Magic Mouse và khôi phục ngay khi chuyển sang Trackpad hoặc chuột khác.
- **Hiển thị pin Magic Mouse:** Đọc trực tiếp từ IOKit, hiển thị `%` trong cục pin ngay trên Menu Bar và cửa sổ Cài đặt.
- **Tiếng click khi đeo tai nghe:** 5 kiểu âm thanh tổng hợp nhẹ trong RAM kèm thanh chỉnh âm lượng (`5% – 100%`), chỉ phát khi đang kết nối tai nghe (3.5mm, AirPods/Bluetooth, USB headset) và tự tắt khi dùng loa ngoài.
- **Onboarding & Giám sát tài nguyên:** Hướng dẫn 3 bước lần đầu kèm bề mặt mô phỏng chạm trực tiếp 35 FPS; bộ theo dõi RAM/CPU và phát hiện chạy song song bản Dev / Release.

## Yêu cầu hệ thống

- macOS 15.0+ (Apple Silicon `arm64`)
- Xcode 27+ (khi build từ mã nguồn)
- Apple Magic Mouse (1, 2 Lightning hoặc USB-C)
- Quyền **Trợ năng (Accessibility)** để gửi nhấp giữa và phím tắt hệ thống

## Build & Kiểm thử

```bash
# Build bản Dev (com.sasuke.Magi.dev — icon DEV riêng, hỗ trợ InjectionNext)
./scripts/build.sh dev

# Build bản Release (com.sasuke.Magi)
./scripts/build.sh rl

# Chạy toàn bộ unit tests (71 tests)
./scripts/build.sh test

# Đóng gói bản Beta (.xcarchive + .dmg + .zip + .sha256 vào dist/)
./scripts/release-beta.sh
```

## Cấu trúc dự án

- `Magi/Models/` — Cấu hình (`GestureSettings`), hành động (`GestureAction`), môi trường Dev/Release (`AppEnvironment`)
- `Magi/Services/` — Cầu nối `MultitouchSupport` (`MultitouchBridge`), nhận diện cử chỉ (`GestureEngine`), `CGEventTap` (`EventTapManager`), thực thi (`ActionExecutor`), tốc độ con trỏ (`MagicMouseSpeedManager`), pin (`BatteryService`), tiếng click tai nghe (`ClickSoundService`), giám sát RAM/CPU (`ResourceMonitor`)
- `Magi/Views/` — `MenuBarView`, `SettingsView` (tách tab trong `Views/Settings/`), `OnboardingView`, `TouchVisualizerView`, `BatteryBadgeView`, `ActionMappingControl`
- `docs/notes/` — Ghi chú thiết kế & phân tích kỹ thuật nội bộ
- `MagiTests/` — Unit tests, RAM/CPU performance tests, memory leak tests và stress scenarios
