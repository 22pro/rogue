class_name LootSystem
extends RefCounted

const RARITY_ORDER := ["white", "green", "blue", "purple", "orange", "red"]
const ARCHETYPE_KEYS := [
	"rapid", "salvo", "crit", "execute", "burst", "dot", "detonate", "control",
	"armor", "thorns", "shred", "chain_echo", "ritual", "blood", "greed", "corrupt"
]
const ARCHETYPE_NAMES := {
	"rapid": "高频速射",
	"salvo": "多发齐射",
	"crit": "弱点暴击",
	"execute": "残血处决",
	"burst": "首击核爆",
	"dot": "盐蚀腐化",
	"detonate": "腐化引爆",
	"control": "时序压制",
	"armor": "甲壳铁壁",
	"thorns": "倒刺反伤",
	"shred": "破甲穿刺",
	"chain_echo": "回声增幅",
	"ritual": "仪式合成",
	"blood": "燃血狂潮",
	"greed": "铜币商道",
	"corrupt": "深渊污染",
}


static func rarity_index(rarity: String) -> int:
	return RARITY_ORDER.find(rarity)


static func clamp_weights(weights: Dictionary, min_rarity := "", max_rarity := "") -> Dictionary:
	var min_idx := 0 if min_rarity == "" else maxi(rarity_index(min_rarity), 0)
	var max_idx := RARITY_ORDER.size() - 1 if max_rarity == "" else rarity_index(max_rarity)
	if max_idx < 0:
		max_idx = RARITY_ORDER.size() - 1
	var out := {}
	var total := 0
	for i in RARITY_ORDER.size():
		var r := str(RARITY_ORDER[i])
		var w := 0
		if i >= min_idx and i <= max_idx:
			w = maxi(int(weights.get(r, 0)), 0)
		out[r] = w
		total += w
	if total <= 0:
		var fallback := str(RARITY_ORDER[mini(min_idx, max_idx)])
		out[fallback] = 100
	return out


static func roll_rarity(weights: Dictionary, rng) -> String:
	var total := 0
	for r in RARITY_ORDER:
		total += maxi(int(weights.get(r, 0)), 0)
	if total <= 0:
		return "white"
	var roll := int(rng.randi_range(1, total))
	var acc := 0
	for r in RARITY_ORDER:
		acc += maxi(int(weights.get(r, 0)), 0)
		if roll <= acc:
			return str(r)
	return "white"


static func analyze_archetypes(
	weapon_dict: Dictionary,
	chain_defs: Array,
	owned_link_defs: Array,
	equipped_passive_defs: Array,
	floor_num: int,
	stage_num: int
) -> Dictionary:
	var scores := {}
	for k in ARCHETYPE_KEYS:
		scores[k] = 0.0
	for a in weapon_dict.get("archetypes", []):
		var key := str(a)
		if scores.has(key):
			scores[key] += 2.5
	var chain_ids := {}
	for link in chain_defs:
		chain_ids[str(link.get("id", ""))] = true
		for a in link.get("archetypes", []):
			var key := str(a)
			if scores.has(key):
				scores[key] += 2.0
	for passive in equipped_passive_defs:
		for a in passive.get("archetypes", []):
			var key := str(a)
			if scores.has(key):
				scores[key] += 1.5
	for link in owned_link_defs:
		for a in link.get("archetypes", []):
			var key := str(a)
			if scores.has(key):
				scores[key] += 0.4
	var ranked: Array = []
	for k in ARCHETYPE_KEYS:
		if float(scores[k]) > 0.0:
			ranked.append({"key": k, "score": float(scores[k])})
	ranked.sort_custom(func(x, y): return float(x.score) > float(y.score))
	var top_archetypes: Array = []
	for i in mini(2, ranked.size()):
		top_archetypes.append(str(ranked[i].key))
	var maturity := 0.15
	if floor_num >= 3:
		maturity = 0.95
	elif floor_num == 2:
		maturity = 0.85
	elif stage_num >= 7:
		maturity = 0.75
	elif stage_num >= 4:
		maturity = 0.45
	if chain_defs.size() + equipped_passive_defs.size() >= 5:
		maturity = clampf(maturity + 0.15, 0.0, 1.0)
	var label := "待成型"
	if not top_archetypes.is_empty():
		var top_key := str(top_archetypes[0])
		label = str(ARCHETYPE_NAMES.get(top_key, top_key))
		if top_archetypes.size() > 1 and float(ranked[1].score) >= float(ranked[0].score) * 0.7:
			label += " · " + str(ARCHETYPE_NAMES.get(str(top_archetypes[1]), str(top_archetypes[1])))
	return {
		"scores": scores,
		"top_archetypes": top_archetypes,
		"maturity": maturity,
		"label": label,
	}


static func roll_item_offer(
	pool: Array,
	weights: Dictionary,
	rng,
	count: int,
	min_rarity := "",
	owned_ids: Dictionary = {},
	duplicate_affinity := 0.30
) -> Array:
	var clamped := clamp_weights(weights, min_rarity, "")
	var min_idx := 0 if min_rarity == "" else maxi(rarity_index(min_rarity), 0)
	var used := {}
	var result: Array = []
	for _i in count:
		var target := roll_rarity(clamped, rng)
		var options := _unused_by_nearest_rarity(pool, used, target, min_idx)
		if options.is_empty():
			options = _unused_by_nearest_rarity(pool, used, target, 0)
		if options.is_empty():
			break
		var pick: Dictionary = _weighted_pick_item(options, owned_ids, rng, duplicate_affinity)
		used[str(pick.id)] = true
		result.append(pick)
	return result


static func _weighted_pick_item(options: Array, owned_ids: Dictionary, rng, duplicate_affinity := 0.30) -> Dictionary:
	if owned_ids.is_empty():
		return options[int(rng.randi_range(0, options.size() - 1))]
	var scores: Array[float] = []
	var total := 0.0
	for item in options:
		var iid := str(item.get("id", ""))
		var w := duplicate_affinity if owned_ids.has(iid) else 1.0
		scores.append(w)
		total += w
	var roll := float(rng.randf()) * total
	var acc := 0.0
	for idx in options.size():
		acc += scores[idx]
		if roll <= acc:
			return options[idx]
	return options.back()


static func roll_weapon_offer(
	weapons: Array,
	current_weapon_id: String,
	weights: Dictionary,
	build_profile: Dictionary,
	rng,
	count: int,
	min_rarity := ""
) -> Array:
	var clamped := clamp_weights(weights, min_rarity, "")
	var min_idx := 0 if min_rarity == "" else maxi(rarity_index(min_rarity), 0)
	var used := {}
	if current_weapon_id != "":
		used[current_weapon_id] = true
	var top_arch: Array = build_profile.get("top_archetypes", [])
	var maturity := float(build_profile.get("maturity", 0.0))
	var result: Array = []
	for _i in count:
		var target := roll_rarity(clamped, rng)
		var candidates := _unused_by_nearest_rarity(weapons, used, target, min_idx)
		if candidates.is_empty():
			candidates = _unused_by_nearest_rarity(weapons, used, target, 0)
		if candidates.is_empty():
			break
		var pick := _weighted_pick_weapon(candidates, top_arch, maturity, rng)
		used[str(pick.id)] = true
		result.append(pick)
	return result


static func roll_altar_pair(
	link_pool: Array,
	passive_pool: Array,
	max_tier: String,
	rng
) -> Dictionary:
	var max_idx := rarity_index(max_tier)
	if max_idx < 0:
		max_idx = 0
	var tier_weights := _altar_weights(max_idx)
	var link_rarity := roll_rarity(tier_weights, rng)
	var passive_rarity := roll_rarity(tier_weights, rng)
	# 硬约束：橙/红最高阶在单次祭坛结果中至多出现 1 件
	if max_idx >= rarity_index("orange") and link_rarity == max_tier and passive_rarity == max_tier:
		var downgraded := clamp_weights(tier_weights, "", str(RARITY_ORDER[max_idx - 1]))
		if int(rng.randi_range(0, 1)) == 0:
			link_rarity = roll_rarity(downgraded, rng)
		else:
			passive_rarity = roll_rarity(downgraded, rng)
	var clean_passives: Array = []
	for p_raw in passive_pool:
		var pd: Dictionary = p_raw
		if str(pd.get("id", "")) != "pas_outer_god_flesh":
			clean_passives.append(pd)
	var link_item := _pick_by_rarity_below_cap(link_pool, link_rarity, max_idx, rng)
	var passive_item := _pick_by_rarity_below_cap(clean_passives, passive_rarity, max_idx, rng)
	return {"link": link_item, "passive": passive_item}


static func _altar_weights(max_idx: int) -> Dictionary:
	var out := {}
	for i in RARITY_ORDER.size():
		var r := str(RARITY_ORDER[i])
		if i > max_idx:
			out[r] = 0
		elif max_idx == 0:
			out[r] = 100
		else:
			# 越高阶越稀有，同时确保最高阶有实感概率（约16~25%）
			var dist := max_idx - i
			out[r] = maxi(16, 42 - dist * 7) if i == max_idx else (24 + dist * 8)
	return out


static func _pick_by_rarity_below_cap(pool: Array, target: String, max_idx: int, rng) -> Dictionary:
	var candidates := _items_of_rarity(pool, target)
	if candidates.is_empty():
		var t_idx := mini(maxi(rarity_index(target), 0), max_idx)
		for offset in range(1, RARITY_ORDER.size()):
			var low := t_idx - offset
			if low >= 0:
				candidates = _items_of_rarity(pool, str(RARITY_ORDER[low]))
				if not candidates.is_empty():
					break
			var high := t_idx + offset
			if high <= max_idx:
				candidates = _items_of_rarity(pool, str(RARITY_ORDER[high]))
				if not candidates.is_empty():
					break
	if candidates.is_empty():
		return pool[0] if not pool.is_empty() else {}
	return candidates[int(rng.randi_range(0, candidates.size() - 1))]


static func _items_of_rarity(pool: Array, rarity: String) -> Array:
	var out: Array = []
	for item in pool:
		if str(item.get("rarity", "")) == rarity:
			out.append(item)
	return out


static func _unused_by_nearest_rarity(pool: Array, used: Dictionary, target: String, min_idx: int) -> Array:
	var t_idx := maxi(rarity_index(target), min_idx)
	var exact := _unused_of_rarity(pool, used, str(RARITY_ORDER[t_idx]))
	if not exact.is_empty():
		return exact
	for offset in range(1, RARITY_ORDER.size()):
		var higher := t_idx + offset
		if higher < RARITY_ORDER.size():
			var h_list := _unused_of_rarity(pool, used, str(RARITY_ORDER[higher]))
			if not h_list.is_empty():
				return h_list
		var lower := t_idx - offset
		if lower >= min_idx:
			var l_list := _unused_of_rarity(pool, used, str(RARITY_ORDER[lower]))
			if not l_list.is_empty():
				return l_list
	return []


static func _unused_of_rarity(pool: Array, used: Dictionary, rarity: String) -> Array:
	var out: Array = []
	for item in pool:
		if used.has(str(item.id)):
			continue
		if str(item.get("rarity", "")) == rarity:
			out.append(item)
	return out


static func _weighted_pick_weapon(candidates: Array, top_arch: Array, maturity: float, rng) -> Dictionary:
	var weights: Array = []
	var total := 0.0
	var top1 := str(top_arch[0]) if top_arch.size() >= 1 else ""
	var top2 := str(top_arch[1]) if top_arch.size() >= 2 else ""
	for w in candidates:
		var archs: Array = w.get("archetypes", [])
		var weight := 1.0
		var hit_top1 := top1 != "" and archs.has(top1)
		var hit_top2 := top2 != "" and archs.has(top2)
		if hit_top1:
			weight *= (1.0 + 8.0 * maturity)
		elif hit_top2:
			weight *= (1.0 + 1.8 * maturity)
		elif top1 != "" and maturity >= 0.65:
			weight *= 0.15
		weights.append(weight)
		total += weight
	if total <= 0.0:
		return candidates[0]
	var roll := float(rng.randf()) * total
	var acc := 0.0
	for i in candidates.size():
		acc += float(weights[i])
		if roll <= acc:
			return candidates[i]
	return candidates[candidates.size() - 1]
