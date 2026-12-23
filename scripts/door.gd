class_name Door
extends Node3D
## Hinged wooden door. Interact toggles open/closed with a tween.

var width := 1.2
var height := 2.2
var is_open := false
var _leaf: StaticBody3D
var _tween: Tween

func setup(w: float, h: float) -> void:
	width = w
	height = h
	add_to_group("interactable")
	_leaf = StaticBody3D.new()
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(w, h, 0.08)
	mi.mesh = bm
	mi.material_override = MeshKit.mat("wood")
	_leaf.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(w, h, 0.08)
	cs.shape = sh
	_leaf.add_child(cs)
	# handle
	MeshKit.box(_leaf, Vector3(w * 0.38, 0.0, 0.07), Vector3(0.1, 0.05, 0.08), MeshKit.color_mat(Color(0.7, 0.55, 0.2), 0.4, 0.8), false)
	_leaf.position = Vector3(w * 0.5, h * 0.5, 0)
	add_child(_leaf)

func interact_pos() -> Vector3:
	return _leaf.global_position

func prompt() -> String:
	return "إغلاق الباب" if is_open else "فتح الباب"

func interact(_player: Node) -> void:
	is_open = not is_open
	if _tween and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "rotation:y", deg_to_rad(-95.0) if is_open else 0.0, 0.35)
	AudioBank.play_at("door", interact_pos(), get_tree().current_scene)
