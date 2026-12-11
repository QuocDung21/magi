# Task Log: Fix Two-Finger Middle Drag (`twoFingerMiddleDrag`)

- **Ngày thực hiện:** 2026-12-11
- **Trạng thái:** Hoàn thành (Done)

---

## 1. Các lỗi đã phát hiện & khắc phục

1. **Không phát ra `.otherMouseDragged` khi di chuột bằng 2 ngón (`EventTapManager.swift`):**
   - Đăng ký thêm `.mouseMoved` trong event tap mask và dùng `twoFingerMiddleDragLock` (`OSAllocatedUnfairLock<Bool>`) tách riêng hoàn toàn khỏi `isRemappingToMiddleButton` (chống data race và tránh xung đột với click vật lý).
   - Khi cờ đang bật, `.mouseMoved` được chuyển đổi trực tiếp sang `.otherMouseDragged` (button 2, giữ nguyên delta X/Y).
2. **Kích hoạt nhầm khi chỉ nghỉ 2 ngón trên chuột (`GestureEngine.swift`):**
   - Di chuyển logic `twoFingerMiddleDrag` ra **sau** khối `guard !state.gestureConsumed, !state.hadPhysicalClick, !state.isPhysicalButtonPressed, !isDirectClickLock, timestamp >= state.cooldownUntil`.
   - Chỉ kích hoạt `.twoFingerMiddleDragStart` sau khi 2 ngón giữ yên `>= 0.28s` **VÀ** con trỏ thực sự di chuyển `>= 3.0 pt` (nghỉ tay 2 ngón trên tab/link không còn bắn middle click ngoài ý muốn).
3. **Kẹt nút chuột giữa (`GestureEngine.swift`):**
   - Kết thúc drag ngay lập tức (`otherMouseUp`) khi số ngón `!= 2` (nhấc 1 ngón hoặc đặt thêm ngón thứ 3), khi tắt tính năng / tắt Magi (`!snapshot.isEnabled`), hoặc khi gọi `GestureEngine.stop()`.
4. **Phân nhóm UI & Localization (`GestureSettings.swift`, `SettingsView.swift`, `Localizable.xcstrings`):**
   - Chuyển `twoFingerMiddleDrag` từ nhóm *Vuốt nhiều ngón* sang nhóm *Nhấp giữa (Middle Click)* và bổ sung bản dịch tiếng Anh.

---

## 2. Chuyển sang Kéo chuột trái (`twoFingerLeftDrag`) theo yêu cầu

- Vì thao tác chuột giữa đã có **Bấm 3 ngón → Nhấp giữa (giữ và kéo)**, tính năng giữ 2 ngón được chuyển sang giả lập **nhấn giữ & kéo chuột trái** (`leftMouseDown` → `leftMouseDragged` → `leftMouseUp`) để kéo thư mục, di chuyển cửa sổ và bôi đen văn bản mà không cần nhấn nút vật lý.
- Chuyển cài đặt `twoFingerLeftDrag` sang mục **Chạm để nhấp** trong `SettingsView.swift` và `isTapToClickGroupEnabled` trong `GestureSettings.swift`.

---

## 3. Chặn cuộn trang 2 ngón trên Magic Mouse

- Đăng ký `.scrollWheel` trong `EventTapManager` và nối callback `shouldSuppressScrollWheel` từ `GestureEngine`.
- Chỉ chặn `.scrollWheel` khi Magi đang bật và có **≥ 2 ngón trên Magic Mouse** (hoặc đang kéo 2 ngón, cộng thêm `0.22s` sau khi nhấc 2 ngón để chặn quán tính cuộn thừa).
- **Giữ nguyên 100% cuộn bằng 1 ngón** trên Magic Mouse và **không bao giờ chặn cuộn 2 ngón của Trackpad tích hợp**.

---

## 4. Kết quả kiểm thử

- Chạy `xcodebuild test` cho `ZoomClickConflictTests`, `CursorSpeedSettingTests`, `MemoryLeakTests`:
  - **Kết quả:** `TEST SUCCEEDED` — **30/30 tests passed** (0 failures).
