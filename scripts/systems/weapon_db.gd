extends Node
## Unified data-driven weapon definitions. Add a weapon = add a dictionary entry.

const WEAPONS := {
	"pistol": {"name": "مسدس", "damage": 22.0, "rate": 0.28, "mag": 12, "reserve": 48, "reload": 1.3,
		"spread": 0.012, "recoil": 0.012, "range": 70.0, "auto": false, "sound": "pistol", "len": 0.28, "color": Color(0.15, 0.15, 0.17)},
	"rifle": {"name": "بندقية آلية", "damage": 17.0, "rate": 0.10, "mag": 30, "reserve": 120, "reload": 2.1,
		"spread": 0.02, "recoil": 0.018, "range": 120.0, "auto": true, "sound": "rifle", "len": 0.8, "color": Color(0.2, 0.17, 0.12)},
	"shotgun": {"name": "بندقية صيد", "damage": 11.0, "rate": 0.85, "mag": 6, "reserve": 24, "reload": 2.6,
		"spread": 0.07, "recoil": 0.05, "range": 40.0, "auto": false, "sound": "shotgun", "pellets": 8, "len": 0.75, "color": Color(0.3, 0.2, 0.1)},
}

func get_def(id: String) -> Dictionary:
	return WEAPONS.get(id, WEAPONS["pistol"])

func has_weapon(id: String) -> bool:
	return WEAPONS.has(id)
