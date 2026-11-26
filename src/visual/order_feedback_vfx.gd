class_name OrderFeedbackVFX
extends Node2D

# Hiển thị tức thì sóng lệnh chạm, Cờ Hiệu Tiểu Đội, vòng chọn quân & đội hình 2 hàng (-85px).

const MAX_RIPPLES: int = 12
const RIPPLE_DURATION: float = 0.45
const ARCHER_BACK_OFFSET: float = 85.0
const MIN_SQUAD_SPACING: float = 135.0
const HP_BAR_SIZE: Vector2 = Vector2(36.0, 5.0)

var world: SimulationWorld = null
var selected_squad_ids: PackedInt32Array = PackedInt32Array()
var show_anchor: bool = false
var order_anchor_pos: Vector2 = Vector2.ZERO
var preview_active: bool = false
var preview_start: Vector2 = Vector2.ZERO
var preview_end: Vector2 = Vector2.ZERO
var preview_squad_count: int = 0

var _pulse_time: float = 0.0
var _ripple_active: PackedByteArray = PackedByteArray()
var _ripple_attack: PackedByteArray = PackedByteArray()
var _ripple_pos: PackedVector2Array = PackedVector2Array()
var _ripple_time: PackedFloat32Array = PackedFloat32Array()
var _ripple_cursor: int = 0
var _flag_pts: PackedVector2Array = PackedVector2Array()

func _init() -> void:
	_ripple_active.resize(MAX_RIPPLES)
	_ripple_attack.resize(MAX_RIPPLES)
	_ripple_pos.resize(MAX_RIPPLES)
	_ripple_time.resize(MAX_RIPPLES)
	_flag_pts.resize(7)

func setup(p_world: SimulationWorld) -> void:
	world = p_world
	queue_redraw()

func set_selected_squads(squad_ids: PackedInt32Array) -> void:
	selected_squad_ids = squad_ids.duplicate()
	queue_redraw()

func set_order_anchor(active: bool, world_pos: Vector2) -> void:
	show_anchor = active
	order_anchor_pos = world_pos
	queue_redraw()

func set_formation_preview(active: bool, line_start: Vector2, line_end: Vector2, squad_count: int) -> void:
	preview_active = active
	preview_start = line_start
	preview_end = line_end
	preview_squad_count = maxi(squad_count, 0)
	queue_redraw()

func spawn_order_ripple(world_pos: Vector2, is_attack: bool) -> void:
	var slot: int = _ripple_cursor
	for i: int in range(MAX_RIPPLES):
		if _ripple_active[i] == 0:
			slot = i
			break
	_ripple_cursor = (slot + 1) % MAX_RIPPLES
	_ripple_active[slot] = 1
	_ripple_attack[slot] = 1 if is_attack else 0
	_ripple_pos[slot] = world_pos
	_ripple_time[slot] = 0.0
	queue_redraw()

func tick_feedback(dt: float) -> void:
	_pulse_time = fmod(_pulse_time + dt, 628.3185)
	for i: int in range(MAX_RIPPLES):
		if _ripple_active[i] == 1:
			_ripple_time[i] += dt
			if _ripple_time[i] >= RIPPLE_DURATION:
				_ripple_active[i] = 0
	queue_redraw()

func _draw() -> void:
	if world != null:
		for sq: SimTypes.SquadState in world.squads:
			if sq != null and sq.active and sq.alive_count > 0 and sq.team == SimTypes.Team.BLUE and selected_squad_ids.has(sq.squad_id):
				_draw_selection_ring(sq.center_pos, sq.squad_id)
	if show_anchor:
		_draw_order_anchor()
	if preview_active:
		_draw_formation_preview()
	_draw_ripples()
	if world != null:
		for sq: SimTypes.SquadState in world.squads:
			if sq != null and sq.active and sq.alive_count > 0:
				_draw_squad_banner(sq, sq.team == SimTypes.Team.BLUE and selected_squad_ids.has(sq.squad_id))

func _draw_selection_ring(center: Vector2, squad_id: int) -> void:
	var wave: float = 0.5 + 0.5 * sin(_pulse_time * 5.2 + float(squad_id) * 0.9)
	var outer_r: float = 31.0 + wave * 3.5
	draw_arc(center, outer_r, 0.0, TAU, 32, Color(0.18, 0.94, 1.0, 0.28 + wave * 0.18), 4.5)
	draw_arc(center, outer_r - 2.5, 0.0, TAU, 32, Color(0.38, 0.98, 1.0, 0.88), 2.0)
	var rot: float = _pulse_time * 1.1 + float(squad_id) * 0.5
	for k: int in range(4):
		var a0: float = rot + float(k) * (TAU * 0.25) - 0.32
		draw_arc(center, 24.5 + wave * 1.5, a0, a0 + 0.64, 8, Color(1.0, 0.86, 0.28, 0.94), 2.4)

func _draw_order_anchor() -> void:
	var pulse: float = 0.5 + 0.5 * sin(_pulse_time * 4.5)
	draw_arc(order_anchor_pos, 22.0 + pulse * 2.5, 0.0, TAU, 28, Color(0.20, 0.96, 0.82, 0.22), 5.0)
	for i: int in range(8):
		var a0: float = _pulse_time * 0.85 + float(i) * (TAU / 8.0)
		draw_arc(order_anchor_pos, 18.0, a0, a0 + 0.44, 6, Color(0.42, 1.0, 0.90, 0.82), 2.2)
	draw_circle(order_anchor_pos, 3.6, Color(0.72, 1.0, 0.95, 0.92))

func _draw_formation_preview() -> void:
	var sum_sel: Vector2 = Vector2.ZERO
	var melee_sel: int = 0
	var archer_sel: int = 0
	if world != null and selected_squad_ids.size() > 0:
		for sq: SimTypes.SquadState in world.squads:
			if sq != null and sq.active and sq.alive_count > 0 and selected_squad_ids.has(sq.squad_id):
				sum_sel += sq.center_pos
				if sq.is_ranged_squad():
					archer_sel += 1
				else:
					melee_sel += 1
	var sel_total: int = melee_sel + archer_sel
	var avg_origin: Vector2 = (sum_sel / float(sel_total)) if sel_total > 0 else (preview_start + Vector2.LEFT * 120.0)
	var span: Vector2 = preview_end - preview_start
	var span_len: float = span.length()
	var mid: Vector2 = (preview_start + preview_end) * 0.5
	var tangent: Vector2 = span / span_len if span_len >= 24.0 else Vector2.DOWN
	var forward: Vector2 = Vector2(-tangent.y, tangent.x)
	if span_len >= 24.0:
		var ref_dir: Vector2 = (mid - avg_origin) if absf(forward.dot(mid - avg_origin)) > 0.001 else Vector2.RIGHT
		if forward.dot(ref_dir) < 0.0:
			forward = -forward
	else:
		var to_end: Vector2 = preview_end - avg_origin
		forward = to_end.normalized() if to_end.length_squared() > 1.0 else Vector2.RIGHT
		tangent = Vector2(-forward.y, forward.x)
	var hint: int = maxi(preview_squad_count, maxi(sel_total, 2))
	var front_n: int = melee_sel if melee_sel > 0 else maxi((hint + 1) / 2, 2)
	var back_n: int = archer_sel if archer_sel > 0 else maxi(hint / 2, 1)
	var f_alpha: float = 0.96 if (melee_sel > 0 or archer_sel == 0) else 0.42
	var b_alpha: float = 0.96 if (archer_sel > 0 or melee_sel == 0) else 0.42
	var back_shift: Vector2 = -forward * ARCHER_BACK_OFFSET
	draw_line(preview_start, preview_end, Color(0.22, 0.98, 0.68, 0.30), 8.0)
	draw_line(preview_start, preview_end, Color(0.58, 1.0, 0.86, 0.95), 2.8)
	draw_line(preview_start + back_shift, preview_end + back_shift, Color(0.36, 0.82, 1.0, 0.42 * b_alpha), 2.0)
	draw_line(mid, mid + back_shift, Color(0.50, 0.88, 1.0, 0.34), 1.6)
	var tip: Vector2 = mid + forward * 44.0
	draw_line(mid + forward * 6.0, tip - forward * 10.0, Color(0.30, 1.0, 0.80, 0.34), 6.5)
	draw_line(mid + forward * 6.0, tip - forward * 10.0, Color(0.75, 1.0, 0.92, 0.96), 2.8)
	draw_colored_polygon(PackedVector2Array([tip, tip - forward * 13.0 + tangent * 8.0, tip - forward * 13.0 - tangent * 8.0]), Color(0.75, 1.0, 0.92, 0.96))
	_draw_slot_row(mid, tangent, span_len, front_n, Color(0.22, 0.96, 0.48), f_alpha)
	_draw_slot_row(mid + back_shift, tangent, span_len, back_n, Color(0.38, 0.84, 1.0), b_alpha)

func _draw_slot_row(center: Vector2, tangent: Vector2, line_len: float, count: int, col: Color, alpha: float) -> void:
	var step: float = maxf(MIN_SQUAD_SPACING, line_len / float(count - 1)) if count > 1 else 0.0
	for i: int in range(count):
		var p: Vector2 = center + tangent * ((float(i) - float(count - 1) * 0.5) * step)
		draw_circle(p, 8.5, Color(col.r, col.g, col.b, 0.28 * alpha))
		draw_circle(p, 5.2, Color(col.r, col.g, col.b, alpha))
		draw_circle(p, 2.2, Color(0.90, 1.0, 0.96, alpha))

func _draw_ripples() -> void:
	for i: int in range(MAX_RIPPLES):
		if _ripple_active[i] == 0:
			continue
		var t: float = clampf(_ripple_time[i] / RIPPLE_DURATION, 0.0, 1.0)
		var ease_t: float = 1.0 - (1.0 - t) * (1.0 - t)
		var alpha: float = (1.0 - t) * (1.0 - t * 0.3)
		var pos: Vector2 = _ripple_pos[i]
		if _ripple_attack[i] == 1:
			var r_out: float = lerpf(10.0, 46.0, ease_t)
			var r_in: float = lerpf(5.0, 26.0, ease_t)
			var c_in: Color = Color(1.0, 0.62, 0.16, alpha * 0.92)
			draw_arc(pos, r_out, 0.0, TAU, 28, Color(1.0, 0.22, 0.16, alpha), lerpf(3.2, 1.2, t))
			draw_arc(pos, r_in, 0.0, TAU, 24, c_in, lerpf(2.4, 1.0, t))
			for k: int in range(4):
				var dir: Vector2 = Vector2.from_angle(float(k) * (TAU * 0.25) + PI * 0.25)
				draw_line(pos + dir * (r_in * 0.55), pos + dir * (r_out * 0.95), c_in, 2.2)
		else:
			draw_arc(pos, lerpf(8.0, 44.0, ease_t), 0.0, TAU, 28, Color(0.16, 0.96, 0.78, alpha), lerpf(3.2, 1.2, t))
			draw_arc(pos, lerpf(4.0, 25.0, ease_t), 0.0, TAU, 24, Color(0.48, 1.0, 0.94, alpha * 0.88), lerpf(2.2, 1.0, t))
		if t < 0.55:
			var spark: Color = Color(1.0, 0.78, 0.32, alpha) if _ripple_attack[i] == 1 else Color(0.75, 1.0, 0.95, alpha)
			draw_circle(pos, lerpf(4.2, 1.0, t / 0.55), spark)

func _draw_squad_banner(squad: SimTypes.SquadState, is_selected: bool) -> void:
	var base_pos: Vector2 = squad.center_pos
	var b_pos: Vector2 = squad.banner_pos if base_pos.distance_squared_to(squad.banner_pos) >= 16.0 else (base_pos + Vector2(0.0, -26.0))
	var flag_c: Vector2 = b_pos + Vector2(0.0, -5.0)
	var pole_top: Vector2 = flag_c + Vector2(0.0, -14.0)
	draw_line(base_pos, pole_top, Color(0.05, 0.06, 0.09, 0.78), 4.0)
	draw_line(base_pos, pole_top, Color(0.84, 0.78, 0.62, 0.96), 2.0)
	draw_line(pole_top + Vector2(-13.5, 0.0), pole_top + Vector2(13.5, 0.0), Color(0.94, 0.80, 0.36, 0.98), 2.5)
	draw_circle(pole_top + Vector2(0.0, -2.0), 2.6, Color(1.0, 0.86, 0.34, 1.0))
	if is_selected:
		var glow: float = 0.5 + 0.5 * sin(_pulse_time * 5.2 + float(squad.squad_id))
		draw_circle(flag_c, 17.5 + glow * 2.5, Color(0.24, 0.96, 1.0, 0.26))
	var sway: float = sin(_pulse_time * 3.5 + float(squad.squad_id) * 1.3) * 1.5
	var is_blue: bool = squad.team == SimTypes.Team.BLUE
	var border_c: Color = Color(1.0, 0.88, 0.32, 1.0) if is_selected else (Color(0.64, 0.86, 1.0, 0.94) if is_blue else Color(1.0, 0.68, 0.38, 0.94))
	var fill_c: Color = Color(0.13, 0.44, 0.92, 0.96) if is_blue else Color(0.86, 0.18, 0.20, 0.96)
	_draw_pennant(flag_c, 13.2, 15.0, sway, border_c)
	_draw_pennant(flag_c, 11.2, 13.0, sway, fill_c)
	_draw_role_emblem(flag_c + Vector2(sway * 0.25, -2.5), squad.role, Color(0.98, 0.96, 0.88, 0.98), fill_c)
	var hp_ratio: float = clampf(squad.total_hp / maxf(squad.max_total_hp, 1.0), 0.0, 1.0)
	var hp_pos: Vector2 = pole_top + Vector2(-HP_BAR_SIZE.x * 0.5, -10.0)
	draw_rect(Rect2(hp_pos - Vector2.ONE, HP_BAR_SIZE + Vector2(2.0, 2.0)), Color(0.04, 0.05, 0.08, 0.90))
	draw_rect(Rect2(hp_pos, HP_BAR_SIZE), Color(0.16, 0.14, 0.18, 0.88))
	var hp_col: Color = Color(0.96, 0.30, 0.26, 0.98)
	if is_blue:
		hp_col = Color(0.24, 0.92, 0.48, 0.98) if hp_ratio > 0.5 else (Color(0.98, 0.78, 0.20, 0.98) if hp_ratio > 0.25 else Color(0.96, 0.26, 0.22, 0.98))
	draw_rect(Rect2(hp_pos, Vector2(HP_BAR_SIZE.x * hp_ratio, HP_BAR_SIZE.y)), hp_col)

func _draw_pennant(c: Vector2, hw: float, tail_y: float, sway: float, col: Color) -> void:
	_flag_pts[0] = c + Vector2(-hw, -13.0)
	_flag_pts[1] = c + Vector2(hw, -13.0)
	_flag_pts[2] = c + Vector2(hw + sway * 0.4, 3.5)
	_flag_pts[3] = c + Vector2(hw * 0.78 + sway, tail_y)
	_flag_pts[4] = c + Vector2(sway * 0.6, tail_y - 6.0)
	_flag_pts[5] = c + Vector2(-hw * 0.78 + sway, tail_y)
	_flag_pts[6] = c + Vector2(-hw + sway * 0.4, 3.5)
	draw_colored_polygon(_flag_pts, col)

func _draw_role_emblem(pos: Vector2, role: int, col: Color, accent: Color) -> void:
	if role == SimTypes.UnitRole.SHIELD:
		draw_colored_polygon(PackedVector2Array([
			pos + Vector2(-5.4, -5.2), pos + Vector2(5.4, -5.2), pos + Vector2(5.4, 0.2), pos + Vector2(0.0, 5.8), pos + Vector2(-5.4, 0.2),
		]), col)
		draw_circle(pos + Vector2(0.0, -0.5), 1.8, accent)
	elif role == SimTypes.UnitRole.SPEAR:
		draw_colored_polygon(PackedVector2Array([
			pos + Vector2(0.0, -6.8), pos + Vector2(4.4, -1.2), pos + Vector2(0.0, 1.6), pos + Vector2(-4.4, -1.2),
		]), col)
		draw_line(pos + Vector2(0.0, 0.6), pos + Vector2(0.0, 6.2), col, 2.2)
		draw_line(pos + Vector2(-3.2, 2.2), pos + Vector2(3.2, 2.2), col, 1.6)
	elif role == SimTypes.UnitRole.ARCHER:
		draw_arc(pos + Vector2(-1.8, 0.0), 5.8, -1.18, 1.18, 10, col, 2.1)
		draw_line(pos + Vector2(0.4, -5.3), pos + Vector2(0.4, 5.3), col, 1.2)
		draw_line(pos + Vector2(-4.2, 0.0), pos + Vector2(5.8, 0.0), col, 1.8)
		draw_colored_polygon(PackedVector2Array([pos + Vector2(6.8, 0.0), pos + Vector2(3.4, -2.5), pos + Vector2(3.4, 2.5)]), col)
	else:
		for r: int in range(2):
			var y: float = -5.2 + float(r) * 4.8
			draw_line(pos + Vector2(-5.6, y + 5.6), pos + Vector2(0.0, y), col, 2.3)
			draw_line(pos + Vector2(0.0, y), pos + Vector2(5.6, y + 5.6), col, 2.3)
