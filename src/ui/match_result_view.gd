class_name MatchResultView
extends Control

# Màn hình Tổng kết Thắng / Thua sau trận 1v1 (AOE-style Comparison Table + Mobile Safe Area).

const MATCH_SCENE_PATH: String = "res://scenes/Match1v1.tscn"
const MAIN_MENU_SCENE_PATH: String = "res://scenes/MainMenu.tscn"
const MIN_BUTTON_SIZE: Vector2 = Vector2(280.0, 60.0)
const CARD_MAX_WIDTH: float = 880.0
const COLOR_GOLD: Color = Color(1.0, 0.84, 0.24, 1.0)
const COLOR_CRIMSON: Color = Color(0.96, 0.25, 0.29, 1.0)
const COLOR_BLUE_TEAM: Color = Color(0.36, 0.73, 1.0, 1.0)
const COLOR_RED_TEAM: Color = Color(1.0, 0.43, 0.43, 1.0)
const COLOR_TEXT_MAIN: Color = Color(0.95, 0.96, 0.99, 1.0)
const COLOR_TEXT_MUTED: Color = Color(0.72, 0.77, 0.85, 1.0)
const STAT_TITLES: Array[String] = ["Quân lính đã chiêu mộ", "Quân địch tiêu diệt", "Tổng Vàng thu thập", "Công trình phá hủy"]
const BLUE_STAT_KEYS: Array[String] = ["blue_units_trained", "blue_units_killed", "blue_gold", "blue_buildings_razed"]
const RED_STAT_KEYS: Array[String] = ["red_units_trained", "red_units_killed", "red_gold", "red_buildings_razed"]

var _safe_margin: MarginContainer = null
var _main_card: VBoxContainer = null
var _accent_glow: ColorRect = null
var _header_panel: PanelContainer = null
var _banner_label: Label = null
var _subtitle_label: Label = null
var _blue_header_label: Label = null
var _red_header_label: Label = null
var _blue_value_labels: Array[Label] = []
var _red_value_labels: Array[Label] = []
var _blue_ratio_bars: Array[ColorRect] = []
var _red_ratio_bars: Array[ColorRect] = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Engine.time_scale = 1.0
	if get_tree() != null:
		get_tree().paused = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	_apply_safe_area_margins()
	if not resized.is_connected(_apply_safe_area_margins):
		resized.connect(_apply_safe_area_margins)
	refresh_from_session()
	if is_inside_tree():
		_main_card.modulate.a = 0.15
		create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).tween_property(_main_card, "modulate:a", 1.0, 0.25)

func _build_ui() -> void:
	var bg: ColorRect = ColorRect.new()
	bg.color = Color(0.06, 0.08, 0.11, 1.0); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_accent_glow = ColorRect.new()
	_accent_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE; _accent_glow.anchor_right = 1.0; _accent_glow.offset_bottom = 220.0
	add_child(_accent_glow)
	_safe_margin = MarginContainer.new()
	_safe_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_safe_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_safe_margin)
	_main_card = _make_vbox(14)
	_main_card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER; _main_card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_main_card.custom_minimum_size = Vector2(CARD_MAX_WIDTH, 0.0)
	_safe_margin.add_child(_main_card)
	_header_panel = PanelContainer.new()
	_main_card.add_child(_header_panel)
	var header_vbox: VBoxContainer = _make_vbox(6)
	_header_panel.add_child(header_vbox)
	_banner_label = _make_label("", 36, COLOR_GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	_banner_label.add_theme_constant_override("outline_size", 6)
	_banner_label.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.08, 0.95))
	_subtitle_label = _make_label("", 17, COLOR_TEXT_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	header_vbox.add_child(_banner_label); header_vbox.add_child(_subtitle_label)
	var table_panel: PanelContainer = PanelContainer.new()
	table_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.11, 0.14, 0.19, 0.96), Color(0.28, 0.35, 0.46, 0.85), 2, 12, 18.0, 14.0))
	_main_card.add_child(table_panel)
	var table_vbox: VBoxContainer = _make_vbox(8)
	table_panel.add_child(table_vbox)
	var hdr_row: HBoxContainer = HBoxContainer.new()
	table_vbox.add_child(hdr_row)
	hdr_row.add_child(_make_label("HẠNG MỤC THỐNG KÊ", 15, COLOR_TEXT_MUTED, HORIZONTAL_ALIGNMENT_LEFT, 1.5))
	_blue_header_label = _make_label("Phe Xanh [Bạn]", 17, COLOR_BLUE_TEAM, HORIZONTAL_ALIGNMENT_CENTER, 1.0)
	_red_header_label = _make_label("Phe Đỏ [Đối Thủ]", 17, COLOR_RED_TEAM, HORIZONTAL_ALIGNMENT_CENTER, 1.0)
	hdr_row.add_child(_blue_header_label); hdr_row.add_child(_red_header_label)
	var divider: ColorRect = ColorRect.new()
	divider.custom_minimum_size = Vector2(0.0, 2.0); divider.color = Color(0.26, 0.32, 0.42, 0.75); divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	table_vbox.add_child(divider)
	for i: int in range(STAT_TITLES.size()):
		_build_stat_row(table_vbox, i)
	var btn_row: HBoxContainer = HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 24)
	_main_card.add_child(btn_row)
	btn_row.add_child(_make_action_button("🔄 CHƠI LẠI NGAY", Color(0.15, 0.44, 0.27, 1.0), Color(0.32, 0.82, 0.50, 1.0), MATCH_SCENE_PATH))
	btn_row.add_child(_make_action_button("🏠 VỀ MENU CHÍNH", Color(0.19, 0.24, 0.34, 1.0), Color(0.46, 0.57, 0.75, 1.0), MAIN_MENU_SCENE_PATH))

func _build_stat_row(p_parent: VBoxContainer, p_idx: int) -> void:
	var row_bg: Color = Color(0.14, 0.18, 0.24, 0.92) if p_idx % 2 == 0 else Color(0.12, 0.15, 0.21, 0.92)
	var row_panel: PanelContainer = PanelContainer.new()
	row_panel.add_theme_stylebox_override("panel", _make_panel_style(row_bg, Color(0.22, 0.28, 0.38, 0.65), 1, 8, 14.0, 8.0))
	p_parent.add_child(row_panel)
	var row_vbox: VBoxContainer = _make_vbox(5)
	row_panel.add_child(row_vbox)
	var top_line: HBoxContainer = HBoxContainer.new()
	row_vbox.add_child(top_line)
	top_line.add_child(_make_label(STAT_TITLES[p_idx], 17, COLOR_TEXT_MAIN, HORIZONTAL_ALIGNMENT_LEFT, 1.5))
	var b_lbl: Label = _make_label("0", 20, COLOR_BLUE_TEAM, HORIZONTAL_ALIGNMENT_CENTER, 1.0)
	var r_lbl: Label = _make_label("0", 20, COLOR_RED_TEAM, HORIZONTAL_ALIGNMENT_CENTER, 1.0)
	top_line.add_child(b_lbl); top_line.add_child(r_lbl)
	_blue_value_labels.append(b_lbl); _red_value_labels.append(r_lbl)
	var bar_box: HBoxContainer = HBoxContainer.new()
	bar_box.custom_minimum_size = Vector2(0.0, 5.0); bar_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_box.add_theme_constant_override("separation", 3)
	row_vbox.add_child(bar_box)
	var b_bar: ColorRect = ColorRect.new(); b_bar.color = COLOR_BLUE_TEAM; b_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE; b_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var r_bar: ColorRect = ColorRect.new(); r_bar.color = COLOR_RED_TEAM; r_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE; r_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar_box.add_child(b_bar); bar_box.add_child(r_bar)
	_blue_ratio_bars.append(b_bar); _red_ratio_bars.append(r_bar)

func refresh_from_session() -> void:
	if _banner_label == null:
		return
	var res: Dictionary = GameSession.last_result
	var winner_team: int = int(res.get("winner_team", SimTypes.Team.BLUE))
	var player_team: int = int(res.get("player_team", SimTypes.Team.BLUE))
	var is_victory: bool = (winner_team == player_team)
	var reason_text: String = String(res.get("reason", "Kết thúc trận đấu")).strip_edges()
	if reason_text.is_empty():
		reason_text = "Kết thúc trận đấu"
	var accent: Color = COLOR_GOLD if is_victory else COLOR_CRIMSON
	_banner_label.text = "🏆 CHIẾN THẮNG HUY HOÀNG!" if is_victory else "💥 THẤT THỦ CHIẾN TRƯỜNG"
	_banner_label.add_theme_color_override("font_color", accent)
	_subtitle_label.text = "%s   •   %s" % [reason_text, _format_duration(maxf(0.0, float(res.get("duration_sec", 0.0))))]
	_accent_glow.color = Color(accent.r, accent.g, accent.b, 0.13)
	_header_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.11, 0.13, 0.18, 0.96), accent, 2, 12, 20.0, 12.0))
	var player_is_blue: bool = (player_team == SimTypes.Team.BLUE)
	_blue_header_label.text = "Phe Xanh [Bạn]" if player_is_blue else "Phe Xanh [Đối Thủ]"
	_red_header_label.text = "Phe Đỏ [Đối Thủ]" if player_is_blue else "Phe Đỏ [Bạn]"
	for i: int in range(STAT_TITLES.size()):
		var b_val: int = maxi(0, int(res.get(BLUE_STAT_KEYS[i], 0)))
		var r_val: int = maxi(0, int(res.get(RED_STAT_KEYS[i], 0)))
		_blue_value_labels[i].text = ("★ %d" % b_val) if b_val > r_val else str(b_val)
		_red_value_labels[i].text = ("★ %d" % r_val) if r_val > b_val else str(r_val)
		_blue_value_labels[i].add_theme_color_override("font_color", COLOR_GOLD if b_val > r_val else COLOR_BLUE_TEAM)
		_red_value_labels[i].add_theme_color_override("font_color", COLOR_GOLD if r_val > b_val else COLOR_RED_TEAM)
		var total: float = float(b_val + r_val)
		_blue_ratio_bars[i].size_flags_stretch_ratio = 1.0 if total <= 0.0 else clampf(float(b_val) / total, 0.06, 0.94)
		_red_ratio_bars[i].size_flags_stretch_ratio = 1.0 if total <= 0.0 else clampf(float(r_val) / total, 0.06, 0.94)

func _apply_safe_area_margins() -> void:
	if _safe_margin == null or _main_card == null:
		return
	var inset_l: float = 0.0; var inset_t: float = 0.0; var inset_r: float = 0.0; var inset_b: float = 0.0
	var win_size: Vector2i = DisplayServer.window_get_size()
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var view_size: Vector2 = get_viewport_rect().size if is_inside_tree() else Vector2(1280.0, 720.0)
	if win_size.x > 0 and win_size.y > 0 and safe.size.x > 0 and safe.size.y > 0:
		if safe.position.x >= 0 and safe.position.y >= 0 and safe.end.x <= win_size.x and safe.end.y <= win_size.y:
			var sx: float = view_size.x / float(win_size.x); var sy: float = view_size.y / float(win_size.y)
			inset_l = clampf(float(safe.position.x) * sx, 0.0, 96.0); inset_t = clampf(float(safe.position.y) * sy, 0.0, 48.0)
			inset_r = clampf(float(win_size.x - safe.end.x) * sx, 0.0, 96.0); inset_b = clampf(float(win_size.y - safe.end.y) * sy, 0.0, 48.0)
	var ml: int = int(round(28.0 + inset_l)); var mr: int = int(round(28.0 + inset_r))
	_safe_margin.add_theme_constant_override("margin_left", ml); _safe_margin.add_theme_constant_override("margin_right", mr)
	_safe_margin.add_theme_constant_override("margin_top", int(round(18.0 + inset_t)))
	_safe_margin.add_theme_constant_override("margin_bottom", int(round(18.0 + inset_b)))
	_main_card.custom_minimum_size = Vector2(minf(CARD_MAX_WIDTH, maxf(480.0, view_size.x - float(ml + mr))), 0.0)

func _make_vbox(p_sep: int) -> VBoxContainer:
	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", p_sep)
	return vb

func _make_label(p_text: String, p_size: int, p_color: Color, p_align: HorizontalAlignment, p_ratio: float = 0.0) -> Label:
	var lbl: Label = Label.new()
	lbl.text = p_text; lbl.horizontal_alignment = p_align; lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", p_size); lbl.add_theme_color_override("font_color", p_color)
	if p_ratio > 0.0:
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; lbl.size_flags_stretch_ratio = p_ratio
	return lbl

func _make_panel_style(p_bg: Color, p_border: Color, p_bw: int, p_rad: int, p_mx: float, p_my: float) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = p_bg; sb.border_color = p_border
	sb.set_border_width_all(p_bw); sb.set_corner_radius_all(p_rad)
	sb.content_margin_left = p_mx; sb.content_margin_right = p_mx; sb.content_margin_top = p_my; sb.content_margin_bottom = p_my
	return sb

func _make_action_button(p_text: String, p_bg: Color, p_border: Color, p_scene_path: String) -> Button:
	var btn: Button = Button.new()
	btn.text = p_text; btn.custom_minimum_size = MIN_BUTTON_SIZE; btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 19); btn.add_theme_color_override("font_color", COLOR_TEXT_MAIN)
	btn.add_theme_color_override("font_hover_color", Color.WHITE); btn.add_theme_color_override("font_pressed_color", COLOR_GOLD)
	btn.add_theme_stylebox_override("normal", _make_panel_style(p_bg, p_border, 2, 10, 18.0, 10.0))
	btn.add_theme_stylebox_override("hover", _make_panel_style(p_bg.lightened(0.14), p_border.lightened(0.18), 2, 10, 18.0, 10.0))
	btn.add_theme_stylebox_override("pressed", _make_panel_style(p_bg.darkened(0.16), COLOR_GOLD, 2, 10, 18.0, 10.0))
	btn.pressed.connect(_navigate_to.bind(p_scene_path))
	return btn

func _format_duration(p_seconds: float) -> String:
	var total_sec: int = maxi(0, int(round(p_seconds)))
	return "%02d:%02d" % [int(floor(float(total_sec) / 60.0)), total_sec % 60]

func _navigate_to(p_scene_path: String) -> void:
	if OS.get_name() == "Android" or OS.get_name() == "iOS":
		Input.vibrate_handheld(25)
	if get_tree() != null:
		var _err: Error = get_tree().change_scene_to_file(p_scene_path)
