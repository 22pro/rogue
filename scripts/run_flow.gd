class_name RunFlow
extends RefCounted

const MAX_CARRIED_WEAPONS := 5

var db: Content
var meta: Dictionary = {}
var rng := RandomNumberGenerator.new()
var floor := 1
var stage := 1
var hp := 100
var coins := 15
var weapon_id := ""
var carried_weapons: Array = []
var active_weapon_index := 0
var weapon_bonus_damage_by_id: Dictionary = {}
var weapon_bonus_slots_by_id: Dictionary = {}
var owned_links: Array = []
var chain: Array = []
var owned_passives: Array = []
var equipped_passives: Array = []
var phase := "prep"
var room_type := "fight"
var route_choices: Array = []
var path_types: Array = []
var reward_queue: Array = []
var link_choices: Array = []
var passive_choices: Array = []
var weapon_choices: Array = []
var scrap_notice := 0
var coins_notice := 0
var entry_hp := 100
var last_result: Dictionary = {}
var uid_seq := 1
var notes_healed := {}
var rest_used := false
var rest_note := ""
var reward_room_mode := ""
var reward_room_note := ""
var reward_drops: Array = []
var reward_rerolls_left := 1
var reward_rerolls_used := 0
var flesh_altar_appeared_this_run := false
var reward_has_flesh_altar := false
var shop_items: Array = []
var shop_refresh_cost := 15
var shop_note := ""
var elites_defeated := 0
var outer_god_id := ""
var outer_god_cleared := false
var active_enemy_id := ""
var sanity_eyes := 3
var overdrive_100_count := 0
var max_hp_penalty_ratio := 0.0
var lantern_angle_bonus := 0.0
var lantern_range_bonus := 0.0
var aberration_gain_mul := 1.0
var fallen_god_mode := false
var fallen_ending := false
var overdrive_note := ""
var scrap_fraction_acc := 0.0


func setup(content: Content, meta_dict: Dictionary, seed: int = -1, start_stash: Dictionary = {}) -> void:
	db = content
	meta = meta_dict
	if seed >= 0:
		rng.seed = seed
	else:
		rng.randomize()
	weapon_id = str(meta.get("weapon_id", db.balance.get("default_weapon_id", "weapon_revolver_old")))
	if not db.weapons.has(weapon_id):
		weapon_id = "weapon_revolver_old"
	weapon_bonus_damage_by_id.clear()
	weapon_bonus_slots_by_id.clear()
	owned_links.clear()
	chain.clear()
	carried_weapons.clear()
	active_weapon_index = 0
	owned_passives.clear()
	equipped_passives.clear()
	notes_healed.clear()
	_normalize_chain()
	_apply_weapon_starter_spells(weapon_id, chain, false)
	carried_weapons.append({"id": weapon_id, "chain": chain})
	var stash_links: Array = start_stash.get("links", []) if not start_stash.is_empty() else meta.get("stash_links", [])
	var stash_passives: Array = start_stash.get("passives", []) if not start_stash.is_empty() else meta.get("stash_passives", [])
	for id in stash_links:
		var uid := _add_link(str(id))
		_try_equip_link(uid)
	for id in stash_passives:
		var uid := _add_passive(str(id))
		if _try_equip_passive(uid):
			notes_healed[uid] = true
	hp = max_hp()
	coins = int(db.balance.get("starting_coins", 15)) + _meta_coins_bonus()
	floor = 1
	stage = 1
	phase = "prep"
	room_type = _default_room_type(1)
	route_choices = []
	path_types = [room_type]
	reward_queue = []
	link_choices = []
	passive_choices = []
	weapon_choices = []
	scrap_notice = 0
	coins_notice = 0
	rest_used = false
	rest_note = ""
	reward_room_mode = ""
	reward_room_note = ""
	reward_drops = []
	flesh_altar_appeared_this_run = false
	reward_has_flesh_altar = false
	shop_items = []
	elites_defeated = 0
	outer_god_id = ""
	outer_god_cleared = false
	active_enemy_id = ""
	sanity_eyes = 3
	overdrive_100_count = 0
	max_hp_penalty_ratio = 0.0
	lantern_angle_bonus = 0.0
	lantern_range_bonus = 0.0
	aberration_gain_mul = 1.0
	fallen_god_mode = false
	fallen_ending = false
	overdrive_note = ""
	scrap_fraction_acc = 0.0
	for p in equipped_passive_defs():
		for eff in p.get("effects", []):
			if str(eff.get("type", "")) == "outer_god_ascension":
				fallen_god_mode = true
	_record_seen("weapons", weapon_id)
	_record_seen("enemies", current_enemy_id())


func _record_seen(category: String, id: String) -> void:
	if id == "":
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var ms := tree.root.get_node_or_null("MetaState")
	if ms != null and ms.has_method("mark_seen"):
		ms.mark_seen(category, id)


func _meta_has(id: String) -> bool:
	var upgrades = meta.get("upgrades", {})
	if typeof(upgrades) == TYPE_DICTIONARY and bool(upgrades.get(id, false)):
		return true
	if id == "meta_hp_1":
		return bool(meta.get("upgrade_hp", false))
	if id == "meta_damage_1":
		return bool(meta.get("upgrade_damage", false))
	return false


func _meta_sum_effect(etype: String) -> float:
	var sum := 0.0
	for up in db.balance.get("upgrades", []):
		var d: Dictionary = up
		var uid := str(d.get("id", ""))
		if not _meta_has(uid):
			continue
		var eff: Dictionary = d.get("effect", {})
		if str(eff.get("type", "")) == etype:
			sum += float(eff.get("value", 0.0))
	return sum


func _meta_mul_effect(etype: String) -> float:
	var mul := 1.0
	for up in db.balance.get("upgrades", []):
		var d: Dictionary = up
		var uid := str(d.get("id", ""))
		if not _meta_has(uid):
			continue
		var eff: Dictionary = d.get("effect", {})
		if str(eff.get("type", "")) == etype:
			mul *= float(eff.get("value", 1.0))
	return mul


func _meta_coins_bonus() -> int:
	return int(round(_meta_sum_effect("coins")))


func _passive_max_hp_bonus() -> int:
	var total := 0
	for p in equipped_passive_defs():
		for eff in p.get("effects", []):
			if str(eff.get("type", "")) == "max_hp_bonus":
				total += int(round(float(eff.get("value", 0.0))))
	return total


func max_hp() -> int:
	var total := int(db.balance.player_max_hp) + int(round(_meta_sum_effect("max_hp"))) + _passive_max_hp_bonus()
	return effective_max_hp(max_hp_penalty_ratio, total)


func effective_max_hp(penalty_ratio := -1.0, base_override := -1) -> int:
	var total := base_override
	if total < 0:
		total = int(db.balance.player_max_hp) + int(round(_meta_sum_effect("max_hp"))) + _passive_max_hp_bonus()
	var pen := max_hp_penalty_ratio if penalty_ratio < 0.0 else penalty_ratio
	return maxi(int(round(float(total) * (1.0 - clampf(pen, 0.0, 0.75)))), 20)


func action_compile_context() -> Dictionary:
	return {
		"floor_num": floor,
		"run_coins": coins,
		"lantern_angle_bonus": lantern_angle_bonus + _meta_sum_effect("cone_angle"),
		"lantern_range_bonus": lantern_range_bonus + _meta_sum_effect("cone_range"),
		"aberration_gain_mul": aberration_gain_mul * _meta_mul_effect("aberration_gain_mul"),
		"meta_crit_bonus": _meta_sum_effect("crit_chance"),
		"meta_crit_mult_bonus": _meta_sum_effect("crit_mult"),
		"meta_start_armor": int(round(_meta_sum_effect("start_armor"))),
		"meta_dash_cd_mul": _meta_mul_effect("dash_cd_mul"),
		"meta_exposed_bonus": _meta_sum_effect("exposed_bonus"),
		"meta_vent_mul": _meta_mul_effect("vent_speed_mul"),
	}


func bonus_damage_for(wid: String) -> int:
	return int(weapon_bonus_damage_by_id.get(wid, 0))


func bonus_slots_for(wid: String) -> int:
	return int(weapon_bonus_slots_by_id.get(wid, 0))


func bonus_damage() -> int:
	return bonus_damage_for(weapon_id) + int(round(_meta_sum_effect("damage")))


func chain_slot_cap() -> int:
	var w := current_weapon()
	var base_slots := int(w.get("link_slots", 4))
	if bool(w.get("slot_locked", false)):
		return clampi(base_slots, 4, 10)
	return clampi(base_slots + bonus_slots_for(weapon_id), 4, 10)


func current_weapon() -> Dictionary:
	return db.weapon(weapon_id)


func over_link_cap() -> bool:
	return false


func over_passive_cap() -> bool:
	return false


func can_confirm() -> bool:
	return phase == "prep" and not over_link_cap() and not over_passive_cap()


func current_room() -> Dictionary:
	return db.room(stage, floor)


func stage_label() -> String:
	if floor >= 4:
		return "终局 · 门外"
	return "第 %d 层 · 第 %d 间" % [floor, stage]


func is_floor_end() -> bool:
	return stage >= db.floor_stage_count(floor)


func can_enter_next_floor() -> bool:
	return (phase == "clear" or phase == "reward_next") and floor < 3 and db.has_floor(floor + 1)


func outer_god_condition_status() -> Dictionary:
	var has_red := str(current_weapon().get("rarity", "")) == "red"
	if not has_red:
		for l in chain_defs():
			if str(l.get("rarity", "")) == "red":
				has_red = true
				break
	if not has_red:
		for p in equipped_passive_defs():
			if str(p.get("rarity", "")) == "red":
				has_red = true
				break
	var prev := preview()
	var fusion_count := (prev.get("triggered_fusions", []) as Array).size()
	var has_fusions := fusion_count >= 2
	var has_elites := elites_defeated >= 2
	var unlocked := has_red or has_fusions or has_elites
	var reasons: Array = []
	if has_red:
		reasons.append("已执不可名状（红阶）器物")
	if has_fusions:
		reasons.append("已激活 %d 条仪式合成反应" % fusion_count)
	if has_elites:
		reasons.append("本局已击败 %d 位精英" % elites_defeated)
	var hint := "满足以下任一条件即可解锁终局外神战：① 持有红阶器物 ② 链上激活≥2条合成反应 ③ 击败≥2个精英"
	return {
		"unlocked": unlocked,
		"reasons": reasons,
		"hint": hint,
	}


func can_enter_outer_god() -> bool:
	if (phase != "clear" and phase != "reward_next") or floor != 3:
		return false
	return bool(outer_god_condition_status().get("unlocked", false))


func enter_outer_god() -> bool:
	if not can_enter_outer_god():
		return false
	var profile := build_profile()
	var top_arch: Array = profile.get("top_archetypes", [])
	var top := str(top_arch[0]) if not top_arch.is_empty() else ""
	outer_god_id = ""
	if top == "control" or top == "rapid":
		outer_god_id = "outer_god_clockmaker"
	elif top == "armor" or top == "dot":
		outer_god_id = "outer_god_salt_sea"
	else:
		outer_god_id = "outer_god_hollow_choir"
	active_enemy_id = ""
	floor = 4
	stage = 1
	var heal := maxi(int(round(float(max_hp()) * 0.35)), 25)
	hp = mini(max_hp(), hp + heal)
	room_type = "boss"
	route_choices = []
	path_types = ["boss"]
	phase = "prep"
	return true


func enter_next_floor() -> bool:
	if not can_enter_next_floor():
		return false
	floor += 1
	stage = 1
	hp = mini(hp, max_hp())
	room_type = _default_room_type(1)
	route_choices = []
	path_types = [room_type]
	active_enemy_id = ""
	_roll_room_aberration()
	phase = "prep"
	return true


func current_enemy() -> Dictionary:
	return db.enemy(current_enemy_id())


func current_enemy_id() -> String:
	if floor >= 4 and outer_god_id != "":
		return outer_god_id
	if active_enemy_id != "":
		return active_enemy_id
	return _room_field_for_type("enemy_id")


func current_sprite() -> String:
	var e := current_enemy()
	if not e.is_empty() and str(e.get("sprite", "")) != "":
		return str(e.get("sprite", ""))
	return _room_field_for_type("sprite")


func _room_field_for_type(field: String) -> String:
	var room := current_room()
	var by_type = room.get(field + "_by_room_type", {})
	if typeof(by_type) == TYPE_DICTIONARY and by_type.has(room_type):
		var picked := str(by_type[room_type])
		if picked != "":
			return picked
	return str(room.get(field, ""))


func _normalize_chain(target_arr: Array = []) -> void:
	var arr: Array = target_arr if not target_arr.is_empty() or target_arr != chain else chain
	if target_arr.is_empty() and target_arr != chain:
		arr = chain
	var cap := chain_slot_cap()
	while arr.size() < cap:
		arr.append("")
	while arr.size() > cap:
		arr.pop_back()


func _apply_weapon_starter_spells(wid: String, target_chain: Array, empty_only := true) -> void:
	var w := db.weapon(wid)
	var starters: Array = w.get("starter_spells", [])
	for i in starters.size():
		if i >= target_chain.size():
			break
		var lid := str(starters[i])
		if lid == "" or db.link(lid).is_empty():
			continue
		if empty_only and str(target_chain[i]) != "":
			continue
		var uid := _add_link(lid)
		target_chain[i] = uid


func clear_chain() -> void:
	var cap := chain_slot_cap()
	chain.clear()
	for _i in cap:
		chain.append("")
	if active_weapon_index >= 0 and active_weapon_index < carried_weapons.size():
		carried_weapons[active_weapon_index]["chain"] = chain


func equipped_link_count() -> int:
	var cnt := 0
	for uid in chain:
		if str(uid) != "":
			cnt += 1
	return cnt


func chain_defs() -> Array:
	var out: Array = []
	for uid in chain:
		var s := str(uid)
		if s == "":
			continue
		var d := db.link(_link_id(s))
		if not d.is_empty():
			out.append(d)
	return out


func chain_slot_defs() -> Array:
	var cap := chain_slot_cap()
	var out: Array = []
	for idx in cap:
		if idx < chain.size() and str(chain[idx]) != "":
			out.append(db.link(_link_id(str(chain[idx]))))
		else:
			out.append({})
	return out


func owned_link_defs() -> Array:
	var out: Array = []
	for item in owned_links:
		out.append(db.link(str(item.id)))
	return out


func equipped_passive_defs() -> Array:
	var out: Array = []
	for uid in equipped_passives:
		out.append(db.passive(_passive_id(uid)))
	return out


func build_profile() -> Dictionary:
	return LootSystem.analyze_archetypes(
		current_weapon(),
		chain_defs(),
		owned_link_defs(),
		equipped_passive_defs(),
		floor,
		stage
	)


func _shot_context() -> Dictionary:
	return {
		"floor_num": floor,
		"run_coins": coins,
		"player_hp_ratio": float(hp) / float(maxi(max_hp(), 1)),
		"enemy_hp_ratio": 1.0,
	}


func preview() -> Dictionary:
	return CombatSim.build_shot(
		current_weapon(),
		chain_defs(),
		equipped_passive_defs(),
		bonus_damage(),
		current_enemy().get("tags", []),
		{},
		db.fusions,
		false,
		0,
		_shot_context()
	)


func can_edit_loadout() -> bool:
	return phase != "defeat"


func equip_link(uid: String) -> void:
	if not can_edit_loadout():
		return
	if chain.has(uid):
		return
	if _find_link(uid).is_empty():
		return
	_normalize_chain()
	for i in chain.size():
		if str(chain[i]) == "":
			chain[i] = uid
			return


func unequip_chain(index: int) -> void:
	if not can_edit_loadout():
		return
	if index < 0 or index >= chain.size():
		return
	chain[index] = ""


func move_chain(index: int, direction: int) -> void:
	if not can_edit_loadout():
		return
	var other := index + direction
	if index < 0 or other < 0 or index >= chain.size() or other >= chain.size():
		return
	var tmp = chain[index]
	chain[index] = chain[other]
	chain[other] = tmp


func swap_chain_slots(a: int, b: int) -> void:
	if not can_edit_loadout():
		return
	if a < 0 or b < 0 or a >= chain.size() or b >= chain.size() or a == b:
		return
	var tmp = chain[a]
	chain[a] = chain[b]
	chain[b] = tmp


func unequip_link_uid(uid: String) -> void:
	if not can_edit_loadout():
		return
	var idx := chain.find(uid)
	if idx >= 0:
		chain[idx] = ""


func place_link_in_slot(uid: String, slot_index: int) -> void:
	if not can_edit_loadout():
		return
	if _find_link(uid).is_empty():
		return
	_normalize_chain()
	var cap := chain_slot_cap()
	if slot_index < 0 or slot_index >= cap:
		return
	var existing_idx := chain.find(uid)
	if existing_idx >= 0:
		swap_chain_slots(existing_idx, slot_index)
		return
	chain[slot_index] = uid


func toggle_passive(uid: String) -> void:
	# 遗物获得即永久生效，不可卸除
	if not can_edit_loadout():
		return
	if equipped_passives.has(uid):
		return
	if _find_passive(uid).is_empty():
		return
	_equip_passive_new(uid)


func discard_link(uid: String) -> void:
	_remove_link(uid)


func discard_passive(uid: String) -> void:
	_remove_passive(uid)


func equip_new_weapon(new_id: String, replace_current := false) -> bool:
	if not db.weapons.has(new_id):
		return false
	if carried_weapons.is_empty():
		weapon_id = new_id
		_normalize_chain()
		carried_weapons.append({"id": new_id, "chain": chain})
		active_weapon_index = 0
		_record_seen("weapons", new_id)
		return true

	# Save current active chain snapshot
	if active_weapon_index >= 0 and active_weapon_index < carried_weapons.size():
		carried_weapons[active_weapon_index]["chain"] = chain

	if not replace_current and carried_weapons.size() < MAX_CARRIED_WEAPONS and new_id != weapon_id:
		# Equip into next apparatus slot (up to 5) with its starter spells
		weapon_id = new_id
		_record_seen("weapons", new_id)
		var cap := chain_slot_cap()
		var new_chain: Array = []
		for _i in cap:
			new_chain.append("")
		_apply_weapon_starter_spells(new_id, new_chain, false)
		_ensure_chassis_playable(new_id, new_chain)
		carried_weapons.append({"id": new_id, "chain": new_chain})
		active_weapon_index = carried_weapons.size() - 1
		chain = new_chain
		return true

	# Replace active apparatus slot, preserving as many existing spells as fit
	weapon_id = new_id
	_record_seen("weapons", new_id)
	var cap := chain_slot_cap()
	while chain.size() > cap:
		chain.pop_back()
	while chain.size() < cap:
		chain.append("")
	if active_weapon_index >= 0 and active_weapon_index < carried_weapons.size():
		carried_weapons[active_weapon_index] = {"id": new_id, "chain": chain}
	if equipped_link_count() == 0:
		_apply_weapon_starter_spells(new_id, chain, false)
	_ensure_chassis_playable(new_id, chain)
	return true


func _ensure_chassis_playable(wid: String, target_chain: Array) -> void:
	if target_chain.is_empty():
		return
	var w := db.weapon(wid)
	var atype := str(w.get("apparatus_type", "revolver"))
	var need_summon := atype == "specimen_box"
	var need_proj := atype == "revolver"
	var is_compat := func(l_def: Dictionary) -> bool:
		var sk := str(l_def.get("spell_kind", ""))
		if need_summon:
			return sk == "summon"
		if need_proj:
			return sk == "projectile"
		return sk == "projectile" or sk == "summon"

	var equipped_set := {}
	for raw_u in target_chain:
		var u := str(raw_u)
		if u != "":
			equipped_set[u] = true
			if is_compat.call(db.link(_link_id(u))):
				return

	# First check unequipped owned links in backpack
	var chosen_uid := ""
	for item in owned_links:
		var u := str((item as Dictionary).get("uid", ""))
		if u == "" or equipped_set.has(u):
			continue
		if is_compat.call(db.link(str((item as Dictionary).get("id", "")))):
			chosen_uid = u
			break

	# Fallback to compatible starter spell from the new apparatus
	if chosen_uid == "":
		for raw_lid in w.get("starter_spells", []):
			var lid := str(raw_lid)
			if lid == "":
				continue
			var ldef := db.link(lid)
			if not ldef.is_empty() and is_compat.call(ldef):
				chosen_uid = _add_link(lid)
				break

	if chosen_uid != "":
		var empty_idx := target_chain.find("")
		if empty_idx >= 0:
			target_chain[empty_idx] = chosen_uid
		else:
			target_chain[0] = chosen_uid
		if active_weapon_index >= 0 and active_weapon_index < carried_weapons.size():
			carried_weapons[active_weapon_index]["chain"] = target_chain


func switch_weapon_slot(idx: int) -> bool:
	if idx < 0 or idx >= carried_weapons.size() or idx == active_weapon_index:
		return false
	if active_weapon_index >= 0 and active_weapon_index < carried_weapons.size():
		carried_weapons[active_weapon_index]["chain"] = chain
	active_weapon_index = idx
	var entry: Dictionary = carried_weapons[idx]
	weapon_id = str(entry.get("id", weapon_id))
	chain = entry.get("chain", []) as Array
	_normalize_chain()
	return true


func swap_active_weapon() -> bool:
	if carried_weapons.size() <= 1:
		return false
	var next_idx := (active_weapon_index + 1) % carried_weapons.size()
	return switch_weapon_slot(next_idx)


func enter_action_battle() -> bool:
	if not can_confirm():
		return false
	_record_seen("enemies", current_enemy_id())
	entry_hp = hp
	phase = "battle"
	return true


func apply_action_battle_result(report: Dictionary) -> void:
	sanity_eyes = int(report.get("sanity_eyes", sanity_eyes))
	overdrive_100_count = int(report.get("overdrive_count", overdrive_100_count))
	max_hp_penalty_ratio = float(report.get("max_hp_penalty_ratio", max_hp_penalty_ratio))
	overdrive_note = str(report.get("overdrive_note", ""))
	if bool(report.get("fallen_god", false)):
		fallen_god_mode = true
	hp = clampi(int(report.get("player_hp", 0)), 0, max_hp())
	last_result = report
	if bool(report.get("win", false)):
		var room := current_room()
		if room_type == "elite":
			elites_defeated += 1
		if floor >= 4:
			outer_god_cleared = true
			var og_list: Array = meta.get("outer_gods_defeated", [])
			if not og_list.has(outer_god_id):
				og_list.append(outer_god_id)
				meta["outer_gods_defeated"] = og_list
		var raw_scrap := 1
		if room_type == "boss":
			raw_scrap = 6 if floor >= 3 else 4
		elif room_type == "elite":
			raw_scrap = 2
		raw_scrap += mini(int(report.get("scrap_earned", 0)), 1)
		if bool(current_enemy().get("is_aberration", false)) and rng.randf() < 0.50:
			raw_scrap += 1
		scrap_notice = _award_scrap(raw_scrap)
		coins_notice = int(room.get("coins", 15)) + (12 if room_type == "elite" else 0) + int(report.get("coins_earned", 0))
		if bool(current_enemy().get("is_aberration", false)):
			coins_notice += 10
		coins += coins_notice
		if floor >= 4 or (floor == 3 and room_type == "boss"):
			if floor == 3:
				meta.runs_cleared = int(meta.get("runs_cleared", 0)) + 1
			phase = "clear"
		else:
			_setup_post_combat_rewards()
	else:
		scrap_notice = 0
		coins_notice = 0
		phase = "defeat"


func _award_scrap(raw_amount: int) -> int:
	if raw_amount <= 0:
		return 0
	var granted := raw_amount
	if fallen_god_mode:
		scrap_fraction_acc += float(raw_amount) * 0.30
		granted = int(floor(scrap_fraction_acc))
		scrap_fraction_acc -= float(granted)
	if granted > 0:
		meta.scrap = int(meta.get("scrap", 0)) + granted
	return granted


func can_enter_fallen_ending() -> bool:
	return fallen_god_mode and floor == 3 and stage == 10 and (phase == "prep" or phase == "clear")


func enter_fallen_god_ending() -> bool:
	if not can_enter_fallen_ending():
		return false
	fallen_ending = true
	outer_god_cleared = true
	scrap_notice = _award_scrap(5)
	meta.runs_cleared = int(meta.get("runs_cleared", 0)) + 1
	phase = "clear"
	return true


func confirm_prep() -> bool:
	if not can_confirm():
		return false
	_record_seen("enemies", current_enemy_id())
	entry_hp = hp
	var rng_fight := RandomNumberGenerator.new()
	rng_fight.seed = rng.randi()
	last_result = CombatSim.resolve(
		current_weapon(),
		chain_defs(),
		equipped_passive_defs(),
		bonus_damage(),
		current_enemy(),
		hp,
		max_hp(),
		rng_fight,
		db.fusions,
		_shot_context()
	)
	hp = int(last_result.player_hp)
	if bool(last_result.win):
		var room := current_room()
		if room_type == "elite":
			elites_defeated += 1
		if floor >= 4:
			outer_god_cleared = true
			var og_list: Array = meta.get("outer_gods_defeated", [])
			if not og_list.has(outer_god_id):
				og_list.append(outer_god_id)
				meta["outer_gods_defeated"] = og_list
		scrap_notice = 3 if room_type == "elite" else int(room.get("scrap", 1))
		coins_notice = int(room.get("coins", 15)) + (12 if room_type == "elite" else 0) + int(last_result.get("coins_on_kill", 0))
		if bool(current_enemy().get("is_aberration", false)):
			scrap_notice += 1
			coins_notice += 10
		meta.scrap = int(meta.get("scrap", 0)) + scrap_notice
		coins += coins_notice
		if floor >= 4 or (floor == 3 and room_type == "boss"):
			if floor == 3:
				meta.runs_cleared = int(meta.get("runs_cleared", 0)) + 1
			phase = "clear"
		else:
			_setup_post_combat_rewards()
	else:
		scrap_notice = 0
		coins_notice = 0
		phase = "defeat"
	return true


func _setup_post_combat_rewards() -> void:
	reward_queue.clear()
	link_choices = []
	passive_choices = []
	weapon_choices = []
	if room_type == "elite" or room_type == "boss":
		# 精英与Boss：连携三选一 + 被动三选一 + 独立武器掉落
		reward_queue = ["link", "passive", "weapon"]
	else:
		# 普通战斗房：仅连携三选一；在关键节点(如第3/7间或28%概率)额外追加独立武器掉落
		reward_queue = ["link"]
		if stage in [3, 7] or rng.randf() < 0.28:
			reward_queue.append("weapon")
	_advance_reward_queue()


func _advance_reward_queue() -> void:
	if reward_queue.is_empty():
		phase = "reward_next"
		return
	var next_step := str(reward_queue.pop_front())
	match next_step:
		"link":
			link_choices = _roll_links()
			_reset_reward_rerolls()
			phase = "reward_link"
		"passive":
			passive_choices = _roll_passives()
			_reset_reward_rerolls()
			phase = "reward_passive"
		"weapon":
			weapon_choices = _roll_weapons(2)
			if weapon_choices.is_empty():
				_advance_reward_queue()
			else:
				phase = "reward_weapon"


func pick_link(id: String) -> bool:
	if phase != "reward_link":
		return false
	if not _choice_has(link_choices, id):
		return false
	var uid := _add_link(id)
	_try_equip_link(uid)
	_advance_reward_queue()
	return true


func pick_passive(id: String) -> bool:
	if phase != "reward_passive":
		return false
	if not _choice_has(passive_choices, id):
		return false
	var uid := _add_passive(id)
	_try_equip_passive(uid)
	_advance_reward_queue()
	return true


func pick_weapon_offer(id: String) -> bool:
	if phase != "reward_weapon":
		return false
	if not _choice_has(weapon_choices, id):
		return false
	equip_new_weapon(id)
	weapon_choices = []
	_advance_reward_queue()
	return true


func skip_weapon_offer() -> bool:
	if phase != "reward_weapon":
		return false
	coins += 15
	coins_notice += 15
	weapon_choices = []
	_advance_reward_queue()
	return true


func next_stage() -> void:
	if phase != "reward_next":
		return
	if is_floor_end():
		if floor == 1:
			meta.runs_cleared = int(meta.get("runs_cleared", 0)) + 1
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
	var chosen := str(route_choices[index])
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


# === 休息房交互 ===
func rest_heal() -> String:
	if phase != "non_combat" or room_type != "rest" or rest_used:
		return "现在无法休息。"
	var heal := maxi(int(round(float(max_hp()) * 0.35)), 20)
	var before := hp
	hp = mini(max_hp(), hp + heal)
	rest_used = true
	rest_note = "在壁炉边合眼片刻，回复了 %d 点生命。" % (hp - before)
	return rest_note


func rest_forge_weapon() -> String:
	if phase != "non_combat" or room_type != "rest" or rest_used:
		return "现在无法锻整。"
	weapon_bonus_damage_by_id[weapon_id] = bonus_damage_for(weapon_id) + 2
	rest_used = true
	rest_note = "仔细打磨并校直了 %s，本武器基础伤害 +2。" % str(current_weapon().name)
	return rest_note


func rest_expand_slot() -> String:
	if phase != "non_combat" or room_type != "rest" or rest_used:
		return "现在无法扩槽。"
	if bool(current_weapon().get("slot_locked", false)):
		return "此武器因禁忌特效封死了卡口，无法扩槽。"
	if chain_slot_cap() >= 10:
		return "武器连携槽已达上限（10 格）。"
	var step := 2 if str(current_weapon().get("apparatus_type", "")) == "prism_box" and chain_slot_cap() <= 8 else 1
	weapon_bonus_slots_by_id[weapon_id] = bonus_slots_for(weapon_id) + step
	_normalize_chain()
	rest_used = true
	rest_note = "为 %s 凿开了新的连携卡口，槽位 +%d（当前 %d 格）。" % [str(current_weapon().name), step, chain_slot_cap()]
	return rest_note


func rest_tune_lantern() -> String:
	if phase != "non_combat" or room_type != "rest" or rest_used:
		return "现在无法校光调谐。"
	lantern_angle_bonus += 12.0
	lantern_range_bonus += 55.0
	aberration_gain_mul *= 0.90
	rest_used = true
	rest_note = "擦净提灯棱镜并配比镇静灯油：光锥张角 +12° · 射程 +55 · 畸变积攒 -10%。"
	return rest_note


func rest_salvage(kind: String, uid: String) -> String:
	if phase != "non_combat" or room_type != "rest":
		return ""
	if kind == "link" and not _find_link(uid).is_empty():
		_remove_link(uid)
	elif kind == "passive" and not _find_passive(uid).is_empty():
		_remove_passive(uid)
	else:
		return ""
	coins += 22
	meta.scrap = int(meta.get("scrap", 0)) + 1
	rest_note = "拆解了一件旧物，换得 +22 旧铜币与 +1 残屑。"
	return rest_note


func reward_room_min_rarity() -> String:
	if floor >= 3:
		return "purple"
	if floor == 2:
		return "blue"
	return "green"


func reward_room_coins() -> int:
	if floor >= 3:
		return 150
	if floor == 2:
		return 90
	return 45


func _generate_reward_drops() -> void:
	reward_drops.clear()
	var min_r := reward_room_min_rarity()
	var categories := ["weapon", "link", "passive", "coins"]
	# Shuffle categories and pick 2 distinct random drops
	for i in range(categories.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = categories[i]
		categories[i] = categories[j]
		categories[j] = tmp
	var picked_cats: Array = [categories[0], categories[1]]
	for cat in picked_cats:
		match str(cat):
			"weapon":
				var ws := _roll_weapons(1, min_r)
				if not ws.is_empty():
					reward_drops.append({"kind": "weapon", "item": ws[0], "coins": 0, "claimed": false})
				else:
					var ls_fb := _roll_links(min_r)
					if not ls_fb.is_empty():
						reward_drops.append({"kind": "link", "item": ls_fb[0], "coins": 0, "claimed": false})
			"link":
				var ls := _roll_links(min_r)
				if not ls.is_empty():
					reward_drops.append({"kind": "link", "item": ls[0], "coins": 0, "claimed": false})
			"passive":
				var ps := _roll_passives(min_r)
				if not ps.is_empty():
					reward_drops.append({"kind": "passive", "item": ps[0], "coins": 0, "claimed": false})
			"coins":
				var c_base := reward_room_coins()
				var c_amt := rng.randi_range(maxi(int(round(float(c_base) * 0.78)), 25), int(round(float(c_base) * 1.35)))
				reward_drops.append({"kind": "coins", "item": {}, "coins": c_amt, "claimed": false})


func claim_reward_drop(index: int, salvage_weapon := false) -> String:
	if phase != "non_combat" or room_type != "reward":
		return ""
	if index < 0 or index >= reward_drops.size():
		return ""
	var entry: Dictionary = reward_drops[index]
	if bool(entry.get("claimed", false)):
		return ""
	entry["claimed"] = true
	reward_drops[index] = entry
	var kind := str(entry.get("kind", ""))
	var item: Dictionary = entry.get("item", {})
	match kind:
		"weapon":
			if salvage_weapon:
				coins += 15
				reward_room_note = "将多余载匣折换为 +15 旧铜币。"
			else:
				equip_new_weapon(str(item.get("id", "")))
				reward_room_note = "已收下新载匣：%s（副载匣保留，可按 Q 切换）。" % str(item.get("name", ""))
		"link":
			_try_equip_link(_add_link(str(item.get("id", ""))))
			reward_room_note = "已拾取术式：%s。" % str(item.get("name", ""))
		"passive":
			var pid := str(item.get("id", ""))
			var p_uid := _add_passive(pid)
			if not _try_equip_passive(p_uid) and pid == "pas_outer_god_flesh":
				fallen_god_mode = true
			reward_room_note = "已拾取遗物：%s。" % str(item.get("name", ""))
		"coins":
			var amt := int(entry.get("coins", 0))
			coins += amt
			reward_room_note = "拾取秘宝铜币 +%d 枚。" % amt
	return reward_room_note


func claim_all_reward_drops() -> String:
	var count := 0
	for idx in reward_drops.size():
		if not bool((reward_drops[idx] as Dictionary).get("claimed", false)):
			claim_reward_drop(idx, false)
			count += 1
	if count > 0:
		reward_room_note = "已收下全部 %d 件祭坛战利品。" % count
	return reward_room_note


# === 奖励房交互 ===
func choose_reward_room_option(option: String) -> bool:
	if phase != "non_combat" or room_type != "reward" or reward_room_mode != "":
		return false
	var min_r := reward_room_min_rarity()
	match option:
		"weapon":
			reward_room_mode = "weapon"
			weapon_choices = _roll_weapons(2, min_r)
			return true
		"link":
			reward_room_mode = "link"
			link_choices = _roll_links(min_r)
			_reset_reward_rerolls()
			return true
		"passive":
			reward_room_mode = "passive"
			passive_choices = _roll_passives(min_r)
			_reset_reward_rerolls()
			return true
		"coins":
			reward_room_mode = "done"
			var gain := reward_room_coins()
			coins += gain
			reward_room_note = "撬开暗柜，搜出 +%d 枚旧铜币。" % gain
			return true
		"flesh_altar":
			if not reward_has_flesh_altar:
				return false
			reward_has_flesh_altar = false
			flesh_altar_appeared_this_run = true
			max_hp_penalty_ratio = clampf(max_hp_penalty_ratio + 0.15, 0.0, 0.75)
			hp = mini(hp, max_hp())
			reward_room_mode = "passive"
			passive_choices = []
			var lead_v := db.passive("pas_lead_seal_valve")
			var god_f := db.passive("pas_outer_god_flesh")
			var bile := db.passive("pas_whispering_bile")
			if not lead_v.is_empty():
				passive_choices.append(lead_v)
			if not god_f.is_empty():
				passive_choices.append(god_f)
			if not bile.is_empty():
				passive_choices.append(bile)
			if passive_choices.is_empty():
				passive_choices = _roll_passives("orange")
			reward_room_note = "你向墙缝中的肉块献出 15% 生命上限，深渊遗物正从裂缝渗出…"
			return true
	return false


func pick_room_reward(id: String) -> bool:
	if phase != "non_combat" or room_type != "reward":
		return false
	if reward_room_mode == "weapon":
		if not _choice_has(weapon_choices, id):
			return false
		equip_new_weapon(id)
		weapon_choices = []
		reward_room_mode = "done"
		reward_room_note = "已换上新武器：%s。" % str(current_weapon().name)
		return true
	elif reward_room_mode == "link":
		if not _choice_has(link_choices, id):
			return false
		_try_equip_link(_add_link(id))
		link_choices = []
		reward_room_mode = "done"
		reward_room_note = "已收下连携件。"
		return true
	elif reward_room_mode == "passive":
		if not _choice_has(passive_choices, id):
			return false
		var p_uid := _add_passive(id)
		if not _try_equip_passive(p_uid) and id == "pas_outer_god_flesh":
			fallen_god_mode = true
		passive_choices = []
		reward_room_mode = "done"
		reward_room_note = "已收下「外神之肉」：全身彻底异变，余下常规器物皆成虚无。" if id == "pas_outer_god_flesh" else "已收下被动遗物。"
		return true
	return false


# === 同阶三合一换高一阶新道具 ===
func next_rarity(r: String) -> String:
	var idx := LootSystem.rarity_index(r)
	if idx < 0 or idx >= LootSystem.RARITY_ORDER.size() - 1:
		return ""
	return str(LootSystem.RARITY_ORDER[idx + 1])


func equipped_link_uids() -> Dictionary:
	return _all_equipped_link_uids()


func _all_equipped_link_uids() -> Dictionary:
	var eq := {}
	for uid in chain:
		var s := str(uid)
		if s != "":
			eq[s] = true
	for cw in carried_weapons:
		var ch: Array = cw.get("chain", []) as Array
		for uid in ch:
			var s := str(uid)
			if s != "":
				eq[s] = true
	return eq


func synthesizable_groups(kind: String) -> Array:
	# 仅背包内未装在任何武器上的术式允许三合一，遗物与已装备术式禁止合成
	if kind != "link":
		return []
	var by_r := {}
	var eq_set := _all_equipped_link_uids()
	for entry in owned_links:
		var uid := str(entry.uid)
		if eq_set.has(uid):
			continue
		var def := db.link(str(entry.id))
		var r := str(def.get("rarity", "white"))
		if next_rarity(r) == "":
			continue
		if not by_r.has(r):
			by_r[r] = []
		var arr: Array = by_r[r]
		arr.append(uid)
		by_r[r] = arr
	var out: Array = []
	for r in LootSystem.RARITY_ORDER:
		if not by_r.has(r):
			continue
		var uids: Array = by_r[r]
		if uids.size() >= 3:
			out.append({
				"kind": "link",
				"rarity": r,
				"next_rarity": next_rarity(r),
				"count": uids.size(),
				"uids": uids,
			})
	return out


func synthesize_upgrade(kind: String, rarity: String) -> Dictionary:
	if kind != "link":
		return {"ok": false, "message": "遗物不可三合一，仅背包内的术式可以合成。"}
	if not can_edit_loadout():
		return {"ok": false, "message": "已战败不可合成。"}
	var nxt := next_rarity(rarity)
	if nxt == "":
		return {"ok": false, "message": "已达最高阶，无法继续合成。"}
	var target_group := {}
	for g in synthesizable_groups("link"):
		if str(g.get("rarity", "")) == rarity:
			target_group = g
			break
	if target_group.is_empty():
		return {"ok": false, "message": "背包内未装备的同品级术式不足 3 件。"}
	var uids: Array = target_group.get("uids", [])
	var consumed_ids := {}
	for i in 3:
		var u := str(uids[i])
		var ldef := _find_link(u)
		if not ldef.is_empty():
			consumed_ids[str(ldef.id)] = true
		_remove_link(u)
	var owned_set := _owned_id_set("link")
	var fresh_candidates: Array = []
	var all_candidates: Array = []
	for item in db.link_list:
		if str(item.get("rarity", "")) != nxt:
			continue
		var iid := str(item.get("id", ""))
		all_candidates.append(item)
		if not owned_set.has(iid) and not consumed_ids.has(iid):
			fresh_candidates.append(item)
	var pick_pool: Array = fresh_candidates if not fresh_candidates.is_empty() else all_candidates
	if pick_pool.is_empty():
		return {"ok": false, "message": "没有可用的高阶术式池。"}
	var picked: Dictionary = pick_pool[int(rng.randi_range(0, pick_pool.size() - 1))]
	_add_link(str(picked.id))
	return {
		"ok": true,
		"item": picked,
		"message": "三合一晋阶成功：获得 [%s] %s（已存入背包）" % [nxt, str(picked.get("name", ""))],
	}


# === 异界商店交互 ===
func _shop_discount_mul() -> float:
	var disc := _meta_sum_effect("shop_discount")
	for p in equipped_passive_defs():
		for eff in p.get("effects", []):
			if str(eff.get("type", "")) == "shop_discount":
				disc += float(eff.get("value", 0.0))
	return clampf(1.0 - disc, 0.55, 1.0)


func _generate_shop() -> void:
	shop_items.clear()
	shop_note = ""
	var d_mul := _shop_discount_mul()
	var w_pool := db.weights_for(floor, stage, "shop", equipped_passive_defs())
	var weapons := _roll_weapons(1, "green")
	for w in weapons:
		shop_items.append({
			"kind": "weapon",
			"item": w,
			"price": maxi(int(round(float(db.shop_price_for(w, true)) * d_mul)), 8),
			"sold": false,
		})
	var links := LootSystem.roll_item_offer(db.link_list, w_pool, rng, 2)
	for l in links:
		shop_items.append({
			"kind": "link",
			"item": l,
			"price": maxi(int(round(float(db.shop_price_for(l, false)) * d_mul)), 8),
			"sold": false,
		})
	var passives := LootSystem.roll_item_offer(_normal_passive_pool(), w_pool, rng, 2)
	for p in passives:
		shop_items.append({
			"kind": "passive",
			"item": p,
			"price": maxi(int(round(float(db.shop_price_for(p, false)) * d_mul)), 8),
			"sold": false,
		})
	var potion_price := int(db.balance.get("shop_prices", {}).get("potion", 22))
	shop_items.append({
		"kind": "potion",
		"item": {
			"id": "shop_potion",
			"name": "浑浊药水",
			"rarity": "green",
			"effect_text": "立刻回复 30% 最大生命",
		},
		"price": maxi(int(round(float(potion_price) * d_mul)), 8),
		"sold": false,
	})


func shop_buy(index: int) -> String:
	if phase != "non_combat" or room_type != "shop":
		return "不在商店中。"
	if index < 0 or index >= shop_items.size():
		return "商品不存在。"
	var entry: Dictionary = shop_items[index]
	if bool(entry.get("sold", false)):
		return "该商品已售出。"
	var price := int(entry.get("price", 999))
	if coins < price:
		return "旧铜币不足（需要 %d）。" % price
	var kind := str(entry.kind)
	var item: Dictionary = entry.item
	if kind == "link" and owned_links.size() >= int(db.balance.link_hold_cap):
		return "连携背包已满（%d/%d）。" % [owned_links.size(), int(db.balance.link_hold_cap)]
	if kind == "passive" and owned_passives.size() >= int(db.balance.passive_hold_cap):
		return "被动背包已满（%d/%d）。" % [owned_passives.size(), int(db.balance.passive_hold_cap)]
	coins -= price
	entry.sold = true
	shop_items[index] = entry
	match kind:
		"weapon":
			equip_new_weapon(str(item.id))
			shop_note = "买下并装备了 %s。" % str(item.name)
		"link":
			_try_equip_link(_add_link(str(item.id)))
			shop_note = "买下了连携件 %s。" % str(item.name)
		"passive":
			_try_equip_passive(_add_passive(str(item.id)))
			shop_note = "买下了被动 %s。" % str(item.name)
		"potion":
			var ratio := float(db.balance.get("shop_prices", {}).get("potion_heal_ratio", 0.30))
			var heal := maxi(int(round(float(max_hp()) * ratio)), 15)
			var before := hp
			hp = mini(max_hp(), hp + heal)
			shop_note = "饮下药水，回复 %d 点生命。" % (hp - before)
	return shop_note


func shop_refresh() -> String:
	if phase != "non_combat" or room_type != "shop":
		return ""
	if coins < shop_refresh_cost:
		return "旧铜币不足，无法刷新（需要 %d）。" % shop_refresh_cost
	coins -= shop_refresh_cost
	var step := int(db.balance.get("shop_prices", {}).get("refresh_step", 10))
	shop_refresh_cost += step
	_generate_shop()
	shop_note = "货架悄然置换了一批新货。"
	return shop_note


func shop_sell(kind: String, uid: String) -> String:
	if phase != "non_combat" or room_type != "shop":
		return ""
	var item := {}
	if kind == "link":
		item = db.link(_link_id(uid))
		if item.is_empty():
			return ""
		_remove_link(uid)
	elif kind == "passive":
		item = db.passive(_passive_id(uid))
		if item.is_empty():
			return ""
		_remove_passive(uid)
	else:
		return ""
	var gain := maxi(int(round(float(db.shop_price_for(item, false)) * 0.5)), 8)
	coins += gain
	shop_note = "典当了 %s，换得 +%d 旧铜币。" % [str(item.name), gain]
	return shop_note


func room_type_label(kind: String) -> String:
	match kind:
		"fight":
			return "战斗"
		"elite":
			return "精英"
		"rest":
			return "临时休息"
		"reward":
			return "奖励"
		"shop":
			return "异界商店"
		"boss":
			return "Boss"
	return kind


func _default_room_type(depth: int) -> String:
	var allowed := db.allowed_room_types(floor, depth)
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
	scrap_notice = 0
	coins_notice = 0
	rest_used = false
	rest_note = ""
	reward_room_mode = ""
	reward_room_note = ""
	reward_drops = []
	reward_has_flesh_altar = false
	link_choices = []
	passive_choices = []
	weapon_choices = []
	active_enemy_id = ""
	if kind == "fight":
		_roll_room_aberration()
	if kind == "reward":
		_generate_reward_drops()
		if not flesh_altar_appeared_this_run and rng.randf() < 0.10:
			reward_has_flesh_altar = true
			flesh_altar_appeared_this_run = true
	if kind == "shop":
		shop_refresh_cost = int(db.balance.get("shop_prices", {}).get("refresh_base", 15))
		_generate_shop()


func _roll_room_aberration() -> void:
	if room_type != "fight":
		return
	var base_id := _room_field_for_type("enemy_id")
	var abers := db.aberrations_for(base_id)
	if abers.is_empty():
		return
	var chance := 0.0
	if floor == 1 and stage >= 5:
		chance = 0.28
	elif floor == 2:
		chance = 0.42
	elif floor >= 3:
		chance = 0.55
	if chance > 0.0 and rng.randf() < chance:
		var pick: Dictionary = abers[int(rng.randi_range(0, abers.size() - 1))]
		active_enemy_id = str(pick.get("id", ""))


func _build_route_choices(depth: int) -> Array:
	var rule := db.route_rule(floor)
	var allowed: Array = []
	for kind in db.allowed_room_types(floor, depth):
		allowed.append(str(kind))
	var prev_type := str(path_types[-1]) if not path_types.is_empty() else ""
	var nc_cnt := path_types.count("reward") + path_types.count("shop") + path_types.count("rest")
	var nc_max := int(rule.get("non_combat_per_floor_max", 3))
	var no_consec_nc := bool(rule.get("no_consecutive_non_combat", true))
	var prev_was_nc := prev_type in ["reward", "shop", "rest"]

	if (bool(rule.get("no_consecutive_rest", false)) and prev_type == "rest") or (no_consec_nc and prev_was_nc):
		allowed.erase("rest")
	if no_consec_nc and prev_was_nc:
		allowed.erase("reward")
		allowed.erase("shop")
	if nc_cnt >= nc_max:
		allowed.erase("reward")
		allowed.erase("shop")
		allowed.erase("rest")

	if path_types.count("elite") >= int(rule.get("elite_per_path_max", 2)):
		allowed.erase("elite")
	if path_types.count("reward") >= int(rule.get("reward_per_path_max", 2)):
		allowed.erase("reward")
	if path_types.count("shop") >= int(rule.get("shop_per_path_max", 2)):
		allowed.erase("shop")
	if path_types.count("rest") >= int(rule.get("rest_per_path_max", 2)):
		allowed.erase("rest")

	if allowed.size() < 2:
		return []
	var choices: Array = []
	var pool := allowed.duplicate()
	# Always guarantee one fight door when available so combat rooms stay plentiful (5-6+/floor)
	if pool.has("fight"):
		choices.append("fight")
		pool.erase("fight")
	while choices.size() < 2 and not pool.is_empty():
		var index := rng.randi_range(0, pool.size() - 1)
		choices.append(pool[index])
		pool.remove_at(index)
	# Shuffle 2 doors visually so fight isn't always top/first door
	if choices.size() == 2 and rng.randi_range(0, 1) == 1:
		var tmp = choices[0]
		choices[0] = choices[1]
		choices[1] = tmp
	return choices


func link_name(uid: String) -> String:
	return str(db.link(_link_id(uid)).get("name", ""))


func passive_name(uid: String) -> String:
	return str(db.passive(_passive_id(uid)).get("name", ""))


func _owned_id_set(kind: String) -> Dictionary:
	var out := {}
	var src: Array = owned_links if kind == "link" else owned_passives
	for entry in src:
		out[str(entry.get("id", ""))] = true
	return out


func _roll_links(min_rarity_override := "") -> Array:
	var min_r := min_rarity_override if min_rarity_override != "" else db.min_rarity_for(floor, room_type)
	var weights: Dictionary = db.weights_for(floor, stage, room_type, equipped_passive_defs())
	var owned: Dictionary = _owned_id_set("link")
	var used: Dictionary = owned.duplicate()
	var picks: Array = []

	var mod_pool: Array = []
	var support_pool: Array = []
	for item in db.link_list:
		var d: Dictionary = item
		var kind := str(d.get("spell_kind", ""))
		if kind == "modifier":
			mod_pool.append(d)
			support_pool.append(d)
		elif kind == "trigger":
			support_pool.append(d)

	var first := LootSystem.roll_item_offer(mod_pool, weights, rng, 1, min_r, used)
	if first.is_empty() and not mod_pool.is_empty():
		first = LootSystem.roll_item_offer(mod_pool, weights, rng, 1, min_r, {})
	for p in first:
		var pd: Dictionary = p
		picks.append(pd)
		used[str(pd.get("id", ""))] = true

	var second := LootSystem.roll_item_offer(support_pool, weights, rng, 1, min_r, used)
	if second.is_empty() and not support_pool.is_empty():
		second = LootSystem.roll_item_offer(support_pool, weights, rng, 1, min_r, owned)
	for p in second:
		var pd: Dictionary = p
		var pid := str(pd.get("id", ""))
		if not _picks_has_id(picks, pid):
			picks.append(pd)
			used[pid] = true

	var rem := 3 - picks.size()
	if rem > 0:
		var third := LootSystem.roll_item_offer(db.link_list, weights, rng, rem, min_r, used)
		for p in third:
			var pd: Dictionary = p
			var pid := str(pd.get("id", ""))
			if not _picks_has_id(picks, pid):
				picks.append(pd)
				used[pid] = true
	if picks.size() < 3:
		var fill := LootSystem.roll_item_offer(db.link_list, weights, rng, 3 - picks.size(), min_r, {})
		for p in fill:
			var pd: Dictionary = p
			var pid := str(pd.get("id", ""))
			if not _picks_has_id(picks, pid):
				picks.append(pd)
				if picks.size() >= 3:
					break
	return picks


func _picks_has_id(picks: Array, pid: String) -> bool:
	for p in picks:
		if str((p as Dictionary).get("id", "")) == pid:
			return true
	return false


func _normal_passive_pool() -> Array:
	var out: Array = []
	for p in db.passive_list:
		if str((p as Dictionary).get("id", "")) != "pas_outer_god_flesh":
			out.append(p)
	return out


func max_reward_rerolls() -> int:
	var bonus := 0
	for p in equipped_passive_defs():
		for eff in p.get("effects", []):
			if str((eff as Dictionary).get("type", "")) == "reward_reroll_plus":
				bonus += int((eff as Dictionary).get("value", 1))
	return clampi(1 + bonus, 1, 3)


func reward_reroll_cost() -> int:
	return 8 + maxi(floor - 1, 0) * 6 + reward_rerolls_used * 6


func _reset_reward_rerolls() -> void:
	reward_rerolls_used = 0
	reward_rerolls_left = max_reward_rerolls()


func can_reroll_reward() -> bool:
	var in_offer := (phase == "reward_link" or phase == "reward_passive") or (phase == "non_combat" and room_type == "reward" and (reward_room_mode == "link" or reward_room_mode == "passive"))
	return in_offer and reward_rerolls_left > 0 and coins >= reward_reroll_cost()


func reroll_current_reward() -> Dictionary:
	if not can_reroll_reward():
		return {"ok": false, "message": "旧铜币不足或刷新次数已耗尽。"}
	var cost := reward_reroll_cost()
	coins -= cost
	reward_rerolls_left -= 1
	reward_rerolls_used += 1
	var is_passive := (phase == "reward_passive") or (phase == "non_combat" and reward_room_mode == "passive")
	var min_r := reward_room_min_rarity() if phase == "non_combat" else db.min_rarity_for(floor, room_type)
	var old_set := {}
	for it in (passive_choices if is_passive else link_choices):
		old_set[str((it as Dictionary).get("id", ""))] = true
	if is_passive:
		var cand := LootSystem.roll_item_offer(_normal_passive_pool(), db.weights_for(floor, stage, room_type, equipped_passive_defs()), rng, 3, min_r, old_set)
		if cand.size() < 3:
			cand = _roll_passives(min_r)
		passive_choices = cand
	else:
		var cand_l := LootSystem.roll_item_offer(db.link_list, db.weights_for(floor, stage, room_type, equipped_passive_defs()), rng, 3, min_r, old_set)
		if cand_l.size() < 3:
			cand_l = _roll_links(min_r)
		link_choices = cand_l
	return {"ok": true, "cost": cost, "left": reward_rerolls_left, "message": "花费 %d 铜币重抽三选一。" % cost}


func _roll_passives(min_rarity_override := "") -> Array:
	var min_r := min_rarity_override if min_rarity_override != "" else db.min_rarity_for(floor, room_type)
	return LootSystem.roll_item_offer(
		_normal_passive_pool(),
		db.weights_for(floor, stage, room_type, equipped_passive_defs()),
		rng,
		3,
		min_r,
		_owned_id_set("passive")
	)


func _roll_weapons(count: int, min_rarity_override := "") -> Array:
	var min_r := min_rarity_override if min_rarity_override != "" else db.min_rarity_for(floor, room_type)
	if min_r == "white":
		min_r = "green" if (stage >= 4 or floor >= 2) else "white"
	return LootSystem.roll_weapon_offer(
		db.weapon_list,
		weapon_id,
		db.weights_for(floor, stage, room_type, equipped_passive_defs()),
		build_profile(),
		rng,
		count,
		min_r
	)


func _choice_has(choices: Array, id: String) -> bool:
	for item in choices:
		if str(item.get("id", "")) == id:
			return true
	return false


func _add_link(id: String) -> String:
	var uid := _next_uid()
	owned_links.append({"uid": uid, "id": id})
	_record_seen("links", id)
	return uid


func _add_passive(id: String) -> String:
	var uid := _next_uid()
	owned_passives.append({"uid": uid, "id": id})
	_record_seen("passives", id)
	return uid


func _try_equip_link(uid: String) -> void:
	if chain.has(uid):
		return
	_normalize_chain()
	for i in chain.size():
		if str(chain[i]) == "":
			chain[i] = uid
			return


func _try_equip_passive(uid: String) -> bool:
	if equipped_passives.has(uid):
		return false
	return _equip_passive_new(uid)


func _equip_passive_new(uid: String) -> bool:
	var before := max_hp()
	equipped_passives.append(uid)
	var pdef := db.passive(_passive_id(uid))
	for eff in pdef.get("effects", []):
		if str(eff.get("type", "")) == "outer_god_ascension":
			fallen_god_mode = true
	var after := max_hp()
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
	for i in chain.size():
		if str(chain[i]) == uid:
			chain[i] = ""
	for cw in carried_weapons:
		var ch: Array = cw.get("chain", []) as Array
		for j in ch.size():
			if str(ch[j]) == uid:
				ch[j] = ""


func prepare_room_clear_doors() -> Array:
	var doors: Array = []
	if fallen_god_mode and floor == 3 and stage == 10:
		doors.append({
			"kind": "fallen_ending",
			"room_type": "fallen",
			"label": "回归神的怀抱",
			"sub": "外神终局",
			"color": "d475ff",
			"route_index": -1,
		})
		return doors
	if floor >= 4:
		doors.append({
			"kind": "victory",
			"room_type": "clear",
			"label": "凯旋撤离深廊",
			"sub": "通关结算",
			"color": "f2d08b",
			"route_index": -1,
		})
		return doors
	if is_floor_end():
		if floor < 3:
			doors.append({
				"kind": "floor_next",
				"room_type": "floor_next",
				"label": "深入第 %d 层" % (floor + 1),
				"sub": "下层通道",
				"color": "f2d08b",
				"route_index": -1,
			})
		else:
			if can_enter_outer_god():
				doors.append({
					"kind": "outer_god",
					"room_type": "boss",
					"label": "迈入外神门外",
					"sub": "终局隐藏战",
					"color": "ff4f5e",
					"route_index": -1,
				})
			doors.append({
				"kind": "victory",
				"room_type": "clear",
				"label": "携战利品撤离",
				"sub": "通关结算",
				"color": "f2d08b",
				"route_index": -1,
			})
		return doors

	if not db.route_rule(floor).is_empty() and stage + 1 < db.floor_stage_count(floor):
		if route_choices.size() < 2:
			route_choices = _build_route_choices(stage + 1)
		if route_choices.size() >= 2:
			for idx in route_choices.size():
				var rtype := str(route_choices[idx])
				doors.append({
					"kind": "route",
					"room_type": rtype,
					"label": room_type_label(rtype),
					"sub": _door_sub_hint(rtype),
					"color": _door_color_hex(rtype),
					"route_index": idx,
				})
			return doors

	var nxt_type := _default_room_type(stage + 1)
	doors.append({
		"kind": "default_next",
		"room_type": nxt_type,
		"label": room_type_label(nxt_type),
		"sub": _door_sub_hint(nxt_type),
		"color": _door_color_hex(nxt_type),
		"route_index": -1,
	})
	return doors


func _door_sub_hint(rtype: String) -> String:
	match rtype:
		"fight":
			return "前方遭遇"
		"elite":
			return "高阶异物"
		"rest":
			return "恢复与锻造"
		"reward":
			return "秘宝祭坛"
		"shop":
			return "铜币交易"
		"boss":
			return "层主镇守"
	return "继续深入"


func _door_color_hex(rtype: String) -> String:
	match rtype:
		"fight":
			return "e8836b"
		"elite":
			return "c384ff"
		"rest":
			return "68cc7d"
		"reward":
			return "f2d08b"
		"shop":
			return "5ea8ff"
		"boss":
			return "ff4f5e"
	return "d8d2c5"


func enter_door_from_arena(door_info: Dictionary) -> String:
	var kind := str(door_info.get("kind", ""))
	if kind == "fallen_ending":
		phase = "clear"
		enter_fallen_god_ending()
		return "result_clear"
	if kind == "victory":
		phase = "clear"
		return "result_clear"
	if kind == "floor_next":
		phase = "clear"
		if enter_next_floor():
			enter_action_battle()
			return "arena"
		return "result_clear"
	if kind == "outer_god":
		phase = "clear"
		if enter_outer_god():
			enter_action_battle()
			return "arena"
		return "result_clear"
	if kind == "route":
		phase = "route_choice"
		var ridx := int(door_info.get("route_index", 0))
		if choose_route(ridx):
			if is_combat_room():
				enter_action_battle()
				return "arena"
			return "non_combat"
	# default_next fallback
	phase = "reward_next"
	stage += 1
	_enter_room(_default_room_type(stage))
	if is_combat_room():
		enter_action_battle()
		return "arena"
	return "non_combat"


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
	var count := 0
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
	var uid := "u%d" % uid_seq
	uid_seq += 1
	return uid


func to_save_dict() -> Dictionary:
	if active_weapon_index >= 0 and active_weapon_index < carried_weapons.size():
		carried_weapons[active_weapon_index]["chain"] = chain.duplicate()
	var cw_out: Array = []
	for w in carried_weapons:
		var wd: Dictionary = w
		cw_out.append({
			"id": str(wd.get("id", "")),
			"chain": (wd.get("chain", []) as Array).duplicate(),
		})
	var drops_out: Array = []
	for dr in reward_drops:
		var dd: Dictionary = dr
		var it: Dictionary = dd.get("item", {})
		drops_out.append({
			"kind": str(dd.get("kind", "coins")),
			"item_id": str(it.get("id", "")),
			"coins": int(dd.get("coins", 0)),
			"claimed": bool(dd.get("claimed", false)),
		})
	var shop_out: Array = []
	for sh in shop_items:
		var sd: Dictionary = sh
		var it: Dictionary = sd.get("item", {})
		shop_out.append({
			"kind": str(sd.get("kind", "")),
			"item_id": str(it.get("id", "")),
			"price": int(sd.get("price", 0)),
			"sold": bool(sd.get("sold", false)),
		})
	return {
		"version": 1,
		"floor": floor,
		"stage": stage,
		"room_type": room_type,
		"phase": phase,
		"hp": hp,
		"coins": coins,
		"weapon_id": weapon_id,
		"active_weapon_index": active_weapon_index,
		"carried_weapons": cw_out,
		"weapon_bonus_damage_by_id": weapon_bonus_damage_by_id.duplicate(true),
		"weapon_bonus_slots_by_id": weapon_bonus_slots_by_id.duplicate(true),
		"owned_links": owned_links.duplicate(true),
		"owned_passives": owned_passives.duplicate(true),
		"equipped_passives": equipped_passives.duplicate(),
		"notes_healed": notes_healed.duplicate(true),
		"route_choices": route_choices.duplicate(),
		"path_types": path_types.duplicate(),
		"reward_queue": reward_queue.duplicate(),
		"link_choice_ids": _extract_ids(link_choices),
		"passive_choice_ids": _extract_ids(passive_choices),
		"weapon_choice_ids": _extract_ids(weapon_choices),
		"reward_rerolls_left": reward_rerolls_left,
		"reward_rerolls_used": reward_rerolls_used,
		"entry_hp": entry_hp,
		"uid_seq": uid_seq,
		"rest_used": rest_used,
		"rest_note": rest_note,
		"reward_room_mode": reward_room_mode,
		"reward_room_note": reward_room_note,
		"reward_drops": drops_out,
		"flesh_altar_appeared_this_run": flesh_altar_appeared_this_run,
		"reward_has_flesh_altar": reward_has_flesh_altar,
		"shop_items": shop_out,
		"shop_refresh_cost": shop_refresh_cost,
		"shop_note": shop_note,
		"elites_defeated": elites_defeated,
		"outer_god_id": outer_god_id,
		"outer_god_cleared": outer_god_cleared,
		"active_enemy_id": active_enemy_id,
		"sanity_eyes": sanity_eyes,
		"overdrive_100_count": overdrive_100_count,
		"max_hp_penalty_ratio": max_hp_penalty_ratio,
		"lantern_angle_bonus": lantern_angle_bonus,
		"lantern_range_bonus": lantern_range_bonus,
		"aberration_gain_mul": aberration_gain_mul,
		"fallen_god_mode": fallen_god_mode,
		"fallen_ending": fallen_ending,
		"scrap_fraction_acc": scrap_fraction_acc,
		"summary_weapon_name": str(current_weapon().get("name", "")),
	}


func from_save_dict(d: Dictionary, content: Content, meta_dict: Dictionary) -> bool:
	if d.is_empty() or content == null:
		return false
	db = content
	meta = meta_dict
	rng.randomize()
	floor = clampi(int(d.get("floor", 1)), 1, 4)
	stage = maxi(int(d.get("stage", 1)), 1)
	room_type = str(d.get("room_type", "fight"))
	phase = str(d.get("phase", "prep"))
	weapon_id = str(d.get("weapon_id", "weapon_revolver_old"))
	if not db.weapons.has(weapon_id):
		return false
	weapon_bonus_damage_by_id = (d.get("weapon_bonus_damage_by_id", {}) as Dictionary).duplicate(true)
	weapon_bonus_slots_by_id = (d.get("weapon_bonus_slots_by_id", {}) as Dictionary).duplicate(true)
	owned_links = (d.get("owned_links", []) as Array).duplicate(true)
	owned_passives = (d.get("owned_passives", []) as Array).duplicate(true)
	equipped_passives = []
	for uid in d.get("equipped_passives", []):
		equipped_passives.append(str(uid))
	carried_weapons = []
	for cw in d.get("carried_weapons", []):
		var cd: Dictionary = cw
		var c_arr: Array = []
		for u in cd.get("chain", []):
			c_arr.append(str(u))
		carried_weapons.append({"id": str(cd.get("id", weapon_id)), "chain": c_arr})
	active_weapon_index = clampi(int(d.get("active_weapon_index", 0)), 0, maxi(carried_weapons.size() - 1, 0))
	if not carried_weapons.is_empty():
		weapon_id = str(carried_weapons[active_weapon_index].get("id", weapon_id))
		chain = carried_weapons[active_weapon_index].get("chain", []) as Array
	else:
		chain = []
		_normalize_chain()
		carried_weapons.append({"id": weapon_id, "chain": chain})
	notes_healed = (d.get("notes_healed", {}) as Dictionary).duplicate(true)
	route_choices = _str_arr(d.get("route_choices", []))
	path_types = _str_arr(d.get("path_types", []))
	reward_queue = _str_arr(d.get("reward_queue", []))
	link_choices = _restore_items("link", d.get("link_choice_ids", []))
	passive_choices = _restore_items("passive", d.get("passive_choice_ids", []))
	weapon_choices = _restore_items("weapon", d.get("weapon_choice_ids", []))
	reward_rerolls_left = int(d.get("reward_rerolls_left", 1))
	reward_rerolls_used = int(d.get("reward_rerolls_used", 0))
	hp = int(d.get("hp", 100))
	coins = int(d.get("coins", 15))
	entry_hp = int(d.get("entry_hp", hp))
	uid_seq = maxi(int(d.get("uid_seq", 1)), 1)
	rest_used = bool(d.get("rest_used", false))
	rest_note = str(d.get("rest_note", ""))
	reward_room_mode = str(d.get("reward_room_mode", ""))
	reward_room_note = str(d.get("reward_room_note", ""))
	flesh_altar_appeared_this_run = bool(d.get("flesh_altar_appeared_this_run", false))
	reward_has_flesh_altar = bool(d.get("reward_has_flesh_altar", false))
	shop_refresh_cost = int(d.get("shop_refresh_cost", 15))
	shop_note = str(d.get("shop_note", ""))
	elites_defeated = int(d.get("elites_defeated", 0))
	outer_god_id = str(d.get("outer_god_id", ""))
	outer_god_cleared = bool(d.get("outer_god_cleared", false))
	active_enemy_id = str(d.get("active_enemy_id", ""))
	sanity_eyes = clampi(int(d.get("sanity_eyes", 3)), 0, 3)
	overdrive_100_count = maxi(int(d.get("overdrive_100_count", 0)), 0)
	max_hp_penalty_ratio = clampf(float(d.get("max_hp_penalty_ratio", 0.0)), 0.0, 0.75)
	lantern_angle_bonus = float(d.get("lantern_angle_bonus", 0.0))
	lantern_range_bonus = float(d.get("lantern_range_bonus", 0.0))
	aberration_gain_mul = float(d.get("aberration_gain_mul", 1.0))
	fallen_god_mode = bool(d.get("fallen_god_mode", false))
	fallen_ending = bool(d.get("fallen_ending", false))
	scrap_fraction_acc = float(d.get("scrap_fraction_acc", 0.0))
	reward_drops = []
	for dr in d.get("reward_drops", []):
		var dd: Dictionary = dr
		var dk := str(dd.get("kind", "coins"))
		var iid := str(dd.get("item_id", ""))
		var it := db.weapon(iid) if dk == "weapon" else (db.link(iid) if dk == "link" else (db.passive(iid) if dk == "passive" else {}))
		reward_drops.append({"kind": dk, "item": it, "coins": int(dd.get("coins", 0)), "claimed": bool(dd.get("claimed", false))})
	shop_items = []
	for sh in d.get("shop_items", []):
		var sd: Dictionary = sh
		var sk := str(sd.get("kind", ""))
		var sid := str(sd.get("item_id", ""))
		var sit := {}
		if sk == "weapon":
			sit = db.weapon(sid)
		elif sk == "link":
			sit = db.link(sid)
		elif sk == "passive":
			sit = db.passive(sid)
		elif sk == "potion":
			sit = {"id": "shop_potion", "name": "浑浊药水", "rarity": "green", "effect_text": "立刻回复 30% 最大生命"}
		if not sit.is_empty():
			shop_items.append({"kind": sk, "item": sit, "price": int(sd.get("price", 15)), "sold": bool(sd.get("sold", false))})
	_normalize_chain()
	return true


func _extract_ids(arr: Array) -> Array:
	var out: Array = []
	for it in arr:
		if it is Dictionary:
			out.append(str((it as Dictionary).get("id", "")))
	return out


func _restore_items(kind: String, ids: Array) -> Array:
	var out: Array = []
	for raw in ids:
		var sid := str(raw)
		var it := db.weapon(sid) if kind == "weapon" else (db.link(sid) if kind == "link" else db.passive(sid))
		if not it.is_empty():
			out.append(it)
	return out


func _str_arr(raw: Array) -> Array:
	var out: Array = []
	for x in raw:
		out.append(str(x))
	return out
