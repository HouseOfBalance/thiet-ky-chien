class_name MatchHUD
extends Control

# HUD Chiến Trận 1v1 chuẩn Safe Area Mobile (100% Static Typing, 0 GC churn, <= 248 dòng).
signal commander_skill_pressed()
signal jump_home_pressed()
signal exit_menu_pressed()

const TOAST_DURATION: float = 2.5
const TOAST_FADE_SEC: float = 0.9
const HOME_BTN_SIZE: Vector2 = Vector2(54.0, 54.0)
const SKILL_BTN_SIZE: Vector2 = Vector2(82.0, 72.0)
const MENU_BTN_SIZE: Vector2 = Vector2(52.0, 52.0)
const BASE_SAFE_MARGIN: Vector4i = Vector4i(12, 10, 12, 10)
const AGE_LABELS: Array[String] = ["ĐỜI I", "ĐỜI II", "ĐỜI III"]
const AGE_COLORS: Array[Color] = [Color(0.86, 0.90, 0.96), Color(0.50, 0.88, 1.0), Color(1.0, 0.84, 0.28)]
const SKILL_TITLES: Array[String] = ["⚔ Hống Chiến", "✨ Thánh Thuẫn", "🔥 Mưa Hỏa Tiễn"]
const ECON_METHODS: Array[StringName] = [&"get_team_economy", &"get_team_econ", &"get_econ", &"get_economy"]
const ECON_ARRAYS: Array[StringName] = [&"econ", &"team_econ", &"team_economies", &"economies", &"econs", &"team_economy"]
const ECON_SUBS: Array[StringName] = [&"economy", &"economy_sim", &"econ_sim", &"economy_ctrl", &"building_sim", &"match_sim"]

var _is_built: bool = false
var _safe_margin: MarginContainer = null
var _top_panel: PanelContainer = null
var _rations_lbl: Label = null
var _gold_lbl: Label = null
var _age_lbl: Label = null
var _pop_lbl: Label = null
var _timer_lbl: Label = null
var _net_sep: Label = null
var _net_lbl: Label = null
var _toast_panel: PanelContainer = null
var _toast_label: Label = null
var _home_btn: Button = null
var _skill_btn: Button = null
var _menu_btn: Button = null
var _top_normal_style: StyleBoxFlat = null
var _top_bloodlust_style: StyleBoxFlat = null
var _toast_style: StyleBoxFlat = null
var _skill_styles: Array[StyleBoxFlat] = []
var _fallback_econ: EconomyTypes.TeamEconomy = EconomyTypes.TeamEconomy.new()
var _pad_cache: Vector4i = Vector4i(-1, -1, -1, -1)
var _toast_timer: float = 0.0
var _cache: PackedInt32Array = PackedInt32Array([-1, -1, -1, -1, -1, -1, -1])
var _cached_net_status: String = "__init__"

func _ready() -> void:
	setup()
func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED or what == NOTIFICATION_ENTER_TREE:
		_apply_safe_area()
func _process(delta: float) -> void:
	if _toast_timer <= 0.0 or _toast_panel == null:
		return
	_toast_timer = maxf(0.0, _toast_timer - delta); _toast_panel.visible = _toast_timer > 0.0
	if _toast_timer > 0.0:
		_toast_panel.modulate.a = clampf(_toast_timer / TOAST_FADE_SEC, 0.0, 1.0)

func setup() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _is_built:
		_apply_safe_area()
		return
	_is_built = true
	_top_normal_style = _make_box(Color(0.06, 0.08, 0.12, 0.88), Color(0.30, 0.38, 0.48, 0.85), 1, 9, 10, 6)
	_top_bloodlust_style = _make_box(Color(0.16, 0.05, 0.07, 0.92), Color(0.96, 0.24, 0.26, 0.95), 2, 9, 10, 6, Color(0.95, 0.18, 0.20, 0.35), 5)
	_toast_style = _make_box(Color(0.06, 0.08, 0.13, 0.92), Color(1.0, 0.86, 0.32, 0.92), 2, 10, 16, 8, Color(0.0, 0.0, 0.0, 0.45), 6)
	_skill_styles.assign([
		_make_box(Color(0.11, 0.13, 0.17, 0.88), Color(0.26, 0.30, 0.38, 0.80), 2, 10, 6, 5), _make_box(Color(0.12, 0.15, 0.21, 0.92), Color(0.34, 0.42, 0.54, 0.88), 2, 10, 6, 5),
		_make_box(Color(0.28, 0.21, 0.07, 0.96), Color(1.0, 0.84, 0.20, 1.0), 3, 10, 6, 5, Color(1.0, 0.80, 0.16, 0.46), 7), _make_box(Color(0.09, 0.24, 0.32, 0.96), Color(0.38, 0.92, 1.0, 1.0), 3, 10, 6, 5, Color(0.28, 0.88, 1.0, 0.42), 6),
	])
	_safe_margin = MarginContainer.new(); _safe_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_safe_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(_safe_margin)
	_build_top_bar(); _build_toast_banner(); _build_bottom_right_cluster(); _apply_safe_area()

func sync_match_hud(world: SimulationWorld, player_team: int, skill_aiming: bool, net_status: String = "") -> void:
	if not _is_built:
		setup()
	var econ: EconomyTypes.TeamEconomy = _resolve_team_economy(world, player_team)
	var rations_i: int = floori(maxf(0.0, econ.rations))
	if rations_i != _cache[0]:
		_cache[0] = rations_i; _rations_lbl.text = "🌾 Lương: %d" % rations_i
	var gold_i: int = floori(maxf(0.0, econ.gold))
	if gold_i != _cache[1]:
		_cache[1] = gold_i; _gold_lbl.text = "🪙 Vàng: %d" % gold_i
	var pct: int = clampi(roundi(clampf(econ.age_timer / maxf(0.01, econ.age_duration), 0.0, 1.0) * 100.0), 0, 99)
	var age_key: int = (1000 + econ.researching_age * 100 + pct) if econ.researching_age > 0 else clampi(econ.age, 1, 3)
	if age_key != _cache[2]:
		_cache[2] = age_key
		if econ.researching_age > 0:
			_age_lbl.text = "Đang lên Đời... %d%%" % pct; _age_lbl.add_theme_color_override(&"font_color", Color(0.46, 0.92, 1.0))
		else:
			var a_idx: int = clampi(econ.age, 1, 3) - 1
			_age_lbl.text = AGE_LABELS[a_idx]; _age_lbl.add_theme_color_override(&"font_color", AGE_COLORS[a_idx])
	var pop: int = world.get_team_alive_count(player_team) if world != null else 0
	if pop != _cache[3]:
		_cache[3] = pop; _pop_lbl.text = "Quân: %d/%d" % [pop, SimTypes.MAX_UNITS_PER_TEAM]
		_pop_lbl.add_theme_color_override(&"font_color", Color(1.0, 0.46, 0.36) if pop >= SimTypes.MAX_UNITS_PER_TEAM - 6 else Color(0.88, 0.95, 1.0))
	var sec_total: int = maxi(0, floori(world.sim_time)) if world != null else 0
	var bloodlust: bool = _resolve_bloodlust(world) if world != null else false
	var bl_int: int = 1 if bloodlust else 0
	if bl_int != _cache[4]:
		_cache[4] = bl_int; _top_panel.add_theme_stylebox_override(&"panel", _top_bloodlust_style if bloodlust else _top_normal_style)
		_timer_lbl.add_theme_color_override(&"font_color", Color(1.0, 0.25, 0.28) if bloodlust else Color(0.92, 0.96, 1.0))
	var time_key: int = (sec_total << 1) | bl_int
	if time_key != _cache[5]:
		_cache[5] = time_key; var mm: int = sec_total / 60; var ss: int = sec_total % 60
		_timer_lbl.text = ("🔥 HUYẾT CHIẾN (+50%% Phá Nhà) · %02d:%02d" % [mm, ss]) if bloodlust else ("⏱ %02d:%02d" % [mm, ss])
	if net_status != _cached_net_status:
		_cached_net_status = net_status; var has_net: bool = not net_status.is_empty()
		_net_sep.visible = has_net; _net_lbl.visible = has_net
		if has_net:
			_net_lbl.text = net_status
			var warn_net: bool = net_status.contains("...") or net_status.contains("lại") or net_status.contains("Mất")
			_net_lbl.add_theme_color_override(&"font_color", Color(1.0, 0.74, 0.28) if warn_net else Color(0.46, 0.94, 0.68))
	_sync_skill_button(econ, skill_aiming)

func show_banner_toast(msg: String, col: Color = Color(1.0, 0.86, 0.32)) -> void:
	if not _is_built:
		setup()
	_toast_label.text = msg; _toast_label.add_theme_color_override(&"font_color", col)
	_toast_style.border_color = Color(col.r, col.g, col.b, 0.92)
	_toast_timer = TOAST_DURATION; _toast_panel.modulate.a = 1.0; _toast_panel.visible = true

func _build_top_bar() -> void:
	_top_panel = PanelContainer.new(); _top_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; _top_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_top_panel.add_theme_stylebox_override(&"panel", _top_normal_style); _safe_margin.add_child(_top_panel)
	var row: HBoxContainer = HBoxContainer.new(); row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 7); _top_panel.add_child(row)
	var sc: Color = Color(0.50, 0.58, 0.68)
	_rations_lbl = _make_lbl("🌾 Lương: 280", 13, Color(0.98, 0.88, 0.48), row); var _s1: Label = _make_lbl("·", 13, sc, row)
	_gold_lbl = _make_lbl("🪙 Vàng: 150", 13, Color(1.0, 0.82, 0.24), row); var _s2: Label = _make_lbl("·", 13, sc, row)
	_age_lbl = _make_lbl("ĐỜI I", 13, AGE_COLORS[0], row); var _s3: Label = _make_lbl("·", 13, sc, row)
	_pop_lbl = _make_lbl("Quân: 0/70", 13, Color(0.88, 0.95, 1.0), row); var _s4: Label = _make_lbl("·", 13, sc, row)
	_timer_lbl = _make_lbl("⏱ 00:00", 13, Color(0.92, 0.96, 1.0), row)
	_net_sep = _make_lbl("·", 13, sc, row); _net_lbl = _make_lbl("", 12, Color(0.46, 0.94, 0.68), row)
	_net_sep.visible = false; _net_lbl.visible = false
func _build_toast_banner() -> void:
	var holder: MarginContainer = MarginContainer.new(); holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER; holder.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	holder.add_theme_constant_override(&"margin_top", 52); _safe_margin.add_child(holder)
	_toast_panel = PanelContainer.new(); _toast_panel.visible = false; _toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.add_theme_stylebox_override(&"panel", _toast_style); holder.add_child(_toast_panel)
	_toast_label = _make_lbl("", 16, Color(1.0, 0.86, 0.32), _toast_panel)
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
func _build_bottom_right_cluster() -> void:
	var col: VBoxContainer = VBoxContainer.new(); col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.size_flags_horizontal = Control.SIZE_SHRINK_END; col.size_flags_vertical = Control.SIZE_SHRINK_END
	col.alignment = BoxContainer.ALIGNMENT_END; col.add_theme_constant_override(&"separation", 6); _safe_margin.add_child(col)
	var util_row: HBoxContainer = HBoxContainer.new(); util_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	util_row.alignment = BoxContainer.ALIGNMENT_END; util_row.add_theme_constant_override(&"separation", 6); col.add_child(util_row)
	var home_n: StyleBoxFlat = _make_box(Color(0.13, 0.21, 0.33, 0.94), Color(0.46, 0.64, 0.88, 0.92), 2, 8, 5, 4)
	var home_p: StyleBoxFlat = _make_box(Color(0.20, 0.30, 0.46, 0.98), Color(0.86, 0.92, 1.0, 1.0), 2, 8, 5, 4)
	_home_btn = _make_btn("JumpHomeBtn", "🏰 Thành", HOME_BTN_SIZE, 11, home_n, home_p, util_row); _home_btn.pressed.connect(_on_home_pressed)
	var menu_n: StyleBoxFlat = _make_box(Color(0.18, 0.14, 0.18, 0.92), Color(0.56, 0.44, 0.56, 0.88), 2, 8, 5, 4)
	var menu_p: StyleBoxFlat = _make_box(Color(0.28, 0.20, 0.26, 0.98), Color(0.92, 0.72, 0.82, 1.0), 2, 8, 5, 4)
	_menu_btn = _make_btn("ExitMenuBtn", "🏳 Menu", MENU_BTN_SIZE, 11, menu_n, menu_p, util_row); _menu_btn.pressed.connect(_on_menu_pressed)
	_skill_btn = _make_btn("CommanderSkillBtn", "Chiêu Tướng\n(Cần Đời II)", SKILL_BTN_SIZE, 11, _skill_styles[0], _skill_styles[0], col)
	_skill_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _skill_btn.disabled = true; _skill_btn.pressed.connect(_on_skill_pressed)
func _sync_skill_button(econ: EconomyTypes.TeamEconomy, skill_aiming: bool) -> void:
	var cmd_id: int = clampi(econ.commander_id, 0, SKILL_TITLES.size() - 1)
	var cd_sec: int = ceili(econ.skill_cooldown) if econ.skill_cooldown > 0.05 else 0
	var mode: int = 0 if econ.age < 2 else (3 if skill_aiming else (1 if cd_sec > 0 else 2))
	var key: int = (mode << 20) | (cmd_id << 16) | mini(cd_sec, 9999)
	if key == _cache[6]:
		return
	_cache[6] = key; _skill_btn.disabled = (mode == 0 or mode == 1)
	var st: StyleBoxFlat = _skill_styles[mode]
	for sb_k: StringName in [&"normal", &"hover", &"pressed", &"disabled"]:
		_skill_btn.add_theme_stylebox_override(sb_k, st)
	var fcol: Color = Color(0.62, 0.68, 0.76) if mode == 0 else (Color(0.76, 0.82, 0.90) if mode == 1 else (Color(0.68, 0.96, 1.0) if mode == 3 else Color(1.0, 0.95, 0.60)))
	for fc_k: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_disabled_color"]:
		_skill_btn.add_theme_color_override(fc_k, fcol)
	var title: String = SKILL_TITLES[cmd_id]
	_skill_btn.text = "Chiêu Tướng\n(Cần Đời II)" if mode == 0 else (("%s\n%ds" % [title, cd_sec]) if mode == 1 else (("%s\nCHẠM BẢN ĐỒ..." % title) if mode == 3 else ("%s\nSẴN SÀNG!" % title)))

func _resolve_team_economy(world: SimulationWorld, team: int) -> EconomyTypes.TeamEconomy:
	if world == null:
		return _fallback_econ
	var direct: EconomyTypes.TeamEconomy = _extract_econ(world, team)
	if direct != null:
		return direct
	for sub_k: StringName in ECON_SUBS:
		var sub: Variant = world.get(sub_k)
		if sub is Object and _extract_econ(sub as Object, team) != null:
			return _extract_econ(sub as Object, team)
	return _fallback_econ
func _extract_econ(obj: Object, team: int) -> EconomyTypes.TeamEconomy:
	for m: StringName in ECON_METHODS:
		if obj.has_method(m) and obj.call(m, team) is EconomyTypes.TeamEconomy:
			return obj.call(m, team) as EconomyTypes.TeamEconomy
	for k: StringName in ECON_ARRAYS:
		var v: Variant = obj.get(k)
		if v is Array and team >= 0 and team < (v as Array).size() and (v as Array)[team] is EconomyTypes.TeamEconomy:
			return (v as Array)[team] as EconomyTypes.TeamEconomy
	var side: Variant = obj.get(&"blue_econ" if team == SimTypes.Team.BLUE else &"red_econ")
	return (side as EconomyTypes.TeamEconomy) if side is EconomyTypes.TeamEconomy else null
func _resolve_bloodlust(world: SimulationWorld) -> bool:
	if typeof(world.get(&"bloodlust_active")) == TYPE_BOOL:
		return bool(world.get(&"bloodlust_active"))
	for sub_k: StringName in ECON_SUBS:
		var sub: Variant = world.get(sub_k)
		if sub is Object and typeof((sub as Object).get(&"bloodlust_active")) == TYPE_BOOL:
			return bool((sub as Object).get(&"bloodlust_active"))
	return world.sim_time >= EconomyTypes.BLOODLUST_START_SEC
func _make_box(bg: Color, border: Color, bw: int, rad: int, px: int, py: int, scol: Color = Color.TRANSPARENT, ssz: int = 0) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new(); sb.bg_color = bg; sb.border_color = border
	sb.set_border_width_all(bw); sb.set_corner_radius_all(rad)
	sb.content_margin_left = float(px); sb.content_margin_right = float(px); sb.content_margin_top = float(py); sb.content_margin_bottom = float(py)
	if ssz > 0:
		sb.shadow_color = scol; sb.shadow_size = ssz
	return sb
func _make_lbl(txt: String, fsize: int, col: Color, parent: Control) -> Label:
	var lbl: Label = Label.new(); lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE; lbl.text = txt
	lbl.add_theme_font_size_override(&"font_size", fsize); lbl.add_theme_color_override(&"font_color", col)
	lbl.add_theme_color_override(&"font_outline_color", Color(0.03, 0.04, 0.07, 0.95)); lbl.add_theme_constant_override(&"outline_size", 2)
	parent.add_child(lbl); return lbl
func _make_btn(bname: String, txt: String, min_sz: Vector2, fsize: int, norm: StyleBoxFlat, prs: StyleBoxFlat, parent: Control) -> Button:
	var btn: Button = Button.new(); btn.name = bname; btn.text = txt; btn.custom_minimum_size = min_sz
	btn.alignment = HORIZONTAL_ALIGNMENT_CENTER; btn.focus_mode = Control.FOCUS_NONE; btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.add_theme_font_size_override(&"font_size", fsize); btn.add_theme_color_override(&"font_color", Color(0.96, 0.97, 1.0))
	btn.add_theme_color_override(&"font_outline_color", Color(0.03, 0.04, 0.07, 0.95)); btn.add_theme_constant_override(&"outline_size", 2)
	btn.add_theme_stylebox_override(&"normal", norm); btn.add_theme_stylebox_override(&"hover", norm); btn.add_theme_stylebox_override(&"pressed", prs)
	parent.add_child(btn); return btn
func _apply_safe_area() -> void:
	if _safe_margin == null:
		return
	var pad: Vector4i = BASE_SAFE_MARGIN
	if DisplayServer.get_name() != "headless":
		var win: Vector2i = DisplayServer.window_get_size(); var safe: Rect2i = DisplayServer.get_display_safe_area()
		if win.x > 0 and win.y > 0 and safe.size.x > 0 and safe.size.y > 0:
			var vp: Vector2 = get_viewport_rect().size if is_inside_tree() else Vector2(1280.0, 720.0)
			var sx: float = (vp.x / float(win.x)) if vp.x > 0.0 else 1.0; var sy: float = (vp.y / float(win.y)) if vp.y > 0.0 else 1.0
			pad.x += roundi(clampf(float(maxi(0, safe.position.x)) * sx, 0.0, 120.0)); pad.y += roundi(clampf(float(maxi(0, safe.position.y)) * sy, 0.0, 64.0))
			pad.z += roundi(clampf(float(maxi(0, win.x - safe.end.x)) * sx, 0.0, 120.0)); pad.w += roundi(clampf(float(maxi(0, win.y - safe.end.y)) * sy, 0.0, 80.0))
	if pad != _pad_cache:
		_pad_cache = pad
		_safe_margin.add_theme_constant_override(&"margin_left", pad.x); _safe_margin.add_theme_constant_override(&"margin_top", pad.y)
		_safe_margin.add_theme_constant_override(&"margin_right", pad.z); _safe_margin.add_theme_constant_override(&"margin_bottom", pad.w)
func _on_home_pressed() -> void:
	jump_home_pressed.emit()
func _on_menu_pressed() -> void:
	exit_menu_pressed.emit()
func _on_skill_pressed() -> void:
	commander_skill_pressed.emit()
