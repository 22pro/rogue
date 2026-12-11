extends Node

const RUN_SAVE_PATH := "user://run_save.json"

var data := {
	"scrap": 2,
	"origin_id": "origin_innsmouth_detective",
	"weapon_id": "weapon_revolver_old",
	"stash_links": [],
	"stash_passives": [],
	"upgrades": {},
	"altar_level": 1,
	"altar_link": "",
	"altar_passive": "",
	"runs_cleared": 0,
	"outer_gods_defeated": [],
	"muted": false,
	"tutorial_done": false,
	"seen_weapons": [],
	"seen_links": [],
	"seen_passives": [],
	"seen_enemies": [],
}
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.randomize()
	load_state()


func load_state() -> void:
	var file := ConfigFile.new()
	if file.load("user://meta.cfg") != OK:
		reset_progress()
		return
	data.scrap = int(file.get_value("meta", "scrap", 2))
	data.origin_id = str(file.get_value("meta", "origin_id", "origin_innsmouth_detective"))
	data.weapon_id = str(file.get_value("meta", "weapon_id", "weapon_revolver_old"))
	data.stash_links = _as_array(file.get_value("meta", "stash_links", []))
	data.stash_passives = _as_array(file.get_value("meta", "stash_passives", []))
	var saved_upgrades = file.get_value("meta", "upgrades", {})
	var upgrades_dict := {}
	if typeof(saved_upgrades) == TYPE_DICTIONARY:
		for k in saved_upgrades:
			upgrades_dict[str(k)] = bool(saved_upgrades[k])
	# 向后兼容旧版 upgrade_hp / upgrade_damage 字段
	if bool(file.get_value("meta", "upgrade_hp", false)):
		upgrades_dict["meta_hp_1"] = true
	if bool(file.get_value("meta", "upgrade_damage", false)):
		upgrades_dict["meta_damage_1"] = true
	data.upgrades = upgrades_dict
	data.altar_level = clampi(int(file.get_value("meta", "altar_level", 1)), 1, 6)
	data.altar_link = str(file.get_value("meta", "altar_link", ""))
	data.altar_passive = str(file.get_value("meta", "altar_passive", ""))
	data.runs_cleared = int(file.get_value("meta", "runs_cleared", 0))
	data.outer_gods_defeated = _as_array(file.get_value("meta", "outer_gods_defeated", []))
	data.muted = bool(file.get_value("meta", "muted", false))
	data.tutorial_done = bool(file.get_value("meta", "tutorial_done", false))
	data.seen_weapons = _as_array(file.get_value("meta", "seen_weapons", []))
	data.seen_links = _as_array(file.get_value("meta", "seen_links", []))
	data.seen_passives = _as_array(file.get_value("meta", "seen_passives", []))
	data.seen_enemies = _as_array(file.get_value("meta", "seen_enemies", []))
	var sfx := get_node_or_null("/root/SfxPlayer")
	if sfx != null and sfx.has_method("set_muted"):
		sfx.set_muted(bool(data.muted))
	_sanitize_against_db()


func _sanitize_against_db() -> void:
	var gd := get_node_or_null("/root/GameData")
	if gd == null or not ("db" in gd) or gd.db == null:
		return
	var db: Content = gd.db
	if db.weapon(str(data.get("weapon_id", ""))).is_empty():
		data["weapon_id"] = "weapon_revolver_old"
	if db.origin(str(data.get("origin_id", ""))).is_empty():
		data["origin_id"] = "origin_innsmouth_detective"
	var clean_links: Array = []
	for lid in data.get("stash_links", []):
		if not db.link(str(lid)).is_empty():
			clean_links.append(str(lid))
	data["stash_links"] = clean_links
	var clean_pas: Array = []
	for pid in data.get("stash_passives", []):
		if not db.passive(str(pid)).is_empty():
			clean_pas.append(str(pid))
	data["stash_passives"] = clean_pas
	if str(data.get("altar_link", "")) != "" and db.link(str(data.get("altar_link", ""))).is_empty():
		data["altar_link"] = ""
	if str(data.get("altar_passive", "")) != "" and db.passive(str(data.get("altar_passive", ""))).is_empty():
		data["altar_passive"] = ""


func save_state() -> void:
	var file := ConfigFile.new()
	file.set_value("meta", "scrap", int(data.scrap))
	file.set_value("meta", "origin_id", str(data.get("origin_id", "origin_innsmouth_detective")))
	file.set_value("meta", "weapon_id", str(data.weapon_id))
	file.set_value("meta", "stash_links", PackedStringArray(data.stash_links))
	file.set_value("meta", "stash_passives", PackedStringArray(data.stash_passives))
	file.set_value("meta", "upgrades", data.upgrades)
	file.set_value("meta", "altar_level", int(data.altar_level))
	file.set_value("meta", "altar_link", str(data.altar_link))
	file.set_value("meta", "altar_passive", str(data.altar_passive))
	file.set_value("meta", "runs_cleared", int(data.runs_cleared))
	file.set_value("meta", "outer_gods_defeated", PackedStringArray(data.outer_gods_defeated))
	file.set_value("meta", "muted", bool(data.muted))
	file.set_value("meta", "tutorial_done", bool(data.tutorial_done))
	file.set_value("meta", "seen_weapons", PackedStringArray(data.seen_weapons))
	file.set_value("meta", "seen_links", PackedStringArray(data.seen_links))
	file.set_value("meta", "seen_passives", PackedStringArray(data.seen_passives))
	file.set_value("meta", "seen_enemies", PackedStringArray(data.seen_enemies))
	file.save("user://meta.cfg")


func reset_progress() -> void:
	data = {
		"scrap": 2,
		"origin_id": "origin_innsmouth_detective",
		"weapon_id": "weapon_revolver_old",
		"stash_links": [],
		"stash_passives": [],
		"upgrades": {},
		"altar_level": 1,
		"altar_link": "",
		"altar_passive": "",
		"runs_cleared": 0,
		"outer_gods_defeated": [],
		"muted": false,
		"tutorial_done": false,
		"seen_weapons": [],
		"seen_links": [],
		"seen_passives": [],
		"seen_enemies": [],
	}
	var sfx := get_node_or_null("/root/SfxPlayer")
	if sfx != null and sfx.has_method("set_muted"):
		sfx.set_muted(false)
	save_state()
	clear_run_snapshot()


func toggle_mute() -> bool:
	data.muted = not bool(data.get("muted", false))
	var sfx := get_node_or_null("/root/SfxPlayer")
	if sfx != null and sfx.has_method("set_muted"):
		sfx.set_muted(bool(data.muted))
	save_state()
	return bool(data.muted)


func mark_tutorial_done() -> void:
	if not bool(data.get("tutorial_done", false)):
		data.tutorial_done = true
		data.scrap = int(data.get("scrap", 0)) + 2
		save_state()


func set_origin(oid: String, db: Content) -> void:
	if db == null:
		return
	var od := db.origin(oid)
	if od.is_empty():
		return
	data["origin_id"] = oid
	var def_wid := str(od.get("weapon_id", ""))
	if def_wid != "" and not db.weapon(def_wid).is_empty():
		data["weapon_id"] = def_wid
	save_state()


func consume_stash() -> Dictionary:
	var links_arr: Array = data.get("stash_links", []).duplicate()
	var pas_arr: Array = data.get("stash_passives", []).duplicate()
	if links_arr.size() > 1:
		links_arr = [str(links_arr[-1])]
	if pas_arr.size() > 1:
		pas_arr = [str(pas_arr[-1])]
	var stash := {
		"links": links_arr,
		"passives": pas_arr,
	}
	if not data.get("stash_links", []).is_empty() or not data.get("stash_passives", []).is_empty():
		data.stash_links = []
		data.stash_passives = []
		save_state()
	return stash


func mark_seen(category: String, id: String) -> void:
	if id == "":
		return
	var key := "seen_" + category
	if not data.has(key):
		return
	var arr: Array = data[key]
	if not arr.has(id):
		arr.append(id)
		data[key] = arr
		save_state()


func is_seen(category: String, id: String) -> bool:
	var key := "seen_" + category
	if not data.has(key):
		return false
	var arr: Array = data[key]
	return arr.has(id)


func has_upgrade(id: String) -> bool:
	return bool(data.upgrades.get(id, false))


func allows_mid_weapons() -> bool:
	return has_upgrade("meta_warehouse_mid")


func allows_blue_weapons() -> bool:
	return has_upgrade("meta_warehouse_blue")


func choose_weapon(id: String) -> void:
	data.weapon_id = id
	save_state()


func _db() -> Content:
	var gd := get_node_or_null("/root/GameData")
	if gd != null:
		return gd.db
	return null


func altar_max_rarity() -> String:
	var tier := _db().altar_tier_def(int(data.altar_level))
	return str(tier.get("max_rarity", "white"))


func upgrade_altar() -> bool:
	var next_lvl := int(data.altar_level) + 1
	var tier := _db().altar_tier_def(next_lvl)
	if tier.is_empty():
		return false
	var cost := int(tier.get("cost", 999))
	if int(data.scrap) < cost:
		return false
	data.scrap = int(data.scrap) - cost
	data.altar_level = next_lvl
	save_state()
	return true


func altar_spend() -> bool:
	if str(data.altar_link) != "":
		return false
	if int(data.scrap) < 1:
		return false
	data.scrap = int(data.scrap) - 1
	_roll_altar()
	save_state()
	return true


func altar_refresh() -> bool:
	if str(data.altar_link) == "":
		return false
	if int(data.scrap) < 1:
		return false
	data.scrap = int(data.scrap) - 1
	_roll_altar()
	save_state()
	return true


func altar_take() -> String:
	if str(data.altar_link) == "":
		return "没有可选取的结果。"
	# 严格限定开局最多带 1 件连携术式 + 1 件被动遗物；再次收下会覆盖前一次祭品
	data.stash_links = [str(data.altar_link)]
	data.stash_passives = [str(data.altar_passive)] if str(data.altar_passive) != "" else []
	data.altar_link = ""
	data.altar_passive = ""
	save_state()
	return ""


func discard_stash_link(index: int) -> void:
	if index < 0 or index >= data.stash_links.size():
		return
	data.stash_links.remove_at(index)
	save_state()


func discard_stash_passive(index: int) -> void:
	if index < 0 or index >= data.stash_passives.size():
		return
	data.stash_passives.remove_at(index)
	save_state()


func buy_upgrade(id: String) -> bool:
	var def := _db().upgrade_def(id)
	if def.is_empty() or has_upgrade(id):
		return false
	var req := str(def.get("requires", ""))
	if req != "" and not has_upgrade(req):
		return false
	var cost := int(def.get("cost", 3))
	if int(data.scrap) < cost:
		return false
	data.scrap = int(data.scrap) - cost
	data.upgrades[id] = true
	save_state()
	return true


func _roll_altar() -> void:
	var db := _db()
	var pas_pool := db.passive_list.filter(func(p): return str((p as Dictionary).get("id", "")) != "pas_outer_god_flesh")
	var pair := LootSystem.roll_altar_pair(db.link_list, pas_pool, altar_max_rarity(), rng)
	data.altar_link = str(pair.link.get("id", ""))
	data.altar_passive = str(pair.passive.get("id", ""))


func has_run_snapshot() -> bool:
	return FileAccess.file_exists(RUN_SAVE_PATH) and not load_run_snapshot().is_empty()


func save_run_snapshot(snapshot: Dictionary) -> void:
	if snapshot.is_empty():
		return
	var json_str := JSON.stringify(snapshot)
	var f := FileAccess.open(RUN_SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(json_str)
		f.close()


func load_run_snapshot() -> Dictionary:
	if not FileAccess.file_exists(RUN_SAVE_PATH):
		return {}
	var txt := FileAccess.get_file_as_string(RUN_SAVE_PATH)
	if txt.strip_edges() == "":
		return {}
	var parsed = JSON.parse_string(txt)
	if parsed is Dictionary:
		var snap := parsed as Dictionary
		var gd := get_node_or_null("/root/GameData")
		if gd != null and ("db" in gd) and gd.db != null:
			var db: Content = gd.db
			var wid := str(snap.get("weapon_id", ""))
			if wid != "" and db.weapon(wid).is_empty():
				clear_run_snapshot()
				return {}
		return snap
	return {}


func clear_run_snapshot() -> void:
	if FileAccess.file_exists(RUN_SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(RUN_SAVE_PATH))


func run_snapshot_summary() -> Dictionary:
	var snap := load_run_snapshot()
	if snap.is_empty():
		return {}
	return {
		"floor": int(snap.get("floor", 1)),
		"stage": int(snap.get("stage", 1)),
		"weapon_name": str(snap.get("summary_weapon_name", "载匣")),
		"hp": int(snap.get("hp", 100)),
	}


func _as_array(value) -> Array:
	var out: Array = []
	if value is Array or value is PackedStringArray:
		for item in value:
			out.append(str(item))
	return out
