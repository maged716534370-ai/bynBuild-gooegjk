class_name World
extends Node3D
## Phase-1 open map: flat old-city district (Sana'a style), Shibam-style mud towers,
## mountain village with agricultural terraces, farmland, dirt roads and a wadi (valley).

const HALF := 160.0
const CELL := 2.0

var noise := FastNoiseLite.new()
var _platforms: Array = []      # [Vector2 centre, float radius, float height]
var spawn_point := Vector3(0, 0.6, 20)
var enemies_to_spawn: Array = []  # [pos Vector3, patrol Array[Vector3]]
var nav_ready := false
var building_count := 0
var terrain_body: StaticBody3D

signal nav_baked

# ------------------------------------------------------------- terrain height
static func _ss(a: float, b: float, x: float) -> float:
	return smoothstep(a, b, x)

func _base_height(x: float, z: float) -> float:
	var d := Vector2(x, z).length()
	var n1 := noise.get_noise_2d(x, z) * 0.5 + 0.5
	var n2 := noise.get_noise_2d(z + 500.0, x - 300.0) * 0.5 + 0.5
	var h := _ss(60.0, 110.0, d) * (3.0 * n1)
	h += _ss(60.0, 150.0, d) * (18.0 + 14.0 * n2 + 12.0 * _ss(-20.0, 60.0, x))
	h += 90.0 * _ss(140.0, 158.0, d)
	# wadi (valley) south of the village
	if absf(x) < 100.0:
		var zc := 70.0 + 12.0 * sin(x * 0.03)
		h -= 5.0 * (1.0 - _ss(0.0, 14.0, absf(z - zc))) * (1.0 - _ss(80.0, 100.0, absf(x)))
	# agricultural terraces (stepped, walkable ramps between levels)
	var w := _ss(90.0, 100.0, x) * (1.0 - _ss(145.0, 155.0, x)) * _ss(25.0, 35.0, z) * (1.0 - _ss(80.0, 90.0, z))
	if w > 0.0:
		var t := h / 1.5
		var f := floorf(t)
		var stepped := (f + _ss(0.4, 1.0, t - f)) * 1.5
		h = lerpf(h, stepped, w)
	return h

func terrain_height(x: float, z: float) -> float:
	var h := _base_height(x, z)
	for p in _platforms:
		var dd := Vector2(x, z).distance_to(p[0])
		var w := 1.0 - _ss(p[1], p[1] + 9.0, dd)
		if w > 0.0:
			h = lerpf(h, p[2], w)
	return h

func _add_platform(x: float, z: float, r: float) -> float:
	var hh := _base_height(x, z)
	_platforms.append([Vector2(x, z), r, hh])
	return hh

func _terrace_weight(x: float, z: float) -> float:
	return _ss(90.0, 100.0, x) * (1.0 - _ss(145.0, 155.0, x)) * _ss(25.0, 35.0, z) * (1.0 - _ss(80.0, 90.0, z))

# ------------------------------------------------------------- build
func build() -> void:
	noise.seed = 1337
	noise.frequency = 0.018
	noise.fractal_octaves = 3
	# platforms for mountain-village buildings must be registered BEFORE meshing
	var mv := [Vector2(104, -20), Vector2(116, 2), Vector2(126, -28), Vector2(100, 8)]
	var mv_h: Array = []
	for p in mv:
		mv_h.append(_add_platform(p.x, p.y, 8.0))
	_build_terrain()
	_build_old_city()
	_build_shibam()
	_build_mountain_village(mv, mv_h)
	_build_rural()
	_build_props()
	_build_boundary()
	_bake_nav()

func _build_terrain() -> void:
	var n := int(2.0 * HALF / CELL) + 1
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	verts.resize(n * n)
	norms.resize(n * n)
	cols.resize(n * n)
	uvs.resize(n * n)
	var hs := PackedFloat32Array()
	hs.resize(n * n)
	for j in n:
		for i in n:
			hs[j * n + i] = terrain_height(-HALF + i * CELL, -HALF + j * CELL)
	for j in n:
		for i in n:
			var x := -HALF + i * CELL
			var z := -HALF + j * CELL
			var h := hs[j * n + i]
			var hl := hs[j * n + maxi(i - 1, 0)]
			var hr := hs[j * n + mini(i + 1, n - 1)]
			var hd := hs[maxi(j - 1, 0) * n + i]
			var hu := hs[mini(j + 1, n - 1) * n + i]
			var nrm := Vector3(hl - hr, 2.0 * CELL, hd - hu).normalized()
			var idx := j * n + i
			verts[idx] = Vector3(x, h, z)
			norms[idx] = nrm
			uvs[idx] = Vector2(x, z) * 0.12
			cols[idx] = _terrain_color(x, z, h, nrm)
	var inds := PackedInt32Array()
	inds.resize((n - 1) * (n - 1) * 6)
	var k := 0
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i
			var b := a + 1
			var c := a + n
			var d := c + 1
			inds[k] = a; inds[k + 1] = b; inds[k + 2] = c
			inds[k + 3] = b; inds[k + 4] = d; inds[k + 5] = c
			k += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = inds
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = MeshKit._noise_tex(Color(0.9, 0.9, 0.9), 0.1, 77, 128)
	mat.roughness = 1.0
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mesh.surface_set_material(0, mat)
	terrain_body = StaticBody3D.new()
	terrain_body.name = "Terrain"
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	terrain_body.add_child(mi)
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	terrain_body.add_child(cs)
	add_child(terrain_body)

func _terrain_color(x: float, z: float, h: float, nrm: Vector3) -> Color:
	var d := Vector2(x, z).length()
	var slope := 1.0 - nrm.y
	var c := Color(0.62, 0.52, 0.38)  # sandy village ground
	if d > 55.0:
		c = c.lerp(Color(0.5, 0.45, 0.3), _ss(55.0, 90.0, d))
	if _terrace_weight(x, z) > 0.4:
		c = Color(0.33, 0.5, 0.22) if slope < 0.12 else Color(0.45, 0.4, 0.34)
	elif slope > 0.18 or h > 22.0:
		c = Color(0.46, 0.4, 0.35)
	if h < -2.0:
		c = Color(0.55, 0.45, 0.32)
	# dirt roads: main N-S alley and an E-W track
	if absf(x) < 4.0 and z > -40.0 and z < 40.0:
		c = Color(0.52, 0.4, 0.28)
	if absf(z - 20.0) < 2.5 and x > -10.0 and x < 100.0:
		c = Color(0.52, 0.4, 0.28)
	# farmland
	if x > -55.0 and x < -25.0 and z > -50.0 and z < -20.0:
		c = Color(0.36, 0.46, 0.2)
	return c

func _place(b: Node3D, pos: Vector3, rot_deg: float) -> void:
	add_child(b)
	b.position = pos
	b.rotation.y = deg_to_rad(rot_deg)
	building_count += 1

func _build_old_city() -> void:
	# two facing rows along a 6 m alley
	for i in 4:
		var z := -28.0 + 8.0 * i
		_place(BuildingFactory.build("sanaa"), Vector3(-7.5, 0, z), 90.0)
		_place(BuildingFactory.build("sanaa"), Vector3(7.5, 0, z), -90.0)
	# alley end wall and well
	MeshKit.box(self, Vector3(0, 2.0, -34.0), Vector3(6.0, 4.0, 0.8), MeshKit.mat("stone"))
	_well(Vector3(0, 0, 8))
	spawn_point = Vector3(0, 0.6, 22)

func _build_shibam() -> void:
	var pos := [Vector3(-36, 0, 32), Vector3(-25, 0, 34), Vector3(-15, 0, 31)]
	for p in pos:
		_place(BuildingFactory.build("shibam"), p, 0.0)
	# mud wall joining the towers
	MeshKit.box(self, Vector3(-30.5, 1.5, 27.0), Vector3(22.0, 3.0, 0.6), MeshKit.mat("mud"))

func _build_mountain_village(pts: Array, hs: Array) -> void:
	var rots := [-20.0, 10.0, -40.0, 30.0]
	for i in pts.size():
		_place(BuildingFactory.build("mountain"), Vector3(pts[i].x, hs[i], pts[i].y), rots[i])
		# dry-stone terrace walls in front of each house
		var fp: Vector2 = Vector2(pts[i].x, pts[i].y)
		for a in 5:
			var ang := deg_to_rad(rots[i]) + PI * 0.5 + (a - 2) * 0.35
			var q := fp + Vector2(sin(ang), cos(ang)) * 10.5
			var qh := terrain_height(q.x, q.y)
			MeshKit.box(self, Vector3(q.x, qh + 0.5, q.y), Vector3(3.2, 1.0, 0.7), MeshKit.mat("stone"), true, -ang + PI * 0.5)
	# water cistern
	var ch := terrain_height(112.0, 18.0)
	MeshKit.cylinder(self, Vector3(112, ch + 1.0, 18), 2.0, 2.0, MeshKit.mat("stone"))
	MeshKit.cylinder(self, Vector3(112, ch + 2.02, 18), 1.7, 0.05, MeshKit.mat("water"), false)

func _build_rural() -> void:
	_place(BuildingFactory.build("rural"), Vector3(-62, 0, -16), 90.0)
	_place(BuildingFactory.build("rural"), Vector3(-62, 0, -34), 90.0)
	_place(BuildingFactory.build("rural"), Vector3(-40, 0, -58), 0.0)
	_well(Vector3(-20, 0, -30))
	# crop plots
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for r in 3:
		for c in 3:
			var cx := -50.0 + c * 9.0
			var cz := -45.0 + r * 8.0
			var m := MeshKit.color_mat(Color(0.2 + rng.randf() * 0.12, 0.45 + rng.randf() * 0.15, 0.15), 1.0)
			MeshKit.box(self, Vector3(cx, 0.15, cz), Vector3(7.0, 0.3, 6.0), m, false)
	# animal pen (stone walls, dry-stone)
	for s in [Vector3(-52, 0.6, -20), Vector3(-52, 0.6, -28)]:
		MeshKit.box(self, s, Vector3(8.0, 1.2, 0.5), MeshKit.mat("stone"))
	MeshKit.box(self, Vector3(-56, 0.6, -24), Vector3(0.5, 1.2, 8.0), MeshKit.mat("stone"))
	MeshKit.box(self, Vector3(-48, 0.6, -24), Vector3(0.5, 1.2, 8.0), MeshKit.mat("stone"))

func _well(p: Vector3) -> void:
	var ring := MeshKit.cylinder(self, p + Vector3(0, 0.5, 0), 1.0, 1.0, MeshKit.mat("stone"))
	MeshKit.cylinder(ring, Vector3(0, 0.51, 0), 0.75, 0.05, MeshKit.mat("water"), false)

func _build_props() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var trunks := MultiMesh.new()
	var crowns := MultiMesh.new()
	var rocks := MultiMesh.new()
	for mm in [trunks, crowns, rocks]:
		mm.transform_format = MultiMesh.TRANSFORM_3D
	var tm := CylinderMesh.new(); tm.top_radius = 0.15; tm.bottom_radius = 0.25; tm.height = 3.0; tm.radial_segments = 6; tm.rings = 1
	var cm := SphereMesh.new(); cm.radius = 1.8; cm.height = 1.6; cm.radial_segments = 8; cm.rings = 4
	var rm := SphereMesh.new(); rm.radius = 1.0; rm.height = 1.4; rm.radial_segments = 6; rm.rings = 3
	trunks.mesh = tm
	crowns.mesh = cm
	rocks.mesh = rm
	var tpos: Array = []
	var rpos: Array = []
	var tries := 0
	while tpos.size() < 90 and tries < 2000:
		tries += 1
		var x := rng.randf_range(-140.0, 140.0)
		var z := rng.randf_range(-140.0, 140.0)
		if absf(x) < 14.0 and z > -40.0 and z < 40.0:
			continue
		if x > -52.0 and x < -20.0 and z > -52.0 and z < -18.0:
			continue
		if _near_building(x, z):
			continue
		tpos.append(Vector3(x, terrain_height(x, z), z))
	tries = 0
	while rpos.size() < 70 and tries < 2000:
		tries += 1
		var x := rng.randf_range(-140.0, 140.0)
		var z := rng.randf_range(-140.0, 140.0)
		if absf(x) < 8.0 and z > -40.0 and z < 40.0:
			continue
		if _near_building(x, z):
			continue
		rpos.append(Vector3(x, terrain_height(x, z), z))
	trunks.instance_count = tpos.size()
	crowns.instance_count = tpos.size()
	rocks.instance_count = rpos.size()
	for i in tpos.size():
		var s := rng.randf_range(0.8, 1.4)
		var p: Vector3 = tpos[i]
		trunks.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(s, s, s)), p + Vector3(0, 1.5 * s, 0)))
		crowns.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(s * 1.3, s, s * 1.3)), p + Vector3(0, 3.2 * s, 0)))
	for i in rpos.size():
		var s2 := rng.randf_range(0.5, 2.2)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s2, s2 * 0.7, s2))
		rocks.set_instance_transform(i, Transform3D(b, rpos[i] + Vector3(0, 0.2, 0)))
	_add_multimesh(trunks, MeshKit.mat("wood"))
	_add_multimesh(crowns, MeshKit.color_mat(Color(0.22, 0.38, 0.14), 1.0))
	_add_multimesh(rocks, MeshKit.mat("rock"))

func _add_multimesh(mm: MultiMesh, m: Material) -> void:
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = m
	mmi.visibility_range_end = 150.0
	add_child(mmi)

func _near_building(x: float, z: float) -> bool:
	for c in get_children():
		if c.has_meta("footprint"):
			var p: Vector3 = (c as Node3D).position
			if Vector2(x - p.x, z - p.z).length() < 9.0:
				return true
	return false

func _build_boundary() -> void:
	for s in [Vector3(0, 40, HALF), Vector3(0, 40, -HALF)]:
		var b := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(2 * HALF + 4, 120, 2)
		cs.shape = sh
		b.add_child(cs)
		b.position = s
		add_child(b)
	for s in [Vector3(HALF, 40, 0), Vector3(-HALF, 40, 0)]:
		var b := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(2, 120, 2 * HALF + 4)
		cs.shape = sh
		b.add_child(cs)
		b.position = s
		add_child(b)

# ------------------------------------------------------------- navigation
func _bake_nav() -> void:
	var nm := NavigationMesh.new()
	nm.agent_radius = 0.5
	nm.agent_height = 1.8
	nm.agent_max_climb = 0.4
	nm.agent_max_slope = 40.0
	nm.cell_size = 0.35
	nm.cell_height = 0.2
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.filter_baking_aabb = AABB(Vector3(-70, -3, -66), Vector3(125, 16, 125))
	var src := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nm, src, self)
	NavigationServer3D.bake_from_source_geometry_data_async(nm, src, _on_nav_baked.bind(nm))

func _on_nav_baked(nm: NavigationMesh) -> void:
	var region := NavigationRegion3D.new()
	region.navigation_mesh = nm
	add_child(region)
	nav_ready = true
	nav_baked.emit()
