extends SceneTree

const ArenaScreenScript = preload("res://scripts/action/arena_screen.gd")
const GameDataScript = preload("res://scripts/autoload/game_data.gd")
const MetaStateScript = preload("res://scripts/autoload/meta_state.gd")
const SfxPlayerScript = preload("res://scripts/autoload/sfx_player.gd")

var failures: Array = []


func _initialize() -> void:
	if root.get_node_or_null("GameData") == null:
		var gd: Node = GameDataScript.new()
		gd.name = "GameData"
		root.add_child(gd)
	if root.get_node_or_null("MetaState") == null:
		var ms: Node = MetaStateScript.new()
		ms.name = "MetaState"
		root.add_child(ms)
	if root.get_node_or_null("SfxPlayer") == null:
		var sfx: Node = SfxPlayerScript.new()
		sfx.name = "SfxPlayer"
		root.add_child(sfx)
	var code := _run()
	quit(code)


func _run() -> int:
	var db := Content.new()
	db.load_all()
	if not db.errors.is_empty():
		print("BENCHMARK FAIL: Content errors")
		return 1

	print("=== v0.3 Phase 1 全术式升星与白板基准测试 ===")

	# 1. 白板基准：全白板左轮 + 4件1★白板术式 + 0被动 vs F3 最终Boss (boss_seated_below) -> 应几乎无法通关 (0/3)
	var white_wins := 0
	var white_dmg_ratio_sum := 0.0
	for s_i in [101, 202, 303]:
		var w_res := _sim_boss(db, "weapon_revolver_old", [
			{"id": "link_brass_mag", "star": 1},
			{"id": "link_chapel_clasp", "star": 1},
			{"id": "link_double_barrel_clamp", "star": 1},
			{"id": "link_copper_pipe", "star": 1},
		], [], 3, 10, s_i)
		if bool(w_res.win):
			white_wins += 1
		white_dmg_ratio_sum += float(w_res.boss_dmg_ratio)
	print(" - 白板基准(无被动/1★白武白术) vs F3 Boss: 胜率 %d/3 | 平均削血 %.1f%%" % [
		white_wins, (white_dmg_ratio_sum / 3.0) * 100.0
	])
	_check(white_wins == 0, "全白板无被动构筑挑战第3层最终Boss几乎无法通关（胜率 %d/3 == 0）" % white_wins)

	# 2. 遍历全部 92 个术式 1★/2★/3★ 编译与强度递增审计
	var broken_spells := 0
	var star_scale_ok := 0
	var star_scale_fail := 0
	var rev := db.weapon("weapon_revolver_old")
	var spec := db.weapon("weapon_living_specimen_box")
	for raw_l in db.link_list:
		var l: Dictionary = raw_l
		var lid := str(l.get("id", ""))
		var sk := str(l.get("spell_kind", "modifier"))
		var plans := []
		for st in [1, 2, 3]:
			var l_copy := l.duplicate()
			l_copy["star"] = st
			var chain_test: Array = []
			if sk == "projectile":
				chain_test = [l_copy]
			elif sk == "summon":
				chain_test = [l_copy]
			elif sk == "trigger":
				chain_test = [db.link("link_brass_mag"), l_copy, db.link("link_burnt_page")]
			else:
				chain_test = [l_copy, db.link("link_brass_mag")]
			var w_use := spec if sk == "summon" else rev
			var p := SpellCompiler.compile(w_use, chain_test, [], 0, db.fusions)
			if not bool(p.get("has_playable_spell", false)):
				broken_spells += 1
			plans.append(p)
		if sk == "projectile":
			var d1 := float(plans[0].front_projectiles[0].damage)
			var d2 := float(plans[1].front_projectiles[0].damage)
			var d3 := float(plans[2].front_projectiles[0].damage)
			if d2 > d1 * 1.6 and d3 > d2 * 1.5:
				star_scale_ok += 1
			else:
				star_scale_fail += 1
				print("  ! projectile star fail %s: %.1f -> %.1f -> %.1f" % [lid, d1, d2, d3])
		elif sk == "summon":
			var s1 := float(plans[0].summon_spawns[0].damage)
			var s2 := float(plans[1].summon_spawns[0].damage)
			var s3 := float(plans[2].summon_spawns[0].damage)
			if s2 > s1 * 1.6 and s3 > s2 * 1.5:
				star_scale_ok += 1
			else:
				star_scale_fail += 1
				print("  ! summon star fail %s: %.1f -> %.1f -> %.1f" % [lid, s1, s2, s3])
	print(" - 全 %d 术式 1★/2★/3★ 编译审计：失效=%d | 攻击/召唤升星曲线达标=%d / 异常=%d" % [
		db.link_list.size(), broken_spells, star_scale_ok, star_scale_fail
	])
	_check(db.link_list.size() >= 65 and db.link_list.size() <= 78 and broken_spells == 0 and star_scale_fail == 0,
		"全部 %d 枚术式在 1★/2★/3★ 下均无报错且升星梯度正常" % db.link_list.size())

	# 3. 3层完整掉落与血肉熔炉升星产出仿真（5局平均）
	var tot_s2 := 0
	var tot_s3 := 0
	for run_i in 5:
		var rf := RunFlow.new()
		rf.setup(db, {"scrap": 0, "weapon_id": "weapon_revolver_old", "stash_links": [], "stash_passives": [], "upgrades": {}}, 5000 + run_i)
		for fl in [1, 2, 3]:
			rf.floor = fl
			for stg in range(1, 10):
				rf.stage = stg
				rf.room_type = "elite" if stg in [4, 7] else "fight"
				var offers := rf._roll_links()
				if not offers.is_empty():
					# AI 贪心挑选可凑 3 合 1 升星的同名术式
					var best_c: Dictionary = offers[0]
					var best_cnt := -1
					for oc in offers:
						var od: Dictionary = oc
						var oid := str(od.get("id", ""))
						var ostar := clampi(int(od.get("star", 1)), 1, 3)
						var cnt := 0
						for oe in rf.owned_links:
							if str(oe.get("id", "")) == oid and int(oe.get("star", 1)) == ostar:
								cnt += 1
						if cnt > best_cnt:
							best_cnt = cnt
							best_c = od
					rf._add_link(str(best_c.get("id", "")), clampi(int(best_c.get("star", 1)), 1, 3))
			# 触发随身同名同星×3自动升星 + 血肉熔炉定向献祭
			rf.auto_merge_links()
			rf._enter_room("forge")
			for _pass in 2:
				if rf.forge_sacrifices_left <= 0:
					break
				var target_u := ""
				var target_r_idx := 99
				for oe in rf.owned_links:
					if int(oe.get("star", 1)) == 1:
						var r_idx := LootSystem.rarity_index(str(db.link(str(oe.get("id", ""))).get("rarity", "white")))
						if target_u == "" or r_idx < target_r_idx:
							target_u = str(oe.get("uid", ""))
							target_r_idx = r_idx
				if target_u == "":
					break
				var fods: Array[String] = []
				for oe in rf.owned_links:
					var ou := str(oe.get("uid", ""))
					if ou != target_u and LootSystem.rarity_index(str(db.link(str(oe.get("id", ""))).get("rarity", "white"))) >= target_r_idx:
						fods.append(ou)
						if fods.size() >= 2:
							break
				if fods.size() == 2:
					rf.forge_sacrifice_upgrade(target_u, fods[0], fods[1])
		for oe in rf.owned_links:
			var st_o := int(oe.get("star", 1))
			if st_o == 2:
				tot_s2 += 1
			elif st_o >= 3:
				tot_s3 += 1
	var avg_s2 := float(tot_s2) / 5.0
	var avg_s3 := float(tot_s3) / 5.0
	print(" - 3层模拟通关持有星级均值：2★=%.1f件 | 3★=%.1f件" % [avg_s2, avg_s3])
	_check(avg_s2 >= 2.0, "3层亲和+自动升星+定向献祭可稳定产出高星构筑（均2★=%.1f, 3★=%.1f）" % [avg_s2, avg_s3])

	# 4. 成体系升星连携构筑击败 F3 Boss 与 F4 外神
	var syn_f3 := _sim_boss(db, "weapon_unspoken_choir", [
		{"id": "link_crimson_amplifier", "star": 2},
		{"id": "link_outer_corrupt_eye", "star": 2},
		{"id": "link_nyarlath_prism", "star": 2},
		{"id": "link_void_conduit", "star": 2},
		{"id": "link_silver_rail", "star": 2},
		{"id": "link_boiling_bile", "star": 3},
		{"id": "link_executioner_pendulum", "star": 2},
		{"id": "link_apocalypse_codex", "star": 2},
		{"id": "link_abyss_time_anchor", "star": 2},
		{"id": "link_kings_gold_scale", "star": 2},
	], ["pas_salt_crystal", "pas_missing_notes", "pas_lead_seal_valve", "pas_whispering_bile"], 3, 10, 808)
	print(" - 成型升星构筑 vs F3 Boss: 胜=%s | %.1fs | 余血 %d" % [
		"是" if bool(syn_f3.win) else "否", float(syn_f3.time), int(syn_f3.hp_end)
	])
	_check(bool(syn_f3.win), "成体系升星连携构筑可稳定击杀第3层终极Boss（%.1fs）" % float(syn_f3.time))

	var syn_f4 := _sim_boss(db, "weapon_unspoken_choir", [
		{"id": "link_crimson_amplifier", "star": 2},
		{"id": "link_outer_corrupt_eye", "star": 2},
		{"id": "link_nyarlath_prism", "star": 2},
		{"id": "link_void_conduit", "star": 2},
		{"id": "link_silver_rail", "star": 2},
		{"id": "link_boiling_bile", "star": 3},
		{"id": "link_executioner_pendulum", "star": 2},
		{"id": "link_apocalypse_codex", "star": 2},
		{"id": "link_abyss_time_anchor", "star": 2},
		{"id": "link_kings_gold_scale", "star": 2},
	], ["pas_salt_crystal", "pas_missing_notes", "pas_lead_seal_valve", "pas_whispering_bile"], 4, 1, 909)
	print(" - 成型升星构筑 vs F4 外神: 胜=%s | %.1fs | 余血 %d" % [
		"是" if bool(syn_f4.win) else "否", float(syn_f4.time), int(syn_f4.hp_end)
	])
	_check(bool(syn_f4.win), "成体系升星连携构筑可稳定击败终局外神（%.1fs）" % float(syn_f4.time))

	if not failures.is_empty():
		print("BENCHMARK FAIL %d" % failures.size())
		for f in failures:
			print(" - ", f)
		return 1
	print("SPELL BENCHMARK PASS")
	return 0


func _sim_boss(db: Content, wid: String, link_specs: Array, passives: Array, floor_num: int, stage_num: int, seed_val: int) -> Dictionary:
	var flow := RunFlow.new()
	flow.setup(db, {"scrap": 0, "weapon_id": wid, "stash_links": [], "stash_passives": [], "upgrades": {}}, seed_val)
	flow.floor = floor_num
	flow.stage = stage_num
	flow.room_type = "boss"
	if floor_num >= 4:
		flow.outer_god_id = "outer_god_clockmaker"
	flow.clear_chain()
	flow.owned_links.clear()
	for ls in link_specs:
		var lsd: Dictionary = ls
		flow.equip_link(flow._add_link(str(lsd.id), int(lsd.get("star", 1))))
	for pid in passives:
		flow._try_equip_passive(flow._add_passive(str(pid)))
	flow.hp = flow.max_hp()
	flow.enter_action_battle()

	var arena: ArenaScreen = ArenaScreenScript.new()
	arena.setup(flow, true)
	arena._init_combat_state()
	var init_boss_hp := 1.0
	if not arena.enemies.is_empty():
		init_boss_hp = maxf(float((arena.enemies[0] as Dictionary).get("max_hp", 1.0)), 1.0)

	var dt := 0.05
	var max_t := 75.0
	while not arena.battle_over and not arena.room_cleared and arena.sim_elapsed < max_t:
		var nearest := arena._nearest_enemy(arena.player_pos)
		if not nearest.is_empty():
			var to_e := (nearest.pos as Vector2) - arena.player_pos
			var dist := to_e.length()
			var dir := to_e / maxf(dist, 0.001)
			arena.aim_dir = dir
			if arena.aberration.berserk_active:
				arena.sim_move_input = dir
				arena.sim_fire_held = true
			else:
				var strafe := Vector2(-dir.y, dir.x)
				var mv := (dir + strafe * 0.55) if dist > 260.0 else ((-dir + strafe * 0.65) if dist < 130.0 else strafe)
				arena.sim_move_input = mv.normalized()
				var danger := dist < 85.0
				if not danger:
					for eb in arena.enemy_bullets:
						if ((eb as Dictionary).get("pos", Vector2.ZERO) as Vector2).distance_to(arena.player_pos) < 70.0:
							danger = true
							break
				if danger and arena.dash_cd <= 0.0:
					arena._try_dash()
				arena.sim_fire_held = true
		else:
			arena.sim_fire_held = false
		arena.step_sim(dt)

	var win := arena.room_cleared and int(arena.hp) > 0
	var rem_hp := float((arena.enemies[0] as Dictionary).get("hp", 0.0)) if not arena.enemies.is_empty() else 0.0
	var out := {
		"win": win,
		"time": arena.sim_elapsed,
		"hp_end": int(arena.hp),
		"boss_dmg_ratio": clampf(1.0 - rem_hp / init_boss_hp, 0.0, 1.0),
	}
	arena.free()
	return out


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("OK ", msg)
	else:
		failures.append(msg)
		print("FAIL ", msg)
