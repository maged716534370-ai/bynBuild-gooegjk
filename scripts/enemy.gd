class_name Enemy
extends CharacterBody3D
## Fictional hostile with a finite-state AI:
## PATROL -> (see/hear) -> CHASE -> ATTACK -> (low health / hit) -> COVER -> ATTACK ...
## lost sight -> SEARCH -> PATROL. Uses NavigationAgent3D when the navmesh is baked,
## and falls back to direct steering otherwise.

signal killed(enemy: Enemy)

enum State { PATROL, CHASE, ATTACK, COVER, SEARCH, DEAD }

const SPEED_PATROL := 1.8
const SPEED_CHASE := 4.2
const SIGHT := 38.0
const FIRE_RANGE := 26.0

var health := 60.0
var state: State = State.PATROL
var patrol: Array = []
var patrol_i := 0
var drop_table := ["ammo", "health", "none"]
var player: Player = null
var model: Humanoid
var agent: NavigationAgent3D
var last_known := Vector3.ZERO
var _fire_cd := 1.0
var _search_t := 0.0
var _cover_t := 0.0
var _cover_pos := Vector3.ZERO
var _repath := 0.0
var _flash_t := 0.0
var _los_t := 0.0
var _gravity := 14.0
var bar: MeshInstance3D

func _ready() -> void:
	add_to_group("enemies")
	var cs := CollisionShape3D.new()
	var sh := CapsuleShape3D.new()
	sh.radius = 0.35
	sh.height = 1.8
	cs.shape = sh
	cs.position.y = 0.9
	add_child(cs)
	floor_max_angle = deg_to_rad(50.0)
	model = Humanoid.new()
	add_child(model)
	model.build("enemy")
	model.set_weapon(WeaponDB.get_def("rifle"))
	agent = NavigationAgent3D.new()
	agent.path_desired_distance = 0.6
	agent.target_desired_distance = 1.0
	agent.radius = 0.5
	agent.height = 1.8
	add_child(agent)
	# small health bar above the head
	bar = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.7, 0.07)
	bar.mesh = qm
	var bm := MeshKit.color_mat(Color(0.9, 0.1, 0.1))
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	bar.material_override = bm
	bar.position = Vector3(0, 2.15, 0)
	add_child(bar)
	if patrol.is_empty():
		patrol = [global_position]

func _get_player() -> Player:
	if player == null or not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as Player
	return player

func nav_ready() -> bool:
	return bool(get_tree().get_meta("nav_ready", false))

# ----------------------------------------------------------- perception
func _eye() -> Vector3:
	return global_position + Vector3(0, 1.6, 0)

func can_see_player() -> bool:
	var p := _get_player()
	if p == null or p.dead:
		return false
	var to := p.global_position + Vector3(0, 1.2, 0) - _eye()
	var dist := to.length()
	if dist > SIGHT:
		return false
	var fwd := -model.global_transform.basis.z
	if state == State.PATROL or state == State.SEARCH:
		if fwd.dot(to.normalized()) < 0.34 and dist > 6.0:
			return false
	var q := PhysicsRayQueryParameters3D.create(_eye(), _eye() + to)
	q.exclude = [get_rid()]
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	return not r.is_empty() and r["collider"] == p

func hear(pos: Vector3) -> void:
	if state == State.DEAD:
		return
	if state == State.PATROL or state == State.SEARCH:
		last_known = pos
		state = State.SEARCH
		_search_t = 8.0

func take_damage(amount: float, from_pos := Vector3.ZERO) -> void:
	if state == State.DEAD:
		return
	health -= amount
	_flash_t = 0.12
	AudioBank.play_at("enemy_hit", global_position + Vector3(0, 1.2, 0), get_tree().current_scene)
	bar.scale.x = clampf(health / 60.0, 0.02, 1.0)
	if health <= 0.0:
		_die()
		return
	last_known = from_pos
	if state == State.PATROL or state == State.SEARCH:
		state = State.CHASE
	elif health < 30.0 and state == State.ATTACK and randf() < 0.6:
		_enter_cover()

func _die() -> void:
	state = State.DEAD
	remove_from_group("enemies")
	bar.visible = false
	AudioBank.play_at("death", global_position + Vector3(0, 1.0, 0), get_tree().current_scene)
	for c in get_children():
		if c is CollisionShape3D:
			c.set_deferred("disabled", true)
	# drop an item
	var pick: String = drop_table[randi() % drop_table.size()]
	if pick != "none":
		var pk := Pickup.new()
		get_tree().current_scene.add_child(pk)
		if pick == "ammo":
			pk.setup("ammo", ["rifle", "pistol", "shotgun"][randi() % 3], 20)
		else:
			pk.setup("health", "", 35)
		pk.global_position = global_position + Vector3(0, 0.1, 0)
	killed.emit(self)
	get_tree().create_timer(20.0).timeout.connect(queue_free)

# ----------------------------------------------------------- movement
func _move_to(target: Vector3, speed: float, delta: float) -> void:
	var dest := target
	if nav_ready():
		_repath -= delta
		if _repath <= 0.0:
			_repath = 0.4
			agent.target_position = target
		if not agent.is_navigation_finished():
			dest = agent.get_next_path_position()
	var dir := dest - global_position
	dir.y = 0.0
	if dir.length() > 0.2:
		dir = dir.normalized()
		velocity.x = move_toward(velocity.x, dir.x * speed, 20.0 * delta)
		velocity.z = move_toward(velocity.z, dir.z * speed, 20.0 * delta)
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-dir.x, -dir.z), 0.15)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)

func _face(pos: Vector3) -> void:
	var d := pos - global_position
	d.y = 0.0
	if d.length() > 0.1:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-d.x, -d.z), 0.2)

func _find_cover() -> bool:
	var p := _get_player()
	if p == null:
		return false
	var space := get_world_3d().direct_space_state
	var head := p.global_position + Vector3(0, 1.5, 0)
	var best := Vector3.ZERO
	var best_d := 1e9
	for i in 10:
		var a := TAU * float(i) / 10.0
		var cand := global_position + Vector3(cos(a), 0, sin(a)) * randf_range(3.0, 8.0)
		var q := PhysicsRayQueryParameters3D.create(cand + Vector3(0, 1.2, 0), head)
		q.exclude = [get_rid(), p.get_rid()]
		var r := space.intersect_ray(q)
		if not r.is_empty():  # something blocks the line of sight -> good cover
			var dd := cand.distance_to(global_position)
			if dd < best_d:
				best_d = dd
				best = cand
	if best_d < 1e8:
		_cover_pos = best
		return true
	return false

func _enter_cover() -> void:
	if _find_cover():
		state = State.COVER
		_cover_t = randf_range(2.0, 3.5)

# ----------------------------------------------------------- main loop
func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		velocity.x = 0.0
		velocity.z = 0.0
		velocity.y -= _gravity * delta
		move_and_slide()
		model.animate(delta, 0.0, false, false, false, true)
		return
	if not is_on_floor():
		velocity.y -= _gravity * delta
	else:
		velocity.y = 0.0
	var p := _get_player()
	_los_t -= delta
	var sees := false
	if _los_t <= 0.0:
		_los_t = 0.15
		sees = can_see_player()
		_cached_sees = sees
	else:
		sees = _cached_sees
	if sees and p:
		last_known = p.global_position
	_fire_cd = maxf(0.0, _fire_cd - delta)
	match state:
		State.PATROL:
			if sees:
				state = State.CHASE
			else:
				var wp: Vector3 = patrol[patrol_i]
				_move_to(wp, SPEED_PATROL, delta)
				if Vector2(wp.x - global_position.x, wp.z - global_position.z).length() < 1.5:
					patrol_i = (patrol_i + 1) % patrol.size()
		State.CHASE:
			if sees and p.global_position.distance_to(global_position) < FIRE_RANGE:
				state = State.ATTACK
			elif not sees and Vector2(last_known.x - global_position.x, last_known.z - global_position.z).length() < 2.0:
				state = State.SEARCH
				_search_t = 6.0
			else:
				_move_to(last_known, SPEED_CHASE, delta)
		State.ATTACK:
			if not sees:
				state = State.CHASE
			else:
				velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
				velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
				_face(p.global_position)
				if p.global_position.distance_to(global_position) > FIRE_RANGE:
					state = State.CHASE
				elif _fire_cd <= 0.0:
					_shoot(p)
		State.COVER:
			_move_to(_cover_pos, SPEED_CHASE, delta)
			_cover_t -= delta
			if _cover_t <= 0.0:
				state = State.ATTACK if sees else State.CHASE
		State.SEARCH:
			_search_t -= delta
			if sees:
				state = State.CHASE
			elif _search_t <= 0.0:
				state = State.PATROL
			else:
				_move_to(last_known, SPEED_PATROL * 1.4, delta)
	move_and_slide()
	var sp := Vector2(velocity.x, velocity.z).length()
	model.animate(delta, sp, state == State.COVER and sp < 0.5, state == State.ATTACK, true, false)
	if _flash_t > 0.0:
		_flash_t -= delta

var _cached_sees := false

func _shoot(p: Player) -> void:
	_fire_cd = randf_range(0.7, 1.2)
	var dist := p.global_position.distance_to(global_position)
	AudioBank.play_at("rifle", global_position + Vector3(0, 1.4, 0), get_tree().current_scene, -4.0)
	var hit_chance := clampf(0.7 - dist / 50.0, 0.12, 0.65)
	if p.crouching:
		hit_chance *= 0.75
	if randf() < hit_chance:
		p.take_damage(randf_range(6.0, 11.0), global_position)
	# health-based decision: wounded enemies may retreat to cover
	if health < 30.0 and randf() < 0.3:
		_enter_cover()
