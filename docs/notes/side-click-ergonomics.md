# Task Log: Side-Click Touch Zone Ergonomic Upgrades

- **Ngày thực hiện:** 2026-12-11
- **Trạng thái:** Hoàn thành (Done)

---

## 1. Các cải tiến đã triển khai

1. **Hỗ trợ chạm trái/phải khi ngón kia đang đặt nghỉ sẵn (`1 → 2 → 1`):**
   - Trong `Magi/Services/GestureEngine.swift`: theo dõi ngón mới chạm xuống nhanh trong lúc ngón gốc giữ yên trên bề mặt Magic Mouse; khi nhấc ngón chạm lên, tự phân loại vùng trái/phải và bật `didTriggerRestingTap` để lúc nhấc ngón nghỉ ra sau đó không bị bắn nhầm click thừa.
2. **Dịch ranh giới L/R sang `0.56` và lọc vùng đuôi chuột (`y < 0.22`):**
   - `GestureEngine.sideClickRightThresholdX = 0.56` (56% Trái / 44% Phải) giúp giảm bấm nhầm chuột phải khi ngón trỏ đặt hơi sát trục giữa.
   - `GestureEngine.sideClickMinValidY = 0.22` loại trừ chạm nhầm mô bàn tay/đốt ngón ở phần đuôi chuột.
   - Đồng bộ vạch chia L/R theo đúng tỷ lệ `56% / 44%` trong `Magi/Views/TouchVisualizerView.swift`.
3. **Tách riêng `RecognizedGesture.sideClickLeft` & `.sideClickRight`:**
   - Trong `Magi/Models/GestureSettings.swift` và `Magi/Localizable.xcstrings`: tách hẳn khỏi `.tapLeftClick` / `.tapRightClick` để không bị ảnh hưởng khi người dùng gán phím tắt tùy chỉnh cho *Chạm 2 ngón*.
   - Sửa luôn nhánh bounce `twoFingerFrames <= 2` để tôn trọng vùng trái/phải khi đang bật `singleFingerSideClick`.

---

## 2. Tối ưu trải nghiệm (đợt 2)

1. **Double-tap mượt khi ngón kia đặt nghỉ:** giảm cooldown sau resting-finger tap từ `80ms` xuống `20ms` (`GestureEngine.swift`).
2. **Co giãn ngưỡng rung con trỏ (`cursorTravel`) theo tốc độ chuột:** tự mở rộng từ `16pt` (tốc độ ≤ `3.0`) lên tối đa `28pt` (tốc độ `6.0`) để không bị rớt tap khi dùng tốc độ chuột cao.
3. **Tùy chỉnh tỉ lệ đường chia Trái / Phải (`50 / 50`, `56 / 44`, `62 / 38`):** thêm `SideClickSplitPreset` trong `GestureSettings.swift`, bộ chọn nhanh ngay dưới mục *Chạm 1 ngón theo vùng trái/phải* trong `SettingsView.swift`, cập nhật live trên `TouchVisualizerView.swift`.
4. **Giảm độ trễ click:** giảm `usleep` giữa `down` và `up` trong `ActionExecutor.postMouseClick` từ `10ms` xuống `4ms`.

---

## 3. Kết quả kiểm thử

- Bổ sung `testSideClickSupportsRapidRestingDoubleTapCustomSplitAndHighSpeedJitter` trong `MagiTests/ZoomClickConflictTests.swift`.
- Chạy `xcodebuild test` cho `ZoomClickConflictTests`, `GestureActionMappingTests`, `CursorSpeedSettingTests`, `MemoryLeakTests`:
  - **Kết quả:** `TEST SUCCEEDED` — **35/35 tests passed** (0 failures).
