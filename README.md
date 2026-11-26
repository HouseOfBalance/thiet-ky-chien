# ⚔️ Thiết Kỳ Chiến (Iron Banner RTS)

**Thiết Kỳ Chiến (`com.ironbanner.rts`)** là tựa game **2D Mobile RTS đấu trí 1v1 Online & Offline** xây dựng trên **Godot 4.4 (`gl_compatibility`)**, lấy cảm hứng từ tinh thần chiến thuật & khắc chế binh chủng của *Age of Empires (Đế Chế)* nhưng tinh gọn hoàn toàn cho màn hình cảm ứng điện thoại (trận đấu 5–10 phút, 60 FPS mát máy trên Android tầm trung/giá rẻ).

## 📲 Tải Ngay Bản Cài Đặt Android (`.apk`)
- **Tải trực tiếp APK mới nhất (v1.1.0 — Hỗ trợ Phát Wi-Fi Hotspot chơi chung 2 điện thoại không cần máy tính!):**  
  👉 **[ThietKyChien_debug.apk (GitHub Release v1.1.0)](https://github.com/HouseOfBalance/thiet-ky-chien/releases/download/v1.1.0/ThietKyChien_debug.apk)**
- **Trang Releases:** https://github.com/HouseOfBalance/thiet-ky-chien/releases

---

## 📡 Cách Chơi Chung 2 Điện Thoại Qua Phát Wi-Fi Hotspot (Không Cần PC / Không Tốn 4G)
1. **Máy 1 (Chủ phòng — người phát mạng):** Bật **Điểm phát sóng di động (Hotspot)** → Mở game → Chọn Tướng → Bấm thẳng **`📡 TẠO PHÒNG (CHỦ)`** (để trống ô IP). Máy 1 tự động dựng Server 12Hz nội bộ và hiện IP Hotspot + Mã Phòng 4 số trên màn hình.
2. **Máy 2 (Bạn bè — bắt Wi-Fi):** Bắt Wi-Fi Hotspot của Máy 1 → Mở game:
   - Game **tự động dò sóng UDP** và điền sẵn IP + Mã Phòng của Máy 1 (hiện dòng xanh *`✓ Đã tìm thấy Phòng Hotspot`*) → Chỉ cần chọn Tướng rồi bấm **`🔑 VÀO PHÒNG (KHÁCH)`**!
   - *(Dự phòng nếu điện thoại chặn quảng bá UDP)*: Nhập dãy số IP hiện trên màn hình Máy 1 (ví dụ `192.168.43.1`, không cần `ws://` hay `:9095`) + Mã Phòng 4 số rồi bấm **`🔑 VÀO PHÒNG (KHÁCH)`**.

---

## ✨ Điểm Nổi Bật
- **100% Thuần Cảm Ứng Mobile:** Vuốt 1 ngón lia bản đồ có quán tính, chụm 2 ngón Pinch-to-Zoom, chạm Cờ Hiệu hoặc Thanh Thẻ Tiểu Đội để chọn quân, kéo vạch đội hình tự động xếp **Cận chiến đứng trước — Tầm xa đứng sau**, chạm Ô Nền mở **Socket Radial Menu (`>= 48x48dp`)**, rung Haptics vật lý trên Android.
- **Kinh Tế "Hồn Đế Chế" & Đột Kích Dân Phu:** 2 tài nguyên (**Lương Thảo** & **Vàng**), mỗi Trại Mỏ tự sinh **3 Dân phu tự động** chạy thu hoạch — Kỵ binh đối phương có thể vòng ra sau chém dân làm tê liệt kinh tế.
- **Lên Đời 3 Cấp (Đời I → II → III) & Huyết Chiến:** Mỗi lần lên Đời chọn **1 trong 2 Học Thuyết** chiến lược; phút `8:30` kích hoạt **Huyết Chiến** (`+50%` sát thương phá nhà, `-50%` sản lượng mỏ) ép giao tranh dứt điểm trước mốc `10:00`.
- **8 Binh Chủng Khắc Chế & 3 Vị Tướng:**
  - *Đời I:* Bộ Khiên (chắn tên `-45%`), Giáo Dài (khắc Kỵ `2.5x`), Cung Thủ.
  - *Đời II:* Kỵ Nhẹ (Charge xung kích & chém dân), Nỏ Thủ (xuyên giáp Khiên), Tu Sĩ Cổ Ngữ (hồi máu & làm chậm).
  - *Đời III:* Thiết Kỵ Nặng (húc văng đội hình), Máy Bắn Đá (công thành tầm xa).
  - *3 Vị Tướng:* **Thống Chế Vaelor**, **Nữ Tướng Lyra**, **Đại Công Tước Aldric** (nội tại riêng + Kỹ năng Chủ động xoay chuyển giao tranh).
- **Địa Hình Chiến Thuật & Sương Mù (`64x38 RG8`):** Tiền đồn **Đồi Cao** (`+20%` tầm bắn, bắn ngược dốc trượt `25%`), **Bụi Cỏ ẩn thân** phục kích, **Đài Cổ Ngữ** trung tâm sinh Vàng.
- **Bot AI 3 Cấp (`Dễ / Thường / Khó`) & Online 1v1 Server-Authoritative 12Hz:** Chống hack Sương Mù trực tiếp trên Server (`FogGrid`) và tự động kết nối lại trong 60s khi rớt mạng 4G/Wi-Fi (`OP_RECONNECT -> OP_FULL_SNAPSHOT`).
- **Kiến Trúc Tối Ưu Máy Yếu:** Trần cứng `70 lính/phe` (`140 toàn bản đồ`), **0 Physics Node** (`CharacterBody2D` / `Area2D`), va chạm `SpatialHash` + tìm đường `FlowField`, 100% Object Pool định sẵn, 100% Static Typing, mọi file `.gd <= 250 dòng`.

---

## 🌐 Chạy Dedicated Server 12Hz
```bash
godot --headless --path . -- --server --port=9095
```
Trên điện thoại vào **Menu Chính → Nhập `ws://<IP-Server>:9095` + Mã Phòng 4 số → Tạo Phòng / Vào Phòng**.

## 🧪 Chạy Kiểm Thử Tự Động Headless
```bash
godot --headless --path . --script res://tests/test_simulation_headless.gd
godot --headless --path . --script res://tests/test_flowfield_and_pool.gd
godot --headless --path . --script res://tests/test_full_match_m2.gd
godot --headless --path . --script res://tests/test_online_headless_m3.gd
```
