class_name Pickup
extends Node3D
## kind: "weapon" | "ammo" | "health". Weapons need interact; ammo/health auto-collect.

var kind := "ammo"
var item_id := "rifle"
var amount := 30
var _mesh: Node3D
var _t := 0.0
var _taken := false

func setup(k: String, id: String, amt: int) -> void:
	kind = k
	item_id = id
	amount = amt
	add_to_group("pickups")
	if kind == "weapon":
		add_to_group("interactable")
	_mesh = Node3D.new()
	add_child(_mesh)
	match kind:
		"weapon":
			var d := WeaponDB.get_def(id)
			var l: float = d["len"]
			MeshKit.box(_mesh, Vector3(0, 0, 0), Vector3(l, 0.1, 0.1), MeshKit.color_mat(d["color"], 0.5, 0.4), false)
			MeshKit.box(_mesh, Vector3(-l * 0.3, -0.1, 0), Vector3(0.07, 0.16, 0.07), MeshKit.mat("wood"), false)
		"ammo":
			MeshKit.box(_mesh, Vector3.ZERO, Vector3(0.35, 0.22, 0.22), MeshKit.color_mat(Color(0.25, 0.3, 0.12), 0.7), false)
		"health":
			var white := MeshKit.color_mat(Color(0.95, 0.95, 0.95), 0.6)
			MeshKit.box(_mesh, Vector3.ZERO, Vector3(0.35, 0.25, 0.25), white, false)
			var red := MeshKit.color_mat(Color(0.8, 0.05, 0.05), 0.6)
			MeshKit.box(_mesh, Vector3(0, 0, 0.13), Vector3(0.22, 0.07, 0.02), red, false)
			MeshKit.box(_mesh, Vector3(0, 0, 0.13), Vector3(0.07, 0.22, 0.02), red, false)
	_mesh.position.y = 0.5

func interact_pos() -> Vector3:
	return global_position

func prompt() -> String:
	return "التقاط " + str(WeaponDB.get_def(item_id)["name"])

func interact(player: Node) -> void:
	_collect(player)

func _collect(player: Node) -> void:
	if _taken:
		return
	if player.collect(kind, item_id, amount):
		_taken = true
		AudioBank.play_ui("pickup")
		queue_free()

func _process(delta: float) -> void:
	_t += delta
	if _mesh:
		_mesh.rotation.y += delta * 1.5
		_mesh.position.y = 0.5 + sin(_t * 2.0) * 0.06
	if kind != "weapon" and not _taken:
		var p := get_tree().get_first_node_in_group("player")
		if p and p.global_position.distance_to(global_position) < 1.6:
			_collect(p)
