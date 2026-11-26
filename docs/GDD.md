# GAME DESIGN DOCUMENT (GDD)
## Dự Án: **THIẾT KỲ CHIẾN (Codename: Iron Banner 1v1)**
- **Thể loại:** 2D Mobile Real-Time Strategy (RTS) — Đấu trí 1v1 Online
- **Nền tảng mục tiêu:** Android (ưu tiên mượt 60 FPS trên Snapdragon đầu 6 / Helio G-series, RAM 4–6GB) & iOS / PC (Test & Server)
- **Thời lượng trận đấu:** 5–10 phút (trung bình 7 phút)
- **Góc nhìn & Hiển thị:** Màn hình ngang (Landscape `16:9` – `20:9`), Top-Down 3/4 cách điệu (Stylized 2D)

---

## 1. Tầm Nhìn Sản Phẩm & Core Loop (5–10 Phút/Trận)

### 1.1. Triết lý Thiết kế: "Tinh Hoa Đế Chế Trong Lòng Bàn Tay"
*Thiết Kỳ Chiến* giữ lại toàn bộ **chiều sâu tâm lý và chiến thuật của Age of Empires (AOE)**: mở sương mù do thám nhà địch, cân não giữa việc dồn tiền đẻ lính ép sớm (Rush) hay nhịn nhục Lên Đời (Boom/Tech), đọc đội hình địch để chuyển nhà sinh quân khắc chế, và dùng Kỵ binh vòng ra sau chém dân làm sập mạch máu kinh tế.

Để phù hợp hoàn hảo với màn hình cảm ứng điện thoại, trò chơi **cắt bỏ hoàn toàn thao tác vi mô vô nghĩa** (như bấm lẻ từng nông dân đi chặt cây, xây 20 căn nhà dân lặt vặt), thay bằng **Kinh tế Bán tự động có thể bị cướp phá** và **Điều quân theo Tiểu đội (Squad-based Micro)**.

### 1.2. Vòng lặp Trận đấu (Match Flow 3 Giai Đoạn)

```mermaid
flowchart LR
    A["Phút 0:00 - 2:30<br/>ĐỜI I: Khai Hoang & Do Thám"] --> B["Phút 2:30 - 6:00<br/>ĐỜI II: Tướng Xuất Trận & Đấu Khắc Chế"]
    B --> C["Phút 6:00 - 8:30<br/>ĐỜI III: Tổng Lực & Công Thành"]
    C --> D["Phút 8:30 - 10:00<br/>HUYẾT CHIẾN: Dứt Điểm Nhanh"]
```

1. **Giai đoạn 1 — Đời I: Khai Hoang & Tranh Chấp Sớm (`0:00 – 2:30`):**
   - Khởi đầu với **Thành Chính (Keep - Đời I)**, 1 mỏ Lương Thảo sát nhà và 1 Tiểu đội Trinh sát/Bộ binh.
   - Người chơi mở sương mù để phát hiện hướng quân địch đang xây nhà gì, chiếm Mỏ Vàng tiền tiêu và tích đủ tài nguyên bấm **Lên Đời II**.
2. **Giai đoạn 2 — Đời II: Đột Biến Chiến Thuật & Giao Tranh Giữa Bản Đồ (`2:30 – 6:00`):**
   - Lên Đời II thành công sẽ **triệu hồi miễn phí Vị Tướng (Lãnh Chúa)** ra trận và mở khóa nhánh quân khắc chế tầm trung (Kỵ binh nhẹ, Nỏ xuyên giáp, Tu sĩ).
   - Hai bên giao tranh giành quyền kiểm soát **Đài Cổ Ngữ Trung Tâm (Central Relic)** và tổ chức các pha bọc sườn chém dân mỏ của nhau.
3. **Giai đoạn 3 — Đời III: Đỉnh Cao Binh Chủng & Công Thành (`6:00 – 8:30`):**
   - Mở khóa Thiết Kỵ Nặng và Máy Bắn Đá để phá vỡ thế phòng thủ Tháp Canh, đẩy sập Thành Chính đối phương.
4. **Giai đoạn 4 — Cơ chế Huyết Chiến / Overtime (`8:30 – 10:00`):**
   - Tránh tình trạng hai bên câu giờ thủ hòa trên điện thoại: từ phút `8:30`, mỏ tài nguyên cạn kiệt dần (-50% sản lượng) và toàn bộ đơn vị gây **+50% sát thương lên Công trình**. Đúng phút `10:00`, nếu chưa nổ Thành Chính, bên nào còn % máu Thành Chính cao hơn (hoặc giữ Đài Cổ Ngữ lâu hơn nếu bằng máu) giành chiến thắng.

### 1.3. Kinh Tế Tinh Gọn Kiểu AOE Trên Mobile
- **2 Tài nguyên + 1 Giới hạn Quân số (`Pop Cap`):**
  1. **Lương Thảo (`Rations` 🌾):** Thu từ Trại Lúa/Gỗ. Dùng để mua quân cơ bản, xây công trình nền tảng.
  2. **Vàng (`Gold` 🪙):** Thu từ Mỏ Vàng (trữ lượng cao hơn ở ngoài xa căn cứ) và Đài Cổ Ngữ. Dùng cho binh chủng tinh nhuệ, Kỵ binh, Công thành và Lên Đời.
  3. **Giới hạn Tiểu đội (`Squad Cap` — Trần cứng 60–70 lính/bên, tối đa 140 lính toàn map):** Tăng tự động khi Lên Đời để lính hiển thị to, rõ nét trên màn hình 6 inch và khóa cứng 60 FPS trên máy giá rẻ:
     - **Đời I:** Tối đa `4 Tiểu đội` (~32 lính)
     - **Đời II:** Tối đa `6 Tiểu đội` (~50 lính) + `1 Tướng`
     - **Đời III:** Tối đa `8 Tiểu đội` (**60–70 lính/bên**) + `1 Tướng`
     - *(Tổng cả 2 phe trên chiến trường khóa trần cứng **tối đa 140 lính toàn map**: từng binh sĩ to rõ, hoạt ảnh vung khiên/giáo/bắn tên sắc nét trên màn 6 inch và giữ chắc 60 FPS mát máy trên RAM 4GB).*
- **Thu thập Tự động nhưng Vẫn Chặt Dân / Cướp Mỏ được (Raiding Economy):**
  - Khi người chơi xây **Trại Khai Thác** lên ô mỏ định sẵn, công trình tự sinh ra **3 Dân Phu Tự Động (Auto-Workers)** chạy con thoi giữa mỏ và nhà kho.
  - **Điểm đắt giá chuẩn AOE:** Kỵ binh nhẹ của địch vòng ra sau lưng có thể **chém hạ các Dân phu này**! Mỗi dân phu ngã xuống làm sụt 33% tốc độ khai thác của mỏ đó trong `18 giây` (trước khi Trại tự sinh lại dân mới). Người chơi buộc phải đặt Tháp Canh, kéo hàng rào hoặc cắt 1 đạo Giáo binh đứng gác mỏ vàng xa!
- **Xây nhà trên Ô Định Sẵn (Socket Building — Không đặt lệch trên cảm ứng):**
  - Quanh Thành Chính mỗi bên có **6 Ô Nền Cố Định (Base Sockets)**; ngoài bản đồ có **4 Ô Mỏ** và **2 Ô Tiền Đồn Đồi Cao**.
  - Chạm vào Ô Nền trống -> bật vòng chọn nhanh (**Radial Menu** lớn, nút `56x56dp`):
    - `Trại Bộ Binh (Barracks)` | `Trường Bắn (Archery Range)` | `Chuồng Ngựa (Stable)` | `Xưởng Công Thành / Thánh Đường` | `Tháp Canh Phòng Thủ`.
- **Cơ chế Lên Đời 3 Cấp kèm "Học Thuyết Đột Biến" (Age-Up Milestone Choice):**
  - Khi bấm nâng cấp Thành Chính lên Đời II (tốn `300 🌾 + 150 🪙`, mất `20s`) hoặc Đời III (tốn `500 🌾 + 350 🪙`, mất `30s`), người chơi chọn **1 trong 2 nhánh Học Thuyết** ngay trên popup để xoay chuyển thế trận:
    - *Ví dụ lên Đời II:* Chọn **[Khiên Đồng Đúc]** (+2 giáp chống tên cho toàn bộ Bộ binh để chống bài spam Cung) HOẶC **[Yên Cương Nhẹ]** (Tặng ngay 1 đạo Kỵ binh nhẹ giảm 50% thời gian mua để phản công mỏ địch).

---

## 2. Cơ Chế Điều Quân Cảm Ứng (Squad-Based Micro)

### 2.1. Triết lý "Điều Khiển Tiểu Đội — Chiến Đấu Cá Nhân"
- **Cấp Điều khiển (Macro/Micro):** Người chơi ra lệnh cho **Tiểu đội (Squad)** gồm `4–10 lính` (trừ Pháo và Tướng). Giữa đội hình có **1 Cờ Hiệu Tiểu Đội (Banner)** luôn hiển thị rõ ràng với vùng nhận chạm tối thiểu **`48x48dp`**, kèm vòng tròn chọn dưới chân và thanh máu tổng hợp gọn gàng.
- **Cấp Giao tranh (Individual Engagement):** Khi Tiểu đội tiến vào tầm chiến đấu (`engagement_radius`), từng con lính bên trong tự động tách ra bằng thuật toán Steering, tự tìm mục tiêu gần nhất, vây bọc quanh kỵ binh địch hoặc dàn ngang bắn tên độc lập. Quân lính chết từng người một; nếu rút Tiểu đội còn ít nhất 1 lính về đứng gần Thành Chính/Trại Lính ngoài giao tranh, Tiểu đội được **bổ sung quân tiếp viện (Reinforce)** dần dần với giá rẻ hơn mua mới 30% -> khuyến khích giữ quân (micro rút lui đúng lúc)!

### 2.2. Bảng Thao Tác Cảm Ứng Tinh Gọn 1–2 Ngón Tay (Chuẩn Hóa Không Dùng Lasso Nhấn Giữ)

> **Quyết định UX cốt lõi:** Loại bỏ hoàn toàn thao tác *"nhấn giữ 0.18s khoanh vùng (Lasso)"* để không bao giờ xung đột với cử chỉ vuốt trượt camera trong lúc giao tranh căng thẳng.

| Thao tác cảm ứng | Hành động trong trận | Phản hồi thị giác & Xúc giác tức thì (Client 0ms) |
| :--- | :--- | :--- |
| **Vuốt 1 ngón trên vùng trống** | **Pan Camera** trượt mượt trên chiến trường (khóa biên bản đồ) | Chuyển động camera mượt, không bị khựng bởi chọn nhầm quân |
| **Chụm / Tách 2 ngón (Pinch)** | **Zoom Camera** xa – gần quan sát toàn cục hoặc cận cảnh | Thu phóng mượt quanh tâm điểm chạm |
| **Chạm Cờ Hiệu Tiểu Đội** *(hoặc bấm Thẻ ở Thanh Đáy)* | Chọn Tiểu đội đó; Thanh Thẻ Tiểu Đội đáy màn hình (`>= 48x48dp`) có nút **Chọn Toàn Quân (Select All)** và hiển thị trực quan máu/quân số từng đạo | Vòng sáng dưới chân + thẻ HUD bật sáng + âm báo chọn quân tức thì |
| **Chạm mặt đất / Chạm vào Địch** *(khi đã chọn quân)* | **Di chuyển** tới điểm chạm / **Tập trung Tấn công** mục tiêu địch | Vòng sóng xanh (Move) hoặc đỏ (Attack) bung ra ngay tại điểm chạm + âm hiệu + rung `20ms` |
| **Kéo từ Cờ Hiệu hoặc Kéo vệt tại điểm đích** | **Xếp Đội Hình Tự Động:** Hệ thống tự phân lớp **Cận chiến (Khiên/Giáo) đứng hàng trước, Tầm xa (Cung) đứng hàng sau** vuông góc hướng nhìn | Hiển thị đường xem trước đội hình (Preview Line & Slot Markers) ngay lúc ngón tay đang kéo |

---

## 3. Hệ Thống Binh Chủng & Ma Trận Khắc Chế

### 3.1. Sơ Đồ Khắc Chế Cốt Lõi (8 Binh Chủng)

```mermaid
flowchart TD
    ARCH["🏹 Cung Thủ Trường Cung<br/>(Đời I - Rỉa máu tầm xa)"] -->|Khắc chế cứng| PIKE["🔱 Giáo Binh Dài<br/>(Đời I - Chống Kỵ)"]
    ARCH -->|Bắn hạ nhanh| MYST["✨ Tu Sĩ Cổ Ngữ<br/>(Đời II - Hồi máu & Làm chậm)"]
    PIKE -->|Đâm gục x2.5 DMG| LCAV["🐎 Kỵ Binh Đột Kích<br/>(Đời II - Chặt Cung & Dân)"]
    PIKE -->|Chặn húc & Đâm xuyên| HCAV["🛡️🐎 Thiết Kỵ Nặng<br/>(Đời III - Càn lướt tuyến đầu)"]
    LCAV -->|Áp sát tiêu diệt| ARCH
    LCAV -->|Đột kích phá hủy| SIEGE["☄️ Máy Bắn Đá<br/>(Đời III - Công thành & Nổ AOE)"]
    LCAV -->| Bắt lẻ | XBOW["🎯 Nỏ Thủ Xuyên Giáp<br/>(Đời II - Diệt Giáp dày)"]
    SHLD["⚔️ Bộ Binh Khiên<br/>(Đời I - Chắn tên tuyến đầu)"] -->|Khiên chặn tên & Đè bẹp| ARCH
    SHLD -->|Áp đảo cận chiến| PIKE
    XBOW -->|Xuyên giáp x2.0 DMG| SHLD
    XBOW -->|Bắn thủng giáp| HCAV
    HCAV -->|Húc tung đội hình| SHLD
    SIEGE -->|Đá chùm dẹp đám đông| ARCH
    SIEGE -->|Đá chùm dẹp đám đông| XBOW
```

### 3.2. Bảng Thiết Kế Chi Tiết & Chỉ Số Mẫu (Prototype Baseline)
*(Lưu ý: Máu & Sát thương tính trên **1 cá nhân lính** trong Tiểu đội; Giá & Thời gian mua tính trên **cả Tiểu đội**).*

| # | Binh chủng | Đời | Quân số / Đạo | HP / Lính | DMG Cơ bản (Nhịp đánh) | Thưởng Khắc Chế & Nội Tại | Tầm đánh (`px`) | Tốc chạy (`px/s`) | Giá Đạo (`🌾`/`🪙`) & TG Mua |
| :-: | :--- | :-: | :-: | :-: | :-: | :--- | :-: | :-: | :-: |
| 1 | **Bộ Binh Khiên** *(Shieldman)* | I | **8** | `135` | `12` (`1.1s`) | Giảm **45% sát thương tên thường** nhận từ phía trước; công trình nhẹ +25% DMG. | `28` *(Cận)* | `82` | `100 🌾` / `20 🪙` (`11s`) |
| 2 | **Giáo Binh Dài** *(Pikeman)* | I | **10** | `95` | `10` (`1.2s`) | **x2.5 DMG lên mọi Kỵ binh**; phản choáng 0.6s nếu đứng yên đón đầu Kỵ binh lao tới. | `42` *(Giáo)* | `85` | `90 🌾` / `0 🪙` (`10s`) |
| 3 | **Cung Thủ Trường Cung** *(Archer)* | I | **8** | `70` | `11` (`1.3s`) | **x1.6 DMG lên Giáo binh & Tu sĩ** (không khiên); đứng đồi cao +20% tầm bắn. | `230` *(Xa)* | `88` | `80 🌾` / `45 🪙` (`12s`) |
| 4 | **Kỵ Binh Đột Kích** *(Light Raider)* | II | **5** | `165` | `16` (`1.0s`) | **Xung kích (Charge):** chạy đủ 2s sẽ lao vọt +40% tốc độ, gây **x1.8 DMG lên Cung/Nỏ/Pháo/Dân phu**. | `32` *(Cận)* | `138` | `110 🌾` / `75 🪙` (`14s`) |
| 5 | **Nỏ Thủ Xuyên Giáp** *(Crossbowman)* | II | **6** | `85` | `19` (`1.8s`) | Bỏ qua giáp khiên; **x2.0 DMG lên Bộ Binh Khiên & Thiết Kỵ Nặng**. | `190` *(Trung)* | `78` | `90 🌾` / `95 🪙` (`15s`) |
| 6 | **Tu Sĩ Cổ Ngữ** *(Battle Mystic)* | II | **3** | `110` | `9` (`1.5s`) | Hào quang hồi `8 HP/s` cho 1 đạo đồng minh gần nhất; đòn đánh làm **chậm 20% tốc chạy** mục tiêu trong 2s. | `175` *(Trung)* | `80` | `60 🌾` / `120 🪙` (`16s`) |
| 7 | **Thiết Kỵ Nặng** *(Cataphract)* | III | **4** | `340` | `28` (`1.2s`) | Giáp dày (nhận -35% sát thương thường); cú húc đầu tiên **đẩy lùi (Knockback)** lính bộ nhỏ, đè bẹp Kiếm Khiên & Cung. | `34` *(Cận)* | `115` | `140 🌾` / `180 🪙` (`20s`) |
| 8 | **Máy Bắn Đá** *(Siege Mangonel)* | III | **1** *(+2 lính)* | `420` | `55` (`3.8s`) | Nổ lan bán kính `65px` (**dẹp quân tầm xa co cụm**), **x3.0 DMG lên Công trình**; vùng mù không bắn được dưới `90px`. | `340` *(Siêu xa)* | `52` | `160 🌾` / `210 🪙` (`24s`) |

### 3.3. Ma Trận Tương Tác Nhanh (Đọc Bài Trong 3 Giây)
- **Địch spam Cung Thủ + Bộ Binh Khiên?** -> Kẹp **Nỏ Thủ Xuyên Giáp** (bắn gục Khiên) + **Kỵ Binh Đột Kích** vòng sườn ép Cung thủ chạy tán loạn (hoặc lên Đời III đẩy 1 **Máy Bắn Đá** ném vỡ cụm Cung).
- **Địch đánh Kỵ Binh Đột Kích quấy rối mỏ liên tục?** -> Cắm 1 đạo **Giáo Binh Dài** rẻ tiền không tốn Vàng giữ mỏ, dư Vàng lên thẳng Đời III đè lại.
- **Địch co cụm Thiết Kỵ Nặng + Tu Sĩ đẩy thẳng giữa bản đồ?** -> Dựng tường **Giáo Binh** hứng cú húc phía trước, **Nỏ Thủ Xuyên Giáp** xả đạn phía sau và cử 1 đạo Kỵ nhẹ vòng sau bắt gục Tu Sĩ.

---

## 4. Hệ Thống 3 Vị Tướng / Lãnh Chúa Khởi Đầu (3 Lối Chơi Đặc Trưng)

Trước khi tìm trận, người chơi chọn **1 trong 3 Vị Tướng (Commander)** đại diện cho 3 trường phái RTS kinh điển. Tướng tự động bước ra từ Thành Chính ngay khoảnh khắc **hoàn tất Lên Đời II** (HP cơ bản ~`650–850`, có hào quang chỉ huy riêng; nếu tử trận sẽ hồi sinh tại Thành Chính sau `40 giây`).

| Vị Tướng / Trường Phái | Nội Tại Phe (Passive Quân Đoàn) | Kỹ Năng Kích Hoạt Lật Kèo (Active Ultimate) | Lối Chơi Chiến Thuật Điển Hình |
| :--- | :--- | :--- | :--- |
| **1. Thống Chế Vaelor**<br/>*(Liệt Hỏa Quân Đoàn — **Tấn Công Sớm / Aggro Rush**)* | • Đơn vị Đời I & Kỵ Binh Đột Kích giảm **10% giá Lương Thảo**.<br/>• Quân rời giao tranh sau 4s được **+10% tốc độ hành quân** (đảo cánh cực nhanh). | **🔥 Hiệu Lệnh Xung Phong** *(CD: 35s, Bán kính 220px)*:<br/>Tăng **+35% tốc chạy, +25% tốc đánh** và miễn làm chậm trong `5 giây` cho quân đồng minh quanh Tướng; đòn cận chiến đầu tiên húc văng lính tầm xa địch. | Chiếm mỏ giữa từ phút thứ 2, liên tục điều 2 cánh Kỵ nhẹ + Kiếm/Cung ép nghẹt thở không cho đối thủ yên ổn lên Đời III. |
| **2. Hộ Thành Nữ Tướng Lyra**<br/>*(Thiết Giáp Vệ — **Thủ Phản Công / Turtle & Counter**)* | • Bộ Binh Khiên & Giáo Binh nhận **+15% HP tối đa**.<br/>• Tháp Canh & Thành Chính bắn thêm +1 mũi tên và tự hồi máu chậm khi ngoài giao tranh. | **🛡️ Trận Đồ Khiên Thép** *(CD: 40s, Vùng 200px trong 6s)*:<br/>Cắm đại kỳ tạo vùng bảo hộ giảm **60% sát thương tầm xa & nổ lan** nhận vào, đồng thời phản lại **25% sát thương cận chiến**. | Giữ chắc 2 mỏ bằng ít quân chất lượng cao, dụ địch lao vào công trụ tốn sạch quân rồi bật *Trận Đồ Khiên Thép* lật ngược thế cờ phản công một mạch. |
| **3. Đại Công Tước Aldric**<br/>*(Hoàng Kim Hội — **Kinh Tế & Công Thành / Boom & Siege**)* | • Dân phu khai thác **Vàng nhanh hơn +15%**.<br/>• Thời gian nghiên cứu Lên Đời nhanh hơn **20%**; Nỏ Thủ & Máy Bắn Đá **+10% tầm bắn**. | **☄️ Pháo Kích Hoàng Gia** *(CD: 45s, Vùng chọn 160px, trễ cảnh báo 1.2s)*:<br/>Gọi 5 loạt đạn lửa nã xuống vùng chỉ định gây sát thương lớn, **làm choáng 1.0s** và gây **x2 sát thương lên Công trình**. | Phòng ngự khéo léo đầu trận, vọt lên Đời III sớm hơn địch 40 giây, dựng pháo đài Nỏ + Thiết Kỵ + Máy Bắn Đá nghiền nát tiền tuyến đối phương. |

---

## 5. Địa Hình, Tầm Nhìn & Đấu Trí Bản Đồ 1v1

### 5.1. Bố Cục Bản Đồ Đối Xứng Ngang (Landscape Competitive Layout)
- **Kích thước thế giới:** `2880 x 1680 px` — bố trí **Đối Xứng Tâm 180° Trái – Phải** (Phe Xanh căn cứ bên Trái, Phe Đỏ căn cứ bên Phải).
- **Lý do tối ưu cho Mobile:** Màn hình điện thoại xoay ngang (`18:9` – `20:9`) có bề ngang rộng gần gấp đôi bề dọc. Đánh theo trục Trái <-> Phải giúp tầm nhìn chiến thuật hướng về phía trước rộng tối đa, đồng thời triệt tiêu hoàn toàn bất lợi góc khuất camera Top-Down 3/4 thường gặp nếu đánh theo trục Trên <-> Dưới!
- **Phân bổ Điểm Nóng Chiến Thuật (3 Đường Liên Thông):**
  - **Vùng Nhà Chính (An toàn):** 1 Mỏ Lương Thảo + 1 Mỏ Vàng nhỏ sát nhà + 6 Ô Nền xây công trình.
  - **Cánh Bắc & Cánh Nam (2 Đồi Mỏ Vàng Lớn & Rừng Phục Kích):** Nơi diễn ra các pha cướp mỏ, cắm Tháp Canh đồi cao và giấu quân úp sọt.
  - **Trung Tâm Bản Đồ — Đài Cổ Ngữ (Relic Shrine):** Đứng quân giữ vùng tròn 8 giây không có địch sẽ chiếm Đài, cộng **`+4 Vàng / giây`** và mở sáng một vùng lớn giữa bản đồ -> buộc người chơi thụ động phải bước ra khỏi nhà giao tranh!

### 5.2. Cơ Chế Địa Hình & Sương Mù Chiến Tranh (Fog of War)
1. **Đồi Cao (High Ground — Tinh thần AOE2):**
   - Lối lên đồi là các bậc thang hẹp (điểm nghẽn tự nhiên dễ lấy ít địch nhiều).
   - Quân tầm xa đứng trên đồi bắn xuống chân đồi nhận **+20% tầm bắn** và **+15% sát thương**; ngược lại quân dưới thấp bắn ngược lên đồi chịu **25% tỷ lệ bắn hụt (Elevation Miss)** và không nhìn thấy mặt đồi nếu chưa có đồng minh bước lên dốc.
2. **Bụi Cỏ Cao / Rừng Thưa (Ambush Brush):**
   - Tiểu đội cận chiến đứng trong bụi cỏ (không tấn công) được **ẩn thân** khỏi tầm nhìn thường của địch ở ngoài bụi. Chỉ lộ diện khi địch bước vào trong phạm vi `100px` hoặc đi vào cùng bụi cỏ -> tạo đất diễn cho các pha giấu Giáo binh bẫy đoàn Kỵ binh địch chạy ngang!
3. **Sương Mù Chiến Tranh Siêu Nhẹ (Low-Res Mask Fog of War):**
   - Chia làm 3 trạng thái chuẩn RTS: **Chưa Khám Phá (Đen mờ 85%)** -> **Đã Khám Phá Nhưng Khuất Tầm Nhìn (Xám lạnh 45% — thấy địa hình & công trình cũ, ẩn quân địch)** -> **Đang Nhìn Thấy (Sáng rõ 100%)**.
   - Kỹ thuật: Tính trên lưới `64 x 38` ô ở tầng Simulation, xuất ra texture mask `64x38px` nội suy mượt (`Bilinear Filtering`) phủ lên bản đồ -> không tốn raycast hay đèn động, giữ nguyên 60 FPS mát máy.

---

## 6. Định Hướng Đồ Họa, Hoạt Ảnh & Gợi Ý Bộ Asset Miễn Phí

### 6.1. Phong Cách Thị Giác (Art Direction)
- **2D Top-Down 3/4 Stylized sạch, sáng và đọc hình bóng cực nhanh (High Readability):**
  - Mặt cỏ, vách đá đồi 2 tầng, rừng cây sử dụng tông màu bão hòa vừa phải (xanh rêu ấm, vàng cát nhạt) để **nhân vật, cờ hiệu và tia đạn nổi bật hoàn toàn** trên màn hình điện thoại 6 inch ngoài trời nắng.
  - Không dùng chi tiết nhiễu hạt kiểu cũ kỹ rối mắt; ưu tiên hình khối nhân vật khỏe khoắn kiểu *Tiny Swords* kết hợp cảm giác dàn trận gọn gàng của *Bad North*.

### 6.2. Chiến Lược Đồ Họa Milestone 1: Stylized Procedural 2D Có Cổng Gắn SpriteSheet

> **Quy chuẩn Milestone 1:** Không tải gói asset ngoài qua CLI. Toàn bộ **4 binh chủng cốt lõi (Bộ Binh Khiên, Giáo Binh Dài, Cung Thủ, Kỵ Binh Đột Kích)** trong Milestone 1 sử dụng bộ dựng **Stylized Procedural 2D sắc nét** (tách lớp: bóng tròn mềm dưới chân, thân & áo giáp ăn theo `palette_swap.gdshader` 2 phe Xanh/Đỏ, và vũ khí riêng biệt Khiên/Giáo/Cung/Chiến mã) kèm cổng dữ liệu sẵn sàng thay thế bằng SpriteSheet *Tiny Swords* ở các giai đoạn sau mà không chạm vào logic Simulation.

| Hạng mục (Giai đoạn mở rộng sau M1) | Bộ Asset Miễn Phí Tương Thích Cổng Swap | Giấy phép | Cách Tận Dụng Trong Dự Án |
| :--- | :--- | :---: | :--- |
| **Nhân vật, Công trình & Địa hình Đồi 2 Tầng** | **Pixel Frog — *Tiny Swords*** *(itch.io)* | **CC0 (Public Domain)** | Bộ cốt lõi hoàn hảo: có sẵn Kiếm sĩ, Thương binh, Cung thủ, Tu sĩ, Lâu đài, Tháp canh, Nhà lính, Mỏ vàng, Cừu/Gỗ, Cây cối và **Vách đá Đồi Cao 2 tầng + Cầu thang** đồng bộ góc nhìn 3/4! |
| **Kỵ binh, Máy bắn đá & Biểu tượng Binh chủng** | **Kenney — *Tiny Battle* / *Medieval RTS* + *Game Icons*** *(kenney.nl)* | **CC0** | Ghép/chế tác thêm sprite Chiến mã, Xe bắn đá đồng phong cách nét viền với *Tiny Swords*; lấy trọn bộ icon Khiên/Giáo/Cung/Vương miện sắc nét cho Cờ Tiểu đội. |
| **Hiệu ứng Chiến đấu (VFX) & Giao diện HUD** | **Kenney — *Particle Pack* + *Fantasy UI Borders* / *UI Pack RPG*** | **CC0** | Dùng texture khói bụi, tia sáng sao, vòng chọn mục tiêu cho `CPUParticles2D` và khung nút gỗ/vàng sang trọng cho Radial Menu & Thanh Thẻ Quân. |
| **Âm thanh Chiến trường (SFX)** | **Kenney — *RPG Audio* + *Impact Sounds*** *(kenney.nl)* | **CC0** | Tiếng kiếm chạm khiên đanh gọn, tiếng bật dây cung, tiếng vó ngựa dồn dập, tiếng tù và Lên Đời và tiếng sập đá công trình. |

### 6.3. Thiết Kế Hoạt Ảnh "Ít Frame Nhưng Đánh Có Lực" (Combat Juice)
1. **1 Shader 2D Palette Swap Duy Nhất:** Dùng bộ sprite gốc màu Xanh Dương của *Tiny Swords*, viết 1 shader đổi dải màu áo giáp/mái nhà sang **Xanh Ngọc Lam** (Phe Người Chơi), **Đỏ Hổ Phách** (Phe Đối Thủ) và **Vàng Trắng** (Công trình Trung lập) -> giảm một nửa dung lượng RAM texture.
2. **Procedural Motion (Tween trên Node Visual con):**
   - *Khi chạy:* Lính nhún nhảy nhẹ nhịp bước (`scale.y` dao động `0.94 <-> 1.06`) và nghiêng thân `6°` theo hướng lao tới.
   - *Khi vung đòn:* Frame vung kiếm kéo giãn nhẹ `scale = Vector2(1.15, 0.88)` kèm **Slash Trail** (cung chém trắng sáng hòa trộn `Add` tồn tại `0.1s`).
   - *Khi trúng đòn:* Kẻ địch nháy trắng tinh (`Hit Flash` `75ms`), nảy lùi visual `4px` về hướng ngược đòn đánh và bắn ra 3–4 hạt bụi/tia lửa nhỏ từ `CPUParticles2D` Pool.
   - *Khi Kỵ binh Xung kích hoặc Đạn pháo nổ:* Camera rung vi mô (`amplitude = 3.5px`, tắt dần trong `0.18s`) kết hợp rung xúc giác điện thoại `Input.vibrate_handheld(25)` cực kỳ đã tay!
