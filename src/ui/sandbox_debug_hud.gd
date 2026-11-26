class_name SandboxDebugHUD
extends Control

# Debug HUD thu gọn thành 1 nút icon nhỏ mờ (48x48dp) ở góc trên phải để không che màn hình điện thoại;
# chạm vào mới bung ra FPS / Draw Calls / Spawn nhanh. Tắt mặc định 20:9 Safe Preview.

signal spawn_squad_requested(team: int, role: int)
signal spawn_140_stress_requested()
signal reset_requested()
signal flow_debug_toggled(enabled: bool)
signal bot_toggled(enabled: bool)

const TELEMETRY_REFRESH_SEC: float = 0.25
const MIN_BTN_SIZE: Vector2 = Vector2(48.0, 48.0)

var active_spawn_team: int = SimTypes.Team.BLUE
var _expanded: bool = false
var _flow_debug_enabled: bool = false
var _bot_enabled: bool = true
var _blue_count: int = 0
var _red_count: int = 0
var _sim_step_usec: int = 0
var _telemetry_elapsed: float = 0.0
var _initialized: bool = false

var _safe_margin: MarginContainer = null
var _drawer_panel: PanelContainer = null
var _toggle_icon_btn: Button = null
var _telemetry_label: Label = null
var _team_btn: Button = null
var _flow_btn: Button = null
var _bot_btn: Button = null

func _ready() -> void:
	if not _initialized:
		setup()
	else:
		_apply_safe_area()
	if not resized.is_connected(_apply_safe_area):
		resized.connect(_apply_safe_area)

func _process(delta: float) -> void:
	if not _initialized or not _expanded:
		return
	_telemetry_elapsed += delta
	if _telemetry_elapsed >= TELEMETRY_REFRESH_SEC:
		_telemetry_elapsed = 0.0; _refresh_telemetry_label()

func setup() -> void:
	if not _initialized:
		_initialized = true; _build_ui()
	_apply_safe_area()
	_drawer_panel.visible = _expanded
	_refresh_team_button(); _refresh_flow_button(); _refresh_bot_button(); _refresh_telemetry_label()

func set_expanded(p_expanded: bool) -> void:
	_expanded = p_expanded
	if _drawer_panel != null:
		_drawer_panel.visible = _expanded
	if _toggle_icon_btn != null:
		_toggle_icon_btn.modulate.a = 0.92 if _expanded else 0.42
		_toggle_icon_btn.text = "✕" if _expanded else "⚙"
	if _expanded:
		_refresh_telemetry_label()

func update_metrics(blue_count: int, red_count: int, sim_step_usec: int) -> void:
	_blue_count = maxi(0, blue_count); _red_count = maxi(0, red_count); _sim_step_usec = maxi(0, sim_step_usec)
	if _initialized and _expanded:
		_refresh_telemetry_label()

func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); mouse_filter = Control.MOUSE_FILTER_IGNORE
	_safe_margin = MarginContainer.new(); _safe_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_safe_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(_safe_margin)

	var top_hbox: HBoxContainer = HBoxContainer.new()
	top_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top_hbox.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top_hbox.alignment = BoxContainer.ALIGNMENT_END
	top_hbox.add_theme_constant_override("separation", 6); top_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_safe_margin.add_child(top_hbox)

	_drawer_panel = PanelContainer.new()
	_drawer_panel.visible = false
	_drawer_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_drawer_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_drawer_panel.add_theme_stylebox_override("panel", _make_box(Color(0.05, 0.07, 0.11, 0.90), Color(0.32, 0.42, 0.56, 0.85), 8.0, 6.0))
	top_hbox.add_child(_drawer_panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4); vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drawer_panel.add_child(vbox)

	_telemetry_label = Label.new(); _telemetry_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_telemetry_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_telemetry_label.add_theme_font_size_override("font_size", 12)
	_telemetry_label.add_theme_color_override("font_color", Color(0.92, 0.97, 1.0, 1.0))
	vbox.add_child(_telemetry_label)

	var bar: HFlowContainer = HFlowContainer.new()
	bar.alignment = FlowContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("h_separation", 5); bar.add_theme_constant_override("v_separation", 5)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE; vbox.add_child(bar)

	_team_btn = _add_btn(bar, "Spawn: XANH", 104.0, _on_team_btn_pressed)
	var role_names: Array[String] = ["+Khiên", "+Giáo", "+Cung", "+Kỵ", "+Nỏ", "+TuSĩ", "+ThiếtKỵ", "+Pháo"]
	for r_idx: int in range(role_names.size()):
		_add_btn(bar, role_names[r_idx], 58.0, _on_spawn_role_pressed.bind(r_idx))
	_add_btn(bar, "Full 140", 72.0, _on_stress_btn_pressed)
	_flow_btn = _add_toggle(bar, "Flow", 56.0, _flow_debug_enabled, _on_flow_btn_toggled)
	_bot_btn = _add_toggle(bar, "Bot: BẬT", 78.0, _bot_enabled, _on_bot_btn_toggled)
	_add_btn(bar, "Reset", 58.0, _on_reset_btn_pressed)
	_add_btn(bar, "🏠 Menu", 72.0, _on_menu_btn_pressed)

	_toggle_icon_btn = Button.new()
	_toggle_icon_btn.text = "⚙"
	_toggle_icon_btn.custom_minimum_size = MIN_BTN_SIZE
	_toggle_icon_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_toggle_icon_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	_toggle_icon_btn.focus_mode = Control.FOCUS_NONE
	_toggle_icon_btn.modulate = Color(1.0, 1.0, 1.0, 0.42)
	_toggle_icon_btn.add_theme_font_size_override("font_size", 20)
	var icon_box: StyleBoxFlat = _make_box(Color(0.08, 0.11, 0.16, 0.72), Color(0.40, 0.52, 0.68, 0.65), 6.0, 4.0)
	_toggle_icon_btn.add_theme_stylebox_override("normal", icon_box)
	_toggle_icon_btn.add_theme_stylebox_override("hover", icon_box)
	_toggle_icon_btn.add_theme_stylebox_override("pressed", icon_box)
	_toggle_icon_btn.pressed.connect(_on_toggle_icon_pressed)
	top_hbox.add_child(_toggle_icon_btn)

func _add_btn(parent: Container, label: String, min_w: float, cb: Callable) -> Button:
	var btn: Button = Button.new(); btn.text = label
	btn.custom_minimum_size = Vector2(maxf(min_w, 48.0), 48.0)
	btn.mouse_filter = Control.MOUSE_FILTER_STOP; btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 12)
	var st: StyleBoxFlat = _make_box(Color(0.16, 0.21, 0.30, 0.92), Color(0.42, 0.54, 0.70, 0.90))
	btn.add_theme_stylebox_override("normal", st); btn.add_theme_stylebox_override("hover", st); btn.add_theme_stylebox_override("pressed", st)
	if cb.is_valid():
		btn.pressed.connect(cb)
	parent.add_child(btn); return btn

func _add_toggle(parent: Container, label: String, min_w: float, init_val: bool, cb: Callable) -> Button:
	var btn: Button = _add_btn(parent, label, min_w, Callable())
	btn.toggle_mode = true; btn.set_pressed_no_signal(init_val); btn.toggled.connect(cb); return btn

func _make_box(bg: Color, border: Color, pad_x: float = 6.0, pad_y: float = 4.0) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new(); box.bg_color = bg; box.border_color = border
	box.set_border_width_all(1); box.set_corner_radius_all(8)
	box.content_margin_left = pad_x; box.content_margin_right = pad_x; box.content_margin_top = pad_y; box.content_margin_bottom = pad_y
	return box

func _apply_safe_area() -> void:
	if _safe_margin == null:
		return
	var vp: Vector2 = size if (size.x > 1.0 and size.y > 1.0) else Vector2(1280.0, 720.0)
	var ml: int = 10; var mt: int = 8; var mr: int = 10
	if DisplayServer.get_name() != "headless":
		var sr: Rect2i = DisplayServer.get_display_safe_area()
		var ws: Vector2i = DisplayServer.window_get_size()
		if sr.size.x > 0 and ws.x > 0 and ws.y > 0:
			var sx: float = vp.x / float(ws.x); var sy: float = vp.y / float(ws.y)
			ml += roundi(clampf(float(maxi(0, sr.position.x)) * sx, 0.0, 120.0))
			mr += roundi(clampf(float(maxi(0, ws.x - sr.end.x)) * sx, 0.0, 120.0))
			mt += roundi(clampf(float(maxi(0, sr.position.y)) * sy, 0.0, 64.0))
	_safe_margin.add_theme_constant_override("margin_left", ml)
	_safe_margin.add_theme_constant_override("margin_top", mt)
	_safe_margin.add_theme_constant_override("margin_right", mr)

func _refresh_telemetry_label() -> void:
	if _telemetry_label == null:
		return
	var fps: int = roundi(Engine.get_frames_per_second())
	var draws: int = int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	_telemetry_label.text = "FPS: %d | Draws: %d | Quân: Xanh %d - Đỏ %d (%d/%d) | Sim: %.2f ms" % [fps, draws, _blue_count, _red_count, _blue_count + _red_count, SimTypes.MAX_TOTAL_UNITS, float(_sim_step_usec) * 0.001]

func _refresh_team_button() -> void:
	if _team_btn != null:
		_team_btn.text = "Spawn: XANH" if active_spawn_team == SimTypes.Team.BLUE else "Spawn: ĐỎ"

func _refresh_flow_button() -> void:
	if _flow_btn != null:
		_flow_btn.text = "Flow: BẬT" if _flow_debug_enabled else "Flow: TẮT"

func _refresh_bot_button() -> void:
	if _bot_btn != null:
		_bot_btn.text = "Bot: BẬT" if _bot_enabled else "Bot: TẮT"

func _on_toggle_icon_pressed() -> void:
	set_expanded(not _expanded)
func _on_team_btn_pressed() -> void:
	active_spawn_team = SimTypes.Team.RED if active_spawn_team == SimTypes.Team.BLUE else SimTypes.Team.BLUE; _refresh_team_button()
func _on_spawn_role_pressed(role: int) -> void:
	spawn_squad_requested.emit(active_spawn_team, role)
func _on_stress_btn_pressed() -> void:
	spawn_140_stress_requested.emit()
func _on_flow_btn_toggled(enabled: bool) -> void:
	_flow_debug_enabled = enabled; _refresh_flow_button(); flow_debug_toggled.emit(enabled)
func _on_bot_btn_toggled(enabled: bool) -> void:
	_bot_enabled = enabled; _refresh_bot_button(); bot_toggled.emit(enabled)
func _on_reset_btn_pressed() -> void:
	reset_requested.emit()
func _on_menu_btn_pressed() -> void:
	if is_inside_tree():
		get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
