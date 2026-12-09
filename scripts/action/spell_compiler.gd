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
			"triggered_fusions": [],
			"summon_floor_per_unit": 0.0,
			"sixth_shot_bonus": false,
		}

	var atype := str(weapon.get("apparatus_type", "revolver"))
	var base_damage := float(weapon.get("base_damage", 10)) + float(bonus_damage)
	var base_interval := maxf(float(weapon.get("attack_interval", 0.9)), 0.25)
	var base_crit := float(weapon.get("crit_chance", 0.05))
	var base_crit_mult := float(weapon.get("crit_multiplier", 2.0))
	var slot_cap := clampi(int(weapon.get("link_slots", 4)), 4, 10)
	var speed_mul := float(weapon.get("projectile_speed_mul", 1.0))
	var cone_angle := float(weapon.get("cone_angle_deg", 60.0)) + float(context.get("lantern_angle_bonus", 0.0))
	var cone_range := float(weapon.get("cone_range", 360.0)) + float(context.get("lantern_range_bonus", 0.0))
	var ab_gain_mul := float(context.get("aberration_gain_mul", 1.0))
	var base_ab_cost := float(weapon.get("aberration_per_cast", 4.0)) * ab_gain_mul
	var multicast_blocks := maxi(int(weapon.get("multicast_blocks", 1)), 1)

	# 1. Gather passive effects & fusion bonuses
	var pas_stats := _collect_passives(passive_defs, context)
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
		"triggered_fusions": active_fusions,
		"summon_floor_per_unit": 3.5 if atype == "specimen_box" else 0.0,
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

	return plan


static func _compile_revolver(plan: Dictionary, chain_defs: Array, gctx: Dictionary) -> void:
	var linear := _parse_stream(chain_defs, gctx, {}, true)
	var projs: Array = []
	for p in linear.projectiles:
		projs.append(p)
	if projs.is_empty():
		projs.append(_fallback_projectile(gctx, linear.mods, 0.75))
	plan["front_projectiles"] = projs
	plan["disposable_proc_summons"] = linear.proc_summons
	# Revolver only fires proc summons attached via on_hit/on_kill; direct summon slots are rejected by gun chassis
	_merge_stream_globals(plan, linear)


static func _compile_linear(plan: Dictionary, chain_defs: Array, gctx: Dictionary) -> void:
	var linear := _parse_stream(chain_defs, gctx, {}, false)
	var projs: Array = linear.projectiles
	var sums: Array = linear.summons
	if projs.is_empty() and sums.is_empty():
		projs = [_fallback_projectile(gctx, linear.mods, 0.72)]
	plan["front_projectiles"] = projs
	plan["summon_spawns"] = sums
	plan["disposable_proc_summons"] = linear.proc_summons
	_merge_stream_globals(plan, linear)


static func _compile_gramophone(plan: Dictionary, chain_defs: Array, blocks: int, gctx: Dictionary) -> void:
	var linear := _parse_stream(chain_defs, gctx, {}, false)
	var projs: Array = []
	for p in linear.projectiles:
		projs.append(p)
	if projs.is_empty() and linear.summons.is_empty():
		projs.append(_fallback_projectile(gctx, linear.mods, 0.78))
	# Gramophone activates up to `blocks` casts/salvos together sharing modifiers
	if blocks > 1 and projs.size() == 1:
		var base_p: Dictionary = projs[0]
		for _b in range(1, blocks):
			var clone_p: Dictionary = base_p.duplicate(true)
			clone_p["spread_deg"] = float(clone_p.get("spread_deg", 0.0)) + 14.0
			clone_p["damage"] = float(clone_p.damage) * 0.85
			projs.append(clone_p)
	elif projs.size() > blocks:
		# Cap burst blocks nicely without inflating infinitely
		pass
	plan["front_projectiles"] = projs
	plan["summon_spawns"] = linear.summons
	plan["disposable_proc_summons"] = linear.proc_summons
	plan["interval"] = maxf(float(plan.interval) * 1.12, 0.35)
	_merge_stream_globals(plan, linear)


static func _compile_specimen(plan: Dictionary, chain_defs: Array, gctx: Dictionary) -> void:
	var linear := _parse_stream(chain_defs, gctx, {}, false)
	var sums: Array = []
	for s in linear.summons:
		var s2: Dictionary = s.duplicate(true)
		s2["spawn_batch"] = 2
		s2["inherits_payload"] = true
		sums.append(s2)
	if sums.is_empty():
		sums.append({
			"summon_id": "specimen_larva",
			"name": "箱生幼体",
			"hp": 42.0,
			"attack_interval": 1.30,
			"damage": maxf(float(gctx.base_damage) * 0.9, 10.0),
			"duration": 18.0,
			"max_cap": 10,
			"glow": false,
			"light_radius": 0.0,
			"color": "b7d9b2",
			"speed": 110.0,
			"range": 260.0,
			"spawn_batch": 2,
			"inherits_payload": true,
		})
	var payloads: Array = []
	for p in linear.projectiles:
		var pd: Dictionary = p.duplicate(true)
		# Inherited payload scales at 0.32x and fires on summon's 1.3s independent cooldown!
		pd["damage"] = maxf(float(pd.damage) * 0.32, 3.5)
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

	for i in range(mini(chain_defs.size(), mid)):
		left_items.append(chain_defs[i])
	# Right half parses right-to-left toward the mirror axis!
	var max_idx := mini(chain_defs.size() - 1, slot_cap - 1)
	for i in range(max_idx, mid - 1, -1):
		right_mirrored.append(chain_defs[i])

	# Innermost modifiers next to center mirror refract across at 0.75x
	var refract_to_right := _extract_mirror_refraction(left_items)
	var refract_to_left := _extract_mirror_refraction(right_mirrored)

	var front_stream := _parse_stream(left_items, gctx, refract_to_left, false)
	var back_stream := _parse_stream(right_mirrored, gctx, refract_to_right, false)

	var front_has_action: bool = not front_stream.projectiles.is_empty() or not front_stream.summons.is_empty()
	var back_has_action: bool = not back_stream.projectiles.is_empty() or not back_stream.summons.is_empty()

	if front_has_action and back_has_action:
		plan["dual_resonance"] = true
		plan["aberration_cost"] = float(plan.aberration_cost) * 1.25
		for p in front_stream.projectiles:
			p["damage"] = float(p.damage) * 1.25
			p["range"] = float(p.range) * 1.15
		for p in back_stream.projectiles:
			p["damage"] = float(p.damage) * 1.25
			p["range"] = float(p.range) * 1.15
	elif front_has_action != back_has_action:
		plan["single_side_boost"] = true
		plan["interval"] = maxf(float(plan.interval) * 0.833, 0.25)
	elif not front_has_action and not back_has_action:
		front_stream.projectiles.append(_fallback_projectile(gctx, front_stream.mods, 0.75))
		back_stream.projectiles.append(_fallback_projectile(gctx, back_stream.mods, 0.75))
		plan["dual_resonance"] = true
		plan["aberration_cost"] = float(plan.aberration_cost) * 1.25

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
	var last_item: Dictionary = side_items[-1]
	if str(last_item.get("spell_kind", "")) != "modifier":
		return {}
	var sp: Dictionary = last_item.get("action_spec", {})
	var out := {}
	if float(sp.get("dmg_mul", 1.0)) > 1.0:
		out["dmg_mul"] = 1.0 + (float(sp.dmg_mul) - 1.0) * 0.75
	if int(sp.get("split", 0)) > 0:
		out["split"] = maxi(int(round(float(sp.split) * 0.75)), 1)
	if int(sp.get("pierce", 0)) > 0:
		out["pierce"] = 1
	if int(sp.get("bounce", 0)) > 0:
		out["bounce"] = 1
	if float(sp.get("homing", 0.0)) > 0.0:
		out["homing"] = float(sp.homing) * 0.75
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
	var extra_split := 0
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

	dmg_mul *= float(refracted_mod.get("dmg_mul", 1.0))
	extra_split += int(refracted_mod.get("split", 0))

	var projectiles: Array = []
	var summons: Array = []
	var proc_summons: Array = []
	var dash_triggers: Array = []

	var amp_next := 1.0
	var split_next := 0
	var waiting_hit_trigger := false
	var waiting_kill_trigger := false
	var prev_item: Dictionary = {}
	var expanded: Array = []

	# Pass 1: expand echo_prev into explicit duplicate item entries
	for raw in items:
		if not (raw is Dictionary) or raw.is_empty():
			continue
		var sk := str(raw.get("spell_kind", ""))
		var sp: Dictionary = raw.get("action_spec", {})
		if sk == "modifier" and bool(sp.get("echo_prev", false)) and not prev_item.is_empty():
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
			extra_split += split_next
			split_next = 0
			dmg_add += float(sp.get("add_damage", 0.0)) * a
			if sp.has("dmg_mul"):
				dmg_mul *= (1.0 + (float(sp.dmg_mul) - 1.0) * a)
			if sp.has("interval_mul"):
				interval_mul *= clampf(float(sp.interval_mul), 0.60, 1.2)
			if sp.has("speed_mul"):
				speed_mul *= float(sp.speed_mul)
			crit_add += float(sp.get("crit_bonus", 0.0)) * a
			extra_split += int(sp.get("split", 0))
			extra_pierce += int(sp.get("pierce", 0))
			extra_bounce += int(sp.get("bounce", 0))
			extra_homing += float(sp.get("homing", 0.0))
			slow_val = maxf(slow_val, float(sp.get("slow", 0.0)))
			on_fire_armor += int(round(float(sp.get("on_fire_armor", 0)) * a))
			coins_on_kill += int(sp.get("coins_on_kill", 0))
			hp_cost += int(sp.get("hp_cost", 0))
			lifesteal += float(sp.get("lifesteal", 0.0))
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
			if tk == "first_slot_burst" and idx == 0:
				dmg_mul *= float(sp.get("dmg_mul", 1.28))
			elif tk == "last_slot_seal" and idx == expanded.size() - 1:
				dmg_mul *= float(sp.get("dmg_mul", 1.35))
			elif sp.has("dmg_mul"):
				dmg_mul *= float(sp.dmg_mul)
			if tk == "on_dash_trigger":
				dash_triggers.append(sp.duplicate(true))
			elif tk in ["trigger_on_crit_or_exposed", "trigger_on_hit_high_ab"]:
				waiting_hit_trigger = true
			elif tk == "trigger_on_kill":
				waiting_kill_trigger = true
			amp_next = 1.0
			split_next = 0
			continue

		if sk == "projectile":
			var a_p := amp_next
			var total_split := extra_split + split_next
			amp_next = 1.0
			split_next = 0
			var final_dmg := (float(gctx.base_damage) * 0.45 + float(sp.get("damage", 14)) + dmg_add) * dmg_mul * float(gctx.pas_dmg_mul) * a_p
			var proj_entry := {
				"id": str(item.get("id", "")),
				"name": str(item.get("name", "")),
				"style": str(sp.get("style", "bullet")),
				"damage": maxf(final_dmg, 4.0),
				"speed": float(sp.get("speed", 560.0)) * speed_mul,
				"range": float(sp.get("range", 500.0)),
				"radius": float(sp.get("radius", 6.0)),
				"color": str(sp.get("color", "f2d08b")),
				"glow": bool(sp.get("glow", false)) or extra_glow,
				"light_radius": maxf(float(sp.get("light_radius", 68.0)) if bool(sp.get("glow", false)) else 0.0, light_radius),
				"pierce": int(sp.get("pierce", 0)) + extra_pierce,
				"bounce": int(sp.get("bounce", 0)) + extra_bounce,
				"homing": clampf(extra_homing, 0.0, 1.0),
				"aoe": float(sp.get("aoe", 0.0)),
				"dot_dps": float(sp.get("dot_dps", 0.0)),
				"corrupt": int(sp.get("corrupt", 0)),
				"shred": int(sp.get("shred", 0)),
				"slow": maxf(float(sp.get("slow", 0.0)), slow_val),
				"lifesteal": float(sp.get("lifesteal", 0.0)) + lifesteal,
				"coins_on_kill": int(sp.get("coins", 0)) + coins_on_kill,
				"crit_chance": clampf(crit_add, 0.0, 1.0),
				"crit_mult": crit_mult,
				"vs_exposed_mul": vs_exposed_mul,
				"execute_ratio": execute_ratio,
				"count": 1 + total_split,
				"spread_deg": minf(8.0 * float(total_split), 36.0),
				"on_hit_spawn": {},
				"on_kill_spawn": {},
			}
			if waiting_hit_trigger and not projectiles.is_empty():
				projectiles[-1]["on_hit_spawn"] = proj_entry
				waiting_hit_trigger = false
			elif waiting_kill_trigger and not projectiles.is_empty():
				projectiles[-1]["on_kill_spawn"] = proj_entry
				waiting_kill_trigger = false
			else:
				projectiles.append(proj_entry)
			continue

		if sk == "summon":
			var a_s := amp_next
			amp_next = 1.0
			split_next = 0
			var sum_entry := {
				"summon_id": str(sp.get("summon_id", "tentacle")),
				"name": str(sp.get("name", item.get("name", "造物"))),
				"hp": float(sp.get("hp", 50.0)) * a_s,
				"attack_interval": maxf(float(sp.get("attack_interval", 1.25)), 0.65),
				"damage": (float(sp.get("damage", 14.0)) + dmg_add * 0.4) * dmg_mul * float(gctx.pas_dmg_mul) * a_s,
				"duration": float(sp.get("duration", 16.0)),
				"max_cap": int(sp.get("max_cap", 8)),
				"glow": bool(sp.get("glow", false)) or extra_glow,
				"light_radius": maxf(float(sp.get("light_radius", 0.0)), light_radius),
				"color": str(sp.get("color", "9cc4ff")),
				"speed": float(sp.get("speed", 100.0)),
				"range": float(sp.get("range", 260.0)),
			}
			if waiting_hit_trigger or waiting_kill_trigger:
				# On-hit / on-kill disposable proc summon (allowed on Revolver too, short-lived, cap 3)
				var proc := sum_entry.duplicate(true)
				proc["duration"] = 3.5
				proc["max_cap"] = 3
				proc["disposable"] = true
				proc["inherits_payload"] = false
				if not projectiles.is_empty():
					if waiting_hit_trigger:
						projectiles[-1]["on_hit_summon"] = proc
					else:
						projectiles[-1]["on_kill_summon"] = proc
				proc_summons.append(proc)
				waiting_hit_trigger = false
				waiting_kill_trigger = false
			elif not revolver_mode:
				summons.append(sum_entry)

	return {
		"projectiles": projectiles,
		"summons": summons,
		"proc_summons": proc_summons,
		"dash_triggers": dash_triggers,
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
		"corrupt": 0,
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
				"add_crit_mult":
					out["passive_crit_mult_add"] = float(out.passive_crit_mult_add) + float(eff.get("value", 0.0))
				"mul_interval":
					out["passive_interval_mul"] = float(out.passive_interval_mul) * float(eff.get("value", 1.0))
				"lifesteal_ratio":
					out["lifesteal_bonus"] = float(out.lifesteal_bonus) + float(eff.get("value", 0.0))
				"combat_start_armor":
					out["on_fire_armor"] = int(out.on_fire_armor) + int(round(float(eff.get("value", 0.0)) * 0.25))
				"dot_dps_bonus":
					out["dot_dps_bonus"] = float(out.dot_dps_bonus) + float(eff.get("value", 0.0))
				"floor_scaling_bonus":
					out["passive_dmg_mul"] = float(out.passive_dmg_mul) * (1.0 + float(maxi(floor_num - 1, 0)) * float(eff.get("per_floor", 0.05)))
				"lock_aberration_cap":
					out["cap_locked_99"] = true
				"aberrant_kill_heal":
					out["aberrant_kill_heal"] = int(out.aberrant_kill_heal) + int(eff.get("value", 3))
				"aberrant_kill_tithe":
					out["aberrant_kill_tithe_coins"] = int(out.aberrant_kill_tithe_coins) + int(eff.get("coins", 12))
					out["aberrant_kill_tithe_scrap"] = int(out.aberrant_kill_tithe_scrap) + int(eff.get("scrap", 1))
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
