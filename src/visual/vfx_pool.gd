class_name VFXPool
extends Node2D

# Object Pool hiệu ứng chiến trường tối ưu gl_compatibility (Polygon2D + CPUParticles2D).

const SLASH_POOL_SIZE: int = 24
const SPARK_POOL_SIZE: int = 20
const DUST_POOL_SIZE: int = 20
const DEATH_POOL_SIZE: int = 20

const SLASH_BLUE_COLOR: Color = Color(0.62, 0.88, 1.0, 0.94)
const SLASH_RED_COLOR: Color = Color(1.0, 0.62, 0.50, 0.94)
const SLASH_CHARGE_COLOR: Color = Color(1.0, 0.93, 0.56, 1.0)

class ParticleRing extends RefCounted:
	var nodes: Array[CPUParticles2D] = []
	var timers: PackedFloat32Array = PackedFloat32Array()
	var active: PackedByteArray = PackedByteArray()
	var cursor: int = 0
	var active_count: int = 0
	var duration: float = 0.30

	func trigger(world_pos: Vector2, tint: Color, apply_tint: bool) -> void:
		var idx: int = cursor
		cursor = (cursor + 1) % nodes.size()
		if active[idx] == 0:
			active[idx] = 1
			active_count += 1
		timers[idx] = duration
		var p: CPUParticles2D = nodes[idx]
		p.position = world_pos
		if apply_tint:
			p.color = tint
		p.visible = true
		p.restart()
		p.emitting = true

	func tick(dt: float) -> void:
		for i: int in range(nodes.size()):
			if active[i] == 0:
				continue
			timers[i] -= dt
			var p: CPUParticles2D = nodes[i]
			var done_in_tree: bool = p.is_inside_tree() and not p.emitting and timers[i] < duration - 0.02
			if timers[i] <= 0.0 or done_in_tree:
				active[i] = 0
				timers[i] = 0.0
				active_count -= 1
				p.emitting = false
				p.visible = false

	func reset_all() -> void:
		active.fill(0)
		timers.fill(0.0)
		active_count = 0
		for p: CPUParticles2D in nodes:
			p.emitting = false
			p.visible = false

var _initialized: bool = false
var _additive_mat: CanvasItemMaterial = null
var _slash_nodes: Array[Polygon2D] = []
var _slash_timers: PackedFloat32Array = PackedFloat32Array()
var _slash_max_timers: PackedFloat32Array = PackedFloat32Array()
var _slash_base_scales: PackedFloat32Array = PackedFloat32Array()
var _slash_active: PackedByteArray = PackedByteArray()
var _slash_cursor: int = 0
var _active_slashes: int = 0
var _spark_ring: ParticleRing = ParticleRing.new()
var _dust_ring: ParticleRing = ParticleRing.new()
var _death_ring: ParticleRing = ParticleRing.new()

func setup() -> void:
	if _initialized:
		_slash_active.fill(0)
		_slash_timers.fill(0.0)
		_active_slashes = 0
		for poly: Polygon2D in _slash_nodes:
			poly.visible = false
		_spark_ring.reset_all()
		_dust_ring.reset_all()
		_death_ring.reset_all()
		return
	_initialized = true
	_additive_mat = CanvasItemMaterial.new()
	_additive_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_allocate_slash_pool()
	_allocate_particle_pools()

func tick_pool(dt: float) -> void:
	if not _initialized or dt <= 0.0:
		return
	for i: int in range(_slash_nodes.size()):
		if _slash_active[i] == 0:
			continue
		_slash_timers[i] -= dt
		var node: Polygon2D = _slash_nodes[i]
		if _slash_timers[i] <= 0.0:
			_slash_active[i] = 0
			_slash_timers[i] = 0.0
			_active_slashes -= 1
			node.visible = false
		else:
			var ratio: float = clampf(_slash_timers[i] / _slash_max_timers[i], 0.0, 1.0)
			var progress: float = 1.0 - ratio
			var base_s: float = _slash_base_scales[i]
			node.modulate = Color(ratio, ratio, ratio, ratio * ratio)
			node.scale = Vector2(base_s * (1.0 + progress * 0.24), base_s * (0.96 + progress * 0.14))
	_spark_ring.tick(dt)
	_dust_ring.tick(dt)
	_death_ring.tick(dt)

func play_slash(world_pos: Vector2, dir: Vector2, team: int, is_charge: bool) -> void:
	if not _initialized:
		setup()
	var idx: int = _slash_cursor
	_slash_cursor = (_slash_cursor + 1) % SLASH_POOL_SIZE
	if _slash_active[idx] == 0:
		_slash_active[idx] = 1
		_active_slashes += 1
	var duration: float = 0.22 if is_charge else 0.16
	var base_scale: float = 1.48 if is_charge else 0.94
	_slash_timers[idx] = duration
	_slash_max_timers[idx] = duration
	_slash_base_scales[idx] = base_scale
	var safe_dir: Vector2 = dir if dir.length_squared() > 0.0001 else Vector2.RIGHT
	var node: Polygon2D = _slash_nodes[idx]
	node.position = world_pos
	node.rotation = safe_dir.angle()
	node.scale = Vector2(base_scale, base_scale * 0.96)
	node.modulate = Color.WHITE
	node.color = SLASH_CHARGE_COLOR if is_charge else (SLASH_BLUE_COLOR if team == SimTypes.Team.BLUE else SLASH_RED_COLOR)
	node.visible = true

func play_cavalry_dust(world_pos: Vector2) -> void:
	if not _initialized:
		setup()
	_dust_ring.trigger(world_pos, Color.WHITE, false)

func play_shield_spark(world_pos: Vector2) -> void:
	if not _initialized:
		setup()
	_spark_ring.trigger(world_pos, Color.WHITE, false)

func play_death_burst(world_pos: Vector2, team: int) -> void:
	if not _initialized:
		setup()
	var tint: Color = Color(0.28, 0.65, 1.0, 1.0) if team == SimTypes.Team.BLUE else Color(1.0, 0.30, 0.25, 1.0)
	_death_ring.trigger(world_pos, tint, true)

func get_total_pooled_count() -> int:
	return _slash_nodes.size() + _spark_ring.nodes.size() + _dust_ring.nodes.size() + _death_ring.nodes.size()

func get_active_count() -> int:
	return _active_slashes + _spark_ring.active_count + _dust_ring.active_count + _death_ring.active_count

func _make_gradient(c_start: Color, c_mid: Color, c_end: Color, mid_ofs: float) -> Gradient:
	var grad: Gradient = Gradient.new()
	grad.set_color(0, c_start)
	grad.set_color(1, c_end)
	grad.add_point(mid_ofs, c_mid)
	return grad

func _make_radial_texture(size_px: int, soft_stop: float) -> GradientTexture2D:
	var tex: GradientTexture2D = GradientTexture2D.new()
	tex.width = size_px
	tex.height = size_px
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.gradient = _make_gradient(Color.WHITE, Color(1.0, 1.0, 1.0, 0.45), Color(1.0, 1.0, 1.0, 0.0), soft_stop)
	return tex

func _allocate_slash_pool() -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	var cols: PackedColorArray = PackedColorArray()
	for i: int in range(9):
		var u: float = (float(i) / 8.0) * 2.0 - 1.0
		pts.append(Vector2(cos(u * 1.05), sin(u * 1.05)) * 23.0)
		cols.append(Color(1.0, 1.0, 1.0, clampf(1.0 - absf(u) * 0.65, 0.25, 1.0)))
	for i: int in range(7, 0, -1):
		var u: float = (float(i) / 8.0) * 2.0 - 1.0
		pts.append(Vector2(cos(u * 1.05), sin(u * 1.05)) * (23.0 - 8.5 * (1.0 - u * u)))
		cols.append(Color(0.88, 0.92, 1.0, 0.35))
	_slash_timers.resize(SLASH_POOL_SIZE)
	_slash_max_timers.resize(SLASH_POOL_SIZE)
	_slash_base_scales.resize(SLASH_POOL_SIZE)
	_slash_active.resize(SLASH_POOL_SIZE)
	for i: int in range(SLASH_POOL_SIZE):
		var poly: Polygon2D = Polygon2D.new()
		poly.polygon = pts
		poly.vertex_colors = cols
		poly.material = _additive_mat
		poly.z_index = 3
		poly.visible = false
		add_child(poly)
		_slash_nodes.append(poly)

func _allocate_particle_pools() -> void:
	var soft_tex: GradientTexture2D = _make_radial_texture(12, 0.85)
	var spark_tex: GradientTexture2D = _make_radial_texture(8, 0.55)
	var grow_curve: Curve = Curve.new()
	grow_curve.add_point(Vector2(0.0, 0.45))
	grow_curve.add_point(Vector2(1.0, 1.0))
	var shrink_curve: Curve = Curve.new()
	shrink_curve.add_point(Vector2(0.0, 1.0))
	shrink_curve.add_point(Vector2(1.0, 0.15))
	var spark_grad: Gradient = _make_gradient(Color(0.78, 1.0, 1.0, 1.0), Color(1.0, 0.94, 0.38, 0.95), Color(0.35, 0.90, 1.0, 0.0), 0.4)
	var dust_grad: Gradient = _make_gradient(Color(0.86, 0.74, 0.54, 0.62), Color(0.76, 0.63, 0.45, 0.38), Color(0.68, 0.56, 0.40, 0.0), 0.5)
	var death_grad: Gradient = _make_gradient(Color(1.0, 1.0, 1.0, 0.96), Color(0.92, 0.92, 0.92, 0.82), Color(0.55, 0.55, 0.55, 0.0), 0.45)
	_fill_ring(_spark_ring, SPARK_POOL_SIZE, 0.30, 10, 0.26, 3.0, 180.0, 220.0, 75.0, 155.0, 0.45, 0.95, spark_tex, shrink_curve, spark_grad, true, 3)
	_fill_ring(_dust_ring, DUST_POOL_SIZE, 0.46, 7, 0.42, 6.0, 115.0, -18.0, 18.0, 42.0, 0.65, 1.25, soft_tex, grow_curve, dust_grad, false, -1)
	_fill_ring(_death_ring, DEATH_POOL_SIZE, 0.52, 14, 0.48, 6.0, 180.0, 165.0, 48.0, 118.0, 0.55, 1.20, soft_tex, shrink_curve, death_grad, false, 2)

func _fill_ring(ring: ParticleRing, pool_size: int, p_dur: float, p_amount: int, p_life: float, p_radius: float, p_spread: float, p_grav_y: float, p_vmin: float, p_vmax: float, p_smin: float, p_smax: float, p_tex: Texture2D, p_curve: Curve, p_grad: Gradient, p_additive: bool, p_z: int) -> void:
	ring.duration = p_dur
	ring.timers.resize(pool_size)
	ring.active.resize(pool_size)
	for i: int in range(pool_size):
		var p: CPUParticles2D = CPUParticles2D.new()
		p.emitting = false
		p.one_shot = true
		p.local_coords = true
		p.amount = p_amount
		p.lifetime = p_life
		p.explosiveness = 0.92
		p.randomness = 0.35
		p.texture = p_tex
		p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = p_radius
		p.direction = Vector2.UP
		p.spread = p_spread
		p.gravity = Vector2(0.0, p_grav_y)
		p.initial_velocity_min = p_vmin
		p.initial_velocity_max = p_vmax
		p.damping_min = 85.0
		p.damping_max = 150.0
		p.scale_amount_min = p_smin
		p.scale_amount_max = p_smax
		p.scale_amount_curve = p_curve
		p.color_ramp = p_grad
		p.z_index = p_z
		p.visible = false
		if p_additive:
			p.material = _additive_mat
		add_child(p)
		ring.nodes.append(p)
