extends Node
## Headless smoke test (runs as a normal scene so autoloads exist):
##   godot --headless --path . res://tests/smoke_test.tscn
## Verifies scripts parse, buildings generate, save system round-trips and rejects corruption.

var failures := 0

func check(name: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + name)
	if not ok:
		failures += 1

func _ready() -> void:
	var root := get_tree().root
	var scripts := [
		"res://scripts/game.gd", "res://scripts/world.gd", "res://scripts/player.gd", "res://scripts/enemy.gd",
		"res://scripts/humanoid.gd", "res://scripts/pickup.gd", "res://scripts/door.gd", "res://scripts/hud.gd",
		"res://scripts/menu.gd", "res://scripts/touch_controls.gd", "res://scripts/environment_system.gd",
		"res://scripts/systems/settings.gd", "res://scripts/systems/save_system.gd", "res://scripts/systems/audio_bank.gd",
		"res://scripts/systems/weapon_db.gd", "res://scripts/systems/mesh_kit.gd", "res://scripts/systems/building_factory.gd",
	]
	for p in scripts:
		var s = load(p)
		check("load " + p, s != null and s is GDScript and (s as GDScript).can_instantiate())
	var scene = load("res://scenes/Main.tscn")
	check("load Main.tscn", scene != null)

	for style in ["sanaa", "shibam", "mountain", "rural"]:
		var b: Node3D = BuildingFactory.build(style)
		add_child(b)
		var doors := 0
		var bodies := 0
		for c in b.find_children("*", "", true, false):
			if c is Door:
				doors += 1
			if c is StaticBody3D:
				bodies += 1
		check("building %s has doors (%d) and colliders (%d)" % [style, doors, bodies], doors >= 2 and bodies > 20)
		b.queue_free()

	var sv = root.get_node("/root/SaveSystem")
	var data := {"pos": [1.0, 2.0, 3.0], "health": 80.0, "weapons": ["pistol"], "ammo": {"pistol": {"mag": 5, "reserve": 10}}, "mission": {"idx": 0, "progress": 1, "completed": []}}
	check("save write", sv.save_game(2, data.duplicate(true)))
	var back: Dictionary = sv.load_game(2)
	check("save roundtrip", not back.is_empty() and int(back["health"]) == 80)
	var f := FileAccess.open("user://save_2.json", FileAccess.WRITE)
	f.store_string("{\"payload\":\"{}\",\"sum\":\"bad\"}")
	f.close()
	DirAccess.remove_absolute("user://save_2.json.bak")
	check("corrupt save rejected", sv.load_game(2).is_empty())
	sv.delete_slot(2)

	var wdb = root.get_node("/root/WeaponDB")
	check("weapon db", wdb.has_weapon("rifle") and not wdb.has_weapon("nope"))

	var p := Player.new()
	add_child(p)
	p.give_weapon("pistol")
	p.equip(0)
	check("player inventory", p.mag_ammo() == 12 and p.reserve_ammo() == 24)
	p.take_damage(30.0)
	check("player damage", is_equal_approx(p.health, 70.0))
	p.take_damage(500.0)
	check("player death", p.dead)

	# world build + a few physics frames with enemy and pickup
	var w := World.new()
	add_child(w)
	w.build()
	check("world built (%d buildings)" % w.building_count, w.building_count >= 15 and w.terrain_body != null)
	var e := Enemy.new()
	add_child(e)
	e.position = Vector3(0, 0.5, 0)
	e.patrol = [Vector3(0, 0, 0), Vector3(3, 0, 0)]
	var pk := Pickup.new()
	add_child(pk)
	pk.setup("weapon", "rifle", 0)
	for i in 5:
		await get_tree().process_frame
	check("enemy alive after frames", is_instance_valid(e) and e.health > 0.0)
	e.take_damage(1000.0)
	check("enemy death", e.state == Enemy.State.DEAD)

	print("FAILURES: %d" % failures)
	get_tree().quit(1 if failures > 0 else 0)
