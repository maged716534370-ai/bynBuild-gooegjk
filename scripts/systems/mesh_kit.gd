class_name MeshKit
extends RefCounted
## Procedural material + collider-box helpers (original assets, no external files).

static var _mats: Dictionary = {}

static func _noise_tex(base: Color, var_amt: float, seed_i: int, size := 64) -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_i
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var n := rng.randf_range(-var_amt, var_amt)
			img.set_pixel(x, y, Color(clampf(base.r + n, 0, 1), clampf(base.g + n, 0, 1), clampf(base.b + n, 0, 1)))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

## kind: stone, mud, plaster, wood, ground, dirt, grass, roof, dark, glass
static func mat(kind: String) -> StandardMaterial3D:
	if _mats.has(kind):
		return _mats[kind]
	var m := StandardMaterial3D.new()
	var base := Color(0.5, 0.5, 0.5)
	var rough := 0.9
	var metal := 0.0
	var v := 0.06
	match kind:
		"stone": base = Color(0.55, 0.42, 0.32); v = 0.09
		"mud": base = Color(0.66, 0.5, 0.33); v = 0.05
		"plaster": base = Color(0.93, 0.91, 0.85); v = 0.02; rough = 0.8
		"wood": base = Color(0.36, 0.22, 0.11); v = 0.05; rough = 0.7
		"ground": base = Color(0.6, 0.5, 0.36); v = 0.07
		"dirt": base = Color(0.5, 0.38, 0.25); v = 0.06
		"grass": base = Color(0.3, 0.45, 0.2); v = 0.07
		"rock": base = Color(0.45, 0.4, 0.36); v = 0.1
		"terrace": base = Color(0.36, 0.5, 0.22); v = 0.06
		"dark": base = Color(0.12, 0.1, 0.09); v = 0.02
		"cloth": base = Color(0.55, 0.12, 0.12); v = 0.04
		"water": base = Color(0.15, 0.3, 0.4); v = 0.0; rough = 0.2; metal = 0.1
		"enemy": base = Color(0.2, 0.25, 0.2); v = 0.03
		"skin": base = Color(0.72, 0.55, 0.42); v = 0.0
		"player": base = Color(0.78, 0.74, 0.62); v = 0.03
	m.albedo_color = Color.WHITE
	m.albedo_texture = _noise_tex(base, v, kind.hash())
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	m.roughness = rough
	m.metallic = metal
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.5, 0.5, 0.5)
	_mats[kind] = m
	return m

static func color_mat(c: Color, rough := 0.8, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m

## Solid box with collision. pos is the centre in parent space.
static func box(parent: Node3D, pos: Vector3, size: Vector3, material: Material, collide := true, rot_y := 0.0) -> Node3D:
	var root: Node3D
	if collide:
		root = StaticBody3D.new()
	else:
		root = Node3D.new()
	root.position = pos
	root.rotation.y = rot_y
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = material
	mi.visibility_range_end = 110.0
	root.add_child(mi)
	if collide:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		root.add_child(cs)
	parent.add_child(root)
	return root

static func cylinder(parent: Node3D, pos: Vector3, radius: float, height: float, material: Material, collide := true) -> Node3D:
	var root: Node3D = StaticBody3D.new() if collide else Node3D.new()
	root.position = pos
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 10
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = material
	root.add_child(mi)
	if collide:
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = radius
		sh.height = height
		cs.shape = sh
		root.add_child(cs)
	parent.add_child(root)
	return root

static func sphere(parent: Node3D, pos: Vector3, radius: float, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 12
	sm.rings = 6
	mi.mesh = sm
	mi.material_override = material
	mi.position = pos
	parent.add_child(mi)
	return mi
