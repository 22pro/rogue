class_name SpellCompiler
extends RefCounted


static func compile(
	weapon: Dictionary,
	chain_defs: Array,
	passive_defs: Array,
	bonus_damage: int,
	fusions: Array,
	fallen_god := false,
	context: Dictionary = {}
) -> Dictionary:
	if fallen_god:
		return {
			"apparatus_type": "fallen_god",
			"weapon_id": str(weapon.get("id", "")),
			"weapon_name": "全异变外神躯",
			"fallen_god": true,
			"has_playable_spell": true,
			"direct_fire_blocked": false,
			"auto_fire_in_cone": false,
			"clip_to_cone": false,
			"is_dual_face": false,
			"dual_resonance": false,
			"single_side_boost": false,
			"slot_cap": 0,
			"interval": 0.42,
			"aberration_cost": 0.0,
			"vent_per_cast": 0.0,
			"vent_on_kill": 0.0,
			"cone_angle_deg": 360.0,
			"cone_range": 900.0,
			"projectile_speed_mul": 1.0,
			"passive_dmg_mul": 1.0,
			"passive_crit_add": 0.0,
			"passive_crit_mult_add": 0.0,
			"passive_interval_mul": 1.0,
			"cap_locked_99": false,
			"aberrant_kill_heal": 0,
			"aberrant_kill_tithe_coins": 0,
			"aberrant_kill_tithe_scrap": 0,
			"lifesteal_bonus": 0.0,
			"on_fire_armor": 0,
			"dot_dps_bonus": 0.0,
			"front_projectiles": [],
			"back_projectiles": [],
			"summon_spawns": [],
			"summon_payload_projectiles": [],
			"disposable_proc_summons": [],
			"dash_triggers": [],
			"hurt_triggers": [],
			"every_n_triggers": [],
			"triggered_fusions": [],
			"passive_mechanics": {},
			"summon_floor_per_unit": 0.0,
			"sixth_shot_bonus": false,
		}

	var non_empty_slots := 0
	for raw_c in chain_defs:
		if raw_c is Dictionary and not (raw_c as Dictionary).is_empty():
			non_empty_slots += 1
	var pas_ctx := context.duplicate()
	pas_ctx["filled_slots"] = non_empty_slots
	var pas_stats := _collect_passives(passive_defs, pas_ctx)
	var atype := str(weapon.get("apparatus_type", "revolver"))
	var base_damage := float(weapon.get("base_damage", 10)) + float(bonus_damage)
	var base_interval := maxf(float(weapon.get("attack_interval", 0.9)), 0.25)
	var base_crit := float(weapon.get("crit_chance", 0.05)) + float(context.get("meta_crit_bonus", 0.0))
	var base_crit_mult := float(weapon.get("crit_multiplier", 2.0)) + float(context.get("meta_crit_mult_bonus", 0.0))
	var slot_cap := clampi(int(weapon.get("link_slots", 4)), 4, 10)
	var speed_mul := float(weapon.get("projectile_speed_mul", 1.0))
	var cone_angle := float(weapon.get("cone_angle_deg", 60.0)) + float(context.get("lantern_angle_bonus", 0.0)) + float(pas_stats.cone_expand_angle)
	var cone_range := float(weapon.get("cone_range", 360.0)) + float(context.get("lantern_range_bonus", 0.0)) + float(pas_stats.cone_expand_range)
	var ab_gain_mul := float(context.get("aberration_gain_mul", 1.0)) * float(pas_stats.aberration_gain_mul)
	var base_ab_cost := (float(weapon.get("aberration_per_cast", 4.0)) * 1.32 + float(non_empty_slots) * 0.18) * ab_gain_mul
	var multicast_blocks := maxi(int(weapon.get("multicast_blocks", 1)), 1)

	var active_fusions := _collect_fusions(weapon, chain_defs, fusions)
	var fusion_count := active_fusions.size()

	for f in active_fusions:
		var fe: Dictionary = f.get("effect", {})
		var ftype := str(fe.get("type", ""))
		match ftype:
			"add_damage":
				base_damage += float(fe.get("value", 0.0))
			"add_crit":
				base_crit += float(fe.get("value", 0.0))
			"on_fire_armor":
				pas_stats["on_fire_armor"] = int(pas_stats.get("on_fire_armor", 0)) + int(fe.get("value", 0))
			"dot_dps_bonus":
				pas_stats["dot_dps_bonus"] = float(pas_stats.get("dot_dps_bonus", 0.0)) + float(fe.get("value", 0.0))
			"lifesteal_ratio":
				pas_stats["lifesteal_bonus"] = float(pas_stats.get("lifesteal_bonus", 0.0)) + float(fe.get("value", 0.0))

	var w_trait: Dictionary = weapon.get("trait", {})
	if bool(weapon.get("slot_locked", false)) and str(w_trait.get("type", "")) == "locked_amplify_all":
		pas_stats["passive_dmg_mul"] = float(pas_stats.passive_dmg_mul) * float(w_trait.get("mul", 1.45))
	elif str(w_trait.get("type", "")) == "always_crit_heavy":
		base_crit = 1.0
		base_crit_mult += 0.25

	var global_ctx := {
		"base_damage": base_damage,
		"base_crit": base_crit,
		"base_crit_mult": base_crit_mult,
		"speed_mul": speed_mul,
		"fusion_count": fusion_count,
		"pas_dmg_mul": float(pas_stats.passive_dmg_mul),
		"pas_crit_add": float(pas_stats.passive_crit_add),
		"pas_crit_mult": float(pas_stats.passive_crit_mult_add),
		"lifesteal_bonus": float(pas_stats.lifesteal_bonus),
		"summon_cap_plus": int(pas_stats.summon_cap_plus),
		"passive_corrupt": int(pas_stats.passive_corrupt),
	}

	var plan := {
		"apparatus_type": atype,
		"weapon_id": str(weapon.get("id", "")),
		"weapon_name": str(weapon.get("name", "")),
		"fallen_god": false,
		"direct_fire_blocked": atype == "specimen_box",
		"auto_fire_in_cone": atype == "lantern",
		"clip_to_cone": atype == "lantern",
		"is_dual_face": atype == "prism_box",
		"dual_resonance": false,
		"single_side_boost": false,
		"slot_cap": slot_cap,
		"interval": maxf(base_interval * float(pas_stats.passive_interval_mul), 0.25),
		"aberration_cost": base_ab_cost,
		"vent_per_cast": 0.0,
		"vent_on_kill": 0.0,
		"cone_angle_deg": cone_angle,
		"cone_range": cone_range,
		"projectile_speed_mul": speed_mul,
		"passive_dmg_mul": float(pas_stats.passive_dmg_mul),
		"passive_crit_add": float(pas_stats.passive_crit_add),
		"passive_crit_mult_add": float(pas_stats.passive_crit_mult_add),
		"passive_interval_mul": float(pas_stats.passive_interval_mul),
		"cap_locked_99": bool(pas_stats.cap_locked_99),
		"aberrant_kill_heal": int(pas_stats.aberrant_kill_heal),
		"aberrant_kill_tithe_coins": int(pas_stats.aberrant_kill_tithe_coins),
		"aberrant_kill_tithe_scrap": int(pas_stats.aberrant_kill_tithe_scrap),
		"lifesteal_bonus": float(pas_stats.lifesteal_bonus),
		"on_fire_armor": int(pas_stats.on_fire_armor),
		"dot_dps_bonus": float(pas_stats.dot_dps_bonus),
		"hp_cost_per_cast": 0,
		"front_projectiles": [],
		"back_projectiles": [],
		"summon_spawns": [],
		"summon_payload_projectiles": [],
		"disposable_proc_summons": [],
		"dash_triggers": [],
		"hurt_triggers": [],
		"every_n_triggers": [],
		"triggered_fusions": active_fusions,
		"passive_mechanics": pas_stats,
		"summon_floor_per_unit": 4.0 if atype == "specimen_box" else 0.0,
		"sixth_shot_bonus": atype == "revolver",
	}

	if atype == "prism_box":
		_compile_prism(plan, chain_defs, slot_cap, global_ctx)
	elif atype == "specimen_box":
		_compile_specimen(plan, chain_defs, global_ctx)
	elif atype == "gramophone":
		_compile_gramophone(plan, chain_defs, multicast_blocks, global_ctx)
	elif atype == "revolver":
		_compile_revolver(plan, chain_defs, global_ctx)
	else:
		_compile_linear(plan, chain_defs, global_ctx)

	plan["has_playable_spell"] = (
		not (plan.get("front_projectiles", []) as Array).is_empty()
		or not (plan.get("back_projectiles", []) as Array).is_empty()
		or not (plan.get("summon_spawns", []) as Array).is_empty()
	)
	plan["slot_links"] = _build_slot_links(atype, slot_cap, chain_defs)
	return plan


static func _compile_revolver(plan: Dictionary, chain_defs: Array, gctx: Dictionary) -> void:
	var linear := _parse_stream(chain_defs, gctx, {}, true)
	var projs: Array = []
	for p in linear.projectiles:
		projs.append(p)
	plan["front_projectiles"] = projs
	plan["disposable_proc_summons"] = linear.proc_summons
	# Revolver only fires proc summons attached via on_hit/on_kill; direct summon slots are rejected by gun chassis
	_merge_stream_globals(plan, linear)


static func _compile_linear(plan: Dictionary, chain_defs: Array, gctx: Dictionary) -> void:
	var linear := _parse_stream(chain_defs, gctx, {}, false)
	if str(plan.get("apparatus_type", "")) == "lantern":
		for p in linear.projectiles:
			p["damage"] = float(p.damage) * 1.18
	plan["front_projectiles"] = linear.projectiles
	plan["summon_spawns"] = linear.summons
	plan["disposable_proc_summons"] = linear.proc_summons
	_merge_stream_globals(plan, linear)


static func _compile_gramophone(plan: Dictionary, chain_defs: Array, blocks: int, gctx: Dictionary) -> void:
	var linear := _parse_stream(chain_defs, gctx, {}, false)
	var projs: Array = []
	for p in linear.projectiles:
		projs.append(p)
	# Gramophone activates up to `blocks` casts/salvos together sharing modifiers
	if blocks > 1 and projs.size() == 1:
		var base_p: Dictionary = projs[0]
		for b_idx in range(1, blocks):
			var clone_p: Dictionary = base_p.duplicate(true)
			clone_p["spread_deg"] = float(clone_p.get("spread_deg", 0.0)) + 14.0 * float(b_idx)
			var block_mul := 0.85 if b_idx == 1 else 0.72
			clone_p["damage"] = float(clone_p.damage) * block_mul
			projs.append(clone_p)
	elif projs.size() >= 3:
		for p in projs:
			var pd_g: Dictionary = p
			pd_g["damage"] = float(pd_g.damage) * 0.88
	plan["front_projectiles"] = projs
	plan["summon_spawns"] = linear.summons
	plan["disposable_proc_summons"] = linear.proc_summons
	plan["interval"] = float(plan.interval) * 1.12
	_merge_stream_globals(plan, linear)
	plan["interval"] = maxf(float(plan.interval), 0.40)


static func _compile_specimen(plan: Dictionary, chain_defs: Array, gctx: Dictionary) -> void:
	var linear := _parse_stream(chain_defs, gctx, {}, false)
	var ivl_scale := clampf(float(plan.get("interval", 1.10)) / 1.10, 0.62, 1.15)
	var sums: Array = []
	for s in linear.summons:
		var s2: Dictionary = s.duplicate(true)
		s2["spawn_batch"] = maxi(int(s2.get("spawn_batch", 1)), 1) + 1
		s2["inherits_payload"] = true
		s2["attack_interval"] = maxf(float(s2.get("attack_interval", 1.15)) * ivl_scale, 0.45)
		sums.append(s2)
	var payloads: Array = []
	for p in linear.projectiles:
		var pd: Dictionary = p.duplicate(true)
		# Inherited payload scales at 0.40x and caps extreme multicast burst on summons
		if bool(pd.get("orbit", false)):
			pd["orbit"] = false
			pd["pierce"] = int(pd.get("pierce", 0)) + 1
			pd["damage"] = float(pd.get("damage", 12.0)) * 1.18
			pd["range"] = float(pd.get("range", 500.0)) * 1.15
		var p_cnt := int(pd.get("count", 1))
		var p_dmg := maxf(float(pd.damage) * 0.40, 4.5)
		if p_cnt > 2:
			var capped_cnt := mini(p_cnt, 4)
			p_dmg = maxf(p_dmg * (2.2 / float(capped_cnt)), 4.2)
			pd["count"] = capped_cnt
		pd["damage"] = p_dmg
		pd["is_summon_payload"] = true
		payloads.append(pd)
	plan["direct_fire_blocked"] = true
	plan["front_projectiles"] = []
	plan["summon_spawns"] = sums
	plan["summon_payload_projectiles"] = payloads
	plan["disposable_proc_summons"] = linear.proc_summons
	_merge_stream_globals(plan, linear)


static func _compile_prism(plan: Dictionary, chain_defs: Array, slot_cap: int, gctx: Dictionary) -> void:
	var mid := maxi(slot_cap / 2, 4)
	var left_items: Array = []
	var right_mirrored: Array = []

	for i in range(mid):
		if i < chain_defs.size():
			left_items.append(chain_defs[i])
		else:
			left_items.append({})
	# Right half parses right-to-left toward the mirror axis!
	for i in range(slot_cap - 1, mid - 1, -1):
		if i < chain_defs.size():
			right_mirrored.append(chain_defs[i])
		else:
			right_mirrored.append({})

	# Innermost modifiers next to center mirror refract across at 0.75x
	var refract_to_right := _extract_mirror_refraction(left_items)
	var refract_to_left := _extract_mirror_refraction(right_mirrored)

	var front_stream := _parse_stream(left_items, gctx, refract_to_left, false)
	var back_stream := _parse_stream(right_mirrored, gctx, refract_to_right, false)

	var front_has_action: bool = not front_stream.projectiles.is_empty() or not front_stream.summons.is_empty()
	var back_has_action: bool = not back_stream.projectiles.is_empty() or not back_stream.summons.is_empty()

	if front_has_action and back_has_action:
		plan["dual_resonance"] = true
		for p in front_stream.projectiles:
			p["damage"] = float(p.damage) * 1.35
			p["range"] = float(p.range) * 1.18
		for p in back_stream.projectiles:
			p["damage"] = float(p.damage) * 1.35
			p["range"] = float(p.range) * 1.18
	elif front_has_action != back_has_action:
		plan["single_side_boost"] = true
		plan["interval"] = maxf(float(plan.interval) * 0.833, 0.25)

	plan["front_projectiles"] = front_stream.projectiles
	plan["back_projectiles"] = back_stream.projectiles
	var sums: Array = []
	for s in front_stream.summons:
		sums.append(s)
	for s in back_stream.summons:
		var s_back: Dictionary = s.duplicate(true)
		s_back["spawn_back"] = true
		sums.append(s_back)
	plan["summon_spawns"] = sums
	plan["disposable_proc_summons"] = front_stream.proc_summons + back_stream.proc_summons
	_merge_stream_globals(plan, front_stream)
	_merge_stream_globals(plan, back_stream, true)


static func _extract_mirror_refraction(side_items: Array) -> Dictionary:
	if side_items.is_empty():
		return {}
	var last_item: Dictionary = {}
	for i in range(side_items.size() - 1, -1, -1):
		var cand = side_items[i]
		if cand is Dictionary and not (cand as Dictionary).is_empty():
			last_item = cand as Dictionary
			break
	if last_item.is_empty():
		return {}
	if str(last_item.get("spell_kind", "")) != "modifier":
		return {}
	var sp: Dictionary = last_item.get("action_spec", {})
	var out := {}
	if float(sp.get("dmg_mul", 1.0)) > 1.0:
		out["dmg_mul"] = 1.0 + (float(sp.dmg_mul) - 1.0) * 0.75
	if int(sp.get("split", 0)) > 0:
		out["split"] = maxi(int(round(float(sp.split) * 0.75)), 1)
	if int(sp.get("multicast", 0)) > 0:
		out["multicast"] = maxi(int(round(float(sp.multicast) * 0.75)), 1)
	if int(sp.get("split_on_hit", 0)) > 0:
		out["split_on_hit"] = maxi(int(round(float(sp.split_on_hit) * 0.75)), 1)
	if float(sp.get("size_mul", 1.0)) != 1.0:
		out["size_mul"] = 1.0 + (float(sp.size_mul) - 1.0) * 0.75
	if float(sp.get("range_mul", 1.0)) != 1.0:
		out["range_mul"] = 1.0 + (float(sp.range_mul) - 1.0) * 0.75
	if int(sp.get("pierce", 0)) > 0:
		out["pierce"] = 1
	if int(sp.get("bounce", 0)) > 0:
		out["bounce"] = 1
	if float(sp.get("homing", 0.0)) > 0.0:
		out["homing"] = float(sp.homing) * 0.75
	if int(sp.get("chain_lightning", 0)) > 0:
		out["chain_lightning"] = 1
	if bool(sp.get("orbit", false)):
		out["orbit"] = true
	if bool(sp.get("boomerang", false)):
		out["boomerang"] = true
	if bool(sp.get("glow", false)):
		out["glow"] = true
		out["light_radius"] = float(sp.get("light_radius", 65.0)) * 0.75
	return out


static func _parse_stream(items: Array, gctx: Dictionary, refracted_mod: Dictionary, revolver_mode: bool) -> Dictionary:
	var dmg_add := 0.0
	var dmg_mul := 1.0
	var interval_mul := 1.0
	var crit_add := float(gctx.base_crit) + float(gctx.pas_crit_add)
	var crit_mult := float(gctx.base_crit_mult) + float(gctx.pas_crit_mult)
	var extra_split := int(refracted_mod.get("split", 0)) + int(refracted_mod.get("multicast", 0))
	var extra_pierce := int(refracted_mod.get("pierce", 0))
	var extra_bounce := int(refracted_mod.get("bounce", 0))
	var extra_homing := float(refracted_mod.get("homing", 0.0))
	var extra_glow := bool(refracted_mod.get("glow", false))
	var light_radius := float(refracted_mod.get("light_radius", 0.0))
	var speed_mul := float(gctx.speed_mul)
	var slow_val := 0.0
	var vs_exposed_mul := 1.0
	var execute_ratio := 0.0
	var vent_per_cast := 0.0
	var vent_on_kill := 0.0
	var on_fire_armor := 0
	var hp_cost := 0
	var coins_on_kill := 0
	var lifesteal := float(gctx.lifesteal_bonus)

	# Magicraft spell programming properties
	var spread_deg_add := 0.0
	var spread_mul := 1.0
	var ring_360 := false
	var size_mul := float(refracted_mod.get("size_mul", 1.0))
	var aoe_mul := 1.0
	var extra_aoe := 0.0
	var range_mul := float(refracted_mod.get("range_mul", 1.0))
	var split_on_hit := int(refracted_mod.get("split_on_hit", 0))
	var split_on_end := 0
	var orbit := bool(refracted_mod.get("orbit", false))
	var orbit_radius := 76.0
	var orbit_duration := 4.2
	var boomerang := bool(refracted_mod.get("boomerang", false))
	var wave_amp := 0.0
	var chain_lightning := int(refracted_mod.get("chain_lightning", 0))
	var pull_radius := 0.0
	var pull_strength := 0.0
	var poison_pool := false
	var extra_dot_dps := 0.0
	var extra_corrupt := 0
	var back_shot := false
	var burst_repeat := 1
	var bounce_dmg_mul := 1.0
	var pierce_dmg_mul := 1.0
	var erase_enemy_bullets := false
	var freeze_dur := 0.0
	var teleport_strike := false
	var mine_hover := false
	var kill_burst := 0
	var fire_pool := false
	var aberration_scale := false
	var shockwave := false

	dmg_mul *= float(refracted_mod.get("dmg_mul", 1.0))

	var projectiles: Array = []
	var summons: Array = []
	var proc_summons: Array = []
	var dash_triggers: Array = []
	var hurt_triggers: Array = []
	var every_n_triggers: Array = []

	var amp_next := 1.0
	var split_next := 0
	var waiting_hit_trigger := false
	var waiting_end_trigger := false
	var waiting_kill_trigger := false
	var waiting_timer_trigger := false
	var waiting_crit_trigger := false
	var waiting_bounce_trigger := false
	var waiting_hurt_trigger := false
	var waiting_dash_trigger := false
	var waiting_every_n := 0
	var pending_orbit_anchor := false
	var prev_item: Dictionary = {}
	var expanded: Array = []
	var tail_mods: Array = []
	var saved_trigger_tail_mods: Array = []
	var last_spell_kind := ""
	var last_bound_proj: Dictionary = {}

	# Pass 1: expand pure echo_prev (bridge_mirror is handled explicitly in Pass 2)
	for raw in items:
		if not (raw is Dictionary) or raw.is_empty():
			continue
		var sk := str(raw.get("spell_kind", ""))
		var sp: Dictionary = raw.get("action_spec", {})
		if sk == "modifier" and bool(sp.get("echo_prev", false)) and not bool(sp.get("bridge_mirror", false)) and not prev_item.is_empty():
			expanded.append(prev_item)
		expanded.append(raw)
		prev_item = raw

	# Pass 2: compile sequentially left-to-right
	for idx in expanded.size():
		var item: Dictionary = expanded[idx]
		var sk := str(item.get("spell_kind", "modifier"))
		var sp: Dictionary = item.get("action_spec", {})

		if sk == "modifier":
			var a := amp_next
			amp_next = 1.0
			# 犹格双向折返神镜：复读左侧法术/召唤并令其命中/爆破自动增幅触发右侧术式或召唤
			if bool(sp.get("bridge_mirror", false)):
				tail_mods.clear()
				if last_spell_kind == "summon" and not summons.is_empty():
					var left_s: Dictionary = summons[-1]
					left_s["spawn_batch"] = mini(int(left_s.get("spawn_batch", 1)) + 1, 4)
					left_s["max_cap"] = mini(int(left_s.get("max_cap", 5)) + 2, 10)
					left_s["mirror_boosted"] = true
				elif not projectiles.is_empty():
					var left_p: Dictionary = projectiles[-1]
					left_p["count"] = mini(int(left_p.get("count", 1)) + 1, 12)
					left_p["spread_deg"] = maxf(float(left_p.get("spread_deg", 0.0)), 8.0)
				waiting_hit_trigger = true
				amp_next *= float(sp.get("amplify_next", 1.35))
				crit_add += float(sp.get("crit_bonus", 0.0))
				extra_split += split_next
				split_next = 0
				continue
			if (not projectiles.is_empty() or not summons.is_empty()) and not waiting_hit_trigger and not waiting_end_trigger and not waiting_kill_trigger and not waiting_timer_trigger and not waiting_crit_trigger and not waiting_bounce_trigger and not waiting_hurt_trigger and not waiting_dash_trigger and waiting_every_n <= 0:
				tail_mods.append({"sp": sp, "amp": a})
			extra_split += split_next
			split_next = 0
			dmg_add += float(sp.get("add_damage", 0.0)) * a
			if sp.has("dmg_mul"):
				dmg_mul *= (1.0 + (float(sp.dmg_mul) - 1.0) * a)
			if sp.has("interval_mul"):
				interval_mul *= clampf(float(sp.interval_mul), 0.55, 1.25)
			if sp.has("speed_mul"):
				speed_mul *= float(sp.speed_mul)
			crit_add += float(sp.get("crit_bonus", 0.0)) * a
			extra_split += int(sp.get("split", 0)) + int(sp.get("multicast", 0))
			extra_pierce += int(sp.get("pierce", 0))
			extra_bounce += int(sp.get("bounce", 0))
			extra_homing += float(sp.get("homing", 0.0))
			slow_val = maxf(slow_val, float(sp.get("slow", 0.0)))
			on_fire_armor += int(round(float(sp.get("on_fire_armor", 0)) * a))
			coins_on_kill += int(sp.get("coins_on_kill", 0))
			hp_cost += int(sp.get("hp_cost", 0))
			lifesteal += float(sp.get("lifesteal", 0.0))

			# Magicraft & Noita modifiers
			spread_deg_add += float(sp.get("spread_deg", 0.0))
			if sp.has("spread_mul"):
				spread_mul *= float(sp.get("spread_mul", 1.0))
			if bool(sp.get("ring_360", false)):
				ring_360 = true
			if sp.has("size_mul"):
				size_mul = clampf(size_mul * float(sp.get("size_mul", 1.0)), 0.45, 3.2)
			if sp.has("aoe_mul"):
				aoe_mul = clampf(aoe_mul * float(sp.get("aoe_mul", 1.0)), 0.5, 3.0)
			extra_aoe += float(sp.get("extra_aoe", 0.0)) * a
			if sp.has("range_mul"):
				range_mul = clampf(range_mul * float(sp.get("range_mul", 1.0)), 0.45, 2.5)
			split_on_hit = mini(split_on_hit + int(sp.get("split_on_hit", 0)), 6)
			split_on_end = mini(split_on_end + int(sp.get("split_on_end", 0)), 6)
			if bool(sp.get("orbit", false)):
				orbit = true
				orbit_radius = maxf(orbit_radius, float(sp.get("orbit_radius", 78.0)))
				orbit_duration = maxf(orbit_duration, float(sp.get("orbit_duration", 4.2)))
			if bool(sp.get("boomerang", false)):
				boomerang = true
			wave_amp = maxf(wave_amp, float(sp.get("wave_amp", 0.0)))
			chain_lightning = mini(chain_lightning + int(sp.get("chain_lightning", 0)), 6)
			if float(sp.get("pull_radius", 0.0)) > 0.0:
				pull_radius = maxf(pull_radius, float(sp.get("pull_radius", 0.0)))
				pull_strength = maxf(pull_strength, float(sp.get("pull_strength", 160.0)))
			if bool(sp.get("poison_pool", false)):
				poison_pool = true
			extra_dot_dps += float(sp.get("dot_dps", 0.0)) * a
			extra_corrupt += int(sp.get("corrupt", 0))
			if bool(sp.get("back_shot", false)):
				back_shot = true
			if int(sp.get("burst_repeat", 0)) > 1:
				burst_repeat = maxi(burst_repeat, int(sp.get("burst_repeat", 1)))
			if float(sp.get("bounce_dmg_mul", 1.0)) > 1.0:
				bounce_dmg_mul = maxf(bounce_dmg_mul, float(sp.get("bounce_dmg_mul", 1.0)))
			if float(sp.get("pierce_dmg_mul", 1.0)) > 1.0:
				pierce_dmg_mul = maxf(pierce_dmg_mul, float(sp.get("pierce_dmg_mul", 1.0)))
			if bool(sp.get("erase_enemy_bullets", false)):
				erase_enemy_bullets = true
			freeze_dur = maxf(freeze_dur, float(sp.get("freeze_dur", 0.0)))
			if bool(sp.get("teleport_strike", false)):
				teleport_strike = true
			if bool(sp.get("mine_hover", false)):
				mine_hover = true
			kill_burst = mini(kill_burst + int(sp.get("kill_burst", 0)), 6)
			if bool(sp.get("fire_pool", false)):
				fire_pool = true
			if bool(sp.get("aberration_scale", false)):
				aberration_scale = true
			if bool(sp.get("shockwave", false)):
				shockwave = true

			if bool(sp.get("glow", false)):
				extra_glow = true
				light_radius = maxf(light_radius, float(sp.get("light_radius", 70.0)))
			if sp.has("scale_left_dmg"):
				dmg_add += float(idx) * float(sp.scale_left_dmg) * a
				crit_add += float(idx) * float(sp.get("scale_left_crit", 0.0)) * a
			if sp.has("per_fusion_dmg"):
				dmg_mul *= (1.0 + float(gctx.fusion_count) * float(sp.per_fusion_dmg) * a)
			if sp.has("amplify_next"):
				amp_next *= float(sp.amplify_next)
			if sp.has("charge_next"):
				amp_next *= float(sp.charge_next)
				crit_add += 0.08
			if sp.has("split_next"):
				split_next += int(sp.split_next)
			if bool(sp.get("trigger_on_hit", false)):
				waiting_hit_trigger = true
			continue

		if sk == "trigger":
			if not tail_mods.is_empty():
				saved_trigger_tail_mods.append_array(tail_mods)
			tail_mods.clear()
			var tk := str(sp.get("trigger_kind", ""))
			vent_per_cast += float(sp.get("vent_aberration", 0.0))
			vent_on_kill += float(sp.get("vent_on_kill", 0.0))
			crit_add += float(sp.get("crit_bonus", 0.0))
			crit_mult += float(sp.get("crit_mult_bonus", 0.0))
			vs_exposed_mul = maxf(vs_exposed_mul, float(sp.get("vs_exposed_mul", 1.0)))
			execute_ratio = maxf(execute_ratio, float(sp.get("execute_ratio", 0.0)))
			on_fire_armor += int(sp.get("armor", 0))
			hp_cost += int(sp.get("hp_cost", 0))
			coins_on_kill += int(sp.get("coins_on_kill", 0))
			if tk in ["first_slot_burst", "trigger_first_shot"] and idx == 0:
				dmg_mul *= float(sp.get("dmg_mul", 1.28))
			elif tk in ["last_slot_seal", "trigger_last_slot"] and idx == expanded.size() - 1:
				dmg_mul *= float(sp.get("dmg_mul", 1.35))
			elif sp.has("dmg_mul"):
				dmg_mul *= float(sp.dmg_mul)
			if tk in ["on_dash_trigger", "trigger_on_dash"]:
				dash_triggers.append(sp.duplicate(true))
				waiting_dash_trigger = true
			elif tk in ["trigger_on_hit", "trigger_on_crit_or_exposed", "trigger_on_hit_high_ab"]:
				waiting_hit_trigger = true
			elif tk == "trigger_on_end":
				waiting_end_trigger = true
			elif tk == "trigger_on_kill":
				waiting_kill_trigger = true
			elif tk == "trigger_on_timer":
				waiting_timer_trigger = true
				if projectiles.is_empty() and orbit:
					pending_orbit_anchor = true
			elif tk == "trigger_on_crit":
				waiting_crit_trigger = true
			elif tk == "trigger_on_bounce":
				waiting_bounce_trigger = true
			elif tk == "trigger_on_hurt":
				waiting_hurt_trigger = true
			elif tk == "trigger_every_n":
				waiting_every_n = maxi(int(sp.get("every", sp.get("every_n", 3))), 2)
			elif tk == "trigger_execute":
				if not projectiles.is_empty() and execute_ratio > 0.0:
					var lp: Dictionary = projectiles[-1]
					lp["execute_ratio"] = maxf(float(lp.get("execute_ratio", 0.0)), execute_ratio)
					lp["damage"] = float(lp.damage) * float(sp.get("dmg_mul", 1.15))
			amp_next = 1.0
			split_next = 0
			continue

		if sk == "projectile":
			tail_mods.clear()
			saved_trigger_tail_mods.clear()
			var a_p := amp_next
			var total_split := extra_split + split_next
			amp_next = 1.0
			split_next = 0
			var eff_dmg_mul := dmg_mul if dmg_mul <= 3.0 else 3.0 + (dmg_mul - 3.0) * 0.45
			var final_dmg := (float(gctx.base_damage) * 0.45 + float(sp.get("damage", 14)) + dmg_add) * eff_dmg_mul * float(gctx.pas_dmg_mul) * a_p
			var base_aoe := float(sp.get("aoe", 0.0)) + extra_aoe
			if base_aoe > 0.0:
				base_aoe *= aoe_mul * clampf(size_mul, 0.75, 2.2)
			var base_spread := (minf(10.0 * float(total_split), 48.0) + spread_deg_add) * spread_mul
			var child_orbit := false if (waiting_timer_trigger and pending_orbit_anchor) else (orbit or bool(sp.get("orbit", false)))
			var proj_entry := {
				"id": str(item.get("id", "")),
				"name": str(item.get("name", "")),
				"style": str(sp.get("style", "bullet")),
				"is_laser": bool(sp.get("is_laser", false)) or str(sp.get("style", "")) == "laser",
				"is_orbit_anchor": false,
				"damage": maxf(final_dmg, 4.0),
				"speed": float(sp.get("speed", 560.0)) * speed_mul,
				"range": float(sp.get("range", 500.0)) * range_mul,
				"radius": clampf(float(sp.get("radius", 6.0)) * size_mul, 3.0, 26.0),
				"size_mul": size_mul,
				"color": str(sp.get("color", "f2d08b")),
				"glow": bool(sp.get("glow", false)) or extra_glow,
				"light_radius": maxf(float(sp.get("light_radius", 68.0)) if bool(sp.get("glow", false)) else 0.0, light_radius),
				"pierce": int(sp.get("pierce", 0)) + extra_pierce,
				"bounce": int(sp.get("bounce", 0)) + extra_bounce,
				"homing": clampf(extra_homing + float(sp.get("homing", 0.0)), 0.0, 1.0),
				"aoe": base_aoe,
				"dot_dps": float(sp.get("dot_dps", 0.0)) + extra_dot_dps,
				"corrupt": int(sp.get("corrupt", 0)) + extra_corrupt + int(gctx.get("passive_corrupt", 0)),
				"shred": int(sp.get("shred", 0)),
				"slow": maxf(float(sp.get("slow", 0.0)), slow_val),
				"lifesteal": float(sp.get("lifesteal", 0.0)) + lifesteal,
				"coins_on_kill": int(sp.get("coins", 0)) + coins_on_kill,
				"crit_chance": clampf(crit_add, 0.0, 1.0),
				"crit_mult": crit_mult,
				"vs_exposed_mul": vs_exposed_mul,
				"execute_ratio": execute_ratio,
				"count": mini(1 + total_split, 12),
				"spread_deg": clampf(base_spread, 0.0, 360.0),
				"ring_360": ring_360 or bool(sp.get("ring_360", false)),
				"split_on_hit": mini(split_on_hit + int(sp.get("split_on_hit", 0)), 6),
				"split_on_end": mini(split_on_end + int(sp.get("split_on_end", 0)), 6),
				"orbit": child_orbit,
				"orbit_radius": orbit_radius,
				"orbit_duration": orbit_duration,
				"boomerang": boomerang or bool(sp.get("boomerang", false)),
				"wave_amp": maxf(wave_amp, float(sp.get("wave_amp", 0.0))),
				"chain_lightning": mini(chain_lightning + int(sp.get("chain_lightning", 0)), 6),
				"pull_radius": maxf(pull_radius, float(sp.get("pull_radius", 0.0))) * clampf(size_mul, 0.7, 2.0),
				"pull_strength": maxf(pull_strength, float(sp.get("pull_strength", 0.0))),
				"poison_pool": poison_pool or bool(sp.get("poison_pool", false)),
				"fire_pool": fire_pool or bool(sp.get("fire_pool", false)),
				"back_shot": back_shot or bool(sp.get("back_shot", false)),
				"burst_repeat": maxi(burst_repeat, int(sp.get("burst_repeat", 1))),
				"bounce_dmg_mul": maxf(bounce_dmg_mul, float(sp.get("bounce_dmg_mul", 1.0))),
				"pierce_dmg_mul": maxf(pierce_dmg_mul, float(sp.get("pierce_dmg_mul", 1.0))),
				"erase_enemy_bullets": erase_enemy_bullets or bool(sp.get("erase_enemy_bullets", false)),
				"freeze_dur": maxf(freeze_dur, float(sp.get("freeze_dur", 0.0))),
				"teleport_strike": teleport_strike or bool(sp.get("teleport_strike", false)),
				"mine_hover": mine_hover or bool(sp.get("mine_hover", false)),
				"kill_burst": mini(kill_burst + int(sp.get("kill_burst", 0)), 6),
				"aberration_scale": aberration_scale or bool(sp.get("aberration_scale", false)),
				"shockwave": shockwave or bool(sp.get("shockwave", false)),
				"on_hit_spawn": {},
				"on_end_spawn": {},
				"on_kill_spawn": {},
				"on_timer_spawn": {},
				"on_crit_spawn": {},
				"on_bounce_spawn": {},
			}
			if waiting_hurt_trigger:
				waiting_hurt_trigger = false
				hurt_triggers.append(proj_entry)
			elif waiting_dash_trigger and not dash_triggers.is_empty():
				waiting_dash_trigger = false
				dash_triggers[-1]["spawn_spell"] = proj_entry
			elif waiting_every_n > 0:
				var n_req := waiting_every_n
				waiting_every_n = 0
				every_n_triggers.append({"n": n_req, "every": n_req, "spell": proj_entry, "spawn_spell": proj_entry})
			elif waiting_hit_trigger and (not projectiles.is_empty() or not summons.is_empty() or not last_bound_proj.is_empty()):
				if not last_bound_proj.is_empty() and (last_bound_proj.get("on_hit_spawn", {}) as Dictionary).is_empty():
					last_bound_proj["on_hit_spawn"] = proj_entry
					last_bound_proj = {}
				elif not projectiles.is_empty():
					projectiles[-1]["on_hit_spawn"] = proj_entry
					last_bound_proj = proj_entry
				else:
					summons[-1]["on_attack_spawn"] = proj_entry
				waiting_hit_trigger = false
			elif waiting_end_trigger and (not projectiles.is_empty() or not summons.is_empty() or not last_bound_proj.is_empty()):
				if not last_bound_proj.is_empty() and (last_bound_proj.get("on_end_spawn", {}) as Dictionary).is_empty():
					last_bound_proj["on_end_spawn"] = proj_entry
					last_bound_proj = {}
				elif not projectiles.is_empty():
					projectiles[-1]["on_end_spawn"] = proj_entry
					last_bound_proj = proj_entry
				else:
					summons[-1]["on_death_spawn"] = proj_entry
				waiting_end_trigger = false
			elif waiting_kill_trigger and (not projectiles.is_empty() or not summons.is_empty() or not last_bound_proj.is_empty()):
				if not last_bound_proj.is_empty() and (last_bound_proj.get("on_kill_spawn", {}) as Dictionary).is_empty():
					last_bound_proj["on_kill_spawn"] = proj_entry
					last_bound_proj = {}
				elif not projectiles.is_empty():
					projectiles[-1]["on_kill_spawn"] = proj_entry
					last_bound_proj = proj_entry
				else:
					summons[-1]["on_death_spawn"] = proj_entry
				waiting_kill_trigger = false
			elif waiting_crit_trigger and (not projectiles.is_empty() or not summons.is_empty() or not last_bound_proj.is_empty()):
				if not last_bound_proj.is_empty() and (last_bound_proj.get("on_crit_spawn", {}) as Dictionary).is_empty():
					last_bound_proj["on_crit_spawn"] = proj_entry
					last_bound_proj = {}
				elif not projectiles.is_empty():
					projectiles[-1]["on_crit_spawn"] = proj_entry
					last_bound_proj = proj_entry
				else:
					summons[-1]["on_attack_spawn"] = proj_entry
				waiting_crit_trigger = false
			elif waiting_bounce_trigger and not projectiles.is_empty():
				projectiles[-1]["on_bounce_spawn"] = proj_entry
				last_bound_proj = proj_entry
				waiting_bounce_trigger = false
			elif waiting_timer_trigger and pending_orbit_anchor and projectiles.is_empty():
				# 公转 + 定时脉动触发器 + 投射法术：生成公转星核载体，周期发射右侧法术
				pending_orbit_anchor = false
				waiting_timer_trigger = false
				var anchor := {
					"id": "orbit_star_core",
					"name": "公转脉动星核",
					"style": "orb",
					"is_laser": false,
					"is_orbit_anchor": true,
					"damage": 7.0 * float(gctx.pas_dmg_mul),
					"speed": 480.0,
					"range": 480.0,
					"radius": 8.0,
					"size_mul": 1.0,
					"color": "b784ff",
					"glow": true,
					"light_radius": maxf(light_radius, 86.0),
					"pierce": 99,
					"bounce": 0,
					"homing": 0.0,
					"aoe": 0.0,
					"dot_dps": 0.0,
					"corrupt": 0,
					"shred": 0,
					"slow": 0.0,
					"lifesteal": 0.0,
					"coins_on_kill": 0,
					"crit_chance": clampf(crit_add, 0.0, 1.0),
					"crit_mult": crit_mult,
					"vs_exposed_mul": 1.0,
					"execute_ratio": 0.0,
					"count": 1,
					"spread_deg": 0.0,
					"ring_360": false,
					"split_on_hit": 0,
					"split_on_end": 0,
					"orbit": true,
					"orbit_radius": orbit_radius,
					"orbit_duration": maxf(orbit_duration, 5.2),
					"boomerang": false,
					"wave_amp": 0.0,
					"chain_lightning": 0,
					"pull_radius": 0.0,
					"pull_strength": 0.0,
					"poison_pool": false,
					"fire_pool": false,
					"back_shot": false,
					"burst_repeat": 1,
					"bounce_dmg_mul": 1.0,
					"pierce_dmg_mul": 1.0,
					"erase_enemy_bullets": true,
					"freeze_dur": 0.0,
					"teleport_strike": false,
					"mine_hover": false,
					"kill_burst": 0,
					"aberration_scale": false,
					"shockwave": false,
					"on_hit_spawn": {},
					"on_end_spawn": {},
					"on_kill_spawn": {},
					"on_timer_spawn": proj_entry,
					"on_crit_spawn": {},
					"on_bounce_spawn": {},
				}
				projectiles.append(anchor)
			elif waiting_timer_trigger and not projectiles.is_empty():
				projectiles[-1]["on_timer_spawn"] = proj_entry
				waiting_timer_trigger = false
			else:
				waiting_hit_trigger = false
				waiting_end_trigger = false
				waiting_kill_trigger = false
				waiting_timer_trigger = false
				waiting_crit_trigger = false
				waiting_bounce_trigger = false
				waiting_hurt_trigger = false
				waiting_dash_trigger = false
				waiting_every_n = 0
				pending_orbit_anchor = false
				projectiles.append(proj_entry)
				last_spell_kind = "projectile"
				last_bound_proj = {}
			continue

		if sk == "summon":
			tail_mods.clear()
			saved_trigger_tail_mods.clear()
			var a_s := amp_next
			var sum_split := mini(extra_split + split_next, 5)
			amp_next = 1.0
			split_next = 0
			var cap_bonus := int(gctx.get("summon_cap_plus", 0))
			var eff_sz_s := clampf(size_mul, 0.7, 2.4)
			var eff_aoe_s := extra_aoe * aoe_mul * clampf(eff_sz_s, 0.75, 2.2) if extra_aoe > 0.0 else 0.0
			var eff_dmg_mul_s := dmg_mul if dmg_mul <= 3.0 else 3.0 + (dmg_mul - 3.0) * 0.45
			var s_style := str(sp.get("attack_style", "bolt"))
			var s_batch := 1
			var s_cap := int(sp.get("max_cap", 8)) + cap_bonus
			var s_range := float(sp.get("range", 260.0)) * range_mul
			if sum_split >= 2 and s_style in ["melee_cleave", "melee_spin", "kamikaze", "black_hole", "echo_nova"]:
				s_batch += 1
				s_cap += 1
				s_range *= 1.15
			var s_mods := {
				"homing": clampf(extra_homing, 0.0, 1.0),
				"pierce": extra_pierce,
				"bounce": extra_bounce,
				"split_on_hit": mini(split_on_hit, 6),
				"split_on_end": mini(split_on_end, 6),
				"chain_lightning": mini(chain_lightning, 6),
				"poison_pool": poison_pool,
				"fire_pool": fire_pool,
				"pull_radius": pull_radius * clampf(eff_sz_s, 0.7, 2.0) if pull_radius > 0.0 else 0.0,
				"pull_strength": pull_strength,
				"aoe": eff_aoe_s,
				"freeze_dur": freeze_dur,
				"slow": slow_val,
				"corrupt": extra_corrupt + int(gctx.get("passive_corrupt", 0)),
				"dot_dps": extra_dot_dps,
				"burst_repeat": burst_repeat,
				"lifesteal": lifesteal,
				"kill_burst": mini(kill_burst, 6),
				"shockwave": shockwave,
				"erase_enemy_bullets": erase_enemy_bullets,
				"boomerang": boomerang,
				"wave_amp": wave_amp,
				"crit_chance": clampf(crit_add, 0.0, 1.0),
				"crit_mult": crit_mult,
				"vs_exposed_mul": vs_exposed_mul,
				"execute_ratio": execute_ratio,
				"coins_on_kill": coins_on_kill,
				"speed_mul": speed_mul,
			}
			var sum_entry := {
				"summon_id": str(sp.get("summon_id", "tentacle")),
				"ai_role": str(sp.get("ai_role", "default")),
				"attack_style": s_style,
				"flying": bool(sp.get("flying", false)),
				"name": str(sp.get("name", item.get("name", "造物"))),
				"hp": float(sp.get("hp", 50.0)) * a_s * clampf(eff_sz_s, 0.8, 2.0),
				"attack_interval": maxf(float(sp.get("attack_interval", 1.25)) * interval_mul, 0.45),
				"damage": (float(sp.get("damage", 14.0)) + maxf(float(gctx.base_damage) - 10.0, 0.0) * 0.45 + dmg_add * 0.4) * eff_dmg_mul_s * float(gctx.pas_dmg_mul) * a_s,
				"duration": float(sp.get("duration", 16.0)),
				"max_cap": s_cap,
				"spawn_batch": s_batch,
				"glow": bool(sp.get("glow", false)) or extra_glow,
				"light_radius": maxf(float(sp.get("light_radius", 0.0)), light_radius),
				"color": str(sp.get("color", "9cc4ff")),
				"speed": float(sp.get("speed", 100.0)) * (1.0 + clampf(extra_homing * 0.25, 0.0, 0.25)),
				"range": s_range,
				"size_mul": eff_sz_s,
				"multicast": sum_split,
				"orbit_mode": orbit or str(sp.get("ai_role", "")) == "watcher",
				"mods": s_mods,
				"on_attack_spawn": {},
				"on_death_spawn": {},
				"on_attack_summon": {},
				"on_death_summon": {},
			}
			if waiting_hit_trigger or waiting_kill_trigger or waiting_end_trigger or waiting_crit_trigger:
				var proc := sum_entry.duplicate(true)
				proc["duration"] = 5.0
				proc["max_cap"] = 4 + cap_bonus
				proc["disposable"] = true
				proc["inherits_payload"] = false
				if not projectiles.is_empty():
					if waiting_hit_trigger or waiting_crit_trigger:
						projectiles[-1]["on_hit_summon"] = proc
					else:
						projectiles[-1]["on_kill_summon"] = proc
				elif not summons.is_empty():
					var parent_s: Dictionary = summons[-1]
					if waiting_kill_trigger or waiting_end_trigger or str(parent_s.get("attack_style", "")) == "kamikaze":
						parent_s["on_death_summon"] = proc
					else:
						parent_s["on_attack_summon"] = proc
				elif not revolver_mode:
					summons.append(sum_entry)
					last_spell_kind = "summon"
					last_bound_proj = {}
				proc_summons.append(proc)
				waiting_hit_trigger = false
				waiting_kill_trigger = false
				waiting_end_trigger = false
				waiting_timer_trigger = false
				waiting_crit_trigger = false
			elif not revolver_mode:
				summons.append(sum_entry)
				last_spell_kind = "summon"
				last_bound_proj = {}

	# Pass 3: Tail-modifier backfill (modifiers placed after the last top-level spell still enhance it)
	if not saved_trigger_tail_mods.is_empty():
		tail_mods = saved_trigger_tail_mods + tail_mods
		saved_trigger_tail_mods.clear()
	if not tail_mods.is_empty():
		_apply_tail_modifiers(projectiles, summons, tail_mods, dmg_mul, gctx)

	# Pass 4: Smooth high-multishot saturation (1-3 shots stay 100%, 4+ shots scale sub-linearly)
	for raw_p in projectiles:
		_apply_multishot_diminishing(raw_p as Dictionary)

	return {
		"projectiles": projectiles,
		"summons": summons,
		"proc_summons": proc_summons,
		"dash_triggers": dash_triggers,
		"hurt_triggers": hurt_triggers,
		"every_n_triggers": every_n_triggers,
		"mods": {
			"dmg_add": dmg_add,
			"dmg_mul": dmg_mul,
			"crit_add": crit_add,
			"crit_mult": crit_mult,
			"extra_split": extra_split,
			"extra_pierce": extra_pierce,
			"extra_bounce": extra_bounce,
			"extra_homing": extra_homing,
			"extra_glow": extra_glow,
			"light_radius": light_radius,
			"slow_val": slow_val,
			"vs_exposed_mul": vs_exposed_mul,
			"execute_ratio": execute_ratio,
			"lifesteal": lifesteal,
			"coins_on_kill": coins_on_kill,
		},
		"interval_mul": interval_mul,
		"vent_per_cast": vent_per_cast,
		"vent_on_kill": vent_on_kill,
		"on_fire_armor": on_fire_armor,
		"hp_cost": hp_cost,
	}


static func _apply_multishot_diminishing(p: Dictionary) -> void:
	if p.is_empty():
		return
	var cnt := int(p.get("count", 1))
	if cnt >= 4:
		var scale_f := (3.0 + float(cnt - 3) * 0.55) / float(cnt)
		p["damage"] = maxf(float(p.get("damage", 12.0)) * scale_f, 4.0)
	if int(p.get("burst_repeat", 1)) >= 2:
		p["damage"] = maxf(float(p.get("damage", 12.0)) * 0.78, 4.0)
	for sub_k in ["on_hit_spawn", "on_end_spawn", "on_kill_spawn", "on_timer_spawn", "on_crit_spawn", "on_bounce_spawn"]:
		var sub = p.get(sub_k, {})
		if sub is Dictionary and not (sub as Dictionary).is_empty():
			_apply_multishot_diminishing(sub as Dictionary)


static func _apply_tail_modifiers(projectiles: Array, summons: Array, tail_mods: Array, total_dmg_mul: float, gctx: Dictionary) -> void:
	var t_dmg_add := 0.0
	var t_dmg_mul := 1.0
	var t_crit := 0.0
	var t_split := 0
	var t_pierce := 0
	var t_bounce := 0
	var t_homing := 0.0
	var t_slow := 0.0
	var t_lifesteal := 0.0
	var t_coins := 0
	var t_spread_add := 0.0
	var t_spread_mul := 1.0
	var t_ring_360 := false
	var t_size_mul := 1.0
	var t_aoe_mul := 1.0
	var t_extra_aoe := 0.0
	var t_range_mul := 1.0
	var t_speed_mul := 1.0
	var t_split_on_hit := 0
	var t_split_on_end := 0
	var t_orbit := false
	var t_orbit_radius := 76.0
	var t_orbit_duration := 4.2
	var t_boomerang := false
	var t_wave_amp := 0.0
	var t_chain_lightning := 0
	var t_pull_radius := 0.0
	var t_pull_strength := 0.0
	var t_poison_pool := false
	var t_fire_pool := false
	var t_dot_dps := 0.0
	var t_corrupt := 0
	var t_glow := false
	var t_light_radius := 0.0
	var t_back_shot := false
	var t_burst_repeat := 1
	var t_bounce_dmg_mul := 1.0
	var t_pierce_dmg_mul := 1.0
	var t_erase_bullets := false
	var t_freeze_dur := 0.0
	var t_teleport_strike := false
	var t_mine_hover := false
	var t_kill_burst := 0
	var t_aberration_scale := false
	var t_shockwave := false

	for raw_tm in tail_mods:
		var tm: Dictionary = raw_tm
		var sp: Dictionary = tm.get("sp", {})
		var a := float(tm.get("amp", 1.0))
		t_dmg_add += float(sp.get("add_damage", 0.0)) * a
		if sp.has("dmg_mul"):
			t_dmg_mul *= (1.0 + (float(sp.get("dmg_mul", 1.0)) - 1.0) * a)
		if sp.has("per_fusion_dmg"):
			t_dmg_mul *= (1.0 + float(gctx.get("fusion_count", 0)) * float(sp.get("per_fusion_dmg", 0.0)) * a)
		if sp.has("speed_mul"):
			t_speed_mul *= float(sp.get("speed_mul", 1.0))
		t_crit += float(sp.get("crit_bonus", 0.0)) * a
		t_split += int(sp.get("split", 0)) + int(sp.get("multicast", 0)) + int(sp.get("split_next", 0))
		t_pierce += int(sp.get("pierce", 0))
		t_bounce += int(sp.get("bounce", 0))
		t_homing += float(sp.get("homing", 0.0))
		t_slow = maxf(t_slow, float(sp.get("slow", 0.0)))
		t_coins += int(sp.get("coins_on_kill", 0))
		t_lifesteal += float(sp.get("lifesteal", 0.0))
		t_spread_add += float(sp.get("spread_deg", 0.0))
		if sp.has("spread_mul"):
			t_spread_mul *= float(sp.get("spread_mul", 1.0))
		if bool(sp.get("ring_360", false)):
			t_ring_360 = true
		if sp.has("size_mul"):
			t_size_mul = clampf(t_size_mul * float(sp.get("size_mul", 1.0)), 0.45, 3.2)
		if sp.has("aoe_mul"):
			t_aoe_mul = clampf(t_aoe_mul * float(sp.get("aoe_mul", 1.0)), 0.5, 3.0)
		t_extra_aoe += float(sp.get("extra_aoe", 0.0)) * a
		if sp.has("range_mul"):
			t_range_mul = clampf(t_range_mul * float(sp.get("range_mul", 1.0)), 0.45, 2.5)
		t_split_on_hit = mini(t_split_on_hit + int(sp.get("split_on_hit", 0)), 6)
		t_split_on_end = mini(t_split_on_end + int(sp.get("split_on_end", 0)), 6)
		if bool(sp.get("orbit", false)):
			t_orbit = true
			t_orbit_radius = maxf(t_orbit_radius, float(sp.get("orbit_radius", 78.0)))
			t_orbit_duration = maxf(t_orbit_duration, float(sp.get("orbit_duration", 4.2)))
		if bool(sp.get("boomerang", false)):
			t_boomerang = true
		t_wave_amp = maxf(t_wave_amp, float(sp.get("wave_amp", 0.0)))
		t_chain_lightning = mini(t_chain_lightning + int(sp.get("chain_lightning", 0)), 6)
		if float(sp.get("pull_radius", 0.0)) > 0.0:
			t_pull_radius = maxf(t_pull_radius, float(sp.get("pull_radius", 0.0)))
			t_pull_strength = maxf(t_pull_strength, float(sp.get("pull_strength", 160.0)))
		if bool(sp.get("poison_pool", false)):
			t_poison_pool = true
		if bool(sp.get("fire_pool", false)):
			t_fire_pool = true
		t_dot_dps += float(sp.get("dot_dps", 0.0)) * a
		t_corrupt += int(sp.get("corrupt", 0))
		if bool(sp.get("back_shot", false)):
			t_back_shot = true
		if int(sp.get("burst_repeat", 0)) > 1:
			t_burst_repeat = maxi(t_burst_repeat, int(sp.get("burst_repeat", 1)))
		if float(sp.get("bounce_dmg_mul", 1.0)) > 1.0:
			t_bounce_dmg_mul = maxf(t_bounce_dmg_mul, float(sp.get("bounce_dmg_mul", 1.0)))
		if float(sp.get("pierce_dmg_mul", 1.0)) > 1.0:
			t_pierce_dmg_mul = maxf(t_pierce_dmg_mul, float(sp.get("pierce_dmg_mul", 1.0)))
		if bool(sp.get("erase_enemy_bullets", false)):
			t_erase_bullets = true
		t_freeze_dur = maxf(t_freeze_dur, float(sp.get("freeze_dur", 0.0)))
		if bool(sp.get("teleport_strike", false)):
			t_teleport_strike = true
		if bool(sp.get("mine_hover", false)):
			t_mine_hover = true
		t_kill_burst = mini(t_kill_burst + int(sp.get("kill_burst", 0)), 6)
		if bool(sp.get("aberration_scale", false)):
			t_aberration_scale = true
		if bool(sp.get("shockwave", false)):
			t_shockwave = true
		if bool(sp.get("glow", false)):
			t_glow = true
			t_light_radius = maxf(t_light_radius, float(sp.get("light_radius", 70.0)))

	var eff_t_mul := t_dmg_mul if t_dmg_mul <= 2.4 else 2.4 + (t_dmg_mul - 2.4) * 0.40
	var pas_dmg_mul := float(gctx.get("pas_dmg_mul", 1.0))
	for raw_p in projectiles:
		var p: Dictionary = raw_p
		if bool(p.get("is_orbit_anchor", false)) and not (p.get("on_timer_spawn", {}) as Dictionary).is_empty():
			var child_arr: Array = [p["on_timer_spawn"]]
			_apply_tail_modifiers(child_arr, [], tail_mods, total_dmg_mul, gctx)
			continue
		var prev_cnt := int(p.get("count", 1))
		var new_cnt := mini(prev_cnt + t_split, 12)
		var added_spread := (minf(10.0 * float(new_cnt - 1), 48.0) - minf(10.0 * float(prev_cnt - 1), 48.0)) + t_spread_add
		p["count"] = new_cnt
		p["spread_deg"] = clampf((float(p.get("spread_deg", 0.0)) + added_spread) * t_spread_mul, 0.0, 360.0)
		p["ring_360"] = bool(p.get("ring_360", false)) or t_ring_360
		p["damage"] = maxf(float(p.get("damage", 12.0)) * eff_t_mul + t_dmg_add * pas_dmg_mul * total_dmg_mul, 4.0)
		p["speed"] = float(p.get("speed", 560.0)) * t_speed_mul
		p["range"] = float(p.get("range", 500.0)) * t_range_mul
		var new_sz := clampf(float(p.get("size_mul", 1.0)) * t_size_mul, 0.45, 3.2)
		p["size_mul"] = new_sz
		p["radius"] = clampf(float(p.get("radius", 6.0)) * t_size_mul, 3.0, 26.0)
		var prev_aoe := float(p.get("aoe", 0.0))
		var p_aoe := prev_aoe + t_extra_aoe
		if p_aoe > 0.0:
			var aoe_scale := t_aoe_mul * (clampf(new_sz, 0.75, 2.2) if prev_aoe <= 0.0 else clampf(t_size_mul, 0.75, 2.2))
			p_aoe *= aoe_scale
		p["aoe"] = p_aoe
		p["crit_chance"] = clampf(float(p.get("crit_chance", 0.0)) + t_crit, 0.0, 1.0)
		p["pierce"] = int(p.get("pierce", 0)) + t_pierce
		p["bounce"] = int(p.get("bounce", 0)) + t_bounce
		p["homing"] = clampf(float(p.get("homing", 0.0)) + t_homing, 0.0, 1.0)
		p["slow"] = maxf(float(p.get("slow", 0.0)), t_slow)
		p["lifesteal"] = float(p.get("lifesteal", 0.0)) + t_lifesteal
		p["coins_on_kill"] = int(p.get("coins_on_kill", 0)) + t_coins
		p["split_on_hit"] = mini(int(p.get("split_on_hit", 0)) + t_split_on_hit, 6)
		p["split_on_end"] = mini(int(p.get("split_on_end", 0)) + t_split_on_end, 6)
		if t_orbit:
			p["orbit"] = true
			p["orbit_radius"] = maxf(float(p.get("orbit_radius", 76.0)), t_orbit_radius)
			p["orbit_duration"] = maxf(float(p.get("orbit_duration", 4.2)), t_orbit_duration)
		if t_boomerang:
			p["boomerang"] = true
		p["wave_amp"] = maxf(float(p.get("wave_amp", 0.0)), t_wave_amp)
		p["chain_lightning"] = mini(int(p.get("chain_lightning", 0)) + t_chain_lightning, 6)
		var prev_pull := float(p.get("pull_radius", 0.0))
		if prev_pull > 0.0 or t_pull_radius > 0.0:
			var base_pull := maxf(prev_pull, t_pull_radius)
			p["pull_radius"] = base_pull * (clampf(new_sz, 0.7, 2.0) if prev_pull <= 0.0 else clampf(t_size_mul, 0.7, 2.0))
			p["pull_strength"] = maxf(float(p.get("pull_strength", 0.0)), t_pull_strength)
		if t_poison_pool:
			p["poison_pool"] = true
		if t_fire_pool:
			p["fire_pool"] = true
		p["dot_dps"] = float(p.get("dot_dps", 0.0)) + t_dot_dps
		p["corrupt"] = int(p.get("corrupt", 0)) + t_corrupt
		if t_back_shot:
			p["back_shot"] = true
		p["burst_repeat"] = maxi(int(p.get("burst_repeat", 1)), t_burst_repeat)
		p["bounce_dmg_mul"] = maxf(float(p.get("bounce_dmg_mul", 1.0)), t_bounce_dmg_mul)
		p["pierce_dmg_mul"] = maxf(float(p.get("pierce_dmg_mul", 1.0)), t_pierce_dmg_mul)
		if t_erase_bullets:
			p["erase_enemy_bullets"] = true
		p["freeze_dur"] = maxf(float(p.get("freeze_dur", 0.0)), t_freeze_dur)
		if t_teleport_strike:
			p["teleport_strike"] = true
		if t_mine_hover:
			p["mine_hover"] = true
		p["kill_burst"] = mini(int(p.get("kill_burst", 0)) + t_kill_burst, 6)
		if t_aberration_scale:
			p["aberration_scale"] = true
		if t_shockwave:
			p["shockwave"] = true
		if t_glow:
			p["glow"] = true
			p["light_radius"] = maxf(float(p.get("light_radius", 0.0)), t_light_radius)

	for raw_s in summons:
		var s: Dictionary = raw_s
		var new_s_sz := clampf(float(s.get("size_mul", 1.0)) * t_size_mul, 0.7, 2.4)
		s["size_mul"] = new_s_sz
		s["hp"] = float(s.get("hp", 50.0)) * clampf(t_size_mul, 0.8, 2.0)
		s["damage"] = (float(s.get("damage", 14.0)) + t_dmg_add * 0.4 * pas_dmg_mul * total_dmg_mul) * eff_t_mul
		s["range"] = float(s.get("range", 260.0)) * t_range_mul
		s["multicast"] = mini(int(s.get("multicast", 0)) + t_split, 5)
		if t_split >= 2 and str(s.get("attack_style", "bolt")) in ["melee_cleave", "melee_spin", "kamikaze", "black_hole", "echo_nova"]:
			s["spawn_batch"] = mini(int(s.get("spawn_batch", 1)) + 1, 4)
			s["max_cap"] = int(s.get("max_cap", 5)) + 1
			s["range"] = float(s.range) * 1.15
		if t_glow:
			s["glow"] = true
			s["light_radius"] = maxf(float(s.get("light_radius", 0.0)), t_light_radius)
		if t_orbit:
			s["orbit_mode"] = true
		var sm: Dictionary = s.get("mods", {})
		sm["homing"] = clampf(float(sm.get("homing", 0.0)) + t_homing, 0.0, 1.0)
		sm["pierce"] = int(sm.get("pierce", 0)) + t_pierce
		sm["bounce"] = int(sm.get("bounce", 0)) + t_bounce
		sm["split_on_hit"] = mini(int(sm.get("split_on_hit", 0)) + t_split_on_hit, 6)
		sm["split_on_end"] = mini(int(sm.get("split_on_end", 0)) + t_split_on_end, 6)
		sm["chain_lightning"] = mini(int(sm.get("chain_lightning", 0)) + t_chain_lightning, 6)
		if t_poison_pool:
			sm["poison_pool"] = true
		if t_fire_pool:
			sm["fire_pool"] = true
		if float(sm.get("pull_radius", 0.0)) > 0.0 or t_pull_radius > 0.0:
			sm["pull_radius"] = maxf(float(sm.get("pull_radius", 0.0)), t_pull_radius) * clampf(t_size_mul, 0.7, 2.0)
			sm["pull_strength"] = maxf(float(sm.get("pull_strength", 0.0)), t_pull_strength)
		sm["aoe"] = (float(sm.get("aoe", 0.0)) + t_extra_aoe) * (t_aoe_mul if (float(sm.get("aoe", 0.0)) + t_extra_aoe) > 0.0 else 1.0)
		sm["freeze_dur"] = maxf(float(sm.get("freeze_dur", 0.0)), t_freeze_dur)
		sm["slow"] = maxf(float(sm.get("slow", 0.0)), t_slow)
		sm["corrupt"] = int(sm.get("corrupt", 0)) + t_corrupt
		sm["dot_dps"] = float(sm.get("dot_dps", 0.0)) + t_dot_dps
		sm["burst_repeat"] = maxi(int(sm.get("burst_repeat", 1)), t_burst_repeat)
		sm["lifesteal"] = float(sm.get("lifesteal", 0.0)) + t_lifesteal
		sm["kill_burst"] = mini(int(sm.get("kill_burst", 0)) + t_kill_burst, 6)
		if t_shockwave:
			sm["shockwave"] = true
		if t_erase_bullets:
			sm["erase_enemy_bullets"] = true
		if t_boomerang:
			sm["boomerang"] = true
		sm["wave_amp"] = maxf(float(sm.get("wave_amp", 0.0)), t_wave_amp)
		sm["crit_chance"] = clampf(float(sm.get("crit_chance", 0.0)) + t_crit, 0.0, 1.0)
		sm["coins_on_kill"] = int(sm.get("coins_on_kill", 0)) + t_coins
		sm["speed_mul"] = float(sm.get("speed_mul", 1.0)) * t_speed_mul
		s["mods"] = sm
		for sub_s_key in ["on_attack_summon", "on_death_summon"]:
			var sub_s = s.get(sub_s_key, {})
			if sub_s is Dictionary and not (sub_s as Dictionary).is_empty():
				_apply_tail_modifiers([], [sub_s], tail_mods, total_dmg_mul, gctx)


static func _merge_stream_globals(plan: Dictionary, stream: Dictionary, secondary := false) -> void:
	if not secondary:
		plan["interval"] = maxf(float(plan.interval) * float(stream.interval_mul), 0.25)
	plan["vent_per_cast"] = float(plan.vent_per_cast) + float(stream.vent_per_cast)
	plan["vent_on_kill"] = float(plan.vent_on_kill) + float(stream.vent_on_kill)
	plan["on_fire_armor"] = mini(int(plan.on_fire_armor) + int(stream.on_fire_armor), 20)
	plan["hp_cost_per_cast"] = int(plan.hp_cost_per_cast) + int(stream.hp_cost)
	var dt_arr: Array = plan.dash_triggers
	for d in stream.dash_triggers:
		dt_arr.append(d)
	var ht_arr: Array = plan.hurt_triggers
	for h in stream.get("hurt_triggers", []):
		ht_arr.append(h)
	var en_arr: Array = plan.every_n_triggers
	for en in stream.get("every_n_triggers", []):
		en_arr.append(en)
	if not bool(plan.get("is_dual_face", false)):
		var bp_arr: Array = plan.back_projectiles
		for fp in stream.get("projectiles", []):
			if bool((fp as Dictionary).get("back_shot", false)):
				bp_arr.append((fp as Dictionary).duplicate(true))


static func _fallback_projectile(gctx: Dictionary, mods: Dictionary, scale: float) -> Dictionary:
	var dmg := (float(gctx.base_damage) + float(mods.get("dmg_add", 0.0))) * float(mods.get("dmg_mul", 1.0)) * float(gctx.pas_dmg_mul) * scale
	return {
		"id": "fallback_shot",
		"name": "基础弹丸",
		"style": "bullet",
		"damage": maxf(dmg, 5.0),
		"speed": 580.0 * float(gctx.speed_mul),
		"range": 480.0,
		"radius": 6.0,
		"color": "e6c98a",
		"glow": bool(mods.get("extra_glow", false)),
		"light_radius": float(mods.get("light_radius", 0.0)),
		"pierce": int(mods.get("extra_pierce", 0)),
		"bounce": int(mods.get("extra_bounce", 0)),
		"homing": clampf(float(mods.get("extra_homing", 0.0)), 0.0, 1.0),
		"aoe": 0.0,
		"dot_dps": 0.0,
		"corrupt": int(gctx.get("passive_corrupt", 0)),
		"shred": 0,
		"slow": float(mods.get("slow_val", 0.0)),
		"lifesteal": float(mods.get("lifesteal", 0.0)),
		"coins_on_kill": int(mods.get("coins_on_kill", 0)),
		"crit_chance": clampf(float(mods.get("crit_add", 0.05)), 0.0, 1.0),
		"crit_mult": float(mods.get("crit_mult", 2.0)),
		"vs_exposed_mul": float(mods.get("vs_exposed_mul", 1.0)),
		"execute_ratio": float(mods.get("execute_ratio", 0.0)),
		"count": 1 + int(mods.get("extra_split", 0)),
		"spread_deg": minf(8.0 * float(int(mods.get("extra_split", 0))), 36.0),
		"on_hit_spawn": {},
		"on_kill_spawn": {},
	}


static func _collect_passives(passive_defs: Array, context: Dictionary) -> Dictionary:
	var out := {
		"passive_dmg_mul": 1.0,
		"passive_crit_add": 0.0,
		"passive_crit_mult_add": 0.0,
		"passive_interval_mul": 1.0,
		"cap_locked_99": false,
		"aberrant_kill_heal": 0,
		"aberrant_kill_tithe_coins": 0,
		"aberrant_kill_tithe_scrap": 0,
		"lifesteal_bonus": 0.0,
		"on_fire_armor": 0,
		"dot_dps_bonus": 0.0,
		"dash_bomb": 0.0,
		"dash_clear_bullets": false,
		"dash_lightning": 0.0,
		"dash_cd_mul": float(context.get("meta_dash_cd_mul", 1.0)),
		"move_speed_mul": 1.0,
		"every_n_cast_lightning": [],
		"every_n_cast_nova": [],
		"every_n_cast_vent": [],
		"on_kill_explode_chance": 0.0,
		"on_kill_explode_dmg": 0.0,
		"on_kill_blood_orb_chance": 0.0,
		"on_kill_haste_dur": 0.0,
		"on_kill_coins": 0,
		"on_hurt_time_slow": 0.0,
		"on_hurt_nova_dmg": 0.0,
		"aegis_shield_cd": 0.0,
		"room_start_shield": int(context.get("meta_start_armor", 0)),
		"room_clear_heal": 0,
		"crit_lightning": 0,
		"crit_vent": 0.0,
		"crit_freeze": 0.0,
		"cone_expand_angle": 0.0,
		"cone_expand_range": 0.0,
		"dark_ambush_mul": 1.0,
		"exposed_bonus": float(context.get("meta_exposed_bonus", 0.0)),
		"aberration_lifesteal": 0.0,
		"aberration_speed": 0.0,
		"aberration_gain_mul": 1.0,
		"summon_cap_plus": 0,
		"summon_death_bomb": 0.0,
		"crate_bonus": 0,
		"passive_corrupt": 0,
		"corrupt_burst_bonus": 0.0,
		"crit_grant_armor": 0,
		"crit_shred_armor": 0.0,
		"reward_reroll_plus": 0,
	}
	var floor_num := int(context.get("floor_num", 1))
	for item in passive_defs:
		if not (item is Dictionary) or item.is_empty():
			continue
		for eff in item.get("effects", []):
			var etype := str(eff.get("type", ""))
			match etype:
				"add_damage":
					out["passive_dmg_mul"] = float(out.passive_dmg_mul) + float(eff.get("value", 0.0)) * 0.02
				"mul_damage":
					out["passive_dmg_mul"] = float(out.passive_dmg_mul) * float(eff.get("value", 1.0))
				"add_crit":
					out["passive_crit_add"] = float(out.passive_crit_add) + float(eff.get("value", 0.0))
				"add_crit_mult", "mul_crit_damage":
					out["passive_crit_mult_add"] = float(out.passive_crit_mult_add) + float(eff.get("value", 0.0))
				"mul_interval":
					out["passive_interval_mul"] = float(out.passive_interval_mul) * float(eff.get("value", 1.0))
				"lifesteal_ratio":
					out["lifesteal_bonus"] = float(out.lifesteal_bonus) + float(eff.get("ratio", eff.get("value", 0.0)))
				"combat_start_armor", "room_start_shield":
					out["room_start_shield"] = int(out.room_start_shield) + int(eff.get("value", 0))
				"dot_dps_bonus":
					out["dot_dps_bonus"] = float(out.dot_dps_bonus) + float(eff.get("value", 0.0))
				"floor_scaling_bonus":
					out["passive_dmg_mul"] = float(out.passive_dmg_mul) * (1.0 + float(maxi(floor_num - 1, 0)) * float(eff.get("per_floor", 0.04)))
				"lock_aberration_cap":
					out["cap_locked_99"] = true
				"aberrant_kill_heal":
					out["aberrant_kill_heal"] = int(out.aberrant_kill_heal) + int(eff.get("value", 2))
				"aberrant_kill_tithe":
					out["aberrant_kill_tithe_coins"] = int(out.aberrant_kill_tithe_coins) + int(eff.get("coins", 8))
					out["aberrant_kill_tithe_scrap"] = int(out.aberrant_kill_tithe_scrap) + int(eff.get("scrap", 1))
				"dash_bomb":
					out["dash_bomb"] = float(out.dash_bomb) + float(eff.get("value", 22.0))
				"dash_clear_bullets":
					out["dash_clear_bullets"] = true
				"dash_lightning":
					out["dash_lightning"] = mini(int(out.dash_lightning) + int(eff.get("value", 2)), 4)
				"dash_cd_mul":
					out["dash_cd_mul"] = clampf(float(out.dash_cd_mul) * float(eff.get("value", 0.88)), 0.45, 1.2)
				"move_speed_mul":
					out["move_speed_mul"] = clampf(float(out.move_speed_mul) * float(eff.get("value", 1.08)), 0.7, 1.8)
				"every_n_cast_lightning":
					(out.every_n_cast_lightning as Array).append({"n": maxi(int(eff.get("every", eff.get("n", 4))), 2), "dmg": float(eff.get("damage", eff.get("value", 20.0)))})
				"every_n_cast_nova":
					(out.every_n_cast_nova as Array).append({"n": maxi(int(eff.get("every", eff.get("n", 4))), 2), "dmg": float(eff.get("damage", eff.get("value", 20.0))), "radius": float(eff.get("radius", 130.0))})
				"every_n_cast_vent":
					(out.every_n_cast_vent as Array).append({"n": maxi(int(eff.get("every", eff.get("n", 3))), 2), "vent": float(eff.get("value", 4.5))})
				"on_kill_explode":
					out["on_kill_explode_chance"] = minf(float(out.on_kill_explode_chance) + float(eff.get("chance", 1.0)), 1.0)
					out["on_kill_explode_dmg"] = float(out.on_kill_explode_dmg) + float(eff.get("value", 22.0))
				"on_kill_blood_orb":
					out["on_kill_blood_orb_chance"] = minf(float(out.on_kill_blood_orb_chance) + float(eff.get("value", eff.get("chance", 0.20))), 0.75)
				"on_kill_haste":
					out["on_kill_haste_dur"] = maxf(float(out.on_kill_haste_dur), float(eff.get("value", 2.2)))
				"on_kill_coins", "coins_on_kill":
					out["on_kill_coins"] = int(out.on_kill_coins) + int(eff.get("value", 3))
				"on_hurt_time_slow":
					out["on_hurt_time_slow"] = maxf(float(out.on_hurt_time_slow), float(eff.get("value", 1.6)))
				"on_hurt_nova":
					out["on_hurt_nova_dmg"] = float(out.on_hurt_nova_dmg) + float(eff.get("value", 20.0))
				"aegis_shield_cd":
					var cd_v := float(eff.get("value", 18.0))
					var cur_aegis := float(out.aegis_shield_cd)
					out["aegis_shield_cd"] = cd_v if cur_aegis <= 0.0 else minf(cur_aegis, cd_v)
				"room_clear_heal":
					out["room_clear_heal"] = int(out.room_clear_heal) + int(eff.get("value", 4))
				"crit_lightning":
					out["crit_lightning"] = mini(int(out.crit_lightning) + int(eff.get("value", 1)), 4)
				"crit_vent":
					out["crit_vent"] = float(out.crit_vent) + float(eff.get("value", 2.5))
				"crit_freeze":
					out["crit_freeze"] = maxf(float(out.crit_freeze), float(eff.get("value", 0.65)))
				"cone_expand":
					out["cone_expand_angle"] = float(out.cone_expand_angle) + float(eff.get("angle", 10.0))
					out["cone_expand_range"] = float(out.cone_expand_range) + float(eff.get("range", 35.0))
				"dark_ambush_mul":
					out["dark_ambush_mul"] = float(out.dark_ambush_mul) * float(eff.get("value", 1.25))
				"exposed_bonus":
					out["exposed_bonus"] = float(out.exposed_bonus) + float(eff.get("value", 0.12))
				"aberration_lifesteal":
					out["aberration_lifesteal"] = float(out.aberration_lifesteal) + float(eff.get("value", 0.05))
				"aberration_speed":
					out["aberration_speed"] = float(out.aberration_speed) + float(eff.get("value", 0.12))
				"aberration_gain_mul":
					out["aberration_gain_mul"] = clampf(float(out.aberration_gain_mul) * float(eff.get("value", 0.88)), 0.55, 1.5)
				"summon_cap_plus":
					out["summon_cap_plus"] = mini(int(out.summon_cap_plus) + int(eff.get("value", 1)), 6)
				"summon_death_bomb":
					out["summon_death_bomb"] = float(out.summon_death_bomb) + float(eff.get("value", 18.0))
				"crate_bonus":
					out["crate_bonus"] = float(out.crate_bonus) + float(eff.get("value", 0.5))
				"apply_corrupt":
					out["passive_corrupt"] = int(out.passive_corrupt) + int(eff.get("value", 1))
				"corrupt_burst_bonus":
					out["corrupt_burst_bonus"] = float(out.corrupt_burst_bonus) + float(eff.get("value", 1.0))
				"chain_length_dmg":
					var f_slots := int(context.get("filled_slots", 0))
					out["passive_dmg_mul"] = float(out.passive_dmg_mul) * (1.0 + float(f_slots) * 0.04 * float(eff.get("value", 1.0)))
				"coins_to_damage":
					var r_coins := int(context.get("run_coins", 0))
					var c_bonus := minf(float(int(r_coins / 35)) * 0.04, 0.40) * float(eff.get("value", 1.0))
					out["passive_dmg_mul"] = float(out.passive_dmg_mul) * (1.0 + c_bonus)
				"crit_grant_armor":
					out["crit_grant_armor"] = int(out.crit_grant_armor) + int(eff.get("value", 2))
				"crit_shred_armor":
					out["crit_shred_armor"] = float(out.crit_shred_armor) + float(eff.get("value", 5.0))
				"reward_reroll_plus":
					out["reward_reroll_plus"] = mini(int(out.reward_reroll_plus) + int(eff.get("value", 1)), 2)
	return out


static func _collect_fusions(weapon: Dictionary, chain_defs: Array, fusions: Array) -> Array:
	var tag_set := {}
	for t in weapon.get("innate_tags", []):
		tag_set[str(t)] = true
	for item in chain_defs:
		if item is Dictionary:
			for eff in item.get("effects", []):
				if str(eff.get("type", "")) == "tag":
					tag_set[str(eff.get("tag", ""))] = true
	var active: Array = []
	for f in fusions:
		var req: Array = f.get("all_tags", [])
		if req.is_empty():
			continue
		var ok := true
		for rt in req:
			if not tag_set.has(str(rt)):
				ok = false
				break
		if ok:
			active.append(f)
	return active


static func _build_slot_links(atype: String, slot_cap: int, chain_defs: Array) -> Array:
	var n := maxi(slot_cap, chain_defs.size())
	var out: Array = []
	for _i in n:
		out.append({"role": "empty", "linked_slots": [], "mod_labels": PackedStringArray()})
	if atype == "prism_box":
		var mid := maxi(slot_cap / 2, 4)
		var left_idx: Array[int] = []
		for i in range(mini(mid, chain_defs.size())):
			left_idx.append(i)
		_trace_slot_links(left_idx, chain_defs, out)
		var right_idx: Array[int] = []
		for i in range(mini(slot_cap, chain_defs.size()) - 1, mid - 1, -1):
			right_idx.append(i)
		_trace_slot_links(right_idx, chain_defs, out)
	else:
		var all_idx: Array[int] = []
		for i in range(mini(slot_cap, chain_defs.size())):
			all_idx.append(i)
		_trace_slot_links(all_idx, chain_defs, out)
	return out


static func _trace_slot_links(order: Array[int], chain_defs: Array, out: Array) -> void:
	var pending_mods: Array[int] = []
	var tail_mods: Array[int] = []
	var last_spell_slot := -1
	var waiting_trigger := false
	for slot_idx in order:
		var raw = chain_defs[slot_idx] if slot_idx < chain_defs.size() else {}
		if not (raw is Dictionary) or (raw as Dictionary).is_empty():
			continue
		var item: Dictionary = raw
		var sk := str(item.get("spell_kind", "modifier"))
		var sp: Dictionary = item.get("action_spec", {})
		out[slot_idx]["role"] = sk
		if sk == "modifier":
			if bool(sp.get("bridge_mirror", false)):
				tail_mods.clear()
				if last_spell_slot >= 0:
					_link_pair(slot_idx, last_spell_slot, item, out)
				waiting_trigger = true
				pending_mods.append(slot_idx)
			else:
				pending_mods.append(slot_idx)
				if last_spell_slot >= 0 and not waiting_trigger:
					tail_mods.append(slot_idx)
		elif sk == "trigger":
			tail_mods.clear()
			pending_mods.append(slot_idx)
			waiting_trigger = true
		elif sk == "projectile" or sk == "summon":
			if waiting_trigger and last_spell_slot >= 0:
				_link_pair(last_spell_slot, slot_idx, item, out)
			for m_idx in pending_mods:
				var m_item: Dictionary = chain_defs[m_idx]
				_link_pair(m_idx, slot_idx, m_item, out)
			pending_mods.clear()
			tail_mods.clear()
			waiting_trigger = false
			last_spell_slot = slot_idx
	if last_spell_slot >= 0:
		for m_idx in tail_mods:
			var m_item: Dictionary = chain_defs[m_idx]
			_link_pair(m_idx, last_spell_slot, m_item, out)


static func _link_pair(from_idx: int, to_idx: int, from_item: Dictionary, out: Array) -> void:
	if from_idx == to_idx:
		return
	var f_arr: Array = out[from_idx]["linked_slots"]
	if not f_arr.has(to_idx):
		f_arr.append(to_idx)
	var t_arr: Array = out[to_idx]["linked_slots"]
	if not t_arr.has(from_idx):
		t_arr.append(from_idx)
	var nm := str(from_item.get("name", ""))
	if nm != "":
		var labels: PackedStringArray = out[to_idx]["mod_labels"]
		if not labels.has(nm):
			labels.append(nm)
			out[to_idx]["mod_labels"] = labels
