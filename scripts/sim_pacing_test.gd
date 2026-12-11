extends SceneTree


func _init() -> void:
	var code := _run()
	quit(code)


func _run() -> int:
	var db := Content.new()
	db.load_all()
	if not db.errors.is_empty():
		print("DATA ERRORS: ", db.errors)
		return 1

	var f1_stats := _simulate_runs(db, 30, 1)
	var f3_stats := _simulate_runs(db, 20, 3)

	print("=== FLOOR 1 (30 RUNS, 10 ROOMS EACH) ===")
	_print_stats(f1_stats)
	print("=== FULL 3 FLOORS + OUTER GOD (20 RUNS) ===")
	_print_stats(f3_stats)
	return 0


func _simulate_runs(db: Content, run_count: int, max_floor: int) -> Dictionary:
	var wins := 0
	var normal_times: Array = []
	var elite_times: Array = []
	var boss_times: Array = []
	var run_combat_secs: Array = []
	var run_est_minutes: Array = []
	var win_est_minutes: Array = []
	var og_unlocked := 0
	var og_wins := 0
	var og_times: Array = []
	var death_stages: Array = []

	for r in run_count:
		var meta := {
			"scrap": 4,
			"weapon_id": "weapon_revolver_old",
			"stash_links": [],
			"stash_passives": [],
			"upgrades": {"meta_hp_1": (r % 2 == 1), "meta_damage_1": (r % 3 == 0)},
		}
		var flow := RunFlow.new()
		flow.setup(db, meta, 5000 + r * 37)
		var total_combat_s := 0.0
		var total_real_s := 35.0 # 房子据点整备估算
		var alive := true

		for _step in max_floor * 12:
			if flow.phase == "route_choice":
				total_real_s += 8.0
				var pick_idx := _choose_route(flow)
				flow.choose_route(pick_idx)

			if flow.phase == "non_combat":
				total_real_s += _play_non_combat(flow)
				flow.continue_non_combat()
				flow.next_stage()
				if flow.phase == "clear":
					if flow.floor >= max_floor:
						break
					flow.enter_next_floor()
					total_real_s += 10.0
				continue

			# prep: 整理链条
			_optimize_chain(flow)
			_trim_caps(flow)
			total_real_s += 18.0
			var rt := flow.room_type
			if not flow.confirm_prep():
				alive = false
				break
			var fight_t := float(flow.last_result.get("time", 0.0))
			total_combat_s += fight_t
			# 玩家观看自动战斗时间（1x~2x 实际耗时约 fight_t * 0.75 + 2s）
			total_real_s += clampf(fight_t * 0.75, 4.0, 32.0) + 2.0

			if rt == "boss":
				boss_times.append(fight_t)
			elif rt == "elite":
				elite_times.append(fight_t)
			else:
				normal_times.append(fight_t)

			if not bool(flow.last_result.win):
				alive = false
				death_stages.append("F%d-%d" % [flow.floor, flow.stage])
				break

			# 战后选牌
			while flow.phase in ["reward_link", "reward_passive", "reward_weapon"]:
				total_real_s += 12.0
				if flow.phase == "reward_link":
					flow.pick_link(_pick_best_link(flow))
				elif flow.phase == "reward_passive":
					flow.pick_passive(_pick_best_passive(flow))
				elif flow.phase == "reward_weapon":
					var best_w := _pick_best_weapon(flow)
					if best_w != "":
						flow.pick_weapon_offer(best_w)
					else:
						flow.skip_weapon_offer()
			flow.next_stage()
			if flow.phase == "clear":
				if flow.floor >= max_floor:
					break
				flow.enter_next_floor()
				total_real_s += 10.0

		if alive and flow.phase == "clear" and flow.floor >= max_floor:
			wins += 1
			win_est_minutes.append(total_real_s / 60.0)
			if max_floor >= 3 and flow.can_enter_outer_god():
				og_unlocked += 1
				if flow.enter_outer_god():
					_optimize_chain(flow)
					_trim_caps(flow)
					if flow.confirm_prep():
						og_times.append(float(flow.last_result.get("time", 0.0)))
						if bool(flow.last_result.win):
							og_wins += 1
		run_combat_secs.append(total_combat_s)
		run_est_minutes.append(total_real_s / 60.0)

	return {
		"runs": run_count,
		"wins": wins,
		"win_rate": float(wins) / float(run_count),
		"avg_normal_s": _avg(normal_times),
		"avg_elite_s": _avg(elite_times),
		"avg_boss_s": _avg(boss_times),
		"avg_total_combat_s": _avg(run_combat_secs),
		"avg_est_minutes": _avg(run_est_minutes),
		"avg_win_minutes": _avg(win_est_minutes),
		"og_unlocked": og_unlocked,
		"og_wins": og_wins,
		"avg_og_s": _avg(og_times),
		"deaths": death_stages,
	}


func _choose_route(flow: RunFlow) -> int:
	var c0 := str(flow.route_choices[0])
	var c1 := str(flow.route_choices[1])
	var low_hp := flow.hp < int(float(flow.max_hp()) * 0.60)
	if low_hp:
		if c0 == "rest":
			return 0
		if c1 == "rest":
			return 1
		if c0 == "shop" and flow.coins >= 22:
			return 0
		if c1 == "shop" and flow.coins >= 22:
			return 1
		if c0 == "elite" and c1 != "elite":
			return 1
		if c1 == "elite" and c0 != "elite":
			return 0
	if flow.hp >= int(float(flow.max_hp()) * 0.65):
		if c0 == "elite":
			return 0
		if c1 == "elite":
			return 1
	if flow.coins >= 50:
		if c0 == "shop":
			return 0
		if c1 == "shop":
			return 1
	return 0


func _play_non_combat(flow: RunFlow) -> float:
	if flow.room_type == "rest":
		if flow.hp < int(float(flow.max_hp()) * 0.72):
			flow.rest_heal()
		elif not bool(flow.current_weapon().get("slot_locked", false)) and flow.chain_slot_cap() < 10:
			flow.rest_expand_slot()
		else:
			flow.rest_forge_weapon()
		return 15.0
	elif flow.room_type == "reward":
		if flow.chain.size() < flow.chain_slot_cap():
			flow.choose_reward_room_option("link")
			flow.pick_room_reward(_pick_best_link(flow))
		else:
			flow.choose_reward_room_option("weapon")
			var w := _pick_best_weapon(flow)
			if w == "" and not flow.weapon_choices.is_empty():
				w = str(flow.weapon_choices[0].id)
			if w != "":
				flow.pick_room_reward(w)
		return 18.0
	elif flow.room_type == "event":
		flow.choose_event_option("b")
		return 14.0
	elif flow.room_type == "shop":
		if flow.hp < int(float(flow.max_hp()) * 0.65):
			flow.shop_buy(flow.shop_items.size() - 1)
		for i in flow.shop_items.size() - 1:
			var entry: Dictionary = flow.shop_items[i]
			if not bool(entry.sold) and flow.coins >= int(entry.price):
				if str(entry.kind) == "weapon" and LootSystem.rarity_index(str(entry.item.rarity)) > LootSystem.rarity_index(str(flow.current_weapon().rarity)):
					flow.shop_buy(i)
				elif str(entry.kind) != "weapon":
					flow.shop_buy(i)
		return 26.0
	return 10.0


func _optimize_chain(flow: RunFlow) -> void:
	# 若背包有未装备连携且槽未满，优先补满；再用邻接/全对交换爬山最大化 DPS
	for item in flow.owned_links:
		if flow.chain.size() >= flow.chain_slot_cap():
			break
		if not flow.chain.has(str(item.uid)):
			flow.equip_link(str(item.uid))
	var best_score := _score_shot(flow.preview())
	for _pass in 2:
		for i in flow.chain.size():
			for j in range(i + 1, flow.chain.size()):
				var tmp = flow.chain[i]
				flow.chain[i] = flow.chain[j]
				flow.chain[j] = tmp
				var sc := _score_shot(flow.preview())
				if sc > best_score:
					best_score = sc
				else:
					flow.chain[j] = flow.chain[i]
					flow.chain[i] = tmp


func _trim_caps(flow: RunFlow) -> void:
	while flow.over_link_cap():
		var dropped := false
		for item in flow.owned_links:
			if not flow.chain.has(str(item.uid)):
				flow.discard_link(str(item.uid))
				dropped = true
				break
		if not dropped:
			flow.discard_link(str(flow.owned_links[0].uid))
	while flow.over_passive_cap():
		var dropped := false
		for item in flow.owned_passives:
			if not flow.equipped_passives.has(str(item.uid)):
				flow.discard_passive(str(item.uid))
				dropped = true
				break
		if not dropped:
			flow.discard_passive(str(flow.owned_passives[0].uid))


func _score_shot(s: Dictionary) -> float:
	var dps := float(s.damage) * (1.0 + float(s.crit) * (float(s.crit_mult) - 1.0)) * float(s.multicast) / maxf(float(s.interval), 0.3)
	dps += float(s.dot_dps) * 1.1 + float(s.delay) * 12.0 + float(s.on_fire_armor) * 2.2
	return dps


func _pick_best_link(flow: RunFlow) -> String:
	var best_id := str(flow.link_choices[0].id)
	var best_r := -1
	for c in flow.link_choices:
		var r := LootSystem.rarity_index(str(c.rarity))
		if r > best_r:
			best_r = r
			best_id = str(c.id)
	return best_id


func _pick_best_passive(flow: RunFlow) -> String:
	var best_id := str(flow.passive_choices[0].id)
	var best_r := -1
	for c in flow.passive_choices:
		var r := LootSystem.rarity_index(str(c.rarity))
		if r > best_r:
			best_r = r
			best_id = str(c.id)
	return best_id


func _pick_best_weapon(flow: RunFlow) -> String:
	var cur_r := LootSystem.rarity_index(str(flow.current_weapon().rarity))
	var best_id := ""
	var best_score := float(cur_r) * 10.0 + float(flow.chain_slot_cap()) * 3.0
	for w in flow.weapon_choices:
		var locked := bool(w.get("slot_locked", false))
		var eff_slots := int(w.link_slots) if locked else mini(int(w.link_slots) + flow.bonus_slots_for(str(w.id)), 10)
		var sc := float(LootSystem.rarity_index(str(w.rarity))) * 10.0 + float(eff_slots) * 3.0 + (8.0 if locked else 0.0)
		if sc > best_score:
			best_score = sc
			best_id = str(w.id)
	return best_id


func _avg(arr: Array) -> float:
	if arr.is_empty():
		return 0.0
	var s := 0.0
	for v in arr:
		s += float(v)
	return s / float(arr.size())


func _print_stats(st: Dictionary) -> void:
	print("  win_rate = %d/%d (%.1f%%)" % [st.wins, st.runs, float(st.win_rate) * 100.0])
	print("  avg_normal_fight = %.1fs | avg_elite_fight = %.1fs | avg_boss_fight = %.1fs" % [st.avg_normal_s, st.avg_elite_s, st.avg_boss_s])
	print("  avg_total_combat = %.1fs | est_all_runs = %.1f min | est_win_run = %.1f min" % [st.avg_total_combat_s, st.avg_est_minutes, st.avg_win_minutes])
	if int(st.get("og_unlocked", 0)) > 0:
		print("  outer_god = unlocked %d, wins %d, avg_fight = %.1fs" % [st.og_unlocked, st.og_wins, st.avg_og_s])
	if not st.deaths.is_empty():
		print("  deaths = ", st.deaths)
