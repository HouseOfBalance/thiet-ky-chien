class_name ProceduralUnitArt
extends RefCounted

# Procedural art Stylized 2D Top-Down 3/4 (Magenta Armor Key + static texture cache cho 10 vai trò / 140 đơn vị).
const KEY_PRIMARY: Color = Color(0.95, 0.12, 0.88, 1.0)
const KEY_SHADE: Color = Color(0.68, 0.08, 0.62, 1.0)
const OUTLINE: Color = Color(0.12, 0.11, 0.15, 1.0)
const SKIN: Color = Color(0.94, 0.76, 0.60, 1.0)
const STEEL_HI: Color = Color(0.88, 0.92, 0.96, 1.0)
const STEEL: Color = Color(0.62, 0.68, 0.75, 1.0)
const WOOD: Color = Color(0.66, 0.43, 0.22, 1.0)
const HORSE: Color = Color(0.55, 0.35, 0.20, 1.0)
const GOLD: Color = Color(0.95, 0.78, 0.25, 1.0)
const CYAN: Color = Color(0.28, 0.92, 0.98, 1.0)
const ROLE_SCALES: Array[float] = [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.12, 1.0, 0.88, 1.28]
const WEAPON_OFFSETS: Array[Vector2] = [Vector2(5.0, 1.0), Vector2(12.0, -2.0), Vector2(5.0, 0.0), Vector2(14.0, -5.0), Vector2(7.0, 0.0), Vector2(6.0, -4.0), Vector2(15.0, -6.0), Vector2(-4.0, -9.0), Vector2(4.0, -1.0), Vector2(9.0, -5.0)]
const WPN_SIZES: Array[Vector2i] = [Vector2i(36, 36), Vector2i(52, 24), Vector2i(32, 32), Vector2i(56, 28), Vector2i(38, 28), Vector2i(36, 42), Vector2i(60, 30), Vector2i(52, 38), Vector2i(36, 34), Vector2i(48, 44)]
const DIRS: Array[Vector2i] = [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]
static var _tex_cache: Dictionary = {}

static func warm_cache() -> void:
	if not _tex_cache.is_empty():
		return
	_tex_cache["shadow_inf"] = _build_shadow_tex(32, 16, 13.0, 5.5); _tex_cache["shadow_cav"] = _build_shadow_tex(48, 20, 21.0, 7.5)
	_tex_cache["shadow_siege"] = _build_shadow_tex(54, 24, 24.0, 9.5); _tex_cache["mount_siege"] = _build_siege_tex()
	_tex_cache["mount_cav"] = _build_horse_tex(false); _tex_cache["mount_hcav"] = _build_horse_tex(true)
	for r: int in range(10):
		_tex_cache["body_" + str(r)] = _build_body_tex(r); _tex_cache["wpn_" + str(r)] = _build_weapon_tex(r)

static func configure_unit_rig(rig: Node2D, role: int, unit_def: UnitDef, team_material: ShaderMaterial) -> void:
	if _tex_cache.is_empty():
		warm_cache()
	var safe_role: int = clampi(role, SimTypes.UnitRole.SHIELD, SimTypes.UnitRole.HERO)
	var is_cav: bool = safe_role == SimTypes.UnitRole.CAVALRY or safe_role == SimTypes.UnitRole.HEAVY_CAV
	var is_siege: bool = safe_role == SimTypes.UnitRole.SIEGE
	var sc: Vector2 = Vector2.ONE * ROLE_SCALES[safe_role]
	var sh_key: String = "shadow_siege" if is_siege else ("shadow_cav" if is_cav else "shadow_inf")
	var shadow: Sprite2D = _ensure_sprite(rig, "Shadow", 0, _tex_cache[sh_key] as ImageTexture, Vector2.ZERO, null, true)
	shadow.position = Vector2(0.0, 4.0); shadow.scale = sc; shadow.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var body_pivot: Node2D = _ensure_node2d(rig, "BodyPivot", 1, Vector2.ZERO, sc)
	body_pivot.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var m_key: String = "mount_siege" if is_siege else ("mount_hcav" if safe_role == SimTypes.UnitRole.HEAVY_CAV else "mount_cav")
	_ensure_sprite(body_pivot, "MountSprite", 0, _tex_cache[m_key] as ImageTexture, Vector2(0.0, -12.0), team_material, is_cav or is_siege)
	var use_override: bool = unit_def != null and unit_def.sprite_sheet_override != null
	var b_tex: Texture2D = unit_def.sprite_sheet_override if use_override else (_tex_cache["body_" + str(safe_role)] as Texture2D)
	var body_sprite: Sprite2D = _ensure_sprite(body_pivot, "BodySprite", 1, b_tex, Vector2(0.0, -20.0 if is_cav else -14.0), team_material, true)
	body_sprite.hframes = maxi(1, unit_def.sprite_hframes) if use_override else 1
	body_sprite.vframes = maxi(1, unit_def.sprite_vframes) if use_override else 1; body_sprite.frame = 0
	var weapon_pivot: Node2D = _ensure_node2d(body_pivot, "WeaponPivot", 2, Vector2(4.0, -14.0), Vector2.ONE)
	_ensure_sprite(weapon_pivot, "WeaponSprite", 0, _tex_cache["wpn_" + str(safe_role)] as ImageTexture, WEAPON_OFFSETS[safe_role], team_material, true)
	if rig.has_meta(&"_unit_anim_cache"):
		rig.remove_meta(&"_unit_anim_cache")

static func _build_shadow_tex(w: int, h: int, rx: float, ry: float) -> ImageTexture:
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y: int in range(h):
		for x: int in range(w):
			var d2: float = pow((float(x) - float(w - 1) * 0.5) / rx, 2.0) + pow((float(y) - float(h - 1) * 0.5) / ry, 2.0)
			if d2 < 1.0:
				img.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.34 * pow(1.0 - d2, 0.65)))
	return ImageTexture.create_from_image(img)

static func _build_horse_tex(heavy: bool) -> ImageTexture:
	var img: Image = Image.create(56, 48, false, Image.FORMAT_RGBA8)
	var coat: Color = HORSE.darkened(0.18) if heavy else HORSE
	var h_dark: Color = coat.darkened(0.32)
	_caps(img, PackedVector2Array([Vector2(14, 23), Vector2(6, 31), Vector2(17, 29), Vector2(15, 37), Vector2(32, 29), Vector2(35, 37), Vector2(32, 22), Vector2(38, 12)]), 2.0, h_dark)
	_caps(img, PackedVector2Array([Vector2(21, 29), Vector2(20, 38), Vector2(35, 29), Vector2(39, 38)]), 2.1, STEEL if heavy else coat)
	_seg(img, 20.5, 25.5, 33.5, 25.5, 6.2, coat); _seg(img, 20.5, 28.0, 32.5, 28.0, 3.0, h_dark)
	_caps(img, PackedVector2Array([Vector2(35, 24), Vector2(41, 15), Vector2(41, 14), Vector2(47, 20)]), 3.8, STEEL if heavy else coat); _poly(img, PackedVector2Array([Vector2(39, 12), Vector2(42, 8), Vector2(43, 13)]), h_dark)
	if heavy:
		_rects(img, PackedInt32Array([14, 24, 25, 8]), KEY_PRIMARY); _rects(img, PackedInt32Array([14, 29, 25, 3]), KEY_SHADE); _rects(img, PackedInt32Array([14, 19, 12, 6]), STEEL)
		_rects(img, PackedInt32Array([14, 32, 25, 2, 30, 26, 10, 2]), GOLD); _rects(img, PackedInt32Array([16, 20, 8, 3, 30, 20, 10, 6]), STEEL_HI); _seg(img, 45.0, 12.0, 51.0, 9.0, 1.3, GOLD)
	else:
		_rects(img, PackedInt32Array([18, 20, 15, 6]), KEY_PRIMARY); _rects(img, PackedInt32Array([18, 26, 15, 4]), KEY_SHADE); _rects(img, PackedInt32Array([18, 30, 15, 1]), GOLD); _seg(img, 33.0, 23.0, 39.0, 20.0, 1.4, KEY_PRIMARY)
	_seg(img, 42.0, 13.0, 48.0, 19.0, 1.9, STEEL_HI); img.set_pixel(43, 16, OUTLINE)
	return ImageTexture.create_from_image(_outline(img))

static func _build_siege_tex() -> ImageTexture:
	var img: Image = Image.create(60, 48, false, Image.FORMAT_RGBA8)
	var w_dark: Color = WOOD.darkened(0.34)
	_caps(img, PackedVector2Array([Vector2(18, 30), Vector2(18, 30), Vector2(41, 30), Vector2(41, 30)]), 5.4, w_dark)
	_caps(img, PackedVector2Array([Vector2(16, 27), Vector2(28, 16), Vector2(40, 27), Vector2(28, 16), Vector2(42, 18), Vector2(49, 27)]), 2.2, WOOD)
	_rects(img, PackedInt32Array([9, 25, 42, 6]), WOOD); _rects(img, PackedInt32Array([9, 29, 42, 2]), w_dark); _rects(img, PackedInt32Array([10, 25, 4, 6, 46, 25, 4, 6]), STEEL); _rects(img, PackedInt32Array([25, 14, 6, 4]), GOLD)
	for wx: float in PackedFloat32Array([15.0, 43.0]):
		_seg(img, wx, 32.0, wx, 32.0, 6.6, STEEL); _seg(img, wx, 32.0, wx, 32.0, 5.0, WOOD)
		_caps(img, PackedVector2Array([Vector2(wx - 4.0, 32), Vector2(wx + 4.0, 32), Vector2(wx, 28), Vector2(wx, 36)]), 1.0, w_dark); _seg(img, wx, 32.0, wx, 32.0, 1.8, GOLD)
	return ImageTexture.create_from_image(_outline(img))

static func _build_body_tex(role: int) -> ImageTexture:
	var img: Image = Image.create(48, 48, false, Image.FORMAT_RGBA8)
	var w_dark: Color = WOOD.darkened(0.32)
	if role == SimTypes.UnitRole.SIEGE:
		_caps(img, PackedVector2Array([Vector2(12, 35), Vector2(12, 38), Vector2(16, 35), Vector2(16, 38)]), 1.6, w_dark)
		_seg(img, 14.0, 27.0, 14.0, 32.0, 4.2, KEY_PRIMARY); _seg(img, 15.0, 25.0, 22.0, 24.0, 1.6, WOOD); _seg(img, 14.0, 19.0, 14.5, 19.0, 3.6, SKIN); _seg(img, 13.5, 16.0, 15.0, 16.0, 3.8, STEEL)
		_rects(img, PackedInt32Array([21, 17, 13, 11]), STEEL); _rects(img, PackedInt32Array([23, 19, 9, 7]), KEY_PRIMARY); _rects(img, PackedInt32Array([27, 19, 5, 7]), KEY_SHADE); _rects(img, PackedInt32Array([25, 15, 5, 3]), GOLD)
		return ImageTexture.create_from_image(_outline(img))
	var fg: Image = Image.create(48, 48, false, Image.FORMAT_RGBA8)
	var head: Image = Image.create(48, 48, false, Image.FORMAT_RGBA8)
	if role == SimTypes.UnitRole.CAVALRY or role == SimTypes.UnitRole.HEAVY_CAV:
		_seg(fg, 24.0, 31.0, 26.0, 38.0, 2.6, STEEL_HI if role == SimTypes.UnitRole.HEAVY_CAV else STEEL); fg.fill_rect(Rect2i(25, 38, 4, 2), GOLD if role == SimTypes.UnitRole.HEAVY_CAV else STEEL.darkened(0.35))
	elif role == SimTypes.UnitRole.MYSTIC:
		_poly(fg, PackedVector2Array([Vector2(19, 25), Vector2(30, 25), Vector2(32, 38), Vector2(15, 38)]), KEY_PRIMARY)
		_poly(fg, PackedVector2Array([Vector2(19, 25), Vector2(23, 25), Vector2(22, 38), Vector2(15, 38)]), KEY_SHADE); fg.fill_rect(Rect2i(15, 37, 17, 2), GOLD)
	else:
		_caps(fg, PackedVector2Array([Vector2(21, 35), Vector2(21, 38), Vector2(27, 35), Vector2(27, 38)]), 1.9, STEEL if role == SimTypes.UnitRole.HERO else w_dark)
	_seg(fg, 24.0, 26.5, 24.0, 28.5, 6.0, KEY_PRIMARY); fg.fill_rect(Rect2i(18, 27, 5, 6), KEY_SHADE); _seg(head, 24.0, 16.5, 25.0, 16.5, 5.5, SKIN); head.fill_rect(Rect2i(20, 18, 5, 3), SKIN.darkened(0.16))
	if role == SimTypes.UnitRole.SHIELD or role == SimTypes.UnitRole.CAVALRY or role == SimTypes.UnitRole.HEAVY_CAV:
		_poly(img, PackedVector2Array([Vector2(22, 20), Vector2(10, 35), Vector2(21, 36)]), KEY_SHADE); _poly(img, PackedVector2Array([Vector2(22, 20), Vector2(13, 33), Vector2(20, 34)]), KEY_PRIMARY)
	if role == SimTypes.UnitRole.SHIELD or role == SimTypes.UnitRole.CAVALRY or role == SimTypes.UnitRole.HEAVY_CAV or role == SimTypes.UnitRole.HERO:
		fg.fill_rect(Rect2i(19, 22, 10, 7), STEEL); fg.fill_rect(Rect2i(21, 23, 6, 4), STEEL_HI); _seg(fg, 20.0, 23.0, 28.0, 23.0, 2.5, GOLD if role == SimTypes.UnitRole.HERO else STEEL_HI); fg.fill_rect(Rect2i(19, 29, 10, 2), GOLD)
	match role:
		SimTypes.UnitRole.SHIELD:
			_seg(head, 24.0, 9.0, 15.0, 12.0, 2.2, KEY_PRIMARY); _seg(head, 22.5, 14.0, 25.5, 14.0, 4.6, STEEL)
			_seg(head, 23.5, 12.5, 25.5, 12.5, 2.3, STEEL_HI); head.fill_rect(Rect2i(19, 14, 4, 6), STEEL.darkened(0.35)); head.fill_rect(Rect2i(19, 14, 11, 1), GOLD)
		SimTypes.UnitRole.SPEAR, SimTypes.UnitRole.CROSSBOW:
			var xb: bool = role == SimTypes.UnitRole.CROSSBOW
			if xb:
				_rects(img, PackedInt32Array([13, 21, 5, 9]), w_dark); _rects(img, PackedInt32Array([13, 19, 4, 2]), Color.WHITE); head.fill_rect(Rect2i(22, 14, 8, 5), STEEL); head.fill_rect(Rect2i(25, 16, 5, 1), OUTLINE)
			fg.fill_rect(Rect2i(19, 22, 10, 6), STEEL.darkened(0.12) if xb else STEEL); _seg(fg, 19.0, 22.0, 28.0, 31.0, 1.3, w_dark); fg.fill_rect(Rect2i(18, 30, 11, 2), GOLD if xb else w_dark)
			_seg(head, 19.0, 11.0, 14.0, 9.0, 1.6, KEY_PRIMARY); _seg(head, 23.5, 12.0, 24.5, 12.0, 4.5, STEEL); _caps(head, PackedVector2Array([Vector2(21, 9), Vector2(26, 9), Vector2(15, 14), Vector2(33, 14)]), 1.6, STEEL_HI)
		SimTypes.UnitRole.ARCHER, SimTypes.UnitRole.MYSTIC:
			_seg(head, 22.5, 15.5, 23.5, 15.5, 5.9, KEY_PRIMARY); _poly(head, PackedVector2Array([Vector2(22, 10), Vector2(12, 13), Vector2(19, 17), Vector2(24, 22), Vector2(18, 22)]), KEY_SHADE)
			if role == SimTypes.UnitRole.MYSTIC:
				_rects(fg, PackedInt32Array([23, 22, 4, 15]), GOLD); _rects(fg, PackedInt32Array([24, 24, 2, 11]), CYAN); _seg(fg, 19.0, 22.5, 29.0, 22.5, 2.0, GOLD)
				head.fill_rect(Rect2i(23, 14, 7, 6), OUTLINE); head.fill_rect(Rect2i(21, 11, 9, 2), GOLD); head.set_pixel(26, 17, CYAN); head.set_pixel(29, 17, CYAN)
			else:
				_seg(img, 14.0, 15.0, 18.0, 26.0, 2.4, w_dark); _rects(img, PackedInt32Array([12, 11, 3, 3]), Color.WHITE); _rects(img, PackedInt32Array([14, 12, 2, 2]), GOLD)
				_caps(fg, PackedVector2Array([Vector2(20.5, 23), Vector2(20.5, 29), Vector2(27.5, 23), Vector2(27.5, 29)]), 1.6, WOOD); fg.fill_rect(Rect2i(19, 30, 10, 2), w_dark); fg.set_pixel(25, 30, GOLD); _seg(head, 26.2, 16.8, 26.2, 16.8, 3.8, SKIN)
		SimTypes.UnitRole.WORKER:
			_seg(img, 15.0, 21.0, 16.0, 28.0, 4.0, WOOD.lightened(0.2)); _rects(img, PackedInt32Array([13, 16, 4, 3]), GOLD); _rects(img, PackedInt32Array([11, 18, 4, 3]), WOOD)
			_caps(fg, PackedVector2Array([Vector2(21, 23), Vector2(21, 30), Vector2(27, 23), Vector2(27, 30)]), 1.3, w_dark); _seg(fg, 26.0, 25.0, 29.0, 29.0, 1.7, SKIN)
			_seg(head, 23.0, 12.5, 25.0, 12.5, 4.6, w_dark); _seg(head, 19.0, 13.0, 13.0, 16.0, 1.4, KEY_PRIMARY); head.fill_rect(Rect2i(19, 12, 11, 2), Color(0.95, 0.86, 0.45))
		SimTypes.UnitRole.HERO:
			_rects(img, PackedInt32Array([13, 3, 2, 23, 3, 4, 12, 2]), GOLD); _poly(img, PackedVector2Array([Vector2(13, 5), Vector2(3, 5), Vector2(6, 9), Vector2(3, 13), Vector2(13, 13)]), KEY_PRIMARY); img.fill_rect(Rect2i(8, 8, 4, 2), GOLD)
			_poly(img, PackedVector2Array([Vector2(23, 19), Vector2(6, 36), Vector2(23, 38)]), KEY_SHADE); _poly(img, PackedVector2Array([Vector2(23, 20), Vector2(9, 35), Vector2(22, 37)]), KEY_PRIMARY); _seg(img, 7.0, 36.0, 22.0, 38.0, 1.1, GOLD)
			_seg(head, 23.5, 12.5, 25.5, 12.5, 4.5, KEY_PRIMARY); _rects(head, PackedInt32Array([19, 11, 11, 3, 19, 7, 2, 4, 24, 6, 3, 5, 29, 7, 2, 4]), GOLD); head.set_pixel(25, 9, CYAN)
		_:
			_seg(head, 24.0, 8.0, 13.0, 12.0, 2.6, KEY_PRIMARY); _rects(head, PackedInt32Array([19, 10, 11, 11]), STEEL); _rects(head, PackedInt32Array([23, 10, 7, 10]), STEEL_HI)
			head.fill_rect(Rect2i(27, 12, 1, 8), GOLD); head.fill_rect(Rect2i(25, 15, 5, 1), OUTLINE)
			if role == SimTypes.UnitRole.HEAVY_CAV:
				_seg(head, 21.0, 11.0, 14.0, 5.0, 1.7, GOLD); _seg(head, 27.0, 11.0, 33.0, 5.0, 1.7, STEEL_HI)
	img.blend_rect(fg, Rect2i(0, 0, 48, 48), Vector2i.ZERO); _outline(img)
	if role == SimTypes.UnitRole.SHIELD or role == SimTypes.UnitRole.SPEAR or role == SimTypes.UnitRole.ARCHER or role == SimTypes.UnitRole.WORKER or role == SimTypes.UnitRole.HERO:
		head.set_pixel(26, 17, OUTLINE); head.set_pixel(29, 17, OUTLINE)
	img.blend_rect(_outline(head), Rect2i(0, 0, 48, 48), Vector2i.ZERO)
	return ImageTexture.create_from_image(img)

static func _build_weapon_tex(role: int) -> ImageTexture:
	var sz: Vector2i = WPN_SIZES[role]
	var img: Image = Image.create(sz.x, sz.y, false, Image.FORMAT_RGBA8)
	var w_dark: Color = WOOD.darkened(0.32)
	match role:
		SimTypes.UnitRole.SHIELD:
			_seg(img, 15.0, 19.0, 19.0, 15.0, 1.4, w_dark); _seg(img, 17.0, 13.0, 21.0, 17.0, 1.3, GOLD); _seg(img, 20.0, 14.0, 31.0, 5.0, 2.0, STEEL_HI); _outline(img)
			var sh: Image = Image.create(36, 36, false, Image.FORMAT_RGBA8)
			_poly(sh, PackedVector2Array([Vector2(8, 10), Vector2(23, 10), Vector2(23, 20), Vector2(15.5, 30), Vector2(8, 20)]), STEEL_HI); _poly(sh, PackedVector2Array([Vector2(10, 12), Vector2(21, 12), Vector2(21, 20), Vector2(15.5, 27), Vector2(10, 20)]), KEY_PRIMARY)
			_poly(sh, PackedVector2Array([Vector2(15.5, 12), Vector2(21, 12), Vector2(21, 20), Vector2(15.5, 27)]), KEY_SHADE); _caps(sh, PackedVector2Array([Vector2(15.5, 14.5), Vector2(15.5, 22), Vector2(12.5, 17.5), Vector2(18.5, 17.5)]), 1.3, GOLD)
			img.blend_rect(_outline(sh), Rect2i(0, 0, 36, 36), Vector2i.ZERO)
			return ImageTexture.create_from_image(img)
		SimTypes.UnitRole.SPEAR:
			_poly(img, PackedVector2Array([Vector2(33, 13), Vector2(29, 19), Vector2(35, 18)]), KEY_PRIMARY); img.fill_rect(Rect2i(4, 11, 32, 3), w_dark); img.fill_rect(Rect2i(7, 11, 29, 1), WOOD)
			_poly(img, PackedVector2Array([Vector2(33, 11), Vector2(31, 4), Vector2(39, 6), Vector2(38, 18), Vector2(34, 13)]), STEEL_HI); img.fill_rect(Rect2i(35, 10, 2, 5), GOLD); _poly(img, PackedVector2Array([Vector2(36, 9), Vector2(47, 12), Vector2(36, 15)]), STEEL_HI)
		SimTypes.UnitRole.ARCHER:
			img.fill_rect(Rect2i(10, 6, 1, 20), Color.WHITE); _caps(img, PackedVector2Array([Vector2(10, 5), Vector2(18, 12), Vector2(18, 12), Vector2(18, 20), Vector2(18, 20), Vector2(10, 27)]), 1.7, WOOD)
			img.fill_rect(Rect2i(17, 14, 3, 4), GOLD); img.fill_rect(Rect2i(7, 14, 4, 2), KEY_PRIMARY); img.fill_rect(Rect2i(9, 15, 16, 2), WOOD); _poly(img, PackedVector2Array([Vector2(24, 13), Vector2(29, 16), Vector2(24, 19)]), STEEL_HI)
		SimTypes.UnitRole.CROSSBOW:
			_caps(img, PackedVector2Array([Vector2(18, 5), Vector2(14, 14), Vector2(18, 23), Vector2(14, 14)]), 0.9, Color.WHITE); img.fill_rect(Rect2i(6, 13, 21, 4), w_dark); img.fill_rect(Rect2i(8, 13, 8, 2), KEY_PRIMARY)
			_caps(img, PackedVector2Array([Vector2(25, 14), Vector2(18, 4), Vector2(25, 14), Vector2(18, 24)]), 1.8, STEEL_HI); img.fill_rect(Rect2i(16, 13, 13, 2), WOOD); _poly(img, PackedVector2Array([Vector2(28, 11), Vector2(35, 14), Vector2(28, 17)]), STEEL_HI)
		SimTypes.UnitRole.MYSTIC:
			_seg(img, 14.0, 36.0, 20.0, 12.0, 1.6, GOLD); _poly(img, PackedVector2Array([Vector2(19, 15), Vector2(12, 22), Vector2(17, 23)]), KEY_PRIMARY); _caps(img, PackedVector2Array([Vector2(20, 13), Vector2(15, 9), Vector2(20, 13), Vector2(25, 9)]), 1.5, GOLD)
			_seg(img, 20.0, 8.5, 20.0, 8.5, 4.0, CYAN); _seg(img, 20.0, 8.5, 20.0, 8.5, 2.1, GOLD); img.set_pixel(19, 7, Color.WHITE)
		SimTypes.UnitRole.SIEGE:
			_caps(img, PackedVector2Array([Vector2(13, 8), Vector2(7, 20), Vector2(15, 10), Vector2(12, 21)]), 1.1, w_dark); _seg(img, 10.0, 21.0, 10.0, 21.0, 5.4, STEEL.darkened(0.25)); _seg(img, 9.0, 19.5, 9.5, 19.5, 2.8, STEEL_HI)
			_seg(img, 29.0, 28.0, 13.0, 8.0, 2.6, WOOD); _seg(img, 29.0, 28.0, 29.0, 28.0, 3.2, STEEL); _poly(img, PackedVector2Array([Vector2(15, 9), Vector2(22, 6), Vector2(19, 12)]), KEY_PRIMARY)
		SimTypes.UnitRole.WORKER:
			_seg(img, 11.0, 23.0, 11.5, 23.0, 3.6, WOOD.lightened(0.18)); img.fill_rect(Rect2i(10, 19, 4, 2), GOLD); _seg(img, 14.0, 24.0, 23.0, 10.0, 1.6, WOOD)
			_caps(img, PackedVector2Array([Vector2(16, 6), Vector2(23, 10), Vector2(23, 10), Vector2(29, 16)]), 1.9, STEEL_HI)
		SimTypes.UnitRole.HERO:
			_poly(img, PackedVector2Array([Vector2(18, 28), Vector2(7, 34), Vector2(13, 38), Vector2(19, 32)]), KEY_PRIMARY); _seg(img, 13.0, 33.0, 19.0, 27.0, 1.7, w_dark); _seg(img, 20.0, 26.0, 42.0, 6.0, 3.4, Color(1.0, 0.46, 0.12))
			_seg(img, 20.0, 26.0, 42.0, 6.0, 2.2, GOLD); _seg(img, 19.0, 27.0, 41.0, 7.0, 1.3, STEEL_HI); _seg(img, 14.0, 23.0, 24.0, 33.0, 1.7, GOLD)
		_:
			var hcav: bool = role == SimTypes.UnitRole.HEAVY_CAV
			_poly(img, PackedVector2Array([Vector2(42, 13), Vector2(24, 15), Vector2(30, 19), Vector2(24, 23), Vector2(42, 21)]), KEY_PRIMARY); _poly(img, PackedVector2Array([Vector2(42, 17), Vector2(30, 19), Vector2(24, 23), Vector2(42, 21)]), KEY_SHADE)
			img.fill_rect(Rect2i(4, 10, 9, 3), w_dark); _poly(img, PackedVector2Array([Vector2(12, 11), Vector2(18, 5), Vector2(18, 17)]), GOLD if hcav else STEEL_HI)
			_poly(img, PackedVector2Array([Vector2(18, 9), Vector2(41, 10), Vector2(41, 13), Vector2(18, 14)]), GOLD if hcav else WOOD); img.fill_rect(Rect2i(40, 9, 3, 5), GOLD); _poly(img, PackedVector2Array([Vector2(42, 8), Vector2(56 if hcav else 52, 11), Vector2(42, 15)]), STEEL_HI)
	return ImageTexture.create_from_image(_outline(img))

static func _ensure_node2d(p: Node, n_name: String, idx: int, pos: Vector2, sc: Vector2) -> Node2D:
	var n: Node2D = p.get_node_or_null(NodePath(n_name)) as Node2D
	if n == null:
		n = Node2D.new(); n.name = n_name; p.add_child(n)
	n.position = pos; n.rotation = 0.0; n.scale = sc; n.modulate = Color.WHITE; p.move_child(n, mini(idx, p.get_child_count() - 1))
	return n

static func _ensure_sprite(p: Node, n_name: String, idx: int, tex: Texture2D, off: Vector2, mat: ShaderMaterial, vis: bool) -> Sprite2D:
	var s: Sprite2D = p.get_node_or_null(NodePath(n_name)) as Sprite2D
	if s == null:
		s = Sprite2D.new(); s.name = n_name; p.add_child(s)
	s.centered = true; s.texture = tex; s.transform = Transform2D.IDENTITY; s.offset = off
	s.modulate = Color.WHITE; s.material = mat; s.visible = vis; p.move_child(s, mini(idx, p.get_child_count() - 1))
	return s

static func _rects(img: Image, d: PackedInt32Array, col: Color) -> void:
	for i: int in range(0, d.size(), 4):
		img.fill_rect(Rect2i(d[i], d[i + 1], d[i + 2], d[i + 3]), col)

static func _caps(img: Image, pts: PackedVector2Array, r: float, col: Color) -> void:
	for i: int in range(0, pts.size(), 2):
		_seg(img, pts[i].x, pts[i].y, pts[i + 1].x, pts[i + 1].y, r, col)

static func _seg(img: Image, ax: float, ay: float, bx: float, by: float, r: float, col: Color) -> void:
	var ab: Vector2 = Vector2(bx - ax, by - ay)
	var len2: float = maxf(ab.length_squared(), 0.0001)
	for y: int in range(maxi(0, int(minf(ay, by) - r) - 1), mini(img.get_height(), int(maxf(ay, by) + r) + 2)):
		for x: int in range(maxi(0, int(minf(ax, bx) - r) - 1), mini(img.get_width(), int(maxf(ax, bx) + r) + 2)):
			var p: Vector2 = Vector2(float(x) + 0.5, float(y) + 0.5)
			if p.distance_squared_to(Vector2(ax, ay) + ab * clampf((p - Vector2(ax, ay)).dot(ab) / len2, 0.0, 1.0)) <= r * r:
				img.set_pixel(x, y, col)

static func _poly(img: Image, pts: PackedVector2Array, col: Color) -> void:
	for y: int in range(img.get_height()):
		for x: int in range(img.get_width()):
			if Geometry2D.is_point_in_polygon(Vector2(float(x) + 0.5, float(y) + 0.5), pts):
				img.set_pixel(x, y, col)

static func _outline(img: Image) -> Image:
	var src: Image = img.duplicate() as Image
	var bounds: Rect2i = Rect2i(0, 0, img.get_width(), img.get_height())
	for y: int in range(bounds.size.y):
		for x: int in range(bounds.size.x):
			if src.get_pixel(x, y).a <= 0.1:
				for d: Vector2i in DIRS:
					if bounds.has_point(Vector2i(x, y) + d) and src.get_pixelv(Vector2i(x, y) + d).a > 0.5:
						img.set_pixel(x, y, OUTLINE)
						break
	return img
