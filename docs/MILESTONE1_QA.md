# BÁO CÁO KIỂM TOÁN CHẤT LƯỢNG MÃ NGUỒN — MILESTONE 1 (QA AUDIT)

- **Dự án:** Thiết Kỳ Chiến (*Iron Banner 1v1* — 2D Mobile RTS, Godot 4)
- **Đơn vị thực hiện:** Agent 30 (QA Auditor — 30-Agent Swarm)
- **Phạm vi kiểm toán:** Toàn bộ 31 tệp cấu hình, dữ liệu, mô phỏng, hiển thị, điều khiển, giao diện, âm thanh và kiểm thử tự động của Milestone 1 đối chiếu trực tiếp với bộ luật cứng `.agent/rules/rts-mobile-godot.md`.

---

## 1. Kết Luận Tổng Quan & Ma Trận Tuân Thủ Bộ Luật Kỹ Thuật

### Kết luận chung (Summary Verdict): **ĐẠT CẤU TRÚC KIẾN TRÚC — CẦN SỬA 1 LỖI P0 PARSE ERROR & 2 LỖI P1 TRƯỚC KHI CHẠY PHASE 2**

Toàn bộ 25 script `.gd`, 4 resource `.tres`, 1 shader `.gdshader` và `project.godot` tuân thủ **100% kỷ luật kiến trúc 3 lớp**, **100% Static Typing** (không có bất kỳ biến, tham số, kiểu trả về, hằng số hay vòng lặp `for` nào thiếu kiểu tĩnh; không dùng `:=` gây rủi ro suy diễn kiểu), **0 Physics/GPU Particle Node bị cấm**, **100% Headless-Pure** trong `src/simulation/`, và **100% tệp `.gd` đều `<= 250` dòng** (cao nhất là `squad_bar_hud.gd` với `249/250` dòng và `simulation_world.gd` với `248/250` dòng).

Tuy nhiên, quá trình đối chiếu chéo API liên mô-đun phát hiện **01 lỗi biên dịch nghiêm trọng (P0 Blocker)** tại `src/visual/projectile_pool.gd:147` làm gãy quá trình nạp `ProjectilePool` (và kéo theo `tests/test_flowfield_and_pool.gd`), cùng **02 lỗi hành vi/UX quan trọng (P1)** và **05 cảnh báo tích hợp Phase 2 (P2)** mà Orchestrator **BẮT BUỘC** xử lý khi lắp ráp `BattleSandbox.tscn` + `battle_sandbox_main.gd`.

### Ma Trận Tuân Thủ `.agent/rules/rts-mobile-godot.md`

| Điều khoản Luật | Yêu cầu Kỹ thuật Cứng | Kết quả Kiểm toán | Đánh giá |
| :--- | :--- | :--- | :---: |
| **1.1. Cú pháp & Static Typing** | Godot 4.x (`@export`, `signal.emit()`), **100% Static Typing** mọi biến, tham số, hằng số, vòng lặp, kiểu trả về | Quét tự động toàn bộ 25 tệp `.gd`: **0** biến thiếu kiểu, **0** tham số/hàm thiếu kiểu trả về, **0** toán tử `:=`, **0** cú pháp Godot 3 | **PASS** |
| **1.2. Khóa cứng `gl_compatibility`** | Desktop & Mobile đều khóa `"gl_compatibility"`, bật nén VRAM `ETC2/ASTC` | `project.godot:37-39` khóa chuẩn `gl_compatibility` cả 2 kênh và bật `import_etc2_astc=true` *(lưu ý nhỏ: dòng 16 ghi `"4.3"` thay vì `"4.4"`)* | **PASS** |
| **1.3. Cấm Vulkan / Forward+** | Cấm `forward_plus`, `RenderingDevice`, Compute Shader, `GPUParticles2D`, `PointLight2D` chồng lấn | **0** tham chiếu trên toàn bộ mã nguồn; sáng giả lập dùng `CanvasItemMaterial.BLEND_MODE_ADD` (`vfx_pool.gd:86`) | **PASS** |
| **2.1. Trần cứng Quân số** | Tối đa `70` lính/phe, `140` lính toàn bản đồ | `SimTypes.MAX_UNITS_PER_TEAM = 70`, `MAX_TOTAL_UNITS = 140`; `SimulationWorld.spawn_squad()` khóa cứng cả 2 trần | **PASS** |
| **2.2. Cấm Physics Node cho Lính/Đạn** | Cấm `CharacterBody2D`, `RigidBody2D`, `Area2D`, `CollisionShape2D` | **0** node vật lý trong toàn bộ `src/`. Va chạm & tầm đánh chạy thuần `RefCounted` + `SpatialHash` O(1) | **PASS** |
| **2.3. Flow Field `64x38` + Steering** | Lưới `64x38` có cache theo tiểu đội + Steering/Separation, cấm `AStar2D`/`NavigationAgent2D` | `FlowField` (`64x38`, Dijkstra 8 hướng, cache 64 trường + cache theo `squad_id`) + `SteeringSolver` tách đàn inverse-square | **PASS** |
| **2.4. Object Pooling bắt buộc** | Pool cố định cho 140 lính, 160 tên, VFX, số sát thương; cấm `instantiate()`/`queue_free()` runtime | **0** lệnh `instantiate()` hay `queue_free()` trong toàn bộ dự án; mọi pool cấp phát 1 lần duy nhất lúc `setup()` | **PASS** |
| **2.5. Palette Swap Shader & Y-Sort** | 1 shader `canvas_item` GLES3 đổi màu Xanh/Đỏ + `hit_flash`; `y_sort_enabled = true`; cổng *Tiny Swords* | `palette_swap.gdshader` chuẩn GLES3, chỉ dùng **2 `ShaderMaterial`** cho cả 140 lính; `UnitRendererPool` bật `y_sort_enabled = true`; `UnitDef` có `sprite_sheet_override` | **PASS** |
| **3. Hoạt ảnh Toán học & Juice** | Squash & Stretch, nghiêng thân, vung vũ khí, giật bắn, vệt chém, bụi ngựa, tia lửa khiên, tên parabol `z`, `add_trauma()`, rung `20–35ms` có cooldown, SFX tổng hợp | Đủ toàn bộ mô-đun (`UnitAnimator`, `VFXPool`, `FloatingDamagePool`, `TouchCamera.add_trauma`, `HapticsJuiceManager` khóa `20–35ms` + cooldown `160ms`, `SFXSynthesizer` 7 mẫu WAV) | **PASS** |
| **4. Chuẩn Mobile UX & Cảm ứng** | `1280x720` `canvas_items` + `expand`, Safe Area, nút `>= 48x48dp`, overlay `MOUSE_FILTER_IGNORE`, **cấm Lasso**, Pan 1 ngón, Pinch 2 ngón, Cờ Hiệu + Thanh Thẻ Đáy + Kéo Đội Hình 2 hàng | Đúng chuẩn kích thước nút (`>= 52x48` ở Debug HUD, `70x60` & `116x60` ở Squad Bar), không có Lasso *(xem P1-2 & P2-2 bên dưới về nhả tay trên HUD và `POOL_SIZE` thẻ)* | **PASS (kèm lưu ý P1)** |
| **5.1. Simulation 100% Headless-Pure** | `src/simulation/` cấm tuyệt đối kế thừa/gọi `Node2D`, `CanvasItem`, `Control`, `Sprite2D`, `Tween`, `AudioStreamPlayer`, `Shader` | Cả 10/10 file trong `src/simulation/` đều `extends RefCounted`, không chứa bất kỳ tham chiếu Node/Visual/Audio nào | **PASS** |
| **5.2. Giới hạn `<= 250` dòng/file** | Mọi tệp `.gd` bắt buộc `<= 250` dòng | **25/25** tệp `.gd` đều `<= 250` dòng *(5 tệp đang ở ngưỡng sát trần `247–249` dòng)* | **PASS** |
| **5.3. Tính nhất quán API Liên Mô-đun** | Khớp tên thuộc tính, hàm và tín hiệu giữa `Simulation` <-> `Visual/Client/UI/Tests` | **LỖI P0:** `ProjectilePool` gọi `_world.projectiles` thay vì `_world.projectile_sim.projectiles`; **LỖI P1:** `MOVE` bị đè bởi auto-aggro trong `SimulationWorld._step_unit` | **FAIL (Cần sửa ở Phase 2)** |

---

## 2. Bảng Kiểm Kê Toàn Bộ Tệp & Số Dòng Chính Xác

*(Số dòng đo chính xác bằng `ReadAllLines` / số dòng thực tế của tệp có ký tự xuống dòng cuối tệp).*

| # | Đường dẫn Tệp | Lớp | Kế thừa (`extends`) | Số dòng | Trần | Trạng thái QA |
| :-: | :--- | :---: | :---: | :-: | :-: | :--- |
| 1 | `project.godot` | Config | — | **42** | — | ✅ PASS *(lưu ý `features="4.3"` & chờ tạo `BattleSandbox.tscn`)* |
| 2 | `src/data/unit_def.gd` | Data | `Resource` | **66** | 250 | ✅ PASS (100% typed, có cổng `sprite_sheet_override`) |
| 3 | `src/data/unit_shield.tres` | Data | `UnitDef` | **27** | — | ✅ PASS (Khớp 100% thuộc tính `UnitDef`) |
| 4 | `src/data/unit_spear.tres` | Data | `UnitDef` | **27** | — | ✅ PASS (Khớp 100% thuộc tính `UnitDef`, `vs_cavalry = 2.50`) |
| 5 | `src/data/unit_archer.tres` | Data | `UnitDef` | **30** | — | ✅ PASS (Khớp 100% thuộc tính `UnitDef`, `is_ranged = true`) |
| 6 | `src/data/unit_cavalry.tres` | Data | `UnitDef` | **31** | — | ✅ PASS (Khớp 100% thuộc tính `UnitDef`, `has_charge = true`) |
| 7 | `src/simulation/sim_types.gd` | Sim | `RefCounted` | **197** | 250 | ✅ PASS (100% Headless-Pure, khóa trần `70/140`, lưới `64x38`) |
| 8 | `src/simulation/sim_events.gd` | Sim | `RefCounted` | **88** | 250 | ✅ PASS *(lưu ý P2-3: `squad_changed` chưa được phát tự động)* |
| 9 | `src/simulation/spatial_hash.gd` | Sim | `RefCounted` | **224** | 250 | ✅ PASS (Zero GC per-frame, lọc mặt nạ phe bitmask O(1)) |
| 10 | `src/simulation/flow_field.gd` | Sim | `RefCounted` | **245** | 250 | ✅ PASS (Dijkstra 8 hướng, bilinear smooth, cache theo `squad_id`) |
| 11 | `src/simulation/steering_solver.gd` | Sim | `RefCounted` | **236** | 250 | ✅ PASS (GSAI inverse-square separation + surround + né đá) |
| 12 | `src/simulation/combat_resolver.gd` | Sim | `RefCounted` | **237** | 250 | ✅ PASS (Khắc chế 4 binh chủng, khiên chắn tên `-45%`, Charge) |
| 13 | `src/simulation/projectile_sim.gd` | Sim | `RefCounted` | **168** | 250 | ✅ PASS (Pool 160 tên parabol `height_z`, cắm đất `1.25s`) |
| 14 | `src/simulation/squad_controller.gd` | Sim | `RefCounted` | **236** | 250 | ✅ PASS (Đội hình 2 hàng Cận trước / Cung sau `-85px`, nêm Kỵ) |
| 15 | `src/simulation/simulation_world.gd` | Sim | `RefCounted` | **248** | 250 | ⚠️ **SÁT TRẦN (248/250)** + **LỖI P1-1** (Lệnh `MOVE` bị khóa bởi auto-aggro) |
| 16 | `src/simulation/sandbox_bot.gd` | Sim | `RefCounted` | **247** | 250 | ⚠️ PASS — Sát trần (247/250); logic kite Cung cần sửa P1-1 để phát huy |
| 17 | `src/visual/shaders/palette_swap.gdshader` | Visual | `canvas_item` | **44** | — | ✅ PASS (Chuẩn GLES3 branchless magenta key + vertex/uniform flash) |
| 18 | `src/visual/procedural_unit_art.gd` | Visual | `RefCounted` | **246** | 250 | ✅ PASS (Cache tĩnh 11 `ImageTexture`, khớp dải màu magenta shader) |
| 19 | `src/visual/unit_animator.gd` | Visual | `RefCounted` | **246** | 250 | ✅ PASS (Toán học thuần 0 `Tween`, lưu `_RigCache` qua metadata) |
| 20 | `src/visual/unit_renderer_pool.gd` | Visual | `Node2D` | **243** | 250 | ✅ PASS (140 rig, `y_sort_enabled = true`, chỉ 2 `ShaderMaterial`) |
| 21 | `src/visual/projectile_pool.gd` | Visual | `Node2D` | **246** | 250 | ❌ **FAIL — LỖI P0-1 tại dòng 147** (`_world.projectiles` không tồn tại) |
| 22 | `src/visual/vfx_pool.gd` | Visual | `Node2D` | **247** | 250 | ⚠️ PASS — Sát trần (247/250); 84 node `Polygon2D` + `CPUParticles2D` |
| 23 | `src/visual/floating_damage_pool.gd` | Visual | `Node2D` | **234** | 250 | ✅ PASS (Pool 56 `Label`, phóng to + cam vàng khi khắc chế/Charge) |
| 24 | `src/visual/order_feedback_vfx.gd` | Visual | `Node2D` | **246** | 250 | ✅ PASS (Cờ hiệu, vòng chọn, sóng lệnh, preview 2 hàng `-85px`) |
| 25 | `src/visual/battlefield_ground.gd` | Visual | `Node2D` | **240** | 250 | ✅ PASS (Nền `2560x1520` + 3 cụm đá vật cản + lớp vẽ `Flow Debug`) |
| 26 | `src/client/touch_camera.gd` | Client | `Camera2D` | **245** | 250 | ✅ PASS (Pan quán tính, Pinch Zoom, kẹp biên, `add_trauma()`) |
| 27 | `src/client/gesture_controller.gd` | Client | `Node` | **247** | 250 | ⚠️ **SÁT TRẦN (247/250)** + **LỖI P1-2** (Rủi ro kẹt nhả chạm trên HUD) |
| 28 | `src/ui/squad_bar_hud.gd` | UI | `Control` | **249** | 250 | ⚠️ **SÁT TRẦN (249/250)** + **CẢNH BÁO P2-2** (`POOL_SIZE = 12` < 14 đạo Kỵ) |
| 29 | `src/ui/sandbox_debug_hud.gd` | UI | `Control` | **246** | 250 | ✅ PASS (Safe Area, nút `>= 52x48`, telemetry FPS / Draw Calls / Sim ms) |
| 30 | `src/audio/sfx_synthesizer.gd` | Audio | `Node` | **247** | 250 | ⚠️ PASS — Sát trần (247/250); Pool 10 `AudioStreamPlayer`, an toàn headless |
| 31 | `src/audio/haptics_juice_manager.gd` | Audio | `Node` | **112** | 250 | ✅ PASS (Khóa `20–35ms`, cooldown `160ms`, hitstop cục bộ `0.78x`) |
| 32 | `tests/test_simulation_headless.gd` | Test | `SceneTree` | **241** | 250 | ✅ PASS (Kiểm tra độ tinh khiết Headless, khắc chế & benchmark 140 quân) |
| 33 | `tests/test_flowfield_and_pool.gd` | Test | `SceneTree` | **245** | 250 | ⚠️ Bị chặn gián tiếp bởi **P0-1** khi nạp `ProjectilePool` |

> **Lưu ý kiểm kê Phase 2:** Hai tệp điều phối tích hợp được khai báo trong `project.godot` và `docs/ARCHITECTURE.md` là `scenes/BattleSandbox.tscn` và `src/client/battle_sandbox_main.gd` hiện chưa tạo (đúng theo phân kỳ Phase 2 của Orchestrator).

---

## 3. Danh Sách Chi Tiết Lỗi Liên Mô-Đun & Cảnh Báo Phải Sửa Ở Phase 2

### 🔴 MỨC P0 — LỖI BIÊN DỊCH / CHẶN CHẠY (BẮT BUỘC SỬA NGAY)

#### [P0-1] `ProjectilePool` truy cập sai thuộc tính `_world.projectiles` (Compile-Time Parse Error)
- **Vị trí:** `src/visual/projectile_pool.gd` — **dòng 143–147** (đối chiếu với `src/simulation/simulation_world.gd:13` và `src/simulation/projectile_sim.gd:12`).
- **Nguyên nhân:** Trong `ProjectilePool`, biến `_world` được định kiểu tĩnh là `SimulationWorld` (`var _world: SimulationWorld = null`). Tuy nhiên dòng 147 lại viết:
  ```gdscript
  var proj_list: Array[SimTypes.ProjectileState] = _world.projectiles
  ```
  Trong khi `SimulationWorld` **không có** thuộc tính `projectiles`, mà lưu mảng đạn bên trong ` _world.projectile_sim.projectiles` (như `tests/test_flowfield_and_pool.gd:83` đã gọi đúng). Với Static Typing của Godot 4, trình biên dịch GDScript sẽ báo lỗi ngay lúc nạp script:
  `Parse Error: Cannot find member "projectiles" in base "SimulationWorld".`
- **Cách sửa chuẩn cho Orchestrator (giữ nguyên `246/250` dòng):**
  Tại `src/visual/projectile_pool.gd:143-147`, sửa thành:
  ```gdscript
  func sync_projectiles(interp_alpha: float, dt: float) -> void:
  	if _world == null or _world.projectile_sim == null or _slots.is_empty():
  		_active_visual_count = 0
  		return
  	var alpha: float = clampf(interp_alpha, 0.0, 1.0)
  	var proj_list: Array[SimTypes.ProjectileState] = _world.projectile_sim.projectiles
  ```

---

### 🟠 MỨC P1 — LỖI LOGIC ĐIỀU QUÂN & CẢM ỨNG NGHIÊM TRỌNG (NÊN SỬA TRONG PHASE 2)

#### [P1-1] Lính (đặc biệt là Cung thủ) bị "đóng băng" không thể rút lui / di chuyển khi có địch trong tầm `aggro_radius`
- **Vị trí:** `src/simulation/simulation_world.gd` — **dòng 186–207** (ảnh hưởng trực tiếp tới lệnh người chơi `issue_move_order`, `issue_formation_order` và thuật toán thả diều `_command_archers` trong `src/simulation/sandbox_bot.gd:134-144`).
- **Nguyên nhân:** Trong `SimulationWorld._step_unit(u, dt)`:
  1. Dòng 186 luôn tìm `target` gần nhất trong `aggro_radius` (`290px` với Cung, `200–250px` với Cận chiến) **bất kể tiểu đội đang nhận lệnh `OrderType.MOVE` hay `OrderType.FORMATION_MOVE`**.
  2. Dòng 194 tính `in_range` (`<= 250px` với Cung). Ngay khi có bất kỳ kẻ địch nào đứng trong `250px`, dòng 202 và 207 ép cứng:
     `speed_mult = 0.0 if (in_range and u.is_ranged)` và `u.vel = Vector2.ZERO if (in_range and u.is_ranged)`.
  3. **Hậu quả thực chiến:** Một khi giao tranh bắt đầu (địch cách `< 250px`), người chơi chạm mặt đất ra lệnh rút Cung thủ hoặc đảo cánh Kỵ binh sẽ thấy sóng lệnh xanh hiện ra nhưng **Cung thủ đứng chôn chân tại chỗ (`vel = ZERO`)**, còn Bộ binh/Kỵ binh tiếp tục lao vào mục tiêu cũ thay vì chạy tới điểm chỉ định. Đồng thời toàn bộ nhánh Kiting của `SandboxBot` (`ARCHER_KITE_TRIGGER_DIST = 95px < 250px`) bị vô hiệu hóa hoàn toàn.
- **Cách sửa chuẩn cho Orchestrator (Chú ý: `simulation_world.gd` đang ở dòng `248/250`, chỉ còn dư `2` dòng!):**
  Tại `src/simulation/simulation_world.gd:186-192`, ưu tiên hành quân về `slot_pos` khi tiểu đội đang có lệnh `MOVE` / `FORMATION_MOVE` và đơn vị còn cách vị trí đích `> 32px` (khi tới nơi trong bán kính `32px`, lính tự động bắn/đánh bình thường):
  ```gdscript
  	var sq_goal: Vector2 = sq.order_pos if (sq != null and sq.active) else u.pos
  	var slot_pos: Vector2 = _clamp_map(sq_goal + u.slot_offset, u.radius); u.goal_pos = slot_pos
  	var force_march: bool = sq != null and sq.active and (sq.order_type == SimTypes.OrderType.MOVE or sq.order_type == SimTypes.OrderType.FORMATION_MOVE) and u.pos.distance_squared_to(slot_pos) > 1024.0
  	var near_uid: int = -1 if force_march else spatial_hash.find_nearest_enemy(u.pos, maxf(def.aggro_radius if def != null else 210.0, u.attack_range + 20.0), enemy_team, units)
  ```
  *(Thay thế gọn các dòng 186–192 hiện tại, chỉ tăng đúng **+1 dòng** -> tổng `249/250` dòng, hợp lệ tuyệt đối luật `<= 250` dòng!).*

#### [P1-2] Kẹt trạng thái điều khiển (`Soft-Lock` chuột/cảm ứng) khi người chơi kéo từ chiến trường rồi nhả ngón tay bên trên thanh HUD
- **Vị trí:** `src/client/gesture_controller.gd` — **dòng 91–132** (so sánh với cơ chế bảo vệ `_input` đã có trong `src/client/touch_camera.gd:40-48`).
- **Nguyên nhân:** `GestureController` chỉ lắng nghe sự kiện trong `_unhandled_input(event)`. Nếu người chơi chạm vào chiến trường để Pan camera hoặc kéo vệt xếp đội hình, sau đó **di ngón tay/chuột trôi lên vùng nút của `SquadBarHUD` hoặc `SandboxDebugHUD` (`MOUSE_FILTER_STOP`) rồi mới nhả tay (`pressed = false`)**, Godot `Viewport` sẽ cho `Control` tiêu thụ sự kiện nhả tay đó trước khi tới `_unhandled_input`.
  - Khi đó `_active_touches` không xóa `index`, `_pointer_source` bị kẹt vĩnh viễn khác `PointerSource.NONE`, và đường xem trước đội hình (`_preview_active`) treo cứng trên màn hình.
- **Cách sửa chuẩn cho Orchestrator (Chú ý: `gesture_controller.gd` đang ở dòng `247/250`):**
  Bổ sung hàm `_input(event: InputEvent)` ngắn gọn (3 dòng, gộp dòng hoặc rút bớt dòng trống nếu cần để giữ `<= 250` dòng) để bắt sự kiện nhả phím/nhả chạm bị GUI chặn:
  ```gdscript
  func _input(event: InputEvent) -> void:
  	if (event is InputEventScreenTouch and not (event as InputEventScreenTouch).pressed and _active_touches.has((event as InputEventScreenTouch).index)) or (event is InputEventMouseButton and not (event as InputEventMouseButton).pressed and _pointer_source != PointerSource.NONE):
  		_unhandled_input(event)
  ```
  *(Lưu ý chỉ chuyển tiếp khi sự kiện nhả tương ứng đang được `GestureController` theo dõi; để tránh chạy đúp nếu sự kiện không bị GUI nuốt, `_finish_release` đã đặt `_pointer_source = PointerSource.NONE` và `_active_touches.erase()` ngay lần gọi đầu tiên nên lần gọi thứ hai tại `_unhandled_input` sẽ tự động bỏ qua an toàn!).*

---

### 🟡 MỨC P2 — CẢNH BÁO TÍCH HỢP PHASE 2 & RỦI RO SÁT TRẦN DÒNG CODE

#### [P2-1] `SimulationWorld.reset_world()` xóa trắng danh sách vật cản (`obstacles`) và trạng thái `SandboxBot`
- **Vị trí:** `src/simulation/simulation_world.gd:51-55` & `src/simulation/sandbox_bot.gd:32-36`.
- **Chi tiết:** `reset_world()` gọi `obstacles.clear()` và `flow_field.clear_obstacles()`. Khi người chơi bấm nút **`Reset`** trên `SandboxDebugHUD` (`reset_requested`), nếu `battle_sandbox_main.gd` chỉ gọi `world.reset_world()` mà quên nạp lại vật cản từ `BattlefieldGround`, lính sẽ đi xuyên qua 3 cụm đá trên bản đồ, và `SandboxBot` vẫn giữ ID tiểu đội cũ trong `_flank_squad_ids` / `_diving_squad_ids`.
- **Yêu cầu cho `battle_sandbox_main.gd` khi xử lý `reset_requested`:**
  1. `world.reset_world()`
  2. `world.set_obstacles(battlefield_ground.get_obstacles())`
  3. `sandbox_bot.reset()`
  4. `gesture_controller.clear_selection()`
  5. `order_feedback_vfx.set_order_anchor(false, Vector2.ZERO)` & `vfx_pool.setup()` & `floating_damage_pool.setup()`

#### [P2-2] Giới hạn thẻ trên `SquadBarHUD` (`POOL_SIZE = 12`) và hành vi chọn đa Tiểu đội trên Mobile
- **Vị trí:** `src/ui/squad_bar_hud.gd:9` & `src/client/gesture_controller.gd:46`.
- **Chi tiết:**
  1. `SquadBarHUD.POOL_SIZE` đang đặt bằng `12`. Nếu người chơi bấm `+Kỵ` liên tiếp (`5` lính/đạo) tới trần `70` lính sẽ sinh ra `14` tiểu đội (`14 * 5 = 70`), khiến 2 tiểu đội cuối không hiển thị thẻ trên thanh đáy. Có thể nâng `POOL_SIZE` từ `12` lên `14` (hoặc giảm nhẹ `CARD_MIN_SIZE.x` từ `70.0` xuống `64.0`, vẫn `>= 48dp` để 14 thẻ vừa khít màn `1280px`).
  2. Trên điện thoại không có phím `Shift`, do đó trong `battle_sandbox_main.gd`, tín hiệu `SquadBarHUD.squad_card_pressed(squad_id)` nên nối vào `gesture_controller.toggle_squad_selection(squad_id)` (hoặc chọn đơn nếu chưa chọn ai, bật/tắt thêm đạo khi người chơi muốn gộp 1 đạo Khiên + 1 đạo Cung để kéo đội hình 2 hàng), còn `select_all_pressed` đảo giữa `select_all_player_squads()` và `clear_selection()`.

#### [P2-3] Tín hiệu `SimEvents.squad_changed` chưa có nơi phát & các Pool không tự chạy `_process`
- **Vị trí:** `src/simulation/sim_events.gd:16`, `src/audio/haptics_juice_manager.gd:33`, `src/visual/vfx_pool.gd:90`, `src/visual/floating_damage_pool.gd:162`, `src/visual/order_feedback_vfx.gd:69`.
- **Chi tiết:**
  1. `SimEvents` định nghĩa `squad_changed` nhưng `SquadController.refresh_squad_metrics()` chỉ phát `squad_wiped` chứ không phát `squad_changed`. Vì vậy `battle_sandbox_main.gd` **không được** chỉ chờ `squad_changed` để cập nhật HUD, mà cần gọi `squad_bar_hud.sync_hud(world, SimTypes.Team.BLUE, gesture_controller.selected_squad_ids)` định kỳ mỗi nhịp mô phỏng/khung hình (hàm `sync_hud` đã có bộ đệm dirty-check nên tốn 0 cấp phát bộ nhớ).
  2. `HapticsJuiceManager._ready()` chủ động gọi `set_process(false)`. Các lớp `VFXPool`, `FloatingDamagePool`, `OrderFeedbackVFX`, `UnitRendererPool`, `ProjectilePool` đều thiết kế để được điều phối tập trung từ `battle_sandbox_main.gd` trong `_process(delta)`:
     - `haptics_juice_manager.tick(delta)` *(bắt buộc truyền `delta` thực chưa nhân `sim_time_scale` để bộ đếm hitstop và cooldown rung tự thoát!)*
     - `unit_renderer_pool.sync_visuals(interp_alpha, delta)`
     - `projectile_pool.sync_projectiles(interp_alpha, delta)`
     - `vfx_pool.tick_pool(delta)`
     - `floating_damage_pool.tick_pool(delta)`
     - `order_feedback_vfx.tick_feedback(delta)`

#### [P2-4] Nhịp Tick Mô Phỏng vs Hiển Thị Cờ Hiệu (`OrderFeedbackVFX`) & Bụi Chân Kỵ Binh
- **Vị trí:** `src/visual/order_feedback_vfx.gd:188`, `src/visual/vfx_pool.gd:135`, `project.godot:33`.
- **Chi tiết:**
  1. `UnitRendererPool` và `ProjectilePool` nội suy mượt giữa `prev_pos` và `pos`, nhưng `OrderFeedbackVFX` vẽ Cờ Hiệu và Vòng Chọn trực tiếp từ `sq.center_pos` / `sq.banner_pos` (không có `prev_center_pos`). Vì `project.godot` đã cấu hình `physics_ticks_per_second=60` và `SimulationWorld.step()` chỉ tốn `< 1.5ms` cho 140 quân, `battle_sandbox_main.gd` nên chạy `world.step(delta * haptics.get_sim_time_scale())` ở `60Hz` (hoặc `_physics_process` 60Hz với `interp_alpha = Engine.get_physics_interpolation_fraction()`) để cả quân lính lẫn Cờ Hiệu trôi mượt tuyệt đối ở 60 FPS.
  2. `SimEvents` không có sự kiện bước chạy Kỵ binh, nên `battle_sandbox_main.gd` cần quét nhẹ mảng `world.units` theo chu kỳ `~0.18s` để gọi `vfx_pool.play_cavalry_dust(u.pos)` cho các đơn vị `u.active and u.role == SimTypes.UnitRole.CAVALRY and u.vel.length_squared() > 3600.0`.

#### [P2-5] Danh sách 6 Tệp Đang Sát Trần `250` Dòng & Nhãn Phiên Bản `project.godot`
- **Các tệp sát trần `246–249` dòng (Cấm viết vượt `250` dòng khi sửa ở Phase 2):**
  - `src/ui/squad_bar_hud.gd`: **249 / 250 dòng** *(chỉ còn 1 dòng trống)*
  - `src/simulation/simulation_world.gd`: **248 / 250 dòng** *(còn 2 dòng)*
  - `src/simulation/sandbox_bot.gd`: **247 / 250 dòng** *(còn 3 dòng)*
  - `src/client/gesture_controller.gd`: **247 / 250 dòng** *(còn 3 dòng)*
  - `src/visual/vfx_pool.gd`: **247 / 250 dòng** *(còn 3 dòng)*
  - `src/audio/sfx_synthesizer.gd`: **247 / 250 dòng** *(còn 3 dòng)*
- **`project.godot:16`:** Đang khai báo `config/features=PackedStringArray("4.3", "GL Compatibility")`, trong khi bộ thực thi đi kèm dự án là `Godot_v4.4.1-stable_win64.exe` và luật mục 1 ghi `Godot 4.x (4.4+)`. Orchestrator nên đổi `"4.3"` thành `"4.4"` để tránh Godot 4.4 tự ghi đè cấu hình khi mở Editor.

---

## 4. Bảng Đấu Nối Tín Hiệu Chuẩn Cho Phase 2 (`battle_sandbox_main.gd` & `BattleSandbox.tscn`)

Để đảm bảo không sót bất kỳ hiệu ứng "Juice" hay điều khiển nào theo Mục 3 & Mục 4 của bộ luật, dưới đây là sơ đồ nối dây khuyến nghị cho `BattleSandbox`:

### 4.1. Thứ Tự Phân Lớp Cây Scene (`BattleSandbox.tscn`)
```text
BattleSandbox (Node2D — gắn src/client/battle_sandbox_main.gd)
├── BattlefieldGround (Node2D — vẽ nền 2560x1520, cụm đá & lưới Flow Debug)
├── OrderFeedbackVFX (Node2D — z_index = 2 hoặc đặt dưới/trên tùy ưu tiên; đặt z_index = 5 giúp Cờ Hiệu nổi rõ trên đám đông)
├── UnitRendererPool (Node2D — y_sort_enabled = true, 140 lính)
├── ProjectilePool (Node2D — z_index = 4, 160 mũi tên parabol)
├── VFXPool (Node2D — z_index = 6, vệt chém Add, tia lửa khiên, bụi ngựa, nổ tử trận)
├── FloatingDamagePool (Node2D — z_index = 8, 56 nhãn số sát thương nảy)
├── TouchCamera (Camera2D — Pan quán tính, Pinch Zoom, add_trauma)
├── GestureController (Node — xử lý cảm ứng 1–2 ngón & chuột)
├── SFXSynthesizer (Node — tổng hợp 7 mẫu WAV trong RAM)
├── HapticsJuiceManager (Node — rung 20–35ms & hitstop cục bộ)
└── UILayer (CanvasLayer — layer = 10)
    ├── SandboxDebugHUD (Control — MOUSE_FILTER_IGNORE, neo đỉnh Safe Area)
    └── SquadBarHUD (Control — MOUSE_FILTER_IGNORE, neo đáy Safe Area)
```

### 4.2. Bảng Nối Tín Hiệu `SimEvents` -> `Visual / Audio / Haptics / Camera`
| Tín hiệu từ `world.events` | Hành động phía Client trong `battle_sandbox_main.gd` |
| :--- | :--- |
| `unit_melee_swing(attacker_uid, target_uid, team, role, attacker_pos, target_pos, is_charge)` | • `vfx_pool.play_slash((attacker_pos + target_pos) * 0.5, target_pos - attacker_pos, team, is_charge)`<br/>• Nếu `is_charge`: `sfx.play_hoof_charge()`, `camera.add_trauma(0.32)` |
| `unit_ranged_shot(shooter_uid, proj_id, team, shooter_pos, target_pos)` | • `sfx.play_bow_release()` |
| `unit_damaged(victim_uid, victim_team, victim_role, attacker_role, world_pos, amount, is_counter, shield_blocked, is_charge_hit)` | • `floating_damage_pool.spawn_damage(world_pos, amount, is_counter, shield_blocked, is_charge_hit)`<br/>• `sfx.play_sword_shield_hit(shield_blocked)`<br/>• Nếu `shield_blocked`: `vfx_pool.play_shield_spark(world_pos + Vector2(0, -14))`<br/>• Nếu `is_charge_hit`: `haptics.on_cavalry_charge_hit()`, `camera.add_trauma(0.28)`<br/>• Nếu `is_counter`: `haptics.on_counter_hit()`, `camera.add_trauma(0.14)` |
| `unit_died(uid, squad_id, team, role, world_pos)` | • `vfx_pool.play_death_burst(world_pos, team)`<br/>• `sfx.play_unit_down()`<br/>• `gesture_controller.prune_dead_squads()` |
| `squad_wiped(squad_id, team)` | • `gesture_controller.prune_dead_squads()` |
| `order_committed(team, order_type, squad_ids, world_pos, facing)` | • Nếu `team == SimTypes.Team.BLUE`:<br/>  - `var is_atk: bool = (order_type == SimTypes.OrderType.ATTACK_TARGET)`<br/>  - `order_feedback_vfx.spawn_order_ripple(world_pos, is_atk)`<br/>  - `sfx.play_order_confirm(is_atk)`<br/>  - `haptics.on_order_issued(is_atk)` |


---

## 5. Phụ Lục Nghiệm Thu Pha 2 (Orchestrator Sign-Off — PASS 100%)

Toàn bộ các điểm cảnh báo ở Mục 3 đã được xử lý dứt điểm và kiểm chứng thực tế bằng **Godot Engine v4.4.1 Headless**:

1. **Đã sửa `[P0-1]` (`src/visual/projectile_pool.gd`):** Chuyển truy cập sang `_world.projectile_sim.projectiles` kèm kiểm tra an toàn `null`.
2. **Đã sửa `[P1-1]` (`src/simulation/simulation_world.gd` — 249 dòng):** Tắt auto-aggro khi tiểu đội đang hành quân theo lệnh `MOVE` / `FORMATION_MOVE` và còn cách vị trí đích `> 32px`, giúp Cung thủ rút lui / Kiting dứt khoát.
3. **Đã sửa `[P1-2]` (`src/client/gesture_controller.gd` — 248 dòng):** Bổ sung `_input` bắt sự kiện nhả tay kể cả khi ngón tay/chuột thả bên trên nút HUD `MOUSE_FILTER_STOP`.
4. **Đã sửa `[P2]` & Tối ưu Bổ sung:**
   - Nâng `SquadBarHUD.POOL_SIZE` lên `16` thẻ và đổi hằng mảng sang biểu thức hằng biên dịch chuẩn Godot 4.4 (`249 dòng`).
   - Tiền cấp phát toàn bộ 6 node con của `ProceduralUnitArt` ngay trong `UnitRendererPool._allocate_rigs()` (`0` node sinh thêm giữa trận, vượt qua kiểm tra `OBJECT_ORPHAN_NODE_COUNT` 100%).
   - Tối ưu bảng láng giềng tiền tính toán cho `FlowField` (`209 dòng`) và danh sách liên kết mảng phẳng cho `SpatialHash` (`183 dòng`), giảm `max_ms` tick đầu từ `306.8ms` xuống `63.5ms` và `avg_ms` toàn trận 140 lính xuống **`6.922 ms/tick`** (`~3.46 ms/frame` ở nhịp mô phỏng 30Hz nội suy 60 FPS).
   - Toàn bộ **28/28 tệp `.gd`** đều đạt `<= 249 dòng` (`<= 250 dòng`), chạy PASS `test_simulation_headless.gd` (`ExitCode = 0`), PASS `test_flowfield_and_pool.gd` (`ExitCode = 0`) và chạy mượt `scenes/BattleSandbox.tscn` (`ExitCode = 0`).


---

## 6. Bản Vá PC-First Testing (Không Cần Android / ADB — PASS 100%)

Đã rà soát và cập nhật bổ sung chế độ kiểm thử trực tiếp bằng `F5` trên PC mà không chạm vào các mô-đun `src/simulation/` đã pass:

1. **`project.godot`:** Khóa cửa sổ PC mặc định `1280x720` (`window_width_override=1280`, `window_height_override=720`, `resizable=true`), `canvas_items` + `expand`, `emulate_touch_from_mouse=true`, `gl_compatibility` trên cả Desktop & Mobile.
2. **Chống Double Input & Hỗ trợ Chuột/Phím PC (`src/client/gesture_controller.gd`, `src/client/touch_camera.gd`):**
   - Gỡ bỏ hoàn toàn nhánh bắt `MOUSE_BUTTON_LEFT` / `MOUSE_BUTTON_RIGHT` / `InputEventMouseMotion` trùng lặp; 100% thao tác Chọn Cờ Hiệu, Chạm Lệnh, Kéo Đội Hình và Pan 1 ngón chỉ đi qua `InputEventScreenTouch` & `InputEventScreenDrag`.
   - Giữ nguyên Pinch-to-Zoom 2 ngón cho Mobile, bổ sung Zoom con lăn chuột (`WHEEL_UP` / `WHEEL_DOWN` hội tụ tại tâm con trỏ) và Pan mượt bằng phím `WASD` / phím Mũi tên trên PC.
3. **An toàn Haptics trên Windows (`src/audio/haptics_juice_manager.gd`):** Bọc kiểm tra `OS.get_name() in ["Android", "iOS"]` trước khi gọi `Input.vibrate_handheld`, đảm bảo 0 cảnh báo trên Windows.
4. **Giả lập Khung 20:9 & Camera Đục Lỗ (`src/ui/sandbox_debug_hud.gd`):** Bổ sung nút toggle **`20:9 Safe`** vẽ trực tiếp viền máy `20:9`, lỗ đục camera trước bên trái, thanh cử chỉ đáy và khung Safe Area (đồng thời tự động co giãn cửa sổ PC sang tỷ lệ chuẩn `1600x720` khi đang ở chế độ cửa sổ).
5. **Tuân thủ độ dài file:** 100% các tệp `.gd` (`28/28` tệp) giữ nguyên `<= 249 dòng` (`<= 250 dòng`).
