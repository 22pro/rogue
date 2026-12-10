class_name CombatSim
extends RefCounted

const TIMEOUT_MS := 60000
const CRIT_CAP := 0.85
const INTERVAL_MIN := 0.30

# 魔方工艺 / Noita 式有序开火演算：
# 武器基础(含锻造/局外加伤) → 连携槽从左到右逐格演算(含增幅下一格/回声上一格/首末格加成)
# → 仪式标签合成反应 → 被动增益 → 武器护甲转伤与临时状态 → 连射各自暴击 → 先护甲再生命。


static func floor_damage(value: float) -> int:
	var scaled = round(value * 1000000.0) / 1000000.0
	if scaled <= 0.0:
		return 0
	return int(floor(scaled + 0.0000001))


static func seconds_to_ms(seconds: float) -> int:
	return int(round(seconds * 1000.0))


static func build_shot(
	weapon: Dictionary,
	links: Array,
	passives: Array,
	bonus_damage: int,
	enemy_tags: Array,
	statuses: Dictionary,
	fusions: Array,
	enemy_has_dot := false,
	current_armor := 0,
	context := {}
) -> Dictionary:
	var tags := {}
	for tag in weapon.get("innate_tags", []):
		tags[str(tag)] = true
	var damage := float(weapon.get("base_damage", 0.0)) + float(bonus_damage)
	var interval := float(weapon.get("attack_interval", 1.0))
	var crit := float(weapon.get("crit_chance", 0.0))
	var crit_mult := float(weapon.get("crit_multiplier", 2.0))
	var multicast := maxi(int(weapon.get("base_multicast", 1)) + int(weapon.get("extra_projectiles", 0)), 1)
	var multicast_cap := 3 + int(weapon.get("multicast_cap_bonus", 0))
	var dot_dps := 0.0
	var dot_duration := 0.0
	var delay := 0.0
	var on_fire_armor := 0
	var armor_burst_ratio := 0.0
	var shred_armor := 0
	var dot_detonate_ratio := 0.0
	var corrupt_apply := 0
	var corrupt_burst_mul := 1.0
	var blood_hp_cost := 0
	var blood_dmg_mul := 1.0
	var lifesteal_ratio := 0.0
	var shred_bonus_mul := 1.0
	var coins_on_kill := 0
	var crit_echo_ratio := 0.0
	var cadence_n := 0
	var cadence_mul := 1.0
	var chain_reactions: Array = []

	var w_trait: Dictionary = weapon.get("trait", {})
	var w_trait_type := str(w_trait.get("type", ""))
	if w_trait_type == "innate_dot":
		dot_dps += float(w_trait.get("dps", 0.0))
		dot_duration = max(dot_duration, float(w_trait.get("duration", 0.0)))
	elif w_trait_type == "heavy_pendulum":
		delay += float(w_trait.get("delay", 0.0))
		on_fire_armor += int(w_trait.get("armor", 0))
	elif w_trait_type == "belltower_armor":
		delay += float(w_trait.get("delay", 0.0))
		on_fire_armor += int(w_trait.get("armor", 0))
	elif w_trait_type == "boost_last_slot":
		on_fire_armor += int(w_trait.get("armor", 0))

	# 从左到右逐格演算连携链
	var slot_steps: Array = []
	var next_slot_amp := 1.0
	var next_slot_split := 0
	var next_slot_crit := 0.0
	var next_slot_tag := ""
	var next_slot_source := -1
	var total_links := links.size()
	for i in total_links:
		var link: Dictionary = links[i]
		var slot_amp := next_slot_amp
		var received_tag := next_slot_tag
		var received_split := next_slot_split
		if next_slot_split > 0:
			multicast += next_slot_split
		if next_slot_crit > 0.0:
			crit += next_slot_crit
		if next_slot_tag != "" and next_slot_source >= 0:
			chain_reactions.append({
				"from": next_slot_source,
				"to": i,
				"kind": next_slot_tag,
				"label": "%s → %s → %s" % [str(links[next_slot_source].get("name", "")), next_slot_tag, str(link.get("name", ""))],
			})
		elif slot_amp > 1.05 and i > 0 and next_slot_source >= 0:
			chain_reactions.append({
				"from": next_slot_source,
				"to": i,
				"kind": "增幅",
				"label": "%s → ×%.2f → %s" % [str(links[next_slot_source].get("name", "")), slot_amp, str(link.get("name", ""))],
			})
		next_slot_amp = 1.0
		next_slot_split = 0
		next_slot_crit = 0.0
		next_slot_tag = ""
		next_slot_source = -1
		if i == total_links - 1 and w_trait_type == "boost_last_slot":
			slot_amp *= float(w_trait.get("mul", 1.5))
		if w_trait_type == "locked_amplify_all":
			slot_amp *= float(w_trait.get("amp", 2.0))
		var repeat_count := 2 if (i == 0 and w_trait_type == "repeat_first_slot") else 1
		var echoed := false
		for _rep in repeat_count:
			var raw_effects: Array = link.get("effects", [])
			var to_apply: Array = []
			for eff in raw_effects:
				if str(eff.get("type", "")) == "echo_prev":
					if i > 0:
						echoed = true
						for prev_eff in links[i - 1].get("effects", []):
							if str(prev_eff.get("type", "")) != "echo_prev":
								to_apply.append(prev_eff)
				else:
					to_apply.append(eff)
			for effect in to_apply:
				var kind := str(effect.get("type", ""))
				match kind:
					"add_damage":
						damage += float(effect.value) * slot_amp
					"mul_damage":
						var mul_d := 1.0 + (float(effect.value) - 1.0) * slot_amp
						damage *= mul_d
					"add_interval":
						interval += float(effect.value) * slot_amp
					"mul_interval":
						var mul_i := maxf(1.0 - (1.0 - float(effect.value)) * slot_amp, 0.4)
						interval *= mul_i
					"add_crit":
						crit += float(effect.value) * slot_amp
					"add_crit_mult":
						crit_mult += float(effect.value) * slot_amp
					"multicast":
						var bonus_mc := int(effect.value)
						if slot_amp >= 1.9:
							bonus_mc *= 2
						multicast += bonus_mc
					"tag":
						tags[str(effect.tag)] = true
					"on_hit_dot":
						dot_dps += float(effect.dps) * slot_amp
						dot_duration = max(dot_duration, float(effect.duration))
					"dot_detonate":
						dot_detonate_ratio += float(effect.ratio) * slot_amp
					"delay_enemy":
						delay += float(effect.value) * slot_amp
					"on_fire_armor":
						on_fire_armor += int(round(float(effect.value) * slot_amp))
					"armor_burst":
						armor_burst_ratio += float(effect.ratio) * slot_amp
					"shred_armor":
						shred_armor += int(round(float(effect.value) * slot_amp))
					"amplify_next":
						next_slot_amp *= float(effect.value)
						next_slot_source = i
					"split_next":
						var sp_cnt := maxi(int(effect.get("multicast", 1)), 1)
						next_slot_split += sp_cnt
						next_slot_amp *= float(effect.get("amp", 1.15))
						next_slot_tag = "折射+%d" % sp_cnt
						next_slot_source = i
					"charge_next":
						var ch_amp := float(effect.get("amp", 1.65))
						next_slot_amp *= ch_amp
						next_slot_crit += float(effect.get("add_crit", 0.12))
						next_slot_tag = "过载×%.2f" % ch_amp
						next_slot_source = i
					"crit_echo_right":
						crit_echo_ratio += float(effect.get("ratio", 0.55)) * slot_amp
					"cadence_overclock":
						cadence_n = maxi(int(effect.get("n", 3)), 2)
						cadence_mul = maxf(cadence_mul, 1.0 + (float(effect.get("mul", 1.38)) - 1.0) * slot_amp)
					"first_slot_bonus":
						if i == 0:
							damage += float(effect.get("add_damage", 0.0)) * slot_amp
							crit += float(effect.get("add_crit", 0.0)) * slot_amp
						else:
							damage += float(effect.get("fallback_damage", 0.0)) * slot_amp
					"last_slot_bonus":
						if i == total_links - 1:
							var l_mul := 1.0 + (float(effect.get("mul_damage", 1.0)) - 1.0) * slot_amp
							damage *= l_mul
							on_fire_armor += int(round(float(effect.get("armor", 0)) * slot_amp))
						else:
							var fb_mul := 1.0 + (float(effect.get("fallback_mul", 1.0)) - 1.0) * slot_amp
							damage *= fb_mul
					"conditional_vs_dot":
						if enemy_has_dot or dot_dps > 0.0:
							var c_mul := 1.0 + (float(effect.get("mul", 1.0)) - 1.0) * slot_amp
							damage *= c_mul
					"conditional_vs_dot_bonus":
						if enemy_has_dot or dot_dps > 0.0:
							on_fire_armor += int(round(float(effect.get("armor", 0)) * slot_amp))
							crit += float(effect.get("add_crit", 0.0)) * slot_amp
					"execute_missing_hp":
						var e_ratio := float(context.get("enemy_hp_ratio", 1.0))
						var lost_steps := floorf(clampf(1.0 - e_ratio, 0.0, 1.0) * 10.0)
						var ex_bonus := lost_steps * float(effect.get("per_10pct", 0.04)) * slot_amp
						damage *= (1.0 + ex_bonus)
					"scale_by_left_slots":
						damage += float(i) * float(effect.get("add_damage", 0.0)) * slot_amp
						crit += float(i) * float(effect.get("add_crit", 0.0)) * slot_amp
					"apply_corrupt":
						corrupt_apply += maxi(int(round(float(effect.get("value", 1)) * slot_amp)), 1)
					"corrupt_burst_bonus":
						corrupt_burst_mul *= (1.0 + float(effect.get("bonus", 0.35)) * slot_amp)
					"blood_sacrifice":
						blood_hp_cost += int(effect.get("hp_cost", 3))
						blood_dmg_mul *= (1.0 + (float(effect.get("dmg_mul", 1.25)) - 1.0) * slot_amp)
					"lifesteal_ratio":
						lifesteal_ratio += float(effect.get("ratio", 0.05)) * slot_amp
					"shred_bonus_dmg":
						if int(context.get("enemy_armor", 0)) <= 0:
							damage *= (1.0 + (float(effect.get("mul", 1.22)) - 1.0) * slot_amp)
					"first_shot_bonus":
						if bool(context.get("is_first_shot", false)):
							damage *= (1.0 + (float(effect.get("mul", 1.35)) - 1.0) * slot_amp)
							crit += float(effect.get("add_crit", 0.0)) * slot_amp
					"coins_on_kill":
						coins_on_kill += int(round(float(effect.get("value", 5)) * slot_amp))
					"per_fusion_dmg":
						# 在标签合成后再乘，先记录比率
						pass
		slot_steps.append({
			"index": i,
			"id": str(link.get("id", "")),
			"name": str(link.get("name", "")),
			"amp": slot_amp,
			"repeated": repeat_count > 1,
			"echoed": echoed,
			"split_in": received_split,
			"reaction_in": received_tag,
			"damage_after": floor_damage(damage),
			"interval_after": interval,
		})

	# v0.3 Phase 1: 已彻底移除仪式标签合成反应
	var notes: Array = []
	var triggered_fusions: Array = []
	for fusion in []:
		if not _tags_ready(tags, fusion.get("all_tags", [])):
			continue
		var effect: Dictionary = fusion.get("effect", {})
		var kind := str(effect.get("type", ""))
		match kind:
			"delay_enemy":
				delay += float(effect.value)
			"dot_duration":
				if dot_duration > 0.0:
					dot_duration += float(effect.value)
			"add_damage":
				damage += float(effect.value)
			"add_crit":
				crit += float(effect.value)
			"shred_armor":
				shred_armor += int(effect.value)
			"on_fire_armor":
				on_fire_armor += int(effect.value)
			"dot_dps_bonus":
				if dot_dps > 0.0:
					dot_dps += float(effect.value)
			"delay_and_dot":
				delay += float(effect.get("delay", 0.0))
				if dot_duration > 0.0:
					dot_duration += float(effect.get("dot_duration", 0.0))
			"mul_damage":
				damage *= float(effect.value)
			"mul_interval":
				interval *= float(effect.value)
			"add_crit_mult":
				crit_mult += float(effect.value)
			"apply_corrupt":
				corrupt_apply += int(effect.value)
			"lifesteal_ratio":
				lifesteal_ratio += float(effect.value)
		triggered_fusions.append(str(fusion.get("name", fusion.get("id", ""))))
		if str(fusion.get("note", "")) != "":
			notes.append(str(fusion.note))

	# 被动增益
	var passive_damage_add := 0.0
	var passive_damage_mul := 1.0
	var passive_interval_mul := 1.0
	var dot_bonus := 0.0
	var dot_ramp := 0.0
	var start_armor := int(weapon.get("start_armor", 0))
	var max_hp_bonus := 0
	var on_kill_heal := 0
	var incoming_cap := -1.0
	var earpiece_mul := 1.0
	var earpiece_duration := 0.0
	var earpiece_cooldown := 0.0
	var has_earpiece := false
	var on_delay_armor := 0
	var crit_grant_armor := 0
	var crit_shred_armor := 0
	var on_dot_tick_armor := 0
	var delay_trigger_every := 0
	var delay_trigger_heal := 0
	var delay_trigger_armor := 0
	var thorns_flat := 0
	var thorns_ratio := 0.0
	var first_shot_mul := 1.0
	var first_shot_delay := 0.0
	var steal_armor_every := 0.0
	var steal_armor_val := 0
	var per_fusion_bonus := 0.0

	var enemy_tag_set := {}
	for tag in enemy_tags:
		enemy_tag_set[str(tag)] = true

	for passive in passives:
		for effect in passive.get("effects", []):
			var kind := str(effect.get("type", ""))
			match kind:
				"add_damage":
					passive_damage_add += float(effect.value)
				"mul_damage":
					passive_damage_mul *= float(effect.value)
				"mul_interval":
					passive_interval_mul *= float(effect.value)
				"add_crit":
					crit += float(effect.value)
				"add_crit_mult":
					crit_mult += float(effect.value)
				"dot_dps_bonus":
					dot_bonus += float(effect.value)
				"dot_ramp":
					dot_ramp += float(effect.value)
				"combat_start_armor", "room_start_shield":
					start_armor += int(effect.get("value", 0))
				"exposed_bonus":
					if enemy_tag_set.has("elite") or enemy_tag_set.has("boss"):
						passive_damage_mul *= (1.0 + float(effect.get("value", 0.14)))
					else:
						passive_damage_mul *= (1.0 + float(effect.get("value", 0.14)) * 0.5)
				"aegis_shield_cd":
					start_armor += 14
				"on_kill_explode", "every_n_cast_lightning", "every_n_cast_nova":
					passive_damage_add += 3.0
				"max_hp_bonus":
					max_hp_bonus += int(effect.get("value", 0))
				"on_kill_heal", "room_clear_heal":
					on_kill_heal += int(effect.get("value", 0))
				"incoming_damage_cap_ratio":
					var ratio := float(effect.value)
					if incoming_cap < 0.0 or ratio < incoming_cap:
						incoming_cap = ratio
				"mul_damage_vs_tag":
					var req_tag := str(effect.get("tag", ""))
					if enemy_tag_set.has(req_tag) or (req_tag == "eldritch" and (enemy_tag_set.has("elite") or enemy_tag_set.has("boss"))):
						passive_damage_mul *= float(effect.value)
				"on_hurt_interval_mul":
					has_earpiece = true
					earpiece_mul *= float(effect.get("value", 0.85))
					earpiece_duration = float(effect.get("duration", 2.0))
					earpiece_cooldown = float(effect.get("cooldown", 5.0))
				"on_delay_armor":
					on_delay_armor += int(effect.get("value", 0))
				"on_delay_heal_armor":
					delay_trigger_every = maxi(int(effect.get("every", 3)), 1)
					delay_trigger_heal += int(effect.get("heal", 4))
					delay_trigger_armor += int(effect.get("armor", 6))
				"crit_grant_armor":
					crit_grant_armor += int(effect.get("value", 0))
				"crit_shred_armor":
					crit_shred_armor += int(effect.get("value", 0))
				"on_dot_tick_armor":
					on_dot_tick_armor += int(effect.value)
				"floor_scaling_bonus":
					var f_num := maxi(int(context.get("floor_num", 1)), 1)
					passive_damage_add += float(f_num) * float(effect.get("damage", 4))
					start_armor += f_num * int(effect.get("armor", 4))
				"coins_to_damage":
					var r_coins := maxi(int(context.get("run_coins", 0)), 0)
					var step := maxi(int(effect.get("step", 50)), 1)
					var c_bonus := minf(float(int(r_coins / step)) * float(effect.get("bonus", 0.08)), float(effect.get("cap", 0.32)))
					passive_damage_mul *= (1.0 + c_bonus)
				"low_hp_frenzy":
					var p_ratio := float(context.get("player_hp_ratio", 1.0))
					if p_ratio <= float(effect.get("ratio", 0.5)):
						passive_damage_mul *= float(effect.get("dmg_mul", 1.35))
						passive_interval_mul *= float(effect.get("ivl_mul", 0.85))
						on_fire_armor += int(effect.get("armor", 4))
				"chain_length_dmg":
					passive_damage_mul *= (1.0 + float(effect.get("per_slot", 0.04)) * float(total_links))
				"thorns_armor":
					thorns_flat += int(effect.get("flat", 0))
					thorns_ratio += float(effect.get("ratio", 0.0))
				"first_shot_double":
					first_shot_mul *= float(effect.get("mul", 1.75))
					first_shot_delay += float(effect.get("delay", 0.0))
				"steal_armor_periodic":
					steal_armor_every = float(effect.get("every_sec", 4.0))
					steal_armor_val += int(effect.get("value", 4))
				"apply_corrupt":
					corrupt_apply += int(effect.get("value", 1))
				"corrupt_burst_bonus":
					corrupt_burst_mul *= (1.0 + float(effect.get("bonus", 0.35)))
				"lifesteal_ratio":
					lifesteal_ratio += float(effect.get("ratio", 0.05))
				"coins_on_kill":
					coins_on_kill += int(effect.get("value", 5))
				"per_fusion_dmg":
					per_fusion_bonus += float(effect.get("bonus", 0.12))

	for link in links:
		for effect in link.get("effects", []):
			if str(effect.get("type", "")) == "per_fusion_dmg":
				per_fusion_bonus += float(effect.get("bonus", 0.12))
	if per_fusion_bonus > 0.0 and not triggered_fusions.is_empty():
		passive_damage_mul *= (1.0 + per_fusion_bonus * float(triggered_fusions.size()))
	damage += passive_damage_add
	damage *= passive_damage_mul
	if blood_hp_cost > 0 and bool(context.get("blood_ready", false)):
		damage *= blood_dmg_mul
	var c_stacks := int(context.get("corrupt_stacks", 0))
	if c_stacks > 0:
		damage *= (1.0 + 0.03 * float(c_stacks))

	# 护甲转伤与开火爆发护甲附加
	if (w_trait_type == "armor_to_damage" or w_trait_type == "belltower_armor") and current_armor > 0:
		damage += float(current_armor) * float(w_trait.get("ratio", 0.0))
	if armor_burst_ratio > 0.0 and current_armor > 0:
		damage += float(current_armor) * armor_burst_ratio

	# 武器 bonus_delay
	if w_trait_type == "bonus_delay" and delay > 0.0:
		delay += float(w_trait.get("value", 0.0))

	# 临时状态（如倒流沙漏蓄势）
	crit += float(statuses.get("bonus_crit", 0.0))
	damage *= float(statuses.get("bonus_dmg_mul", 1.0))

	if dot_dps > 0.0:
		dot_dps += dot_bonus
	else:
		dot_bonus = 0.0

	crit = clampf(crit, 0.0, CRIT_CAP)
	if w_trait_type == "always_crit_heavy":
		crit = 1.0
	multicast = clampi(multicast, 1, multicast_cap)

	interval *= passive_interval_mul
	if bool(statuses.get("earpiece", false)):
		interval *= earpiece_mul
	interval *= float(statuses.get("slow_mul", 1.0))
	interval = max(interval, INTERVAL_MIN)

	on_fire_armor = mini(on_fire_armor, 16)
	corrupt_apply = mini(corrupt_apply, 5)
	corrupt_burst_mul = minf(corrupt_burst_mul, 2.0)

	return {
		"damage": damage,
		"shown_damage": floor_damage(damage),
		"crit": crit,
		"crit_mult": crit_mult,
		"interval": interval,
		"multicast": multicast,
		"multicast_cap": multicast_cap,
		"tags": tags,
		"dot_dps": dot_dps,
		"dot_duration": dot_duration,
		"dot_ramp": dot_ramp,
		"dot_detonate_ratio": dot_detonate_ratio,
		"delay": delay,
		"on_fire_armor": on_fire_armor,
		"shred_armor": shred_armor,
		"start_armor": start_armor,
		"max_hp_bonus": max_hp_bonus,
		"on_kill_heal": on_kill_heal,
		"incoming_cap": incoming_cap,
		"earpiece_mul": earpiece_mul,
		"earpiece_duration": earpiece_duration,
		"earpiece_cooldown": earpiece_cooldown,
		"has_earpiece": has_earpiece,
		"on_delay_armor": on_delay_armor,
		"crit_grant_armor": crit_grant_armor,
		"crit_shred_armor": crit_shred_armor,
		"on_dot_tick_armor": on_dot_tick_armor,
		"delay_trigger_every": delay_trigger_every,
		"delay_trigger_heal": delay_trigger_heal,
		"delay_trigger_armor": delay_trigger_armor,
		"thorns_flat": thorns_flat,
		"thorns_ratio": thorns_ratio,
		"first_shot_mul": first_shot_mul,
		"first_shot_delay": first_shot_delay,
		"steal_armor_every": steal_armor_every,
		"steal_armor_val": steal_armor_val,
		"corrupt_apply": corrupt_apply,
		"corrupt_burst_mul": corrupt_burst_mul,
		"blood_hp_cost": blood_hp_cost,
		"lifesteal_ratio": lifesteal_ratio,
		"coins_on_kill": coins_on_kill,
		"crit_echo_ratio": crit_echo_ratio,
		"cadence_n": cadence_n,
		"cadence_mul": cadence_mul,
		"chain_reactions": chain_reactions,
		"slot_steps": slot_steps,
		"triggered_fusions": triggered_fusions,
		"notes": notes,
	}


static func resolve(
	weapon: Dictionary,
	links: Array,
	passives: Array,
	bonus_damage: int,
	enemy: Dictionary,
	player_hp_in: int,
	player_max_hp: int,
	rng,
	fusions: Array,
	context := {}
) -> Dictionary:
	var battle := Battle.new()
	return battle.run(weapon, links, passives, bonus_damage, enemy, player_hp_in, player_max_hp, rng, fusions, context)


static func _tags_ready(tags: Dictionary, needed: Array) -> bool:
	for tag in needed:
		if not tags.has(str(tag)):
			return false
	return true


class Battle:
	extends RefCounted

	var events: Array = []
	var over := false
	var win := false
	var reason := ""
	var time_ms := 0
	var player_hp := 0
	var player_max_hp := 0
	var player_armor := 0
	var enemy_hp := 0
	var enemy_max_hp := 0
	var enemy_armor := 0
	var player_next := 0
	var enemy_next := 0
	var dot_next := -1
	var dot_end := -1
	var dot_dps := 0.0
	var dot_ramp := 0.0
	var bow_charges := 0
	var bow_value := 1.0
	var slow_until := -1
	var slow_mul := 1.0
	var earpiece_until := -1
	var earpiece_ready_ms := 0
	var steal_armor_every_ms := 0
	var steal_armor_next := -1
	var steal_armor_val := 0
	var on_kill_heal := 0
	var incoming_cap := -1.0
	var has_earpiece := false
	var earpiece_mul := 1.0
	var earpiece_duration := 0.0
	var earpiece_cooldown := 0.0
	var weapon_name := ""
	var enemy_name := ""
	var enemy_damage_value := 0
	var enemy_interval_ms := 1000
	var enemy_hit_count := 1
	var enrage_ready := false
	var enrage_used := false
	var enrage_ratio := 0.5
	var enrage_damage_mul := 1.0
	var enrage_interval_mul := 1.0
	var split_ready := false
	var split_used := false
	var split_ratio := 0.5
	var split_extra_hits := 1
	var split_interval_mul := 0.92
	var enemy_thorns_val := 0
	var enemy_phase_ratio := 0.0
	var corrupt_stacks := 0
	var corrupt_burst_cd_until := -1
	var enemy_delay_hits_in_cycle := 0
	var enemy_delay_ms_in_cycle := 0
	var coins_on_kill := 0
	var next_fire_damage_mul := 1.0
	var next_attack_interval_mul := 1.0
	var delay_empower_ready := false
	var delay_trigger_count := 0
	var on_dot_tick_armor := 0
	var player_fire_count := 0
	var battle_context: Dictionary = {}
	var periodic: Array = []
	var on_hits: Array = []
	var weapon: Dictionary = {}
	var links: Array = []
	var passives: Array = []
	var bonus_damage := 0
	var enemy_tags: Array = []
	var fusions: Array = []
	var rng

	func run(
		weapon_in: Dictionary,
		links_in: Array,
		passives_in: Array,
		bonus_in: int,
		enemy: Dictionary,
		player_hp_in: int,
		player_max_in: int,
		rng_in,
		fusions_in: Array,
		context_in := {}
	) -> Dictionary:
		weapon = weapon_in
		links = links_in
		passives = passives_in
		bonus_damage = bonus_in
		fusions = fusions_in
		rng = rng_in
		battle_context = context_in.duplicate()
		weapon_name = str(weapon.get("name", "武器"))
		enemy_name = str(enemy.get("name", "对方"))
		enemy_damage_value = int(enemy.get("damage", 0))
		enemy_interval_ms = CombatSim.seconds_to_ms(float(enemy.get("attack_interval", 1.0)))
		enemy_tags = enemy.get("tags", [])
		player_max_hp = max(player_max_in, 1)
		player_hp = clampi(player_hp_in, 0, player_max_hp)
		enemy_max_hp = int(enemy.get("hp", 1))
		enemy_hp = enemy_max_hp
		enemy_armor = int(enemy.get("armor", 0))
		var opening = CombatSim.build_shot(weapon, links, passives, bonus_damage, enemy_tags, {}, fusions, false, 0, _current_context())
		player_armor = int(opening.start_armor)
		on_kill_heal = int(opening.on_kill_heal)
		incoming_cap = float(opening.incoming_cap)
		has_earpiece = bool(opening.has_earpiece)
		earpiece_mul = float(opening.earpiece_mul)
		earpiece_duration = float(opening.earpiece_duration)
		earpiece_cooldown = float(opening.earpiece_cooldown)
		dot_ramp = float(opening.dot_ramp)
		on_dot_tick_armor = int(opening.on_dot_tick_armor)
		coins_on_kill = int(opening.coins_on_kill)
		if int(opening.steal_armor_val) > 0 and float(opening.steal_armor_every) > 0.0:
			steal_armor_every_ms = CombatSim.seconds_to_ms(float(opening.steal_armor_every))
			steal_armor_next = steal_armor_every_ms
			steal_armor_val = int(opening.steal_armor_val)
		if player_armor > 0:
			_log(0, "system", "开战时，你获得 %d 点护甲。" % player_armor, 0)
		for script in enemy.get("scripts", []):
			if str(script.get("action", "")) == "combat_start_armor":
				var start_gain = int(round(float(script.get("value", 0))))
				enemy_armor += start_gain
				if start_gain != 0:
					_log(0, "enemy", "开战时，%s的护甲增加了 %d 点。" % [enemy_name, start_gain], start_gain)
			elif str(script.get("action", "")) == "enrage_below_hp":
				enrage_ready = true
				enrage_ratio = float(script.get("ratio", 0.5))
				enrage_damage_mul = float(script.get("damage_mul", 1.0))
				enrage_interval_mul = float(script.get("interval_mul", 1.0))
			elif str(script.get("action", "")) == "split_frenzy":
				split_ready = true
				split_ratio = float(script.get("ratio", 0.5))
				split_extra_hits = int(script.get("extra_hits", 1))
				split_interval_mul = float(script.get("interval_mul", 0.92))
			elif str(script.get("action", "")) == "enemy_thorns":
				enemy_thorns_val += int(script.get("value", 2))
			elif script.has("every_sec"):
				var every = CombatSim.seconds_to_ms(float(script.every_sec))
				periodic.append({
					"action": str(script.action),
					"value": float(script.value),
					"hits": int(script.get("hits", 2)),
					"every": every,
					"next": every,
				})
			else:
				on_hits.append(script)
		enemy_hit_count = max(int(enemy.get("hit_count", 1)), 1)
		player_next = CombatSim.seconds_to_ms(float(opening.interval))
		enemy_next = enemy_interval_ms
		var guard := 0
		while guard < 20000 and not over:
			guard += 1
			var t := _next_time()
			if t < 0 or t > TIMEOUT_MS:
				break
			time_ms = t
			_step(t)
		if not over:
			if enemy_hp <= 0:
				_win(time_ms)
			elif player_hp <= 0:
				_lose_dead(time_ms)
			else:
				_lose_timeout()
		return {
			"win": win,
			"reason": reason,
			"time": time_ms / 1000.0,
			"player_hp": player_hp,
			"player_max_hp": player_max_hp,
			"player_armor": player_armor,
			"enemy_hp": enemy_hp,
			"coins_on_kill": coins_on_kill if win else 0,
			"events": events,
		}

	func _next_time() -> int:
		var best := -1
		var clocks := [player_next, enemy_next]
		if dot_next >= 0:
			clocks.append(dot_next)
		if steal_armor_next >= 0:
			clocks.append(steal_armor_next)
		for item in periodic:
			clocks.append(int(item.next))
		for clock in clocks:
			if clock < 0:
				continue
			if best < 0 or clock < best:
				best = clock
		return best

	func _step(t: int) -> void:
		if player_next == t and not over:
			_player_fire(t)
		if dot_next == t and not over:
			_dot_tick(t)
		if steal_armor_next == t and not over:
			_steal_armor_tick(t)
		if over:
			return
		for item in periodic:
			if int(item.next) == t and not over:
				_special(item, t)
		if enemy_next == t and not over:
			_enemy_attack(t)

	func _statuses(t: int) -> Dictionary:
		var slow := 1.0
		if slow_until >= 0 and t <= slow_until:
			slow = slow_mul
		var w_trait: Dictionary = weapon.get("trait", {})
		var emp_crit := 0.0
		var emp_dmg := 1.0
		if delay_empower_ready and str(w_trait.get("type", "")) == "delay_empowers_next":
			emp_crit = float(w_trait.get("crit_bonus", 0.2))
			emp_dmg = float(w_trait.get("dmg_mul", 1.25))
		return {
			"earpiece": has_earpiece and earpiece_until >= 0 and t <= earpiece_until,
			"slow_mul": slow,
			"bonus_crit": emp_crit,
			"bonus_dmg_mul": emp_dmg,
		}

	func _current_context() -> Dictionary:
		var ctx := battle_context.duplicate()
		ctx["enemy_hp_ratio"] = float(enemy_hp) / float(maxi(enemy_max_hp, 1))
		ctx["player_hp_ratio"] = float(player_hp) / float(maxi(player_max_hp, 1))
		ctx["enemy_armor"] = enemy_armor
		ctx["corrupt_stacks"] = corrupt_stacks
		ctx["is_first_shot"] = (player_fire_count <= 1)
		return ctx

	func _player_fire(t: int) -> void:
		player_fire_count += 1
		var w_trait: Dictionary = weapon.get("trait", {})
		var w_trait_type := str(w_trait.get("type", ""))
		var pre_shot = CombatSim.build_shot(
			weapon, links, passives, bonus_damage, enemy_tags,
			_statuses(t), fusions, dot_next >= 0, player_armor, _current_context()
		)
		var ctx := _current_context()
		if int(pre_shot.blood_hp_cost) > 0 and player_hp > int(pre_shot.blood_hp_cost) + 5:
			player_hp -= int(pre_shot.blood_hp_cost)
			ctx["blood_ready"] = true
			ctx["player_hp_ratio"] = float(player_hp) / float(maxi(player_max_hp, 1))
		var shot = CombatSim.build_shot(
			weapon, links, passives, bonus_damage, enemy_tags,
			_statuses(t), fusions, dot_next >= 0, player_armor, ctx
		)
		coins_on_kill = int(shot.coins_on_kill)
		delay_empower_ready = false
		if int(shot.on_fire_armor) > 0:
			player_armor += int(shot.on_fire_armor)
		var base_count := int(shot.multicast)
		var is_first_shot := (player_fire_count == 1)
		var trait_mul := 1.0
		var trait_delay := 0.0
		if w_trait_type == "every_nth_dmg_mul" and (player_fire_count % maxi(int(w_trait.get("n", 3)), 1)) == 0:
			trait_mul *= float(w_trait.get("mul", 1.35))
		elif w_trait_type == "bell_echo" and (player_fire_count % maxi(int(w_trait.get("n", 2)), 1)) == 0:
			trait_mul *= float(w_trait.get("mul", 1.25))
		elif w_trait_type == "every_nth_delay" and (player_fire_count % maxi(int(w_trait.get("n", 2)), 1)) == 0:
			trait_delay = float(w_trait.get("delay", 0.28))
			next_attack_interval_mul *= float(w_trait.get("interval_mul", 0.85))
		var first_mul := float(shot.first_shot_mul) if is_first_shot else 1.0
		var fire_banners: Array = []
		if int(shot.cadence_n) > 0 and (player_fire_count % int(shot.cadence_n)) == 0:
			trait_mul *= float(shot.cadence_mul)
			fire_banners.append("节拍共振")
		for cr in shot.chain_reactions:
			var k := str(cr.get("kind", ""))
			if k != "" and not fire_banners.has(k):
				fire_banners.append(k)
		for fn in shot.triggered_fusions:
			var fk := "仪式·" + str(fn)
			if not fire_banners.has(fk):
				fire_banners.append(fk)
		if int(shot.blood_hp_cost) > 0 and bool(ctx.get("blood_ready", false)):
			fire_banners.append("血契献祭")
		var any_crit := false

		for index in base_count:
			if enemy_hp <= 0 or over:
				break
			var salvo_mul := 1.0
			if w_trait_type == "escalating_salvo" and index > 0:
				salvo_mul = 1.0 + float(w_trait.get("step", 0.18)) * float(index)
			_execute_single_hit(t, shot, index, base_count, trait_mul * first_mul * salvo_mul, is_first_shot and index == 0, "", trait_delay if index == 0 else 0.0, fire_banners)
			if over:
				break

		# 逆向合唱：红色不可名状武器第2次开火触发逆向回声连击
		if not over and enemy_hp > 0 and w_trait_type == "reverse_echo_chain" and (player_fire_count % max(int(w_trait.get("n", 2)), 1)) == 0:
			_execute_single_hit(t, shot, base_count, base_count + 1, float(w_trait.get("ratio", 0.65)), false, "逆向回声", 0.0, ["逆序回响"])

		# 裂口铜铃每第2发触发一次额外腐化跳动
		if not over and enemy_hp > 0 and w_trait_type == "bell_echo" and (player_fire_count % max(int(w_trait.get("n", 2)), 1)) == 0 and dot_dps > 0.0:
			_dot_tick(t, false)

		if next_fire_damage_mul != 1.0:
			next_fire_damage_mul = 1.0
		if not over:
			var gap := CombatSim.seconds_to_ms(float(shot.interval))
			if next_attack_interval_mul != 1.0:
				gap = int(round(float(gap) * next_attack_interval_mul))
				next_attack_interval_mul = 1.0
			player_next = t + gap

	func _execute_single_hit(
		t: int,
		shot: Dictionary,
		index: int,
		count: int,
		extra_mul: float,
		apply_first_delay: bool,
		custom_prefix := "",
		extra_delay := 0.0,
		hit_banners_in: Array = []
	) -> void:
		var hit_banners: Array = hit_banners_in.duplicate()
		var w_trait: Dictionary = weapon.get("trait", {})
		var w_trait_type := str(w_trait.get("type", ""))
		var pressed := 1.0
		var bowed := false
		if bow_charges > 0:
			pressed = bow_value
			bow_charges -= 1
			bowed = true
		var fire_pressed := next_fire_damage_mul
		var is_crit := false
		if float(shot.crit) > 0.0 and rng != null and rng.randf() < float(shot.crit):
			is_crit = true
		var mult := float(shot.crit_mult) if is_crit else 1.0
		if int(shot.shred_armor) > 0 and enemy_armor > 0:
			enemy_armor = max(enemy_armor - int(shot.shred_armor), 0)
		if is_crit and int(shot.crit_shred_armor) > 0 and enemy_armor > 0:
			enemy_armor = max(enemy_armor - int(shot.crit_shred_armor), 0)
		var dealt := CombatSim.floor_damage(float(shot.damage) * extra_mul * pressed * fire_pressed * mult)
		if enemy_phase_ratio > 0.0:
			dealt = CombatSim.floor_damage(float(dealt) * (1.0 - enemy_phase_ratio))
			enemy_phase_ratio = 0.0
		var absorbed := _hurt_enemy(dealt)
		var text := ""
		if custom_prefix != "":
			text = "%s%s" % [weapon_name, custom_prefix]
		elif count > 1:
			text = "%s第 %d 发" % [weapon_name, index + 1]
		else:
			text = "%s开火" % weapon_name
		if is_crit:
			text = "暴击。" + text
			if int(shot.crit_grant_armor) > 0:
				player_armor += int(shot.crit_grant_armor)
			if w_trait_type == "on_crit_next_interval_mul":
				next_attack_interval_mul *= float(w_trait.get("mul", 0.85))
			elif w_trait_type == "crit_bleed":
				_refresh_dot(t, max(dot_dps, float(w_trait.get("dps", 4.0))), float(w_trait.get("duration", 3.0)))
		if bowed:
			text += "，被压低"
		text += "，造成 %d 点伤害。" % dealt
		if absorbed > 0:
			text += "护甲挡住 %d 点。" % absorbed

		# 暴击引动右侧追击
		if is_crit and float(shot.get("crit_echo_ratio", 0.0)) > 0.0 and enemy_hp > 0:
			var echo_dmg := maxi(CombatSim.floor_damage(float(dealt) * float(shot.get("crit_echo_ratio", 0.0))), 1)
			var echo_abs := _hurt_enemy(echo_dmg)
			dealt += echo_dmg
			text += "暴击引动追击 %d 点！" % (echo_dmg - echo_abs)
			if not hit_banners.has("暴击追击"):
				hit_banners.append("暴击追击")

		# 引爆剩余持续伤害
		if float(shot.dot_detonate_ratio) > 0.0 and dot_end > t and dot_dps > 0.0 and enemy_hp > 0:
			var rem_sec := float(dot_end - t) / 1000.0
			var burst := CombatSim.floor_damage(dot_dps * rem_sec * float(shot.dot_detonate_ratio))
			if burst > 0:
				_hurt_enemy(burst)
				dealt += burst
				text += "引爆腐化造成 %d 点！" % burst
				if not hit_banners.has("腐化引爆"):
					hit_banners.append("腐化引爆")

		# 施加深渊污染层数，满 12 层且冷却就绪触发线性封顶爆裂（杜绝指数秒杀）
		if int(shot.corrupt_apply) > 0 and enemy_hp > 0:
			corrupt_stacks += int(shot.corrupt_apply)
			if corrupt_stacks >= 12 and t >= corrupt_burst_cd_until:
				corrupt_stacks -= 12
				corrupt_burst_cd_until = t + 1400
				var missing := float(maxi(enemy_max_hp - enemy_hp, 0))
				var c_burst := CombatSim.floor_damage((30.0 + minf(missing * 0.05, 110.0)) * minf(float(shot.corrupt_burst_mul), 2.0))
				enemy_hp = max(enemy_hp - c_burst, 0)
				_maybe_enrage()
				_maybe_split()
				dealt += c_burst
				text += "深渊爆裂造成 %d 点真实伤害！" % c_burst
				if not hit_banners.has("深渊爆裂"):
					hit_banners.append("深渊爆裂")
			elif corrupt_stacks > 11:
				corrupt_stacks = 11

		# 吸血回复（限制单次上限 12）
		if float(shot.lifesteal_ratio) > 0.0 and dealt > 0:
			var leech := mini(CombatSim.floor_damage(float(dealt) * float(shot.lifesteal_ratio)), 12)
			if leech > 0:
				player_hp = mini(player_max_hp, player_hp + leech)

		# 敌方荆棘反伤
		if enemy_thorns_val > 0 and enemy_hp > 0 and player_hp > 0:
			var th_abs := mini(player_armor, enemy_thorns_val)
			player_armor -= th_abs
			player_hp = max(player_hp - (enemy_thorns_val - th_abs), 0)
			if player_hp <= 0:
				_lose_dead(t)
				return

		var raw_delay := minf(float(shot.delay) + extra_delay + (float(shot.first_shot_delay) if apply_first_delay else 0.0), 0.34)
		var applied_delay := 0.0
		if raw_delay > 0.0 and enemy_hp > 0:
			var resist := 0.55 if enemy_tags.has("boss") else (0.65 if enemy_tags.has("elite") else 0.85)
			var decay := pow(0.55, float(enemy_delay_hits_in_cycle))
			var max_cycle_ms := int(round(float(enemy_interval_ms) * 0.42))
			var want_ms := CombatSim.seconds_to_ms(raw_delay * resist * decay)
			var actual_ms := mini(want_ms, maxi(max_cycle_ms - enemy_delay_ms_in_cycle, 0))
			if actual_ms > 0:
				enemy_delay_hits_in_cycle += 1
				enemy_delay_ms_in_cycle += actual_ms
				enemy_next += actual_ms
				applied_delay = float(actual_ms) / 1000.0
				text += "对方行动延后 %.2f 秒。" % applied_delay
				if int(shot.on_delay_armor) > 0:
					player_armor += int(shot.on_delay_armor)
				if int(shot.delay_trigger_every) > 0:
					delay_trigger_count += 1
					if delay_trigger_count % int(shot.delay_trigger_every) == 0:
						player_hp = mini(player_max_hp, player_hp + int(shot.delay_trigger_heal))
						player_armor += int(shot.delay_trigger_armor)
				if w_trait_type == "delay_empowers_next":
					delay_empower_ready = true

		# 持续伤害施加与叠加
		if float(shot.dot_dps) > 0.0 and float(shot.dot_duration) > 0.0:
			_refresh_dot(t, float(shot.dot_dps), float(shot.dot_duration))
		if w_trait_type == "stacking_dot":
			var new_dps := dot_dps + float(w_trait.get("dps_gain", 1.5))
			_refresh_dot(t, new_dps, float(w_trait.get("base_duration", 3.0)))

		_log(t, "player", text, dealt, {
			"is_crit": is_crit,
			"absorbed": absorbed,
			"enemy_delayed": applied_delay,
			"slot_count": links.size(),
			"active_fusions": shot.triggered_fusions,
			"banners": hit_banners,
			"reverse_echo": custom_prefix == "逆向回声",
		})
		if enemy_hp <= 0:
			_win(t)

	func _refresh_dot(t: int, dps: float, duration: float) -> void:
		dot_dps = max(dot_dps, dps)
		dot_end = max(dot_end, t + CombatSim.seconds_to_ms(duration))
		if dot_next < 0:
			dot_next = t + 1000

	func _dot_tick(t: int, advance_clock := true) -> void:
		if (advance_clock and t > dot_end) or enemy_hp <= 0:
			dot_next = -1
			return
		var dealt := CombatSim.floor_damage(dot_dps)
		var absorbed := _hurt_enemy(dealt)
		var text := "持续腐化，造成 %d 点。" % dealt
		if absorbed > 0:
			text += "护甲挡住 %d 点。" % absorbed
		_log(t, "dot", text, dealt, {"absorbed": absorbed, "dot_dps": dot_dps})
		if dot_ramp > 0.0:
			dot_dps += dot_ramp
		if on_dot_tick_armor > 0:
			player_armor += on_dot_tick_armor
		if enemy_hp <= 0:
			_win(t)
			return
		if advance_clock:
			var nxt := t + 1000
			if nxt > dot_end:
				dot_next = -1
			else:
				dot_next = nxt

	func _steal_armor_tick(t: int) -> void:
		var stolen := mini(enemy_armor, steal_armor_val)
		enemy_armor = max(enemy_armor - stolen, 0)
		player_armor += steal_armor_val
		_log(t, "system", "无名者的注视窃取了 %d 点护甲。" % steal_armor_val, steal_armor_val)
		steal_armor_next = t + steal_armor_every_ms

	func _special(item: Dictionary, t: int) -> void:
		var action := str(item.action)
		if action == "gain_armor":
			var gain := int(round(float(item.value)))
			enemy_armor += gain
			_log(t, "enemy", "%s的护甲增加了 %d 点。" % [enemy_name, gain], gain)
		elif action == "regen_hp":
			var heal := int(round(float(item.value)))
			enemy_hp = mini(enemy_max_hp, enemy_hp + heal)
			_log(t, "enemy", "%s异变再生，回复了 %d 点生命。" % [enemy_name, heal], heal)
		elif action == "steal_player_armor":
			var steal := mini(player_armor, int(round(float(item.value))))
			player_armor -= steal
			enemy_armor += steal
			_log(t, "enemy", "%s剥离了你 %d 点护甲。" % [enemy_name, steal], steal)
		elif action == "phase_shield":
			enemy_phase_ratio = clampf(float(item.value), 0.1, 0.8)
			_log(t, "enemy", "%s周身虚化，下一次受到的伤害降低 %d%%。" % [enemy_name, int(round(enemy_phase_ratio * 100.0))], 0)
		elif action == "debuff_player_damage_mul":
			bow_charges = int(item.hits)
			bow_value = float(item.value)
			_log(t, "enemy", "%s鞠了一躬。你接下来 %d 次攻击会被压低。" % [enemy_name, bow_charges], 0)
		elif action == "player_next_interval_mul":
			var mul := float(item.value)
			if player_next > t:
				var remaining := player_next - t
				player_next = t + int(round(float(remaining) * mul))
			else:
				next_attack_interval_mul *= mul
			_log(t, "enemy", "%s令你下次出手间隔乘 %s。" % [enemy_name, str(mul)], 0)
		item.next = t + int(item.every)

	func _enemy_attack(t: int) -> void:
		enemy_delay_hits_in_cycle = 0
		enemy_delay_ms_in_cycle = 0
		var hits := maxi(enemy_hit_count, 1)
		var shot_info := CombatSim.build_shot(weapon, links, passives, bonus_damage, enemy_tags, {}, fusions)
		for hit_index in hits:
			if over:
				break
			var raw := enemy_damage_value
			if incoming_cap > 0.0:
				var cap := CombatSim.floor_damage(float(player_max_hp) * incoming_cap)
				raw = mini(raw, cap)
			var absorbed := mini(player_armor, raw)
			player_armor -= absorbed
			var loss := raw - absorbed
			player_hp = max(player_hp - loss, 0)
			var text := "%s攻击，造成 %d 点伤害。" % [enemy_name, raw]
			if hits > 1:
				text = "%s第 %d 下，造成 %d 点伤害。" % [enemy_name, hit_index + 1, raw]
			if absorbed > 0:
				text += "护甲挡住 %d 点。" % absorbed
			_log(t, "enemy", text, raw, {"absorbed": absorbed, "hp_loss": loss})

			# 倒刺胸甲等护甲反伤
			if player_hp > 0 and (int(shot_info.thorns_flat) > 0 or float(shot_info.thorns_ratio) > 0.0):
				var thorns := CombatSim.floor_damage(float(shot_info.thorns_flat) + float(player_armor + absorbed) * float(shot_info.thorns_ratio))
				if thorns > 0:
					_hurt_enemy(thorns)
					_log(t, "player", "倒刺反震，造成 %d 点伤害。" % thorns, thorns)
					if enemy_hp <= 0:
						_win(t)
						break

			for script in on_hits:
				var action := str(script.get("action", ""))
				if action == "on_hit_player_interval_mul":
					slow_mul = float(script.value)
					slow_until = t + CombatSim.seconds_to_ms(float(script.duration))
				elif action == "on_hit_delay_player_next":
					var delay_ms := CombatSim.seconds_to_ms(float(script.get("value", 0.0)))
					if delay_ms != 0 and player_next > t:
						player_next += delay_ms
						_log(t, "enemy", "你的下一次出手延后了 %s 秒。" % str(script.get("value", 0.0)), 0)
				elif action == "on_hit_next_fire_damage_mul":
					next_fire_damage_mul *= float(script.get("value", 1.0))
					_log(t, "enemy", "你下一次开火的伤害乘 %s。" % str(script.get("value", 1.0)), 0)
				elif action == "corrupt_drain":
					var shred := mini(player_armor, int(script.get("armor_shred", 3)))
					player_armor -= shred
					next_fire_damage_mul *= float(script.get("dmg_mul", 0.92))
					_log(t, "enemy", "%s侵蚀了你的护甲与架势。" % enemy_name, shred)

			if loss > 0 and has_earpiece and t >= earpiece_ready_ms:
				earpiece_until = t + CombatSim.seconds_to_ms(earpiece_duration)
				earpiece_ready_ms = t + CombatSim.seconds_to_ms(earpiece_cooldown)
				if not over and player_next > t and earpiece_mul < 1.0:
					var remaining := player_next - t
					var pulled := t + int(round(remaining * earpiece_mul))
					player_next = max(pulled, t + 1)

			if player_hp <= 0:
				_lose_dead(t)
				break
		if not over:
			enemy_next = t + enemy_interval_ms

	func _hurt_enemy(dealt: int) -> int:
		var absorbed := mini(enemy_armor, dealt)
		enemy_armor -= absorbed
		enemy_hp = max(enemy_hp - (dealt - absorbed), 0)
		_maybe_enrage()
		_maybe_split()
		return absorbed

	func _maybe_split() -> void:
		if not split_ready or split_used or enemy_max_hp <= 0:
			return
		if float(enemy_hp) >= float(enemy_max_hp) * split_ratio:
			return
		split_used = true
		enemy_hit_count += split_extra_hits
		enemy_interval_ms = int(round(float(enemy_interval_ms) * split_interval_mul))
		_log(time_ms, "enemy", "%s异变分裂！每次行动追加 %d 下攻击。" % [enemy_name, split_extra_hits], 0)

	func _maybe_enrage() -> void:
		if not enrage_ready or enrage_used:
			return
		if enemy_max_hp <= 0:
			return
		if float(enemy_hp) >= float(enemy_max_hp) * enrage_ratio:
			return
		enrage_used = true
		enemy_damage_value = CombatSim.floor_damage(float(enemy_damage_value) * enrage_damage_mul)
		enemy_interval_ms = int(round(float(enemy_interval_ms) * enrage_interval_mul))
		_log(time_ms, "enemy", "%s进入狂暴：伤害 ×%s，间隔 ×%s。" % [enemy_name, str(enrage_damage_mul), str(enrage_interval_mul)], 0)

	func _win(t: int) -> void:
		if over:
			return
		var healed := 0
		if on_kill_heal > 0:
			var before := player_hp
			player_hp = mini(player_max_hp, player_hp + on_kill_heal)
			healed = player_hp - before
		over = true
		win = true
		reason = "kill"
		time_ms = t
		var text := "%s倒下了。" % enemy_name
		if healed > 0:
			text += "你收回 %d 点生命。" % healed
		_log(t, "system", text, healed)

	func _lose_dead(t: int) -> void:
		if over:
			return
		over = true
		win = false
		reason = "dead"
		time_ms = t
		_log(t, "system", "你倒下了。", 0)

	func _lose_timeout() -> void:
		if over:
			return
		over = true
		win = false
		reason = "timeout"
		time_ms = TIMEOUT_MS
		_log(TIMEOUT_MS, "system", "一分钟过去了，这一仗算你失败。", 0)

	func _log(t: int, kind: String, text: String, amount: int, extra := {}) -> void:
		var entry := {
			"t": t / 1000.0,
			"t_ms": t,
			"kind": kind,
			"text": text,
			"amount": amount,
			"player_hp": player_hp,
			"player_max_hp": player_max_hp,
			"player_armor": player_armor,
			"enemy_hp": enemy_hp,
			"enemy_max_hp": enemy_max_hp,
			"enemy_armor": enemy_armor,
		}
		for k in extra:
			entry[k] = extra[k]
		events.append(entry)
