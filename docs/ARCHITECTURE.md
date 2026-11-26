# TÀI LIỆU KIẾN TRÚC KỸ THUẬT & MULTIPLAYER (ARCHITECTURE)
## Dự Án: **THIẾT KỲ CHIẾN (Codename: Iron Banner 1v1)**
- **Engine:** Godot 4.x (4.4+ khuyến nghị) — Khóa cứng Renderer `gl_compatibility` (OpenGL ES 3)
- **Ngôn ngữ:** GDScript 4 (100% Static Typing, mỗi script `<= 250 dòng`)
- **Mục tiêu Phần cứng:** Android tầm trung/giá rẻ (Snapdragon 6-series / Helio G85–G99, RAM 4–6GB) đạt **60 FPS ổn định, mát máy, tiêu thụ < 2.5 MB lưu lượng 4G mỗi trận**.

---

## 1. Kiến Trúc Tổng Thể 3 Lớp Tách Bạch (3-Layer Clean RTS Architecture)

Để vừa đạt 60 FPS trên điện thoại yếu, vừa chạy chung logic giữa **Đấu với Bot Offline** và **Online 1v1 Server-Authoritative**, toàn bộ mã nguồn được chia thành 3 tầng phụ thuộc **một chiều nghiêm ngặt**:

```mermaid
flowchart TD
    subgraph DATA["1. LỚP DATA (Bất biến - Resource .tres / JSON)"]
        D1["UnitDef / SquadDef"]
        D2["BuildingDef / AgeTechDef"]
        D3["CommanderDef & CounterMatrix"]
    end

    subgraph SIM["2. LỚP SIMULATION LOGIC (Thuần GDScript - Headless Ready @ 12Hz)"]
        S1["MatchSimulation (Fixed Tick 83.3ms)"]
        S2["FlowFieldGrid & SpatialHash2D"]
        S3["SquadBrain & GSAI-Style Steering"]
        S4["EconomySystem, CombatResolver & FogGrid"]
    end

    subgraph VIS["3. LỚP VISUAL, AUDIO & INPUT (Client 60 FPS - Node2D / Control)"]
        V1["SnapshotInterpolator (12Hz -> 60 FPS)"]
        V2["VisualUnitPool, ProjectilePool & VFXPool"]
        V3["PaletteSwap Shader & Procedural Tween Juice"]
        V4["TouchGestureController & SafeArea HUD"]
    end

    DATA --> SIM
    DATA --> VIS
    SIM -->|"State Snapshots & Combat Events"| VIS
    VIS -->|"Player Command Intents (Move, Build, Cast)"| SIM
```

### Nguyên tắc Vàng (Khóa Sạch Simulation Cho Headless Server):
- **Lớp `src/simulation/` hoàn toàn mù đồ họa & Cấm tuyệt đối Physics Node:** Mọi file trong `src/simulation/` **tuyệt đối không** kế thừa hoặc gọi `Node2D`, `Sprite2D`, `CharacterBody2D`, `Area2D`, `Tween`, `AudioStreamPlayer`, `Shader` hay bất kỳ node hiển thị/vật lý nào. Toàn bộ trạng thái lính, tiểu đội và mũi tên vận hành bằng lớp dữ liệu thuần (`RefCounted`) kết hợp `SpatialHash` O(1).
- Nhờ đó, cùng một `SimulationWorld` chạy trực tiếp trong máy người chơi khi đánh **Battle Sandbox / Vs Bot** (độ trễ `0ms`), và chạy nguyên bản trên tiến trình **Dedicated Server (`godot --headless`)** khi đánh **Online 1v1**!

---

## 2. Kiến Trúc Đám Đông 60 FPS Trên Máy Yếu (Trần 140 Lính + Flow Field + Steering + Pooling)

### 2.1. Điều Hướng Kết Hợp: Flow Field (Vĩ mô) + GSAI Steering (Vi mô) — 0 Physics Nodes
Khóa trần cứng **60–70 lính mỗi bên (tối đa 140 lính toàn bản đồ)** để nhân vật hiển thị to rõ trên màn 6 inch, đồng thời cấm hoàn toàn `CharacterBody2D` / `Area2D` cho từng lính:

1. **Lưới Flow Field Toàn Cục (`64 x 38` ô, hỗ trợ né vật cản & cache theo từng tiểu đội):**
   - Chỉ tính toán lại thuật toán BFS/Dijkstra (`Integration Field` -> `Flow Vector Field`) khi tiểu đội đổi ô đích hoặc địa hình thay đổi, có bộ nhớ đệm (cache) theo ô đích để nhiều tiểu đội tái sử dụng tức thì.
2. **Local Steering & Separation (Kế thừa triết lý `_refs/steering-ai` sang Godot 4 `RefCounted`):**
   - Mỗi cá nhân lính là một đối tượng `UnitState` (`RefCounted`) gọn nhẹ.
   - Vận tốc mỗi tick kết hợp hướng Flow Field, lực bám ô đội hình (`Formation Slot` — Cận chiến hàng trước, Tầm xa hàng sau), lực tách đàn (`Separation`) và lực tản quân bao vây mục tiêu (`Surround`).
   - **Spatial Hash Grid (`SpatialHash` O(1)):** Tra cứu đồng minh/kẻ địch trong bán kính cực nhanh mà không cấp phát rác bộ nhớ mỗi frame.

### 2.2. Quản Lý Bộ Nhớ & Đồ Họa `gl_compatibility` (Milestone 1 Scope)
- **Object Pool Tiền Khởi Tạo:** Cấp phát sẵn đầu trận **140 slot lính (`UnitRendererPool` bật `Y-Sort`)**, **Pool mũi tên bay cong parabol theo độ cao giả lập `z` (`ProjectilePool`)**, **Pool hạt `CPUParticles2D` (`VFXPool`)** và **Pool số sát thương nảy (`FloatingDamagePool`)**.
- **Stylized Procedural 2D + Palette Swap Shader:** Dựng hình học/texture 2D tách lớp sắc nét cho **4 binh chủng cốt lõi (Khiên, Giáo, Cung, Kỵ)** gắn chung `palette_swap.gdshader` (đổi màu Xanh/Đỏ + uniform `hit_flash`), thiết kế sẵn cổng gắn SpriteSheet *Tiny Swords* về sau.
- **Điều khiển Cảm ứng Tinh gọn:** Vuốt 1 ngón vùng trống = Pan camera; 2 ngón = Pinch Zoom; chạm Cờ Hiệu hoặc Thanh Thẻ Tiểu Đội đáy màn hình (`>= 48x48dp`, có nút Chọn Toàn Quân) để chọn; chạm đất/địch để điều động; kéo từ Cờ Hiệu hoặc điểm đích để xếp đội hình (không dùng nhấn giữ Lasso).
- **Âm thanh Tổng hợp (`AudioStreamWAV` procedural):** Tự sinh sóng âm kiếm chạm khiên, dây cung, vó ngựa, bấm lệnh ngay trong RAM, kết hợp `Input.vibrate_handheld` (`20–35ms` có cooldown).

---

## 3. Kiến Trúc Online 1v1: Server-Authoritative Theo Tiểu Đội

### 3.1. Tại sao không dùng Deterministic Lockstep trên Mobile?
- Điện thoại Android phân mảnh chip cực mạnh (Snapdragon Adreno vs MediaTek Mali vs Exynos), phép tính dấu phẩy động (`float`, `sin/cos`, thứ tự duyệt hash) rất dễ lệch 1 bit gây **Desync hỏng cả trận đấu**.
- Mạng di động 4G/5G thường xuyên rớt gói ngắn hoặc đổi trạm phát sóng. Lockstep buộc máy rớt mạng phải tải lại và tua nhanh hàng ngàn frame lịch sử gây treo máy nóng ran.
- **Giải pháp tối ưu nhất:** **Squad-Level Server-Authoritative @ 12Hz (83.3ms/tick) + Client Interpolation @ 60 FPS**.
  - Cả bản đồ 1v1 tối đa chỉ có `~28 Tiểu đội` + `2 Tướng` + `~16 Công trình`.
  - Đồng bộ trạng thái nén theo Tiểu đội chỉ tốn **`1.8 – 3.5 KB/giây`** (`~1.5 MB` cho toàn bộ trận đấu 7 phút!), **miễn nhiễm 100% lỗi Desync**, chống gian lận tuyệt đối và hỗ trợ **Reconnect tức thì dưới 0.3 giây** bằng 1 gói Snapshot duy nhất!

### 3.2. So Sánh & Chốt Giải Pháp Server Cho 1 Dev + AI

| Tiêu chí | Phương án A: **Godot 4 Headless Dedicated Server** *(Đề xuất Chốt)* | Phương án B: **Node.js + Colyseus (TypeScript)** |
| :--- | :--- | :--- |
| **Chia sẻ code Simulation (DRY)** | **100% Dùng chung mã GDScript!** Flow Field, ma trận khắc chế, tầm đồi cao, AI lính viết **1 lần duy nhất** chạy cho cả Offline Bot lẫn Server Online. | Phải viết lại (hoặc đồng bộ thủ công) toàn bộ toán học 2D, Flow Field, bảng chỉ số bằng TypeScript -> gấp đôi khối lượng code & bug lệch logic. |
| **Tốc độ phát triển cho 1 Dev + AI** | **Rất nhanh.** Test ngay trong cùng 1 repo Godot; mở 1 cửa sổ `--headless --server` và 2 cửa sổ Client debug trực tiếp qua `godot-mcp`. | Phải duy trì 2 hệ build, 2 bộ schema, cấu hình đồng bộ kiểu dữ liệu giữa TS và GDScript. |
| **Tài nguyên VPS & Chi phí vận hành** | ~`45–65 MB RAM` cho 1 tiến trình quản lý nhiều phòng trận (`MatchSimulation` độc lập trên từng `Sub-instance` thuần dữ liệu); 1 VPS Linux \$5–\$10/tháng gánh tốt hàng chục trận đồng thời. | Nhẹ RAM (~`40 MB`), hệ sinh thái web tốt cho Lobby lớn hàng vạn người, nhưng dư thừa ở giai đoạn MVP/Beta 1v1. |
| **Giao thức trên mạng 4G Mobile** | Dùng **`WebSocketMultiplayerPeer` / Raw WebSocket Binary** (đi xuyên tường lửa/NAT 4G ổn định hơn UDP thô ở một số nhà mạng di động, độ trễ 12Hz hoàn toàn mượt). | Dùng WebSocket (`@colyseus/ws-transport`). |

> **QUYẾT ĐỊNH KIẾN TRÚC (CHỐT):** Chọn **Godot 4 Headless Dedicated Server chạy qua WebSocket (Binary/MsgPack hoặc `var_to_bytes` tối giản có kiểm tra schema)** làm giải pháp chính thức. Toàn bộ hàng đợi tìm trận 1v1 (Quick Match + Mã Phòng 4 chữ số `Room Code`) và cơ chế tự kết nối lại (`Reconnect Token`) nằm gọn trong gói `src/network/` dưới 600 dòng code tổng cộng.

### 3.3. Luồng Đồng Bộ Mạng, Nội Suy 60 FPS & Khôi Phục Rớt Mạng

```mermaid
sequenceDiagram
    participant C1 as Client Phe 1 (60 FPS)
    participant SV as Godot Headless Server (12Hz Tick)
    participant C2 as Client Phe 2 (60 FPS)

    C1->>C1: Chạm kéo đội hình -> Hiện cờ đích & SFX ngay (0ms UX)
    C1->>SV: C2S_PlayerCommand (seq=42, MOVE_SQUADS [1,2])
    Note over SV: Tick #108: Kiểm tra hợp lệ,<br/>cập nhật FlowField & bước tiến 83.3ms
    SV-->>C1: S2C_WorldDelta (tick=108, ack_seq=42, squads_delta, events)
    SV-->>C2: S2C_WorldDelta (tick=108, squads_delta [lọc qua FogOfWar!], events)
    Note over C1,C2: Đệm nội suy 100ms (~1.2 tick):<br/>Lerp tâm Tiểu đội + diễn hoạt lính mượt 60 FPS
    Note over C1,SV: --- Giả sử Client 1 đi vào thang máy mất 4G 5 giây ---
    C1->>SV: C2S_Reconnect (match_id, reconnect_token, last_tick=108)
    SV-->>C1: S2C_FullSnapshot (tick=168, toàn bộ Kinh tế + Tiểu đội + Fog)
    C1->>C1: Đồng bộ lại toàn cảnh trong 1 frame (< 200ms) & chơi tiếp!
```

> **Bảo mật Chống Hack Map (Server-Side Fog Filtering):** Server biết chính xác `FogGrid` của từng phe nên **chỉ gửi tọa độ các Tiểu đội địch đang nằm trong vùng nhìn thấy** của người chơi đó trong gói `S2C_WorldDelta`! Đối phương dù can thiệp gói tin cũng không thể làm hack sáng bản đồ.

### 3.4. Cấu Trúc Gói Tin Mẫu (Packet Schemas)
Khi truyền thực tế trên đường truyền sẽ đóng gói mảng số nguyên (`PackedByteArray` / tọa độ lượng tử hóa kiểu `int16` để giảm 65% dung lượng), dưới đây là cấu trúc logic tương đương để duyệt thiết kế:

#### 1) Gói Lệnh Người Chơi (`C2S_PlayerCommand` — ~24 đến 48 bytes)
```json
{
  "t": "CMD",
  "seq": 42,
  "client_tick": 107,
  "op": "FORMATION_MOVE",
  "squad_ids": [1, 3, 4],
  "target_x": 1480,
  "target_y": 820,
  "facing_deg": 15,
  "force_retreat": false
}
```
*(Các mã `op` hợp lệ: `"FORMATION_MOVE"`, `"FOCUS_TARGET"`, `"BUILD_SOCKET"`, `"TRAIN_SQUAD"`, `"AGE_UP"`, `"CAST_COMMANDER_SKILL"`, `"REINFORCE_SQUAD"`).*

#### 2) Gói Cập Nhật Trạng Thái Theo Tick (`S2C_WorldDelta` @ 12Hz — ~140 đến 280 bytes/gói)
```json
{
  "t": "DELTA",
  "tick": 108,
  "ack_seq": 42,
  "econ": { "rations": 245, "gold": 130, "age": 2, "pop_used": 6, "pop_max": 10 },
  "squads": [
    {
      "id": 1,
      "owner": 1,
      "cx": 1210,
      "cy": 805,
      "vx": 78,
      "vy": 12,
      "state": 2,
      "alive_mask": 255,
      "hp_pct": 92,
      "target_id": 14
    }
  ],
  "events": [
    { "ev": "VOLLEY", "from_sq": 3, "to_sq": 14, "count": 6, "elev_bonus": true },
    { "ev": "SKILL", "cmd_id": "vaelor_charge", "x": 1200, "y": 800 }
  ]
}
```
*(Chú thích tối ưu bit: `alive_mask` là 1 số nguyên `uint16` biểu diễn bit sống/chết của tối đa 10 lính trong đạo, kết hợp `hp_pct` tổng để vừa hiển thị đúng từng con lính ngã xuống vừa tốn đúng 3 bytes!).*

#### 3) Gói Tự Kết Nối Lại & Toàn Cảnh (`C2S_Reconnect` & `S2C_FullSnapshot`)
```json
{
  "t": "RECONNECT",
  "match_id": "RM-8492",
  "player_token": "9f82c1d4e7a0...",
  "last_tick": 108
}
```
-> Server xác thực `player_token` (giữ ghế tối đa `60 giây` khi mất kết nối; trong lúc rớt mạng quân của người chơi tự chuyển sang chế độ *Tự Vệ Tại Chỗ* thông minh thay vì đứng im chịu trận) và trả về `S2C_FullSnapshot` (~`1.8 KB`) chứa toàn bộ danh sách Công trình, Tiểu đội, Kinh tế, Thời gian hồi chiêu Tướng và mặt nạ Đã Khám Phá của Sương Mù.

---

## 4. Cấu Trúc Thư Mục Dự Án Godot 4 Chuẩn Chỉnh

Tuân thủ nghiêm ngặt quy tắc **mỗi script `<= 250 dòng`** và tách 3 lớp rõ ràng:

```text
godot-mobile-rts/
├── .agent/
│   ├── rules/rts-mobile-godot.md          # Bộ luật kỹ thuật cứng (Always-on)
│   └── skills/                            # Bộ 3 skill Godot 4 chuẩn từ godot-mcp
├── docs/
│   ├── GDD.md                             # Tài liệu thiết kế game (đã chốt 4 chỉnh sửa)
│   ├── ARCHITECTURE.md                    # Tài liệu kiến trúc & mạng
│   ├── MCP_SETUP.md                       # Hướng dẫn gắn godot-mcp & mobile-mcp
│   └── MILESTONE1_QA.md                   # Báo cáo kiểm toán chất lượng mã nguồn (Agent 30)
├── project.godot                          # Khóa gl_compatibility, 1280x720 canvas_items/expand
├── scenes/
│   └── BattleSandbox.tscn                 # Scene chính tích hợp Milestone 1
├── src/
│   ├── data/                              # LỚP 1: DATA RESOURCES (.gd / .tres)
│   │   ├── unit_def.gd                    # Hợp đồng Resource chỉ số & hệ số khắc chế
│   │   ├── unit_shield.tres               # Bộ binh Khiên (8 lính/đạo, giảm 45% DMG tên)
│   │   ├── unit_spear.tres                # Giáo binh Dài (10 lính/đạo, x2.5 DMG Kỵ)
│   │   ├── unit_archer.tres               # Cung thủ Trường cung (8 lính/đạo, bắn parabol)
│   │   └── unit_cavalry.tres              # Kỵ binh Đột kích (5 lính/đạo, húc Charge)
│   ├── simulation/                        # LỚP 2: SIMULATION THUẦN (100% Không Node2D/Physics)
│   │   ├── sim_types.gd                   # Hợp đồng Enum & Struct (UnitState, SquadState, ProjectileState)
│   │   ├── sim_events.gd                  # Hợp đồng Event Bus thuần giữa Simulation & Client
│   │   ├── spatial_hash.gd                # Lưới không gian O(1) không cấp phát rác
│   │   ├── flow_field.gd                  # Lưới tìm đường 64x38 né vật cản + cache theo tiểu đội
│   │   ├── steering_solver.gd             # Tách đàn, bám đội hình & tản quân bao vây
│   │   ├── combat_resolver.gd             # Sát thương, khắc chế 4 binh chủng, giảm tên & Charge
│   │   ├── projectile_sim.gd              # Mô phỏng tên bay parabol có độ cao z thuần dữ liệu
│   │   ├── squad_controller.gd            # Quản lý tiểu đội & xếp đội hình (Cận trước, Xa sau)
│   │   ├── simulation_world.gd            # Bộ máy trung tâm step(dt) quản lý tối đa 140 lính + đạn
│   │   └── sandbox_bot.gd                 # AI phe Đỏ tự áp sát & Kỵ binh tạt sườn Cung thủ
│   ├── visual/                            # LỚP 3A: HIỂN THỊ 2D CÁCH ĐIỆU, SHADER & POOLING
│   │   ├── shaders/palette_swap.gdshader  # Đổi màu giáp Xanh/Đỏ + hit_flash (OpenGL ES 3)
│   │   ├── procedural_unit_art.gd         # Bộ dựng hình 2D tách lớp sắc nét (cổng chờ Tiny Swords)
│   │   ├── unit_animator.gd               # Squash & Stretch, nghiêng thân, vung vũ khí, giật bắn
│   │   ├── unit_renderer_pool.gd          # Object Pool 140 lính Y-Sort + nội suy mượt 60 FPS
│   │   ├── projectile_pool.gd             # Object Pool tên cong theo z + vệt gió + cắm đất mờ dần
│   │   ├── vfx_pool.gd                    # CPUParticles2D cho Slash Trail, bụi ngựa, tia lửa khiên
│   │   ├── floating_damage_pool.gd        # Số sát thương nảy (to + cam vàng khi khắc chế)
│   │   ├── order_feedback_vfx.gd          # Cờ Hiệu tiểu đội, vòng sóng lệnh & đường xem trước đội hình
│   │   └── battlefield_ground.gd          # Nền 2D Top-Down 3/4 + cụm đá vật cản test Flow Field
│   ├── client/                            # LỚP 3B: ĐIỀU KHIỂN CẢM ỨNG & LẮP RÁP CLIENT
│   │   ├── touch_camera.gd                # Pan 1 ngón, Pinch Zoom 2 ngón, khóa biên & add_trauma()
│   │   ├── gesture_controller.gd          # Chạm Cờ Hiệu, chạm mục tiêu, kéo vệt xếp đội hình
│   │   └── battle_sandbox_main.gd         # Điều phối tích hợp toàn bộ Battle Sandbox
│   ├── ui/                                # LỚP 3C: MOBILE HUD (Safe Area, >= 48x48dp)
│   │   ├── squad_bar_hud.gd               # Thanh Thẻ Tiểu Đội đáy màn hình + nút Chọn Toàn Quân
│   │   └── sandbox_debug_hud.gd           # FPS, Draw Calls, Spawn nhanh 2 phe, Reset, Debug FlowField
│   └── audio/                             # LỚP 3D: PROCEDURAL AUDIO & HAPTICS
│       ├── sfx_synthesizer.gd             # Sinh AudioStreamWAV trong RAM (kiếm, cung, vó ngựa, lệnh)
│       └── haptics_juice_manager.gd       # Rung 20-35ms có cooldown + Hitstop nhẹ cục bộ
└── tests/                                 # KIỂM THỬ TỰ ĐỘNG HEADLESS
    ├── test_simulation_headless.gd        # Kiểm tra không dính Node đồ họa, khắc chế & benchmark 140 lính
    └── test_flowfield_and_pool.gd         # Kiểm tra Flow Field vượt vật cản & Object Pool không rò rỉ
```

---

## 5. Lộ Trình Phát Triển 4 Milestone (Khả Thi Cho 1 Dev + AI)

### Milestone 1: Core Tech & Crowd Combat Sandbox (Kiểm Chứng 60 FPS Đông Quân)
- **Mục tiêu:** Chứng minh nền tảng kỹ thuật chạy mượt **240–300 lính giao tranh @ 60 FPS ổn định** với Renderer `gl_compatibility` trước khi viết kinh tế phức tạp.
- **Hạng mục thực hiện:**
  1. Khởi tạo `project.godot` chuẩn Mobile (`gl_compatibility`, nén VRAM `ETC2/ASTC`, cấu hình Stretch `canvas_items` + `expand`), cài `godot_mcp` addon.
  2. Tích hợp gói asset CC0 *Tiny Swords* + viết `team_palette_swap.gdshader` đổi màu 2 phe.
  3. Xây dựng `FlowFieldGrid`, `SpatialHash2D`, `SteeringSolver` và `ObjectPoolManager` (Lính + Mũi tên + `CPUParticles2D` + Hit Flash/Tween Squash & Stretch).
  4. Làm bộ điều khiển cảm ứng `TouchGestureInput` (Tap, Lasso, Kéo vẽ hàng đội hình) + `CameraRig2D`.
  5. Tạo màn **Battle Sandbox** có nút bấm sinh nhanh 15 Tiểu đội mỗi bên lao vào nhau để đo FPS, Draw Calls và cảm giác đánh ("Juice").

### Milestone 2: Full Gameplay Loop, Địa Hình Đấu Trí & Bot AI Khắc Chế (Chơi Thử Hoàn Chỉnh Offline)
- **Mục tiêu:** Hoàn thiện trọn vẹn 1 ván đấu 5–10 phút đúng chất Đế Chế Thu Gọn, chơi cuốn hút một mình với Máy.
- **Hạng mục thực hiện:**
  1. Dựng bản đồ đối xứng 1v1 chuẩn (`2880 x 1680`) gồm Thành Chính, 6 Ô Nền Radial Menu, Mỏ Lương Thảo/Vàng + Dân phu tự động (bị cướp được), Đồi Cao 2 tầng, Bụi Cỏ ẩn thân và Đài Cổ Ngữ trung tâm.
  2. Triển khai đủ **8 Binh chủng** (kèm ma trận khắc chế), hệ thống **Lên Đời 3 cấp + Học thuyết đột biến**, **3 Vị Tướng** với kỹ năng lật kèo và **Fog of War `64x38`**.
  3. Lập trình **`BotBrain` (Utility + State AI)** 3 độ khó: biết mở mỏ, đọc tỷ lệ binh chủng của người chơi để đẻ quân khắc chế và mang Kỵ binh đi chém dân.
  4. Hoàn thiện luồng thắng/thua, cơ chế Huyết Chiến phút `8:30` và màn hình Thống kê sau trận (Biểu đồ Kinh tế & Quân sự kiểu AOE).

### Milestone 3: Online 1v1 Server-Authoritative & Tự Kết Nối Lại Trên 4G
- **Mục tiêu:** Đánh 1v1 thời gian thực mượt mà giữa 2 điện thoại qua mạng Wi-Fi / 4G, không Desync, rớt mạng vào lại chơi tiếp ngay.
- **Hạng mục thực hiện:**
  1. Viết `DedicatedServerMain` & `RoomManager` (hỗ trợ cả **Ghép Trận Nhanh 1v1** và **Tạo/Nhập Mã Phòng 4 Số** để dễ rủ bạn test ngay).
  2. Xây dựng `PacketCodec` nén Delta 12Hz + lọc Fog of War phía Server chống hack map.
  3. Lập trình `SnapshotInterpolator` phía Client (nội suy mượt 60 FPS với bộ đệm 100ms) + phản hồi lệnh tức thì (`Command Feedback`).
  4. Kiểm thử kịch bản rút mạng 4G 5–15 giây rồi tự động gửi `C2S_Reconnect` nhận `S2C_FullSnapshot` khôi phục trận đấu.

### Milestone 4: Mobile Polish, Đánh Bóng Hoạt Ảnh & Tối Ưu Thiết Bị Giá Rẻ
- **Mục tiêu:** Đạt chất lượng phát hành thương mại/beta trên điện thoại Android tầm trung & giá rẻ, mát máy khi chơi liền 4–5 ván.
- **Hạng mục thực hiện:**
  1. Đánh bóng toàn diện Game Feel: Slash Trail sắc ngọt, âm thanh chiến trường phân tầng theo khoảng cách camera, rung Haptics `20–35ms` có tiết chế, Safe Area trên màn đục lỗ `20:9`.
  2. Xuất bản `.apk` Debug đẩy lên thiết bị Android thực tế (thông qua `adb` / `mobile-mcp`), profiling trực tiếp CPU frame time, VRAM (< `250 MB`), Draw Calls (< `80` draw calls/frame) và nhiệt độ pin.
  3. Cân bằng lại bảng chỉ số 8 binh chủng & 3 Tướng dựa trên log thực chiến, đóng gói bản cài Client `.apk`/`.aab` và Dockerfile gọn nhẹ cho Godot Headless Server.
