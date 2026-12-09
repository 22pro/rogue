class_name Content
extends RefCounted

var weapons := {}
var links := {}
var passives := {}
var enemies := {}
var rooms := {}
var floor_sizes := {}
var floor_routes := {}
var fusions: Array = []
var balance := {}
var link_list: Array = []
var passive_list: Array = []
var errors: PackedStringArray = []

const ICON_DIR := "res://assets/icons/"
const OPTIONAL_ICON_ALIASES := {
	"link_chapel_clasp": ["link_church_copper_button", "church_copper_button"],
	"pas_library_card": ["passive_expired_library_card"],
	"pas_dry_ink": ["passive_dry_ink_bottle"],
}

const EFFECT_TYPES := {
	"add_damage": true,
	"mul_damage": true,
	"add_interval": true,
	"mul_interval": true,
	"add_crit": true,
	"multicast": true,
	"tag": true,
	"on_hit_dot": true,
	"max_hp_bonus": true,
	"combat_start_armor": true,
	"dot_dps_bonus": true,
	"reward_weight_bias": true,
	"on_kill_heal": true,
	"incoming_damage_cap_ratio": true,
	"mul_damage_vs_tag": true,
	"on_hurt_interval_mul": true,
}


func load_all() -> void:
	errors = PackedStringArray()
	var weapon_doc = _read("res://data/weapons.json")
	var link_doc = _read("res://data/links.json")
	var passive_doc = _read("res://data/passives.json")
	var enemy_doc = _read("res://data/enemies.json")
	var room_doc = _read("res://data/rooms.json")
	var fusion_doc = _read("res://data/fusions.json")
	balance = _read("res://data/balance.json")
	floor_routes = _read("res://data/floor_routes.json").get("floors", {})
	weapons = _index(weapon_doc.get("items", []))
	links = _index(link_doc.get("items", []))
	passives = _index(passive_doc.get("items", []))
	enemies = _index(enemy_doc.get("items", []))
	rooms = {}
	floor_sizes = {}
	for room in room_doc.get("items", []):
		var floor = int(room.get("floor", 1))
		rooms[_room_key(floor, int(room.stage))] = room
		floor_sizes[floor] = int(floor_sizes.get(floor, 0)) + 1
	fusions = fusion_doc.get("items", [])
	link_list = link_doc.get("items", [])
	passive_list = passive_doc.get("items", [])
	_validate()


func weapon(id: String) -> Dictionary:
	return weapons.get(id, {})


func link(id: String) -> Dictionary:
	return links.get(id, {})


func passive(id: String) -> Dictionary:
	return passives.get(id, {})


func enemy(id: String) -> Dictionary:
	return enemies.get(id, {})


func _room_key(floor: int, stage: int) -> String:
	return "%d:%d" % [floor, stage]


func room(stage: int, floor: int = 1) -> Dictionary:
	var key = _room_key(floor, stage)
	if rooms.has(key):
		return rooms[key]
	# 房间行还没写进 rooms.json 时，已有选路规则的层按选路深度给出骨架房间。
	# 不往 rooms.json 加行。这一层一旦有房间行，就只认房间行。
	if int(floor_sizes.get(floor, 0)) > 0:
		return {}
	var allowed = allowed_room_types(floor, stage)
	if allowed.is_empty():
		return {}
	return {
		"floor": floor,
		"stage": stage,
		"name": "",
		"enemy_id": "",
		"boss": allowed.has("boss"),
		"placeholder": true,
	}


func floor_stage_count(floor: int) -> int:
	var count = int(floor_sizes.get(floor, 0))
	if count > 0:
		return count
	var max_depth := 0
	for row in route_rule(floor).get("depths", []):
		max_depth = max(max_depth, int(row.get("depth", 0)))
	return max_depth


func route_rule(floor: int) -> Dictionary:
	return floor_routes.get(str(floor), {})


func allowed_room_types(floor: int, depth: int) -> Array:
	for row in route_rule(floor).get("depths", []):
		if int(row.get("depth", 0)) == depth:
			return row.get("allowed", [])
	return []


func has_floor(floor: int) -> bool:
	return floor_stage_count(floor) > 0


# 权重行可带可选的 floor；没有 floor 的行只给第一层用。
# 行可用 stage（或 depth）指定单个深度，也可用 depth_from / depth_to 指定一段深度。
# 第二层起，若当前深度没有单独一行，沿用该层里前一个深度的行（按段起点写即可）。
func weight_row(stage: int, floor: int = 1) -> Dictionary:
	for row in balance.get("weights", []):
		if int(row.get("floor", 1)) != floor:
			continue
		if row.has("depth_from") and row.has("depth_to"):
			if stage >= int(row.depth_from) and stage <= int(row.depth_to):
				return row
			continue
		if int(row.get("stage", row.get("depth", 0))) == stage:
			return row
	if floor > 1:
		# 第二层起，只写每段起点的行：取该层里深度不超过当前深度、且最靠后的一行。
		var best := {}
		var best_depth := -1
		for row in balance.get("weights", []):
			if int(row.get("floor", 1)) != floor or row.has("depth_from"):
				continue
			var row_depth = int(row.get("stage", row.get("depth", 0)))
			if row_depth <= stage and row_depth > best_depth:
				best = row
				best_depth = row_depth
		if not best.is_empty():
			return best
	return {"stage": stage, "floor": floor, "common": 80, "rare": 20, "epic": 0}


func weights_for(stage: int, equipped_passives: Array, floor: int = 1) -> Dictionary:
	var row = weight_row(stage, floor)
	var common = int(row.common)
	var rare = int(row.rare)
	var epic = int(row.epic)
	var bias = 0
	for item in equipped_passives:
		for effect in item.get("effects", []):
			if str(effect.get("type", "")) == "reward_weight_bias":
				bias += int(effect.get("rare", 0))
	var shift = mini(bias, common)
	common -= shift
	rare += shift
	return {"common": common, "rare": rare, "epic": epic}


func roll_rarity(weights: Dictionary, rng) -> String:
	var common = int(weights.get("common", 0))
	var rare = int(weights.get("rare", 0))
	var epic = int(weights.get("epic", 0))
	var total = common + rare + epic
	if total <= 0:
		return "common"
	var roll = int(rng.randi_range(1, total))
	if roll <= common:
		return "common"
	if roll <= common + rare:
		return "rare"
	return "epic"


func roll_offer(pool: Array, weights: Dictionary, rng, count: int) -> Array:
	var used := {}
	var result: Array = []
	for _i in count:
		var rarity = roll_rarity(weights, rng)
		var options = _unused(pool, used, rarity)
		if options.is_empty():
			options = _unused(pool, used, "")
		if options.is_empty():
			break
		var pick = options[int(rng.randi_range(0, options.size() - 1))]
		used[str(pick.id)] = true
		result.append(pick)
	return result


func commons(pool: Array) -> Array:
	var out: Array = []
	for item in pool:
		if str(item.get("rarity", "")) == "common":
			out.append(item)
	return out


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


func _unused(pool: Array, used: Dictionary, rarity: String) -> Array:
	var out: Array = []
	for item in pool:
		if used.has(str(item.id)):
			continue
		if rarity != "" and str(item.get("rarity", "")) != rarity:
			continue
		out.append(item)
	return out


func _check_icon(weapon_id: String, icon_name: String) -> void:
	var icon = str(weapons.get(weapon_id, {}).get("icon", ""))
	if icon != icon_name:
		errors.append("%s 应使用图标 %s" % [weapon_id, icon_name])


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
	if weapons.size() != 3:
		errors.append("武器应为 3 把")
	if links.size() != 12:
		errors.append("连携应为 12 件")
	if passives.size() != 12:
		errors.append("被动应为 12 件")
	for floor1_enemy in ["enemy_mold_guest", "enemy_hall_shadow", "enemy_pantry_thing", "enemy_side_aisle", "elite_white_glove"]:
		if not enemies.has(floor1_enemy):
			errors.append("缺少第一层敌人 %s" % floor1_enemy)
	if floor_stage_count(1) != 5:
		errors.append("第一层应为 5 关")
	if floor_stage_count(2) != 10:
		errors.append("第二层骨架应为 10 间")
	for stage in range(1, floor_stage_count(2) + 1):
		var floor2_row = room(stage, 2)
		if not enemies.has(str(floor2_row.get("enemy_id", ""))):
			errors.append("第二层第 %d 间敌人不存在" % stage)
	if not bool(room(floor_stage_count(2), 2).get("boss", false)):
		errors.append("第二层最后一间应为当层 Boss")
	if not weapons.has("weapon_revolver_old"):
		errors.append("缺少旧左轮")
	var expect_weights = {
		1: [80, 20, 0],
		2: [70, 28, 2],
		3: [60, 32, 8],
		4: [50, 35, 15],
		5: [40, 40, 20],
	}
	for stage in expect_weights:
		var row = weight_row(stage)
		var got = [int(row.common), int(row.rare), int(row.epic)]
		if got != expect_weights[stage]:
			errors.append("第 %d 关权重不对" % stage)
	for stage in range(1, 6):
		var room_row = room(stage)
		if room_row.is_empty():
			errors.append("缺少第 %d 关" % stage)
			continue
		if not enemies.has(str(room_row.enemy_id)):
			errors.append("第 %d 关敌人不存在" % stage)
		var scrap = int(room_row.scrap)
		if stage < 5 and scrap != 1:
			errors.append("普通关残屑应为 1")
		if stage == 5 and scrap != 3:
			errors.append("精英关残屑应为 3")
		if str(room_row.sprite) == "elite_white_glove_waiter":
			errors.append("运行时不应引用未提亮的精英图")
	if str(room(5).get("sprite", "")) != "elite_white_glove_waiter_bright":
		errors.append("第 5 关应使用提亮精英图")
	_check_icon("weapon_revolver_old", "weapon_old_revolver")
	_check_icon("weapon_folding_knife", "weapon_folding_knife")
	_check_icon("weapon_flashlight_baton", "weapon_flashlight_baton")
	if str(links.get("link_brass_mag", {}).get("icon", "")) != "link_brass_magazine":
		errors.append("黄铜弹匣应使用图标 link_brass_magazine")
	if str(links.get("link_black_tape", {}).get("icon", "")) != "link_black_tape_roll":
		errors.append("黑胶布卷应使用图标 link_black_tape_roll")
	if str(links.get("link_copper_pipe", {}).get("icon", "")) != "link_copper_pipe":
		errors.append("铜管应使用图标 link_copper_pipe")
	if str(links.get("link_damp_detonator", {}).get("icon", "")) != "link_damp_detonator":
		errors.append("受潮雷管应使用图标 link_damp_detonator")
	if str(links.get("link_cracked_lens", {}).get("icon", "")) != "link_cracked_lens":
		errors.append("裂口镜片应使用图标 link_cracked_lens")
	if str(links.get("link_salt_packet", {}).get("icon", "")) != "link_coarse_salt_packet":
		errors.append("粗盐纸包应使用图标 link_coarse_salt_packet")
	if str(passives.get("pas_stopped_watch", {}).get("icon", "")) != "passive_stopped_pocket_watch":
		errors.append("停走的怀表应使用图标 passive_stopped_pocket_watch")
	if str(passives.get("pas_missing_notes", {}).get("icon", "")) != "passive_torn_notebook":
		errors.append("缺页笔记应使用图标 passive_torn_notebook")
	if str(passives.get("pas_silver_ring", {}).get("icon", "")) != "passive_polished_silver_ring":
		errors.append("磨光银戒应使用图标 passive_polished_silver_ring")
	if str(passives.get("pas_damp_matches", {}).get("icon", "")) != "passive_damp_matches":
		errors.append("受潮火柴应使用图标 passive_damp_matches")
	if str(passives.get("pas_faded_photo", {}).get("icon", "")) != "passive_faded_group_photo":
		errors.append("褪色合影应使用图标 passive_faded_group_photo")
	if str(passives.get("pas_one_earpiece", {}).get("icon", "")) != "passive_one_sided_earpiece":
		errors.append("单边听筒应使用图标 passive_one_sided_earpiece")
	if not FileAccess.file_exists("res://assets/backgrounds/room_battle_01.png"):
		errors.append("缺少战斗房底图 room_battle_01")
	for path in [
		"res://assets/sprites/investigator_idle.png",
		"res://assets/sprites/enemy_basic_01.png",
		"res://assets/sprites/enemy_basic_02.png",
		"res://assets/sprites/elite_white_glove_waiter.png",
		"res://assets/sprites/elite_white_glove_waiter_bright.png",
	]:
		if not FileAccess.file_exists(path):
			errors.append("缺少图片 %s" % path)
	for collection in [weapons.values(), link_list, passive_list]:
		for item in collection:
			if resolve_icon_path(item) == "":
				errors.append("缺少图标 %s" % str(item.get("id", "")))
	var chapel_candidates := icon_candidates(links.get("link_chapel_clasp", {}))
	if not chapel_candidates.has("link_church_copper_button") or not chapel_candidates.has("church_copper_button"):
		errors.append("教堂铜扣缺少约定图标名 link_church_copper_button / church_copper_button")
	for collection in [link_list, passive_list]:
		for item in collection:
			if not item.has("name") or not item.has("flavor") or not item.has("effect_text"):
				errors.append("条目缺中文 %s" % str(item.get("id", "")))
			for effect in item.get("effects", []):
				if not EFFECT_TYPES.has(str(effect.get("type", ""))):
					errors.append("未知效果 %s" % str(effect.get("type", "")))
	if int(balance.get("player_max_hp", 0)) != 100:
		errors.append("玩家生命上限应为 100")
	if int(balance.get("starting_scrap", 0)) != 2:
		errors.append("初始残屑应为 2")
	if str(balance.get("default_weapon_id", "")) != "weapon_revolver_old":
		errors.append("默认武器应为旧左轮")
