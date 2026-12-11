class_name Content
extends RefCounted

var weapons := {}
var links := {}
var passives := {}
var enemies := {}
var origins := {}
var events := {}
var rooms := {}
var floor_sizes := {}
var floor_routes := {}
var fusions: Array = []
var balance := {}
var weapon_list: Array = []
var link_list: Array = []
var passive_list: Array = []
var enemy_list: Array = []
var origin_list: Array = []
var event_list: Array = []
var aberrations_by_base := {}
var errors: PackedStringArray = []

const ICON_DIR := "res://assets/icons/"
const OPTIONAL_ICON_ALIASES := {
	"link_chapel_clasp": ["link_church_copper_button", "church_copper_button"],
	"pas_library_card": ["passive_expired_library_card"],
	"pas_dry_ink": ["passive_dry_ink_bottle"],
}

const VALID_ARCHETYPES := {
	"rapid": true,
	"salvo": true,
	"crit": true,
	"execute": true,
	"burst": true,
	"dot": true,
	"detonate": true,
	"control": true,
	"armor": true,
	"thorns": true,
	"shred": true,
	"chain_echo": true,
	"ritual": true,
	"blood": true,
	"greed": true,
	"corrupt": true,
}

const EFFECT_TYPES := {
	"add_damage": true,
	"mul_damage": true,
	"add_interval": true,
	"mul_interval": true,
	"add_crit": true,
	"add_crit_mult": true,
	"multicast": true,
	"tag": true,
	"on_hit_dot": true,
	"dot_detonate": true,
	"delay_enemy": true,
	"on_fire_armor": true,
	"armor_burst": true,
	"shred_armor": true,
	"amplify_next": true,
	"echo_prev": true,
	"first_slot_bonus": true,
	"last_slot_bonus": true,
	"conditional_vs_dot": true,
	"conditional_vs_dot_bonus": true,
	"execute_missing_hp": true,
	"scale_by_left_slots": true,
	"apply_corrupt": true,
	"corrupt_burst_bonus": true,
	"blood_sacrifice": true,
	"lifesteal_ratio": true,
	"shred_bonus_dmg": true,
	"first_shot_bonus": true,
	"coins_on_kill": true,
	"split_next": true,
	"charge_next": true,
	"crit_echo_right": true,
	"cadence_overclock": true,
	"max_hp_bonus": true,
	"combat_start_armor": true,
	"dot_dps_bonus": true,
	"dot_ramp": true,
	"on_dot_tick_armor": true,
	"reward_weight_bias": true,
	"on_kill_heal": true,
	"incoming_damage_cap_ratio": true,
	"mul_damage_vs_tag": true,
	"on_hurt_interval_mul": true,
	"on_delay_armor": true,
	"on_delay_heal_armor": true,
	"crit_grant_armor": true,
	"crit_shred_armor": true,
	"chain_length_dmg": true,
	"floor_scaling_bonus": true,
	"coins_to_damage": true,
	"low_hp_frenzy": true,
	"thorns_armor": true,
	"first_shot_double": true,
	"steal_armor_periodic": true,
	"lock_aberration_cap": true,
	"outer_god_ascension": true,
	"aberrant_kill_heal": true,
	"aberrant_kill_tithe": true,
	"dash_bomb": true,
	"dash_clear_bullets": true,
	"dash_lightning": true,
	"dash_cd_mul": true,
	"move_speed_mul": true,
	"every_n_cast_lightning": true,
	"every_n_cast_nova": true,
	"every_n_cast_vent": true,
	"on_kill_explode": true,
	"on_kill_blood_orb": true,
	"on_kill_haste": true,
	"on_kill_coins": true,
	"on_hurt_time_slow": true,
	"on_hurt_nova": true,
	"aegis_shield_cd": true,
	"room_start_shield": true,
	"room_clear_heal": true,
	"crit_lightning": true,
	"crit_vent": true,
	"crit_freeze": true,
	"exposed_bonus": true,
	"light_zone_radius_mul": true,
	"light_zone_duration_bonus": true,
	"exposed_crit_bonus": true,
	"exposed_slow_bonus": true,
	"aberration_lifesteal": true,
	"aberration_speed": true,
	"aberration_gain_mul": true,
	"summon_cap_plus": true,
	"summon_death_bomb": true,
	"shop_discount": true,
	"crate_bonus": true,
	"mul_crit_damage": true,
	"reward_reroll_plus": true,
	"new_floor_heal_ratio": true,
	"room_start_haste": true,
}

const VALID_APPARATUS_TYPES := {
	"revolver": true,
	"gramophone": true,
	"specimen_box": true,
}

const VALID_SPELL_KINDS := {
	"projectile": true,
	"summon": true,
	"modifier": true,
	"trigger": true,
}

const VALID_AI_PATTERNS := {
	"melee_lunge": true,
	"line_charge": true,
	"fan_shot": true,
	"ring_shot": true,
	"homing_orb": true,
	"poison_pool": true,
	"shield_guard": true,
	"summoner": true,
	"death_split": true,
	"dark_stalker": true,
}


func load_all() -> void:
	errors = PackedStringArray()
	var weapon_doc = _read("res://data/weapons.json")
	var link_doc = _read("res://data/links.json")
	var passive_doc = _read("res://data/passives.json")
	var enemy_doc = _read("res://data/enemies.json")
	var origin_doc = _read("res://data/origins.json")
	var event_doc = _read("res://data/events.json")
	var room_doc = _read("res://data/rooms.json")
	var fusion_doc = _read("res://data/fusions.json")
	balance = _read("res://data/balance.json")
	floor_routes = _read("res://data/floor_routes.json").get("floors", {})
	weapon_list = weapon_doc.get("items", [])
	link_list = link_doc.get("items", [])
	passive_list = passive_doc.get("items", [])
	enemy_list = enemy_doc.get("items", [])
	origin_list = origin_doc.get("items", [])
	event_list = event_doc.get("items", [])
	weapons = _index(weapon_list)
	links = _index(link_list)
	passives = _index(passive_list)
	enemies = _index(enemy_list)
	origins = _index(origin_list)
	events = _index(event_list)
	aberrations_by_base = {}
	for e in enemy_list:
		if bool(e.get("is_aberration", false)):
			var base_id := str(e.get("base_enemy_id", ""))
			if base_id != "":
				if not aberrations_by_base.has(base_id):
					aberrations_by_base[base_id] = []
				(aberrations_by_base[base_id] as Array).append(e)
	rooms = {}
	floor_sizes = {}
	for room_row in room_doc.get("items", []):
		var floor_num = int(room_row.get("floor", 1))
		rooms[_room_key(floor_num, int(room_row.stage))] = room_row
		floor_sizes[floor_num] = int(floor_sizes.get(floor_num, 0)) + 1
	fusions = fusion_doc.get("items", [])
	_validate()


func weapon(id: String) -> Dictionary:
	return weapons.get(id, {})


func link(id: String) -> Dictionary:
	return links.get(id, {})


func passive(id: String) -> Dictionary:
	return passives.get(id, {})


func enemy(id: String) -> Dictionary:
	return enemies.get(id, {})


func origin(id: String) -> Dictionary:
	return origins.get(id, {})


func event_def(id: String) -> Dictionary:
	return events.get(id, {})


func aberrations_for(base_enemy_id: String) -> Array:
	return aberrations_by_base.get(base_enemy_id, [])


func weapons_by_warehouse_tier(allow_mid: bool, allow_blue := false) -> Array:
	var out: Array = []
	for w in weapon_list:
		var wt := str(w.get("warehouse_tier", "drop_only"))
		if wt == "primary" or (allow_mid and wt == "mid") or (allow_blue and wt == "blue"):
			out.append(w)
	return out


func _room_key(floor_num: int, stage: int) -> String:
	return "%d:%d" % [floor_num, stage]


func room(stage: int, floor_num: int = 1) -> Dictionary:
	return rooms.get(_room_key(floor_num, stage), {})


func floor_stage_count(floor_num: int) -> int:
	return int(floor_sizes.get(floor_num, 0))


func route_rule(floor_num: int) -> Dictionary:
	return floor_routes.get(str(floor_num), {})


func allowed_room_types(floor_num: int, depth: int) -> Array:
	for row in route_rule(floor_num).get("depths", []):
		if int(row.get("depth", 0)) == depth:
			return row.get("allowed", [])
	return []


func has_floor(floor_num: int) -> bool:
	return floor_stage_count(floor_num) > 0


func rarity_name(rarity: String) -> String:
	return str(balance.get("rarity_names", {}).get(rarity, rarity))


func archetype_name(arch: String) -> String:
	return str(balance.get("archetypes", {}).get(arch, arch))


func context_key(floor_num: int, stage: int, room_type: String) -> String:
	if room_type == "boss" or stage >= floor_stage_count(floor_num):
		return "%d_boss" % clampi(floor_num, 1, 3)
	if room_type == "elite":
		return "%d_elite" % clampi(floor_num, 1, 3)
	if floor_num == 1:
		if stage <= 3:
			return "1_early"
		if stage <= 6:
			return "1_mid"
		return "1_late"
	return "%d_normal" % clampi(floor_num, 1, 3)


func weights_for(floor_num: int, stage: int, room_type: String, equipped_passives: Array) -> Dictionary:
	var map: Dictionary = balance.get("rarity_weights_by_context", {})
	var key := context_key(floor_num, stage, room_type)
	var base: Dictionary = map.get(key, {"white": 60, "green": 30, "blue": 10, "purple": 0, "orange": 0, "red": 0})
	var out := {}
	for r in LootSystem.RARITY_ORDER:
		out[r] = maxi(int(base.get(r, 0)), 0)
	var bias := 0
	for item in equipped_passives:
		for effect in item.get("effects", []):
			if str(effect.get("type", "")) == "reward_weight_bias":
				bias += int(effect.get("rare", 0))
	if bias > 0:
		# 将偏移优先从低阶（白/绿）挪向高一阶（蓝/紫）
		var from_white := mini(bias, int(out.white))
		out.white -= from_white
		out.blue += from_white
		var rem := bias - from_white
		if rem > 0:
			var from_green := mini(rem, int(out.green))
			out.green -= from_green
			out.purple += from_green
	return out


func min_rarity_for(floor_num: int, room_type: String) -> String:
	if room_type == "boss":
		return "orange"
	if room_type == "elite":
		return "blue"
	if floor_num >= 3:
		return "green"
	return "white"


func shop_price_for(item: Dictionary, is_weapon := false) -> int:
	var prices: Dictionary = balance.get("shop_prices", {})
	var rarity := str(item.get("rarity", "white"))
	var base := int(prices.get(rarity, 20))
	if is_weapon:
		base = int(round(float(base) * float(prices.get("weapon_mul", 1.35))))
	return base


func upgrade_def(id: String) -> Dictionary:
	for row in balance.get("upgrades", []):
		if str(row.get("id", "")) == id:
			return row
	return {}


func altar_tier_def(level: int) -> Dictionary:
	for row in balance.get("altar_tiers", []):
		if int(row.get("level", 0)) == level:
			return row
	return {}


static func icon_candidates(item: Dictionary) -> PackedStringArray:
	var seen := {}
	var out := PackedStringArray()
	var raw_keys: Array = []
	var primary = item.get("icon", "")
	if primary != null:
		raw_keys.append(str(primary))
	var aliases = item.get("icon_aliases", [])
	if aliases is Array:
		for alias in aliases:
			raw_keys.append(str(alias))
	var item_id := str(item.get("id", ""))
	if OPTIONAL_ICON_ALIASES.has(item_id):
		for extra in OPTIONAL_ICON_ALIASES[item_id]:
			raw_keys.append(str(extra))
	for raw_key in raw_keys:
		var key := str(raw_key).strip_edges()
		if key.ends_with(".png"):
			key = key.substr(0, key.length() - 4)
		if key == "" or seen.has(key):
			continue
		seen[key] = true
		out.append(key)
	return out


static func resolve_icon_path(item: Dictionary) -> String:
	for key in icon_candidates(item):
		var path := ICON_DIR + key + ".png"
		if ResourceLoader.exists(path) or FileAccess.file_exists(path):
			return path
	return ""


func _index(items: Array) -> Dictionary:
	var out := {}
	for item in items:
		out[str(item.id)] = item
	return out


func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		errors.append("缺少文件 %s" % path)
		return {}
	var text = FileAccess.get_file_as_string(path)
	var data = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		errors.append("无法解析 %s" % path)
		return {}
	return data


func _validate() -> void:
	if weapon_list.size() < 32:
		errors.append("武器数量不足 32（当前 %d）" % weapon_list.size())
	if link_list.size() < 65 or link_list.size() > 78:
		errors.append("术式数量不在 65~78 范围（当前 %d）" % link_list.size())
	if passive_list.size() < 50 or passive_list.size() > 55:
		errors.append("遗物数量不在 50~55 范围（当前 %d）" % passive_list.size())
	if not fusions.is_empty():
		errors.append("Phase 1 应彻底清空仪式合成表（当前 %d）" % fusions.size())
	if origin_list.size() < 3:
		errors.append("调查员出身数量不足 3（当前 %d）" % origin_list.size())
	if event_list.size() < 6:
		errors.append("深廊奇遇事件数量不足 6（当前 %d）" % event_list.size())
	var w_arch := {}
	var l_arch := {}
	var p_arch := {}
	for w in weapon_list:
		var wid := str(w.get("id", ""))
		if not LootSystem.RARITY_ORDER.has(str(w.get("rarity", ""))):
			errors.append("武器稀有度非法：%s" % wid)
		var slots := int(w.get("link_slots", 0))
		if slots < 4 or slots > 10:
			errors.append("武器槽位数超出 4~10 范围：%s (%d)" % [wid, slots])
		var atype := str(w.get("apparatus_type", ""))
		if not VALID_APPARATUS_TYPES.has(atype):
			errors.append("载匣底盘非法：%s (%s)" % [wid, atype])
		_check_archetypes(wid, w.get("archetypes", []))
		for a in w.get("archetypes", []):
			w_arch[str(a)] = true
	for item in link_list:
		var sk := str(item.get("spell_kind", ""))
		if not VALID_SPELL_KINDS.has(sk):
			errors.append("术式分类非法：%s (%s)" % [str(item.get("id", "")), sk])
		for a in item.get("archetypes", []):
			l_arch[str(a)] = true
	for item in passive_list:
		for a in item.get("archetypes", []):
			p_arch[str(a)] = true
	for ak in LootSystem.ARCHETYPE_KEYS:
		if not w_arch.has(ak) or not l_arch.has(ak) or not p_arch.has(ak):
			errors.append("流派 %s 缺少武器/连携/被动覆盖" % ak)
	var base_sprites := {}
	var ab_count := 0
	var og_count := 0
	for e in enemy_list:
		var eid := str(e.get("id", ""))
		var ai_pat := str(e.get("ai_pattern", ""))
		if not VALID_AI_PATTERNS.has(ai_pat):
			errors.append("敌人 AI 模式非法：%s (%s)" % [eid, ai_pat])
		var sp := str(e.get("sprite", ""))
		var sp_path := "res://assets/sprites/%s.png" % sp
		if sp != "" and not (ResourceLoader.exists(sp_path) or FileAccess.file_exists(sp_path)):
			errors.append("敌人精灵不存在：%s (%s)" % [sp, eid])
		if bool(e.get("is_aberration", false)):
			ab_count += 1
			if not enemies.has(str(e.get("base_enemy_id", ""))):
				errors.append("异形体缺少原体：%s" % eid)
		elif e.get("tags", []).has("outer_god"):
			og_count += 1
		elif sp != "":
			base_sprites[sp] = true
	if base_sprites.size() < 20:
		errors.append("基础敌人独立外形不足 20（当前 %d）" % base_sprites.size())
	if ab_count < 15:
		errors.append("异形体数量不足 15（当前 %d）" % ab_count)
	if og_count != 3:
		errors.append("终局外神应为 3（当前 %d）" % og_count)
	for collection in [link_list, passive_list]:
		for item in collection:
			var iid := str(item.get("id", ""))
			if not LootSystem.RARITY_ORDER.has(str(item.get("rarity", ""))):
				errors.append("道具稀有度非法：%s" % iid)
			_check_archetypes(iid, item.get("archetypes", []))
			if not item.has("name") or not item.has("flavor") or not item.has("effect_text"):
				errors.append("条目缺中文：%s" % iid)
			for effect in item.get("effects", []):
				var etype := str(effect.get("type", ""))
				if not EFFECT_TYPES.has(etype):
					errors.append("未知效果 %s (%s)" % [etype, iid])
	for f in [1, 2, 3]:
		if floor_stage_count(f) != 10:
			errors.append("第 %d 层应为 10 间（当前 %d）" % [f, floor_stage_count(f)])
			continue
		for s in range(1, 11):
			var r := room(s, f)
			if r.is_empty():
				errors.append("缺少第 %d 层第 %d 间" % [f, s])
				continue
			if not enemies.has(str(r.get("enemy_id", ""))):
				errors.append("第 %d 层第 %d 间敌人不存在：%s" % [f, s, str(r.get("enemy_id", ""))])
			var by_type = r.get("enemy_id_by_room_type", {})
			if typeof(by_type) == TYPE_DICTIONARY:
				for k in by_type:
					if not enemies.has(str(by_type[k])):
						errors.append("第 %d 层第 %d 间分支敌人不存在：%s" % [f, s, str(by_type[k])])
		if not bool(room(10, f).get("boss", false)):
			errors.append("第 %d 层第 10 间应为 Boss" % f)
		if route_rule(f).is_empty():
			errors.append("缺少第 %d 层选路规则" % f)
	if floor_stage_count(4) != 1 or not bool(room(1, 4).get("outer_god", false)):
		errors.append("缺少第 4 幕终局外神房")
	for og_id in ["outer_god_clockmaker", "outer_god_salt_sea", "outer_god_hollow_choir"]:
		if not enemies.has(og_id):
			errors.append("缺少终局外神 %s" % og_id)
	for path in [
		"res://assets/backgrounds/house_960x540.png",
		"res://assets/backgrounds/result_victory_960x540.png",
		"res://assets/backgrounds/result_defeat_960x540.png",
		"res://assets/backgrounds/route_960x540.png",
		"res://assets/backgrounds/room_battle_01.png",
		"res://assets/sprites/investigator_idle.png",
	]:
		if not (ResourceLoader.exists(path) or FileAccess.file_exists(path)):
			errors.append("缺少美术文件 %s" % path)


func _check_archetypes(id: String, archs) -> void:
	if not (archs is Array) or archs.is_empty():
		errors.append("缺少流派标签：%s" % id)
		return
	for a in archs:
		if not VALID_ARCHETYPES.has(str(a)):
			errors.append("未知流派标签 %s (%s)" % [str(a), id])
