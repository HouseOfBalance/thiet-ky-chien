class_name MainMenuView
extends Control

# Menu Chính Stylized Dark-Gold Medieval RTS (1280x720 landscape expand + Safe Area, mọi nút >= 50dp).

const COLOR_BG_DEEP: Color = Color(0.055, 0.065, 0.095, 1.0)
const COLOR_PANEL_BG: Color = Color(0.095, 0.11, 0.155, 0.95)
const COLOR_GOLD: Color = Color(0.95, 0.78, 0.34, 1.0)
const COLOR_GOLD_BRIGHT: Color = Color(1.0, 0.90, 0.54, 1.0)
const COLOR_BRONZE: Color = Color(0.48, 0.37, 0.18, 1.0)
const COLOR_TEXT_MAIN: Color = Color(0.95, 0.92, 0.84, 1.0)
const COLOR_TEXT_MUTED: Color = Color(0.75, 0.70, 0.58, 1.0)
const DEFAULT_SERVER_URL: String = ""
const DEFAULT_ROOM_CODE: String = "1024"

const CMD_IDS: PackedInt32Array = [SimTypes.CommanderId.VAELOR, SimTypes.CommanderId.LYRA, SimTypes.CommanderId.ALDRIC]
const CMD_TITLES: PackedStringArray = ["🔥 Thống Chế Vaelor", "🛡️ Nữ Tướng Lyra", "☄️ Đại Công Tước Aldric"]
const CMD_DESCS: PackedStringArray = [
	"Tấn công sớm: Giảm 10% giá Lương Đời I & Kỵ + Hiệu Lệnh Xung Phong",
	"Thủ phản công: +15% máu Bộ binh + Trận Đồ Khiên Thép",
	"Kinh tế & Pháo: +15% Vàng, lên Đời nhanh + Pháo Kích Hoàng Gia",
]
const DIFF_IDS: PackedInt32Array = [SimTypes.BotDifficulty.EASY, SimTypes.BotDifficulty.NORMAL, SimTypes.BotDifficulty.HARD]
const DIFF_LABELS: PackedStringArray = ["Dễ", "Thường", "Khó"]

var _safe_margin: MarginContainer
var _commander_buttons: Array[Button] = []
var _commander_titles: Array[Label] = []
var _commander_badges: Array[Label] = []
var _difficulty_buttons: Array[Button] = []
var _server_input: LineEdit
var _room_input: LineEdit
var _lan_hint_lbl: Label
var _lan_finder: LanRoomBeacon

func _ready() -> void:
	if OS.get_cmdline_user_args().has("--server") or OS.get_cmdline_args().has("--server"):
		get_tree().change_scene_to_file.call_deferred("res://scenes/HeadlessServer.tscn")
		return
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not CMD_IDS.has(GameSession.player_commander): GameSession.player_commander = SimTypes.CommanderId.VAELOR
	if not DIFF_IDS.has(GameSession.bot_difficulty): GameSession.bot_difficulty = SimTypes.BotDifficulty.NORMAL
	if GameSession.room_code.strip_edges().is_empty(): GameSession.room_code = DEFAULT_ROOM_CODE
	_build_ui(); _apply_safe_area(); _refresh_commander_cards(); _refresh_difficulty_buttons()
	_lan_finder = LanRoomBeacon.new(); add_child(_lan_finder); _lan_finder.room_found.connect(_on_lan_room_found); _lan_finder.start_client_finder()
	resized.connect(_on_resized)

func _draw() -> void:
	var vp_rect: Rect2 = Rect2(Vector2.ZERO, get_rect().size); draw_rect(vp_rect, COLOR_BG_DEEP, true)
	var center_top: Vector2 = Vector2(vp_rect.size.x * 0.5, vp_rect.size.y * 0.14)
	draw_circle(center_top, vp_rect.size.x * 0.42, Color(0.85, 0.62, 0.20, 0.045)); draw_circle(center_top, vp_rect.size.x * 0.22, Color(0.95, 0.74, 0.28, 0.055))
	for gx_i: int in range(1, int(vp_rect.size.x / 64.0) + 1): draw_line(Vector2(float(gx_i) * 64.0, 0.0), Vector2(float(gx_i) * 64.0, vp_rect.size.y), Color(0.85, 0.68, 0.30, 0.025), 1.0)
	for gy_i: int in range(1, int(vp_rect.size.y / 64.0) + 1): draw_line(Vector2(0.0, float(gy_i) * 64.0), Vector2(vp_rect.size.x, float(gy_i) * 64.0), Color(0.85, 0.68, 0.30, 0.025), 1.0)
	if vp_rect.size.x > 16.0 and vp_rect.size.y > 16.0: draw_rect(Rect2(Vector2(6.0, 6.0), vp_rect.size - Vector2(12.0, 12.0)), Color(0.62, 0.47, 0.20, 0.36), false, 1.5)

func _build_ui() -> void:
	_safe_margin = MarginContainer.new(); _safe_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); add_child(_safe_margin)
	var root_vbox: BoxContainer = _make_box(_safe_margin, true, 10)
	var header_vbox: BoxContainer = _make_box(root_vbox, true, 2)
	_make_label(header_vbox, "THIẾT KỲ CHIẾN — VƯƠNG TRIỀU 1v1", 28, COLOR_GOLD_BRIGHT, true, true)
	_make_label(header_vbox, "2D Mobile RTS Đấu Trí Khắc Chế Binh Chủng", 15, COLOR_TEXT_MUTED, false, true)
	var rule: ColorRect = ColorRect.new()
	rule.custom_minimum_size = Vector2(0.0, 2.0); rule.color = Color(0.78, 0.60, 0.24, 0.42)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE; header_vbox.add_child(rule)
	var body_hbox: BoxContainer = _make_box(root_vbox, false, 18)
	body_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_commander_column(body_hbox); _build_modes_column(body_hbox)

func _build_commander_column(p_parent: Control) -> void:
	var col_vbox: BoxContainer = _make_card_vbox(p_parent, 0.96, 10, false)
	_make_label(col_vbox, "👑 Chọn Vị Tướng Xuất Trận", 18, COLOR_GOLD, true)
	for idx: int in range(CMD_IDS.size()):
		var card_btn: Button = _make_action_btn(col_vbox, "", 112.0, 16, Color(0.13, 0.15, 0.21), COLOR_BRONZE, COLOR_TEXT_MAIN, false, _on_commander_selected.bind(CMD_IDS[idx]))
		card_btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var card_vbox: BoxContainer = _make_box(card_btn, true, 6, true)
		card_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		card_vbox.offset_left = 14.0; card_vbox.offset_right = -14.0; card_vbox.offset_top = 8.0; card_vbox.offset_bottom = -8.0
		card_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		var top_row: BoxContainer = _make_box(card_vbox, false, 8, true)
		var cmd_title: Label = _make_label(top_row, CMD_TITLES[idx], 18, COLOR_TEXT_MAIN, true)
		cmd_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var badge_lbl: Label = _make_label(top_row, "", 13, COLOR_GOLD_BRIGHT, true)
		var desc_lbl: Label = _make_label(card_vbox, CMD_DESCS[idx], 14, COLOR_TEXT_MAIN, false)
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_commander_buttons.append(card_btn); _commander_titles.append(cmd_title); _commander_badges.append(badge_lbl)

func _build_modes_column(p_parent: Control) -> void:
	var right_vbox: BoxContainer = _make_box(p_parent, true, 10)
	right_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL; right_vbox.size_flags_stretch_ratio = 1.04
	var bot_vbox: BoxContainer = _make_card_vbox(right_vbox, 1.0, 8, true)
	_make_label(bot_vbox, "🏰 Chế Độ Chơi — Đấu Với Máy (Offline 100%)", 17, COLOR_GOLD, true)
	var diff_row: BoxContainer = _make_box(bot_vbox, false, 8)
	for idx: int in range(DIFF_IDS.size()):
		var d_btn: Button = _make_action_btn(diff_row, DIFF_LABELS[idx], 52.0, 16, Color(0.14, 0.16, 0.22), COLOR_BRONZE, COLOR_TEXT_MAIN, true, _on_difficulty_selected.bind(DIFF_IDS[idx]))
		d_btn.toggle_mode = true; _difficulty_buttons.append(d_btn)
	_make_action_btn(bot_vbox, "⚔ BẮT ĐẦU ĐẤU BOT", 58.0, 18, Color(0.12, 0.46, 0.27), Color(0.46, 0.90, 0.56), COLOR_TEXT_MAIN, false, _launch_match.bind(&"vs_bot", "res://scenes/Match1v1.tscn"))
	var net_vbox: BoxContainer = _make_card_vbox(right_vbox, 1.0, 6, true)
	_make_label(net_vbox, "🌐 Chơi Chung Phát Wi-Fi Hotspot / Online 1v1", 17, COLOR_GOLD, true)
	_lan_hint_lbl = _make_label(net_vbox, "📡 Phát Wi-Fi: bấm TẠO PHÒNG (IP máy này: %s) • Bạn bè bắt Wi-Fi tự thấy phòng!" % LanRoomBeacon.get_primary_hotspot_ip(), 12, Color(0.62, 0.88, 0.98), false)
	_server_input = _add_input_row(net_vbox, "IP Chủ Phòng:", GameSession.server_address, "Trống = Tự mở Hotspot (hoặc nhập IP, vd: 192.168.43.1)", 0, false)
	_room_input = _add_input_row(net_vbox, "Mã Phòng 4 Số:", GameSession.room_code, DEFAULT_ROOM_CODE, 4, true)
	var net_btns: BoxContainer = _make_box(net_vbox, false, 10)
	_make_action_btn(net_btns, "📡 TẠO PHÒNG (CHỦ)", 52.0, 15, Color(0.14, 0.34, 0.56), Color(0.46, 0.78, 0.98), COLOR_TEXT_MAIN, true, _on_start_online.bind(true))
	_make_action_btn(net_btns, "🔑 VÀO PHÒNG (KHÁCH)", 52.0, 15, Color(0.45, 0.29, 0.11), COLOR_GOLD, COLOR_GOLD_BRIGHT, true, _on_start_online.bind(false))
	_make_action_btn(right_vbox, "🧪 Phòng Tập Đông Quân (Battle Sandbox)", 54.0, 16, Color(0.22, 0.17, 0.32), Color(0.72, 0.58, 0.94), COLOR_TEXT_MAIN, false, _launch_match.bind(&"sandbox", "res://scenes/BattleSandbox.tscn"))

func _add_input_row(p_parent: Control, label_text: String, init_val: String, hint: String, max_len: int, numeric: bool) -> LineEdit:
	var row: BoxContainer = _make_box(p_parent, false, 8)
	var lbl: Label = _make_label(row, label_text, 14, COLOR_TEXT_MUTED, false)
	lbl.custom_minimum_size = Vector2(126.0, 0.0)
	var edit: LineEdit = LineEdit.new()
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL; edit.custom_minimum_size = Vector2(0.0, 44.0)
	edit.text = init_val; edit.placeholder_text = hint; edit.max_length = max_len
	if numeric:
		edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER; edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	edit.add_theme_font_size_override("font_size", 16); edit.add_theme_color_override("font_color", COLOR_GOLD_BRIGHT)
	edit.add_theme_stylebox_override("normal", _make_box_style(Color(0.06, 0.07, 0.10, 0.96), COLOR_BRONZE, 1, 6, 10, 6))
	edit.add_theme_stylebox_override("focus", _make_box_style(Color(0.08, 0.09, 0.13, 1.0), COLOR_GOLD, 2, 6, 10, 6))
	edit.text_changed.connect(_sync_online_inputs); row.add_child(edit)
	return edit

func _refresh_commander_cards() -> void:
	for idx: int in range(_commander_buttons.size()):
		var selected: bool = (CMD_IDS[idx] == GameSession.player_commander)
		var bg: Color = Color(0.25, 0.19, 0.08, 0.98) if selected else Color(0.13, 0.15, 0.21, 0.94)
		_style_button(_commander_buttons[idx], bg, COLOR_GOLD_BRIGHT if selected else COLOR_BRONZE, 3 if selected else 1, COLOR_TEXT_MAIN)
		_commander_titles[idx].add_theme_color_override("font_color", COLOR_GOLD_BRIGHT if selected else COLOR_TEXT_MAIN)
		_commander_badges[idx].text = "✓ ĐANG CHỌN" if selected else "CHỌN"
		_commander_badges[idx].add_theme_color_override("font_color", COLOR_GOLD_BRIGHT if selected else COLOR_TEXT_MUTED)

func _refresh_difficulty_buttons() -> void:
	for idx: int in range(_difficulty_buttons.size()):
		var active: bool = (DIFF_IDS[idx] == GameSession.bot_difficulty)
		_difficulty_buttons[idx].set_pressed_no_signal(active)
		var bg: Color = Color(0.30, 0.22, 0.08, 0.98) if active else Color(0.14, 0.16, 0.22, 0.95)
		_style_button(_difficulty_buttons[idx], bg, COLOR_GOLD_BRIGHT if active else COLOR_BRONZE, 2 if active else 1, COLOR_GOLD_BRIGHT if active else COLOR_TEXT_MAIN)

func _make_card_vbox(p_parent: Control, stretch: float, sep: int, expand_v: bool) -> BoxContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL; panel.size_flags_stretch_ratio = stretch
	if expand_v: panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _make_box_style(COLOR_PANEL_BG, COLOR_BRONZE, 2, 10, 14, 10))
	p_parent.add_child(panel)
	var vb: BoxContainer = _make_box(panel, true, sep)
	if expand_v: vb.alignment = BoxContainer.ALIGNMENT_CENTER
	return vb

func _make_box(p_parent: Control, is_vert: bool, sep: int, ignore_mouse: bool = false) -> BoxContainer:
	var box: BoxContainer = VBoxContainer.new() if is_vert else HBoxContainer.new()
	box.add_theme_constant_override("separation", sep)
	if ignore_mouse: box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p_parent.add_child(box)
	return box

func _make_label(p_parent: Control, txt: String, f_size: int, col: Color, outlined: bool, center_h: bool = false) -> Label:
	var lbl: Label = Label.new()
	lbl.text = txt; lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", f_size); lbl.add_theme_color_override("font_color", col)
	if center_h: lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if outlined:
		lbl.add_theme_color_override("font_outline_color", Color(0.03, 0.03, 0.04, 0.92)); lbl.add_theme_constant_override("outline_size", 3)
	p_parent.add_child(lbl)
	return lbl

func _make_action_btn(p_parent: Control, txt: String, min_h: float, f_size: int, bg: Color, border: Color, font_col: Color, expand_h: bool, cb: Callable = Callable()) -> Button:
	var btn: Button = Button.new()
	btn.text = txt; btn.custom_minimum_size = Vector2(0.0, min_h)
	btn.focus_mode = Control.FOCUS_NONE; btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if expand_h: btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if cb.is_valid(): btn.pressed.connect(cb)
	btn.add_theme_font_size_override("font_size", f_size)
	_style_button(btn, bg, border, 2, font_col)
	p_parent.add_child(btn)
	return btn

func _style_button(btn: Button, bg: Color, border: Color, bw: int, font_col: Color) -> void:
	var normal_sb: StyleBoxFlat = _make_box_style(bg, border, bw, 8, 12, 8)
	var hover_sb: StyleBoxFlat = _make_box_style(bg.lightened(0.16), border.lightened(0.15), bw, 8, 12, 8)
	var pressed_sb: StyleBoxFlat = _make_box_style(bg.darkened(0.15), COLOR_GOLD_BRIGHT, bw, 8, 12, 8)
	btn.add_theme_stylebox_override("normal", normal_sb); btn.add_theme_stylebox_override("focus", normal_sb)
	btn.add_theme_stylebox_override("hover", hover_sb); btn.add_theme_stylebox_override("hover_pressed", hover_sb)
	btn.add_theme_stylebox_override("pressed", pressed_sb)
	for key: String in PackedStringArray(["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]):
		btn.add_theme_color_override(key, font_col)

func _make_box_style(bg: Color, border: Color, bw: int, radius: int, pad_x: int, pad_y: int) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg; sb.border_color = border
	sb.set_border_width_all(bw); sb.set_corner_radius_all(radius)
	sb.content_margin_left = float(pad_x); sb.content_margin_right = float(pad_x)
	sb.content_margin_top = float(pad_y); sb.content_margin_bottom = float(pad_y)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.32); sb.shadow_size = 4
	return sb

func _apply_safe_area() -> void:
	if _safe_margin == null: return
	var pad_l: int = 22; var pad_t: int = 10; var pad_r: int = 22; var pad_b: int = 10
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var win: Vector2i = DisplayServer.window_get_size()
	var vp: Vector2 = get_viewport_rect().size
	if win.x > 0 and win.y > 0 and vp.x > 0.0 and vp.y > 0.0 and safe.size.x > 0 and safe.size.y > 0:
		if safe.position.x >= 0 and safe.position.y >= 0 and safe.end.x <= win.x and safe.end.y <= win.y:
			pad_l += clampi(int(roundf(float(safe.position.x) * (vp.x / float(win.x)))), 0, 96)
			pad_t += clampi(int(roundf(float(safe.position.y) * (vp.y / float(win.y)))), 0, 56)
			pad_r += clampi(int(roundf(float(win.x - safe.end.x) * (vp.x / float(win.x)))), 0, 96)
			pad_b += clampi(int(roundf(float(win.y - safe.end.y) * (vp.y / float(win.y)))), 0, 56)
	_safe_margin.add_theme_constant_override("margin_left", pad_l); _safe_margin.add_theme_constant_override("margin_right", pad_r)
	_safe_margin.add_theme_constant_override("margin_top", pad_t); _safe_margin.add_theme_constant_override("margin_bottom", pad_b)

func _sync_online_inputs(_ignored: String = "") -> void:
	if _server_input != null: GameSession.server_address = _server_input.text.strip_edges()
	if _room_input != null:
		var code: String = _room_input.text.strip_edges()
		GameSession.room_code = DEFAULT_ROOM_CODE if code.is_empty() else code

func _on_lan_room_found(host_ip: String, port: int, code: String) -> void:
	var addr: String = host_ip if port == 9095 else ("%s:%d" % [host_ip, port])
	if _server_input != null and not _server_input.has_focus() and _server_input.text.strip_edges().is_empty(): _server_input.text = addr
	if _room_input != null and not _room_input.has_focus(): _room_input.text = code
	if _lan_hint_lbl != null:
		_lan_hint_lbl.text = "✓ Đã tìm thấy Phòng Hotspot #%s tại %s — Bấm VÀO PHÒNG ngay!" % [code, addr]
		_lan_hint_lbl.add_theme_color_override("font_color", Color(0.46, 0.98, 0.64))

func _on_resized() -> void:
	_apply_safe_area(); queue_redraw()

func _on_commander_selected(cmd_id: int) -> void:
	GameSession.player_commander = cmd_id; GameSession.bot_commander = (cmd_id + 1) % CMD_IDS.size(); _refresh_commander_cards(); _vibrate_tap()

func _on_difficulty_selected(diff_id: int) -> void:
	GameSession.bot_difficulty = diff_id; _refresh_difficulty_buttons(); _vibrate_tap()

func _on_start_online(is_create: bool) -> void:
	GameSession.create_room = is_create
	if is_create and _server_input != null and not _server_input.text.strip_edges().begins_with("ws://") and not _server_input.text.strip_edges().begins_with("wss://"):
		_server_input.text = ""
	_launch_match(&"online_1v1", "res://scenes/Match1v1.tscn")

func _launch_match(mode: StringName, scene_path: String) -> void:
	if _lan_finder != null: _lan_finder.stop_beacon()
	_sync_online_inputs(); GameSession.match_mode = mode; _vibrate_tap()
	var err: Error = get_tree().change_scene_to_file(scene_path)
	if err != OK: push_error("MainMenuView: Không thể mở scene %s (err=%d)" % [scene_path, err])

func _vibrate_tap() -> void:
	var os_name: String = OS.get_name()
	if os_name == "Android" or os_name == "iOS": Input.vibrate_handheld(22)
