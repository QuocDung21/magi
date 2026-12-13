# Magi

![Platform](https://img.shields.io/badge/platform-macOS%2015%2B%20(Apple%20Silicon)-black?style=flat-square)
![Swift](https://img.shields.io/badge/Swift-5%20%7C%20SwiftUI-F05138?style=flat-square)
![Tests](https://img.shields.io/badge/tests-83%20passing-brightgreen?style=flat-square)

**Magi** là ứng dụng macOS Menu Bar viết thuần Swift / SwiftUI cho **Apple Magic Mouse**. Ứng dụng mở khóa cử chỉ đa điểm, thao tác vẽ tùy chỉnh, tăng tốc con trỏ vượt giới hạn macOS, hiển thị pin trực tiếp và phản hồi âm thanh click khi đeo tai nghe — tối ưu nhẹ bộ nhớ và chạy hoàn toàn cục bộ.

---

## Tính năng

### 1. Cử chỉ đa điểm & Chuyển ứng dụng thông minh
Hỗ trợ đầy đủ thao tác cảm ứng trên bề mặt Magic Mouse với cơ chế lọc chạm nhầm và chống xung đột giữa nhấp đúp và thu phóng:

| Thao tác | Hành động mặc định | Ghi chú |
| --- | --- | --- |
| Chạm 1 ngón | Nhấp trái | Có thể đổi sang chế độ chia vùng Trái / Phải (`50/50`, `56/44`, `62/38`) |
| Chạm 2 ngón | Nhấp phải | — |
| Giữ 2 ngón + di chuyển | Kéo chuột trái | Tự nhả nút an toàn nếu chuột ngắt kết nối |
| Chạm / Bấm 3 ngón | Nhấp giữa | Hỗ trợ cả bấm vùng giữa 1 ngón |
| Vuốt 2 ngón trái / phải | Desktop / App Switcher | Toàn màn hình → chuyển Desktop; cửa sổ thường → mở bảng chọn ứng dụng (hỗ trợ vuốt 1 ngón hoặc 2 ngón để chọn). Vuốt 1 ngón giữ nguyên Quay lại / Tiến tới của macOS |
| Vuốt 3 ngón trái / phải | Chuyển Desktop | — |
| Vuốt 3 ngón lên / xuống | Mission Control / App Exposé | — |
| Chụm / Mở 2 ngón | Thu nhỏ (`⌘-`) / Phóng to (`⌘+`) | Chống nhận nhầm khi di chuột hoặc nhấp đúp |
| Chụm / Mở 3 ngón | Launchpad / Hiện Desktop | — |

Mọi cử chỉ đều có thể gán lại sang hành động có sẵn hoặc phím tắt tùy chỉnh (`⌘ / ⌥ / ⌃ / ⇧`).

### 2. Thao tác tùy chỉnh (Custom Gestures)
- Tự vẽ và lưu mẫu thao tác cảm ứng (1–4 ngón) trực tiếp trên mặt Magic Mouse trong cửa sổ ghi mẫu có xem trước đường đi theo thời gian thực.
- Gán chức năng cho từng mẫu đã lưu: hành động hệ thống, phím tắt bất kỳ, **mở ứng dụng (`.app`)** hoặc **mở liên kết (URL / deep link)**.
- Tách biệt hoàn toàn khỏi cử chỉ mặc định (chỉ kích hoạt khi phiên chạm không bị cử chỉ hệ thống tiêu thụ; không tiêu tốn CPU khi chưa tạo mẫu).

### 3. Tốc độ con trỏ riêng cho Magic Mouse
- Hỗ trợ dải tốc độ mở rộng **`0.5 – 6.0`** (vượt giới hạn `3.0` của macOS) qua `IOHIDEventSystemClient`, áp dụng trực tiếp không cần đăng xuất và không ghi đè `com.apple.mouse.scaling`.
- **Chạy độc lập không cần quyền Trợ năng**: nếu chỉ muốn tăng tốc chuột và tắt các cử chỉ, Magi không yêu cầu hay nhắc cấp quyền Trợ năng.
- Tự khôi phục tốc độ macOS gốc khi chuyển sang chuột khác, ngắt kết nối hoặc thoát ứng dụng; tự kiểm tra và áp dụng lại nếu macOS reset gia tốc sau khi ngủ, mở khóa màn hình hoặc chuột ngủ Bluetooth.
- Điều chỉnh nhanh ngay trong Menu Bar hoặc chi tiết trong Cài đặt.

### 4. Tiện ích bổ sung
- **Pin Magic Mouse:** Đọc trực tiếp từ IOKit, hiển thị `%` pin trên Menu Bar và cửa sổ Cài đặt.
- **Tiếng click qua tai nghe:** 5 kiểu âm thanh tổng hợp nhẹ trong RAM (`Soft Tick`, `Mouse Click`, `Thock`, `Glass Tap`, `Subtle Pop`), chỉnh âm lượng `5% – 100%`, chỉ phát khi phát hiện tai nghe (3.5mm, AirPods/Bluetooth, USB headset) và tự tắt khi dùng loa ngoài.
- **Đổi ngôn ngữ trực tiếp:** Hỗ trợ **Tiếng Việt**, **English** hoặc **Theo hệ thống**, áp dụng ngay không cần khởi động lại.
- **Cập nhật tự động:** Kiểm tra phiên bản mới từ GitHub Releases (thủ công trong *Cài đặt → Hệ thống* hoặc tự động tối đa 1 lần / 24 giờ) và thông báo gọn trên Menu Bar.
- **Giám sát tài nguyên:** Theo dõi `phys_footprint` RAM / CPU, phát hiện chạy song song giữa bản Dev và Release.

---

## Cài đặt

### Cài bằng Homebrew (Khuyến nghị)

```bash
brew install --cask quocdung21/tap/magi
```

Hoặc tap trước rồi cài:

```bash
brew tap quocdung21/tap
brew install --cask magi
```

Cập nhật khi có bản mới:

```bash
brew upgrade --cask magi
```

### Tải thủ công từ GitHub Releases
1. Tải tệp `.dmg` mới nhất tại trang [GitHub Releases](https://github.com/QuocDung21/magi/releases).
2. Mở tệp `.dmg` và kéo **Magi.app** vào thư mục **Applications**.
3. Nếu macOS báo ứng dụng từ nhà phát triển chưa xác định (bản beta chưa notarize), chạy lệnh sau một lần trong Terminal:
   ```bash
   xattr -dr com.apple.quarantine /Applications/Magi.app
   ```
4. Mở **Magi** và làm theo hướng dẫn 3 bước lần đầu.

### Yêu cầu hệ thống & Quyền
- **Hệ điều hành:** macOS 15.0+ (Apple Silicon `arm64`)
- **Phần cứng:** Apple Magic Mouse (1, 2 Lightning hoặc USB-C)
- **Quyền Trợ năng (Accessibility):** Chỉ cần thiết khi bật cử chỉ đa điểm, thao tác tùy chỉnh hoặc tiếng click tai nghe. Nếu chỉ dùng tính năng tăng tốc con trỏ, bạn không cần cấp quyền này.

---

## Build từ mã nguồn & Kiểm thử

Yêu cầu **Xcode 27+** trên macOS.

```bash
# Build bản Dev (Bundle ID riêng: com.sasuke.Magi.dev, có badge DEV và hỗ trợ InjectionNext)
./scripts/build.sh dev

# Build bản Release (com.sasuke.Magi)
./scripts/build.sh rl

# Chạy toàn bộ unit tests (83 tests — logic, RAM/CPU, memory leak, stress scenarios)
./scripts/build.sh test

# Đóng gói phát hành (.xcarchive, .dmg, .zip, .sha256 vào thư mục dist/)
./scripts/release-beta.sh
```

Output build nhanh nằm tại `/tmp/MagiDerivedData/Build/Products/{Debug|Release}/`.

---

## Cấu trúc mã nguồn

```text
Magi/
├── MagiApp.swift                     # Điểm khởi chạy, MenuBarExtra, vòng đời cửa sổ
├── Localizable.xcstrings             # Dữ liệu song ngữ (vi / en)
├── Models/
│   ├── AppEnvironment.swift          # Phân tách môi trường Dev / Release & thông tin phiên bản
│   ├── CustomGesture.swift           # Model & lưu trữ JSON cho thao tác tùy chỉnh
│   ├── GestureAction.swift           # Hành động có sẵn, phím tắt, mở App, mở URL
│   └── GestureSettings.swift         # Quản lý cấu hình, AppLanguage & snapshot thread-safe
├── Services/
│   ├── MultitouchBridge.swift        # Cầu nối MultitouchSupport đọc dữ liệu cảm ứng
│   ├── GestureEngine.swift           # Nhận diện cử chỉ đa điểm & chế độ ghi mẫu
│   ├── CustomGestureMatcher.swift    # Thuật toán so khớp hình học $1 không xoay
│   ├── EventTapManager.swift         # CGEventTap xử lý nhấp giữa & chống xung đột cuộn
│   ├── ActionExecutor.swift          # Thực thi thao tác chuột, phím tắt, Fullscreen check
│   ├── AppSwitcherHUDController.swift# Bảng chọn ứng dụng nổi khi vuốt 2 ngón
│   ├── CursorSpeedController.swift   # Ghi/đọc HIDMouseAcceleration qua IOKit
│   ├── MagicMouseSpeedManager.swift  # Tự động chuyển đổi tốc độ theo chuột & chống trôi
│   ├── BatteryService.swift          # Đọc mức pin Magic Mouse qua IOKit
│   ├── ClickSoundService.swift       # Tổng hợp tiếng click & phát hiện tuyến tai nghe
│   ├── UpdateChecker.swift           # Kiểm tra cập nhật qua GitHub Releases API
│   ├── SiblingInstanceMonitor.swift  # Cảnh báo chạy song song bản Dev / Release
│   └── ResourceMonitor.swift         # Theo dõi RAM thực, CPU và xuất báo cáo chẩn đoán
└── Views/
    ├── MenuBarView.swift             # Giao diện popover thanh menu
    ├── SettingsView.swift            # Cửa sổ Cài đặt chính & trình mô phỏng chạm
    ├── OnboardingView.swift          # Hướng dẫn thiết lập lần đầu
    ├── CustomGestureRecorderSheet.swift # Modal ghi mẫu thao tác & gán chức năng
    ├── TouchVisualizerView.swift     # Hiển thị điểm chạm trực tiếp 35 FPS
    ├── ActionMappingControl.swift    # Menu chọn hành động & ghi phím tắt
    ├── BatteryBadgeView.swift        # Hiển thị pin dạng cục pin & %
    └── Settings/                     # Các tab Cử chỉ, Con trỏ, Hệ thống & Thao tác tùy chỉnh

MagiTests/                            # 83 unit tests (logic, hiệu năng RAM/CPU, memory leak)
scripts/                              # Script build Dev/Release, test và đóng gói DMG/ZIP
docs/notes/                           # Ghi chú kỹ thuật & phân tích phần cứng
```

---

## Quyền riêng tư

- Mọi xử lý cảm ứng, cử chỉ, tốc độ con trỏ và âm thanh đều chạy **100% cục bộ** trên máy Mac.
- Không thu thập dữ liệu người dùng, không gửi analytics hay telemetry.
- Kết nối mạng duy nhất là kiểm tra phiên bản mới từ GitHub Releases API (có thể tắt hoàn toàn trong *Cài đặt → Hệ thống*).
