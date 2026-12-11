# Changelog

## v0.0.1-beta.1 (2026-12-11)

Bản phát hành Beta đầu tiên của **Magi** — ứng dụng Menu Bar mở rộng cử chỉ đa điểm và tốc độ con trỏ cho **Apple Magic Mouse** trên macOS (Apple Silicon `arm64`).

### Tính năng chính
- **Ứng dụng Menu Bar gọn nhẹ (`LSUIElement`)**: Bật/tắt nhanh từng nhóm cử chỉ, hiển thị trạng thái kết nối & pin Magic Mouse.
- **Chạm & Kéo (Tap & Drag)**:
  - Chạm 1 ngón → Nhấp trái (hỗ trợ Double/Triple Click chuẩn macOS và tự chặn Smart Zoom gây nhầm khi double-tap).
  - Chạm 1 ngón theo vùng Trái / Phải với tỉ lệ chia tùy chỉnh (`50/50`, `56/44`, `62/38`) và hỗ trợ chạm khi ngón kia đang đặt nghỉ.
  - Chạm 2 ngón → Nhấp phải (chống quệt nhầm ngón thứ 2).
  - Giữ 2 ngón → Kéo chuột trái (chặn cuộn trang 2 ngón khi đang kéo và tự nhả nút an toàn khi mất kết nối chuột).
- **Nhấp giữa (Middle Click)**: Chạm 3 ngón, bấm vật lý 3 ngón (hỗ trợ giữ kéo), hoặc bấm 1 ngón tại dải trung tâm.
- **Vuốt & Chụm/Mở nhiều ngón**: Vuốt 2 ngón Back/Forward, Vuốt 3 ngón chuyển Desktop / Mission Control / App Exposé, Pinch 2–3 ngón (Zoom, Launchpad, Hiện Desktop).
- **Gán hành động & Phím tắt tùy chỉnh**: Đổi hành động hoặc ghi phím tắt riêng cho từng cử chỉ.
- **Tốc độ con trỏ riêng cho Magic Mouse**: Hỗ trợ vượt mốc `3.0` của macOS (tối đa `6.0`), tự khôi phục khi dùng chuột khác hoặc thoát Magi.
- **Bề mặt cảm ứng trực tiếp & Chẩn đoán RAM**: Mô phỏng trực tiếp vị trí ngón tay và cử chỉ khi rê chuột; tích hợp `ResourceMonitor` theo dõi `phys_footprint` và xuất báo cáo chẩn đoán trong tab **Hệ thống**.

### Yêu cầu hệ thống
- Mac sử dụng chip **Apple Silicon (`arm64`)**, **macOS 15.0** trở lên.
- Quyền **Trợ năng (Accessibility)** trong *System Settings → Privacy & Security → Accessibility*.

### Hướng dẫn cài đặt bản Beta (Ad-hoc)
1. Mở tệp `Magi-0.0.1-beta.1-arm64.dmg` và kéo **Magi** vào thư mục **Applications**.
2. Vì đây là bản Beta ký nội bộ (chưa Notarize qua Apple Developer ID), nếu macOS báo không thể mở ứng dụng, chạy lệnh sau trong Terminal:
   ```bash
   xattr -cr /Applications/Magi.app
   ```
3. Mở **Magi** và cấp quyền **Accessibility** khi được yêu cầu.
4. Nếu gặp lỗi hoặc RAM tăng bất thường, mở **Cài đặt → Hệ thống → Sao chép báo cáo chẩn đoán** để gửi phản hồi.
