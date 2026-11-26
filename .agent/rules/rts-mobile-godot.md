---
trigger: always_on
---

# Bộ Luật Kỹ Thuật Cứng: 2D Mobile RTS 1v1 (Godot 4)

Mọi thiết kế, scene (`.tscn`), shader (`.gdshader`) và mã nguồn (`.gd`) trong dự án này **BẮT BUỘC** tuân thủ tuyệt đối các tiêu chuẩn dưới đây nhằm đảm bảo **60 FPS ổn định, mát máy** trên Android tầm trung/giá rẻ (Snapdragon đầu 6 / MediaTek Helio G-series, RAM 4–6GB).

---

## 1. Engine & Renderer (Khóa Cứng)

- **Phiên bản Engine:** Godot 4.x (4.4+), chỉ dùng cú pháp GDScript 4 chuẩn (`@export`, `@onready`, `signal.emit()`, `await`, **100% Static Typing** cho mọi biến, tham số và kiểu trả về).
- **Renderer bắt buộc:** Khóa cứng ở chế độ **`gl_compatibility`** (OpenGL ES 3.0) cho cả Desktop và Mobile:
  - `rendering/renderer/rendering_method = "gl_compatibility"`
  - `rendering/renderer/rendering_method.mobile = "gl_compatibility"`
- **CẤM TUYỆT ĐỐI:** Không dùng `forward_plus`, không dùng tính năng độc quyền Vulkan/RenderingDevice (Compute Shader, SDFGI, Volumetric Fog, `GPUParticles2D` phụ thuộc Vulkan).

---

## 2. Hiệu Năng Đông Quân Trên Máy Yếu (Trần Cứng: 60–70 Lính/Bên — Tối Đa 140 Lính Toàn Map)

- **Giới hạn Quân số & Kích thước Hiển thị:**
  - Khóa trần cứng **60–70 lính mỗi bên (tối đa 140 lính toàn bản đồ)** để nhân vật hiển thị to, sắc nét trên màn hình điện thoại 6 inch và khóa cứng 60 FPS trên GPU giá rẻ.
- **CẤM TUYỆT ĐỐI Physics Node Cho Lính:**
  - **CẤM** dùng `CharacterBody2D`, `RigidBody2D`, `Area2D` hoặc `CollisionShape2D` cho từng con lính hay mũi tên.
  - Toàn bộ tọa độ, vận tốc, bán kính va chạm và tìm mục tiêu phải chạy tập trung qua dữ liệu thuần (`RefCounted`) + lưới không gian **`SpatialHash` O(1)** không cấp phát rác mỗi frame.
- **Điều hướng & Di chuyển (Flow Field + Steering):**
  - Bắt buộc dùng **Flow Field (`64x38`)** có cache theo tiểu đội kết hợp **Steering / Separation** (tách đàn, bám đội hình, tản quân bao vây dựa trên toán học vector tham khảo `_refs/steering-ai`).
  - **CẤM** gọi `AStar2D`, `AStarGrid2D` hoặc `NavigationAgent2D` riêng lẻ liên tục mỗi frame cho từng con lính.
- **Object Pooling bắt buộc:**
  - Toàn bộ hiển thị lính (140 slot), mũi tên parabol, hiệu ứng hạt, vệt chém và số sát thương nảy đều phải lấy từ **Object Pool** khởi tạo sẵn đầu trận. **CẤM** `instantiate()` / `queue_free()` liên tục giữa giao tranh.
- **Particles, Shader & Đồ họa:**
  - Dùng **`CPUParticles2D`** thay `GPUParticles2D`.
  - Dùng **1 Shader 2D Palette Swap** (`canvas_item` tối ưu OpenGL ES 3) để đổi màu giáp 2 phe Xanh/Đỏ + uniform `hit_flash` nháy trắng; bật `y_sort_enabled = true` cho tầng hiển thị lính; bật nén VRAM `ETC2`/`ASTC`.
  - Milestone 1 sử dụng **Stylized Procedural 2D sắc nét** (tách lớp bóng mềm, thân, giáp, vũ khí) có cổng chờ thay bằng SpriteSheet *Tiny Swords* mà không phải sửa logic.
  - Hạn chế chồng `PointLight2D` động; ưu tiên giả lập sáng bằng hòa trộn `Add` (`BLEND_MODE_ADD`).

---

## 3. Hoạt Ảnh Mượt & Game Feel ("Juice")

- **Hoạt ảnh Toán học / Tween có lực:**
  - `Squash & Stretch` nhún nhảy khi chạy, nghiêng thân theo hướng di chuyển, vung vũ khí dứt khoát, giật lùi nhẹ khi bắn.
  - Vệt chém (`Slash Trail`), bụi chân kỵ binh, tia lửa chắn khiên, tên bay cong parabol theo độ cao giả lập `z` và cắm xuống đất mờ dần.
  - Nháy trắng khi trúng đòn (`hit_flash`), nảy số sát thương (to & đổi màu vàng cam khi khắc chế).
  - Rung camera (`add_trauma()`) + phản hồi xúc giác `Input.vibrate_handheld` (`20–35ms`, có cooldown chống spam) + âm thanh tổng hợp tức thì.

---

## 4. Chuẩn Mobile UX & Điều Khiển Cảm Ứng Tinh Gọn

- **Safe Area & Đa tỷ lệ:** Hỗ trợ Safe Area, tỷ lệ `16:9` đến `20:9` (viewport gốc `1280x720`, stretch `canvas_items`, aspect `expand`), vùng chạm nút HUD tối thiểu **`48x48dp`**, overlay phủ màn hình đặt `mouse_filter = MOUSE_FILTER_IGNORE`.
- **Quy chuẩn Điều khiển Cảm ứng (KHÔNG dùng nhấn giữ khoanh vùng Lasso):**
  - **Vuốt 1 ngón vùng trống:** Trượt (Pan) camera mượt.
  - **Chụm/tách 2 ngón:** Thu phóng (Pinch Zoom) camera.
  - **Chọn quân:** Chạm trực tiếp **Cờ Hiệu Tiểu Đội** trên chiến trường hoặc bấm chọn trên **Thanh Thẻ Tiểu Đội** ở đáy màn hình (có nút **Chọn Toàn Quân**).
  - **Ra lệnh nhanh:** Chạm mặt đất = Di chuyển; Chạm vào địch = Tấn công tập trung.
  - **Xếp đội hình:** Kéo vệt từ Cờ Hiệu hoặc kéo tại điểm đích = Tự động xếp đội hình (**Cận chiến Khiên/Giáo đứng hàng trước, Tầm xa Cung đứng hàng sau**).
  - Mọi thao tác chạm lệnh đều phải hiện **vòng sóng phản hồi + âm thanh/rung tức thì** phía Client.

---

## 5. Kiến Trúc 3 Lớp & Khóa Sạch Simulation Cho Headless Server

- **Tách bạch 3 lớp (`Data` -> `Simulation` -> `Visual/Audio/UI`):**
  1. **`src/data/` (`Resource`):** Định nghĩa chỉ số binh chủng (`UnitDef`) và cấu hình `.tres`.
  2. **`src/simulation/` (100% Headless-Pure):** **TUYỆT ĐỐI CẤM** kế thừa hoặc gọi `Node2D`, `CanvasItem`, `Control`, `Sprite2D`, `CharacterBody2D`, `Area2D`, `Tween`, `AudioStreamPlayer`, `Shader` hay `ShaderMaterial`. Chỉ dùng `RefCounted` và kiểu dữ liệu thuần để chạy trực tiếp trên Godot Headless Server.
  3. **`src/visual/`, `src/client/`, `src/ui/`, `src/audio/`:** Đọc trạng thái/sự kiện từ `SimulationWorld`, nội suy mượt 60 FPS, vẽ Procedural 2D / Sprite, xử lý cảm ứng và phát SFX/Haptics.
- **Giới hạn độ dài file:** Mỗi script `.gd` **tối đa `<= 250 dòng`**.

---

## 6. Quy Chuẩn PC-First Testing (Milestone 1 → Milestone 3)

- **Không yêu cầu `mobile-mcp` / ADB cho tới Milestone 4:** Toàn bộ vòng lặp phát triển từ Milestone 1 đến Milestone 3 được cấu hình chạy và kiểm thử trực tiếp bằng bấm `F5` trên PC (`1280x720`, stretch `canvas_items`, aspect `expand`, khóa cứng `gl_compatibility` cho cả Desktop & Mobile).
- **Chống Double Input khi bật `emulate_touch_from_mouse=true`:**
  - Mọi thao tác Chọn Cờ Hiệu, Chạm Lệnh, Kéo Đội Hình và Pan 1 ngón **chỉ xử lý `InputEventScreenTouch` và `InputEventScreenDrag`**.
  - **CẤM** bắt song song chuột trái `InputEventMouseButton` / `InputEventMouseMotion` để tránh bấm 1 lần nhận 2 lệnh.
  - Hỗ trợ **Zoom bằng con lăn chuột** (`MOUSE_BUTTON_WHEEL_UP` / `MOUSE_BUTTON_WHEEL_DOWN`) và **Pan phụ bằng phím `WASD` / Mũi tên** trên PC, giữ nguyên Pinch-to-Zoom 2 ngón trên Mobile.
- **An toàn Haptics đa nền tảng:** Chỉ gọi `Input.vibrate_handheld` khi `OS.get_name()` là `"Android"` hoặc `"iOS"` để không phát sinh cảnh báo/lỗi trên Windows/macOS/Linux.
- **Giả lập Safe Area 20:9 trực tiếp trên PC:** Thanh Debug cung cấp nút bật/tắt khung viền tỷ lệ điện thoại `20:9` kèm vùng đục lỗ camera (Punch-Hole Safe Area) ngay trên cửa sổ PC.
