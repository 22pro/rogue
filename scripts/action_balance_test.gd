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
		print("BALANCE FAIL: Content errors")
		return 1

	print("=== v2.1 实时动作数值平衡自测压测 ===")
	var setups := [
		{
			"name": "旧左轮(revolver)",
			"wid": "weapon_revolver_old",
			"links": ["link_brass_mag", "link_burnt_page", "link_damp_detonator", "link_dark_tide_core"],
			"passives": ["pas_silver_ring"],
		},
		{
			"name": "旧煤油提灯(lantern)",
			"wid": "weapon_kerosene_lamp",
			"links": ["link_brass_mag", "link_burnt_page", "link_chapel_clasp", "link_mirror_shard"],
			"passives": ["pas_silver_ring"],
		},
		{
			"name": "手摇留声机(gramophone)",
			"wid": "weapon_brass_gramophone",
			"links": ["link_brass_mag", "link_burnt_page", "link_redirect_gear", "link_salt_needle"],
			"passives": ["pas_silver_ring"],
		},
		{
			"name": "活体标本箱(specimen)",
			"wid": "weapon_living_specimen_box",
			"links": ["link_dark_tide_core", "link_amber_bell", "link_burnt_page", "link_redirect_gear"],
			"passives": ["pas_silver_ring"],
		},
		{
			"name": "双相棱镜盒(prism)",
			"wid": "weapon_biphase_prism",
			"links": [
				"link_brass_mag", "link_burnt_page", "link_chapel_clasp", "link_mirror_shard",
				"link_dark_inkstone", "link_black_tape", "link_redirect_gear", "link_salt_needle",
			],
			"passives": ["pas_silver_ring"],
		},
	]

	var avg_ttks: Array[float] = []
	for spec in setups:
		var tot_t := 0.0
		var tot_hp := 0.0
		var tot_ab := 0.0
		var wins := 0
		for seed_i in [101, 202, 303]:
			var res := _sim_fight(db, str(spec.wid), spec.links, spec.passives, 1, 5, "fight", seed_i)
			if bool(res.win):
				wins += 1
				tot_t += float(res.time)
				tot_hp += float(res.hp_end)
			tot_ab += float(res.peak_ab)
		var mean_t := tot_t / float(maxi(wins, 1))
		var mean_hp := tot_hp / float(maxi(wins, 1))
		var mean_ab := tot_ab / 3.0
		avg_ttks.append(mean_t)
		print(" - %-26s | 胜率 %d/3 | 平均耗时 %.1fs | 余血 %.0f | 峰值畸变 %.0f%%" % [
			str(spec.name), wins, mean_t, mean_hp, mean_ab
		])
		_check(wins >= 3, "%s 稳定通关第1层中段战斗 (%d/3)" % [str(spec.name), wins])
		_check(mean_t >= 4.0 and mean_t <= 36.0, "%s 清房耗时在健康区间 (%.1fs)" % [str(spec.name), mean_t])

	var min_ttk := 999.0
	var max_ttk := 0.0
	for t in avg_ttks:
		min_ttk = minf(min_ttk, t)
		max_ttk = maxf(max_ttk, t)
	var ratio := max_ttk / maxf(min_ttk, 0.1)
	print(" -> 5 大载匣清房耗时极差比 = %.2fx (min=%.1fs, max=%.1fs)" % [ratio, min_ttk, max_ttk])
	_check(ratio <= 2.35, "5 大载匣横向平衡达标（极差比 %.2fx <= 2.35x）" % ratio)

	print("\n--- 三层递进难度与 Boss / 外神 / 堕落流压测 ---")
	var stages := [
		{
			"label": "F1-S1 初始白装",
			"floor": 1, "stage": 1, "rtype": "fight",
			"wid": "weapon_revolver_old",
			"links": ["link_brass_mag"],
			"passives": [],
		},
		{
			"label": "F1-S4 精英侍者",
			"floor": 1, "stage": 4, "rtype": "elite",
			"wid": "weapon_rusty_shotgun",
			"links": ["link_brass_mag", "link_burnt_page", "link_mirror_shard", "link_chapel_clasp"],
			"passives": ["pas_silver_ring", "pas_missing_notes"],
		},
		{
			"label": "F1-S10 层主房东 Boss",
			"floor": 1, "stage": 10, "rtype": "boss",
			"wid": "weapon_keymaster_lantern",
			"links": ["link_lead_primer", "link_burnt_page", "link_mirror_shard", "link_chapel_clasp", "link_boiling_bile", "link_wax_seal"],
			"passives": ["pas_silver_ring", "pas_salt_crystal", "pas_missing_notes"],
		},
		{
			"label": "F2-S5 第2层精英",
			"floor": 2, "stage": 5, "rtype": "elite",
			"wid": "weapon_mirror_lancet",
			"links": ["link_silver_rail", "link_burnt_page", "link_chapel_clasp", "link_void_conduit", "link_dark_inkstone", "link_salt_needle", "link_echo_prism", "link_wax_seal"],
			"passives": ["pas_silver_ring", "pas_missing_notes", "pas_whispering_bile"],
		},
		{
			"label": "F2-S10 长桌主人 Boss",
			"floor": 2, "stage": 10, "rtype": "boss",
			"wid": "weapon_starless_carbine",
			"links": ["link_crimson_amplifier", "link_outer_corrupt_eye", "link_silver_rail", "link_burnt_page", "link_salt_needle", "link_nyarlath_prism", "link_wax_seal"],
			"passives": ["pas_silver_ring", "pas_missing_notes", "pas_lead_seal_valve"],
		},
		{
			"label": "F3-S10 坐底那位 Boss",
			"floor": 3, "stage": 10, "rtype": "boss",
			"wid": "weapon_unspoken_choir",
			"links": [
				"link_crimson_amplifier", "link_outer_corrupt_eye", "link_nyarlath_prism", "link_void_conduit",
				"link_silver_rail", "link_seething_vitriol", "link_executioner_pendulum", "link_apocalypse_codex", "link_abyss_time_anchor", "link_kings_gold_scale",
			],
			"passives": ["pas_silver_ring", "pas_missing_notes", "pas_lead_seal_valve", "pas_whispering_bile"],
		},
		{
			"label": "F4 外神·停摆观测者",
			"floor": 4, "stage": 1, "rtype": "boss",
			"wid": "weapon_unspoken_choir",
			"links": [
				"link_crimson_amplifier", "link_outer_corrupt_eye", "link_nyarlath_prism", "link_void_conduit",
				"link_silver_rail", "link_seething_vitriol", "link_executioner_pendulum", "link_apocalypse_codex", "link_abyss_time_anchor", "link_kings_gold_scale",
			],
			"passives": ["pas_silver_ring", "pas_missing_notes", "pas_lead_seal_valve", "pas_whispering_bile"],
		},
		{
			"label": "F3-S5 外神之肉全异变",
			"floor": 3, "stage": 5, "rtype": "fight",
			"wid": "weapon_revolver_old",
			"links": [],
			"passives": ["pas_outer_god_flesh"],
		},
	]

	print("\n--- 5 大初始载匣零改动（仅自带低阶法术）首房可玩性验证 ---")
	for swid in ["weapon_revolver_old", "weapon_kerosene_lamp", "weapon_brass_gramophone", "weapon_living_specimen_box", "weapon_biphase_prism"]:
		var sw_def := db.weapon(swid)
		var sw_starters: Array = sw_def.get("starter_spells", [])
		var sres := _sim_fight(db, swid, sw_starters, [], 1, 1, "fight", 777)
		print(" - 裸装自带法术 %-20s | 胜=%s | %.1fs | 余血 %d" % [str(sw_def.name), "是" if bool(sres.win) else "否", float(sres.time), int(sres.hp_end)])
		_check(bool(sres.win), "%s 仅靠自带初始低阶法术可打穿 F1-S1" % str(sw_def.name))

	var est_normal_t := 0.0
	var est_boss_t := 0.0
	for st in stages:
		var res := _sim_fight(db, str(st.wid), st.links, st.passives, int(st.floor), int(st.stage), str(st.rtype), 515)
		print(" - %-22s | 胜=%s | 耗时 %.1fs | 余血 %d/%d | 峰值畸变 %.0f%%" % [
			str(st.label), "是" if bool(res.win) else "否", float(res.time), int(res.hp_end), int(res.hp_max), float(res.peak_ab)
		])
		_check(bool(res.win), "%s 实测可通关" % str(st.label))
		if str(st.label).begins_with("F1-S1"):
			est_normal_t = float(res.time)
		elif str(st.rtype) == "boss":
			est_boss_t += float(res.time)

	# Full 3 floors (~16 combats + 3 elites + 3 bosses + 8 non-combat/prep/loot ~ 6.5 min UI)
	var est_run_min := (est_normal_t * 16.0 + 22.0 * 3.0 + est_boss_t + 420.0) / 60.0
	print(" -> 估算完整三层单局节奏 ≈ %.1f 分钟（含非战斗/选卡/整备操作）" % est_run_min)

	if failures.is_empty():
		print("BALANCE PASS")
		return 0
	print("BALANCE FAIL %d" % failures.size())
	for f in failures:
		print(" - ", f)
	return 1


func _sim_fight(db: Content, wid: String, link_ids: Array, passive_ids: Array, fnum: int, stg: int, rtype: String, seed_val: int) -> Dictionary:
	var flow := RunFlow.new()
	flow.setup(db, {"scrap": 10, "weapon_id": wid, "stash_links": [], "stash_passives": [], "upgrades": {}}, seed_val)
	flow.floor = fnum
	flow.stage = stg
	flow.room_type = rtype
	if fnum >= 4:
		flow.outer_god_id = "outer_god_clockmaker"
	flow.phase = "prep"
	flow.equip_new_weapon(wid, true)
	flow.clear_chain()
	for i in link_ids.size():
		var lid := str(link_ids[i])
		if lid == "":
			continue
		flow.place_link_in_slot(flow._add_link(lid), i)
	for pid in passive_ids:
		flow._try_equip_passive(flow._add_passive(str(pid)))
	flow.hp = flow.max_hp()
	flow.enter_action_battle()

	var arena := ArenaScreenScript.new()
	arena.setup(flow, true)
	arena._init_combat_state()

	var dt := 0.05
	var max_t := 90.0
	var peak_ab := 0.0
	var dash_think := 0.0
	while not arena.room_cleared and not arena.battle_over and arena.sim_elapsed < max_t:
		dash_think -= dt
		var nearest := arena._nearest_enemy(arena.player_pos)
		if not nearest.is_empty():
			var ep := nearest.pos as Vector2
			var to_e := ep - arena.player_pos
			var dist := to_e.length()
			var dir := to_e / maxf(dist, 0.001)
			arena.aim_dir = dir
			# Smart kite AI: maintain optimal range unless berserk melee!
			var want_dist := 75.0 if (arena.aberration.berserk_active or arena.aberration.fallen_god) else 220.0
			var mv := Vector2.ZERO
			if dist > want_dist + 35.0:
				mv = dir
			elif dist < want_dist - 25.0:
				mv = -dir
			# Strafe orthogonally
			mv += Vector2(-dir.y, dir.x) * (0.75 if int(arena.sim_elapsed * 0.6) % 2 == 0 else -0.75)
			# Soft repel from arena edges
			if arena.player_pos.x < 250.0:
				mv.x += 1.0
			elif arena.player_pos.x > 1150.0:
				mv.x -= 1.0
			if arena.player_pos.y < 165.0:
				mv.y += 1.0
			elif arena.player_pos.y > 580.0:
				mv.y -= 1.0
			arena.sim_move_input = mv.normalized() if mv.length_squared() > 0.01 else Vector2.ZERO

			# Dodge incoming bullet or point-blank lunge
			if dash_think <= 0.0 and arena.dash_cd <= 0.0:
				var danger := dist < 68.0 and not arena.aberration.berserk_active and not arena.aberration.fallen_god
				if not danger:
					for eb in arena.enemy_bullets:
						if (eb.pos as Vector2).distance_to(arena.player_pos) < 62.0:
							danger = true
							break
				if danger:
					arena.trigger_dash_action()
					dash_think = 0.6
			arena.sim_fire_held = true
		else:
			arena.sim_move_input = Vector2.ZERO
			arena.sim_fire_held = false

		arena.step_sim(dt)
		peak_ab = maxf(peak_ab, arena.aberration.value)

	var won := arena.room_cleared and not (arena.battle_over and not arena.battle_won)
	var out := {
		"win": won,
		"time": arena.sim_elapsed,
		"hp_end": int(round(arena.hp)),
		"hp_max": arena.max_hp_val,
		"peak_ab": peak_ab,
	}
	arena.free()
	return out


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("OK ", msg)
	else:
		failures.append(msg)
		print("FAIL ", msg)
