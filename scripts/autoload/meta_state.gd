extends Node

var data := {
	"scrap": 2,
	"weapon_id": "weapon_revolver_old",
	"stash_links": [],
	"stash_passives": [],
	"upgrade_hp": false,
	"upgrade_damage": false,
	"altar_link": "",
	"altar_passive": "",
}
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.randomize()
	load_state()


func load_state() -> void:
	var file := ConfigFile.new()
	if file.load("user://meta.cfg") != OK:
		data.scrap = 2
		data.weapon_id = "weapon_revolver_old"
		return
	data.scrap = int(file.get_value("meta", "scrap", 2))
	data.weapon_id = str(file.get_value("meta", "weapon_id", "weapon_revolver_old"))
	data.stash_links = _as_array(file.get_value("meta", "stash_links", []))
	data.stash_passives = _as_array(file.get_value("meta", "stash_passives", []))
	data.upgrade_hp = bool(file.get_value("meta", "upgrade_hp", false))
	data.upgrade_damage = bool(file.get_value("meta", "upgrade_damage", false))
	data.altar_link = str(file.get_value("meta", "altar_link", ""))
	data.altar_passive = str(file.get_value("meta", "altar_passive", ""))


func save_state() -> void:
	var file := ConfigFile.new()
	file.set_value("meta", "scrap", int(data.scrap))
	file.set_value("meta", "weapon_id", str(data.weapon_id))
	file.set_value("meta", "stash_links", PackedStringArray(data.stash_links))
	file.set_value("meta", "stash_passives", PackedStringArray(data.stash_passives))
	file.set_value("meta", "upgrade_hp", bool(data.upgrade_hp))
	file.set_value("meta", "upgrade_damage", bool(data.upgrade_damage))
	file.set_value("meta", "altar_link", str(data.altar_link))
	file.set_value("meta", "altar_passive", str(data.altar_passive))
	file.save("user://meta.cfg")


func reset_progress() -> void:
	data = {
		"scrap": 2,
		"weapon_id": "weapon_revolver_old",
		"stash_links": [],
		"stash_passives": [],
		"upgrade_hp": false,
		"upgrade_damage": false,
		"altar_link": "",
		"altar_passive": "",
	}
	save_state()


func choose_weapon(id: String) -> void:
	data.weapon_id = id
	save_state()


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
	if data.stash_links.size() >= 8 or data.stash_passives.size() >= 8:
		return "持有已满。"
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
	var cost = 3
	if int(data.scrap) < cost:
		return false
	if id == "meta_hp_1":
		if bool(data.upgrade_hp):
			return false
		data.upgrade_hp = true
	elif id == "meta_damage_1":
		if bool(data.upgrade_damage):
			return false
		data.upgrade_damage = true
	else:
		return false
	data.scrap = int(data.scrap) - cost
	save_state()
	return true


func _roll_altar() -> void:
	var db = GameData.db
	var links = db.commons(db.link_list)
	var passives = db.commons(db.passive_list)
	data.altar_link = str(links[rng.randi_range(0, links.size() - 1)].id)
	data.altar_passive = str(passives[rng.randi_range(0, passives.size() - 1)].id)


func _as_array(value) -> Array:
	var out: Array = []
	if value is Array or value is PackedStringArray:
		for item in value:
			out.append(str(item))
	return out
