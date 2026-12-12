# Báo cáo Rà soát Tự động Toàn bộ Hệ thống (RAM • GPU • Trải nghiệm)

- **Ngày thực hiện:** 2026-12-11
- **Trạng thái:** Hoàn thành (Done)
- **Kết quả chạy toàn bộ bộ test tự động (`./scripts/build.sh test`):** **`54/54 tests passed`** (`0 failures`, `7.87s`).

---

## 1. Các lỗi tiềm ẩn đã phát hiện & xử lý dứt điểm

### A. GPU & Main-Thread Rendering
1. **Background 35 FPS redraw khi cửa sổ Cài đặt đã đóng *(Cao)*:**
   - **Nguyên nhân:** `SettingsWindow` dùng `isReleasedWhenClosed = false` nên sau khi mở/đóng Cài đặt 1 lần, `SettingsView` + `TouchVisualizerView` vẫn sống ngầm và nhận `@Published var liveTouches` 35 FPS từ `GestureEngine` mỗi lần chạm Magic Mouse, kéo theo cả `MenuBarView` bị re-diff.
   - **Đã sửa:** Thêm cờ `GestureEngine.isVisualizerVisible` (chỉ bật khi `SettingsView` đang mở, tự tắt khi đóng cửa sổ trong `MagiApp.swift` và `.onDisappear`). Khi ẩn cửa sổ Cài đặt, `liveTouches` **không phát 1 lần nào (0 FPS)** → GPU & MainActor về mức gần như `0%`.
2. **Tái rasterize thân Magic Mouse nhiều lớp gradient + shadow mỗi frame *(Trung bình)*:**
   - **Đã sửa:** Bọc 4 lớp tĩnh (đế nhôm, shadow, mặt kính, viền sáng) trong `.drawingGroup()` tại `TouchVisualizerView.swift` để Metal cache thành texture duy nhất thay vì vẽ lại 35 lần/giây.

### B. RAM & Quản lý vòng đời
3. **Timer không tự hủy trong `ResourceMonitor.deinit` *(Thấp)*:**
   - **Đã sửa:** Thêm `deinit { stop() }` trong `ResourceMonitor.swift`.
4. **Polling quyền Accessibility quá dày khi hệ thống đã ổn định *(Thấp)*:**
   - **Đã sửa:** Tự giãn chu kỳ kiểm tra `permissionPollTask` từ `1.5s` lên `5.0s` khi đã có quyền Trợ năng và Event Tap đang chạy ổn định, giảm số lần đánh thức CPU.

### C. Trải nghiệm & An toàn đầu vào (UX)
5. **Kẹt nút chuột trái nếu Magic Mouse ngắt kết nối Bluetooth giữa lúc đang kéo 2 ngón *(Cao)*:**
   - **Đã sửa:** Trong `GestureEngine.handleConnectedDevicesChanged(_:)`, nếu không còn thiết bị hợp lệ kết nối, lập tức gửi `.twoFingerLeftDragEnd` (`leftMouseUp`), tắt cờ remapping trong `EventTapManager`, reset session và xóa `liveTouches`.
6. **Lưu vết `hoveredPreview` khi đóng cửa sổ Cài đặt *(Trung bình)*:**
   - **Đã sửa:** Reset `hoveredPreview = nil` trong `.onDisappear` của `SettingsView.swift`.

---

## 2. Kịch bản kiểm thử tự động toàn diện (`54/54 passed`)

| Bộ kiểm thử | Số test | Phạm vi bao phủ |
| :--- | :---: | :--- |
| `FullSystemAuditTests` *(mới)* | 4 | Chặn 100% redraw GPU khi ẩn Settings, ngắt kết nối giữa lúc kéo 2 ngón, kiểm tra 0 retain cycle cho `MagicMouseSpeedManager`/`ResourceMonitor`/`GestureSettings`, ma trận E2E (tốc độ + gán phím tắt + chặn cuộn 2 ngón + khôi phục). |
| `RAMPerformanceTests` | 5 | Overhead khởi tạo, 100 chu kỳ tạo/hủy engine (0 leak), 50k lần đánh giá click, 120k frame 120Hz (0 RAM growth), benchmark XCTMemory/XCTCPU. |
| `GeneratedPerformanceScenarioTests` | 4 | Stress test tự sinh cho chuyển đổi cài đặt, chế độ chạm/nhấp, cử chỉ đa ngón. |
| `MemoryLeakTests` | 8 | Kiểm tra deallocation toàn bộ `GestureEngine`, `GestureSettings`, `MultitouchBridge` và collaborators. |
| `ZoomClickConflictTests` | 16 | Xung đột zoom/click, chạm 1 ngón trái/phải (`50/50`, `56/44`, `62/38`), double-tap khi ngón kia đặt nghỉ, kéo 2 ngón chuột trái, chặn cuộn 2 ngón Magic Mouse. |
| `CursorSpeedSettingTests` | 8 | Tốc độ riêng Magic Mouse (`0.5 ... 6.0`), tự chuyển đổi theo chuột, wake/reconnect, khôi phục khi thoát, clamping & lỗi HID. |
| `GestureActionMappingTests` | 3 | Định dạng phím tắt tùy chỉnh, lưu/tải `actionOverrides`, chuyển tiếp hành động đã gán qua `GestureEngine`. |
| Các test sẵn có khác | 6 | Kiểm thử ổn định cơ bản khác trong `MagiTests`. |

---

## 3. Rà soát lần 2 — Các lỗi tinh vi đã phát hiện & xử lý

1. **Cô lập phiên chạm theo từng thiết bị (`GestureEngine.swift`) *(Cao)*:**
   - Thêm `activeSessionDeviceID: UInt64?` vào `RecognizerState` để khi có 2 thiết bị cùng hoạt động (VD: bật thử Trackpad + kết nối Magic Mouse), frame xen kẽ từ thiết bị thứ hai không bao giờ làm hỏng phiên chạm/kéo đang diễn ra.
2. **Ngắt sạch kéo 2 ngón khi người dùng bấm nút chuột vật lý (`EventTapManager.swift`) *(Cao)*:**
   - Trong `handleEvent` ở `.leftMouseDown`/`.rightMouseDown`, tự động xả ngay `twoFingerLeftDragLock` để không chồng chéo giữa click vật lý và kéo 2 ngón.
3. **Khắc phục race condition khi khởi động/dừng `MultitouchBridge` (`MultitouchBridge.swift`) *(Cao)*:**
   - Lưu danh sách thiết bị vào `lock` **trước** khi gọi `MTDeviceStart` (tránh mất các frame đầu tiên), và gọi `MTDeviceStop` **trước** khi gỡ callback & release `CFTypeRef`.
4. **Fallback nhận diện Magic Mouse cho tính năng Speed khi thiếu quyền Input Monitoring (`GestureEngine.swift`) *(Trung bình)*:**
   - Đồng bộ trạng thái kết nối Magic Mouse từ `MultitouchBridge` sang `MagicMouseSpeedManager`, đảm bảo tốc độ riêng của Magic Mouse vẫn hoạt động kể cả khi `IOHIDManagerOpen` bị hệ điều hành hạn chế.
5. **Tối ưu tốc độ đồng bộ `GestureSettings` (`GestureSettings.swift`) *(Trung bình)*:**
   - Chặn ghi thừa `UserDefaults` & `syncSnapshot()` khi giá trị không đổi (`guard value != oldValue`) và gom batch trong `restoreRecommendedDefaults()`, khắc phục sụt throughput ở `testGeneratedSettingsToggleScenario`.

- **Kết quả chạy toàn bộ bộ test tự động sau lần 2 (`./scripts/build.sh test`):** **`56/56 tests passed`** (`0 failures`, `8.23s`).

---

## 4. Lệnh chạy nhanh toàn bộ kịch bản kiểm thử

```bash
./scripts/build.sh test
```
