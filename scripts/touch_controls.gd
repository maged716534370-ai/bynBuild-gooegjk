class_name TouchControls
extends Control
## Real multi-touch controls: floating move stick (left), look-drag (right), action buttons.
## Mouse is emulated as touch on desktop (project setting), so it is testable in the editor.

signal zoom_requested(dir: float)
signal pause_requested

var move_vec := Vector2.ZERO
var _look_accum := Vector2.ZERO
var _stick_id := -1
var _stick_origin := Vector2.ZERO
var _stick_pos := Vector2.ZERO
var _look_id := -1
var _btn_touch: Dictionary = {}     # touch index -> button name
var _toggles: Dictionary = {}       # button name -> bool
var interact_label := "تفاعل"
const STICK_R := 90.0

# name: [action, label, offset from right/bottom (x,y), radius, kind]  kind: hold | tap | toggle
var _buttons := {
	"fire": ["fire", "نار", Vector2(150, 150), 72.0, "hold"],
	"aim": ["aim", "تصويب", Vector2(300, 100), 50.0, "hold"],
	"jump": ["jump", "قفز", Vector2(110, 300), 52.0, "tap"],
	"interact": ["interact", "تفاعل", Vector2(270, 250), 48.0, "tap"],
	"reload": ["reload", "تلقيم", Vector2(420, 90), 44.0, "tap"],
	"switch": ["switch_weapon", "سلاح", Vector2(420, 210), 42.0, "tap"],
	"drop": ["drop_weapon", "إسقاط", Vector2(530, 90), 36.0, "tap"],
	"sprint": ["sprint", "جري", Vector2(-1, -1), 44.0, "toggle"],
	"crouch": ["crouch", "انحناء", Vector2(-1, -1), 40.0, "toggle"],
	"pause": ["pause", "II", Vector2(-1, -1), 34.0, "tap"],
	"zoom_in": ["", "+", Vector2(-1, -1), 28.0, "tap"],
	"zoom_out": ["", "−", Vector2(-1, -1), 28.0, "tap"],
}

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	for b in _buttons:
		_toggles[b] = false

func consume_look() -> Vector2:
	var l := _look_accum
	_look_accum = Vector2.ZERO
	return l

func _btn_center(name: String) -> Vector2:
	var s := get_viewport_rect().size
	var o: Vector2 = _buttons[name][2]
	match name:
		"sprint": return Vector2(190, s.y - 330)
		"crouch": return Vector2(320, s.y - 300)
		"pause": return Vector2(s.x - 60, 60)
		"zoom_in": return Vector2(s.x - 140, 60)
		"zoom_out": return Vector2(s.x - 205, 60)
	return Vector2(s.x - o.x, s.y - o.y)

func _hit_button(pos: Vector2) -> String:
	for b in _buttons:
		if pos.distance_to(_btn_center(b)) <= float(_buttons[b][3]) + 8.0:
			return b
	return ""

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var s := get_viewport_rect().size
	if event is InputEventScreenTouch:
		var pos: Vector2 = get_viewport().get_canvas_transform().affine_inverse() * event.position
		if event.pressed:
			var b := _hit_button(pos)
			if b != "":
				_press(b, event.index)
			elif pos.x < s.x * 0.45 and _stick_id == -1:
				_stick_id = event.index
				_stick_origin = pos
				_stick_pos = pos
				move_vec = Vector2.ZERO
			elif _look_id == -1:
				_look_id = event.index
		else:
			if event.index == _stick_id:
				_stick_id = -1
				move_vec = Vector2.ZERO
			elif event.index == _look_id:
				_look_id = -1
			elif _btn_touch.has(event.index):
				_release(_btn_touch[event.index], event.index)
		queue_redraw()
	elif event is InputEventScreenDrag:
		var pos2: Vector2 = get_viewport().get_canvas_transform().affine_inverse() * event.position
		if event.index == _stick_id:
			var off := pos2 - _stick_origin
			if off.length() > STICK_R:
				off = off.normalized() * STICK_R
			_stick_pos = _stick_origin + off
			move_vec = off / STICK_R
			queue_redraw()
		elif event.index == _look_id:
			_look_accum += event.relative
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		pause_requested.emit()

func _press(b: String, idx: int) -> void:
	var def: Array = _buttons[b]
	_btn_touch[idx] = b
	match b:
		"pause":
			pause_requested.emit()
			return
		"zoom_in":
			zoom_requested.emit(-1.0)
			return
		"zoom_out":
			zoom_requested.emit(1.0)
			return
	if def[4] == "toggle":
		_toggles[b] = not _toggles[b]
		if _toggles[b]:
			Input.action_press(def[0])
		else:
			Input.action_release(def[0])
	else:
		Input.action_press(def[0])

func _release(b: String, idx: int) -> void:
	_btn_touch.erase(idx)
	var def: Array = _buttons[b]
	if def[0] == "" or def[4] == "toggle" or b == "pause":
		return
	Input.action_release(def[0])

func release_all() -> void:
	for b in _buttons:
		var a: String = _buttons[b][0]
		if a != "":
			Input.action_release(a)
		_toggles[b] = false
	_btn_touch.clear()
	_stick_id = -1
	_look_id = -1
	move_vec = Vector2.ZERO

func _draw() -> void:
	var font := ThemeDB.fallback_font
	# stick
	if _stick_id != -1:
		draw_circle(_stick_origin, STICK_R, Color(1, 1, 1, 0.12))
		draw_arc(_stick_origin, STICK_R, 0, TAU, 40, Color(1, 1, 1, 0.4), 3.0)
		draw_circle(_stick_pos, 36.0, Color(1, 1, 1, 0.35))
	else:
		var s := get_viewport_rect().size
		draw_arc(Vector2(150, s.y - 150), STICK_R, 0, TAU, 40, Color(1, 1, 1, 0.18), 3.0)
	for b in _buttons:
		var c := _btn_center(b)
		var r: float = _buttons[b][3]
		var on: bool = _btn_touch.values().has(b) or _toggles[b]
		draw_circle(c, r, Color(0.9, 0.4, 0.1, 0.55) if on else Color(0, 0, 0, 0.35))
		draw_arc(c, r, 0, TAU, 32, Color(1, 1, 1, 0.55), 2.5)
		var label: String = interact_label if b == "interact" else _buttons[b][1]
		var fs := 18 if r > 40.0 else 16
		var ts := font.get_string_size(label, HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
		draw_string(font, c + Vector2(-ts.x * 0.5, fs * 0.35), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
