# Hướng Dẫn Tích Hợp `godot-mcp` & `mobile-mcp` vào Antigravity

Tài liệu này hướng dẫn cách gắn 2 MCP Server phục vụ phát triển & kiểm thử tự động trên Godot 4 và thiết bị Android thực tế vào cấu hình hệ thống của **Antigravity** (không tự động ghi đè file cấu hình hiện có của bạn).

---

## 1. Vị trí file cấu hình MCP của Antigravity

Antigravity đọc cấu hình MCP toàn cục tại:

- **Windows:** `C:\Users\<Ten_User>\.gemini\config\mcp_config.json`
- **macOS / Linux:** `~/.gemini/config/mcp_config.json`

> [!IMPORTANT]
> Nếu file `mcp_config.json` đã tồn tại và đang chứa các MCP server khác (ví dụ `gflow`), hãy **gộp (merge)** thêm 2 khóa `"godot-mcp"` và `"mobile-mcp"` vào bên trong đối tượng `"mcpServers"` thay vì ghi đè toàn bộ file.

---

## 2. Chuẩn bị môi trường trước khi gắn

### A. Cho `godot-mcp` (`hybridindie/godot-mcp` — gói `godot-editor-mcp`)
1. **Python >= 3.11** và trình quản lý gói **[uv](https://docs.astral.sh/uv/)** (`uvx` có trong `PATH`).
2. Cài sẵn gói ổn định (tùy chọn, hoặc để `uvx` tự tải khi chạy):
   ```powershell
   uv tool install godot-editor-mcp
   ```
3. **Khi bắt đầu giai đoạn tạo project Godot (Milestone 1):**
   - Copy thư mục addon từ `_refs/godot-mcp/godot/addons/godot_mcp` vào `addons/godot_mcp` của project Godot.
   - Mở Godot 4 Editor -> **Project -> Project Settings -> Plugins** -> bật **Godot Editor MCP - Addon** (mặc định kết nối qua bridge `ws://127.0.0.1:9080`).

### B. Cho `mobile-mcp` (`mobile-next/mobile-mcp`)
1. **Node.js >= 20** (`node` và `npx` nằm trong `PATH`).
2. **Android SDK Platform-Tools (`adb`)** đã cài và nằm trong `PATH`.
3. Cắm điện thoại Android (Snapdragon 6-series / Helio G-series) bật **USB Debugging** (hoặc chạy Android Emulator) và kiểm tra nhận thiết bị bằng lệnh:
   ```powershell
   adb devices
   ```

---

## 3. Cấu hình JSON mẫu cho `mcp_config.json`

Mở `C:\Users\<Ten_User>\.gemini\config\mcp_config.json` và thêm cấu hình sau:

```json
{
  "mcpServers": {
    "godot-mcp": {
      "command": "uvx",
      "args": [
        "godot-editor-mcp"
      ],
      "env": {
        "GODOT_MCP_BRIDGE_URL": "ws://127.0.0.1:9080",
        "GODOT_MCP_PROJECT_DIR": "C:/Users/hungtv/.gemini/antigravity/scratch/godot-mobile-rts",
        "GODOT_MCP_GODOT_BIN": "C:/Path/To/Godot_v4.x-stable_win64.exe"
      }
    },
    "mobile-mcp": {
      "command": "npx.cmd",
      "args": [
        "-y",
        "@mobilenext/mobile-mcp@latest"
      ]
    }
  }
}
```

### Lưu ý quan trọng trên Windows:
- **`GODOT_MCP_GODOT_BIN`**: Thay bằng đường dẫn thực tế tới file thực thi `.exe` của Godot 4 trên máy bạn (cần thiết để chạy các tool headless như `run_and_capture`, kiểm tra lỗi cú pháp, xuất APK).
- **`npx.cmd` vs `npx`**: Trên Windows, gọi trực tiếp `"npx.cmd"` trong Stdio transport giúp tránh lỗi không tìm thấy tiến trình batch wrapper của Node.js (trên macOS/Linux đổi lại thành `"npx"`).
- **Chạy trực tiếp từ bản clone nội bộ (không cần PyPI):** Nếu muốn chạy thẳng từ mã nguồn đã kéo về `_refs/godot-mcp`, bạn có thể thay phần `"godot-mcp"` bằng:
  ```json
  "godot-mcp": {
    "command": "uv",
    "args": [
      "run",
      "--directory",
      "C:/Users/hungtv/.gemini/antigravity/scratch/godot-mobile-rts/_refs/godot-mcp",
      "godot-editor-mcp"
    ]
  }
  ```

---

## 4. Kiểm tra kết nối trong Antigravity

1. Lưu file `mcp_config.json`.
2. Trên giao diện Antigravity, mở menu **Additional Options (`...`) -> MCP Servers** để kiểm tra trạng thái đèn xanh của `godot-mcp` và `mobile-mcp`.
3. Đặt thư mục dự án `C:\Users\hungtv\.gemini\antigravity\scratch\godot-mobile-rts` làm **Active Workspace** để Antigravity tự động nhận diện bộ `.agent/skills/` và `.agent/rules/` đã thiết lập.
