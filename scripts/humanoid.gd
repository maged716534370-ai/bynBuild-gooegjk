class_name Humanoid
extends Node3D
## Original low-poly humanoid built from primitives with articulated limb pivots
## (procedural animation: idle, walk, run, crouch, aim, hit, death). No imported model.

var left_arm: Node3D
var right_arm: Node3D
var left_leg: Node3D
var right_leg: Node3D
var torso: Node3D
var head: Node3D
var weapon_mount: Node3D
var _phase := 0.0
var dead_blend := 0.0

func build(kind: String) -> void:
	var cloth: Material
	var turban: Material
	var skin := MeshKit.mat("skin")
	if kind == "player":
		cloth = MeshKit.color_mat(Color(0.86, 0.82, 0.7), 0.9)       # thobe
		turban = MeshKit.color_mat(Color(0.8, 0.2, 0.18), 0.9)       # red/white shemagh
	else:
		cloth = MeshKit.color_mat(Color(0.22, 0.26, 0.2), 0.9)
		turban = MeshKit.color_mat(Color(0.1, 0.1, 0.12), 0.9)
	var belt := MeshKit.color_mat(Color(0.3, 0.18, 0.08), 0.7)
	torso = Node3D.new()
	torso.position = Vector3(0, 1.0, 0)
	add_child(torso)
	MeshKit.box(torso, Vector3(0, 0.25, 0), Vector3(0.5, 0.6, 0.28), cloth, false)
	MeshKit.box(torso, Vector3(0, -0.15, 0), Vector3(0.52, 0.25, 0.3), cloth, false)   # thobe skirt
	MeshKit.box(torso, Vector3(0, 0.0, 0), Vector3(0.53, 0.07, 0.31), belt, false)
	head = Node3D.new()
	head.position = Vector3(0, 0.72, 0)
	torso.add_child(head)
	MeshKit.sphere(head, Vector3(0, 0.0, 0), 0.14, skin)
	var wrap := MeshKit.sphere(head, Vector3(0, 0.07, 0), 0.155, turban)
	wrap.scale = Vector3(1.0, 0.7, 1.0)
	left_arm = _limb(torso, Vector3(-0.33, 0.5, 0), 0.55, cloth, skin)
	right_arm = _limb(torso, Vector3(0.33, 0.5, 0), 0.55, cloth, skin)
	weapon_mount = Node3D.new()
	weapon_mount.position = Vector3(0, -0.55, -0.05)
	right_arm.add_child(weapon_mount)
	left_leg = _limb(self, Vector3(-0.13, 0.95, 0), 0.9, cloth, skin)
	right_leg = _limb(self, Vector3(0.13, 0.95, 0), 0.9, cloth, skin)

func _limb(parent: Node3D, pos: Vector3, length: float, m: Material, _skin: Material) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = pos
	parent.add_child(pivot)
	MeshKit.box(pivot, Vector3(0, -length * 0.5, 0), Vector3(0.14, length, 0.14), m, false)
	return pivot

func set_weapon(def: Dictionary) -> void:
	for c in weapon_mount.get_children():
		c.queue_free()
	if def.is_empty():
		return
	var l: float = def.get("len", 0.5)
	MeshKit.box(weapon_mount, Vector3(0, 0, -l * 0.5), Vector3(0.07, 0.1, l), MeshKit.color_mat(def.get("color", Color.DIM_GRAY), 0.5, 0.4), false)
	MeshKit.box(weapon_mount, Vector3(0, -0.1, -0.02), Vector3(0.06, 0.15, 0.07), MeshKit.mat("wood"), false)

## speed: horizontal speed; aiming: raise weapon; crouch: lower body
func animate(delta: float, speed: float, crouch: bool, aiming: bool, armed: bool, dead: bool) -> void:
	if dead:
		dead_blend = minf(dead_blend + delta * 2.0, 1.0)
		rotation.x = lerp_angle(rotation.x, -PI * 0.5, dead_blend * 0.2)
		position.y = lerpf(position.y, -0.55, 0.1)
		return
	_phase += delta * (speed * 2.2 + 0.0)
	var amp := clampf(speed / 6.0, 0.0, 1.0) * 0.9
	var sw := sin(_phase)
	left_leg.rotation.x = sw * amp
	right_leg.rotation.x = -sw * amp
	var crouch_t := 0.45 if crouch else 0.0
	torso.position.y = lerpf(torso.position.y, 1.0 - crouch_t * 0.5, 0.2)
	torso.rotation.x = lerpf(torso.rotation.x, 0.15 if crouch else 0.0, 0.2)
	if crouch:
		left_leg.rotation.x = -0.8 + sw * amp * 0.5
		right_leg.rotation.x = 0.4 - sw * amp * 0.5
	if armed and (aiming or speed < 0.2 or true):
		right_arm.rotation.x = lerpf(right_arm.rotation.x, -1.45 if aiming else -0.9, 0.25)
		left_arm.rotation.x = lerpf(left_arm.rotation.x, -1.25 if aiming else -0.6, 0.25)
		left_arm.rotation.z = lerpf(left_arm.rotation.z, 0.3, 0.2)
		right_arm.rotation.z = lerpf(right_arm.rotation.z, 0.0, 0.2)
	else:
		right_arm.rotation.x = -sw * amp
		left_arm.rotation.x = sw * amp
