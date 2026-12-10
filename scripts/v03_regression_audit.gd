extends SceneTree

const ContentScript = preload("res://scripts/content.gd")
const RunFlowScript = preload("res://scripts/run_flow.gd")
const SpellCompiler = preload("res://scripts/action/spell_compiler.gd")
const ArenaScreenScript = preload("res://scripts/action/arena_screen.gd")
const LootSystem = preload("res://scripts/loot_system.gd")

const P2_IDS := [
	"link_anchor_projection",
	"link_vessel_possession",
	"link_heavenly_coordinates",
	"link_sanity_discharge",
	"link_aberration_overload",
	"link_blood_frenzy",
	"link_fanatic_echo",
	"link_rear_mirror",
	"link_auto_pulse_lantern",
	"link_gravity_convergence",
]

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(cond: bool, label: String, detail := "") -> void:
	if cond:
		print("[PASS] %s%s" % [label, (" | " + detail) if detail != "" else ""])
	else:
		var msg := "%s%s" % [label, (" | " + detail) if detail != "" else ""]
		failures.append(msg)
		print("[FAIL] %s" % msg)


func _run() -> void:
	var db := ContentScript.new()
	db.load_all()
	print("=== v0.3 (Phase 1 + Phase 2) 完整自动化回归验证 ===")

	_section_1_inventory_and_cleanup(db)
	_section_2_phase1_core_assertions(db)
	_section_3_phase2_pools_and_stress(db)

	if failures.is_empty():
		print("=== V03 REGRESSION AUDIT PASS (0 failures) ===")
		quit(0)
	else:
		print("=== V03 REGRESSION AUDIT FAIL (%d failures) ===" % failures.size())
		for f in failures:
			print(" - FAIL: %s" % f)
		quit(1)


func _section_1_inventory_and_cleanup(db: Content) -> void:
	print("\n[1] 旧数据清理与内容盘点")
	var chassis_counts := {}
	var bad_chassis: Array[String] = []
	for w in db.weapon_list:
		var wd: Dictionary = w
		var at := str(wd.get("apparatus_type", ""))
		chassis_counts[at] = int(chassis_counts.get(at, 0)) + 1
		if not (at in ["revolver", "gramophone", "specimen_box"]):
			bad_chassis.append("%s:%s" % [str(wd.get("id", "")), at])

	print(" - 当前底盘分布: %s | 武器总数=%d | 术式总数=%d | 遗物总数=%d | 敌人总数=%d | 仪式表=%d" % [
		str(chassis_counts),
		db.weapon_list.size(),
		db.link_list.size(),
		db.passive_list.size(),
		db.enemy_list.size(),
		db.fusions.size(),
	])

	var tag_leak := 0
	for l in db.link_list:
		for ef in (l as Dictionary).get("effects", []):
			if str((ef as Dictionary).get("type", "")) in ["tag", "per_fusion_dmg"]:
				tag_leak += 1
	for p in db.passive_list:
		for ef in (p as Dictionary).get("effects", []):
			if str((ef as Dictionary).get("type", "")) in ["tag", "per_fusion_dmg"]:
				tag_leak += 1

	_check(
		chassis_counts.keys().size() == 3 and bad_chassis.is_empty()
		and db.weapon("weapon_kerosene_lamp").is_empty() and db.weapon("weapon_biphase_prism").is_empty(),
		"仅保留 3 大底盘且旧提灯/双相棱镜盒已彻底清除",
		"chassis=%s, bad=%s" % [str(chassis_counts), str(bad_chassis)]
	)
	_check(
		db.fusions.is_empty() and tag_leak == 0 and db.link_list.size() == 73 and db.passive_list.size() == 52,
		"16 种仪式标签与 per_fusion_dmg 清零，池容量对齐 v0.3",
		"fusions=%d, tag_leak=%d, links=%d, passives=%d" % [db.fusions.size(), tag_leak, db.link_list.size(), db.passive_list.size()]
	)


func _make_flow(db: Content, seed_val := 303, floor_num := 1, stage_num := 1) -> RunFlow:
	var flow := RunFlowScript.new()
	flow.setup(db, {
		"scrap": 0,
		"weapon_id": "weapon_revolver_old",
		"stash_links": [],
		"stash_passives": [],
		"upgrades": {},
	}, seed_val)
	flow.floor = floor_num
	flow.stage = stage_num
	flow.clear_chain()
	flow.owned_links.clear()
	flow.equipped_passives.clear()
	flow.owned_passives.clear()
	return flow


func _section_2_phase1_core_assertions(db: Content) -> void:
	print("\n[2] Phase 1 核心机制断言测试")

	# 2.1 左轮转轮装填召唤/触发 + 第 6 发必暴/超载 1.45× / 命中泄压 -8%
	var mix_plan := SpellCompiler.compile(
		db.weapon("weapon_revolver_old"),
		[db.link("link_brass_mag"), db.link("link_peephole_glass"), db.link("link_burnt_page"), db.link("link_empty_vial")],
		[], 0, db.fusions
	)
	var hit_child: Dictionary = mix_plan.front_projectiles[0].get("on_hit_spawn", {}) if not mix_plan.front_projectiles.is_empty() else {}
	_check(
		mix_plan.front_projectiles.size() == 1 and not hit_child.is_empty() and mix_plan.summon_spawns.size() == 1,
		"左轮转轮同时支持装填投射 + 触发 + 召唤术式",
		"proj=%d, trigger_child=%s, summon=%d" % [mix_plan.front_projectiles.size(), str(hit_child.get("id", "")), mix_plan.summon_spawns.size()]
	)

	var rev_flow := _make_flow(db, 1001)
	rev_flow.equip_link(rev_flow._add_link("link_brass_mag"))
	rev_flow.equip_link(rev_flow._add_link("link_empty_vial"))
	rev_flow.hp = rev_flow.max_hp()
	rev_flow.enter_action_battle()
	var rev_a: ArenaScreen = ArenaScreenScript.new()
	rev_a.setup(rev_flow, true)
	rev_a._init_combat_state()
	(rev_a.enemies[0] as Dictionary)["pos"] = rev_a.player_pos + Vector2(210.0, 0.0)
	(rev_a.enemies[0] as Dictionary)["hp"] = 99999.0
	(rev_a.enemies[0] as Dictionary)["max_hp"] = 99999.0
	(rev_a.enemies[0] as Dictionary)["armor"] = 0.0
	rev_a.aim_dir = Vector2.RIGHT

	# 第 1 发（0% 畸变下基准）
	rev_a.player_bullets.clear()
	rev_a.summons.clear()
	rev_a.aberration.value = 0.0
	rev_a._perform_attack()
	var d1 := float(rev_a.player_bullets[0].damage)
	var c1 := float(rev_a.player_bullets[0].crit_chance)
	var s1 := float(rev_a.summons[0].damage)
	var sc1 := bool(rev_a.summons[0].get("forced_crit", false))

	# 第 2~5 发
	for _i in 4:
		rev_a.player_bullets.clear()
		rev_a.summons.clear()
		rev_a.aberration.value = 0.0
		rev_a._perform_attack()

	# 第 6 发（保持同一 0% 畸变档比较纯超载倍率，再拉高畸变测命中泄压 -8%）
	rev_a.player_bullets.clear()
	rev_a.summons.clear()
	rev_a.aberration.value = 0.0
	rev_a._perform_attack()
	var d6 := float(rev_a.player_bullets[0].damage)
	var c6 := float(rev_a.player_bullets[0].crit_chance)
	var s6 := float(rev_a.summons[0].damage)
	var sc6 := bool(rev_a.summons[0].get("forced_crit", false))
	var ratio_p := d6 / maxf(d1, 0.01)
	var ratio_s := s6 / maxf(s1, 0.01)

	# 模拟第 6 发子弹与第 6 发召唤物分别命中：总泄压仅扣 1 次 -8.0%
	rev_a.aberration.value = 40.0
	var ab_pre_hit := rev_a.aberration.value
	rev_a._resolve_bullet_hit(rev_a.player_bullets[0], rev_a.enemies[0])
	var ab_after_proj := rev_a.aberration.value
	rev_a._resolve_summon_hit(rev_a.summons[0], rev_a.enemies[0], float(rev_a.summons[0].damage), Vector2.RIGHT)
	var ab_after_sum := rev_a.aberration.value
	_check(
		c1 < 1.0 and not sc1 and absf(c6 - 1.0) < 0.001 and sc6
		and absf(ratio_p - 1.45) < 0.02 and absf(ratio_s - 1.45) < 0.02
		and absf((ab_pre_hit - ab_after_proj) - 8.0) < 0.01
		and absf(ab_after_proj - ab_after_sum) < 0.01,
		"左轮第 6 发「热膛尾弹」必暴 + 1.45× 超载(飞弹/造物一致) + 命中 -8% 畸变且单轮不重复扣减",
		"d1=%.2f d6=%.2f(%.3f×) | s1=%.2f s6=%.2f(%.3f×) | crit1=%.2f crit6=%.2f | vent=%.1f%%->%.1f%%->%.1f%%" % [
			d1, d6, ratio_p, s1, s6, ratio_s, c1, c6, ab_pre_hit, ab_after_proj, ab_after_sum
		]
	)
	rev_a.free()

	# 2.2 黑暗减伤(0.75×) 与 光区曝露(1.20×) / 破盾卫防
	var light_flow := _make_flow(db, 1002)
	light_flow.equip_link(light_flow._add_link("link_brass_mag"))
	light_flow.enter_action_battle()
	var la: ArenaScreen = ArenaScreenScript.new()
	la.setup(light_flow, true)
	la._init_combat_state()
	la.enemies.clear()
	var dummy_def := {
		"id": "test_dummy",
		"name": "测试靶",
		"action_hp": 5000,
		"armor": 0,
		"move_speed": 0.0,
		"ai_pattern": "chaser",
		"radius": 18.0,
	}
	var e_dark := la._spawn_enemy_unit(dummy_def, Vector2(980.0, 560.0), true)
	e_dark["exposed"] = false
	e_dark["exposed_time"] = 0.0
	var hp0 := float(e_dark.hp)
	la._damage_enemy(e_dark, 100.0, Vector2.RIGHT, false, false)
	var dark_dmg := hp0 - float(e_dark.hp)

	# 铺设光区照亮目标至少 0.30s -> 触发 exposed == true
	la._spawn_light_zone(Vector2(980.0, 560.0), 120.0, 4.0, Color("ffe79e"))
	for _f in 8:
		la.step_sim(0.05)
	var exp_state := bool(e_dark.exposed)
	var hp1 := float(e_dark.hp)
	la._damage_enemy(e_dark, 100.0, Vector2.RIGHT, false, false)
	var exp_dmg := hp1 - float(e_dark.hp)

	# 盾卫黑暗持盾 vs 光区曝露破防
	var guard_def := {
		"id": "test_guard",
		"name": "盾卫测试",
		"action_hp": 5000,
		"armor": 0,
		"move_speed": 0.0,
		"ai_pattern": "shield_guard",
		"radius": 18.0,
	}
	var sg := la._spawn_enemy_unit(guard_def, Vector2(980.0, 220.0), true)
	sg["exposed"] = false
	sg["exposed_time"] = 0.0
	la.aim_dir = (Vector2(980.0, 220.0) - la.player_pos).normalized()
	la.player_bullets.clear()
	la._perform_attack()
	var b_shield: Dictionary = la.player_bullets[0]
	b_shield["damage"] = 100.0
	b_shield["crit_chance"] = 0.0
	var sg_hp0 := float(sg.hp)
	la._resolve_bullet_hit(b_shield, sg)
	var shield_dark_dmg := sg_hp0 - float(sg.hp)

	sg["exposed"] = true
	la.player_bullets.clear()
	la._perform_attack()
	var b_broken: Dictionary = la.player_bullets[0]
	b_broken["damage"] = 100.0
	b_broken["crit_chance"] = 0.0
	var sg_hp1 := float(sg.hp)
	la._resolve_bullet_hit(b_broken, sg)
	var shield_exp_dmg := sg_hp1 - float(sg.hp)

	_check(
		absf(dark_dmg - 75.0) < 0.01 and exp_state and absf(exp_dmg - 120.0) < 0.01
		and shield_dark_dmg < 40.0 and absf(shield_exp_dmg - 120.0) < 0.01,
		"黑暗减伤 0.75× / 光区「曝露」1.20× / 正面破盾精准生效",
		"dark=%.1f(0.75×), exposed=%s->%.1f(1.20×), 盾卫黑暗正面=%.1f vs 曝露破防=%.1f" % [
			dark_dmg, str(exp_state), exp_dmg, shield_dark_dmg, shield_exp_dmg
		]
	)
	la.free()

	# 2.3 畸变停火不泄压 + 击杀异形(-22%) / 完美翻滚(-10%) / 切枪(-8%, 3秒CD) + >=50% 造物狂暴自爆
	var vent_flow := _make_flow(db, 1003)
	vent_flow.equip_link(vent_flow._add_link("link_brass_mag"))
	vent_flow.equip_new_weapon("weapon_brass_gramophone", false)
	vent_flow.enter_action_battle()
	var va: ArenaScreen = ArenaScreenScript.new()
	va.setup(vent_flow, true, true)
	va._init_combat_state()
	va.enemies.clear()
	va.enemy_bullets.clear()
	va.summons.clear()

	# A. 战斗中停火 3 秒不自动泄压
	va.aberration.value = 60.0
	va.sim_fire_held = false
	for _t in 60:
		va.step_sim(0.05)
	var ab_after_idle := va.aberration.value

	# B. 击杀 1 只异形体 -> -22%
	var ab_e := va._spawn_enemy_unit(db.enemy("ab_mold_guest_spore"), Vector2(540.0, 360.0), true)
	ab_e["hp"] = 0.0
	var pre_kill_ab := va.aberration.value
	va._cleanup_dead_enemies()
	var kill_delta := pre_kill_ab - va.aberration.value

	# C. 完美翻滚 -> -10%
	va.aberration.value = 40.0
	va.dash_cd = 0.0
	va.dash_timer = 0.0
	va.sim_move_input = Vector2.RIGHT
	va.spawn_enemy_bullet(va.player_pos + Vector2(20.0, 0.0), Vector2.LEFT, 0.0, 1, Color("ff5c5c"), false)
	var pre_dodge_ab := va.aberration.value
	va._try_dash()
	va.step_sim(0.05)
	var dodge_delta := pre_dodge_ab - va.aberration.value

	# D. 切枪 -8% 且受 3 秒 CD 限制
	va.aberration.value = 40.0
	var pre_sw1 := va.aberration.value
	va._swap_live_weapon()
	var sw1_delta := pre_sw1 - va.aberration.value
	var sw2_pre := va.aberration.value
	va._swap_live_weapon()
	var sw2_delta := sw2_pre - va.aberration.value
	for _w in 62:
		va.step_sim(0.05)
	var sw3_pre := va.aberration.value
	va._swap_live_weapon()
	var sw3_delta := sw3_pre - va.aberration.value

	# E. 畸变 >= 50% 造物狂暴与死亡自爆
	va.aberration.value = 55.0
	var fspec := va.aberration.summon_frenzy_spec()
	var target_e := va._spawn_enemy_unit(dummy_def, Vector2(600.0, 360.0), true)
	target_e["exposed"] = true
	va._spawn_summon_from_def({
		"summon_id": "test_frenzy_sum",
		"name": "狂暴测体",
		"ai_role": "shooter",
		"attack_style": "bolt",
		"hp": 100.0,
		"damage": 20.0,
		"attack_interval": 2.0,
		"duration": 0.45,
		"max_cap": 4,
		"speed": 0.0,
		"range": 10.0,
		"color": "ff5c7c",
	}, Vector2(610.0, 360.0))
	var pre_boom_hp := float(target_e.hp)
	for _f in 12:
		va.step_sim(0.05)
	var boom_dmg := pre_boom_hp - float(target_e.hp)

	_check(
		absf(ab_after_idle - 60.0) < 0.01
		and absf(kill_delta - 22.0) < 0.01
		and absf(dodge_delta - 10.0) < 0.01
		and absf(sw1_delta - 8.0) < 0.01 and absf(sw2_delta) < 0.01 and absf(sw3_delta - 8.0) < 0.01
		and bool(fspec.active) and bool(fspec.death_explode) and boom_dmg >= 20.0,
		"主动泄压全闭环（停火0退散/击杀异形-22%/擦弹-10%/切枪-8%含3sCD）及 >=50% 造物狂暴自爆准确生效",
		"idle=60->%.1f | kill=-%.1f%% | dodge=-%.1f%% | sw=[-%.1f%%, -%.1f%%(CD), -%.1f%%(3.1s后)] | frenzy=%s(spd×%.2f,ivl×%.2f) boom_dmg=%.1f" % [
			ab_after_idle, kill_delta, dodge_delta, sw1_delta, sw2_delta, sw3_delta, str(fspec.active), float(fspec.speed_mul), float(fspec.interval_mul), boom_dmg
		]
	)
	va.free()

	# 2.4 凑齐 3 张同名同星即时自动升星 & 血肉熔炉 2 废牌定向升星
	var merge_flow := _make_flow(db, 1004)
	for _k in 3:
		merge_flow._add_link("link_brass_mag", 1)
	merge_flow.auto_merge_links()
	var c_s2 := 0
	for ol in merge_flow.owned_links:
		if str((ol as Dictionary).get("id", "")) == "link_brass_mag" and int((ol as Dictionary).get("star", 1)) == 2:
			c_s2 += 1
	for _k in 6:
		merge_flow._add_link("link_brass_mag", 1)
		merge_flow.auto_merge_links()
	var c_s3 := 0
	for ol in merge_flow.owned_links:
		if str((ol as Dictionary).get("id", "")) == "link_brass_mag" and int((ol as Dictionary).get("star", 1)) == 3:
			c_s3 += 1

	merge_flow._enter_room("forge")
	var t_uid := merge_flow._add_link("link_double_barrel_clamp", 1)
	var f1_uid := merge_flow._add_link("link_copper_pipe", 1)
	var f2_uid := merge_flow._add_link("link_chapel_clasp", 1)
	var sac_pre_left := merge_flow.forge_sacrifices_left
	var sac_res := merge_flow.forge_sacrifice_upgrade(t_uid, f1_uid, f2_uid)
	_check(
		c_s2 == 1 and c_s3 == 1 and bool(sac_res.get("ok", false))
		and merge_flow.link_star(t_uid) == 2
		and merge_flow._find_link(f1_uid).is_empty() and merge_flow._find_link(f2_uid).is_empty()
		and merge_flow.forge_sacrifices_left == sac_pre_left - 1,
		"3 同名同星即时自动升星（1★→2★→3★）与血肉熔炉 2 废牌定向献祭升星闭环",
		"auto_2★=%d, auto_3★=%d, sac_ok=%s, target_star=%d★, sac_left=%d->%d" % [
			c_s2, c_s3, str(sac_res.get("ok", false)), merge_flow.link_star(t_uid), sac_pre_left, merge_flow.forge_sacrifices_left
		]
	)

	# 2.5 第 3 层 Boss & 第 4 幕外神 66% / 33% 阶段锁 + 2 秒无敌拦截秒杀
	for b_case in [
		{"name": "F3 Boss 坐在底下的那位", "floor": 3, "stage": 10, "og": ""},
		{"name": "F4 外神 停摆之钟的观测者", "floor": 4, "stage": 1, "og": "outer_god_clockmaker"},
	]:
		var bf := _make_flow(db, 1005, int(b_case.floor), int(b_case.stage))
		bf.room_type = "boss"
		bf.outer_god_id = str(b_case.og)
		bf.equip_link(bf._add_link("link_brass_mag"))
		bf.enter_action_battle()
		var ba: ArenaScreen = ArenaScreenScript.new()
		ba.setup(bf, true)
		ba._init_combat_state()
		var boss: Dictionary = ba.enemies[0]
		var mhp := float(boss.max_hp)
		var exp66 := ceilf(mhp * 0.66)
		var exp33 := ceilf(mhp * 0.33)

		# 1st 999999 hit -> lock at 66%, invuln 2.0s
		ba._damage_enemy(boss, 999999.0, Vector2.RIGHT, true, false)
		var hp_after_66 := float(boss.hp)
		var inv66 := float(boss.get("phase_invuln_timer", 0.0))
		ba._damage_enemy(boss, 999999.0, Vector2.RIGHT, true, false)
		var hp_during_inv66 := float(boss.hp)

		for _t in 42:
			ba.step_sim(0.05)

		# 2nd 999999 hit -> lock at 33%, invuln 2.0s
		ba._damage_enemy(boss, 999999.0, Vector2.RIGHT, true, false)
		var hp_after_33 := float(boss.hp)
		var inv33 := float(boss.get("phase_invuln_timer", 0.0))
		ba._damage_enemy(boss, 999999.0, Vector2.RIGHT, true, false)
		var hp_during_inv33 := float(boss.hp)

		for _t in 42:
			ba.step_sim(0.05)

		# 3rd 999999 hit -> lethal kill
		ba._damage_enemy(boss, 999999.0, Vector2.RIGHT, true, false)
		var hp_final := float(boss.hp)

		_check(
			absf(hp_after_66 - exp66) < 0.01 and absf(inv66 - 2.0) < 0.01 and absf(hp_during_inv66 - exp66) < 0.01
			and absf(hp_after_33 - exp33) < 0.01 and absf(inv33 - 2.0) < 0.01 and absf(hp_during_inv33 - exp33) < 0.01
			and hp_final <= 0.0,
			"%s 66%%/33%% 阶段锁拦截 999999 秒杀并触发 2 秒无敌转阶段" % str(b_case.name),
			"max=%d -> lock66=%d(inv=%.1fs, 再吃999999=%d) -> lock33=%d(inv=%.1fs, 再吃999999=%d) -> final=%.0f" % [
				int(mhp), int(hp_after_66), inv66, int(hp_during_inv66), int(hp_after_33), inv33, int(hp_during_inv33), hp_final
			]
		)
		ba.free()


func _section_3_phase2_pools_and_stress(db: Content) -> void:
	print("\n[3] Phase 2 十个新术式池覆盖、成长数据与 100 次极端高频压测")

	# 3.1 掉落池 / 异界商店 / 诡异祭坛 三池覆盖验证
	var rng_drop := RandomNumberGenerator.new()
	rng_drop.seed = 202612
	var seen_drop := {}
	for _i in 700:
		var w_map := db.weights_for(3, 5, "fight", [])
		for pick in LootSystem.roll_item_offer(db.link_list, w_map, rng_drop, 3, "", {}, 0.30):
			var pid := str((pick as Dictionary).get("id", ""))
			if P2_IDS.has(pid):
				seen_drop[pid] = true

	var shop_flow := _make_flow(db, 202613, 3, 5)
	shop_flow.coins = 999999
	shop_flow.room_type = "shop"
	shop_flow.phase = "non_combat"
	var seen_shop := {}
	for _i in 650:
		shop_flow._generate_shop()
		for sh in shop_flow.shop_items:
			if str((sh as Dictionary).get("kind", "")) == "link":
				var lid := str(((sh as Dictionary).get("item", {}) as Dictionary).get("id", ""))
				if P2_IDS.has(lid):
					seen_shop[lid] = true

	var rng_altar := RandomNumberGenerator.new()
	rng_altar.seed = 202614
	var seen_altar := {}
	for _i in 1800:
		var pair := LootSystem.roll_altar_pair(db.link_list, db.passive_list, "orange", rng_altar)
		var aid := str((pair.get("link", {}) as Dictionary).get("id", ""))
		if P2_IDS.has(aid):
			seen_altar[aid] = true

	_check(
		seen_drop.size() == 10 and seen_shop.size() == 10 and seen_altar.size() == 10,
		"10 个 Phase 2 新术式全部进入 掉落池 / 异界商店 / 诡异祭坛",
		"drop=%d/10, shop=%d/10, altar=%d/10" % [seen_drop.size(), seen_shop.size(), seen_altar.size()]
	)

	# 1★ -> 2★ -> 3★ 成长数据逐一审计
	var scale_keys := {
		"link_anchor_projection": "dmg_mul",
		"link_vessel_possession": "host_dmg_ratio",
		"link_heavenly_coordinates": "sky_drop_mul",
		"link_sanity_discharge": "discharge_max_extra",
		"link_aberration_overload": "overload_size_per_step",
		"link_blood_frenzy": "frenzy_stack_dmg",
		"link_fanatic_echo": "echo_dmg_mul",
		"link_rear_mirror": "mirror_dmg_ratio",
		"link_auto_pulse_lantern": "pulse_dmg_ratio",
		"link_gravity_convergence": "damage",
	}
	var p2_scale_ok := 0
	for pid in P2_IDS:
		var base := db.link(pid)
		var l1 := base.duplicate(true); l1["star"] = 1
		var l2 := base.duplicate(true); l2["star"] = 2
		var l3 := base.duplicate(true); l3["star"] = 3
		var s1 := SpellCompiler._scaled_action_spec(l1)
		var s2 := SpellCompiler._scaled_action_spec(l2)
		var s3 := SpellCompiler._scaled_action_spec(l3)
		var k := str(scale_keys[pid])
		var v1 := float(s1.get(k, 0.0))
		var v2 := float(s2.get(k, 0.0))
		var v3 := float(s3.get(k, 0.0))
		var test_chain := [l3, db.link("link_brass_mag")] if str(base.get("spell_kind", "")) != "projectile" else [l3]
		var cp := SpellCompiler.compile(db.weapon("weapon_revolver_old"), test_chain, [], 0, db.fusions)
		var mono_ok := (v2 > v1 and v3 > v2) and bool(cp.get("has_playable_spell", false))
		if mono_ok:
			p2_scale_ok += 1
		print("   * %s (%s): 1★=%.2f -> 2★=%.2f -> 3★=%.2f | 编译playable=%s" % [
			pid, k, v1, v2, v3, str(cp.get("has_playable_spell", false))
		])
	_check(p2_scale_ok == 10, "10 个新术式 1★→2★→3★ 成长数据完整且严格递增", "%d/10" % p2_scale_ok)

	# 3.2 极端高频连携 × 100 次触发压测
	# 压测 A：左轮 + [理智倾泻, 双生仪式束箍, 死灵灰烬火球, 狂热回响, 印斯茅斯铅咒弹]
	var dummy_stress := {
		"id": "stress_target",
		"name": "压测体",
		"action_hp": 120000,
		"armor": 0,
		"move_speed": 0.0,
		"ai_pattern": "chaser",
		"radius": 20.0,
	}
	var flow_a := _make_flow(db, 3001, 3, 5)
	for lid in ["link_sanity_discharge", "link_double_barrel_clamp", "link_burnt_page", "link_fanatic_echo", "link_brass_mag"]:
		var u := flow_a._add_link(lid, 3)
		flow_a.equip_link(u)
	flow_a.enter_action_battle()
	var aa: ArenaScreen = ArenaScreenScript.new()
	aa.setup(flow_a, true, true)
	aa._init_combat_state()
	aa.enemies.clear()
	for k in 8:
		var se := aa._spawn_enemy_unit(dummy_stress, Vector2(560.0 + float(k % 4) * 55.0, 270.0 + float(k / 4) * 90.0), true)
		se["exposed"] = true

	var mem_before_a := Performance.get_monitor(Performance.MEMORY_STATIC)
	var t0_a := Time.get_ticks_msec()
	var peak_b_a := 0
	var peak_q_a := 0
	for _c in 100:
		aa.aberration.value = 85.0
		aa._perform_attack()
		peak_b_a = maxi(peak_b_a, aa.player_bullets.size())
		peak_q_a = maxi(peak_q_a, aa.burst_queue.size())
		aa.step_sim(0.05)
		peak_b_a = maxi(peak_b_a, aa.player_bullets.size())
		peak_q_a = maxi(peak_q_a, aa.burst_queue.size())
	var dt_a := Time.get_ticks_msec() - t0_a
	var mem_after_a := Performance.get_monitor(Performance.MEMORY_STATIC)
	var mem_delta_a_mb := (mem_after_a - mem_before_a) / (1024.0 * 1024.0)
	aa.free()

	_check(
		dt_a < 5000 and peak_b_a <= ArenaScreenScript.MAX_PLAYER_BULLETS and peak_q_a <= ArenaScreenScript.MAX_BURST_QUEUE and mem_delta_a_mb < 32.0,
		"压测 A（左轮第6发+狂热回响+理智倾泻 × 100次连发）无卡死无越界爆栈",
		"耗时=%dms, 峰值弹幕=%d/%d, 峰值队列=%d/%d, 静态内存增量=%.3f MB" % [
			dt_a, peak_b_a, ArenaScreenScript.MAX_PLAYER_BULLETS, peak_q_a, ArenaScreenScript.MAX_BURST_QUEUE, mem_delta_a_mb
		]
	)

	# 压测 B：标本箱 + [血脉共鸣脐带, 深潮触须母巢, 宿体借壳, 引力聚合, 双生仪式束箍]
	var flow_b := _make_flow(db, 3002, 3, 5)
	flow_b.equip_new_weapon("weapon_living_specimen_box", true)
	flow_b.clear_chain()
	flow_b.weapon_bonus_slots_by_id["weapon_living_specimen_box"] = 4
	for lid in ["link_crimson_pact_heart", "link_dark_tide_core", "link_vessel_possession", "link_gravity_convergence", "link_double_barrel_clamp"]:
		flow_b.equip_link(flow_b._add_link(lid, 3))
	flow_b.enter_action_battle()
	var ab: ArenaScreen = ArenaScreenScript.new()
	ab.setup(flow_b, true, true)
	ab._init_combat_state()
	ab.enemies.clear()
	for k in 6:
		var se2 := ab._spawn_enemy_unit(dummy_stress, Vector2(640.0 + float(k % 3) * 65.0, 290.0 + float(k / 3) * 100.0), true)
		se2["exposed"] = true

	var mem_before_b := Performance.get_monitor(Performance.MEMORY_STATIC)
	var t0_b := Time.get_ticks_msec()
	var peak_b_b := 0
	var peak_q_b := 0
	var peak_sum_b := 0
	for _c in 100:
		ab._perform_attack()
		peak_b_b = maxi(peak_b_b, ab.player_bullets.size())
		peak_q_b = maxi(peak_q_b, ab.burst_queue.size())
		peak_sum_b = maxi(peak_sum_b, ab.summons.size())
		ab.step_sim(0.05)
		peak_b_b = maxi(peak_b_b, ab.player_bullets.size())
		peak_q_b = maxi(peak_q_b, ab.burst_queue.size())
	var dt_b := Time.get_ticks_msec() - t0_b
	var mem_after_b := Performance.get_monitor(Performance.MEMORY_STATIC)
	var mem_delta_b_mb := (mem_after_b - mem_before_b) / (1024.0 * 1024.0)
	ab.free()

	_check(
		dt_b < 5000 and peak_b_b <= ArenaScreenScript.MAX_PLAYER_BULLETS and peak_q_b <= ArenaScreenScript.MAX_BURST_QUEUE and mem_delta_b_mb < 32.0,
		"压测 B（宿体借壳+引力聚合+脐带+造物群 × 100次连发）无卡死无越界爆栈",
		"耗时=%dms, 峰值弹幕=%d/%d, 峰值队列=%d/%d, 峰值造物=%d, 静态内存增量=%.3f MB" % [
			dt_b, peak_b_b, ArenaScreenScript.MAX_PLAYER_BULLETS, peak_q_b, ArenaScreenScript.MAX_BURST_QUEUE, peak_sum_b, mem_delta_b_mb
		]
	)
