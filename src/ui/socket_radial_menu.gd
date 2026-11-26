class_name SocketRadialMenu
extends Control

# Menu tròn cảm ứng cho ô công trình: khởi tạo tĩnh 6 Button + 1 Label trong setup().
signal build_selected(socket_id: int, building_type: int)
signal train_selected(role: int)
signal age_up_selected(doctrine_id: int)

enum ActionKind { NONE = 0, BUILD = 1, TRAIN = 2, AGE_UP = 3 }
const MAX_SLOTS: int = 6
const BTN_SIZE: Vector2 = Vector2(144.0, 56.0)
const CENTER_SIZE: Vector2 = Vector2(96.0, 44.0)
const RING_RADIUS: float = 132.0
const SAFE_PAD: float = 18.0

var _initialized: bool = false
var _is_open: bool = false
var _socket_id: int = -1
var _active_count: int = 0
var _socket_screen_pos: Vector2 = Vector2.ZERO
var _hub_center: Vector2 = Vector2.ZERO
var _last_haptic_ms: int = -1000
var _buttons: Array[Button] = []
var _center_label: Label = null
var _slot_kinds: PackedInt32Array = PackedInt32Array()
var _slot_values: PackedInt32Array = PackedInt32Array()
var _style_normal: StyleBoxFlat = null
var _style_dim: StyleBoxFlat = null

func _ready() -> void:
	if not _initialized: setup()

func setup() -> void:
	if _initialized: return
	_initialized = true; set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false; mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_normal = _make_box(Color(0.10, 0.14, 0.21, 0.95), Color(0.88, 0.72, 0.34, 0.95))
	_style_dim = _make_box(Color(0.12, 0.12, 0.16, 0.90), Color(0.46, 0.42, 0.44, 0.78))
	var s_hover: StyleBoxFlat = _make_box(Color(0.16, 0.23, 0.34, 0.98), Color(0.98, 0.84, 0.44, 1.0))
	var s_press: StyleBoxFlat = _make_box(Color(0.22, 0.33, 0.22, 0.98), Color(1.0, 0.90, 0.52, 1.0))
	_slot_kinds.resize(MAX_SLOTS); _slot_values.resize(MAX_SLOTS); _buttons.clear()
	_center_label = Label.new()
	_center_label.name = "CenterTitleLabel"; _center_label.custom_minimum_size = CENTER_SIZE; _center_label.size = CENTER_SIZE
	_center_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _center_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_center_label.mouse_filter = Control.MOUSE_FILTER_IGNORE; _center_label.visible = false
	_center_label.add_theme_font_size_override("font_size", 12); _center_label.add_theme_constant_override("outline_size", 3)
	_center_label.add_theme_color_override("font_color", Color(0.97, 0.92, 0.76, 1.0))
	_center_label.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.07, 0.95)); add_child(_center_label)
	for i: int in range(MAX_SLOTS):
		_slot_kinds[i] = ActionKind.NONE; _slot_values[i] = 0
		var btn: Button = Button.new()
		btn.name = "RadialSlot%d" % i; btn.custom_minimum_size = BTN_SIZE; btn.size = BTN_SIZE
		btn.focus_mode = Control.FOCUS_NONE; btn.mouse_filter = Control.MOUSE_FILTER_STOP; btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.add_theme_font_size_override("font_size", 12); btn.add_theme_constant_override("outline_size", 3)
		btn.add_theme_color_override("font_outline_color", Color(0.04, 0.05, 0.08, 0.95))
		btn.add_theme_stylebox_override("normal", _style_normal); btn.add_theme_stylebox_override("hover", s_hover)
		btn.add_theme_stylebox_override("pressed", s_press); btn.visible = false
		btn.pressed.connect(_on_slot_pressed.bind(i)); add_child(btn); _buttons.append(btn)

func open_for_socket(world: SimulationWorld, player_team: int, socket_id: int, screen_pos: Vector2) -> void:
	if not _initialized: setup()
	var st: EconomyTypes.SocketState = _resolve_socket(world, socket_id) if world != null else null
	if st == null:
		close_menu(); return
	_active_count = 0
	var title: String = _fill_choices(world, player_team, st, _resolve_econ(world, player_team))
	if _active_count <= 0:
		close_menu(); return
	_socket_id = socket_id; _socket_screen_pos = screen_pos; _is_open = true
	visible = true; mouse_filter = Control.MOUSE_FILTER_STOP; _center_label.text = title
	_layout_radial(screen_pos); queue_redraw()

func close_menu() -> void:
	_is_open = false; _socket_id = -1; _active_count = 0
	visible = false; mouse_filter = Control.MOUSE_FILTER_IGNORE
	for btn: Button in _buttons:
		btn.visible = false
	if _center_label != null: _center_label.visible = false
	queue_redraw()
func is_open() -> bool:
	return _is_open
func _gui_input(event: InputEvent) -> void:
	if not _is_open: return
	if event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		accept_event(); close_menu()
func _draw() -> void:
	if not _is_open: return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.04, 0.07, 0.26), true)
	if _socket_screen_pos.distance_squared_to(_hub_center) > 16.0:
		draw_line(_socket_screen_pos, _hub_center, Color(0.92, 0.78, 0.40, 0.55), 2.0)
		draw_arc(_socket_screen_pos, 14.0, 0.0, TAU, 24, Color(0.96, 0.82, 0.42, 0.75), 2.0)
	draw_arc(_hub_center, RING_RADIUS, 0.0, TAU, 48, Color(0.88, 0.74, 0.36, 0.42), 2.0)
	for i: int in range(_active_count):
		draw_line(_hub_center, _buttons[i].position + BTN_SIZE * 0.5, Color(0.85, 0.72, 0.36, 0.32), 1.5)
	draw_circle(_hub_center, 44.0, Color(0.08, 0.11, 0.17, 0.93))
	draw_arc(_hub_center, 44.0, 0.0, TAU, 32, Color(0.92, 0.78, 0.40, 0.88), 2.0)
func _fill_choices(world: SimulationWorld, player_team: int, st: EconomyTypes.SocketState, econ: EconomyTypes.TeamEconomy) -> String:
	var age: int = econ.age if econ != null else 1
	var res_age: int = econ.researching_age if econ != null else 0
	if not st.is_alive():
		if st.kind == EconomyTypes.SocketKind.BASE_BUILD and st.team_owner == player_team:
			_push_build("Trại Bộ\n100🌾", EconomyTypes.BuildingType.BARRACKS, 1, econ); _push_build("Trường Bắn\n110🌾 20🪙", EconomyTypes.BuildingType.ARCHERY_RANGE, 1, econ)
			_push_build("Chuồng Ngựa\n130🌾 50🪙 (Đời II)", EconomyTypes.BuildingType.STABLE, 2, econ); _push_build("Thánh Đường\n140🌾 80🪙 (Đời II)", EconomyTypes.BuildingType.SANCTUM_SIEGE, 2, econ)
			_push_build("Tháp Canh\n95🌾 35🪙", EconomyTypes.BuildingType.WATCHTOWER, 1, econ); return "Ô Xây Dựng\n✕ Đóng"
		if st.kind == EconomyTypes.SocketKind.RESOURCE_MINE and (st.team_owner < 0 or st.team_owner == player_team):
			_push_build("Xây Trại Mỏ\n80🌾", EconomyTypes.BuildingType.MINE_CAMP, 1, econ); return "Mỏ Vàng\n✕ Đóng" if st.is_gold_mine else "Mỏ Lương\n✕ Đóng"
		if st.kind == EconomyTypes.SocketKind.HIGH_OUTPOST and (st.team_owner < 0 or st.team_owner == player_team):
			_push_build("Tháp Đồi Cao\n95🌾 35🪙", EconomyTypes.BuildingType.WATCHTOWER, 1, econ); return "Đồi Cao\n✕ Đóng"
		return ""
	if st.team_owner != player_team: return ""
	match st.building_type:
		EconomyTypes.BuildingType.KEEP:
			if age == 1 and res_age == 0:
				_push_age_up("Lên Đời II: Khiên Đồng\n260🌾 130🪙", EconomyTypes.AgeDoctrine.AGE2_BRONZE_SHIELD, 2, econ)
				_push_age_up("Lên Đời II: Đột Kích\n260🌾 130🪙", EconomyTypes.AgeDoctrine.AGE2_SWIFT_RAIDERS, 2, econ)
			elif age == 2 and res_age == 0:
				_push_age_up("Lên Đời III: Công Thành\n440🌾 300🪙", EconomyTypes.AgeDoctrine.AGE3_SIEGE_MASTERY, 3, econ)
				_push_age_up("Lên Đời III: Cận Vệ\n440🌾 300🪙", EconomyTypes.AgeDoctrine.AGE3_ROYAL_VALOR, 3, econ)
			if _team_has_building(world, player_team, EconomyTypes.BuildingType.BARRACKS):
				_push_train(world, "+Bộ Khiên", SimTypes.UnitRole.SHIELD, 1, econ)
			return "Thành Chính\n✕ Đóng"
		EconomyTypes.BuildingType.BARRACKS:
			_push_train(world, "+Bộ Khiên", SimTypes.UnitRole.SHIELD, 1, econ); _push_train(world, "+Giáo Dài", SimTypes.UnitRole.SPEAR, 1, econ); return "Trại Bộ\n✕ Đóng"
		EconomyTypes.BuildingType.ARCHERY_RANGE:
			_push_train(world, "+Cung Thủ", SimTypes.UnitRole.ARCHER, 1, econ); _push_train(world, "+Nỏ Thủ (Đ2)", SimTypes.UnitRole.CROSSBOW, 2, econ); return "Trường Bắn\n✕ Đóng"
		EconomyTypes.BuildingType.STABLE:
			_push_train(world, "+Kỵ Nhẹ (Đ2)", SimTypes.UnitRole.CAVALRY, 2, econ); _push_train(world, "+Thiết Kỵ (Đ3)", SimTypes.UnitRole.HEAVY_CAV, 3, econ); return "Chuồng Ngựa\n✕ Đóng"
		EconomyTypes.BuildingType.SANCTUM_SIEGE:
			_push_train(world, "+Tu Sĩ (Đ2)", SimTypes.UnitRole.MYSTIC, 2, econ); _push_train(world, "+Máy Bắn Đá (Đ3)", SimTypes.UnitRole.SIEGE, 3, econ); return "Thánh Đường\n✕ Đóng"
	return ""
func _push_build(label: String, btype: int, req_age: int, econ: EconomyTypes.TeamEconomy) -> void:
	var c: Vector2i = EconomyTypes.get_building_cost(btype)
	_push_slot(label, ActionKind.BUILD, btype, econ == null or (econ.age >= req_age and econ.rations >= float(c.x) and econ.gold >= float(c.y)))
func _push_age_up(label: String, doctrine: int, target_age: int, econ: EconomyTypes.TeamEconomy) -> void:
	var c: Vector2i = EconomyTypes.get_age_up_cost(target_age)
	_push_slot(label, ActionKind.AGE_UP, doctrine, econ == null or (econ.age >= target_age - 1 and econ.rations >= float(c.x) and econ.gold >= float(c.y)))
func _push_train(world: SimulationWorld, base_label: String, role: int, req_age: int, econ: EconomyTypes.TeamEconomy) -> void:
	var def: UnitDef = _resolve_unit_def(world, role)
	var final_age: int = maxi(req_age, def.required_age) if def != null else req_age
	var c_rat: int = def.cost_rations if def != null else 0
	var c_gold: int = def.cost_gold if def != null else 0
	var text: String = ("%s\n%d🌾%s" % [base_label, c_rat, (" %d🪙" % c_gold) if c_gold > 0 else ""]) if (def != null and c_rat > 0) else base_label
	_push_slot(text, ActionKind.TRAIN, role, econ == null or (econ.age >= final_age and econ.rations >= float(c_rat) and econ.gold >= float(c_gold)))
func _push_slot(label: String, kind: int, val: int, ready: bool) -> void:
	if _active_count >= MAX_SLOTS: return
	var btn: Button = _buttons[_active_count]
	_slot_kinds[_active_count] = kind; _slot_values[_active_count] = val; btn.text = label
	btn.add_theme_stylebox_override("normal", _style_normal if ready else _style_dim)
	btn.add_theme_color_override("font_color", Color(0.98, 0.96, 0.90, 1.0) if ready else Color(0.76, 0.72, 0.72, 0.92))
	_active_count += 1
func _layout_radial(screen_pos: Vector2) -> void:
	var safe_rect: Rect2 = _compute_safe_rect()
	var min_b: Vector2 = -CENTER_SIZE * 0.5
	var max_b: Vector2 = CENTER_SIZE * 0.5
	for i: int in range(_active_count):
		var a: float = _slot_angle(i, _active_count)
		var off: Vector2 = Vector2(cos(a), sin(a)) * RING_RADIUS
		min_b = Vector2(minf(min_b.x, off.x - BTN_SIZE.x * 0.5), minf(min_b.y, off.y - BTN_SIZE.y * 0.5))
		max_b = Vector2(maxf(max_b.x, off.x + BTN_SIZE.x * 0.5), maxf(max_b.y, off.y + BTN_SIZE.y * 0.5))
	var lo: Vector2 = safe_rect.position - min_b
	var hi: Vector2 = safe_rect.end - max_b
	_hub_center = Vector2(clampf(screen_pos.x, minf(lo.x, hi.x), maxf(lo.x, hi.x)), clampf(screen_pos.y, minf(lo.y, hi.y), maxf(lo.y, hi.y)))
	_center_label.size = CENTER_SIZE; _center_label.position = _hub_center - CENTER_SIZE * 0.5; _center_label.visible = true
	for i: int in range(MAX_SLOTS):
		var btn: Button = _buttons[i]
		btn.visible = i < _active_count
		if i < _active_count:
			var ang: float = _slot_angle(i, _active_count)
			var pos: Vector2 = _hub_center + Vector2(cos(ang), sin(ang)) * RING_RADIUS - BTN_SIZE * 0.5
			btn.size = BTN_SIZE
			btn.position = Vector2(clampf(pos.x, safe_rect.position.x, safe_rect.end.x - BTN_SIZE.x), clampf(pos.y, safe_rect.position.y, safe_rect.end.y - BTN_SIZE.y))
func _slot_angle(idx: int, count: int) -> float:
	if count <= 1: return -PI * 0.5
	return (-PI * 0.78 if idx == 0 else -PI * 0.22) if count == 2 else (-PI * 0.5 + TAU * float(idx) / float(count))
func _compute_safe_rect() -> Rect2:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x < 320.0 or vp.y < 240.0: vp = Vector2(1280.0, 720.0)
	position = Vector2.ZERO; size = vp
	return Rect2(Vector2(SAFE_PAD, SAFE_PAD), Vector2(maxf(320.0, vp.x - SAFE_PAD * 2.0), maxf(220.0, vp.y - SAFE_PAD * 2.0)))
func _on_slot_pressed(slot_idx: int) -> void:
	if not _is_open or slot_idx < 0 or slot_idx >= _active_count: return
	var kind: int = _slot_kinds[slot_idx]
	var val: int = _slot_values[slot_idx]
	var sid: int = _socket_id
	if (OS.get_name() == "Android" or OS.get_name() == "iOS") and Time.get_ticks_msec() - _last_haptic_ms >= 60:
		_last_haptic_ms = Time.get_ticks_msec(); Input.vibrate_handheld(22)
	close_menu()
	if kind == ActionKind.BUILD: build_selected.emit(sid, val)
	elif kind == ActionKind.TRAIN: train_selected.emit(val)
	elif kind == ActionKind.AGE_UP: age_up_selected.emit(val)
func _make_box(bg: Color, border: Color) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg; sb.border_color = border; sb.set_border_width_all(2); sb.set_corner_radius_all(10)
	sb.content_margin_left = 6.0; sb.content_margin_right = 6.0; sb.content_margin_top = 4.0; sb.content_margin_bottom = 4.0
	return sb
func _holders(world: SimulationWorld) -> Array[Object]:
	var out: Array[Object] = [world]
	for k: StringName in [&"economy", &"economy_sim", &"econ_sim", &"economy_ctrl", &"building_sim"]:
		var sub: Variant = world.get(k)
		if sub is Object: out.append(sub as Object)
	return out
func _resolve_socket(world: SimulationWorld, socket_id: int) -> EconomyTypes.SocketState:
	for h: Object in _holders(world):
		if h.has_method(&"get_socket"):
			var res: Variant = h.call(&"get_socket", socket_id)
			if res is EconomyTypes.SocketState: return res as EconomyTypes.SocketState
	var arr: Array = _resolve_sockets(world)
	for item: Variant in arr:
		if item is EconomyTypes.SocketState and (item as EconomyTypes.SocketState).socket_id == socket_id:
			return item as EconomyTypes.SocketState
	return arr[socket_id] as EconomyTypes.SocketState if (socket_id >= 0 and socket_id < arr.size() and arr[socket_id] is EconomyTypes.SocketState) else null
func _resolve_sockets(world: SimulationWorld) -> Array:
	for h: Object in _holders(world):
		for k: StringName in [&"sockets", &"socket_states", &"building_sockets"]:
			var v: Variant = h.get(k)
			if v is Array: return v as Array
	return []
func _resolve_econ(world: SimulationWorld, team: int) -> EconomyTypes.TeamEconomy:
	for h: Object in _holders(world):
		for m: StringName in [&"get_team_economy", &"get_economy", &"get_econ", &"get_team_econ"]:
			if h.has_method(m):
				var r: Variant = h.call(m, team)
				if r is EconomyTypes.TeamEconomy: return r as EconomyTypes.TeamEconomy
		var side_v: Variant = h.get(&"econ_blue" if team == SimTypes.Team.BLUE else &"econ_red")
		if side_v is EconomyTypes.TeamEconomy: return side_v as EconomyTypes.TeamEconomy
		for k: StringName in [&"economies", &"team_economies", &"team_econ", &"econs", &"econ"]:
			var v: Variant = h.get(k)
			if v is Array and team >= 0 and team < (v as Array).size() and (v as Array)[team] is EconomyTypes.TeamEconomy:
				return (v as Array)[team] as EconomyTypes.TeamEconomy
	return null
func _team_has_building(world: SimulationWorld, team: int, btype: int) -> bool:
	for h: Object in _holders(world):
		if h.has_method(&"has_building") and bool(h.call(&"has_building", team, btype)): return true
	for item: Variant in _resolve_sockets(world):
		if item is EconomyTypes.SocketState and (item as EconomyTypes.SocketState).team_owner == team and (item as EconomyTypes.SocketState).building_type == btype and (item as EconomyTypes.SocketState).is_alive():
			return true
	return false
func _resolve_unit_def(world: SimulationWorld, role: int) -> UnitDef:
	if world.has_method(&"get_unit_def"):
		var r: Variant = world.call(&"get_unit_def", role)
		if r is UnitDef: return r as UnitDef
	return world.combat.get_unit_def(role) if world.combat != null else null
