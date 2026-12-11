class_name RunFlow
extends RefCounted

const MAX_CARRIED_WEAPONS := 5
const MAX_BAG_LINKS := 10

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
var weapon_forge_bonus_by_id: Dictionary = {}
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
var shop_refresh_cost := 20
var shop_note := ""
var forge_reforges_left := 7
var forge_sacrifices_left := 2
var forge_note := ""
var last_auto_merges: Array = []
var elites_defeated := 0
var outer_god_id := ""
var outer_god_cleared := false
var active_enemy_id := ""
var sanity_eyes := 3
var overdrive_100_count := 0
var max_hp_penalty_ratio := 0.0
var lantern_angle_bonus := 0.0
var lantern_range_bonus := 0.0
var light_zone_radius_bonus := 0.0
var light_zone_duration_bonus := 0.0
var aberration_gain_mul := 1.0
var fallen_god_mode := false
var fallen_ending := false
var overdrive_note := ""
var scrap_fraction_acc := 0.0
var origin_id := "origin_innsmouth_detective"
var run_cooldown_mul := 1.0
var floor_lantern_vision := false
var floor_exposed_bonus := 0.0
var floor_bell_armor_bonus := 0
var floor_enemy_hp_mul := 1.0
var next_combat_aberration_offset := 0.0
var next_combat_extra_aberrations := 0
var pending_event_ambush := false
var pending_event_ambush_reward := false
var current_event_id := ""
var event_resolved := false
var event_note := ""
var seen_event_ids: Array = []


func setup(content: Content, meta_dict: Dictionary, seed: int = -1, start_stash: Dictionary = {}) -> void:
	db = content
	meta = meta_dict
	if seed >= 0:
		rng.seed = seed
	else:
		rng.randomize()
	origin_id = str(meta.get("origin_id", ""))
	if origin_id != "" and db.origin(origin_id).is_empty():
		origin_id = ""
	weapon_id = str(meta.get("weapon_id", db.balance.get("default_weapon_id", "weapon_revolver_old")))
	if not db.weapons.has(weapon_id):
		weapon_id = "weapon_revolver_old"
	weapon_bonus_damage_by_id.clear()
	weapon_forge_bonus_by_id.clear()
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
	forge_reforges_left = int(db.balance.get("forge_max_reforges", 7))
	forge_sacrifices_left = int(db.balance.get("forge_max_sacrifices", 2))
	forge_note = ""
	last_auto_merges = []
	elites_defeated = 0
	outer_god_id = ""
	outer_god_cleared = false
	active_enemy_id = ""
	sanity_eyes = 3
	overdrive_100_count = 0
	max_hp_penalty_ratio = 0.0
	lantern_angle_bonus = 0.0
	lantern_range_bonus = 0.0
	light_zone_radius_bonus = 0.0
	light_zone_duration_bonus = 0.0
	aberration_gain_mul = 1.0
	fallen_god_mode = false
	fallen_ending = false
	overdrive_note = ""
	scrap_fraction_acc = 0.0
	run_cooldown_mul = 1.0
	floor_lantern_vision = false
	floor_exposed_bonus = 0.0
	floor_bell_armor_bonus = 0
	floor_enemy_hp_mul = 1.0
	next_combat_aberration_offset = 0.0
	next_combat_extra_aberrations = 0
	pending_event_ambush = false
	pending_event_ambush_reward = false
	current_event_id = ""
	event_resolved = false
	event_note = ""
	seen_event_ids.clear()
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
		"origin_id": origin_id,
		"origin_no_summon_hp_penalty": origin_id == "origin_arkham_escapee",
		"event_cooldown_mul": run_cooldown_mul,
		"event_exposed_bonus": floor_exposed_bonus,
		"event_lantern_vision": floor_lantern_vision,
		"light_zone_radius_bonus": light_zone_radius_bonus + _meta_sum_effect("light_zone_radius") + (0.45 if floor_lantern_vision else 0.0),
		"light_zone_duration_bonus": light_zone_duration_bonus + _meta_sum_effect("light_zone_duration"),
		"aberration_gain_mul": aberration_gain_mul * _meta_mul_effect("aberration_gain_mul"),
		"meta_crit_bonus": _meta_sum_effect("crit_chance"),
		"meta_crit_mult_bonus": _meta_sum_effect("crit_mult"),
		"meta_start_armor": int(round(_meta_sum_effect("start_armor"))),
		"meta_dash_cd_mul": _meta_mul_effect("dash_cd_mul"),
		"meta_exposed_bonus": _meta_sum_effect("exposed_bonus"),
		"meta_vent_mul": _meta_mul_effect("vent_speed_mul"),
		"weapon_forge_bonus_lvl": weapon_forge_bonus_lvl_for(weapon_id),
	}


func bonus_damage_for(_wid: String) -> int:
	return 0


func weapon_forge_bonus_lvl_for(wid: String) -> int:
	return int(weapon_forge_bonus_by_id.get(wid, 0))


func bonus_slots_for(wid: String) -> int:
	return int(weapon_bonus_slots_by_id.get(wid, 0))


func bonus_damage() -> int:
	return int(round(_meta_sum_effect("damage")))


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
	var has_starred_spell := false
	for raw_ol in owned_links:
		if int((raw_ol as Dictionary).get("star", 1)) >= 2:
			has_starred_spell = true
			break
	var has_elites := elites_defeated >= 2
	var unlocked := has_red or has_starred_spell or has_elites
	var reasons: Array = []
	if has_red:
		reasons.append("已执不可名状（红阶）器物")
	if has_starred_spell:
		reasons.append("已淬炼出高星（2★/3★）进阶术式")
	if has_elites:
		reasons.append("本局已击败 %d 位精英" % elites_defeated)
	var hint := "满足以下任一条件即可解锁终局外神战：① 持有红阶器物 ② 合成任意 2★/3★ 术式 ③ 击败≥2个精英"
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
	var max_h := max_hp()
	var heal_ratio := 0.0
	for p in equipped_passive_defs():
		for eff in (p as Dictionary).get("effects", []):
			if str((eff as Dictionary).get("type", "")) == "new_floor_heal_ratio":
				heal_ratio += float((eff as Dictionary).get("value", 0.0))
	if heal_ratio > 0.0 and hp < max_h:
		hp = mini(hp + maxi(int(round(float(max_h) * heal_ratio)), 1), max_h)
	else:
		hp = mini(hp, max_h)
	room_type = _default_room_type(1)
	route_choices = []
	path_types = [room_type]
	active_enemy_id = ""
	floor_lantern_vision = false
	floor_exposed_bonus = 0.0
	floor_bell_armor_bonus = 0
	floor_enemy_hp_mul = 1.0
	current_event_id = ""
	event_resolved = false
	event_note = ""
	pending_event_ambush = false
	pending_event_ambush_reward = false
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
			var d_copy := d.duplicate()
			d_copy["star"] = link_star(s)
			out.append(d_copy)
	return out


func chain_slot_defs() -> Array:
	var cap := chain_slot_cap()
	var out: Array = []
	for idx in cap:
		if idx < chain.size() and str(chain[idx]) != "":
			var uid := str(chain[idx])
			var d := db.link(_link_id(uid))
			if d.is_empty():
				out.append({})
			else:
				var d_copy := d.duplicate()
				d_copy["star"] = link_star(uid)
				out.append(d_copy)
		else:
			out.append({})
	return out


func weapon_chain_slot_defs(w_idx: int) -> Array:
	if w_idx < 0 or w_idx >= carried_weapons.size():
		return []
	if w_idx == active_weapon_index:
		return chain_slot_defs()
	var wd: Dictionary = carried_weapons[w_idx]
	var wid := str(wd.get("id", ""))
	var w := db.weapon(wid)
	var cap := clampi(int(w.get("link_slots", 4)) + (0 if bool(w.get("slot_locked", false)) else bonus_slots_for(wid)), 4, 10)
	var ch: Array = wd.get("chain", []) as Array
	var out: Array = []
	for idx in cap:
		if idx < ch.size() and str(ch[idx]) != "":
			var uid := str(ch[idx])
			var d := db.link(_link_id(uid))
			if d.is_empty():
				out.append({})
			else:
				var d_copy := d.duplicate()
				d_copy["star"] = link_star(uid)
				out.append(d_copy)
		else:
			out.append({})
	return out


func link_star(uid: String) -> int:
	return clampi(int(_find_link(uid).get("star", 1)), 1, 3)


func star_suffix(star: int) -> String:
	if star == 2:
		return "+"
	if star >= 3:
		return "++"
	return ""


func bag_links() -> Array:
	var eq_set := _all_equipped_link_uids()
	var out: Array = []
	for raw_e in owned_links:
		var e: Dictionary = raw_e
		if not eq_set.has(str(e.get("uid", ""))):
			out.append(e)
	return out


func bag_link_count() -> int:
	return bag_links().size()


func bag_is_full() -> bool:
	return bag_link_count() >= MAX_BAG_LINKS


func _sync_active_chain() -> void:
	if active_weapon_index >= 0 and active_weapon_index < carried_weapons.size():
		carried_weapons[active_weapon_index]["chain"] = chain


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
			_sync_active_chain()
			return


func unequip_chain(index: int) -> bool:
	if not can_edit_loadout():
		return false
	if index < 0 or index >= chain.size():
		return false
	if str(chain[index]) == "":
		return false
	if bag_is_full():
		return false
	chain[index] = ""
	_sync_active_chain()
	return true


func move_chain(index: int, direction: int) -> void:
	if not can_edit_loadout():
		return
	var other := index + direction
	if index < 0 or other < 0 or index >= chain.size() or other >= chain.size():
		return
	var tmp = chain[index]
	chain[index] = chain[other]
	chain[other] = tmp
	_sync_active_chain()


func swap_chain_slots(a: int, b: int) -> void:
	if not can_edit_loadout():
		return
	if a < 0 or b < 0 or a >= chain.size() or b >= chain.size() or a == b:
		return
	var tmp = chain[a]
	chain[a] = chain[b]
	chain[b] = tmp
	_sync_active_chain()


func unequip_link_uid(uid: String) -> bool:
	if not can_edit_loadout():
		return false
	var idx := chain.find(uid)
	if idx >= 0:
		if bag_is_full():
			return false
		chain[idx] = ""
		_sync_active_chain()
		return true
	for w_idx in carried_weapons.size():
		var ch: Array = carried_weapons[w_idx].get("chain", []) as Array
		var si := ch.find(uid)
		if si >= 0:
			if bag_is_full():
				return false
			ch[si] = ""
			carried_weapons[w_idx]["chain"] = ch
			if w_idx == active_weapon_index:
				chain = ch
			return true
	return false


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
	# 若该术式原本装在另一把副载匣中，先从旧载匣换出/移出
	for w_idx in carried_weapons.size():
		if w_idx == active_weapon_index:
			continue
		var other_ch: Array = carried_weapons[w_idx].get("chain", []) as Array
		var oi := other_ch.find(uid)
		if oi >= 0:
			move_or_swap_link_between_weapons(w_idx, oi, active_weapon_index, slot_index)
			return
	chain[slot_index] = uid
	_sync_active_chain()


func move_or_swap_link_between_weapons(src_w: int, src_slot: int, dst_w: int, dst_slot: int) -> bool:
	if not can_edit_loadout():
		return false
	if src_w < 0 or src_w >= carried_weapons.size() or dst_w < 0 or dst_w >= carried_weapons.size():
		return false
	_sync_active_chain()
	var src_cap := _weapon_slot_cap_at(src_w)
	var dst_cap := _weapon_slot_cap_at(dst_w)
	if src_slot < 0 or src_slot >= src_cap or dst_slot < 0 or dst_slot >= dst_cap:
		return false
	if src_w == dst_w and src_slot == dst_slot:
		return false
	var src_ch: Array = carried_weapons[src_w].get("chain", []) as Array
	while src_ch.size() < src_cap:
		src_ch.append("")
	var dst_ch: Array = carried_weapons[dst_w].get("chain", []) as Array
	while dst_ch.size() < dst_cap:
		dst_ch.append("")
	var src_uid := str(src_ch[src_slot])
	var dst_uid := str(dst_ch[dst_slot])
	if src_uid == "" and dst_uid == "":
		return false
	if src_w == dst_w:
		src_ch[src_slot] = dst_uid
		src_ch[dst_slot] = src_uid
		carried_weapons[src_w]["chain"] = src_ch
	else:
		src_ch[src_slot] = dst_uid
		dst_ch[dst_slot] = src_uid
		carried_weapons[src_w]["chain"] = src_ch
		carried_weapons[dst_w]["chain"] = dst_ch
	if active_weapon_index >= 0 and active_weapon_index < carried_weapons.size():
		chain = carried_weapons[active_weapon_index].get("chain", []) as Array
		_normalize_chain()
		_sync_active_chain()
	return true


func _weapon_slot_cap_at(w_idx: int) -> int:
	if w_idx < 0 or w_idx >= carried_weapons.size():
		return 4
	var wid := str(carried_weapons[w_idx].get("id", ""))
	var w := db.weapon(wid)
	var base_slots := int(w.get("link_slots", 4))
	if bool(w.get("slot_locked", false)):
		return clampi(base_slots, 4, 10)
	return clampi(base_slots + bonus_slots_for(wid), 4, 10)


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


func discard_bag_link(uid: String) -> Dictionary:
	if not can_edit_loadout():
		return {"ok": false, "message": "当前状态不可操作。"}
	if _all_equipped_link_uids().has(uid):
		return {"ok": false, "message": "请先从载匣卸下后再丢弃。"}
	var entry := _find_link(uid)
	if entry.is_empty():
		return {"ok": false, "message": "术式不存在。"}
	var ldef := db.link(str(entry.get("id", "")))
	var lname := str(ldef.get("name", ""))
	_remove_link(uid)
	return {"ok": true, "message": "已丢弃术式：%s。" % lname}


func discard_carried_weapon(w_idx: int) -> Dictionary:
	if not can_edit_loadout():
		return {"ok": false, "message": "当前状态不可操作。"}
	if carried_weapons.size() <= 1:
		return {"ok": false, "message": "至少需保留 1 把随身载匣。"}
	if w_idx < 0 or w_idx >= carried_weapons.size():
		return {"ok": false, "message": "载匣索引无效。"}
	if w_idx == active_weapon_index:
		return {"ok": false, "message": "无法丢弃当前使用中的主载匣，请先切换至其他载匣。"}
	_sync_active_chain()
	var w_entry: Dictionary = carried_weapons[w_idx]
	var w_def := db.weapon(str(w_entry.get("id", "")))
	var ch: Array = w_entry.get("chain", []) as Array
	var slotted_count := 0
	for u in ch:
		if str(u) != "":
			slotted_count += 1
	if bag_link_count() + slotted_count > MAX_BAG_LINKS:
		var need := (bag_link_count() + slotted_count) - MAX_BAG_LINKS
		return {"ok": false, "message": "背包空间不足：请先清理至少 %d 格再丢弃此载匣。" % need}
	carried_weapons.remove_at(w_idx)
	if active_weapon_index > w_idx:
		active_weapon_index -= 1
	_sync_active_chain()
	return {"ok": true, "message": "已丢弃载匣 %s（其中 %d 枚术式已退回背包）。" % [str(w_def.get("name", "")), slotted_count]}


func discard_passive(uid: String) -> void:
	_remove_passive(uid)


func equip_new_weapon(new_id: String, replace_current := false, grant_starter := false, auto_switch := true) -> bool:
	if not db.weapons.has(new_id):
		return false
	if carried_weapons.is_empty():
		weapon_id = new_id
		_normalize_chain()
		if grant_starter:
			_apply_weapon_starter_spells(new_id, chain, false)
		carried_weapons.append({"id": new_id, "chain": chain})
		active_weapon_index = 0
		_record_seen("weapons", new_id)
		return true

	_sync_active_chain()

	if not replace_current and carried_weapons.size() < MAX_CARRIED_WEAPONS and new_id != weapon_id:
		var already_carried := false
		for cw_raw in carried_weapons:
			if str((cw_raw as Dictionary).get("id", "")) == new_id:
				already_carried = true
				break
		if not already_carried:
			_record_seen("weapons", new_id)
			var target_w := db.weapon(new_id)
			var cap := clampi(int(target_w.get("link_slots", 4)) + bonus_slots_for(new_id), 4, 10)
			var new_chain: Array = []
			for _i in cap:
				new_chain.append("")
			if grant_starter:
				_apply_weapon_starter_spells(new_id, new_chain, false)
			carried_weapons.append({"id": new_id, "chain": new_chain})
			if auto_switch:
				weapon_id = new_id
				active_weapon_index = carried_weapons.size() - 1
				chain = new_chain
			return true
		if not auto_switch:
			return false

	weapon_id = new_id
	_record_seen("weapons", new_id)
	var cap := chain_slot_cap()
	while chain.size() > cap:
		var popped := str(chain.pop_back())
		if popped != "" and bag_link_count() > MAX_BAG_LINKS:
			pass
	while chain.size() < cap:
		chain.append("")
	if active_weapon_index >= 0 and active_weapon_index < carried_weapons.size():
		carried_weapons[active_weapon_index] = {"id": new_id, "chain": chain}
	if grant_starter and equipped_link_count() == 0:
		_apply_weapon_starter_spells(new_id, chain, false)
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


func begin_event_ambush() -> bool:
	if not pending_event_ambush:
		return false
	phase = "prep"
	return enter_action_battle()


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
		if pending_event_ambush:
			pending_event_ambush = false
			if pending_event_ambush_reward:
				pending_event_ambush_reward = false
				var chest_msg := _grant_smuggler_legend_reward()
				if chest_msg != "":
					overdrive_note = chest_msg if overdrive_note == "" else (overdrive_note + "\n" + chest_msg)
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
				_reset_reward_rerolls()
				phase = "reward_weapon"


func pick_link(id: String) -> bool:
	if phase != "reward_link":
		return false
	if not _choice_has(link_choices, id):
		return false
	var chosen_star := 1
	for c in link_choices:
		if str((c as Dictionary).get("id", "")) == id:
			chosen_star = clampi(int((c as Dictionary).get("star", 1)), 1, 3)
			break
	var uid := _add_link(id, chosen_star)
	_try_equip_link(uid)
	auto_merge_links()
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
	weapon_forge_bonus_by_id[weapon_id] = weapon_forge_bonus_lvl_for(weapon_id) + 1
	rest_used = true
	rest_note = "校调并打磨了 %s 的激发机括：本载匣攻击冷却 -8%% · 暴击率 +4%%。" % str(current_weapon().name)
	return rest_note


func rest_expand_slot() -> String:
	if phase != "non_combat" or room_type != "rest" or rest_used:
		return "现在无法扩槽。"
	if bool(current_weapon().get("slot_locked", false)):
		return "此武器因禁忌特效封死了卡口，无法扩槽。"
	if chain_slot_cap() >= 10:
		return "武器连携槽已达上限（10 格）。"
	var step := 1
	weapon_bonus_slots_by_id[weapon_id] = bonus_slots_for(weapon_id) + step
	_normalize_chain()
	rest_used = true
	rest_note = "为 %s 凿开了新的连携卡口，槽位 +%d（当前 %d 格）。" % [str(current_weapon().name), step, chain_slot_cap()]
	return rest_note


func rest_tune_lantern() -> String:
	if phase != "non_combat" or room_type != "rest" or rest_used:
		return "现在无法灵光调谐。"
	light_zone_radius_bonus += 0.18
	light_zone_duration_bonus += 1.0
	aberration_gain_mul *= 0.90
	rest_used = true
	rest_note = "完成灵光调谐：法术光区半径 +18% · 光区残留 +1.0 秒 · 畸变积攒 -10%。"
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
			var c_star := clampi(int(item.get("star", 1)), 1, 3)
			_try_equip_link(_add_link(str(item.get("id", "")), c_star))
			var m_res := auto_merge_links()
			reward_room_note = "已拾取术式：%s%s。" % [str(item.get("name", "")), star_suffix(c_star)]
			if not m_res.is_empty():
				reward_room_note += " " + str((m_res[-1] as Dictionary).get("msg", ""))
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
		var chosen_star_r := 1
		for lc in link_choices:
			if str((lc as Dictionary).get("id", "")) == id:
				chosen_star_r = clampi(int((lc as Dictionary).get("star", 1)), 1, 3)
				break
		_try_equip_link(_add_link(id, chosen_star_r))
		auto_merge_links()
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


func synthesizable_groups(_kind: String) -> Array:
	# 背包内直合已取消；升星统一在「血肉熔炉」进行
	return []


func synthesize_upgrade(_kind: String, _rarity: String) -> Dictionary:
	return {"ok": false, "message": "已取消背包合成，请前往「血肉熔炉」进行同星升阶或重铸。"}


# === 血肉熔炉：三合一升星 + 固定铜币同阶重铸 ===
func _find_equipped_slot(uid: String) -> Dictionary:
	_sync_active_chain()
	for w_idx in carried_weapons.size():
		var ch: Array = carried_weapons[w_idx].get("chain", []) as Array
		for s_idx in ch.size():
			if str(ch[s_idx]) == uid:
				return {"w_idx": w_idx, "slot_idx": s_idx}
	return {}


func auto_merge_links() -> Array:
	var events: Array = []
	var safety := 0
	while safety < 16:
		safety += 1
		var by_key := {}
		for raw_e in owned_links:
			var e: Dictionary = raw_e
			var uid := str(e.get("uid", ""))
			var lid := str(e.get("id", ""))
			var star := clampi(int(e.get("star", 1)), 1, 3)
			if uid == "" or lid == "" or star >= 3:
				continue
			var k := "%s#%d" % [lid, star]
			if not by_key.has(k):
				by_key[k] = []
			(by_key[k] as Array).append(uid)
		var merged_one := false
		for k in by_key.keys():
			var uids: Array = by_key[k]
			if uids.size() < 3:
				continue
			var parts := str(k).split("#")
			var lid := parts[0]
			var star := int(parts[1])
			var scored: Array = []
			for u in uids:
				var loc := _find_equipped_slot(str(u))
				var prio := 2
				if not loc.is_empty():
					prio = 0 if int(loc.get("w_idx", -1)) == active_weapon_index else 1
				scored.append({"uid": str(u), "prio": prio})
			scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return int(a["prio"]) < int(b["prio"])
			)
			var keep_uid := str(scored[0]["uid"])
			_remove_link(str(scored[1]["uid"]))
			_remove_link(str(scored[2]["uid"]))
			for i in owned_links.size():
				if str(owned_links[i].get("uid", "")) == keep_uid:
					owned_links[i]["star"] = star + 1
					break
			_sync_active_chain()
			var ldef := db.link(lid)
			var msg := "✦ 随身自动升星：3× %s%s → %s%s（已自动清理背包空位）！" % [
				str(ldef.get("name", lid)),
				star_suffix(star),
				str(ldef.get("name", lid)),
				star_suffix(star + 1),
			]
			var ev := {"id": lid, "uid": keep_uid, "from_star": star, "to_star": star + 1, "msg": msg}
			events.append(ev)
			last_auto_merges.append(ev)
			merged_one = true
			break
		if not merged_one:
			break
	return events


func consume_auto_merge_notices() -> Array:
	if last_auto_merges.is_empty():
		return []
	var out := last_auto_merges.duplicate(true)
	last_auto_merges.clear()
	return out


func forge_upgradable_groups() -> Array:
	var by_key := {}
	for raw_e in owned_links:
		var e: Dictionary = raw_e
		var uid := str(e.get("uid", ""))
		var lid := str(e.get("id", ""))
		var star := clampi(int(e.get("star", 1)), 1, 3)
		if uid == "" or lid == "" or star >= 3:
			continue
		var k := "%s#%d" % [lid, star]
		if not by_key.has(k):
			by_key[k] = []
		(by_key[k] as Array).append(uid)
	var out: Array = []
	for k in by_key.keys():
		var uids: Array = by_key[k]
		if uids.size() < 3:
			continue
		var parts := str(k).split("#")
		var lid := parts[0]
		var star := int(parts[1])
		var ldef := db.link(lid)
		out.append({
			"id": lid,
			"name": str(ldef.get("name", lid)),
			"rarity": str(ldef.get("rarity", "white")),
			"star": star,
			"next_star": star + 1,
			"count": uids.size(),
			"uids": uids,
		})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra := LootSystem.rarity_index(str(a.get("rarity", "white")))
		var rb := LootSystem.rarity_index(str(b.get("rarity", "white")))
		if ra != rb:
			return ra > rb
		return int(a.get("star", 1)) > int(b.get("star", 1))
	)
	return out


func forge_upgrade_star(id: String, star: int) -> Dictionary:
	if phase != "non_combat" or room_type != "forge":
		return {"ok": false, "message": "只能在「血肉熔炉」中进行术式升星。"}
	if star < 1 or star >= 3:
		return {"ok": false, "message": "已达最高 3★，无法继续升星。"}
	var matching: Array = []
	for raw_e in owned_links:
		var e: Dictionary = raw_e
		if str(e.get("id", "")) == id and clampi(int(e.get("star", 1)), 1, 3) == star:
			matching.append(str(e.get("uid", "")))
	if matching.size() < 3:
		return {"ok": false, "message": "同名同星术式不足 3 件。"}
	# 优先保留在当前主武器或副武器槽位中的那一枚，多余 2 枚消耗并释放其槽位
	var scored: Array = []
	for u in matching:
		var loc := _find_equipped_slot(str(u))
		var prio := 2
		if not loc.is_empty():
			prio = 0 if int(loc.get("w_idx", -1)) == active_weapon_index else 1
		scored.append({"uid": str(u), "prio": prio})
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["prio"]) < int(b["prio"])
	)
	var keep_uid := str(scored[0]["uid"])
	var consume_uids := [str(scored[1]["uid"]), str(scored[2]["uid"])]
	for cu in consume_uids:
		_remove_link(cu)
	for i in owned_links.size():
		if str(owned_links[i].get("uid", "")) == keep_uid:
			owned_links[i]["star"] = star + 1
			break
	_sync_active_chain()
	var ldef := db.link(id)
	forge_note = "血肉融合完成：%s 升至 %d★（%s）！" % [str(ldef.get("name", "")), star + 1, star_suffix(star + 1)]
	return {"ok": true, "uid": keep_uid, "star": star + 1, "message": forge_note}


func forge_sacrifice_upgrade(target_uid: String, fodder1_uid: String, fodder2_uid: String) -> Dictionary:
	if phase != "non_combat" or room_type != "forge":
		return {"ok": false, "message": "只能在「血肉熔炉」中进行定向献祭升星。"}
	if forge_sacrifices_left <= 0:
		return {"ok": false, "message": "本座血肉熔炉定向献祭次数已耗尽（上限 %d 次）。" % int(db.balance.get("forge_max_sacrifices", 2))}
	if target_uid == "" or fodder1_uid == "" or fodder2_uid == "":
		return {"ok": false, "message": "请选择 1 枚目标术式与 2 枚献祭品术式。"}
	if target_uid == fodder1_uid or target_uid == fodder2_uid or fodder1_uid == fodder2_uid:
		return {"ok": false, "message": "目标与两枚献祭品必须为三枚不同的术式。"}
	var target := _find_link(target_uid)
	var f1 := _find_link(fodder1_uid)
	var f2 := _find_link(fodder2_uid)
	if target.is_empty() or f1.is_empty() or f2.is_empty():
		return {"ok": false, "message": "选中的术式不存在。"}
	var t_star := clampi(int(target.get("star", 1)), 1, 3)
	if t_star >= 3:
		return {"ok": false, "message": "目标术式已达最高 3★。"}
	var t_def := db.link(str(target.get("id", "")))
	var f1_def := db.link(str(f1.get("id", "")))
	var f2_def := db.link(str(f2.get("id", "")))
	var t_r := LootSystem.rarity_index(str(t_def.get("rarity", "white")))
	if LootSystem.rarity_index(str(f1_def.get("rarity", "white"))) < t_r or LootSystem.rarity_index(str(f2_def.get("rarity", "white"))) < t_r:
		return {"ok": false, "message": "献祭品品阶必须不低于目标术式（[%s]）。" % db.rarity_name(str(t_def.get("rarity", "white")))}
	_remove_link(fodder1_uid)
	_remove_link(fodder2_uid)
	for i in owned_links.size():
		if str(owned_links[i].get("uid", "")) == target_uid:
			owned_links[i]["star"] = t_star + 1
			break
	forge_sacrifices_left -= 1
	_sync_active_chain()
	auto_merge_links()
	forge_note = "定向献祭成功：吞噬 2 枚废品，[%s] %s 晋升至 %d★(%s)（余 %d 次）。" % [
		db.rarity_name(str(t_def.get("rarity", "white"))),
		str(t_def.get("name", "")),
		t_star + 1,
		star_suffix(t_star + 1),
		forge_sacrifices_left,
	]
	return {"ok": true, "uid": target_uid, "star": t_star + 1, "message": forge_note}


func forge_reforge_price_for(uid: String) -> int:
	var ldef := db.link(_link_id(uid))
	var r := str(ldef.get("rarity", "white"))
	var prices: Dictionary = db.balance.get("forge_reforge_prices", {"white": 10, "green": 16, "blue": 26, "purple": 40, "orange": 60, "red": 90})
	return int(prices.get(r, 16))


func forge_reforge_link(uid: String) -> Dictionary:
	if phase != "non_combat" or room_type != "forge":
		return {"ok": false, "message": "只能在「血肉熔炉」中进行重铸。"}
	if forge_reforges_left <= 0:
		return {"ok": false, "message": "本座血肉熔炉重铸次数已耗尽（上限 %d 次）。" % int(db.balance.get("forge_max_reforges", 7))}
	var entry := _find_link(uid)
	if entry.is_empty():
		return {"ok": false, "message": "术式不存在。"}
	var old_id := str(entry.get("id", ""))
	var star := clampi(int(entry.get("star", 1)), 1, 3)
	var old_def := db.link(old_id)
	var r := str(old_def.get("rarity", "white"))
	var price := forge_reforge_price_for(uid)
	if coins < price:
		return {"ok": false, "message": "旧铜币不足（需要 %d）。" % price}
	var cands: Array = []
	for item in db.link_list:
		var d: Dictionary = item
		if str(d.get("rarity", "")) == r and str(d.get("id", "")) != old_id:
			cands.append(d)
	if cands.is_empty():
		return {"ok": false, "message": "该品阶暂无其他可重铸的术式。"}
	var picked: Dictionary = cands[int(rng.randi_range(0, cands.size() - 1))]
	var new_id := str(picked.get("id", ""))
	coins -= price
	forge_reforges_left -= 1
	for i in owned_links.size():
		if str(owned_links[i].get("uid", "")) == uid:
			owned_links[i]["id"] = new_id
			break
	_record_seen("links", new_id)
	_sync_active_chain()
	auto_merge_links()
	forge_note = "消耗 %d 铜币将 [%s] %s%s 重铸为 %s%s（余 %d 次）。" % [
		price,
		db.rarity_name(r),
		str(old_def.get("name", "")),
		star_suffix(star),
		str(picked.get("name", "")),
		star_suffix(star),
		forge_reforges_left,
	]
	return {"ok": true, "uid": uid, "new_id": new_id, "star": star, "message": forge_note}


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
	var links := _roll_links_count(2, "")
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
	if kind == "link" and not _has_empty_active_slot() and bag_is_full():
		var cand_star := clampi(int(item.get("star", 1)), 1, 3)
		var same_cnt := 0
		for raw_ol in owned_links:
			if str((raw_ol as Dictionary).get("id", "")) == str(item.get("id", "")) and int((raw_ol as Dictionary).get("star", 1)) == cand_star:
				same_cnt += 1
		if same_cnt < 2:
			return "连携背包已满（%d/%d），请先丢弃或重铸。" % [bag_link_count(), MAX_BAG_LINKS]
	coins -= price
	entry.sold = true
	shop_items[index] = entry
	match kind:
		"weapon":
			equip_new_weapon(str(item.id))
			shop_note = "买下并装备了 %s。" % str(item.name)
		"link":
			var l_star := clampi(int(item.get("star", 1)), 1, 3)
			_try_equip_link(_add_link(str(item.id), l_star))
			var merges := auto_merge_links()
			shop_note = "买下了连携件 %s%s。" % [str(item.name), star_suffix(l_star)]
			if not merges.is_empty():
				shop_note += " " + str((merges[-1] as Dictionary).get("msg", ""))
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


func shop_sell(_kind: String, _uid: String) -> String:
	return "异界商店不再提供典当，请直接在背包丢弃或在血肉熔炉重铸。"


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
		"forge":
			return "血肉熔炉"
		"event":
			return "深廊奇遇"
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
	current_event_id = ""
	event_resolved = false
	event_note = ""
	pending_event_ambush = false
	pending_event_ambush_reward = false
	link_choices = []
	passive_choices = []
	weapon_choices = []
	active_enemy_id = ""
	if kind == "fight":
		_roll_room_aberration()
	if kind == "event":
		_pick_event_for_room()
	if kind == "reward":
		_generate_reward_drops()
		if not flesh_altar_appeared_this_run and rng.randf() < 0.10:
			reward_has_flesh_altar = true
			flesh_altar_appeared_this_run = true
	if kind == "shop":
		shop_refresh_cost = int(db.balance.get("shop_prices", {}).get("refresh_base", 20))
		_generate_shop()
	if kind == "forge":
		forge_reforges_left = int(db.balance.get("forge_max_reforges", 7))
		forge_sacrifices_left = int(db.balance.get("forge_max_sacrifices", 2))
		forge_note = "随身凑齐 3 张同名同星已自动升星；本熔炉可献祭 2 枚废品定向升星，或以固定铜币同阶重铸。"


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
	var nc_cnt := path_types.count("reward") + path_types.count("shop") + path_types.count("rest") + path_types.count("forge") + path_types.count("event")
	var nc_max := int(rule.get("non_combat_per_floor_max", 3))
	var no_consec_nc := bool(rule.get("no_consecutive_non_combat", true))
	var prev_was_nc := prev_type in ["reward", "shop", "rest", "forge", "event"]

	if (bool(rule.get("no_consecutive_rest", false)) and prev_type == "rest") or (no_consec_nc and prev_was_nc):
		allowed.erase("rest")
	if no_consec_nc and prev_was_nc:
		allowed.erase("reward")
		allowed.erase("shop")
		allowed.erase("forge")
		allowed.erase("event")
	if nc_cnt >= nc_max:
		allowed.erase("reward")
		allowed.erase("shop")
		allowed.erase("rest")
		allowed.erase("forge")
		allowed.erase("event")

	if path_types.count("elite") >= int(rule.get("elite_per_path_max", 2)):
		allowed.erase("elite")
	if path_types.count("reward") >= int(rule.get("reward_per_path_max", 2)):
		allowed.erase("reward")
	if path_types.count("shop") >= int(rule.get("shop_per_path_max", 2)):
		allowed.erase("shop")
	if path_types.count("rest") >= int(rule.get("rest_per_path_max", 2)):
		allowed.erase("rest")
	if path_types.count("forge") >= int(rule.get("forge_per_path_max", 1)):
		allowed.erase("forge")
	if path_types.count("event") >= int(rule.get("event_per_path_max", 2)):
		allowed.erase("event")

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


func _roll_link_star() -> int:
	var r := rng.randf()
	if floor >= 3:
		if room_type in ["elite", "boss"]:
			if r < 0.14:
				return 3
			if r < 0.72:
				return 2
			return 1
		if r < 0.08:
			return 3
		if r < 0.60:
			return 2
		return 1
	if floor == 2:
		var p2 := 0.44 if room_type in ["elite", "boss"] else 0.30
		return 2 if r < p2 else 1
	if room_type in ["elite", "boss"] and r < 0.16:
		return 2
	return 1


func _stamp_link_stars(raw_picks: Array) -> Array:
	var out: Array = []
	for p in raw_picks:
		var d: Dictionary = (p as Dictionary).duplicate()
		d["star"] = _roll_link_star()
		out.append(d)
	return out


func _roll_links(min_rarity_override := "") -> Array:
	return _roll_links_count(3, min_rarity_override)


func _roll_links_count(target_count: int, min_rarity_override := "", exclude_ids: Dictionary = {}) -> Array:
	var min_r := min_rarity_override if min_rarity_override != "" else db.min_rarity_for(floor, room_type)
	var weights: Dictionary = db.weights_for(floor, stage, room_type, equipped_passive_defs())
	var owned: Dictionary = _owned_id_set("link")
	var used: Dictionary = exclude_ids.duplicate()
	var picks: Array = []
	var dup_w := 3.2

	if target_count >= 3:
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

		var mod_avail: Array = []
		for m in mod_pool:
			if not used.has(str((m as Dictionary).get("id", ""))):
				mod_avail.append(m)
		var first := LootSystem.roll_item_offer(mod_avail if not mod_avail.is_empty() else mod_pool, weights, rng, 1, min_r, owned, dup_w)
		for p in first:
			var pd: Dictionary = p
			picks.append(pd)
			used[str(pd.get("id", ""))] = true

		var sup_avail: Array = []
		for s in support_pool:
			if not used.has(str((s as Dictionary).get("id", ""))):
				sup_avail.append(s)
		var second := LootSystem.roll_item_offer(sup_avail if not sup_avail.is_empty() else support_pool, weights, rng, 1, min_r, owned, dup_w)
		for p in second:
			var pd: Dictionary = p
			var pid := str(pd.get("id", ""))
			if not _picks_has_id(picks, pid):
				picks.append(pd)
				used[pid] = true

	var rem := target_count - picks.size()
	if rem > 0:
		var rest_pool: Array = []
		for item in db.link_list:
			if not used.has(str((item as Dictionary).get("id", ""))):
				rest_pool.append(item)
		var third := LootSystem.roll_item_offer(rest_pool if rest_pool.size() >= rem else db.link_list, weights, rng, rem, min_r, owned, dup_w)
		for p in third:
			var pd: Dictionary = p
			var pid := str(pd.get("id", ""))
			if not _picks_has_id(picks, pid):
				picks.append(pd)
				used[pid] = true
	if picks.size() < target_count:
		var fill := LootSystem.roll_item_offer(db.link_list, weights, rng, target_count - picks.size(), min_r, owned, 1.0)
		for p in fill:
			var pd: Dictionary = p
			var pid := str(pd.get("id", ""))
			if not _picks_has_id(picks, pid):
				picks.append(pd)
				if picks.size() >= target_count:
					break
	return _stamp_link_stars(picks)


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
	var in_offer := (phase in ["reward_link", "reward_passive", "reward_weapon"]) or (phase == "non_combat" and room_type == "reward" and reward_room_mode in ["link", "passive", "weapon"])
	return in_offer and reward_rerolls_left > 0 and coins >= reward_reroll_cost()


func reroll_current_reward() -> Dictionary:
	if not can_reroll_reward():
		return {"ok": false, "message": "旧铜币不足或刷新次数已耗尽。"}
	var cost := reward_reroll_cost()
	coins -= cost
	reward_rerolls_left -= 1
	reward_rerolls_used += 1
	var is_weapon := (phase == "reward_weapon") or (phase == "non_combat" and reward_room_mode == "weapon")
	var is_passive := (phase == "reward_passive") or (phase == "non_combat" and reward_room_mode == "passive")
	var min_r := reward_room_min_rarity() if phase == "non_combat" else db.min_rarity_for(floor, room_type)
	var old_set := {}
	var prev_arr: Array = weapon_choices if is_weapon else (passive_choices if is_passive else link_choices)
	for it in prev_arr:
		old_set[str((it as Dictionary).get("id", ""))] = true
	if is_weapon:
		var cand_w := _roll_weapons(2, min_r)
		if not cand_w.is_empty():
			weapon_choices = cand_w
		return {"ok": true, "cost": cost, "left": reward_rerolls_left, "message": "花费 %d 铜币更换了一批载匣。" % cost}
	elif is_passive:
		var cand := LootSystem.roll_item_offer(_normal_passive_pool(), db.weights_for(floor, stage, room_type, equipped_passive_defs()), rng, 3, min_r, old_set)
		if cand.size() < 3:
			cand = _roll_passives(min_r)
		passive_choices = cand
	else:
		var cand_l := _roll_links_count(3, min_r, old_set)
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


func _add_link(id: String, star := 1) -> String:
	var uid := _next_uid()
	owned_links.append({"uid": uid, "id": id, "star": clampi(star, 1, 3)})
	_record_seen("links", id)
	return uid


func _has_empty_active_slot() -> bool:
	_normalize_chain()
	return chain.has("")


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
			_sync_active_chain()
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
	_sync_active_chain()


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
		"forge":
			return "升星与重铸"
		"event":
			return "高风险奇遇"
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
		"forge":
			return "e86a82"
		"event":
			return "9c6eff"
		"boss":
			return "ff4f5e"
	return "d8d2c5"


# === 深廊奇遇事件房 ===
func current_event() -> Dictionary:
	return db.event_def(current_event_id)


func _pick_event_for_room() -> void:
	if db == null or db.event_list.is_empty():
		return
	var pool: Array = []
	for e in db.event_list:
		var eid := str((e as Dictionary).get("id", ""))
		if eid != "" and not seen_event_ids.has(eid):
			pool.append(e)
	if pool.is_empty():
		pool = db.event_list
	var picked: Dictionary = pool[rng.randi_range(0, pool.size() - 1)]
	current_event_id = str(picked.get("id", ""))
	if current_event_id != "" and not seen_event_ids.has(current_event_id):
		seen_event_ids.append(current_event_id)
	event_resolved = false
	event_note = ""


func _is_link_equipped_any_weapon(uid: String) -> bool:
	if chain.has(uid):
		return true
	for cw in carried_weapons:
		var c_arr: Array = (cw as Dictionary).get("chain", [])
		if c_arr.has(uid):
			return true
	return false


func _pick_random_link_by_rarities(rarities: Array) -> Dictionary:
	var pool: Array = []
	for item in db.link_list:
		var d: Dictionary = item
		if rarities.has(str(d.get("rarity", "white"))):
			pool.append(d)
	if pool.is_empty():
		pool = db.link_list
	if pool.is_empty():
		return {}
	return (pool[rng.randi_range(0, pool.size() - 1)] as Dictionary).duplicate()


func _pick_random_passive_by_rarities(rarities: Array) -> Dictionary:
	var owned := _owned_id_set("passive")
	var pool: Array = []
	for item in db.passive_list:
		var d: Dictionary = item
		var pid := str(d.get("id", ""))
		if pid == "pas_outer_god_flesh" or owned.has(pid):
			continue
		if rarities.has(str(d.get("rarity", "white"))):
			pool.append(d)
	if pool.is_empty():
		for item in db.passive_list:
			var d: Dictionary = item
			var pid := str(d.get("id", ""))
			if pid != "pas_outer_god_flesh" and not owned.has(pid):
				pool.append(d)
	if pool.is_empty():
		return {}
	return (pool[rng.randi_range(0, pool.size() - 1)] as Dictionary).duplicate()


func _pick_random_unowned_weapon(rarities: Array) -> Dictionary:
	var owned_w := {}
	for cw in carried_weapons:
		owned_w[str((cw as Dictionary).get("id", ""))] = true
	var pool: Array = []
	for item in db.weapon_list:
		var d: Dictionary = item
		var wid := str(d.get("id", ""))
		if not owned_w.has(wid) and rarities.has(str(d.get("rarity", "white"))):
			pool.append(d)
	if pool.is_empty():
		for item in db.weapon_list:
			var d: Dictionary = item
			if not owned_w.has(str(d.get("id", ""))):
				pool.append(d)
	if pool.is_empty():
		return {}
	return (pool[rng.randi_range(0, pool.size() - 1)] as Dictionary).duplicate()


func _pick_light_link() -> Dictionary:
	var pool: Array = []
	for item in db.link_list:
		var d: Dictionary = item
		var sp: Dictionary = d.get("action_spec", {})
		var is_light := bool(sp.get("glow", false)) or float(sp.get("light_radius", 0.0)) > 0.0 or str(sp.get("trigger_kind", "")) == "auto_light_pulse"
		if not is_light:
			for eff in d.get("effects", []):
				if str((eff as Dictionary).get("type", "")).find("light") >= 0:
					is_light = true
					break
		if is_light:
			pool.append(d)
	if pool.is_empty():
		return {}
	return (pool[rng.randi_range(0, pool.size() - 1)] as Dictionary).duplicate()


func _grant_smuggler_legend_reward() -> String:
	var give_weapon := rng.randf() < 0.45
	if give_weapon:
		var w := _pick_random_unowned_weapon(["orange", "red"])
		if not w.is_empty():
			var wid := str(w.get("id", ""))
			if equip_new_weapon(wid, false, false, false):
				return "撬开走私铁箱，获得传奇载匣：%s（已收入随身副槽，按 Tab 装配术式后切换）！" % str(w.get("name", ""))
	var p := _pick_random_passive_by_rarities(["orange", "red"])
	if not p.is_empty():
		_try_equip_passive(_add_passive(str(p.get("id", ""))))
		return "撬开走私铁箱，激活传奇遗物：%s！" % str(p.get("name", ""))
	coins += 65
	return "铁箱内仅剩封蜡银条与散币，折换 +65 旧铜币。"


func choose_event_option(choice: String) -> String:
	if phase != "non_combat" or room_type != "event" or event_resolved:
		return ""
	var ev := current_event()
	if ev.is_empty():
		return ""
	var c := choice.to_lower()
	if c != "a" and c != "b":
		return ""
	event_resolved = true
	match current_event_id:
		"evt_soaked_necronomicon":
			if c == "a":
				next_combat_aberration_offset = clampf(next_combat_aberration_offset + 35.0, 0.0, 95.0)
				var sp := _pick_random_link_by_rarities(["purple", "orange"])
				if not sp.is_empty():
					var star := _roll_link_star()
					_try_equip_link(_add_link(str(sp.get("id", "")), star))
					auto_merge_links()
					event_note = "你顶着颅内嗡鸣拓印下残页：下场战斗起手畸变 +35%%，获得 %s%s。" % [str(sp.get("name", "")), star_suffix(star)]
				else:
					event_note = "残页化作紫雾渗入太阳穴：下场战斗起手畸变 +35%。"
			else:
				coins += 35
				var g_scrap := _award_scrap(2)
				event_note = "残页在火焰里卷曲成灰：获得 +35 旧铜币与 +%d 锻造残屑。" % g_scrap
		"evt_mad_clockmaker":
			if c == "a":
				max_hp_penalty_ratio = clampf(max_hp_penalty_ratio + 0.15, 0.0, 0.75)
				hp = mini(hp, max_hp())
				run_cooldown_mul = maxf(run_cooldown_mul * 0.88, 0.45)
				event_note = "发条咬合声接管了腕骨：生命上限永久 -15%%（当前 %d），全载匣冷却永续 -12%%。" % max_hp()
			else:
				var p := _pick_random_passive_by_rarities(["green", "blue"])
				if not p.is_empty():
					_try_equip_passive(_add_passive(str(p.get("id", ""))))
					next_combat_extra_aberrations += 1
					event_note = "夺得遗物「%s」，下场战斗将额外涌入 1 只异形体！" % str(p.get("name", ""))
				else:
					next_combat_extra_aberrations += 1
					coins += 30
					event_note = "工作台只剩铜齿与游丝，捡获 +30 旧铜币，下场将惊动 1 只额外异形体。"
		"evt_smuggler_chest":
			if c == "a":
				if rng.randf() < 0.50:
					event_note = _grant_smuggler_legend_reward()
				else:
					pending_event_ambush = true
					pending_event_ambush_reward = true
					event_note = "锁舌断裂，暗格里的两只异形体循血气扑出！（胜出后解锁铁箱传奇奖池）"
			else:
				var eff_max := max_hp()
				var heal := maxi(int(round(float(eff_max) * 0.20)), 1)
				hp = mini(hp + heal, eff_max)
				event_note = "绕开锈锁就地包扎调息，回复 %d 点生命（当前 %d/%d）。" % [heal, hp, eff_max]
		"evt_watchman_lantern":
			if c == "a":
				var lost := mini(15, maxi(hp - 1, 0))
				hp = maxi(hp - 15, 1)
				floor_lantern_vision = true
				floor_exposed_bonus += 0.10
				event_note = "以 %d 点鲜血温热灯芯：本层基础照明半径 +45%%，曝露敌人额外承受 +10%% 易伤。" % lost
			else:
				var lsp := _pick_light_link()
				if not lsp.is_empty():
					var star := _roll_link_star()
					_try_equip_link(_add_link(str(lsp.get("id", "")), star))
					auto_merge_links()
					event_note = "滤出余温未散的灯油，凝成照明术式：%s%s。" % [str(lsp.get("name", "")), star_suffix(star)]
				else:
					coins += 30
					event_note = "铜壶只剩半勺混水油脂，折变 +30 旧铜币。"
		"evt_wall_crack_hand":
			if c == "a":
				var cand: Dictionary = {}
				for item in owned_links:
					var ed: Dictionary = item
					if not _is_link_equipped_any_weapon(str(ed.get("uid", ""))):
						cand = ed
						break
				if cand.is_empty() and not owned_links.is_empty():
					cand = owned_links[owned_links.size() - 1] as Dictionary
				if not cand.is_empty():
					var old_uid := str(cand.get("uid", ""))
					var old_def := db.link(str(cand.get("id", "")))
					var old_r := str(old_def.get("rarity", "white"))
					var r_order := ["white", "green", "blue", "purple", "orange", "red"]
					var idx := r_order.find(old_r)
					var allowed_r := r_order.slice(maxi(idx, 0), r_order.size())
					_remove_link(old_uid)
					var got_names: Array[String] = []
					for _k in 2:
						var np := _pick_random_link_by_rarities(allowed_r)
						if not np.is_empty():
							var st := _roll_link_star()
							_try_equip_link(_add_link(str(np.get("id", "")), st))
							got_names.append("%s%s" % [str(np.get("name", "")), star_suffix(st)])
					auto_merge_links()
					event_note = "苍白手指抽走了「%s」，缝隙里塞回 %s。" % [str(old_def.get("name", "")), " 与 ".join(got_names)]
				else:
					coins += 25
					event_note = "囊中无余术可换，手指留下 +25 旧铜币便缩回墙缝。"
			else:
				next_combat_aberration_offset = maxf(0.0, next_combat_aberration_offset - 20.0)
				aberration_gain_mul = maxf(0.60, aberration_gain_mul * 0.92)
				event_note = "你别开视线默念编号：清除 20% 累积畸变队列，并使后续畸变增速 -8%。"
		"evt_inverted_bell":
			if c == "a":
				next_combat_aberration_offset = 0.0
				floor_bell_armor_bonus += 24
				floor_enemy_hp_mul *= 1.15
				event_note = "钟声震散颅内幻听：肃清畸变并获得本层起手 +24 护甲；本层后续敌军生命 +15%。"
			else:
				coins += 25
				event_note = "悄步绕过铜钟底座，拾起 +25 枚旧铜币。"
	return event_note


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
	var link_choice_stars: Array = []
	for lc in link_choices:
		link_choice_stars.append(clampi(int((lc as Dictionary).get("star", 1)), 1, 3))
	return {
		"version": 2,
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
		"weapon_forge_bonus_by_id": weapon_forge_bonus_by_id.duplicate(true),
		"weapon_bonus_slots_by_id": weapon_bonus_slots_by_id.duplicate(true),
		"owned_links": owned_links.duplicate(true),
		"owned_passives": owned_passives.duplicate(true),
		"equipped_passives": equipped_passives.duplicate(),
		"notes_healed": notes_healed.duplicate(true),
		"route_choices": route_choices.duplicate(),
		"path_types": path_types.duplicate(),
		"reward_queue": reward_queue.duplicate(),
		"link_choice_ids": _extract_ids(link_choices),
		"link_choice_stars": link_choice_stars,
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
		"forge_reforges_left": forge_reforges_left,
		"forge_sacrifices_left": forge_sacrifices_left,
		"forge_note": forge_note,
		"elites_defeated": elites_defeated,
		"outer_god_id": outer_god_id,
		"outer_god_cleared": outer_god_cleared,
		"active_enemy_id": active_enemy_id,
		"sanity_eyes": sanity_eyes,
		"overdrive_100_count": overdrive_100_count,
		"max_hp_penalty_ratio": max_hp_penalty_ratio,
		"lantern_angle_bonus": lantern_angle_bonus,
		"lantern_range_bonus": lantern_range_bonus,
		"light_zone_radius_bonus": light_zone_radius_bonus,
		"light_zone_duration_bonus": light_zone_duration_bonus,
		"aberration_gain_mul": aberration_gain_mul,
		"fallen_god_mode": fallen_god_mode,
		"fallen_ending": fallen_ending,
		"scrap_fraction_acc": scrap_fraction_acc,
		"origin_id": origin_id,
		"run_cooldown_mul": run_cooldown_mul,
		"floor_lantern_vision": floor_lantern_vision,
		"floor_exposed_bonus": floor_exposed_bonus,
		"floor_bell_armor_bonus": floor_bell_armor_bonus,
		"floor_enemy_hp_mul": floor_enemy_hp_mul,
		"next_combat_aberration_offset": next_combat_aberration_offset,
		"next_combat_extra_aberrations": next_combat_extra_aberrations,
		"pending_event_ambush": pending_event_ambush,
		"pending_event_ambush_reward": pending_event_ambush_reward,
		"current_event_id": current_event_id,
		"event_resolved": event_resolved,
		"event_note": event_note,
		"seen_event_ids": seen_event_ids.duplicate(),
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
	weapon_forge_bonus_by_id = (d.get("weapon_forge_bonus_by_id", {}) as Dictionary).duplicate(true)
	weapon_bonus_slots_by_id = (d.get("weapon_bonus_slots_by_id", {}) as Dictionary).duplicate(true)
	owned_links = []
	for raw_ol in (d.get("owned_links", []) as Array):
		var ol: Dictionary = (raw_ol as Dictionary).duplicate(true)
		if not ol.has("star"):
			ol["star"] = 1
		owned_links.append(ol)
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
	var saved_stars: Array = d.get("link_choice_stars", [])
	for lci in link_choices.size():
		if lci < saved_stars.size():
			var lc_copy: Dictionary = (link_choices[lci] as Dictionary).duplicate()
			lc_copy["star"] = clampi(int(saved_stars[lci]), 1, 3)
			link_choices[lci] = lc_copy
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
	shop_refresh_cost = int(d.get("shop_refresh_cost", 20))
	shop_note = str(d.get("shop_note", ""))
	forge_reforges_left = int(d.get("forge_reforges_left", 7))
	forge_sacrifices_left = int(d.get("forge_sacrifices_left", 2))
	forge_note = str(d.get("forge_note", ""))
	elites_defeated = int(d.get("elites_defeated", 0))
	outer_god_id = str(d.get("outer_god_id", ""))
	outer_god_cleared = bool(d.get("outer_god_cleared", false))
	active_enemy_id = str(d.get("active_enemy_id", ""))
	sanity_eyes = clampi(int(d.get("sanity_eyes", 3)), 0, 3)
	overdrive_100_count = maxi(int(d.get("overdrive_100_count", 0)), 0)
	max_hp_penalty_ratio = clampf(float(d.get("max_hp_penalty_ratio", 0.0)), 0.0, 0.75)
	lantern_angle_bonus = float(d.get("lantern_angle_bonus", 0.0))
	lantern_range_bonus = float(d.get("lantern_range_bonus", 0.0))
	light_zone_radius_bonus = float(d.get("light_zone_radius_bonus", 0.0))
	light_zone_duration_bonus = float(d.get("light_zone_duration_bonus", 0.0))
	aberration_gain_mul = float(d.get("aberration_gain_mul", 1.0))
	fallen_god_mode = bool(d.get("fallen_god_mode", false))
	fallen_ending = bool(d.get("fallen_ending", false))
	scrap_fraction_acc = float(d.get("scrap_fraction_acc", 0.0))
	origin_id = str(d.get("origin_id", ""))
	if origin_id != "" and db.origin(origin_id).is_empty():
		origin_id = ""
	run_cooldown_mul = float(d.get("run_cooldown_mul", 1.0))
	floor_lantern_vision = bool(d.get("floor_lantern_vision", false))
	floor_exposed_bonus = float(d.get("floor_exposed_bonus", 0.0))
	floor_bell_armor_bonus = int(d.get("floor_bell_armor_bonus", 0))
	floor_enemy_hp_mul = float(d.get("floor_enemy_hp_mul", 1.0))
	next_combat_aberration_offset = float(d.get("next_combat_aberration_offset", 0.0))
	next_combat_extra_aberrations = int(d.get("next_combat_extra_aberrations", 0))
	pending_event_ambush = bool(d.get("pending_event_ambush", false))
	pending_event_ambush_reward = bool(d.get("pending_event_ambush_reward", false))
	current_event_id = str(d.get("current_event_id", ""))
	event_resolved = bool(d.get("event_resolved", false))
	event_note = str(d.get("event_note", ""))
	seen_event_ids = _str_arr(d.get("seen_event_ids", []))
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
