extends Node
## Settings: graphics quality (low/medium/high/auto), audio, controls. Persisted to user://settings.json

signal changed

const PATH := "user://settings.json"
const QUALITY_NAMES := ["منخفض", "متوسط", "مرتفع", "تلقائي"]

var quality: int = 3            # 0 low, 1 medium, 2 high, 3 auto
var effective_quality: int = 1  # resolved quality (0..2)
var master_volume: float = 0.8
var sfx_volume: float = 0.9
var look_sensitivity: float = 1.0
var _fps_acc := 0.0
var _fps_frames := 0
var _auto_timer := 0.0
var _auto_started := false

func _ready() -> void:
	_setup_input()
	load_settings()
	apply()

func _setup_input() -> void:
	var keys := {
		"move_left": KEY_A, "move_right": KEY_D, "move_forward": KEY_W, "move_back": KEY_S,
		"jump": KEY_SPACE, "sprint": KEY_SHIFT, "crouch": KEY_C, "aim": KEY_Z,
		"fire": KEY_F, "reload": KEY_R, "interact": KEY_E, "switch_weapon": KEY_Q,
		"pause": KEY_ESCAPE, "drop_weapon": KEY_G,
	}
	for a in keys:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
			var ev := InputEventKey.new()
			ev.physical_keycode = keys[a]
			InputMap.action_add_event(a, ev)

func _process(delta: float) -> void:
	if quality != 3:
		return
	_fps_acc += delta
	_fps_frames += 1
	_auto_timer += delta
	if _fps_acc >= 3.0 and _auto_timer >= 6.0:
		var fps := _fps_frames / _fps_acc
		_fps_acc = 0.0
		_fps_frames = 0
		_auto_timer = 0.0
		var q := effective_quality
		if fps < 24.0 and q > 0:
			q -= 1
		elif fps > 55.0 and q < 2:
			q += 1
		if q != effective_quality:
			effective_quality = q
			apply_quality()
	elif _fps_acc >= 3.0:
		_fps_acc = 0.0
		_fps_frames = 0

func detect_initial_quality() -> int:
	var cores := OS.get_processor_count()
	var mem_ok := true
	if cores <= 4:
		return 0
	if cores <= 6:
		return 1
	return 1 if not mem_ok else 2

func apply() -> void:
	if quality == 3:
		if not _auto_started:
			effective_quality = detect_initial_quality()
			_auto_started = true
	else:
		effective_quality = quality
	apply_quality()
	apply_audio()
	changed.emit()

func apply_quality() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	match effective_quality:
		0:
			vp.scaling_3d_scale = 0.6
			vp.msaa_3d = Viewport.MSAA_DISABLED
			RenderingServer.directional_shadow_atlas_set_size(1024, true)
		1:
			vp.scaling_3d_scale = 0.8
			vp.msaa_3d = Viewport.MSAA_DISABLED
			RenderingServer.directional_shadow_atlas_set_size(2048, true)
		_:
			vp.scaling_3d_scale = 1.0
			vp.msaa_3d = Viewport.MSAA_2X
			RenderingServer.directional_shadow_atlas_set_size(4096, true)
	changed.emit()

func apply_audio() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(clampf(master_volume, 0.0001, 1.0)))

func set_quality(q: int) -> void:
	quality = q
	apply()
	save_settings()

func save_settings() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"quality": quality, "master": master_volume, "sfx": sfx_volume, "look": look_sensitivity}))

func load_settings() -> void:
	if not FileAccess.file_exists(PATH):
		return
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		return
	var d = JSON.parse_string(f.get_as_text())
	if typeof(d) != TYPE_DICTIONARY:
		return
	quality = clampi(int(d.get("quality", 3)), 0, 3)
	master_volume = clampf(float(d.get("master", 0.8)), 0.0, 1.0)
	sfx_volume = clampf(float(d.get("sfx", 0.9)), 0.0, 1.0)
	look_sensitivity = clampf(float(d.get("look", 1.0)), 0.3, 3.0)
