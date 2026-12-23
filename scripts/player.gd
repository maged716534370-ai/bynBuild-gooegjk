class_name Player
extends CharacterBody3D

signal health_changed(h: float)
signal ammo_changed
signal weapon_changed
signal prompt_changed(text: String)
signal hit_marker
signal damaged
signal died

const WALK := 3.6
const RUN := 5.8
const SPRINT := 8.2
const CROUCH_SPEED := 1.9
const JUMP := 5.2
const GRAV := 14.0
const MAX_HEALTH := 100.0
const MAX_WEAPONS := 3

var health := MAX_HEALTH
var dead := false
var yaw := 0.0
var pitch := -0.2
var controls = null          # TouchControls (optional)
var model: Humanoid
var cam_rig: Node3D
var arm: SpringArm3D
var cam: Camera3D
var weapons: Array = []
var cur := 0
var ammo: Dictionary = {}
var reloading := false
var fire_cd := 0.0
var crouching := false
var aiming := false
var interact_target: Node = null
var zoom_len := 3.6
var last_safe := Vector3.ZERO
var _prompt := ""
var _prompt_t := 0.0
var _step_t := 0.0
var _was_on_floor := true
var _shape: CapsuleShape3D
var _col: CollisionShape3D
var _flash: OmniLight3D
var _flash_t := 0.0

func _ready() -> void:
	add_to_group("player")
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.6
	_col = CollisionShape3D.new()
	_shape = CapsuleShape3D.new()
	_shape.radius = 0.35
	_shape.height = 1.8
	_col.shape = _shape
	_col.position.y = 0.9
	add_child(_col)
	model = Humanoid.new()
	add_child(model)
	model.build("player")
	cam_rig = Node3D.new()
	cam_rig.top_level = true
	add_child(cam_rig)
	arm = SpringArm3D.new()
	arm.shape = SphereShape3D.new()
	(arm.shape as SphereShape3D).radius = 0.25
	arm.spring_length = zoom_len
	arm.margin = 0.1
	arm.add_excluded_object(get_rid())
	cam_rig.add_child(arm)
	cam = Camera3D.new()
	cam.fov = 70.0
	cam.near = 0.1
	cam.far = 400.0
	arm.add_child(cam)
	cam.make_current()
	_flash = OmniLight3D.new()
	_flash.light_color = Color(1.0, 0.7, 0.3)
	_flash.omni_range = 5.0
	_flash.light_energy = 0.0
	model.weapon_mount.add_child(_flash)
	last_safe = global_position
	cam_rig.global_position = global_position + Vector3(0, 1.6, 0)

# ------------------------------------------------------------- inventory
func current_id() -> String:
	if weapons.is_empty():
		return ""
	return weapons[cur]

func current_def() -> Dictionary:
	var id := current_id()
	return {} if id == "" else WeaponDB.get_def(id)

func mag_ammo() -> int:
	var id := current_id()
	return 0 if id == "" else int(ammo[id]["mag"])

func reserve_ammo() -> int:
	var id := current_id()
	return 0 if id == "" else int(ammo[id]["reserve"])

func give_weapon(id: String, mag := -1, reserve := -1) -> void:
	if not WeaponDB.has_weapon(id) or weapons.has(id):
		return
	var d := WeaponDB.get_def(id)
	weapons.append(id)
	ammo[id] = {"mag": d["mag"] if mag < 0 else mag, "reserve": (int(d["reserve"]) / 2) if reserve < 0 else reserve}

func equip(index: int) -> void:
	if weapons.is_empty():
		cur = 0
		model.set_weapon({})
	else:
		cur = clampi(index, 0, weapons.size() - 1)
		model.set_weapon(current_def())
	reloading = false
	weapon_changed.emit()
	ammo_changed.emit()

func collect(kind: String, id: String, amount: int) -> bool:
	match kind:
		"weapon":
			if weapons.has(id):
				var cap := int(WeaponDB.get_def(id)["reserve"]) * 2
				if int(ammo[id]["reserve"]) >= cap:
					return false
				ammo[id]["reserve"] = mini(cap, int(ammo[id]["reserve"]) + int(WeaponDB.get_def(id)["mag"]))
				ammo_changed.emit()
				return true
			if weapons.size() >= MAX_WEAPONS:
				drop_weapon()
			give_weapon(id)
			equip(weapons.find(id))
			return true
		"ammo":
			if not ammo.has(id):
				return false
			var cap2 := int(WeaponDB.get_def(id)["reserve"]) * 2
			if int(ammo[id]["reserve"]) >= cap2:
				return false
			ammo[id]["reserve"] = mini(cap2, int(ammo[id]["reserve"]) + amount)
			ammo_changed.emit()
			return true
		"health":
			if health >= MAX_HEALTH:
				return false
			health = minf(MAX_HEALTH, health + amount)
			health_changed.emit(health)
			return true
	return false

func drop_weapon() -> void:
	if weapons.is_empty():
		return
	var id: String = weapons[cur]
	var left: int = int(ammo[id]["mag"]) + int(ammo[id]["reserve"])
	weapons.remove_at(cur)
	ammo.erase(id)
	var pk := Pickup.new()
	get_tree().current_scene.add_child(pk)
	pk.setup("weapon", id, left)
	pk.global_position = global_position + (-model.global_transform.basis.z) * 1.2
	equip(maxi(0, cur - 1))

func switch_weapon() -> void:
	if weapons.size() < 2:
		return
	equip((cur + 1) % weapons.size())
	AudioBank.play_ui("reload", -14.0)

func reload() -> void:
	if reloading or weapons.is_empty():
		return
	var id := current_id()
	var d := current_def()
	var need: int = int(d["mag"]) - int(ammo[id]["mag"])
	if need <= 0 or int(ammo[id]["reserve"]) <= 0:
		return
	reloading = true
	ammo_changed.emit()
	AudioBank.play_ui("reload")
	await get_tree().create_timer(float(d["reload"])).timeout
	if not reloading or dead or current_id() != id:
		return
	var take: int = mini(need, int(ammo[id]["reserve"]))
	ammo[id]["mag"] = int(ammo[id]["mag"]) + take
	ammo[id]["reserve"] = int(ammo[id]["reserve"]) - take
	reloading = false
	ammo_changed.emit()

# ------------------------------------------------------------- combat
func _shoot() -> void:
	var d := current_def()
	if d.is_empty() or reloading:
		return
	var id := current_id()
	if int(ammo[id]["mag"]) <= 0:
		AudioBank.play_ui("empty")
		fire_cd = 0.3
		reload()
		return
	ammo[id]["mag"] = int(ammo[id]["mag"]) - 1
	fire_cd = float(d["rate"])
	var spread: float = float(d["spread"]) * (0.5 if aiming else 1.0) * (1.0 + clampf(velocity.length() / 8.0, 0.0, 1.0))
	var dir0 := -cam.global_transform.basis.z
	var origin := cam.global_position + dir0 * (arm.get_hit_length() + 0.3)
	var space := get_world_3d().direct_space_state
	var pellets: int = int(d.get("pellets", 1))
	for i in pellets:
		var dir := (dir0 + Vector3(randf_range(-spread, spread), randf_range(-spread, spread), randf_range(-spread, spread))).normalized()
		var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * float(d["range"]))
		q.exclude = [get_rid()]
		var r := space.intersect_ray(q)
		if r.is_empty():
			continue
		var col = r["collider"]
		if col != null and col.has_method("take_damage"):
			col.take_damage(float(d["damage"]), global_position)
			hit_marker.emit()
		else:
			_impact(r["position"], r["normal"])
	pitch += float(d["recoil"]) * (0.5 if aiming else 1.0)
	yaw += randf_range(-0.004, 0.004)
	_flash.light_energy = 3.0
	_flash_t = 0.05
	AudioBank.play_at(str(d["sound"]), global_position + Vector3(0, 1.4, 0), get_tree().current_scene)
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.global_position.distance_to(global_position) < 55.0:
			e.hear(global_position)
	Input.vibrate_handheld(15)
	ammo_changed.emit()

func _impact(pos: Vector3, normal: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 8
	p.lifetime = 0.4
	p.direction = normal
	p.spread = 50.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 3.5
	p.gravity = Vector3(0, -9.8, 0)
	var sm := SphereMesh.new()
	sm.radius = 0.025
	sm.height = 0.05
	sm.radial_segments = 4
	sm.rings = 2
	p.mesh = sm
	p.material_override = MeshKit.color_mat(Color(0.6, 0.5, 0.35))
	get_tree().current_scene.add_child(p)
	p.global_position = pos + normal * 0.05
	p.emitting = true
	p.finished.connect(p.queue_free)

func take_damage(amount: float, _from := Vector3.ZERO) -> void:
	if dead:
		return
	health = maxf(0.0, health - amount)
	health_changed.emit(health)
	damaged.emit()
	AudioBank.play_ui("hurt", -4.0)
	Input.vibrate_handheld(40)
	if health <= 0.0:
		dead = true
		AudioBank.play_ui("death")
		died.emit()

func revive(at: Vector3) -> void:
	dead = false
	health = MAX_HEALTH
	model.rotation.x = 0.0
	model.position.y = 0.0
	model.dead_blend = 0.0
	global_position = at
	velocity = Vector3.ZERO
	health_changed.emit(health)

# ------------------------------------------------------------- input / movement
func _physics_process(delta: float) -> void:
	_update_flash(delta)
	if dead:
		velocity.x = 0.0
		velocity.z = 0.0
		velocity.y -= GRAV * delta
		move_and_slide()
		model.animate(delta, 0.0, false, false, false, true)
		_update_camera(delta)
		return
	# look
	if controls:
		var l: Vector2 = controls.consume_look()
		yaw -= l.x * 0.0045 * Settings.look_sensitivity * (0.6 if aiming else 1.0)
		pitch -= l.y * 0.0045 * Settings.look_sensitivity * (0.6 if aiming else 1.0)
	pitch = clampf(pitch, -1.2, 0.7)
	aiming = Input.is_action_pressed("aim") and not weapons.is_empty()
	crouching = Input.is_action_pressed("crouch")
	_shape.height = 1.2 if crouching else 1.8
	_col.position.y = _shape.height * 0.5
	# move
	var mv := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if controls and controls.move_vec.length() > 0.05:
		mv = controls.move_vec
	var speed := WALK
	if mv.length() > 0.6:
		speed = RUN
	if Input.is_action_pressed("sprint") and mv.length() > 0.6 and not aiming and not crouching:
		speed = SPRINT
	if crouching:
		speed = CROUCH_SPEED
	if aiming:
		speed = minf(speed, WALK)
	var dir := Basis(Vector3.UP, yaw) * Vector3(mv.x, 0.0, mv.y)
	var target := dir * speed * minf(mv.length(), 1.0)
	velocity.x = move_toward(velocity.x, target.x, 32.0 * delta)
	velocity.z = move_toward(velocity.z, target.z, 32.0 * delta)
	if is_on_floor():
		if Input.is_action_just_pressed("jump") and not crouching:
			velocity.y = JUMP
		elif velocity.y < 0.0:
			velocity.y = 0.0
	else:
		velocity.y -= GRAV * delta
	move_and_slide()
	if is_on_floor() and not _was_on_floor:
		AudioBank.play_ui("step_hard", -4.0)   # landing
	_was_on_floor = is_on_floor()
	if global_position.y > -1.0:
		if is_on_floor():
			last_safe = global_position
	if global_position.y < -45.0:
		global_position = last_safe + Vector3(0, 1.0, 0)
		velocity = Vector3.ZERO
	# model facing
	var hv := Vector2(velocity.x, velocity.z)
	if aiming or Input.is_action_pressed("fire"):
		model.rotation.y = lerp_angle(model.rotation.y, yaw, 0.3)
	elif hv.length() > 0.3:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-velocity.x, -velocity.z), 0.2)
	model.animate(delta, hv.length(), crouching, aiming, not weapons.is_empty(), false)
	# footsteps
	if is_on_floor() and hv.length() > 0.5:
		_step_t -= delta * hv.length() * 0.35
		if _step_t <= 0.0:
			_step_t = 1.0
			AudioBank.play_ui(_surface_sound(), -10.0)
	# weapons
	fire_cd = maxf(0.0, fire_cd - delta)
	var d := current_def()
	if not d.is_empty() and not dead:
		var want := Input.is_action_pressed("fire") if d["auto"] else Input.is_action_just_pressed("fire")
		if want and fire_cd <= 0.0:
			_shoot()
	if Input.is_action_just_pressed("reload"):
		reload()
	if Input.is_action_just_pressed("switch_weapon"):
		switch_weapon()
	if Input.is_action_just_pressed("drop_weapon"):
		drop_weapon()
	if Input.is_action_just_pressed("interact") and interact_target and is_instance_valid(interact_target):
		interact_target.interact(self)
	_prompt_t -= delta
	if _prompt_t <= 0.0:
		_prompt_t = 0.1
		_update_prompt()
	_update_camera(delta)

func _surface_sound() -> String:
	return "step_hard" if global_position.y > 0.4 or velocity.y != 0.0 or _on_building() else "step"

func _on_building() -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 0.2, 0), global_position + Vector3(0, -0.6, 0))
	q.exclude = [get_rid()]
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	return not r.is_empty() and r["collider"] is StaticBody3D and r["collider"].name != "Terrain"

func _update_flash(delta: float) -> void:
	if _flash_t > 0.0:
		_flash_t -= delta
		if _flash_t <= 0.0:
			_flash.light_energy = 0.0

func _update_prompt() -> void:
	var best: Node = null
	var best_d := 2.6
	var ref := global_position + Vector3(0, 1.0, 0)
	for n in get_tree().get_nodes_in_group("interactable"):
		var dd: float = n.interact_pos().distance_to(ref)
		if dd < best_d:
			best_d = dd
			best = n
	interact_target = best
	var t := "" if best == null else str(best.prompt())
	if t != _prompt:
		_prompt = t
		prompt_changed.emit(t)

func _update_camera(delta: float) -> void:
	var tgt := global_position + Vector3(0, 1.0 if crouching else 1.55, 0)
	cam_rig.global_position = cam_rig.global_position.lerp(tgt, clampf(delta * 18.0, 0.0, 1.0))
	cam_rig.rotation = Vector3(pitch, yaw, 0.0)
	var want_len := (1.6 if aiming else zoom_len)
	arm.spring_length = lerpf(arm.spring_length, want_len, clampf(delta * 8.0, 0.0, 1.0))
	cam.h_offset = lerpf(cam.h_offset, 0.55 if aiming else 0.3, clampf(delta * 8.0, 0.0, 1.0))
	cam.fov = lerpf(cam.fov, 52.0 if aiming else 70.0, clampf(delta * 8.0, 0.0, 1.0))

func zoom(dir: float) -> void:
	zoom_len = clampf(zoom_len + dir * 0.6, 1.8, 7.0)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom(-1.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom(1.0)

# ------------------------------------------------------------- save / load
func to_dict() -> Dictionary:
	return {
		"pos": [global_position.x, global_position.y, global_position.z],
		"yaw": yaw,
		"health": health,
		"weapons": weapons.duplicate(),
		"cur": cur,
		"ammo": ammo.duplicate(true),
	}

func from_dict(d: Dictionary) -> void:
	var p: Array = d["pos"]
	global_position = Vector3(float(p[0]), float(p[1]), float(p[2]))
	yaw = float(d.get("yaw", 0.0))
	health = clampf(float(d["health"]), 1.0, MAX_HEALTH)
	weapons.clear()
	ammo.clear()
	for id in d["weapons"]:
		if WeaponDB.has_weapon(str(id)):
			weapons.append(str(id))
	for id in weapons:
		var a: Dictionary = d["ammo"].get(id, {})
		var def := WeaponDB.get_def(id)
		ammo[id] = {"mag": clampi(int(a.get("mag", def["mag"])), 0, int(def["mag"])), "reserve": clampi(int(a.get("reserve", 0)), 0, int(def["reserve"]) * 2)}
	equip(int(d.get("cur", 0)))
	health_changed.emit(health)
