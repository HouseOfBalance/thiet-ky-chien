class_name SquadBarHUD
extends Control

# Thanh Thẻ Tiểu Đội đáy màn hình chuẩn Mobile UX (100% Static Typing, Pool 12 thẻ, 0 GC churn).

signal squad_card_pressed(squad_id: int)
signal select_all_pressed()

const POOL_SIZE: int = 16
const SELECT_ALL_MIN_SIZE: Vector2 = Vector2(116.0, 60.0)
const CARD_MIN_SIZE: Vector2 = Vector2(70.0, 60.0)
const BASE_SAFE_PAD: Vector3i = Vector3i(12, 12, 10)
const ROLE_TITLES: Array[String] = ["KHIÊN", "GIÁO", "CUNG", "KỴ"]
const ROLE_COLORS: Array[Color] = [Color(0.38, 0.72, 0.98), Color(0.35, 0.88, 0.56), Color(0.96, 0.76, 0.28), Color(0.98, 0.46, 0.30)]

class CardSlot extends RefCounted:
	var button: Button
	var role_strip: ColorRect
	var role_label: Label
	var count_label: Label
	var hp_bar: ProgressBar
	var squad_id: int = -1
	var cached_role: int = -1
	var cached_count_key: int = -1
	var cached_selected: bool = false
	var cached_hp_tier: int = -1

var _is_built: bool = false
var _safe_margin: MarginContainer
var _bar_row: HBoxContainer
var _select_all_btn: Button
var _slots: Array[CardSlot] = []
var _all_styles: Array[StyleBoxFlat] = []
var _card_styles: Array[StyleBoxFlat] = []
var _hp_fills: Array[StyleBoxFlat] = []
var _pad_cache: Vector3i = Vector3i(-1, -1, -1)
var _all_selected_cached: bool = false

func _ready() -> void:
	setup()

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED or what == NOTIFICATION_ENTER_TREE:
		_apply_safe_area()

func setup() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _is_built:
		_apply_safe_area()
		return
	_is_built = true
	_build_styles()
	_safe_margin = MarginContainer.new()
	_safe_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_safe_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_safe_margin)
	var dock: PanelContainer = PanelContainer.new()
	dock.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	dock.size_flags_vertical = Control.SIZE_SHRINK_END
	dock.mouse_filter = Control.MOUSE_FILTER_STOP
	dock.add_theme_stylebox_override(&"panel", _make_box(Color(0.07, 0.09, 0.13, 0.86), Color(0.28, 0.35, 0.44, 0.80), 1, 10, 6))
	_safe_margin.add_child(dock)
	_bar_row = HBoxContainer.new()
	_bar_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_bar_row.add_theme_constant_override(&"separation", 6)
	dock.add_child(_bar_row)
	_select_all_btn = _make_btn("SelectAllButton", SELECT_ALL_MIN_SIZE, _bar_row)
	_select_all_btn.text = "TOÀN QUÂN (ALL)"
	_select_all_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_select_all_btn.add_theme_font_size_override(&"font_size", 11)
	_select_all_btn.add_theme_color_override(&"font_color", Color(0.98, 0.95, 0.82))
	_select_all_btn.add_theme_color_override(&"font_outline_color", Color(0.05, 0.06, 0.09, 0.95))
	_select_all_btn.add_theme_constant_override(&"outline_size", 2)
	_set_btn_boxes(_select_all_btn, _all_styles[0], _all_styles[1], _all_styles[2])
	_select_all_btn.pressed.connect(_on_select_all_pressed)
	var hp_bg: StyleBoxFlat = _make_box(Color(0.06, 0.07, 0.09, 0.95), Color(0.20, 0.24, 0.30, 0.80), 1, 3, 0)
	for i: int in range(POOL_SIZE):
		_slots.append(_build_card_slot(i, hp_bg))
	_apply_safe_area()

func sync_hud(world: SimulationWorld, player_team: int, selected_squad_ids: PackedInt32Array) -> void:
	if not _is_built:
		setup()
	var slot_idx: int = 0
	var selected_visible: int = 0
	if world != null:
		for i: int in range(world.squads.size()):
			if slot_idx >= POOL_SIZE:
				break
			var sq: SimTypes.SquadState = world.squads[i]
			if sq == null or not sq.active or sq.team != player_team or sq.alive_count <= 0:
				continue
			var is_sel: bool = selected_squad_ids.has(sq.squad_id)
			if is_sel:
				selected_visible += 1
			_update_card_slot(_slots[slot_idx], sq, is_sel)
			slot_idx += 1
	for j: int in range(slot_idx, POOL_SIZE):
		_slots[j].squad_id = -1
		_slots[j].button.visible = false
	var all_sel: bool = (slot_idx > 0) and (selected_visible == slot_idx)
	if all_sel != _all_selected_cached:
		_all_selected_cached = all_sel
		_set_btn_boxes(_select_all_btn, _all_styles[3] if all_sel else _all_styles[0], _all_styles[3] if all_sel else _all_styles[1], _all_styles[2])
	_select_all_btn.modulate.a = 1.0 if slot_idx > 0 else 0.65

func _build_styles() -> void:
	_all_styles.assign([
		_make_box(Color(0.16, 0.24, 0.36, 0.96), Color(0.52, 0.68, 0.90, 0.95), 2, 8, 5),
		_make_box(Color(0.20, 0.29, 0.43, 0.98), Color(0.66, 0.80, 0.98, 1.0), 2, 8, 5),
		_make_box(Color(0.26, 0.34, 0.48, 1.0), Color(1.0, 0.86, 0.24, 1.0), 3, 8, 5),
		_make_box(Color(0.27, 0.23, 0.11, 0.98), Color(1.0, 0.84, 0.18, 1.0), 3, 8, 5, 4),
	])
	_card_styles.assign([
		_make_box(Color(0.13, 0.16, 0.21, 0.94), Color(0.32, 0.39, 0.48, 0.90), 2, 7, 4),
		_make_box(Color(0.17, 0.21, 0.28, 0.96), Color(0.45, 0.54, 0.66, 0.95), 2, 7, 4),
		_make_box(Color(0.22, 0.26, 0.34, 0.98), Color(0.85, 0.76, 0.35, 1.0), 2, 7, 4),
		_make_box(Color(0.24, 0.21, 0.10, 0.98), Color(1.0, 0.84, 0.18, 1.0), 3, 7, 4, 4),
		_make_box(Color(0.30, 0.26, 0.13, 1.0), Color(1.0, 0.90, 0.36, 1.0), 3, 7, 4),
	])
	_hp_fills.assign([_make_box(Color(0.92, 0.26, 0.24), Color.TRANSPARENT, 0, 3, 0), _make_box(Color(0.95, 0.74, 0.20), Color.TRANSPARENT, 0, 3, 0), _make_box(Color(0.24, 0.84, 0.42), Color.TRANSPARENT, 0, 3, 0)])

func _make_box(bg: Color, border: Color, bw: int, rad: int, pad: int, glow: int = 0) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(rad)
	sb.set_content_margin_all(float(pad))
	if glow > 0:
		sb.shadow_color = Color(1.0, 0.80, 0.15, 0.38)
		sb.shadow_size = glow
	return sb

func _make_btn(btn_name: String, min_sz: Vector2, parent: Control) -> Button:
	var btn: Button = Button.new()
	btn.name = btn_name
	btn.custom_minimum_size = min_sz
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(btn)
	return btn

func _build_card_slot(slot_idx: int, hp_bg: StyleBoxFlat) -> CardSlot:
	var slot: CardSlot = CardSlot.new()
	var btn: Button = _make_btn("SquadCard_%d" % slot_idx, CARD_MIN_SIZE, _bar_row)
	btn.visible = false
	btn.pressed.connect(_on_card_pressed.bind(slot_idx))
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 4)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override(&"separation", 2)
	btn.add_child(vbox)
	var strip: ColorRect = ColorRect.new()
	strip.custom_minimum_size = Vector2(0.0, 3.0)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.color = ROLE_COLORS[0]
	vbox.add_child(strip)
	slot.role_label = _make_card_label(ROLE_TITLES[0], 11, Color(0.95, 0.97, 1.0), vbox)
	slot.count_label = _make_card_label("8/8", 12, Color(0.88, 0.92, 0.96), vbox)
	var hp: ProgressBar = ProgressBar.new()
	hp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp.show_percentage = false
	hp.step = 0.1
	hp.value = 100.0
	hp.custom_minimum_size = Vector2(0.0, 6.0)
	hp.add_theme_stylebox_override(&"background", hp_bg)
	hp.add_theme_stylebox_override(&"fill", _hp_fills[2])
	vbox.add_child(hp)
	slot.button = btn
	slot.role_strip = strip
	slot.hp_bar = hp
	slot.cached_hp_tier = 2
	_apply_slot_selected_style(slot, false)
	return slot

func _make_card_label(txt: String, fsize: int, col: Color, parent: Control) -> Label:
	var lbl: Label = Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.text = txt
	lbl.add_theme_font_size_override(&"font_size", fsize)
	lbl.add_theme_color_override(&"font_color", col)
	lbl.add_theme_color_override(&"font_outline_color", Color(0.04, 0.05, 0.08, 0.95))
	lbl.add_theme_constant_override(&"outline_size", 2)
	parent.add_child(lbl)
	return lbl

func _update_card_slot(slot: CardSlot, sq: SimTypes.SquadState, is_selected: bool) -> void:
	slot.squad_id = sq.squad_id
	slot.button.visible = true
	if slot.cached_role != sq.role:
		slot.cached_role = sq.role
		var r_idx: int = clampi(sq.role, 0, ROLE_TITLES.size() - 1)
		slot.role_label.text = ROLE_TITLES[r_idx]
		slot.role_strip.color = ROLE_COLORS[r_idx]
	var init_cnt: int = maxi(sq.initial_count, sq.alive_count)
	var count_key: int = (sq.alive_count << 16) | init_cnt
	if slot.cached_count_key != count_key:
		slot.cached_count_key = count_key
		slot.count_label.text = "%d/%d" % [sq.alive_count, init_cnt]
	var hp_pct: float = clampf((sq.total_hp / maxf(1.0, sq.max_total_hp)) * 100.0, 0.0, 100.0)
	if absf(slot.hp_bar.value - hp_pct) > 0.15:
		slot.hp_bar.value = hp_pct
	var tier: int = 2 if hp_pct > 55.0 else (1 if hp_pct > 25.0 else 0)
	if slot.cached_hp_tier != tier:
		slot.cached_hp_tier = tier
		slot.hp_bar.add_theme_stylebox_override(&"fill", _hp_fills[tier])
	if slot.cached_selected != is_selected:
		_apply_slot_selected_style(slot, is_selected)

func _apply_slot_selected_style(slot: CardSlot, is_selected: bool) -> void:
	slot.cached_selected = is_selected
	_set_btn_boxes(slot.button, _card_styles[3] if is_selected else _card_styles[0], _card_styles[3] if is_selected else _card_styles[1], _card_styles[4] if is_selected else _card_styles[2])
	slot.role_label.add_theme_color_override(&"font_color", Color(1.0, 0.94, 0.65) if is_selected else Color(0.95, 0.97, 1.0))

func _set_btn_boxes(btn: Button, norm: StyleBoxFlat, hov: StyleBoxFlat, prs: StyleBoxFlat) -> void:
	btn.add_theme_stylebox_override(&"normal", norm)
	btn.add_theme_stylebox_override(&"hover", hov)
	btn.add_theme_stylebox_override(&"pressed", prs)

func _apply_safe_area() -> void:
	if _safe_margin == null:
		return
	var pad: Vector3i = BASE_SAFE_PAD
	var win: Vector2i = DisplayServer.window_get_size()
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	if win.x > 0 and win.y > 0 and safe.size.x > 0 and safe.size.y > 0:
		var vp: Vector2 = get_viewport_rect().size if is_inside_tree() else Vector2(1280.0, 720.0)
		var sx: float = (vp.x / float(win.x)) if vp.x > 0.0 else 1.0
		var sy: float = (vp.y / float(win.y)) if vp.y > 0.0 else 1.0
		pad.x += int(ceilf(float(maxi(0, safe.position.x)) * sx))
		pad.y += int(ceilf(float(maxi(0, win.x - safe.end.x)) * sx))
		pad.z += int(ceilf(float(maxi(0, win.y - safe.end.y)) * sy))
	if _pad_cache != pad:
		_pad_cache = pad
		_safe_margin.add_theme_constant_override(&"margin_left", pad.x)
		_safe_margin.add_theme_constant_override(&"margin_right", pad.y)
		_safe_margin.add_theme_constant_override(&"margin_bottom", pad.z)

func _on_select_all_pressed() -> void:
	select_all_pressed.emit()

func _on_card_pressed(slot_idx: int) -> void:
	if slot_idx >= 0 and slot_idx < _slots.size() and _slots[slot_idx].squad_id >= 0:
		squad_card_pressed.emit(_slots[slot_idx].squad_id)
