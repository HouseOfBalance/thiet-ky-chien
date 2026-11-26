class_name FogOfWarRenderer
extends Node2D

# Hiển thị lớp phủ Sương Mù Chiến Tranh (64x38 RG8) trên bản đồ 2880x1680 bằng 1 Sprite2D + Shader gl_compatibility.

const FOG_SHADER_PATH: String = "res://src/visual/shaders/fog_of_war.gdshader"
const EXPECTED_BYTE_COUNT: int = SimTypes.GRID_COLS * SimTypes.GRID_ROWS * 2

var _viewer_team: int = SimTypes.Team.BLUE
var _fog_img: Image = null
var _fog_tex: ImageTexture = null
var _sprite: Sprite2D = null
var _material: ShaderMaterial = null
var _cached_bytes: PackedByteArray = PackedByteArray()
var _is_initialized: bool = false
var _dirty: bool = true


func _ready() -> void:
	if not _is_initialized:
		_init_visuals()


func setup(p_viewer_team: int = SimTypes.Team.BLUE) -> void:
	_viewer_team = _sanitize_team(p_viewer_team)
	if not _is_initialized:
		_init_visuals()
	else:
		_reset_blank_fog()
	_cached_bytes.clear()
	_dirty = true


func set_viewer_team(p_team: int) -> void:
	var clamped_team: int = _sanitize_team(p_team)
	if clamped_team != _viewer_team:
		_viewer_team = clamped_team
		_dirty = true


func get_viewer_team() -> int:
	return _viewer_team


func get_fog_texture() -> ImageTexture:
	return _fog_tex


func set_fog_colors(p_unexplored: Color, p_explored: Color) -> void:
	if _material != null:
		_material.set_shader_parameter("unexplored_color", p_unexplored)
		_material.set_shader_parameter("explored_color", p_explored)


func update_from_fog_grid(fog: FogGrid, force: bool = false) -> void:
	if fog == null:
		return
	if not _is_initialized:
		_init_visuals()

	var bytes: PackedByteArray = fog.get_rg8_bytes(_viewer_team)
	if bytes.size() != EXPECTED_BYTE_COUNT:
		return
	if not force and not _dirty and bytes == _cached_bytes:
		return

	var img: Image = Image.create_from_data(
		SimTypes.GRID_COLS,
		SimTypes.GRID_ROWS,
		false,
		Image.FORMAT_RG8,
		bytes
	)
	if img == null:
		return

	_fog_img = img
	if _fog_tex == null:
		_fog_tex = ImageTexture.create_from_image(_fog_img)
		if _sprite != null:
			_sprite.texture = _fog_tex
	else:
		_fog_tex.update(_fog_img)

	_cached_bytes = bytes.duplicate()
	_dirty = false


func _init_visuals() -> void:
	_reset_blank_fog()

	if _material == null:
		_material = ShaderMaterial.new()
		if ResourceLoader.exists(FOG_SHADER_PATH):
			var shader: Shader = load(FOG_SHADER_PATH) as Shader
			if shader != null:
				_material.shader = shader

	if _sprite == null:
		_sprite = Sprite2D.new()
		_sprite.name = "FogOverlaySprite"
		_sprite.centered = false
		_sprite.position = Vector2.ZERO
		_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_sprite.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
		_sprite.material = _material
		add_child(_sprite)

	_sprite.texture = _fog_tex
	_sprite.scale = Vector2(
		SimTypes.MAP_SIZE.x / float(SimTypes.GRID_COLS),
		SimTypes.MAP_SIZE.y / float(SimTypes.GRID_ROWS)
	)
	_is_initialized = true


func _reset_blank_fog() -> void:
	var init_bytes: PackedByteArray = PackedByteArray()
	init_bytes.resize(EXPECTED_BYTE_COUNT)
	_fog_img = Image.create_from_data(
		SimTypes.GRID_COLS,
		SimTypes.GRID_ROWS,
		false,
		Image.FORMAT_RG8,
		init_bytes
	)
	if _fog_tex == null:
		_fog_tex = ImageTexture.create_from_image(_fog_img)
	else:
		_fog_tex.update(_fog_img)
	if _sprite != null:
		_sprite.texture = _fog_tex


func _sanitize_team(p_team: int) -> int:
	return clampi(p_team, SimTypes.Team.BLUE, SimTypes.Team.RED)
