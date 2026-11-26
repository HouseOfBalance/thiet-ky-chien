class_name SFXSynthesizer
extends Node

const MIX_RATE: int = 22050
const INV_RATE: float = 1.0 / 22050.0
const POOL_SIZE: int = 10
const PITCH_MIN: float = 0.92
const PITCH_MAX: float = 1.08
const SFX_ORDER_MOVE: int = 0
const SFX_ORDER_ATTACK: int = 1
const SFX_SWORD_HIT: int = 2
const SFX_SHIELD_BLOCK: int = 3
const SFX_BOW_RELEASE: int = 4
const SFX_HOOF_CHARGE: int = 5
const SFX_UNIT_DOWN: int = 6
const SFX_COUNT: int = 7

@export var muted: bool = false

var _players: Array[AudioStreamPlayer] = []
var _streams: Array[AudioStreamWAV] = []
var _min_interval_usec: PackedInt64Array = PackedInt64Array()
var _last_play_usec: PackedInt64Array = PackedInt64Array()
var _volumes_db: PackedFloat32Array = PackedFloat32Array()
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _pool_cursor: int = 0
var _sfx_bus_idx: int = -1
var _headless_dummy: bool = false
var _is_setup: bool = false

func _ready() -> void:
	setup()

func setup() -> void:
	if _is_setup:
		return
	_is_setup = true
	_rng.randomize()
	_headless_dummy = _detect_headless_or_dummy()
	_sfx_bus_idx = AudioServer.get_bus_index(&"SFX")
	var bus_name: StringName = &"SFX" if _sfx_bus_idx >= 0 else &"Master"
	_players.clear()
	for i: int in POOL_SIZE:
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.name = "SFXPlayer_%d" % i
		player.bus = bus_name
		player.max_polyphony = 1
		add_child(player)
		_players.append(player)
	_streams.resize(SFX_COUNT)
	_min_interval_usec.resize(SFX_COUNT)
	_volumes_db.resize(SFX_COUNT)
	_last_play_usec.resize(SFX_COUNT)
	var synth_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	synth_rng.seed = 0x5A17BEEF
	_register_sfx(SFX_ORDER_MOVE, _synth_order_chime(synth_rng, false), 45000, -2.5)
	_register_sfx(SFX_ORDER_ATTACK, _synth_order_chime(synth_rng, true), 45000, -2.0)
	_register_sfx(SFX_SWORD_HIT, _synth_metal_impact(synth_rng, false), 50000, -5.5)
	_register_sfx(SFX_SHIELD_BLOCK, _synth_metal_impact(synth_rng, true), 55000, -5.0)
	_register_sfx(SFX_BOW_RELEASE, _synth_bow_release(synth_rng), 60000, -6.0)
	_register_sfx(SFX_HOOF_CHARGE, _synth_hoof_charge(synth_rng), 85000, -4.0)
	_register_sfx(SFX_UNIT_DOWN, _synth_unit_down(synth_rng), 75000, -5.5)

func play_order_confirm(is_attack: bool = false) -> void:
	_play_sfx(SFX_ORDER_ATTACK if is_attack else SFX_ORDER_MOVE)

func play_sword_shield_hit(shield_blocked: bool = false) -> void:
	_play_sfx(SFX_SHIELD_BLOCK if shield_blocked else SFX_SWORD_HIT)

func play_bow_release() -> void:
	_play_sfx(SFX_BOW_RELEASE)

func play_hoof_charge() -> void:
	_play_sfx(SFX_HOOF_CHARGE)

func play_unit_down() -> void:
	_play_sfx(SFX_UNIT_DOWN)

func _register_sfx(idx: int, stream: AudioStreamWAV, interval_usec: int, vol_db: float) -> void:
	_streams[idx] = stream
	_min_interval_usec[idx] = interval_usec
	_volumes_db[idx] = vol_db
	_last_play_usec[idx] = -1000000

func _detect_headless_or_dummy() -> bool:
	if DisplayServer.get_name().to_lower() == "headless" or OS.has_feature("dedicated_server"):
		return true
	var driver: String = AudioServer.get_driver_name().to_lower()
	return driver == "dummy" or driver.is_empty()

func _can_play_audio() -> bool:
	if muted or _headless_dummy or not is_inside_tree() or AudioServer.bus_count <= 0:
		return false
	if AudioServer.is_bus_mute(0):
		return false
	return not (_sfx_bus_idx >= 0 and _sfx_bus_idx < AudioServer.bus_count and AudioServer.is_bus_mute(_sfx_bus_idx))

func _play_sfx(sfx_id: int) -> void:
	if not _is_setup:
		setup()
	if not _can_play_audio():
		return
	var now_usec: int = Time.get_ticks_usec()
	if now_usec - _last_play_usec[sfx_id] < _min_interval_usec[sfx_id]:
		return
	_last_play_usec[sfx_id] = now_usec
	var player: AudioStreamPlayer = _acquire_player()
	player.stream = _streams[sfx_id]
	player.volume_db = _volumes_db[sfx_id]
	player.pitch_scale = _rng.randf_range(PITCH_MIN, PITCH_MAX)
	player.play()

func _acquire_player() -> AudioStreamPlayer:
	for offset: int in POOL_SIZE:
		var idx: int = (_pool_cursor + offset) % POOL_SIZE
		var candidate: AudioStreamPlayer = _players[idx]
		if not candidate.playing:
			_pool_cursor = (idx + 1) % POOL_SIZE
			return candidate
	var fallback: AudioStreamPlayer = _players[_pool_cursor]
	_pool_cursor = (_pool_cursor + 1) % POOL_SIZE
	return fallback

func _new_buf(duration: float) -> PackedFloat32Array:
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(maxi(int(duration * float(MIX_RATE)), 1))
	return buf

func _make_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var count: int = samples.size()
	var pcm: PackedByteArray = PackedByteArray()
	pcm.resize(count * 2)
	var fade_in: int = mini(16, count)
	var fade_out: int = mini(64, count)
	for i: int in count:
		var env_edge: float = 1.0
		if i < fade_in:
			env_edge = float(i) / float(maxi(fade_in, 1))
		elif i >= count - fade_out:
			env_edge = float(count - 1 - i) / float(maxi(fade_out, 1))
		var shaped: float = clampf(tanh(samples[i] * 1.15) * env_edge, -0.98, 0.98)
		pcm.encode_s16(i * 2, clampi(roundi(shaped * 32767.0), -32767, 32767))
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	wav.data = pcm
	return wav

func _synth_order_chime(rng: RandomNumberGenerator, is_attack: bool) -> AudioStreamWAV:
	var buf: PackedFloat32Array = _new_buf(0.19 if is_attack else 0.165)
	var step_t: float = 0.062 if is_attack else 0.055
	var f1: float = 440.0 if is_attack else 587.33
	var f2: float = 659.25 if is_attack else 880.0
	var h4_mix: float = 0.14 if is_attack else 0.0
	var d1_p: float = 0.0
	var d2_p: float = 0.0
	for i: int in buf.size():
		var t: float = float(i) * INV_RATE
		d1_p += TAU * ((56.0 if is_attack else 72.0) + 94.0 * exp(-t * 62.0)) * INV_RATE
		var p1: float = TAU * f1 * t
		var s: float = sin(d1_p) * exp(-t * (36.0 if is_attack else 48.0)) * (0.54 if is_attack else 0.42)
		s += rng.randf_range(-1.0, 1.0) * exp(-t * 190.0) * (0.16 if is_attack else 0.08)
		s += (sin(p1) + 0.44 * sin(p1 * 2.0) + 0.22 * sin(p1 * 3.0) + h4_mix * sin(p1 * 4.0)) * (1.0 - exp(-t * 400.0)) * exp(-t * 23.0) * 0.38
		if t >= step_t:
			var t2: float = t - step_t
			var p2: float = TAU * f2 * t2
			if is_attack:
				d2_p += TAU * (62.0 + 98.0 * exp(-t2 * 60.0)) * INV_RATE
				s += sin(d2_p) * exp(-t2 * 34.0) * 0.44
			s += (sin(p2) + 0.40 * sin(p2 * 2.0) + 0.20 * sin(p2 * 3.0) + h4_mix * sin(p2 * 4.0)) * (1.0 - exp(-t2 * 400.0)) * exp(-t2 * 20.0) * 0.42
		buf[i] = s
	return _make_wav(buf)

func _synth_metal_impact(rng: RandomNumberGenerator, shield_blocked: bool) -> AudioStreamWAV:
	var buf: PackedFloat32Array = _new_buf(0.145 if shield_blocked else 0.13)
	var f0: float = 1420.0 if shield_blocked else 980.0
	var body_base: float = 125.0 if shield_blocked else 78.0
	var body_drop: float = 195.0 if shield_blocked else 132.0
	var body_p: float = 0.0
	var prev_n: float = 0.0
	for i: int in buf.size():
		var t: float = float(i) * INV_RATE
		var n: float = rng.randf_range(-1.0, 1.0)
		var hp: float = n - prev_n
		prev_n = n
		body_p += TAU * (body_base + body_drop * exp(-t * 88.0)) * INV_RATE
		var ring: float = 0.35 * sin(TAU * f0 * t) * exp(-t * 28.0) + 0.27 * sin(TAU * f0 * 1.51 * t) * exp(-t * 39.0)
		ring += 0.19 * sin(TAU * f0 * 2.17 * t) * exp(-t * 54.0) + 0.12 * sin(TAU * f0 * 2.94 * t) * exp(-t * 73.0)
		var oak: float = sin(TAU * 485.0 * t) * exp(-t * 95.0) * 0.22 if shield_blocked else 0.0
		var grit: float = hp * exp(-t * (190.0 if shield_blocked else 95.0)) * (0.28 if shield_blocked else 0.34)
		buf[i] = sin(body_p) * exp(-t * 64.0) * 0.52 + oak + grit + ring
	return _make_wav(buf)

func _synth_bow_release(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf: PackedFloat32Array = _new_buf(0.14)
	var str_p: float = 0.0
	var lp_hi: float = 0.0
	var lp_lo: float = 0.0
	for i: int in buf.size():
		var t: float = float(i) * INV_RATE
		var n: float = rng.randf_range(-1.0, 1.0)
		str_p += TAU * (168.0 + 48.0 * exp(-t * 55.0)) * INV_RATE
		var twang: float = 0.44 * sin(str_p) * exp(-t * 28.0) + 0.27 * sin(str_p * 2.0) * exp(-t * 42.0) + 0.15 * sin(str_p * 3.0) * exp(-t * 62.0)
		var a_hi: float = lerpf(0.54, 0.18, clampf(t / 0.14, 0.0, 1.0))
		lp_hi += a_hi * (n - lp_hi)
		lp_lo += (a_hi * 0.35) * (n - lp_lo)
		var whoosh: float = (lp_hi - lp_lo) * sin(clampf(t / 0.13, 0.0, 1.0) * PI) * exp(-t * 11.0) * 0.85
		buf[i] = twang + whoosh + (sin(TAU * 1350.0 * t) + n * 0.8) * exp(-t * 260.0) * 0.24
	return _make_wav(buf)

func _synth_hoof_charge(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf: PackedFloat32Array = _new_buf(0.22)
	var h1_p: float = 0.0
	var h2_p: float = 0.0
	var imp_p: float = 0.0
	var lp: float = 0.0
	for i: int in buf.size():
		var t: float = float(i) * INV_RATE
		var n: float = rng.randf_range(-1.0, 1.0)
		lp += 0.22 * (n - lp)
		h1_p += TAU * (46.0 + 79.0 * exp(-t * 75.0)) * INV_RATE
		var s: float = sin(h1_p) * exp(-t * 46.0) * 0.58 + lp * exp(-t * 70.0) * 0.34
		if t >= 0.052:
			var t2: float = t - 0.052
			h2_p += TAU * (50.0 + 88.0 * exp(-t2 * 78.0)) * INV_RATE
			s += sin(h2_p) * exp(-t2 * 48.0) * 0.54 + lp * exp(-t2 * 75.0) * 0.30
		if t >= 0.102:
			var t3: float = t - 0.102
			imp_p += TAU * (48.0 + 137.0 * exp(-t3 * 55.0)) * INV_RATE
			var lance: float = (0.26 * sin(TAU * 430.0 * t3) + 0.18 * sin(TAU * 890.0 * t3) + 0.20 * sin(TAU * 1540.0 * t3)) * exp(-t3 * 52.0)
			s += sin(imp_p) * exp(-t3 * 28.0) * 0.68 + lance + (n - lp) * exp(-t3 * 58.0) * 0.38
		buf[i] = s
	return _make_wav(buf)

func _synth_unit_down(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf: PackedFloat32Array = _new_buf(0.17)
	var thud_p: float = 0.0
	var lp: float = 0.0
	for i: int in buf.size():
		var t: float = float(i) * INV_RATE
		lp += 0.10 * (rng.randf_range(-1.0, 1.0) - lp)
		thud_p += TAU * (38.0 + 80.0 * exp(-t * 36.0)) * INV_RATE
		var atk: float = 1.0 - exp(-t * 180.0)
		buf[i] = (sin(thud_p) * 0.68 + sin(thud_p * 2.0) * 0.20 * exp(-t * 14.0)) * atk * exp(-t * 21.0) + lp * atk * exp(-t * 32.0) * 0.34
	return _make_wav(buf)
