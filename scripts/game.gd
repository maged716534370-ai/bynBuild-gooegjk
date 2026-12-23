extends Node
## Orchestrator: menu -> session (world, player, enemies, HUD, touch) -> save/pause/death.

const MISSIONS_PATH := "res://data/missions/missions.json"

# fixed enemy table so killed enemies can be saved by index
const ENEMIES := [
	[Vector3(0, 0.1, -10), [Vector3(0, 0, -25), Vector3(0, 0, 0)]],
	[Vector3(2, 0.1, -26), [Vector3(2, 0, -30), Vector3(-2, 0, -12)]],
	[Vector3(-30, 0.1, 22), [Vector3(-40, 0, 22), Vector3(-20, 0, 22)]],
	[Vector3(-25, 0.1, 33), [Vector3(-25, 0.1, 33), Vector3(-25, 0.1, 31)]],
	[Vector3(110, 0, -8), [Vector3(110, 0, -8), Vector3(118, 0, 6)]],
	[Vector3(118, 0, 10), [Vector3(118, 0, 10), Vector3(104, 0, 12)]],
	[Vector3(-40, 0.1, -35), [Vector3(-50, 0, -30), Vector3(-30, 0, -40)]],
	[Vector3(-55, 0.1, -8), [Vector3(-55, 0, -8), Vector3(-45, 0, -2)]],
	[Vector3(-10, 0.1, -12), [Vector3(-10, 0.1, -12), Vector3(-9, 0.1, -13)]],
	[Vector3(-36, 12.4, 31), [Vector3(-36, 12.4, 31), Vector3(-35, 12.4, 33)]],
]

# [kind, id, amount, position]  (y = -999 means "on the ground")
const PICKUPS := [
	["weapon", "rifle", 0, Vector3(3, -999, 15)],
	["weapon", "shotgun", 0, Vector3(-37.5, 0.1, 33)],
	["weapon", "rifle", 0, Vector3(104, -999, -14)],
	["ammo", "rifle", 30, Vector3(2, -999, 5)],
	["ammo", "pistol", 24, Vector3(-3, -999, -20)],
	["ammo", "shotgun", 8, Vector3(-20, -999, 26)],
	["health", "", 40, Vector3(-2, -999, 12)],
	["health", "", 40, Vector3(0, -999, -32)],
	["health", "", 40, Vector3(114, -999, 4)],
]

var missions: Array = []
var session: Node3D
var world: World
var player: Player
var hud: Hud
var env: EnvironmentSystem
var touch: TouchControls
var touch_layer: CanvasLayer
var menu: MainMenu
var ui: CanvasLayer
var pause_panel: Control
var death_panel: Control
var notice: Label
var playing := false
var paused := false
var slot := 0
var mission_idx := 0
var mission_progress := 0
var completed: Array = []
var dead_enemies: Array = []
var play_time := 0.0
var _check_t := 0.0
var _autosave_t := 0.0
var _enemy_nodes: Array = []

func _ready() -> void:
	DisplayServer.screen_set_keep_on(true)
	missions = _load_missions()
	ui = CanvasLayer.new()
	ui.layer = 20
	ui.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(ui)
	notice = Label.new()
	notice.add_theme_font_size_override("font_size", 28)
	notice.set_anchors_preset(Control.PRESET_CENTER_TOP)
	notice.position = Vector2(-300, 80)
	notice.size = Vector2(600, 40)
	notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ui.add_child(notice)
	_show_menu()

func _load_missions() -> Array:
	if FileAccess.file_exists(MISSIONS_PATH):
		var d = JSON.parse_string(FileAccess.get_file_as_string(MISSIONS_PATH))
		if typeof(d) == TYPE_ARRAY and not d.is_empty():
			return d
	return [{"id": "default", "title": "تطهير المنطقة", "type": "kill", "target": 4, "desc": "اقضِ على 4 خصوم"}]

func _say(text: String, secs := 3.0) -> void:
	notice.text = text
	await get_tree().create_timer(secs, true).timeout
	if notice.text == text:
		notice.text = ""

# ------------------------------------------------------------------ menu
func _show_menu() -> void:
	_end_session()
	menu = MainMenu.new()
	menu.missions = missions
	menu.new_game.connect(_on_new_game)
	menu.continue_game.connect(_on_continue)
	ui.add_child(menu)

func _on_new_game(idx: int) -> void:
	await _start_session({}, idx)

func _on_continue(s: int) -> void:
	var d := SaveSystem.load_game(s)
	if d.is_empty():
		_say("تعذّر تحميل الحفظ (فارغ أو تالف)")
		return
	slot = s
	await _start_session(d, int(d["mission"].get("idx", 0)))

func _end_session() -> void:
	playing = false
	paused = false
	get_tree().paused = false
	if touch and is_instance_valid(touch):
		touch.release_all()
	if session and is_instance_valid(session):
		session.queue_free()
	for n in [hud, touch_layer, pause_panel, death_panel, menu]:
		if is_instance_valid(n):
			n.queue_free()
	session = null
	hud = null
	touch_layer = null
	pause_panel = null
	death_panel = null
	menu = null
	touch = null
	_enemy_nodes.clear()

# ------------------------------------------------------------------ session
func _start_session(saved: Dictionary, idx: int) -> void:
	_end_session()
	var load_l := Label.new()
	load_l.text = "جاري تحميل العالم اليمني..."
	load_l.add_theme_font_size_override("font_size", 40)
	load_l.set_anchors_preset(Control.PRESET_FULL_RECT)
	load_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	load_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var bg := ColorRect.new()
	bg.color = Color(0.1, 0.07, 0.04)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_child(load_l)
	ui.add_child(bg)
	await get_tree().process_frame
	await get_tree().process_frame
	mission_idx = clampi(idx, 0, missions.size() - 1)
	mission_progress = 0
	completed = []
	dead_enemies = []
	play_time = 0.0
	get_tree().set_meta("nav_ready", false)
	session = Node3D.new()
	session.name = "Session"
	add_child(session)
	world = World.new()
	session.add_child(world)
	world.build()
	world.add_to_group("world")
	env = EnvironmentSystem.new()
	session.add_child(env)
	player = Player.new()
	session.add_child(player)
	player.position = world.spawn_point
	env.follow = player
	if saved.is_empty():
		player.give_weapon("pistol")
		player.equip(0)
	else:
		var m: Dictionary = saved["mission"]
		mission_idx = clampi(int(m.get("idx", 0)), 0, missions.size() - 1)
		mission_progress = maxi(0, int(m.get("progress", 0)))
		completed = m.get("completed", [])
		dead_enemies = saved.get("dead_enemies", [])
		env.hour = clampf(float(saved.get("hour", 8.0)), 0.0, 24.0)
		play_time = float(saved.get("play_time", 0.0))
		player.from_dict(saved)
		var pp := player.global_position
		if absf(pp.x) > World.HALF - 3.0 or absf(pp.z) > World.HALF - 3.0 or pp.y < -20.0:
			player.global_position = world.spawn_point
	player.died.connect(_on_player_died)
	_populate()
	hud = Hud.new()
	add_child(hud)
	hud.build(player, world, env)
	touch_layer = CanvasLayer.new()
	touch_layer.layer = 6
	add_child(touch_layer)
	touch = TouchControls.new()
	touch_layer.add_child(touch)
	player.controls = touch
	touch.zoom_requested.connect(player.zoom)
	touch.pause_requested.connect(_toggle_pause)
	player.prompt_changed.connect(_on_prompt)
	world.nav_baked.connect(_on_nav_baked)
	bg.queue_free()
	_refresh_mission()
	playing = true
	hud.toast("اللعبة تعمل دون إنترنت — بالتوفيق!", 3.0)
	if saved.is_empty():
		save_game(slot)

func _on_prompt(t: String) -> void:
	if touch == null or not is_instance_valid(touch):
		return
	touch.interact_label = (t.split(" ")[0] if t != "" else "تفاعل")
	touch.queue_redraw()

func _on_nav_baked() -> void:
	get_tree().set_meta("nav_ready", true)

func _populate() -> void:
	_enemy_nodes.clear()
	for i in ENEMIES.size():
		if dead_enemies.has(i):
			continue
		var e := Enemy.new()
		session.add_child(e)
		var pos: Vector3 = ENEMIES[i][0]
		if pos.y < 5.0 and absf(pos.x) > 80.0:
			pos.y = world.terrain_height(pos.x, pos.z) + 0.2
		e.position = pos
		var pts: Array = []
		for p in ENEMIES[i][1]:
			var q: Vector3 = p
			if q.y < 5.0 and absf(q.x) > 80.0:
				q.y = world.terrain_height(q.x, q.z)
			pts.append(q)
		e.patrol = pts
		var idx := i
		e.killed.connect(func(_en: Enemy): _on_enemy_killed(idx))
		_enemy_nodes.append(e)
	for pk in PICKUPS:
		var p := Pickup.new()
		session.add_child(p)
		p.setup(pk[0], pk[1], pk[2])
		var pos2: Vector3 = pk[3]
		if pos2.y < -900.0:
			pos2.y = world.terrain_height(pos2.x, pos2.z)
		p.position = pos2

# ------------------------------------------------------------------ missions
func _mission() -> Dictionary:
	return missions[mission_idx]

func _mission_target_pos() -> Variant:
	var m := _mission()
	if m.get("type", "") == "reach":
		var a: Array = m["pos"]
		var y := float(a[1])
		if y < -900.0:
			y = world.terrain_height(float(a[0]), float(a[2]))
		return Vector3(float(a[0]), y, float(a[2]))
	return null

func _refresh_mission() -> void:
	var m := _mission()
	if m.get("type", "") == "kill":
		hud.set_mission("%s: %d / %d" % [m["title"], mission_progress, int(m["target"])])
	else:
		hud.set_mission("%s — %s" % [m["title"], m.get("desc", "")])
	hud.objective = _mission_target_pos()

func _on_enemy_killed(idx: int) -> void:
	if not dead_enemies.has(idx):
		dead_enemies.append(idx)
	if _mission().get("type", "") == "kill":
		mission_progress += 1
		_check_mission(true)

func _check_mission(force := false) -> void:
	var m := _mission()
	var done := false
	if m.get("type", "") == "kill":
		done = mission_progress >= int(m["target"])
	elif m.get("type", "") == "reach":
		var t = _mission_target_pos()
		if t != null:
			var tp: Vector3 = t
			var pp := player.global_position
			done = Vector2(pp.x - tp.x, pp.z - tp.z).length() <= float(m["radius"]) and absf(pp.y - tp.y) < 4.0
	if force or done:
		_refresh_mission()
	if done:
		completed.append(m["id"])
		hud.toast("اكتملت المهمة: " + str(m["title"]), 4.0)
		AudioBank.play_ui("pickup")
		if mission_idx + 1 < missions.size():
			mission_idx += 1
			mission_progress = 0
			_refresh_mission()
		else:
			hud.set_mission("أنهيت جميع مهمات المرحلة الأولى")
			hud.objective = null
		save_game(slot)

func _process(delta: float) -> void:
	if not playing or paused or player == null:
		return
	play_time += delta
	_check_t -= delta
	if _check_t <= 0.0:
		_check_t = 0.4
		if not player.dead:
			_check_mission()
	_autosave_t += delta
	if _autosave_t > 90.0 and not player.dead:
		_autosave_t = 0.0
		save_game(slot)

# ------------------------------------------------------------------ save
func save_game(s: int) -> bool:
	if player == null or player.dead:
		return false
	var d := player.to_dict()
	d["mission"] = {"idx": mission_idx, "progress": mission_progress, "completed": completed}
	d["dead_enemies"] = dead_enemies
	d["hour"] = env.hour
	d["play_time"] = play_time
	return SaveSystem.save_game(s, d)

# ------------------------------------------------------------------ pause / death
func _panel(title: String) -> VBoxContainer:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = MainMenu.make_theme()
	root.layout_direction = Control.LAYOUT_DIRECTION_RTL
	root.process_mode = Node.PROCESS_MODE_ALWAYS
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.6)
	root.add_child(dim)
	var pc := PanelContainer.new()
	pc.set_anchors_preset(Control.PRESET_CENTER)
	pc.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pc.grow_vertical = Control.GROW_DIRECTION_BOTH
	root.add_child(pc)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(560, 480)
	pc.add_child(sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 10)
	sc.add_child(vb)
	var l := Label.new()
	l.text = title
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 36)
	vb.add_child(l)
	ui.add_child(root)
	vb.set_meta("root", root)
	return vb

func _toggle_pause() -> void:
	if not playing or player.dead:
		return
	if paused:
		_resume()
		return
	paused = true
	get_tree().paused = true
	touch.release_all()
	touch.visible = false
	_build_pause()

func _build_pause() -> void:
	if pause_panel and is_instance_valid(pause_panel):
		pause_panel.queue_free()
	var vb := _panel("متوقف مؤقتاً")
	pause_panel = vb.get_meta("root")
	_add_btn(vb, "متابعة", _resume)
	for s in SaveSystem.SLOTS:
		_add_btn(vb, "حفظ في الخانة %d" % (s + 1), _save_from_pause.bind(s))
	_add_btn(vb, "الإعدادات", _pause_settings)
	_add_btn(vb, "القائمة الرئيسية", _quit_to_menu)

func _add_btn(parent: Control, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	parent.add_child(b)

func _save_from_pause(s: int) -> void:
	slot = s
	_say("تم الحفظ" if save_game(s) else "فشل الحفظ")

func _pause_settings() -> void:
	pause_panel.queue_free()
	var vb := _panel("الإعدادات")
	pause_panel = vb.get_meta("root")
	MainMenu.build_settings(vb)
	_add_btn(vb, "رجوع", _build_pause)

func _resume() -> void:
	paused = false
	get_tree().paused = false
	if pause_panel and is_instance_valid(pause_panel):
		pause_panel.queue_free()
	touch.visible = true

func _quit_to_menu() -> void:
	save_game(slot)
	_show_menu()

func _on_player_died() -> void:
	touch.release_all()
	var vb := _panel("لقد سقطت")
	death_panel = vb.get_meta("root")
	_add_btn(vb, "إعادة المهمة", _restart_mission)
	_add_btn(vb, "القائمة الرئيسية", _show_menu)

func _restart_mission() -> void:
	var d := SaveSystem.load_game(slot)
	if d.is_empty():
		await _start_session({}, mission_idx)
	else:
		await _start_session(d, int(d["mission"].get("idx", 0)))
