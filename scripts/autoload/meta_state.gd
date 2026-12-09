extends Node

var data := {
	"scrap": 2,
	"weapon_id": "weapon_revolver_old",
	"stash_links": [],
	"stash_passives": [],
	"upgrades": {},
	"altar_level": 1,
	"altar_link": "",
	"altar_passive": "",
	"runs_cleared": 0,
	"outer_gods_defeated": [],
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


func save_state() -> void:
	var file := ConfigFile.new()
	file.set_value("meta", "scrap", int(data.scrap))
	file.set_value("meta", "weapon_id", str(data.weapon_id))
	file.set_value("meta", "stash_links", PackedStringArray(data.stash_links))
	file.set_value("meta", "stash_passives", PackedStringArray(data.stash_passives))
	file.set_value("meta", "upgrades", data.upgrades)
	file.set_value("meta", "altar_level", int(data.altar_level))
	file.set_value("meta", "altar_link", str(data.altar_link))
	file.set_value("meta", "altar_passive", str(data.altar_passive))
	file.set_value("meta", "runs_cleared", int(data.runs_cleared))
	file.set_value("meta", "outer_gods_defeated", PackedStringArray(data.outer_gods_defeated))
	file.save("user://meta.cfg")


func reset_progress() -> void:
	data = {
		"scrap": 2,
		"weapon_id": "weapon_revolver_old",
		"stash_links": [],
		"stash_passives": [],
		"upgrades": {},
		"altar_level": 1,
		"altar_link": "",
		"altar_passive": "",
		"runs_cleared": 0,
		"outer_gods_defeated": [],
	}
	save_state()


func has_upgrade(id: String) -> bool:
	return bool(data.upgrades.get(id, false))


func allows_mid_weapons() -> bool:
	return has_upgrade("meta_warehouse_mid")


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
	var link_cap := int(_db().balance.get("link_hold_cap", 10))
	var pas_cap := int(_db().balance.get("passive_hold_cap", 8))
	if data.stash_links.size() >= link_cap or data.stash_passives.size() >= pas_cap:
		return "随身背包已满。"
	data.stash_links.append(str(data.altar_link))
	data.stash_passives.append(str(data.altar_passive))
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
	var pair := LootSystem.roll_altar_pair(db.link_list, db.passive_list, altar_max_rarity(), rng)
	data.altar_link = str(pair.link.get("id", ""))
	data.altar_passive = str(pair.passive.get("id", ""))


func _as_array(value) -> Array:
	var out: Array = []
	if value is Array or value is PackedStringArray:
		for item in value:
			out.append(str(item))
	return out
