class_name RunFlow
extends RefCounted

var db: Content
var meta: Dictionary = {}
var rng := RandomNumberGenerator.new()
var floor := 1
var stage := 1
var hp := 100
var weapon_id := ""
var owned_links: Array = []
var chain: Array = []
var owned_passives: Array = []
var equipped_passives: Array = []
var phase := "prep"
var room_type := "fight"
var route_choices: Array = []
var path_types: Array = []
var link_choices: Array = []
var passive_choices: Array = []
var scrap_notice := 0
var entry_hp := 100
var last_result: Dictionary = {}
var uid_seq := 1
var notes_healed := {}
var room_reward_pool := ""


func setup(content: Content, meta_dict: Dictionary, seed: int = -1) -> void:
	db = content
	meta = meta_dict
	if seed >= 0:
		rng.seed = seed
	else:
		rng.randomize()
	weapon_id = str(meta.get("weapon_id", db.balance.get("default_weapon_id", "weapon_revolver_old")))
	if not db.weapons.has(weapon_id):
		weapon_id = "weapon_revolver_old"
	for id in meta.get("stash_links", []):
		var uid = _add_link(str(id))
		_try_equip_link(uid)
	for id in meta.get("stash_passives", []):
		var uid = _add_passive(str(id))
		if _try_equip_passive(uid):
			notes_healed[uid] = true
	hp = max_hp()
	floor = 1
	stage = 1
	phase = "prep"
	room_type = "fight"
	route_choices = []
	path_types = ["fight"]
	scrap_notice = 0


func max_hp() -> int:
	var total = int(db.balance.player_max_hp)
	if bool(meta.get("upgrade_hp", false)):
		total += 10
	total += 15 * _count_equipped("pas_missing_notes")
	return total


func bonus_damage() -> int:
	return 1 if bool(meta.get("upgrade_damage", false)) else 0


func over_link_cap() -> bool:
	return owned_links.size() > int(db.balance.link_hold_cap)


func over_passive_cap() -> bool:
	return owned_passives.size() > int(db.balance.passive_hold_cap)


func can_confirm() -> bool:
	return phase == "prep" and not over_link_cap() and not over_passive_cap()


func current_room() -> Dictionary:
	return db.room(stage, floor)


func stage_label() -> String:
	if floor <= 1:
		return "第 %d 关" % stage
	return "第 %d 层 · 第 %d 间" % [floor, stage]


func is_floor_end() -> bool:
	return stage >= db.floor_stage_count(floor)


func can_enter_next_floor() -> bool:
	return phase == "clear" and db.has_floor(floor + 1)


func enter_next_floor() -> bool:
	if not can_enter_next_floor():
		return false
	floor += 1
	stage = 1
	hp = mini(hp, max_hp())
	room_type = _default_room_type(1)
	route_choices = []
	path_types = [room_type]
	phase = "prep"
	return true


func current_enemy() -> Dictionary:
	return db.enemy(current_enemy_id())


func current_enemy_id() -> String:
	return _room_field_for_type("enemy_id")


func current_sprite() -> String:
	return _room_field_for_type("sprite")


# 房间可选字段 enemy_id_by_room_type / sprite_by_room_type：按当前 room_type 取值；
# 没有该字段、或该房型没有条目时，沿用房间行上的 enemy_id / sprite。
func _room_field_for_type(field: String) -> String:
	var room = current_room()
	var by_type = room.get(field + "_by_room_type", {})
	if typeof(by_type) == TYPE_DICTIONARY and by_type.has(room_type):
		var picked = str(by_type[room_type])
		if picked != "":
			return picked
	return str(room.get(field, ""))


func chain_defs() -> Array:
	var out: Array = []
	for uid in chain:
		out.append(db.link(_link_id(uid)))
	return out


func equipped_passive_defs() -> Array:
	var out: Array = []
	for uid in equipped_passives:
		out.append(db.passive(_passive_id(uid)))
	return out


func preview() -> Dictionary:
	return CombatSim.build_shot(
		db.weapon(weapon_id),
		chain_defs(),
		equipped_passive_defs(),
		bonus_damage(),
		current_enemy().get("tags", []),
		{},
		db.fusions
	)


func equip_link(uid: String) -> void:
	if phase != "prep":
		return
	if chain.has(uid):
		return
	if chain.size() >= int(db.balance.chain_slots):
		return
	if _find_link(uid).is_empty():
		return
	chain.append(uid)


func unequip_chain(index: int) -> void:
	if phase != "prep":
		return
	if index < 0 or index >= chain.size():
		return
	chain.remove_at(index)


func move_chain(index: int, direction: int) -> void:
	if phase != "prep":
		return
	var other = index + direction
	if index < 0 or other < 0 or index >= chain.size() or other >= chain.size():
		return
	var tmp = chain[index]
	chain[index] = chain[other]
	chain[other] = tmp


func toggle_passive(uid: String) -> void:
	if phase != "prep":
		return
	var index = equipped_passives.find(uid)
	if index >= 0:
		equipped_passives.remove_at(index)
		hp = mini(hp, max_hp())
		return
	if equipped_passives.size() >= int(db.balance.passive_equip_cap):
		return
	if _find_passive(uid).is_empty():
		return
	_equip_passive_new(uid)


func discard_link(uid: String) -> void:
	if not over_link_cap():
		return
	_remove_link(uid)


func discard_passive(uid: String) -> void:
	if not over_passive_cap():
		return
	_remove_passive(uid)


func confirm_prep() -> bool:
	if not can_confirm():
		return false
	entry_hp = hp
	var rng_fight := RandomNumberGenerator.new()
	rng_fight.seed = rng.randi()
	last_result = CombatSim.resolve(
		db.weapon(weapon_id),
		chain_defs(),
		equipped_passive_defs(),
		bonus_damage(),
		current_enemy(),
		hp,
		max_hp(),
		rng_fight,
		db.fusions
	)
	hp = int(last_result.player_hp)
	if bool(last_result.win):
		scrap_notice = int(current_room().scrap)
		meta.scrap = int(meta.get("scrap", 0)) + scrap_notice
		link_choices = _roll_links()
		phase = "reward_link"
	else:
		scrap_notice = 0
		phase = "defeat"
	return true


func pick_link(id: String) -> bool:
	if phase != "reward_link":
		return false
	if not _choice_has(link_choices, id):
		return false
	var uid = _add_link(id)
	_try_equip_link(uid)
	passive_choices = _roll_passives()
	phase = "reward_passive"
	return true


func pick_passive(id: String) -> bool:
	if phase != "reward_passive":
		return false
	if not _choice_has(passive_choices, id):
		return false
	var uid = _add_passive(id)
	_try_equip_passive(uid)
	phase = "reward_next"
	return true


func next_stage() -> void:
	if phase != "reward_next":
		return
	if is_floor_end():
		phase = "clear"
		return
	if not db.route_rule(floor).is_empty() and stage + 1 < db.floor_stage_count(floor):
		route_choices = _build_route_choices(stage + 1)
		if route_choices.size() >= 2:
			phase = "route_choice"
			return
	stage += 1
	_enter_room(_default_room_type(stage))


func choose_route(index: int) -> bool:
	if phase != "route_choice" or index < 0 or index >= route_choices.size():
		return false
	var chosen = str(route_choices[index])
	route_choices = []
	stage += 1
	_enter_room(chosen)
	return true


func is_combat_room() -> bool:
	return room_type == "fight" or room_type == "elite" or room_type == "boss"


func continue_non_combat() -> void:
	if phase != "non_combat":
		return
	phase = "reward_next"


# 奖励房：连携池或被动池随机开一种，三选一，只选 1 件。
func _roll_room_reward() -> void:
	if rng.randi_range(0, 1) == 0:
		room_reward_pool = "link"
		link_choices = _roll_links()
	else:
		room_reward_pool = "passive"
		passive_choices = _roll_passives()


func room_reward_choices() -> Array:
	return link_choices if room_reward_pool == "link" else passive_choices


func pick_room_reward(id: String) -> bool:
	if phase != "non_combat" or room_type != "reward" or room_reward_pool == "":
		return false
	if not _choice_has(room_reward_choices(), id):
		return false
	if room_reward_pool == "link":
		_try_equip_link(_add_link(id))
	else:
		_try_equip_passive(_add_passive(id))
	link_choices = []
	passive_choices = []
	room_reward_pool = ""
	scrap_notice = 0
	phase = "reward_next"
	return true


func room_type_label(kind: String) -> String:
	match kind:
		"fight":
			return "战斗"
		"elite":
			return "精英"
		"rest":
			return "休息"
		"reward":
			return "奖励"
		"shop":
			return "异界商店"
		"boss":
			return "Boss"
	return kind


func _default_room_type(depth: int) -> String:
	var allowed = db.allowed_room_types(floor, depth)
	if allowed.is_empty():
		return "boss" if bool(current_room_at(depth).get("boss", false)) else "fight"
	return str(allowed[0])


func current_room_at(depth: int) -> Dictionary:
	return db.room(depth, floor)


func _enter_room(kind: String) -> void:
	room_type = kind
	path_types.append(kind)
	hp = mini(hp, max_hp())
	phase = "prep" if is_combat_room() else "non_combat"
	room_reward_pool = ""
	if kind == "reward":
		_roll_room_reward()


func _build_route_choices(depth: int) -> Array:
	var rule = db.route_rule(floor)
	var allowed: Array = []
	for kind in db.allowed_room_types(floor, depth):
		allowed.append(str(kind))
	if bool(rule.get("no_consecutive_rest", false)) and not path_types.is_empty() and str(path_types[-1]) == "rest":
		allowed.erase("rest")
	var elite_max = int(rule.get("elite_per_path_max", 99))
	if path_types.count("elite") >= elite_max:
		allowed.erase("elite")
	if allowed.size() < 2:
		return []
	var pool = allowed.duplicate()
	var choices: Array = []
	while choices.size() < 2 and not pool.is_empty():
		var index = rng.randi_range(0, pool.size() - 1)
		choices.append(pool[index])
		pool.remove_at(index)
	return choices


func link_name(uid: String) -> String:
	return str(db.link(_link_id(uid)).get("name", ""))


func passive_name(uid: String) -> String:
	return str(db.passive(_passive_id(uid)).get("name", ""))


func _roll_links() -> Array:
	return db.roll_offer(db.link_list, db.weights_for(stage, equipped_passive_defs(), floor), rng, 3)


func _roll_passives() -> Array:
	return db.roll_offer(db.passive_list, db.weights_for(stage, equipped_passive_defs(), floor), rng, 3)


func _choice_has(choices: Array, id: String) -> bool:
	for item in choices:
		if str(item.get("id", "")) == id:
			return true
	return false


func _add_link(id: String) -> String:
	var uid = _next_uid()
	owned_links.append({"uid": uid, "id": id})
	return uid


func _add_passive(id: String) -> String:
	var uid = _next_uid()
	owned_passives.append({"uid": uid, "id": id})
	return uid


func _try_equip_link(uid: String) -> void:
	if chain.size() >= int(db.balance.chain_slots):
		return
	if not chain.has(uid):
		chain.append(uid)


func _try_equip_passive(uid: String) -> bool:
	if equipped_passives.size() >= int(db.balance.passive_equip_cap):
		return false
	if equipped_passives.has(uid):
		return false
	return _equip_passive_new(uid)


func _equip_passive_new(uid: String) -> bool:
	var before = max_hp()
	equipped_passives.append(uid)
	var after = max_hp()
	if after > before and not notes_healed.get(uid, false):
		hp += after - before
		notes_healed[uid] = true
	hp = mini(hp, max_hp())
	return true


func _remove_link(uid: String) -> void:
	var kept: Array = []
	for item in owned_links:
		if str(item.uid) != uid:
			kept.append(item)
	owned_links = kept
	var chained: Array = []
	for item in chain:
		if str(item) != uid:
			chained.append(item)
	chain = chained


func _remove_passive(uid: String) -> void:
	var kept: Array = []
	for item in owned_passives:
		if str(item.uid) != uid:
			kept.append(item)
	owned_passives = kept
	var equipped: Array = []
	for item in equipped_passives:
		if str(item) != uid:
			equipped.append(item)
	equipped_passives = equipped
	hp = mini(hp, max_hp())


func _count_equipped(id: String) -> int:
	var count = 0
	for uid in equipped_passives:
		if _passive_id(uid) == id:
			count += 1
	return count


func _link_id(uid: String) -> String:
	return str(_find_link(uid).get("id", ""))


func _passive_id(uid: String) -> String:
	return str(_find_passive(uid).get("id", ""))


func _find_link(uid: String) -> Dictionary:
	for item in owned_links:
		if str(item.uid) == uid:
			return item
	return {}


func _find_passive(uid: String) -> Dictionary:
	for item in owned_passives:
		if str(item.uid) == uid:
			return item
	return {}


func _next_uid() -> String:
	var uid = "u%d" % uid_seq
	uid_seq += 1
	return uid
