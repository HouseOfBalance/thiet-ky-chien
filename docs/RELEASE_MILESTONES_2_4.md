# Báo Cáo Hoàn Thiện Milestone 2 → 4 & Xuất Bản APK (`Thiết Kỳ Chiến`)

## 1. Tổng Quan Kiến Trúc & Kỷ Luật Kỹ Thuật
- **Engine & Renderer:** Godot 4.4.1 Stable, khóa cứng `gl_compatibility` (OpenGL ES 3) cho cả Desktop và Mobile (`import_etc2_astc=true`).
- **Thuần Cảm Ứng Mobile 100%:** `emulate_touch_from_mouse=false`, loại bỏ hoàn toàn điều khiển bàn phím (`WASD`/phím mũi tên/con lăn chuột). Toàn bộ thao tác là Pan 1 ngón, Pinch-to-Zoom 2 ngón, Chạm/Kéo đội hình và Menu Tròn Ô Nền (`>= 48x48dp`), Haptics rung vật lý trên Android.
- **Tối Ưu Phần Cứng Giá Rẻ:** Trần cứng **70 lính/phe (140 lính toàn bản đồ)**, **0 Physics Node** (`CharacterBody2D` / `Area2D` / `RigidBody2D` / `GPUParticles2D`), 100% Object Pool định sẵn, 100% Static Typing, **0 file `.gd` vượt quá 250 dòng**.
- **Headless-Pure Simulation:** Tầng `src/simulation/` kế thừa 100% `RefCounted`, chạy chung cho cả Offline 30Hz và Dedicated Server 12Hz.

## 2. Chạy Dedicated Server 12Hz (Milestone 3)
```powershell
Godot_v4.4.1-stable_win64_console.exe --headless --path "C:\Users\hungtv\.gemini\antigravity\scratch\godot-mobile-rts" -- --server --port=9095
```
- Client kết nối qua `ws://<IP-Server>:9095` với Mã Phòng 4 chữ số.
- Chống hack sương mù phía Server (`FogGrid` lọc đơn vị ngoài tầm nhìn/trong bụi cỏ trước khi đóng gói `OP_WORLD_DELTA`).
- Tự động kết nối lại trong 60s khi rớt 4G/Wi-Fi (`OP_RECONNECT -> OP_FULL_SNAPSHOT`).

## 3. Chạy Trọn Bộ Kiểm Thử Headless
```powershell
$g = "C:\Users\hungtv\.gemini\antigravity\scratch\godot-mobile-rts\_refs\bin\Godot_v4.4.1-stable_win64_console.exe"
$p = "C:\Users\hungtv\.gemini\antigravity\scratch\godot-mobile-rts"
& $g --headless --path $p --script res://tests/test_simulation_headless.gd
& $g --headless --path $p --script res://tests/test_flowfield_and_pool.gd
& $g --headless --path $p --script res://tests/test_full_match_m2.gd
& $g --headless --path $p --script res://tests/test_online_headless_m3.gd
```

## 4. Tải APK Về Điện Thoại Qua Mạng Wi-Fi Nội Bộ
```powershell
python -m http.server 8080 --directory "C:\Users\hungtv\.gemini\antigravity\scratch\godot-mobile-rts\build"
```
Mở trình duyệt trên điện thoại cùng Wi-Fi truy cập `http://<IPv4-LAN>:8080/ThietKyChien_debug.apk` để tải và cài đặt trực tiếp.
