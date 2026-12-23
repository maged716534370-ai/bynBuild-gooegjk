class_name Hud
extends CanvasLayer
## Gameplay HUD: health bar, weapon + ammo, prompt, mission, crosshair, hit marker,
## damage vignette, local mini-map (drawn from live world data) and notifications.

var player: Player
var world: World
var env: EnvironmentSystem
var health_bar: ProgressBar
var health_label: Label
var weapon_label: Label
var prompt_label: Label
var mission_label: Label
var clock_label: Label
var toast_label: Label
var vignette: ColorRect
var hit_rect: Control
var minimap: Control
var objective: Variant = null      # Vector3 or null
var _toast_t := 0.0
var _hit_t := 0.0
var _fps_label: Label

func _label(size: int, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 5)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func build(p: Player, w: World, e: EnvironmentSystem) -> void:
	player = p
	world = w
	env = e
	layer = 5
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.layout_direction = Control.LAYOUT_DIRECTION_RTL
	add_child(root)
	vignette = ColorRect.new()
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.color = Color(0.8, 0, 0, 0)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(vignette)
	# health (top-right in RTL layout)
	var box := VBoxContainer.new()
	box.position = Vector2(20, 16)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(box)
	health_label = _label(22)
	box.add_child(health_label)
	health_bar = ProgressBar.new()
	health_bar.custom_minimum_size = Vector2(260, 22)
	health_bar.max_value = Player.MAX_HEALTH
	health_bar.show_percentage = false
	health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.2, 0.75, 0.25)
	health_bar.add_theme_stylebox_override("fill", fill)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.55)
	health_bar.add_theme_stylebox_override("background", bg)
	box.add_child(health_bar)
	weapon_label = _label(24, Color(1, 0.9, 0.6))
	box.add_child(weapon_label)
	clock_label = _label(18)
	box.add_child(clock_label)
	mission_label = _label(22, Color(0.9, 0.95, 1.0))
	mission_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	mission_label.position = Vector2(-300, 12)
	mission_label.size = Vector2(600, 40)
	mission_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(mission_label)
	prompt_label = _label(26, Color(1, 1, 0.5))
	prompt_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	prompt_label.position = Vector2(-250, -250)
	prompt_label.size = Vector2(500, 40)
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(prompt_label)
	toast_label = _label(34, Color(1, 0.85, 0.3))
	toast_label.set_anchors_preset(Control.PRESET_CENTER)
	toast_label.position = Vector2(-400, -150)
	toast_label.size = Vector2(800, 50)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(toast_label)
	hit_rect = Control.new()
	hit_rect.set_anchors_preset(Control.PRESET_CENTER)
	hit_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hit_rect.draw.connect(_draw_crosshair)
	root.add_child(hit_rect)
	minimap = Control.new()
	minimap.custom_minimum_size = Vector2(190, 190)
	minimap.size = Vector2(190, 190)
	minimap.set_anchors_preset(Control.PRESET_TOP_LEFT)
	minimap.position = Vector2(20, 190)
	minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap.clip_contents = true
	minimap.draw.connect(_draw_minimap)
	root.add_child(minimap)
	_fps_label = _label(14, Color(0.8, 1, 0.8))
	_fps_label.position = Vector2(20, 390)
	root.add_child(_fps_label)
	player.health_changed.connect(_on_health)
	player.ammo_changed.connect(_on_ammo)
	player.weapon_changed.connect(_on_ammo)
	player.prompt_changed.connect(func(t: String): prompt_label.text = t)
	player.hit_marker.connect(func(): _hit_t = 0.15)
	player.damaged.connect(func(): vignette.color.a = 0.4)
	_on_health(player.health)
	_on_ammo()

func _on_health(h: float) -> void:
	health_bar.value = h
	health_label.text = "الصحة: %d" % int(h)
	var fill: StyleBoxFlat = health_bar.get_theme_stylebox("fill")
	fill.bg_color = Color(0.2, 0.75, 0.25) if h > 50.0 else (Color(0.9, 0.7, 0.1) if h > 25.0 else Color(0.85, 0.15, 0.1))

func _on_ammo() -> void:
	var d := player.current_def()
	if d.is_empty():
		weapon_label.text = "بدون سلاح"
	else:
		weapon_label.text = "%s  %d / %d%s" % [d["name"], player.mag_ammo(), player.reserve_ammo(), "  (تلقيم...)" if player.reloading else ""]

func toast(text: String, secs := 3.0) -> void:
	toast_label.text = text
	_toast_t = secs

func set_mission(text: String) -> void:
	mission_label.text = text

func _process(delta: float) -> void:
	if _toast_t > 0.0:
		_toast_t -= delta
		if _toast_t <= 0.0:
			toast_label.text = ""
	vignette.color.a = maxf(0.0, vignette.color.a - delta * 0.8)
	if _hit_t > 0.0:
		_hit_t -= delta
	hit_rect.queue_redraw()
	minimap.queue_redraw()
	if env:
		var wn := {"clear": "صافٍ", "dust": "غبار", "rain": "مطر", "fog": "ضباب"}
		clock_label.text = "%s  |  %s" % [env.clock_text(), wn.get(env.weather, "")]
	_fps_label.text = "FPS %d  جودة:%s" % [Engine.get_frames_per_second(), ["منخفض", "متوسط", "مرتفع"][Settings.effective_quality]]
	_on_ammo_if_reloading()

func _on_ammo_if_reloading() -> void:
	if player.reloading:
		_on_ammo()

func _draw_crosshair() -> void:
	var c := Color(1, 1, 1, 0.85) if _hit_t <= 0.0 else Color(1, 0.2, 0.2, 1.0)
	var g := 8.0 if _hit_t <= 0.0 else 14.0
	for v in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		hit_rect.draw_line(v * g, v * (g + 8.0), c, 2.5)

func _draw_minimap() -> void:
	var s := minimap.size
	minimap.draw_rect(Rect2(Vector2.ZERO, s), Color(0.05, 0.07, 0.05, 0.6))
	if player == null or world == null:
		return
	var scale_m := 1.6          # pixels per metre
	var centre := s * 0.5
	var pp := player.global_position
	var yaw := player.yaw
	var rot := Transform2D(yaw, Vector2.ZERO)  # rotate map so camera forward is up
	for node in world.get_children():
		if node.has_meta("footprint"):
			var b := node as Node3D
			var fp: Vector2 = b.get_meta("footprint")
			var rel := Vector2(b.position.x - pp.x, b.position.z - pp.z)
			if rel.length() > 110.0:
				continue
			var pts := PackedVector2Array()
			for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var local := Vector3(c.x * fp.x * 0.5, 0, c.y * fp.y * 0.5)
				var wv: Vector3 = b.transform.basis * local
				var q := rot * (Vector2(rel.x + wv.x, rel.y + wv.z) * scale_m) + centre
				pts.append(q)
			minimap.draw_colored_polygon(pts, Color(0.7, 0.55, 0.35, 0.9))
	for e in get_tree().get_nodes_in_group("enemies"):
		var rel2 := Vector2(e.global_position.x - pp.x, e.global_position.z - pp.z)
		if rel2.length() < 100.0:
			minimap.draw_circle(rot * (rel2 * scale_m) + centre, 3.5, Color(0.9, 0.15, 0.15))
	if objective != null:
		var o: Vector3 = objective
		var rel3 := Vector2(o.x - pp.x, o.z - pp.z) * scale_m
		var lim := s.x * 0.5 - 8.0
		if rel3.length() > lim:
			rel3 = rel3.normalized() * lim
		minimap.draw_circle(rot * rel3 + centre, 5.0, Color(1, 0.85, 0.1))
	# player arrow (always pointing up)
	minimap.draw_colored_polygon(PackedVector2Array([centre + Vector2(0, -8), centre + Vector2(6, 7), centre + Vector2(-6, 7)]), Color(0.3, 0.9, 1.0))
	minimap.draw_rect(Rect2(Vector2.ZERO, s), Color(1, 1, 1, 0.5), false, 2.0)
