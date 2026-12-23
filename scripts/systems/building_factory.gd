class_name BuildingFactory
extends RefCounted
## Procedurally builds enterable Yemeni-style buildings:
## thick walls, window/door openings, working doors, slabs, interior stairs (ramp collider),
## roof with parapet, furniture and lights. Local origin = footprint centre at ground level.

const FH := 3.0          # floor height
const WALL := 0.4        # wall thickness
const STAIR_W := 1.4
const STAIRS_RUN := 4.5

const STYLES := {
	"sanaa": {"w": 7.0, "d": 9.0, "floors": 3, "wall": "stone", "trim": true, "qamariya": true},
	"shibam": {"w": 6.0, "d": 8.0, "floors": 4, "wall": "mud", "trim": false, "qamariya": false},
	"mountain": {"w": 8.0, "d": 9.0, "floors": 2, "wall": "stone", "trim": false, "qamariya": false},
	"rural": {"w": 7.0, "d": 8.0, "floors": 1, "wall": "mud", "trim": false, "qamariya": false},
}

static func footprint(style: String) -> Vector2:
	var s: Dictionary = STYLES[style]
	return Vector2(s["w"], s["d"])

static func height(style: String) -> float:
	return float(STYLES[style]["floors"]) * FH

static func build(style: String) -> Node3D:
	var s: Dictionary = STYLES[style]
	var W: float = s["w"]
	var D: float = s["d"]
	var floors: int = s["floors"]
	var wall_mat: Material = MeshKit.mat(s["wall"])
	var plaster := MeshKit.mat("plaster")
	var root := Node3D.new()
	root.name = "Building_" + style
	root.set_meta("style", style)
	root.set_meta("footprint", Vector2(W, D))
	var z0 := -D * 0.5 + 0.5

	# ground slab
	MeshKit.box(root, Vector3(0, -0.125, 0), Vector3(W + WALL, 0.25, D + WALL), MeshKit.mat("ground"))

	for f in floors:
		var by := float(f) * FH
		# ---- perimeter walls ----
		var south_ops: Array = []
		var north_ops: Array = []
		var ew_ops: Array = []
		if f == 0:
			south_ops.append({"c": W * 0.25, "w": 1.2, "y0": 0.0, "y1": 2.2})
			south_ops.append({"c": -W * 0.18, "w": 0.9, "y0": 1.0, "y1": 2.1})
		else:
			south_ops.append({"c": W * 0.25, "w": 0.9, "y0": 1.0, "y1": 2.1})
			south_ops.append({"c": -W * 0.18, "w": 0.9, "y0": 1.0, "y1": 2.1})
		north_ops.append({"c": -W * 0.2, "w": 0.9, "y0": 1.0, "y1": 2.1})
		north_ops.append({"c": W * 0.2, "w": 0.9, "y0": 1.0, "y1": 2.1})
		ew_ops.append({"c": D * 0.22, "w": 0.9, "y0": 1.0, "y1": 2.1})
		ew_ops.append({"c": -D * 0.1, "w": 0.9, "y0": 1.0, "y1": 2.1})
		_wall(root, Vector3(0, by, D * 0.5), true, W + WALL, FH, WALL, south_ops, wall_mat)
		_wall(root, Vector3(0, by, -D * 0.5), true, W + WALL, FH, WALL, north_ops, wall_mat)
		_wall(root, Vector3(W * 0.5, by, 0), false, D - WALL, FH, WALL, ew_ops, wall_mat)
		_wall(root, Vector3(-W * 0.5, by, 0), false, D - WALL, FH, WALL, ew_ops, wall_mat)

		# ---- window decoration ----
		if s["trim"]:
			for op in south_ops + north_ops:
				_trim(root, op, by, true, D * 0.5 if op in south_ops else -D * 0.5, 1.0 if op in south_ops else -1.0, plaster, s["qamariya"])
			for sx in [1.0, -1.0]:
				for op in ew_ops:
					_trim_ew(root, op, by, W * 0.5 * sx, sx, plaster, s["qamariya"])
			# gypsum band at floor line
			MeshKit.box(root, Vector3(0, by + FH - 0.08, 0), Vector3(W + WALL + 0.2, 0.16, D + WALL + 0.2), plaster, false)

		# ---- partition wall with door ----
		var pz := z0 + 6.0
		var pl := W - 1.8
		var pcx := (-W * 0.5 + 1.6 + W * 0.5 - 0.2) * 0.5
		var gap_c := 0.6
		_wall(root, Vector3(pcx, by, pz), true, pl, FH, 0.25, [{"c": gap_c, "w": 1.2, "y0": 0.0, "y1": 2.2}], wall_mat)
		var pd := Door.new()
		root.add_child(pd)
		pd.position = Vector3(pcx + gap_c - 0.6, by, pz)
		pd.setup(1.2, 2.2)

		# ---- stairs up to next level (ramp collider + visual steps) ----
		_stairs(root, W, z0, by)

		# ---- interior ----
		var lamp := OmniLight3D.new()
		lamp.visible = (f % 2 == 0)
		lamp.position = Vector3(0.6, by + 2.4, 0)
		lamp.omni_range = 7.0
		lamp.light_energy = 0.9
		lamp.light_color = Color(1.0, 0.85, 0.6)
		root.add_child(lamp)
		MeshKit.box(root, Vector3(W * 0.5 - 0.85, by + 0.23, -0.5), Vector3(0.8, 0.45, 3.0), MeshKit.mat("cloth"))
		MeshKit.box(root, Vector3(0.8, by + 0.2, -1.5), Vector3(0.9, 0.4, 0.9), MeshKit.mat("wood"))

	# ---- floor slabs (with stair hole) and roof ----
	for k in range(1, floors + 1):
		var y := float(k) * FH - 0.125
		var xs := -W * 0.5 + 0.2
		var xe := xs + STAIR_W
		var slab_mat := MeshKit.mat("ground")
		# piece A and B (stair column, before and after hole)
		var za_end := z0 + 1.5
		var zb_start := z0 + STAIRS_RUN
		_slab(root, xs - 0.2, xe, -D * 0.5 - 0.2, za_end, y, slab_mat)
		_slab(root, xs - 0.2, xe, zb_start, D * 0.5 + 0.2, y, slab_mat)
		_slab(root, xe, W * 0.5 + 0.2, -D * 0.5 - 0.2, D * 0.5 + 0.2, y, slab_mat)

	# roof parapet
	var ry := float(floors) * FH + 0.45
	MeshKit.box(root, Vector3(0, ry, D * 0.5), Vector3(W + WALL, 0.9, 0.3), wall_mat)
	MeshKit.box(root, Vector3(0, ry, -D * 0.5), Vector3(W + WALL, 0.9, 0.3), wall_mat)
	MeshKit.box(root, Vector3(W * 0.5, ry, 0), Vector3(0.3, 0.9, D), wall_mat)
	MeshKit.box(root, Vector3(-W * 0.5, ry, 0), Vector3(0.3, 0.9, D), wall_mat)
	if s["trim"]:
		MeshKit.box(root, Vector3(0, ry + 0.5, 0), Vector3(W + WALL + 0.2, 0.1, D + WALL + 0.2), plaster, false)

	# main door (south wall, ground floor)
	var door := Door.new()
	root.add_child(door)
	door.position = Vector3(W * 0.25 - 0.6, 0.0, D * 0.5)
	door.setup(1.2, 2.2)
	return root

# ---------------------------------------------------------------- helpers

static func _slab(parent: Node3D, x0: float, x1: float, z0: float, z1: float, y: float, m: Material) -> void:
	if x1 - x0 < 0.01 or z1 - z0 < 0.01:
		return
	MeshKit.box(parent, Vector3((x0 + x1) * 0.5, y, (z0 + z1) * 0.5), Vector3(x1 - x0, 0.25, z1 - z0), m)

static func _stairs(parent: Node3D, W: float, z0: float, by: float) -> void:
	var xc := -W * 0.5 + 0.2 + STAIR_W * 0.5
	var steps := 15
	var rise := FH / float(steps)
	var run := STAIRS_RUN / float(steps)
	var sm := MeshKit.mat("stone")
	for i in steps:
		var h := rise * float(i + 1)
		MeshKit.box(parent, Vector3(xc, by + h * 0.5, z0 + run * (float(i) + 0.5)), Vector3(STAIR_W, h, run), sm, false)
	# smooth collision ramp (CharacterBody3D can walk it without step logic)
	var ang := atan2(FH, STAIRS_RUN)
	var length := sqrt(FH * FH + STAIRS_RUN * STAIRS_RUN)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(STAIR_W, 0.2, length)
	cs.shape = sh
	body.add_child(cs)
	body.position = Vector3(xc, by + FH * 0.5 - 0.1 * cos(ang), z0 + STAIRS_RUN * 0.5)
	body.rotation.x = -ang
	parent.add_child(body)

## Wall with openings. along_x: wall extends along X at fixed z; otherwise along Z at fixed x.
static func _wall(parent: Node3D, origin: Vector3, along_x: bool, length: float, h: float, th: float, ops: Array, m: Material) -> void:
	var sorted := ops.duplicate()
	sorted.sort_custom(func(a, b): return a["c"] < b["c"])
	var cursor := -length * 0.5
	for op in sorted:
		var l: float = op["c"] - op["w"] * 0.5
		var r: float = op["c"] + op["w"] * 0.5
		if l > cursor + 0.01:
			_seg(parent, origin, along_x, cursor, l, 0.0, h, th, m)
		if op["y0"] > 0.01:
			_seg(parent, origin, along_x, l, r, 0.0, op["y0"], th, m)
		if op["y1"] < h - 0.01:
			_seg(parent, origin, along_x, l, r, op["y1"], h, th, m)
		cursor = r
	if cursor < length * 0.5 - 0.01:
		_seg(parent, origin, along_x, cursor, length * 0.5, 0.0, h, th, m)

static func _seg(parent: Node3D, origin: Vector3, along_x: bool, s0: float, s1: float, y0: float, y1: float, th: float, m: Material) -> void:
	var mid := (s0 + s1) * 0.5
	var seg_len := s1 - s0
	var pos := origin + Vector3(mid if along_x else 0.0, (y0 + y1) * 0.5, 0.0 if along_x else mid)
	var size := Vector3(seg_len, y1 - y0, th) if along_x else Vector3(th, y1 - y0, seg_len)
	MeshKit.box(parent, pos, size, m)

static func _trim(parent: Node3D, op: Dictionary, by: float, _ax: bool, zpos: float, sgn: float, plaster: Material, qam: bool) -> void:
	var w: float = op["w"]
	var out := zpos + sgn * (WALL * 0.5 + 0.03)
	if op["y0"] < 0.5:
		return  # skip door opening
	MeshKit.box(parent, Vector3(op["c"], by + op["y1"] + 0.07, out), Vector3(w + 0.3, 0.14, 0.08), plaster, false)
	MeshKit.box(parent, Vector3(op["c"], by + op["y0"] - 0.05, out), Vector3(w + 0.3, 0.1, 0.1), plaster, false)
	if qam:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.26
		cm.bottom_radius = 0.26
		cm.height = 0.05
		cm.radial_segments = 14
		mi.mesh = cm
		var mm := MeshKit.color_mat(Color(0.95, 0.9, 0.7), 0.6)
		mm.emission_enabled = true
		mm.emission = Color(1.0, 0.8, 0.4)
		mm.emission_energy_multiplier = 0.35
		mi.material_override = mm
		mi.rotation.x = PI * 0.5
		mi.position = Vector3(op["c"], by + op["y1"] + 0.5, out)
		parent.add_child(mi)

static func _trim_ew(parent: Node3D, op: Dictionary, by: float, xpos: float, sgn: float, plaster: Material, qam: bool) -> void:
	var w: float = op["w"]
	var out := xpos + sgn * (WALL * 0.5 + 0.03)
	MeshKit.box(parent, Vector3(out, by + op["y1"] + 0.07, op["c"]), Vector3(0.08, 0.14, w + 0.3), plaster, false)
	MeshKit.box(parent, Vector3(out, by + op["y0"] - 0.05, op["c"]), Vector3(0.1, 0.1, w + 0.3), plaster, false)
	if qam:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.26
		cm.bottom_radius = 0.26
		cm.height = 0.05
		cm.radial_segments = 14
		mi.mesh = cm
		var mm := MeshKit.color_mat(Color(0.95, 0.9, 0.7), 0.6)
		mm.emission_enabled = true
		mm.emission = Color(1.0, 0.8, 0.4)
		mm.emission_energy_multiplier = 0.35
		mi.material_override = mm
		mi.rotation.z = PI * 0.5
		mi.position = Vector3(out, by + op["y1"] + 0.5, op["c"])
		parent.add_child(mi)
