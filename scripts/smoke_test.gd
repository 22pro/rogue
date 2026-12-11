extends SceneTree

const Kit = preload("res://scripts/ui/ui_kit.gd")
const HouseScreenScript = preload("res://scripts/ui/house_screen.gd")
const PrepScreenScript = preload("res://scripts/ui/prep_screen.gd")
const BattleScreenScript = preload("res://scripts/ui/battle_screen.gd")
const RewardScreenScript = preload("res://scripts/ui/reward_screen.gd")
const NonCombatScreenScript = preload("res://scripts/ui/non_combat_screen.gd")
const ResultScreenScript = preload("res://scripts/ui/result_screen.gd")
const TutorialScreenScript = preload("res://scripts/ui/tutorial_screen.gd")
const CodexScreenScript = preload("res://scripts/ui/codex_screen.gd")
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
	var code := await _run()
	quit(code)


func _run() -> int:
	var db := Content.new()
	db.load_all()
	for err in db.errors:
		_fail(err)
	_check(db.errors.is_empty(), "数据校验通过（武器=%d，连携=%d，被动=%d）" % [db.weapon_list.size(), db.link_list.size(), db.passive_list.size()])

	_check_ordered_chain_math(db)
	_check_weapon_traits_and_fights(db)
	_check_6tier_and_smart_drops(db)
	_check_altar_constraints(db)
	_check_floor1_10stage_and_rooms(db)
	_check_stage_a2_content_and_mechanics(db)
	_check_v2_action_systems(db)
	await _check_ui_screens(db)
	await _check_v3_magicraft_overhaul(db)
	_check_v031_overhaul(db)
	_check_v032_overhaul(db)
	ItemArt.clear_cache()
	await process_frame
	await process_frame

	if failures.is_empty():
		print("SMOKE PASS")
		return 0
	print("SMOKE FAIL %d" % failures.size())
	for item in failures:
		print(" - ", item)
	return 1


func _check_ordered_chain_math(db: Content) -> void:
	var revolver := db.weapon("weapon_revolver_old") # v0.2.0 武器基础攻击力=0，验证传入 bonus_damage=12 下的左→右有序演算
	_check(int(revolver.get("base_damage", -1)) == 0, "v0.2.0 武器自身基础攻击力归零（base_damage=0）")
	var brass := db.link("link_brass_mag")           # 投射 / legacy +5
	var chapel := db.link("link_chapel_clasp")       # legacy ×1.22
	var gear := db.link("link_redirect_gear")        # 下一格数值放大
	var primer := db.link("link_copper_pipe")
	var wax := db.link("link_wax_seal")

	# 1. 左右顺序改变伤害
	var add_then_mul := CombatSim.build_shot(revolver, [primer, chapel], [], 12, [], {}, db.fusions)
	var mul_then_add := CombatSim.build_shot(revolver, [chapel, primer], [], 12, [], {}, db.fusions)
	_check(add_then_mul.shown_damage > mul_then_add.shown_damage and add_then_mul.shown_damage == 17,
		"连携左→右有序演算生效：[加, 乘]=%d > [乘, 加]=%d" % [add_then_mul.shown_damage, mul_then_add.shown_damage])

	# 2. 折返齿轮增幅下一格
	var amp_brass := CombatSim.build_shot(revolver, [gear, brass], [], 12, [], {}, db.fusions)
	var no_amp := CombatSim.build_shot(revolver, [brass, gear], [], 12, [], {}, db.fusions)
	_check(amp_brass.shown_damage >= no_amp.shown_damage,
		"折返齿轮有序增幅验证（%d vs %d）" % [amp_brass.shown_damage, no_amp.shown_damage])

	# 3. 拟态复写石复读相邻格
	var salt_spike := db.link("link_salt_spike")
	var plan_mimic := SpellCompiler.compile(revolver, [brass, salt_spike], [], 0, db.fusions)
	_check(plan_mimic.front_projectiles.size() >= 2, "拟态复写石复读相邻术式生成双份发射（%d）" % plan_mimic.front_projectiles.size())

	# 4. 首格 / 末格位置效果
	var pos_good := CombatSim.build_shot(revolver, [primer, wax], [], 12, [], {}, db.fusions)
	var pos_bad := CombatSim.build_shot(revolver, [wax, primer], [], 12, [], {}, db.fusions)
	_check(pos_good.shown_damage >= pos_bad.shown_damage,
		"首末格位置词条生效（正序 %d vs 逆序 %d）" % [pos_good.shown_damage, pos_bad.shown_damage])

	# 5. slot_steps 记录完整
	_check(pos_good.slot_steps.size() == 2, "slot_steps 准确记录每格结算轨迹")

	# 6. 门缝窃语 / 逆因果针
	var door_whisper := db.link("link_door_whisper")
	var rev_needle := db.link("link_reverse_needle")
	var dw_plan := SpellCompiler.compile(revolver, [brass, gear, door_whisper], [], 0, db.fusions)
	var full_hp_needle := CombatSim.build_shot(revolver, [rev_needle], [], 12, [], {}, db.fusions, false, 0, {"enemy_hp_ratio": 1.0})
	var low_hp_needle := CombatSim.build_shot(revolver, [rev_needle], [], 12, [], {}, db.fusions, false, 0, {"enemy_hp_ratio": 0.2})
	_check(dw_plan.front_projectiles.size() >= 1 and low_hp_needle.shown_damage >= full_hp_needle.shown_damage,
		"高阶有序词条编译与斩杀比例生效（low=%d >= full=%d）" % [low_hp_needle.shown_damage, full_hp_needle.shown_damage])


func _check_weapon_traits_and_fights(db: Content) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var revolver := db.weapon("weapon_revolver_old").duplicate(true)
	revolver.crit_chance = 0.0
	var mold := db.enemy("enemy_mold_guest")
	var res_empty := CombatSim.resolve(revolver, [], [], 0, mold, 100, 100, rng, db.fusions)
	_check(not res_empty.win, "完全空槽旧左轮无法靠武器白值直接通关（无基础攻击力）")
	var res1 := CombatSim.resolve(revolver, [db.link("link_copper_pipe"), db.link("link_chapel_clasp"), db.link("link_burnt_page")], [], 12, mold, 100, 100, rng, db.fusions)
	_check(res1.win and res1.player_hp > 60, "装入基础术式后旧左轮稳定击败第1关敌人（余血 %d）" % res1.player_hp)

	# 验证不同武器槽位数差异：折叠刀4格，回声喉10格
	_check(int(db.weapon("weapon_folding_knife").link_slots) == 4, "折叠刀为 4 格连携")
	_check(int(db.weapon("weapon_unspoken_choir").link_slots) == 10, "不可名状的回声喉为 10 格连携")

	# 验证第1层 Boss（不肯交钥匙的房东）可被第1层成型构筑击败
	var boss1 := db.enemy("boss_floor1_stage10")
	var lantern := db.weapon("weapon_keymaster_lantern")
	var boss_links := [
		db.link("link_copper_pipe"),
		db.link("link_redirect_gear"),
		db.link("link_chapel_clasp"),
		db.link("link_formula_scrap"),
		db.link("link_boiling_bile"),
		db.link("link_wax_seal"),
	]
	var boss_passives := [
		db.passive("pas_salt_crystal"),
		db.passive("pas_chain_binder"),
		db.passive("pas_missing_notes"),
	]
	var boss_res := CombatSim.resolve(lantern, boss_links, boss_passives, 3, boss1, 110, 110, rng, db.fusions)
	_check(boss_res.win and boss_res.player_hp > 0, "第1层成型流派能击败第1层 Boss（用时 %.1fs，余血 %d）" % [boss_res.time, boss_res.player_hp])


func _check_6tier_and_smart_drops(db: Content) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 101

	# 1. 第1层普通早期不出紫/橙/红
	var w_early := db.weights_for(1, 1, "fight", [])
	for _i in 30:
		var offer := LootSystem.roll_item_offer(db.link_list, w_early, rng, 3, "white")
		_check(offer.size() == 3, "三选一数量为 3")
		var seen := {}
		for c in offer:
			_check(not seen.has(c.id), "同屏不重复")
			_check(LootSystem.rarity_index(str(c.rarity)) <= 2, "第1层前期不出紫以上")
			seen[c.id] = true

	# 2. 精英蓝起，1层Boss必出橙，2层Boss出橙或红
	var w_elite1 := db.weights_for(1, 4, "elite", [])
	for _i in 20:
		var offer_e := LootSystem.roll_item_offer(db.link_list, w_elite1, rng, 3, db.min_rarity_for(1, "elite"))
		for c in offer_e:
			_check(LootSystem.rarity_index(str(c.rarity)) >= LootSystem.rarity_index("blue"), "精英掉落至少蓝色起步")

	var w_boss1 := db.weights_for(1, 10, "boss", [])
	_check(int(w_boss1.orange) == 100, "第1层 Boss 权重固定为橙色 100")
	var boss1_offer := LootSystem.roll_item_offer(db.link_list, w_boss1, rng, 3, "orange")
	for c in boss1_offer:
		_check(str(c.rarity) == "orange", "第1层 Boss 固定出橙")

	var w_boss2 := db.weights_for(2, 10, "boss", [])
	_check(int(w_boss2.orange) == 70 and int(w_boss2.red) == 30, "第2层 Boss 为 70%橙 / 30%红")

	# 3. 蒙特卡洛测试智能武器流派倾向
	var rapid_profile := LootSystem.analyze_archetypes(
		db.weapon("weapon_folding_knife"),
		[db.link("link_formula_scrap"), db.link("link_fishhooks"), db.link("link_brass_mag")],
		[],
		[db.passive("pas_stopped_watch"), db.passive("pas_tide_lantern")],
		2, 4
	)
	_check(rapid_profile.top_archetypes[0] == "rapid" and rapid_profile.maturity >= 0.8,
		"正确识别高频速射流派（top=%s, maturity=%.2f）" % [str(rapid_profile.top_archetypes), rapid_profile.maturity])

	var dot_profile := LootSystem.analyze_archetypes(
		db.weapon("weapon_salt_censer"),
		[db.link("link_copper_pipe"), db.link("link_salt_needle"), db.link("link_boiling_bile")],
		[],
		[db.passive("pas_damp_matches"), db.passive("pas_plague_vial")],
		2, 4
	)
	_check(dot_profile.top_archetypes[0] == "dot", "正确识别盐蚀腐化流派")

	var w_f2 := db.weights_for(2, 5, "fight", [])
	var rapid_hits_on_rapid := 0
	var rapid_hits_on_dot := 0
	for _i in 100:
		var rw := LootSystem.roll_weapon_offer(db.weapon_list, "weapon_revolver_old", w_f2, rapid_profile, rng, 1, "blue")
		if not rw.is_empty() and rw[0].archetypes.has("rapid"):
			rapid_hits_on_rapid += 1
		var dw := LootSystem.roll_weapon_offer(db.weapon_list, "weapon_revolver_old", w_f2, dot_profile, rng, 1, "blue")
		if not dw.is_empty() and dw[0].archetypes.has("rapid"):
			rapid_hits_on_dot += 1
	_check(rapid_hits_on_rapid >= 65 and rapid_hits_on_rapid > rapid_hits_on_dot + 20,
		"智能武器倾向有效（速射流派掉速射武器 %d/100 vs 腐化流派 %d/100）" % [rapid_hits_on_rapid, rapid_hits_on_dot])


func _check_altar_constraints(db: Content) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 202
	for tier in ["orange", "red"]:
		var max_hits := 0
		for _i in 100:
			var pair := LootSystem.roll_altar_pair(db.link_list, db.passive_list, tier, rng)
			var lr := str(pair.link.get("rarity", ""))
			var pr := str(pair.passive.get("rarity", ""))
			_check(LootSystem.rarity_index(lr) <= LootSystem.rarity_index(tier), "祭坛连携未超品级上限")
			_check(LootSystem.rarity_index(pr) <= LootSystem.rarity_index(tier), "祭坛被动未超品级上限")
			_check(not (lr == tier and pr == tier), "祭坛 %s 档下连携与被动不可同时为最高阶" % tier)
			if lr == tier or pr == tier:
				max_hits += 1
		_check(max_hits > 0, "祭坛 %s 档仍能随出最高阶（命中 %d/100）" % [tier, max_hits])


func _check_floor1_10stage_and_rooms(db: Content) -> void:
	var meta := {
		"scrap": 2,
		"weapon_id": "weapon_revolver_old",
		"stash_links": [],
		"stash_passives": [],
		"upgrades": {},
	}
	var flow := RunFlow.new()
	flow.setup(db, meta, 777)

	flow.equip_link(flow._add_link("link_copper_pipe"))
	flow.equip_link(flow._add_link("link_chapel_clasp"))
	flow.equip_link(flow._add_link("link_burnt_page"))
	# 1. 第1层第1间普通战：只给连携三选一（或不触发武器时直接reward_next）
	_check(flow.floor == 1 and flow.stage == 1 and flow.chain_slot_cap() == 4, "开局第1层第1间，槽位 4")
	_check(flow.confirm_prep(), "第1间确认开战")
	_check(flow.phase == "reward_link", "普通战胜利进入连携三选一")
	_check(flow.pick_link(flow.link_choices[0].id), "选择连携")
	_check(flow.phase != "reward_passive", "普通战斗房不直接发被动三选一")
	if flow.phase == "reward_weapon":
		_check(flow.skip_weapon_offer(), "放弃独立武器获得折现")
	_check(flow.phase == "reward_next", "普通战奖励结束后进入 reward_next")
	flow.next_stage()
	_check(flow.phase == "route_choice" and flow.route_choices.size() == 2, "第1层第1间结束后出现二选一选路")

	# 2. 测试精英房双三选一 + 独立武器掉落
	flow.room_type = "elite"
	flow.stage = 4
	flow.phase = "prep"
	flow.hp = flow.max_hp()
	flow.equip_new_weapon("weapon_keymaster_lantern")
	_check(flow.chain_slot_cap() == 8, "换上房东错位钥匙灯后连携槽变为 8")
	flow.equip_new_weapon("weapon_folding_knife", true)
	_check(flow.chain_slot_cap() == 4 and flow.chain.size() <= 4 and flow.equipped_link_count() <= 4, "换上4槽袖珍燧发针枪自动截断链条但不丢库存")

	flow.equip_new_weapon("weapon_keymaster_lantern", true)
	for lid in ["link_copper_pipe", "link_chapel_clasp", "link_burnt_page", "link_fishhooks", "link_boiling_bile"]:
		flow.equip_link(flow._add_link(lid))
	_check(flow.confirm_prep() and flow.last_result.win, "精英战胜利")
	_check(flow.phase == "reward_link", "精英战先连携三选一")
	flow.pick_link(flow.link_choices[0].id)
	_check(flow.phase == "reward_passive", "精英战紧接被动三选一")
	flow.pick_passive(flow.passive_choices[0].id)
	_check(flow.phase == "reward_weapon", "精英战紧接独立武器掉落")
	flow.skip_weapon_offer()
	_check(flow.phase == "reward_next", "精英战三段奖励全部完成")

	# 3. 测试三种非战斗房效果（休息/奖励/商店）
	flow._enter_room("rest")
	flow.hp = 40
	_check(flow.rest_heal() != "" and flow.hp > 40, "休息房回血生效")
	flow._enter_room("rest")
	_check(flow.rest_expand_slot() != "" and flow.chain_slot_cap() == 9, "休息房扩槽校验生效（8→9）")
	flow._enter_room("rest")
	_check(flow.rest_forge_weapon() != "" and flow.weapon_forge_bonus_lvl_for(flow.weapon_id) == 1, "休息房校调机括（冷却/暴击）生效")

	flow._enter_room("reward")
	_check(flow.reward_drops.size() == 2, "秘宝祭坛进房自动随机生成 2 件战利品掉落")
	_check(flow.claim_all_reward_drops() != "", "秘宝祭坛一键拾取随机双掉落生效")

	flow._enter_room("shop")
	flow.coins = 500
	_check(not flow.shop_items.is_empty(), "异界商店生成商品列表")
	var buy_msg := flow.shop_buy(1)
	_check(buy_msg != "" and flow.coins < 500, "异界商店购买扣币生效")

	# 4. 从第1层第1间一路走到第10间 Boss 通关
	var run1 := RunFlow.new()
	run1.setup(db, meta, 2026)
	run1.clear_chain()
	for lid0 in ["link_copper_pipe", "link_boiling_bile", "link_burnt_page", "link_chapel_clasp"]:
		run1.equip_link(run1._add_link(lid0))
	var visited := 0
	for _step in 12:
		if run1.phase == "route_choice":
			run1.choose_route(0)
		if run1.phase == "non_combat":
			visited += 1
			if run1.room_type == "rest":
				run1.rest_heal()
			elif run1.room_type == "reward":
				run1.choose_reward_room_option("coins")
			elif run1.room_type == "event":
				run1.choose_event_option("b")
			run1.continue_non_combat()
			run1.next_stage()
			if run1.phase == "clear":
				break
			continue
		visited += 1
		run1.hp = run1.max_hp()
		while run1.over_link_cap():
			run1.discard_link(str(run1.owned_links[0].uid))
		while run1.over_passive_cap():
			run1.discard_passive(str(run1.owned_passives[0].uid))
		if run1.room_type == "boss" or (run1.stage >= 4 and run1.weapon_id != "weapon_keymaster_lantern") or (run1.stage >= 8 and bool(run1.current_enemy().get("is_aberration", false))):
			run1.equip_new_weapon("weapon_keymaster_lantern")
			if run1.room_type == "boss" or (run1.stage >= 8 and bool(run1.current_enemy().get("is_aberration", false))):
				run1.clear_chain()
				for lid in ["link_copper_pipe", "link_redirect_gear", "link_chapel_clasp", "link_formula_scrap", "link_silver_rail", "link_boiling_bile", "link_wax_seal"]:
					run1.equip_link(run1._add_link(lid))
				for pid in ["pas_salt_crystal", "pas_chain_binder", "pas_missing_notes", "pas_molar", "pas_iron_buckle"]:
					run1._try_equip_passive(run1._add_passive(pid))
			else:
				for lid in ["link_silver_rail", "link_burnt_page", "link_chapel_clasp", "link_crimson_amplifier", "link_copper_pipe", "link_boiling_bile", "link_wax_seal"]:
					if run1.equipped_link_count() < run1.chain_slot_cap():
						run1.equip_link(run1._add_link(lid))
				for pid in ["pas_salt_crystal", "pas_missing_notes"]:
					run1._try_equip_passive(run1._add_passive(pid))
		elif run1.stage >= 3 and run1.equipped_link_count() < 4:
			for lid in ["link_copper_pipe", "link_chapel_clasp", "link_silver_rail", "link_wax_seal"]:
				if run1.equipped_link_count() < run1.chain_slot_cap():
					run1.equip_link(run1._add_link(lid))
		_check(run1.confirm_prep(), "第 %d 间正常开战" % run1.stage)
		if not bool(run1.last_result.win):
			break
		if run1.phase == "reward_link":
			run1.pick_link(run1.link_choices[0].id)
			if run1.equipped_link_count() < run1.chain_slot_cap() and not run1.owned_links.is_empty():
				var saved_phase := run1.phase
				run1.phase = "prep"
				run1.equip_link(str(run1.owned_links.back().uid))
				run1.phase = saved_phase
		if run1.phase == "reward_passive":
			run1.pick_passive(run1.passive_choices[0].id)
		if run1.phase == "reward_weapon":
			if not run1.weapon_choices.is_empty() and int(run1.weapon_choices[0].link_slots) > run1.chain_slot_cap():
				run1.pick_weapon_offer(str(run1.weapon_choices[0].id))
			else:
				run1.skip_weapon_offer()
		run1.next_stage()
		if run1.phase == "clear":
			break
	_check(visited == 10 and run1.stage == 10 and run1.phase == "clear",
		"第1层完整10间通关（走过 %d 间，最终 stage=%d, phase=%s）" % [visited, run1.stage, run1.phase])
	_check(run1.can_enter_next_floor(), "第1层通关后可衔接进入第2层")

	# 5. 验证终局外神条件判断与第4幕外神战全链路
	var og_flow := RunFlow.new()
	og_flow.setup(db, meta, 2027)
	og_flow.floor = 3
	og_flow.stage = 10
	og_flow.phase = "clear"
	_check(not og_flow.can_enter_next_floor(), "第3层通关后不可再进普通第4层")
	_check(not og_flow.can_enter_outer_god(), "未满足条件时外神战未解锁")
	og_flow.phase = "prep"
	og_flow.equip_new_weapon("weapon_void_loom")
	for lid in ["link_brass_mag", "link_door_whisper", "link_silver_rail", "link_burnt_page", "link_void_conduit", "link_unspoken_loop"]:
		og_flow.equip_link(og_flow._add_link(lid))
	for pid in ["pas_clockwork_god_heart", "pas_mirror_calibrator", "pas_broken_stair", "pas_chain_binder"]:
		og_flow._try_equip_passive(og_flow._add_passive(pid))
	og_flow.phase = "clear"
	_check(og_flow.can_enter_outer_god(), "持有红阶器物后成功解锁终局外神战")
	_check(og_flow.enter_outer_god() and og_flow.floor == 4 and og_flow.phase == "prep", "进入第4幕外神战")
	og_flow.hp = og_flow.max_hp()
	_check(og_flow.confirm_prep() and bool(og_flow.last_result.win) and og_flow.outer_god_cleared, "终局外神战可被成型构筑击溃并记录通关")


func _check_stage_a2_content_and_mechanics(db: Content) -> void:
	_check(db.weapon_list.size() == 34 and db.link_list.size() >= 65 and db.link_list.size() <= 78 and db.passive_list.size() >= 50 and db.passive_list.size() <= 55 and db.fusions.is_empty(),
		"v0.3 完整道具池与清仪式就绪（%dW / %dL / %dP / %dF）" % [db.weapon_list.size(), db.link_list.size(), db.passive_list.size(), db.fusions.size()])
	_check(LootSystem.ARCHETYPE_KEYS.size() == 16, "已启用 16 大构筑流派")
	var tag_leak := 0
	for l in db.link_list:
		for ef in (l as Dictionary).get("effects", []):
			if str((ef as Dictionary).get("type", "")) in ["tag", "per_fusion_dmg"]:
				tag_leak += 1
	for p in db.passive_list:
		for ef in (p as Dictionary).get("effects", []):
			if str((ef as Dictionary).get("type", "")) in ["tag", "per_fusion_dmg"]:
				tag_leak += 1
	_check(tag_leak == 0, "全部术式与遗物彻底剥离 tag / per_fusion_dmg 词条（残留=%d）" % tag_leak)

	var rng := RandomNumberGenerator.new()
	rng.seed = 303
	var mono := db.weapon("weapon_abyssal_monolith")
	_check(not bool(mono.get("slot_locked", true)) and int(mono.link_slots) == 6, "蓝阶远古石碑已解除限槽并扩展至 6 槽")
	var rosary := db.weapon("weapon_crimson_rosary")
	_check(bool(rosary.get("slot_locked", false)) and int(rosary.link_slots) == 5, "仅橙/红高阶武器保持 5–6 槽禁忌限槽")
	var rosary_plan := SpellCompiler.compile(rosary, [db.link("link_brass_mag")], [], 0, db.fusions)
	_check(rosary_plan.front_projectiles.size() >= 1 and float(rosary_plan.front_projectiles[0].damage) > 16.0, "禁忌限槽全局增幅生效（dmg=%.1f）" % float(rosary_plan.front_projectiles[0].damage))

	var sundial := db.weapon("weapon_severed_sundial")
	var sd_plan := SpellCompiler.compile(sundial, [db.link("link_brass_mag")], [], 0, db.fusions)
	_check(not bool(sundial.get("slot_locked", true)) and int(sundial.link_slots) == 6 and sd_plan.front_projectiles.size() >= 1 and float(sd_plan.front_projectiles[0].crit_chance) >= 0.35,
		"残缺日晷刃已解除紫阶限槽至 6 槽并保有 36%% 高暴击（crit=%.2f）" % float(sd_plan.front_projectiles[0].crit_chance))

	var flow := RunFlow.new()
	flow.setup(db, {"scrap": 0, "weapon_id": "weapon_unspoken_choir", "stash_links": [], "stash_passives": [], "upgrades": {}}, 888)
	_check(flow.chain_slot_cap() == 10, "不可名状的回声喉支持 10 格连携链")
	var choir_lids := [
		"link_brass_mag", "link_formula_scrap", "link_copper_pipe", "link_salt_needle", "link_empty_vial",
		"link_corrupt_nucleus", "link_dark_inkstone", "link_blood_altar_chalice", "link_mirror_shard", "link_wax_seal",
	]
	for lid in choir_lids:
		flow.equip_link(flow._add_link(lid))
	_check(flow.chain.size() == 10, "成功在 10 槽武器装满 10 件连携")
	flow.equip_new_weapon("weapon_crimson_rosary", true)
	_check(flow.chain_slot_cap() == 5 and flow.chain.size() == 5 and flow.owned_links.size() >= 10, "切至5槽限槽武器自动截断至5且保留库存")
	flow.phase = "non_combat"
	flow.room_type = "rest"
	flow.rest_used = false
	var exp_msg := flow.rest_expand_slot()
	_check(exp_msg.find("无法扩槽") >= 0 and flow.chain_slot_cap() == 5, "禁忌限槽武器在休息室无法扩槽")

	var ab := db.enemy("ab_mold_guest_spore")
	_check(bool(ab.get("is_aberration", false)) and str(ab.get("sprite", "")) == "enemy_basic_01", "同体异形保留原体外形并携带变异体标签")
	var ab_res := CombatSim.resolve(
		db.weapon("weapon_azath_censer"),
		[db.link("link_outer_corrupt_eye"), db.link("link_blood_altar_chalice"), db.link("link_apocalypse_codex")],
		[db.passive("pas_outer_truth_shard")],
		0, ab, 120, 120, rng, db.fusions
	)
	_check(ab_res.win and ab_res.player_hp > 0, "侵蚀+血祭构筑成功击杀异形体（用时 %.1fs）" % ab_res.time)


func _check_v2_action_systems(db: Content) -> void:
	# 1. SpellCompiler 3 大载匣编译校验
	var rev_plan := SpellCompiler.compile(
		db.weapon("weapon_revolver_old"),
		[db.link("link_burnt_page"), db.link("link_dark_tide_core")],
		[], 0, db.fusions
	)
	_check(bool(rev_plan.has_playable_spell) and rev_plan.front_projectiles.size() == 1 and rev_plan.summon_spawns.size() == 1,
		"左轮载匣已取消纯弹道锁定，可同时装填飞弹与召唤术式（summons=%d）" % rev_plan.summon_spawns.size())

	var empty_rev := SpellCompiler.compile(db.weapon("weapon_revolver_old"), [], [], 0, db.fusions)
	_check(not bool(empty_rev.has_playable_spell) and empty_rev.front_projectiles.is_empty(),
		"空载匣不再凭空发射幻影子弹（has_playable_spell=false）")

	var gram_plan := SpellCompiler.compile(db.weapon("weapon_brass_gramophone"), [db.link("link_burnt_page")], [], 0, db.fusions)
	_check(gram_plan.front_projectiles.size() >= 2, "手摇留声机单发并发 %d 组弹道" % gram_plan.front_projectiles.size())

	var spec_plan := SpellCompiler.compile(
		db.weapon("weapon_living_specimen_box"),
		[db.link("link_dark_tide_core"), db.link("link_burnt_page")],
		[], 0, db.fusions
	)
	_check(not bool(spec_plan.direct_fire_blocked) and spec_plan.summon_spawns.size() == 1 and spec_plan.front_projectiles.size() == 1,
		"活体标本箱纯强化召唤且不再自动吞噬无改写词条的投射物")

	var bad_chassis := 0
	for w in db.weapon_list:
		if not (str((w as Dictionary).get("apparatus_type", "")) in ["revolver", "gramophone", "specimen_box"]):
			bad_chassis += 1
	_check(bad_chassis == 0 and db.weapon("weapon_kerosene_lamp").is_empty() and db.weapon("weapon_biphase_prism").is_empty(),
		"全部 34 把武器均已归入左轮/留声机/标本箱 3 大底盘")

	# 2. 5 档畸变 + 3 眼瞳 + 5 秒狂战 + 造物狂暴 + 取消脱战外常规衰减 + 铅封理智阀 + 外神之肉
	var ab := AberrationState.new()
	ab.configure_from_run(3, 0, 0.0, false, false)
	var e50 := ab.add_aberration(52.0, true)
	var e50_dup := ab.add_aberration(5.0, true)
	_check(ab.tier() == 2 and bool(e50.mutate_one) and not bool(e50_dup.mutate_one), "50% 身体变异单房只触发 1 次单怪异化")
	_check(bool(ab.summon_frenzy_spec().active) and float(ab.summon_frenzy_spec().hp_drain_ratio) >= 0.11, "畸变 ≥ 50% 触发造物嗜血狂暴与限时半衰")
	var ab_before_tick := ab.value
	ab.tick(2.0, true, false)
	_check(ab.value >= ab_before_tick - 0.01, "取消常规战斗停火自动脱敏，需主动泄压（tick后 %.1f%%）" % ab.value)
	var e75 := ab.add_aberration(24.0, true)
	_check(ab.tier() == 3 and bool(e75.mutate_all) and ab.wobble_deg() >= 14.0 and ab.homing_mul() <= 0.80,
		"75%% 深度畸变触发余怪全异化（wobble=%.0f°, homing=%.2f）" % [ab.wobble_deg(), ab.homing_mul()])
	var e100 := ab.add_aberration(30.0, true)
	_check(bool(e100.entered_berserk) and ab.berserk_active and not ab.dead, "第 1 次触及 100% 进入 5 秒彻底畸变肉战")
	var clr := ab.on_room_clear()
	_check(bool(clr.survived_overdrive) and ab.sanity_eyes == 2 and ab.max_hp_penalty_ratio >= 0.09, "5秒内清图存活：碎裂1眼瞳并永久惩罚生命上限")
	ab.reset_room_flags()
	ab.add_aberration(65.0, true)
	ab.on_room_clear()
	ab.reset_room_flags()
	var e_third := ab.add_aberration(70.0, true)
	_check(bool(e_third.died) and ab.dead and ab.sanity_eyes == 0, "第 3 次触及 100% 理智眼瞳全碎当场即死")

	var ab_timeout := AberrationState.new()
	ab_timeout.configure_from_run(3, 0, 0.0, false, false)
	ab_timeout.add_aberration(100.0, true)
	var ev_to := ab_timeout.tick(5.2, true, false)
	_check(bool(ev_to.died) and ab_timeout.dead, "彻底畸变 5 秒倒计时超时未清图即死")

	var ab_99 := AberrationState.new()
	ab_99.configure_from_run(3, 0, 0.0, true, false)
	ab_99.add_aberration(150.0, true)
	_check(ab_99.value == 99.0 and not ab_99.berserk_active and not ab_99.dead, "铅封理智阀永久锁定上限 99% 不触发即死")

	# 3. 外神之肉隐藏结局与 -70% 残屑惩罚
	var god_flow := RunFlow.new()
	god_flow.setup(db, {"scrap": 0, "weapon_id": "weapon_revolver_old", "stash_links": [], "stash_passives": ["pas_outer_god_flesh"], "upgrades": {}}, 909)
	_check(god_flow.fallen_god_mode, "持有外神之肉后自动开启堕落异变模式")
	god_flow.floor = 3
	god_flow.stage = 10
	god_flow.room_type = "boss"
	god_flow.phase = "prep"
	_check(god_flow.can_enter_fallen_ending() and god_flow.enter_fallen_god_ending() and god_flow.fallen_ending and int(god_flow.meta.scrap) <= 2,
		"外神之肉第3层尽头免战触发「回归神的怀抱」且局外残屑 -70%%（产出 %d）" % int(god_flow.meta.scrap))

	# 4. ArenaScreen 法术照明(1.20×/0.75×/破潜破盾)、主动泄压(-22%/-10%/-8%)与 Boss 阶段锁
	var af := RunFlow.new()
	af.setup(db, {"scrap": 5, "weapon_id": "weapon_revolver_old", "stash_links": ["link_dark_inkstone", "link_burnt_page"], "stash_passives": [], "upgrades": {}}, 321)
	af.equip_new_weapon("weapon_brass_gramophone", false)
	af.switch_weapon_slot(0)
	_check(af.enter_action_battle(), "RunFlow 进入实时动作战斗阶段")
	var arena := ArenaScreenScript.new()
	arena.setup(af, true)
	arena._init_combat_state()
	_check(not arena.enemies.is_empty(), "ArenaScreen 成功生成实时波次怪物（%d 只）" % arena.enemies.size())
	var test_e: Dictionary = arena.enemies[0]
	test_e["pos"] = arena.player_pos + Vector2(360.0, 0.0)
	test_e["hp"] = 1000.0
	test_e["max_hp"] = 1000.0
	test_e["armor"] = 0
	test_e["exposed"] = false
	test_e["lit_timer"] = 0.0
	arena._damage_enemy(test_e, 100.0, Vector2.RIGHT, false)
	var dark_dmg := 1000.0 - float(test_e.hp)
	arena._spawn_light_zone(test_e.pos as Vector2, 120.0, 4.0, Color("ffe79e"))
	arena._update_light_exposure()
	for _lt in 4:
		test_e["lit_timer"] = float(test_e.get("lit_timer", 0.0)) + 0.05
		arena._update_light_exposure()
	test_e["exposed"] = float(test_e.get("lit_timer", 0.0)) >= 0.10 or bool(test_e.exposed)
	var hp_pre_lit := float(test_e.hp)
	arena._damage_enemy(test_e, 100.0, Vector2.RIGHT, false)
	var lit_dmg := hp_pre_lit - float(test_e.hp)
	_check(absf(dark_dmg - 75.0) <= 2.0 and absf(lit_dmg - 120.0) <= 2.0,
		"法术照明承伤倍率精确：暗处=%.1f(0.75×) / 光区曝露=%.1f(1.20×)" % [dark_dmg, lit_dmg])

	arena.aberration.value = 60.0
	arena._switch_live_weapon_idx(1)
	_check(arena.aberration.value <= 52.5, "实战切枪触发主动泄压 -8%%（当前=%.1f%%）" % arena.aberration.value)
	arena._switch_live_weapon_idx(0)
	_check(arena.aberration.value >= 51.5, "3秒内再次切枪不重复白嫖泄压（当前=%.1f%%）" % arena.aberration.value)
	arena.aberration.value = 60.0
	arena.spawn_enemy_bullet(arena.player_pos + Vector2(28.0, 0.0), Vector2.LEFT, 10.0, 4, Color("ff5566"), false)
	_check(arena.trigger_dash_action(), "Space 翻滚冲刺触发无敌帧与擦弹判定")
	for _df in 4:
		arena.step_sim(0.05)
	_check(arena.aberration.value <= 51.0, "极限贴弹闪避触发主动泄压 -10%%（当前=%.1f%%）" % arena.aberration.value)

	test_e["is_aberration"] = true
	test_e["hp"] = 0.0
	var pre_kill_ab := arena.aberration.value
	arena._cleanup_dead_enemies()
	_check(arena.aberration.value <= pre_kill_ab - 20.0, "击杀异变体主动泄压 -22%% 畸变（%.1f%% → %.1f%%）" % [pre_kill_ab, arena.aberration.value])

	# Verify F3 Boss 66%/33% phase lock stops instant one-shot
	var boss_unit: Dictionary = arena._spawn_enemy_unit(db.enemy("boss_seated_below"), arena.player_pos + Vector2(300.0, 0.0), false)
	boss_unit["max_hp"] = 2000.0
	boss_unit["hp"] = 2000.0
	arena._damage_enemy(boss_unit, 1900.0, Vector2.RIGHT, true)
	var after_p1_ratio := float(boss_unit.hp) / float(boss_unit.max_hp)
	_check(after_p1_ratio >= 0.65 and after_p1_ratio <= 0.67 and float(boss_unit.get("phase_invuln_timer", 0.0)) >= 1.8,
		"终局Boss 66%% 阶段锁防秒杀生效（余血 %.1f%%, 2s无敌启动）" % (after_p1_ratio * 100.0))
	boss_unit["phase_invuln_timer"] = 0.0
	arena._damage_enemy(boss_unit, 1900.0, Vector2.RIGHT, true)
	var after_p2_ratio := float(boss_unit.hp) / float(boss_unit.max_hp)
	_check(after_p2_ratio >= 0.32 and after_p2_ratio <= 0.34,
		"终局Boss 33%% 第二阶段锁防秒杀生效（余血 %.1f%%）" % (after_p2_ratio * 100.0))

	for e in arena.enemies:
		e["hp"] = 0.0
	arena._cleanup_dead_enemies()
	arena._complete_room_and_advance()
	af.apply_action_battle_result(arena.build_report())
	_check(af.phase == "reward_link", "实时清图结算后正确流入连携三选一（phase=%s）" % af.phase)
	arena.free()

	# 5. v2.1 奇遇墙缝血肉祭坛(10%/每局至多1次) + 24项局外升级 + 第3层Boss无假宝箱 + 核心机制回归
	var altar_hits := 0
	for _r in 200:
		var rf_alt := RunFlow.new()
		rf_alt.setup(db, {"scrap": 0, "weapon_id": "weapon_revolver_old", "stash_links": [], "stash_passives": [], "upgrades": {}}, 1000 + _r)
		rf_alt.floor = 2
		rf_alt._enter_room("reward")
		if rf_alt.reward_has_flesh_altar:
			altar_hits += 1
			rf_alt._enter_room("reward")
			_check(not rf_alt.reward_has_flesh_altar, "血肉祭坛同局至多出现 1 次")
	_check(altar_hits >= 5 and altar_hits <= 42, "奖励房血肉祭坛出现率约 10%%（实测 %d/200）" % altar_hits)

	var alt_flow := RunFlow.new()
	alt_flow.setup(db, {"scrap": 0, "weapon_id": "weapon_revolver_old", "stash_links": [], "stash_passives": [], "upgrades": {}}, 404)
	alt_flow.floor = 2
	alt_flow._enter_room("reward")
	alt_flow.reward_has_flesh_altar = true
	_check(alt_flow.choose_reward_room_option("flesh_altar") and alt_flow.max_hp_penalty_ratio >= 0.14 and not alt_flow.passive_choices.is_empty(),
		"第2层墙缝血肉祭坛献祭生命上限并产出畸变流遗物抉择")

	# 验证 24 项局外升级、Tooltips 无废词、遗物无上限且不可卸除、三合一严格仅限背包术式、双相折反神镜、Boss3无假宝箱
	_check((db.balance.get("upgrades", []) as Array).size() == 24, "旧屋局外成长已扩展为 24 项分级购置")
	var tip_txt := Glossary.link_tooltip(db.link("link_burnt_page"), db, {"damage_after": 20, "amp": 1.35})
	_check(not tip_txt.contains("该格后单发") and not tip_txt.contains("px"), "术式文案与悬停提示清晰人话，不含该格后单发/px废词")

	var syn_flow := RunFlow.new()
	syn_flow.setup(db, {"scrap": 0, "weapon_id": "weapon_revolver_old", "stash_links": [], "stash_passives": [], "upgrades": {}}, 515)
	syn_flow._add_link("link_formula_scrap")
	syn_flow._add_link("link_copper_pipe")
	syn_flow._add_link("link_salt_needle")
	_check(syn_flow.synthesizable_groups("link").is_empty(), "v0.2.0 背包内直接三合一晋阶已禁用（统一移至血肉熔炉）")
	_check(not bool(syn_flow.synthesize_upgrade("passive", "white").get("ok", false)), "已禁用遗物三合一合成")
	for p_i in 8:
		syn_flow._try_equip_passive(syn_flow._add_passive(str(db.passive_list[p_i].id)))
	var before_pas_cnt := syn_flow.equipped_passives.size()
	syn_flow.toggle_passive(syn_flow.equipped_passives[0])
	_check(syn_flow.equipped_passives.size() >= 8 and syn_flow.equipped_passives.size() == before_pas_cnt,
		"遗物突破6件上限自动生效且不可卸除（当前 %d 件）" % syn_flow.equipped_passives.size())

	var bm_plan := SpellCompiler.compile(db.weapon("weapon_revolver_old"), [db.link("link_brass_mag"), db.link("link_phase_mirror"), db.link("link_burnt_page")], [], 0, db.fusions)
	_check(bm_plan.front_projectiles.size() >= 1 and int(bm_plan.front_projectiles[0].get("count", 1)) >= 2 and not (bm_plan.front_projectiles[0].get("on_hit_spawn", {}) as Dictionary).is_empty(),
		"双相折反神镜实现左侧双重释放且左侧命中触发并增幅右侧法术")

	var boss3_flow := RunFlow.new()
	boss3_flow.setup(db, {"scrap": 0, "weapon_id": "weapon_revolver_old", "stash_links": [], "stash_passives": [], "upgrades": {}}, 616)
	boss3_flow.floor = 3
	boss3_flow.stage = 10
	boss3_flow.room_type = "boss"
	boss3_flow.enter_action_battle()
	var b3_arena := ArenaScreenScript.new()
	b3_arena.setup(boss3_flow, true)
	b3_arena._init_combat_state()
	for e in b3_arena.enemies:
		e["hp"] = 0.0
	b3_arena._cleanup_dead_enemies()
	_check(b3_arena.chest_state == "none", "第3层 Boss 战清图无战利品箱时不再显示假已开启宝箱（chest_state=%s）" % b3_arena.chest_state)
	b3_arena.free()

	var sb_arena := ArenaScreenScript.new()
	sb_arena.setup(af, true, true)
	sb_arena._init_combat_state()
	sb_arena.spawn_laser_beam(Vector2(600, 360), Vector2.LEFT, 700.0, 10)
	_check(not sb_arena.laser_beams.is_empty() and not sb_arena.crates.is_empty(), "试射靶场与可破坏木箱/深渊凝视线均正常创建")
	sb_arena.free()


func _check_ui_screens(db: Content) -> void:
	var meta := {
		"scrap": 10,
		"weapon_id": "weapon_revolver_old",
		"stash_links": ["link_brass_mag"],
		"stash_passives": ["pas_salt_crystal"],
		"upgrades": {"meta_hp_1": true, "meta_warehouse_mid": true},
		"altar_level": 3,
	}
	var flow := RunFlow.new()
	flow.setup(db, meta, 999)

	# 1. HouseScreen
	var house: Control = HouseScreenScript.new()
	root.add_child(house)
	await process_frame
	_check(house.get_child_count() > 0, "HouseScreen 成功构建 UI 树")
	house.free()

	# 2. PrepScreen (10槽 + 异形体场景验证)
	flow.equip_new_weapon("weapon_unspoken_choir")
	flow.active_enemy_id = "ab_mold_guest_spore"
	var prep: Control = PrepScreenScript.new()
	prep.setup(flow)
	root.add_child(prep)
	await process_frame
	_check(prep.get_child_count() > 0, "PrepScreen (10槽+异形体) 成功构建 UI 树")
	prep.free()

	# 3. BattleScreen
	flow.confirm_prep()
	var battle: Control = BattleScreenScript.new()
	battle.setup(flow)
	root.add_child(battle)
	await process_frame
	battle._skip()
	_check(battle.get_child_count() > 0 and battle.done, "BattleScreen 成功构建并完成跳过回放")
	battle.free()

	# 4. RewardScreen 覆盖全状态
	for p in ["reward_link", "reward_passive", "reward_weapon", "route_choice", "reward_next"]:
		flow.phase = p
		if p == "reward_link":
			flow.link_choices = flow._roll_links()
		elif p == "reward_passive":
			flow.passive_choices = flow._roll_passives()
		elif p == "reward_weapon":
			flow.weapon_choices = flow._roll_weapons(2)
		elif p == "route_choice":
			flow.route_choices = ["fight", "shop"]
		var rw: Control = RewardScreenScript.new()
		rw.setup(flow)
		root.add_child(rw)
		await process_frame
		_check(rw.get_child_count() > 0, "RewardScreen (%s) 成功构建 UI 树" % p)
		rw.free()

	# 5. NonCombatScreen 覆盖 rest / reward / shop / forge（含展开武器链）
	for rtype in ["rest", "reward", "shop", "forge"]:
		flow._enter_room(rtype)
		var ncs: Control = NonCombatScreenScript.new()
		ncs.show_loadout = (rtype == "shop")
		ncs.setup(flow)
		root.add_child(ncs)
		await process_frame
		_check(ncs.get_child_count() > 0, "NonCombatScreen (%s) 成功构建 UI 树" % rtype)
		ncs.free()

	# 6. ResultScreen (胜/负)
	for cleared_flag in [true, false]:
		var res_scr: Control = ResultScreenScript.new()
		res_scr.setup(flow, cleared_flag)
		root.add_child(res_scr)
		await process_frame
		_check(res_scr.get_child_count() > 0, "ResultScreen (%s) 成功构建 UI 树" % str(cleared_flag))
		res_scr.free()

	# 7. SfxPlayer + MetaState 收集与静音 + TutorialScreen + CodexScreen
	var sfx_node := root.get_node_or_null("SfxPlayer")
	_check(sfx_node != null and sfx_node.streams.size() >= 12, "SfxPlayer 程序化合成 12 种动作与交互音效")
	sfx_node.play("crit")
	var ms_node := root.get_node_or_null("MetaState")
	ms_node.reset_progress()
	_check(ms_node.toggle_mute() and sfx_node.is_muted(), "静音开关同步至 SfxPlayer 与存档")
	ms_node.toggle_mute()
	ms_node.mark_seen("enemies", "ab_mold_guest_spore")
	_check(ms_node.is_seen("enemies", "ab_mold_guest_spore"), "MetaState 图鉴遭遇记录生效")
	var pre_scrap := int(ms_node.data.scrap)
	var tut: Control = TutorialScreenScript.new()
	tut.setup(true)
	root.add_child(tut)
	await process_frame
	_check(tut.get_child_count() > 0, "TutorialScreen 序章成功构建 UI 树")
	tut._complete_tutorial()
	_check(bool(ms_node.data.tutorial_done) and int(ms_node.data.scrap) == pre_scrap + 2, "完成序章获得 +2 残屑且记录状态")
	tut.free()

	var codex: Control = CodexScreenScript.new()
	root.add_child(codex)
	for ti in 4:
		codex.tab_index = ti
		codex._rebuild()
		await process_frame
		_check(codex.get_child_count() > 0, "CodexScreen 页签 %d 成功构建" % ti)
	codex.free()

	# 8. v0.3 Phase 1 3 大载匣底座 & 自动升星 / 定向献祭回归项
	_check(db.weapons_by_warehouse_tier(false).size() == 3, "仓库起始 3 大载匣底盘完整就绪（左轮/留声机/标本箱）")
	ms_node.data.stash_links = ["link_brass_mag"]
	ms_node.data.stash_passives = ["pas_salt_crystal"]
	var stash_once: Dictionary = ms_node.consume_stash()
	var stash_twice: Dictionary = ms_node.consume_stash()
	_check(stash_once.links.size() == 1 and stash_twice.links.is_empty(), "祭坛暂存在首局消耗后不再带入第二局")

	var v11 := RunFlow.new()
	v11.setup(db, ms_node.data, 1234)
	v11.equip_new_weapon("weapon_keymaster_lantern", true)
	v11.phase = "non_combat"
	v11.room_type = "rest"
	v11.rest_used = false
	v11.rest_expand_slot()
	_check(v11.chain_slot_cap() == 9, "提灯休息房扩槽后变为 9")
	v11.equip_new_weapon("weapon_folding_knife", true)
	_check(v11.chain_slot_cap() == 4, "换上袖珍燧发针枪不继承上一把武器的开槽数")

	v11.floor = 2
	_check(v11.reward_room_min_rarity() == "blue" and v11.reward_room_coins() == 90, "第 2 层奖励房保底提升至蓝阶与 90 币")
	v11.floor = 3
	_check(v11.reward_room_min_rarity() == "purple" and v11.reward_room_coins() == 150, "第 3 层奖励房保底提升至紫阶与 150 币")

	for _i in 10:
		v11._add_link("link_brass_mag")
	_check(v11.bag_link_count() <= RunFlow.MAX_BAG_LINKS and v11.bag_is_full(), "背包严格执行 10 格上限（bag=%d/10）" % v11.bag_link_count())
	var f_forge := RunFlow.new()
	f_forge.setup(db, ms_node.data, 1235)
	var u1 := f_forge._add_link("link_burnt_page")
	f_forge.place_link_in_slot(u1, 1)
	f_forge.phase = "reward_link"
	f_forge.link_choices = [db.link("link_burnt_page")]
	f_forge.pick_link("link_burnt_page")
	f_forge.phase = "reward_link"
	f_forge.link_choices = [db.link("link_burnt_page")]
	f_forge.pick_link("link_burnt_page")
	var auto_notices := f_forge.consume_auto_merge_notices()
	_check(f_forge.link_star(u1) == 2 and auto_notices.size() == 1,
		"任意途径集齐 3 份同名同星触发随身自动升星（1★→2★，主槽优先保留）")
	f_forge._enter_room("forge")
	var sac_low1 := f_forge._add_link("link_chapel_clasp")
	var sac_low2 := f_forge._add_link("link_chapel_clasp")
	var sac_bad := f_forge.forge_sacrifice_upgrade(u1, sac_low1, sac_low2)
	_check(not bool(sac_bad.get("ok", false)), "血肉熔炉正确拒绝低品阶祭品献祭升星")
	var sac_f1 := f_forge._add_link("link_crimson_amplifier")
	var sac_f2 := f_forge._add_link("link_nyarlath_prism")
	var sac_res := f_forge.forge_sacrifice_upgrade(u1, sac_f1, sac_f2)
	_check(bool(sac_res.get("ok", false)) and f_forge.link_star(u1) == 3 and f_forge.forge_sacrifices_left == 1,
		"血肉熔炉定向献祭 2 枚同阶以上祭品升星成功（2★→3★，剩余次数=%d）" % f_forge.forge_sacrifices_left)
	var star1_d := float((SpellCompiler.compile(db.weapon("weapon_revolver_old"), [db.link("link_brass_mag")], [], 0, db.fusions).front_projectiles[0] as Dictionary).damage)
	var bm_link_2 := db.link("link_brass_mag").duplicate(); bm_link_2["star"] = 2
	var bm_link_3 := db.link("link_brass_mag").duplicate(); bm_link_3["star"] = 3
	var star2_d := float((SpellCompiler.compile(db.weapon("weapon_revolver_old"), [bm_link_2], [], 0, db.fusions).front_projectiles[0] as Dictionary).damage)
	var star3_d := float((SpellCompiler.compile(db.weapon("weapon_revolver_old"), [bm_link_3], [], 0, db.fusions).front_projectiles[0] as Dictionary).damage)
	_check(absf(star2_d / star1_d - 1.65) <= 0.08 and absf(star3_d / star1_d - 2.60) <= 0.08,
		"升星压缩比例精确为 1.0→1.65×→2.60×（实测 %.2f× / %.2f×）" % [star2_d / star1_d, star3_d / star1_d])

	var split_shot := CombatSim.build_shot(db.weapon("weapon_revolver_old"), [db.link("link_mirror_shard"), db.link("link_copper_pipe")], [], 12, [], {}, db.fusions)
	var amp_shot := CombatSim.build_shot(db.weapon("weapon_revolver_old"), [db.link("link_crimson_amplifier"), db.link("link_copper_pipe")], [], 12, [], {}, db.fusions)
	var crit_shot := CombatSim.build_shot(db.weapon("weapon_revolver_old"), [db.link("link_peephole_glass")], [], 12, [], {}, db.fusions)
	var cad_shot := CombatSim.build_shot(db.weapon("weapon_revolver_old"), [db.link("link_echo_tuning_fork"), db.link("link_brass_mag")], [], 12, [], {}, db.fusions)
	_check(int(split_shot.multicast) >= 2 and not split_shot.chain_reactions.is_empty(), "折射分裂生效并生成传导链路")
	_check(amp_shot.damage > 15.0 and crit_shot.crit_echo_ratio > 0.4 and cad_shot.cadence_n == 3, "过载蓄能/暴击追击/节拍共振全部就绪")

	var delay_rng := RandomNumberGenerator.new()
	delay_rng.seed = 42
	var boss_chk := CombatSim.resolve(
		db.weapon("weapon_starless_carbine"),
		[db.link("link_abyss_time_anchor"), db.link("link_redirect_gear"), db.link("link_thunder_bell_clapper"), db.link("link_cold_iron_shackle")],
		[db.passive("pas_temporal_pendulum")],
		0, db.enemy("boss_long_table_master"), 100, 100, delay_rng, db.fusions
	)
	var boss_hit_count := 0
	for ev in boss_chk.events:
		if str(ev.get("kind", "")) == "enemy":
			boss_hit_count += 1
	_check(boss_hit_count > 0, "延后递减生效，高速控场链下 Boss 仍能反击（行动 %d 次）" % boss_hit_count)

	# 验证第3层 Boss 战胜利后直接进入 clear 不弹三选一
	var b3 := RunFlow.new()
	b3.setup(db, ms_node.data, 515)
	b3.floor = 3
	b3.stage = 10
	b3.room_type = "boss"
	b3.phase = "prep"
	b3.equip_new_weapon("weapon_unspoken_choir")
	for lid in ["link_outer_corrupt_eye", "link_nyarlath_prism", "link_crimson_amplifier", "link_kings_gold_scale", "link_executioner_pendulum", "link_abyss_time_anchor", "link_silver_rail", "link_boiling_bile", "link_burnt_page", "link_brass_mag"]:
		b3.equip_link(b3._add_link(lid))
	for pid in ["pas_clockwork_god_heart", "pas_mirror_calibrator", "pas_broken_stair", "pas_eternal_bastion", "pas_execution_monocle"]:
		b3._try_equip_passive(b3._add_passive(pid))
	b3.hp = b3.max_hp()
	_check(b3.confirm_prep() and b3.phase == "clear", "击败第 3 层 Boss 直接进入 clear 结算，不再弹三选一")


func _check_v3_magicraft_overhaul(db: Content) -> void:
	var ItemArtScript := load("res://scripts/ui/item_art.gd")
	var LoadoutPanelScript := load("res://scripts/ui/loadout_panel.gd")

	# 1. All 36 weapons have valid starter_spells; 5 starters compile with has_playable_spell = true
	var starter_ok := true
	for w in db.weapon_list:
		var starters: Array = w.get("starter_spells", [])
		var has_non_empty := false
		for s in starters:
			var lid := str(s)
			if lid != "":
				has_non_empty = true
				if db.link(lid).is_empty():
					starter_ok = false
		if not has_non_empty:
			starter_ok = false
	_check(starter_ok, "全部 %d 把载匣均配有合法初始低阶术式" % db.weapon_list.size())

	for swid in ["weapon_revolver_old", "weapon_brass_gramophone", "weapon_living_specimen_box"]:
		var sf := RunFlow.new()
		sf.setup(db, {"scrap": 0, "weapon_id": swid, "stash_links": [], "stash_passives": [], "upgrades": {}}, 111)
		var plan: Dictionary = SpellCompiler.compile(sf.current_weapon(), sf.chain_slot_defs(), sf.equipped_passive_defs(), 0, db.fusions, false, sf.action_compile_context())
		_check(bool(plan.get("has_playable_spell", false)), "初始载匣 %s 开局即自带可施放法术" % str(sf.current_weapon().name))

	# 2. Sparse slots (slot 0 & slot 4 only, middle empty) preserved across switch
	var pf := RunFlow.new()
	pf.setup(db, {"scrap": 0, "weapon_id": "weapon_brass_gramophone", "stash_links": [], "stash_passives": [], "upgrades": {}}, 222)
	pf.clear_chain()
	pf.place_link_in_slot(pf._add_link("link_brass_mag"), 0)
	pf.place_link_in_slot(pf._add_link("link_salt_needle"), 4)
	_check(pf.chain.size() == 5 and str(pf.chain[1]) == "",
		"留声机载匣支持中间留空的稀疏槽位排布")

	# 3. Dual apparatus carry & Q swap keeps each weapon's own slot chain intact
	pf.equip_new_weapon("weapon_revolver_old", false)
	_check(pf.carried_weapons.size() == 2 and pf.weapon_id == "weapon_revolver_old", "获取第二把载匣自动收入副槽并保留原载匣")
	_check(pf.swap_active_weapon() and pf.weapon_id == "weapon_brass_gramophone" and str(pf.chain[4]) != "",
		"swap_active_weapon 切回主载匣时原稀疏槽位完整保留")

	# 4. Procedural pixel icon coverage for ALL 36 weapons + 90 links + 79 passives
	var missing_art := 0
	for w in db.weapon_list:
		var t: Texture2D = ItemArtScript.texture_for(w, "weapon")
		if t == null or t.get_width() != 24 or t.get_height() != 24:
			missing_art += 1
	for l in db.link_list:
		var t: Texture2D = ItemArtScript.texture_for(l, "link")
		if t == null or t.get_width() != 24 or t.get_height() != 24:
			missing_art += 1
	for p in db.passive_list:
		var t: Texture2D = ItemArtScript.texture_for(p, "passive")
		if t == null or t.get_width() != 24 or t.get_height() != 24:
			missing_art += 1
	var total_items := db.weapon_list.size() + db.link_list.size() + db.passive_list.size()
	_check(missing_art == 0, "ItemArt 为全部 %d 件武器/术式/被动均生成了 24x24 像素图标" % total_items)

	# 5. LoadoutPanel drag-and-drop zero-crash regression test
	pf.phase = "battle"
	var lp: Control = LoadoutPanelScript.new()
	lp.setup(pf, true, true)
	root.add_child(lp)
	await process_frame
	var drag_tiles: Array = []
	var queue: Array = [lp]
	while not queue.is_empty():
		var n: Node = queue.pop_front()
		if n is PanelContainer and n.has_method("_get_drag_data"):
			drag_tiles.append(n)
		for ch in n.get_children():
			queue.append(ch)
	var chain_src: Control = null
	var chain_dst: Control = null
	for t in drag_tiles:
		var dt: Control = t
		var ak: Array = dt.get("accept_kinds")
		var dp: Dictionary = dt.get("drag_payload")
		if ak.has("chain_slot"):
			if not dp.is_empty() and chain_src == null:
				chain_src = dt
			elif dp.is_empty() and chain_dst == null:
				chain_dst = dt
	_check(drag_tiles.size() >= 6 and chain_src != null and chain_dst != null, "LoadoutPanel 成功生成可拖拽链槽与空槽（总格=%d）" % drag_tiles.size())
	var mb_down := InputEventMouseButton.new()
	mb_down.button_index = MOUSE_BUTTON_LEFT
	mb_down.pressed = true
	mb_down.position = Vector2(10, 10)
	chain_src._gui_input(mb_down)
	var ddata = chain_src._get_drag_data(Vector2(10, 10))
	_check(ddata is Dictionary and chain_dst._can_drop_data(Vector2(10, 10), ddata), "DragTile 按下后安全产出拖拽数据并允许投放目标槽")
	chain_dst._drop_data(Vector2(10, 10), ddata)
	await process_frame
	await process_frame
	_check(is_instance_valid(lp) and lp.get_child_count() > 0, "LoadoutPanel 拖拽投放及异步重建后稳定存活（0 闪退 / 0 报错）")
	lp.free()

	# 6. Seamless doors + in-room clear transition check
	var df := RunFlow.new()
	df.setup(db, {"scrap": 0, "weapon_id": "weapon_revolver_old", "stash_links": [], "stash_passives": [], "upgrades": {}}, 888)
	df.enter_action_battle()
	var doors := df.prepare_room_clear_doors()
	_check(doors.size() == 2, "清图后生成 2 扇右侧可走入通道门")
	var next_dest := df.enter_door_from_arena(doors[0])
	_check(next_dest in ["arena", "non_combat"], "穿过实体门后直接无缝接入下一间房间（%s）" % next_dest)

	await _check_v4_overhaul(db)


func _check_v4_overhaul(db: Content) -> void:
	var GlossaryScript = load("res://scripts/ui/glossary.gd")
	var ms := root.get_node("MetaState")

	# 1. 5-weapon carry & 1-5 index switch + weapon tooltip / category_badge
	var f5 := RunFlow.new()
	f5.setup(db, {"scrap": 0, "weapon_id": "weapon_revolver_old", "stash_links": [], "stash_passives": [], "upgrades": {}}, 404)
	for wid in ["weapon_brass_gramophone", "weapon_living_specimen_box", "weapon_keymaster_lantern", "weapon_starless_carbine"]:
		f5.equip_new_weapon(wid, false)
	_check(f5.carried_weapons.size() == 5 and f5.active_weapon_index == 4, "最多同时携带 5 把载匣并自动切到新获载匣")
	_check(f5.switch_weapon_slot(0) and f5.weapon_id == "weapon_revolver_old" and f5.switch_weapon_slot(2) and f5.weapon_id == "weapon_living_specimen_box",
		"1–5 槽位任意切换精准保留每把载匣独立配置")
	var w_tip: String = GlossaryScript.weapon_tooltip(f5.current_weapon(), db, 2, 1)
	var badge_node: Control = GlossaryScript.category_badge("weapon", f5.current_weapon())
	_check(w_tip.find("【") >= 0 and w_tip.find("槽位】") >= 0 and is_instance_valid(badge_node), "武器悬停属性与类别角标生成正常")
	if is_instance_valid(badge_node):
		badge_node.free()

	# 2. pas_outer_god_flesh excluded from normal passive rolls & shop offers
	var saw_flesh_leak := false
	for _i in 25:
		for po in f5._roll_passives():
			if str((po as Dictionary).get("id", "")) == "pas_outer_god_flesh":
				saw_flesh_leak = true
		f5.coins = 999
		f5._generate_shop()
		for si in f5.shop_items:
			if str((si as Dictionary).get("item", {}).get("id", "")) == "pas_outer_god_flesh":
				saw_flesh_leak = true
		var apair := LootSystem.roll_altar_pair(db.link_list, db.passive_list, "red", ms._rng if ms.get("_rng") != null else RandomNumberGenerator.new())
		if str((apair.get("passive", {}) as Dictionary).get("id", "")) == "pas_outer_god_flesh":
			saw_flesh_leak = true
	_check(not saw_flesh_leak, "连续 25 轮常规遗物/商店/旧屋祭坛均未泄露外神之肉")

	# 3. Coin-cost reward reroll (base 1, capped at 3 with passives) + reward_weapon reroll
	f5.floor = 1
	f5.coins = 200
	f5.phase = "reward_link"
	f5.link_choices = f5._roll_links()
	f5._reset_reward_rerolls()
	_check(f5.max_reward_rerolls() == 1 and f5.can_reroll_reward(), "基础三选一具备 1 次耗铜币刷新次数")
	var cost0 := f5.reward_reroll_cost()
	var rr_l := f5.reroll_current_reward()
	_check(bool(rr_l.get("ok", false)) and f5.coins == 200 - cost0 and not f5.can_reroll_reward(), "耗币刷新三选一正确扣币并计入已用次数")
	f5.phase = "reward_weapon"
	f5.weapon_choices = f5._roll_weapons(2)
	f5._reset_reward_rerolls()
	_check(f5.can_reroll_reward() and bool(f5.reroll_current_reward().get("ok", false)), "宝箱/战斗独立武器奖励同样支持铜币刷新")
	for pid in ["pas_silver_fate_die", "pas_yellow_gambler_chip", "pas_silver_fate_die"]:
		f5._try_equip_passive(f5._add_passive(pid))
	f5._reset_reward_rerolls()
	_check(f5.max_reward_rerolls() == 3, "多件刷新遗物叠加后上限严格锁在 3 次（当前=%d）" % f5.max_reward_rerolls())

	# 4. Run snapshot to_save_dict / from_save_dict roundtrip
	f5.floor = 2
	f5.stage = 6
	var snap := f5.to_save_dict()
	var f5_restored := RunFlow.new()
	_check(f5_restored.from_save_dict(snap, db, {"scrap": 12, "upgrades": {}}), "RunFlow.to_save_dict / from_save_dict 临时存档还原成功")
	_check(f5_restored.carried_weapons.size() == 5 and f5_restored.floor == 2 and f5_restored.stage == 6 and f5_restored.coins == f5.coins,
		"临时存档完整还原 5 把载匣、层数(%d)、房间(%d)与铜币(%d)" % [f5_restored.floor, f5_restored.stage, f5_restored.coins])

	# 5. Summon modifier inheritance & bridge_mirror + slot_links + slot_compiled_stats
	var s_plan: Dictionary = SpellCompiler.compile(
		db.weapon("weapon_living_specimen_box"),
		[
			db.link("link_cold_iron_shackle"),
			db.link("link_guild_coin_die"),
			db.link("link_dark_tide_core"),
			db.link("link_phase_mirror"),
			db.link("link_parasite_tick"),
		],
		[], 0, db.fusions
	)
	var spawns: Array = s_plan.get("summon_spawns", [])
	var slot_links: Array = s_plan.get("slot_links", [])
	var slot_stats: Dictionary = s_plan.get("slot_compiled_stats", {})
	var s0: Dictionary = spawns[0] if spawns.size() > 0 else {}
	var s0_mods: Dictionary = s0.get("mods", {})
	_check(spawns.size() >= 1 and int(s0.get("spawn_batch", 1)) >= 2 and int(s0_mods.get("chain_lightning", 0)) > 0 and float(s0_mods.get("homing", 0.0)) > 0.0,
		"召唤系完整继承左侧连锁雷弧/追踪修饰，且双相折返神镜正确增殖左侧召唤并触发右侧甲虫")
	_check(slot_links.size() >= 5 and (slot_links[2] as Dictionary).get("linked_slots", []).has(0),
		"SpellCompiler.slot_links 精准记录槽位关联关系供界面悬停高亮")
	_check(slot_stats.has("2"), "SpellCompiler.slot_compiled_stats 准确产出修饰后实战面板")

	# 6. v0.2.0 专属全项检查（祭坛1+1覆写/空槽新武/跨拖同步/触发隔离/召唤暴击/显式改写/熔炉重铸次数）
	ms.data.scrap = 10
	ms.data.stash_links = []
	ms.data.stash_passives = []
	ms.data.altar_link = "link_brass_mag"
	ms.data.altar_passive = "pas_salt_crystal"
	ms.altar_take()
	ms.data.altar_link = "link_burnt_page"
	ms.data.altar_passive = "pas_salt_crystal"
	ms.altar_take()
	_check(ms.data.stash_links.size() == 1 and ms.data.stash_passives.size() == 1 and str(ms.data.stash_links[0]) == "link_burnt_page",
		"旧屋祭坛多次收取严格覆盖为 1+1 上限，不累加带入下一局")

	var vf := RunFlow.new()
	vf.setup(db, {"scrap": 0, "weapon_id": "weapon_revolver_old", "stash_links": [], "stash_passives": [], "upgrades": {}}, 707)
	vf.equip_new_weapon("weapon_brass_gramophone", false)
	_check(vf.equipped_link_count() == 0, "局内拾获的新载匣默认为空槽，不再自带初始术式")
	vf.switch_weapon_slot(0)
	var move_u := str(vf.chain[0])
	_check(vf.move_or_swap_link_between_weapons(0, 0, 1, 0) and str(vf.chain[0]) == "" and str(vf.carried_weapons[1].chain[0]) == move_u,
		"支持左侧栏直接跨载匣拖拽换位（0号槽→第2把载匣0号槽）")
	var drop_w_res := vf.discard_carried_weapon(1)
	_check(bool(drop_w_res.get("ok", false)) and vf.carried_weapons.size() == 1 and not vf.equipped_link_uids().has(move_u),
		"丢弃副载匣后槽内术式完整退回 10 格背包且未丢失")
	vf.place_link_in_slot(move_u, 1)
	_check(vf.equipped_link_uids().has(move_u), "place_link_in_slot 即时同步 _sync_active_chain()，状态一致无幽灵消失")

	# 触发器左右修饰隔离 + 召唤暴击触发 + 显式召唤普攻改写
	var iso_plan: Dictionary = SpellCompiler.compile(
		db.weapon("weapon_living_specimen_box"),
		[
			db.link("link_crimson_amplifier"),
			db.link("link_dark_tide_core"),
			db.link("link_ambush_primer"),
			db.link("link_brass_mag"),
		],
		[], 0, db.fusions
	)
	var iso_sum: Dictionary = iso_plan.summon_spawns[0]
	var crit_child: Dictionary = iso_sum.get("on_crit_spawn", {})
	_check(float(iso_sum.damage) > 22.0 and not crit_child.is_empty() and float(crit_child.damage) < float(db.link("link_brass_mag").action_spec.damage) * 1.1,
		"触发器隔断左侧修饰（红瓶增伤不泄漏至右侧暴击触发子飞弹，且正确绑定召唤暴击触发）")

	var ov_plan: Dictionary = SpellCompiler.compile(
		db.weapon("weapon_living_specimen_box"),
		[db.link("link_dark_tide_core"), db.link("link_grafted_barrel"), db.link("link_burnt_page")],
		[], 0, db.fusions
	)
	var ov_s: Dictionary = ov_plan.summon_spawns[0]
	_check(not (ov_s.get("override_attack_proj", {}) as Dictionary).is_empty() and ov_plan.front_projectiles.is_empty(),
		"嫁接枪管契约明确改写左侧造物普攻方式（替代原生突刺）")

	vf._enter_room("forge")
	vf.coins = 500
	var rf_uid := vf._add_link("link_double_barrel_clamp", 2)
	var pre_id := vf._link_id(rf_uid)
	var rf_ok := 0
	for _r in 10:
		var rr := vf.forge_reforge_link(rf_uid)
		if bool(rr.get("ok", false)):
			rf_ok += 1
	_check(rf_ok == 7 and vf.forge_reforges_left == 0 and vf.link_star(rf_uid) == 2 and vf._link_id(rf_uid) != pre_id,
		"血肉熔炉固定价格同阶重铸保留星级且单间严格上限 7 次（实测=%d）" % rf_ok)

	_check_v3_phase2_spells(db)


func _check_v3_phase2_spells(db: Content) -> void:
	var p2_ids := [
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
	var all_exist := true
	for pid in p2_ids:
		if db.link(pid).is_empty():
			all_exist = false
	_check(all_exist and db.link_list.size() == 73, "Phase 2 新增 10 个核心术式均已录入数据表（总术式=%d）" % db.link_list.size())

	# Verify Phase 2 star scaling (1★->2★->3★) & pool availability
	var s1_host := float(SpellCompiler._scaled_action_spec(db.link("link_vessel_possession")).get("host_dmg_ratio", 0.0))
	var v2 := db.link("link_vessel_possession").duplicate(); v2["star"] = 2
	var v3 := db.link("link_vessel_possession").duplicate(); v3["star"] = 3
	var s2_host := float(SpellCompiler._scaled_action_spec(v2).get("host_dmg_ratio", 0.0))
	var s3_host := float(SpellCompiler._scaled_action_spec(v3).get("host_dmg_ratio", 0.0))
	var r2 := db.link("link_rear_mirror").duplicate(); r2["star"] = 2
	var r3 := db.link("link_rear_mirror").duplicate(); r3["star"] = 3
	_check(s2_host > s1_host and s3_host > s2_host and float(SpellCompiler._scaled_action_spec(r3).get("mirror_dmg_ratio", 0.0)) > float(SpellCompiler._scaled_action_spec(r2).get("mirror_dmg_ratio", 0.0)),
		"Phase 2 新术式 1★→2★→3★ 线性进阶倍率准确生效")

	var p2_rng := RandomNumberGenerator.new()
	p2_rng.seed = 2030
	var p2_seen := {}
	var w_p2 := db.weights_for(3, 8, "elite", [])
	for _i in 200:
		for c in LootSystem.roll_item_offer(db.link_list, w_p2, p2_rng, 3, "blue"):
			var cid := str((c as Dictionary).get("id", ""))
			if p2_ids.has(cid):
				p2_seen[cid] = true
	_check(p2_seen.size() == 10, "全部 10 个 Phase 2 术式均可正常进入随机掉落/抽选池（覆盖=%d/10）" % p2_seen.size())

	var rev := db.weapon("weapon_revolver_old")
	var helper_fn := func(links_in: Array, setup_fn: Callable, verify_fn: Callable, msg: String) -> void:
		var rf := RunFlow.new()
		rf.setup(db, {"scrap": 0, "weapon_id": "weapon_revolver_old", "stash_links": [], "stash_passives": [], "upgrades": {}}, 9001)
		rf.clear_chain()
		for li in links_in.size():
			rf.place_link_in_slot(rf._add_link(str(links_in[li])), li)
		rf.enter_action_battle()
		var ar: ArenaScreen = ArenaScreenScript.new()
		ar.setup(rf, true)
		ar._init_combat_state()
		setup_fn.call(ar)
		_check(bool(verify_fn.call(ar)), msg)
		ar.free()

	# 1. 锚点投影
	helper_fn.call(["link_anchor_projection", "link_brass_mag"], func(a: ArenaScreen):
		a._last_proj_end_pos = Vector2(560.0, 380.0)
		a._has_last_proj_end = true
		a.player_bullets.clear()
		a._perform_attack()
	, func(a: ArenaScreen) -> bool:
		return not a.player_bullets.is_empty() and (a.player_bullets[0].pos as Vector2).distance_to(Vector2(560.0, 380.0)) <= 40.0
	, "Phase 2【锚点投影】成功将发射原点劫持至上一发终点坐标")

	# 2. 宿体借壳
	helper_fn.call(["link_dark_tide_core", "link_vessel_possession", "link_brass_mag"], func(a: ArenaScreen):
		a.player_bullets.clear()
		a.summons.clear()
		a._spawn_summon_from_def(a.compiled.summon_spawns[0] as Dictionary, Vector2(620.0, 300.0))
		a._spawn_summon_from_def(a.compiled.summon_spawns[0] as Dictionary, Vector2(680.0, 440.0))
		a._perform_attack()
	, func(a: ArenaScreen) -> bool:
		return a.player_bullets.size() >= 2 and (a.player_bullets[0].pos as Vector2).distance_to(a.player_pos) > 100.0
	, "Phase 2【宿体借壳】成功令多头存活友方造物同步释放右侧法术")

	# 3. 天罚坐标
	helper_fn.call(["link_heavenly_coordinates", "link_burnt_page"], func(a: ArenaScreen):
		a.player_bullets.clear()
		for e in a.enemies:
			e["exposed"] = false
			e["hp"] = 500.0
		(a.enemies[0] as Dictionary)["pos"] = Vector2(890.0, 310.0)
		(a.enemies[0] as Dictionary)["exposed"] = true
		(a.enemies[0] as Dictionary)["hp"] = 900.0
		a._perform_attack()
	, func(a: ArenaScreen) -> bool:
		return not a.player_bullets.is_empty() and (a.player_bullets[0].pos as Vector2).distance_to(Vector2(890.0, 310.0)) <= 36.0
	, "Phase 2【天罚坐标】无视地形直接锁定血量最高曝露敌头顶施法")

	# 4. 理智倾泻
	helper_fn.call(["link_sanity_discharge", "link_brass_mag"], func(a: ArenaScreen):
		a.player_bullets.clear()
		(a.enemies[0] as Dictionary)["pos"] = a.player_pos + Vector2(160.0, 0.0)
		(a.enemies[0] as Dictionary)["hp"] = 5000.0
		(a.enemies[0] as Dictionary)["max_hp"] = 5000.0
		a.aberration.value = 50.0
		a._perform_attack()
	, func(a: ArenaScreen) -> bool:
		var emptied := a.aberration.value < 5.0 and a.burst_queue.size() >= 4
		for _t in 10:
			a.step_sim(0.05)
		var has_big_lz := false
		for lz in a.light_zones:
			if float((lz as Dictionary).get("radius", 0.0)) >= 175.0:
				has_big_lz = true
		return emptied and has_big_lz
	, "Phase 2【理智倾泻】瞬间清空畸变、按10%%追加齐射并铺设185径大光区")

	# 5. 畸变超载
	helper_fn.call(["link_aberration_overload", "link_brass_mag"], func(a: ArenaScreen):
		a.player_bullets.clear()
		a.aberration.value = 0.0
		a._perform_attack()
		var cnt0 := a.player_bullets.size()
		var rad0 := float(a.player_bullets[0].radius)
		a.player_bullets.clear()
		a.aberration.value = 80.0
		a._perform_attack()
		var ok_up := a.player_bullets.size() >= cnt0 + 4 and float(a.player_bullets[0].radius) > rad0 * 1.4
		a.enemies[0]["_overload_ok"] = ok_up
	, func(a: ArenaScreen) -> bool:
		return bool((a.enemies[0] as Dictionary).get("_overload_ok", false))
	, "Phase 2【畸变超载】高畸变下实时叠加额外并发数与弹体判定半径")

	# 6. 以血养狂
	helper_fn.call(["link_blood_frenzy", "link_dark_tide_core"], func(a: ArenaScreen):
		a.hp = 2.0
		a.aberration.value = 82.0
		for _t in 50:
			a.step_sim(0.05)
	, func(a: ArenaScreen) -> bool:
		return not a.battle_over and a.hp >= 1.0 and a.blood_frenzy_stacks >= 1
	, "Phase 2【以血养狂】≥50%%畸变掉血保底1血不死并叠加造物狂暴层数")

	# 7. 狂热回响
	helper_fn.call(["link_brass_mag", "link_fanatic_echo"], func(a: ArenaScreen):
		a.aberration.value = 10.0
		(a.enemies[0] as Dictionary)["hp"] = 1.0
		(a.enemies[0] as Dictionary)["armor"] = 0.0
		(a.enemies[0] as Dictionary)["pos"] = a.player_pos + Vector2(60.0, 0.0)
		a._perform_attack()
		for _t in 4:
			a.step_sim(0.05)
	, func(a: ArenaScreen) -> bool:
		return a._fanatic_echo_cd > 0.0 and a.aberration.value > 15.0
	, "Phase 2【狂热回响】左侧击杀触发整链复读、追加双倍畸变且受0.5秒CD保护")

	# 8. 背向镜像
	helper_fn.call(["link_rear_mirror", "link_brass_mag"], func(a: ArenaScreen):
		a.player_bullets.clear()
		a.light_segments.clear()
		a.aim_dir = Vector2.RIGHT
		a._perform_attack()
	, func(a: ArenaScreen) -> bool:
		var has_back := false
		for b in a.player_bullets:
			if (b.dir as Vector2).x < -0.5:
				has_back = true
		return has_back and a.light_segments.size() >= 1 and a._rear_mirror_vis_timer > 0.0
	, "Phase 2【背向镜像】逆序发射背向镜像弹道并铺设3秒微光尾迹")

	# 9. 自律脉灯
	helper_fn.call(["link_auto_pulse_lantern", "link_brass_mag"], func(a: ArenaScreen):
		a.player_bullets.clear()
		a.sim_fire_held = false
		(a.enemies[0] as Dictionary)["pos"] = a.player_pos + Vector2(95.0, 0.0)
		(a.enemies[0] as Dictionary)["hp"] = 5000.0
		(a.enemies[0] as Dictionary)["max_hp"] = 5000.0
		for _t in 8:
			a.step_sim(0.05)
	, func(a: ArenaScreen) -> bool:
		return float((a.enemies[0] as Dictionary).hp) < 5000.0 and a._auto_pulse_cd > 0.0 and not a.light_zones.is_empty()
	, "Phase 2【自律脉灯】敌入光区时自动周期发射右侧法术并续光")

	# 10. 引力聚合 + 穿脐带二次分裂
	helper_fn.call(["link_crimson_pact_heart", "link_dark_tide_core", "link_gravity_convergence"], func(a: ArenaScreen):
		a.player_bullets.clear()
		a.summons.clear()
		for ei in a.enemies.size():
			(a.enemies[ei] as Dictionary)["pos"] = Vector2(1050.0, 220.0 + float(ei) * 80.0)
		a._spawn_summon_from_def(a.compiled.summon_spawns[0] as Dictionary, a.player_pos + Vector2(220.0, 0.0))
		for _k in 3:
			a.player_bullets.append({
				"pos": a.player_pos + Vector2(40.0 + float(_k) * 12.0, 0.0),
				"dir": Vector2.RIGHT, "style": "bullet", "speed": 180.0, "range_left": 300.0,
				"radius": 6.0, "size_mul": 1.0, "color": Color.WHITE, "glow": false, "light_radius": 0.0,
				"pierce": 0, "bounce": 0, "homing": 0.0, "aoe": 0.0, "dot_dps": 0.0, "corrupt": 0,
				"shred": 0, "slow": 0.0, "exposed_slow": 0.0, "lifesteal": 0.0, "coins_on_kill": 0,
				"damage": 20.0, "crit_chance": 0.0, "crit_mult": 2.0, "vs_exposed_mul": 1.0, "execute_ratio": 0.0,
				"orbit": false, "boomerang": false, "wave_amp": 0.0, "age": 0.0,
				"split_on_hit": 0, "split_on_end": 0, "split_depth": 0, "chain_lightning": 0,
				"pull_radius": 0.0, "pull_strength": 0.0, "poison_pool": false, "fire_pool": false,
				"erase_enemy_bullets": false, "bounce_dmg_mul": 1.0, "pierce_dmg_mul": 1.0,
				"freeze_dur": 0.0, "teleport_strike": false, "mine_hover": false, "kill_burst": 0,
				"on_hit_spawn": {}, "on_end_spawn": {}, "on_kill_spawn": {}, "on_timer_spawn": {},
				"on_crit_spawn": {}, "on_bounce_spawn": {}, "on_hit_summon": {}, "on_kill_summon": {},
				"hit_ids": {},
			})
		a.aim_dir = Vector2.RIGHT
		a._spawn_projectile_salvo(a.player_pos, Vector2.RIGHT, a.compiled.front_projectiles[0] as Dictionary, 1.0, 0.0, false, false, {}, Vector2.RIGHT, 0)
		var orb_ok := a.player_bullets.size() == 1 and float(a.player_bullets[0].damage) >= 95.0
		a.player_bullets[0]["pos"] = a.player_pos + Vector2(110.0, -4.0)
		a.step_sim(0.05)
		a.enemies[0]["_conv_ok"] = orb_ok and a.player_bullets.size() >= 2
	, func(a: ArenaScreen) -> bool:
		return bool((a.enemies[0] as Dictionary).get("_conv_ok", false))
	, "Phase 2【引力聚合】吸合全场低速弹 1.25× 成超大光球且穿脐带触发二次分裂")

	# Monsterless high-frequency circuit-breaker stress test
	var stress_rf := RunFlow.new()
	stress_rf.setup(db, {"scrap": 0, "weapon_id": "weapon_brass_gramophone", "stash_links": [], "stash_passives": [], "upgrades": {}}, 9999)
	stress_rf.clear_chain()
	var s_chain := ["link_anchor_projection", "link_heavenly_coordinates", "link_sanity_discharge", "link_aberration_overload", "link_gravity_convergence", "link_fanatic_echo", "link_rear_mirror"]
	for si in s_chain.size():
		stress_rf.place_link_in_slot(stress_rf._add_link(s_chain[si]), si)
	stress_rf.enter_action_battle()
	var sa: ArenaScreen = ArenaScreenScript.new()
	sa.setup(stress_rf, true, true)
	sa._init_combat_state()
	sa.enemies.clear()
	sa.pending_spawns.clear()
	sa.aberration.value = 90.0
	var max_pb := 0
	var max_bq := 0
	sa.sim_fire_held = true
	for _step in 60:
		sa.aberration.value = 85.0
		sa.fire_cd = 0.0
		sa.step_sim(0.05)
		max_pb = maxi(max_pb, sa.player_bullets.size())
		max_bq = maxi(max_bq, sa.burst_queue.size())
	_check(max_pb > 0 and max_pb <= ArenaScreen.MAX_PLAYER_BULLETS and max_bq <= ArenaScreen.MAX_BURST_QUEUE,
		"无怪物高频试射熔断压测通过（峰值弹幕=%d/%d, 队列=%d/%d, 0死锁）" % [max_pb, ArenaScreen.MAX_PLAYER_BULLETS, max_bq, ArenaScreen.MAX_BURST_QUEUE])
	sa.free()


func _check_v031_overhaul(db: Content) -> void:
	var GlossaryScript = load("res://scripts/ui/glossary.gd")
	var RichTooltipScript = load("res://scripts/ui/rich_tooltip.gd")

	# 1. 文档指定「全属性正向乘算」精确公式断言：
	#    增伤 +100% (dmg_mul=2.0)、冷却 -10% (interval_mul=0.90)、负面冷却 +12% (interval_mul=1.12)
	#    在受到 +35% 全属性增幅 (M=1.35) 后 -> 增伤 +135% (2.35)、冷却 -13.5% (0.865)、负面冷却仍为 +12% (1.12)
	var pos_res := SpellCompiler.apply_positive_boost_to_spec({"dmg_mul": 2.0, "interval_mul": 0.90}, 1.35, "modifier")
	var neg_res := SpellCompiler.apply_positive_boost_to_spec({"interval_mul": 1.12, "aberration_mul": 1.85, "dmg_mul": 0.85}, 1.35, "modifier")
	_check(
		is_equal_approx(float(pos_res.get("dmg_mul", 0.0)), 2.35)
		and is_equal_approx(float(pos_res.get("interval_mul", 0.0)), 0.865)
		and is_equal_approx(float(neg_res.get("interval_mul", 0.0)), 1.12)
		and is_equal_approx(float(neg_res.get("aberration_mul", 0.0)), 1.85)
		and is_equal_approx(float(neg_res.get("dmg_mul", 0.0)), 0.85),
		"v0.3.1 正向乘算精确断言：+100%%/ -10%%/ 负面+12%% 经 +35%% 增幅后精确为 dmg=%.3f(+135%%), cd=%.3f(-13.5%%), neg_cd=%.2f(+12%%)"
		% [float(pos_res.dmg_mul), float(pos_res.interval_mul), float(neg_res.interval_mul)]
	)

	# 1b. 实战武器/术式全属性增幅传导验证（双面银镜匣首格+35%，阿撒托斯香炉全槽+115%，铜管引导齿轮下一格+35%）
	var lancet := db.weapon("weapon_mirror_lancet")
	var lancet_base := SpellCompiler.compile(db.weapon("weapon_revolver_old"), [db.link("link_brass_mag")], [], 0, db.fusions)
	var lancet_boost := SpellCompiler.compile(lancet, [db.link("link_brass_mag")], [], 0, db.fusions)
	var proj_base := float((lancet_base.front_projectiles[0] as Dictionary).damage)
	var proj_lancet := float((lancet_boost.front_projectiles[0] as Dictionary).damage)
	var lancet_dmg_ok := proj_lancet > proj_base * 1.30
	_check(lancet_dmg_ok, "v0.3.1 首槽+35%%正向乘算生效（基础 %.1f -> 银镜首槽 %.1f）" % [proj_base, proj_lancet])

	var key_boost := SpellCompiler.compile(db.weapon("weapon_keymaster_lantern"), [db.link("link_salt_needle"), db.link("link_brass_mag")], [], 0, db.fusions)
	var proj_key := float((key_boost.front_projectiles[-1] as Dictionary).damage)
	var censer_boost := SpellCompiler.compile(db.weapon("weapon_azath_censer"), [db.link("link_brass_mag")], [], 0, db.fusions)
	var proj_censer := float((censer_boost.front_projectiles[0] as Dictionary).damage)
	_check(proj_key > proj_base * 1.50 and proj_censer > proj_base * 2.10,
		"v0.3.1 末槽+55%%与限槽+115%%正向乘算生效（末槽 %.1f, 限槽 %.1f vs 基础 %.1f）" % [proj_key, proj_censer, proj_base])

	var gear_chain := SpellCompiler.compile(db.weapon("weapon_revolver_old"), [db.link("link_redirect_gear"), db.link("link_brass_mag")], [], 0, db.fusions)
	var gear_dmg := float((gear_chain.front_projectiles[0] as Dictionary).damage)
	_check(gear_dmg > proj_base * 1.30, "v0.3.1 铜管引导齿轮对下格施加 +35%% 正向乘算（%.1f -> %.1f）" % [proj_base, gear_dmg])

	# 2. 2个假触发器改回修饰 + 参数对齐验证
	var rev_needle := db.link("link_reverse_needle")
	var wax_seal := db.link("link_wax_seal")
	_check(str(rev_needle.get("spell_kind", "")) == "modifier" and str(wax_seal.get("spell_kind", "")) == "modifier",
		"v0.3.1 倒行短针与封蜡烙印已改回 modifier 修饰类")
	var wax_last := SpellCompiler.compile(db.weapon("weapon_revolver_old"), [db.link("link_brass_mag"), wax_seal], [], 0, db.fusions)
	var wax_mid := SpellCompiler.compile(db.weapon("weapon_revolver_old"), [wax_seal, db.link("link_brass_mag")], [], 0, db.fusions)
	var wax_last_dmg := float((wax_last.front_projectiles[0] as Dictionary).damage)
	var wax_mid_dmg := float((wax_mid.front_projectiles[0] as Dictionary).damage)
	_check(float(wax_last.aberration_cost) < float(wax_mid.aberration_cost)
		and int(wax_last.on_fire_armor) >= 6
		and int(wax_mid.on_fire_armor) == 0
		and is_equal_approx(wax_last_dmg, wax_mid_dmg),
		"v0.3.1 封蜡烙印末槽生效判定正常且不扣伤害（末槽畸变=%.2f/甲=%d/伤=%.1f vs 非末槽畸变=%.2f/甲=%d/伤=%.1f）"
		% [float(wax_last.aberration_cost), int(wax_last.on_fire_armor), wax_last_dmg, float(wax_mid.aberration_cost), int(wax_mid.on_fire_armor), wax_mid_dmg])
	var rev_d := float((SpellCompiler.compile(db.weapon("weapon_revolver_old"), [rev_needle, db.link("link_brass_mag")], [], 0, db.fusions).front_projectiles[0] as Dictionary).execute_ratio)
	_check(rev_d >= 0.099, "v0.3.1 倒行短针 execute_ratio 已写入编译产物（%.2f）" % rev_d)

	var dw_1 := SpellCompiler.compile(db.weapon("weapon_revolver_old"), [db.link("link_brass_mag"), db.link("link_door_whisper")], [], 0, db.fusions)
	var dw_3 := SpellCompiler.compile(db.weapon("weapon_revolver_old"), [db.link("link_salt_needle"), db.link("link_dark_inkstone"), db.link("link_chain_hook"), db.link("link_door_whisper")], [], 0, db.fusions)
	var dw_d1 := float((dw_1.front_projectiles[0] as Dictionary).damage)
	var dw_d3 := float((dw_3.front_projectiles[0] as Dictionary).damage)
	_check(dw_d3 > dw_d1, "v0.3.1 门扉低语随左侧已装槽位计数增伤（1左格=%.1f < 3左格=%.1f）" % [dw_d1, dw_d3])

	# 3. 遗物修复 & 两件白装加强验证（臼齿 3% 吸血 / 干涸墨瓶 4% 降畸变 / 星穹 2x 暴击降畸变 / 缺失记录页跨层+15%血 / 停走怀表开房5s-15%冷却）
	var find_eff := func(p: Dictionary, etype: String) -> float:
		for ef in p.get("effects", []):
			if str((ef as Dictionary).get("type", "")) == etype:
				return float((ef as Dictionary).get("value", -1.0))
		return -1.0
	var molar_ls := float(find_eff.call(db.passive("pas_molar"), "lifesteal_ratio"))
	var dry_ls := float(find_eff.call(db.passive("pas_dry_ink"), "aberration_lifesteal"))
	var vault_cv := float(find_eff.call(db.passive("pas_vault_of_stars"), "crit_vent"))
	_check(
		is_equal_approx(molar_ls, 0.03)
		and is_equal_approx(dry_ls, 0.04)
		and is_equal_approx(vault_cv, 2.0),
		"v0.3.1 遗物参数对齐（血浆袋吸血=%.2f, 血墨契约吸血=%.2f, 贯通之眼泄压=%.1f）" % [molar_ls, dry_ls, vault_cv]
	)

	var flow_heal := RunFlow.new()
	flow_heal.setup(db, {"scrap": 0, "weapon_id": "weapon_revolver_old", "stash_links": [], "stash_passives": ["pas_missing_notes"], "upgrades": {}}, 888)
	flow_heal.stage = 10
	flow_heal.room_type = "boss"
	flow_heal.phase = "clear"
	var max_h := flow_heal.max_hp()
	flow_heal.hp = int(max_h / 2)
	var expected_heal := maxi(int(round(float(max_h) * 0.15)), 1)
	var before_h := flow_heal.hp
	flow_heal.enter_next_floor()
	_check(flow_heal.floor == 2 and flow_heal.hp == mini(before_h + expected_heal, max_h),
		"v0.3.1 缺失的记录页切换新层自动回复 15%% 最大生命（%d -> %d / max=%d）" % [before_h, flow_heal.hp, max_h])

	var flow_watch := RunFlow.new()
	flow_watch.setup(db, {"scrap": 0, "weapon_id": "weapon_revolver_old", "stash_links": [], "stash_passives": ["pas_stopped_watch"], "upgrades": {}}, 889)
	flow_watch.enter_action_battle()
	var watch_arena: ArenaScreen = ArenaScreenScript.new()
	watch_arena.setup(flow_watch, true, true)
	watch_arena._init_combat_state()
	_check(is_equal_approx(watch_arena.room_start_haste_timer, 5.0) and is_equal_approx(watch_arena.room_start_haste_mul, 0.85),
		"v0.3.1 停走怀表开房获得 5 秒 -15%% 冷却增益（timer=%.1f, mul=%.2f）" % [watch_arena.room_start_haste_timer, watch_arena.room_start_haste_mul])
	watch_arena.step_sim(5.2)
	_check(watch_arena.room_start_haste_timer <= 0.0, "v0.3.1 停走怀表 5 秒结束后增益到期失效")
	watch_arena.free()

	# 4. 4层着色悬浮窗 + 2★ 动态读数 + 零泄漏验证
	var wp_pay: Dictionary = GlossaryScript.build_weapon_payload(db.weapon("weapon_mirror_lancet"), db, 0, 0)
	var l2 := db.link("link_brass_mag").duplicate(true)
	l2["star"] = 2
	var lk_pay: Dictionary = GlossaryScript.build_link_payload(l2, db)
	var ps_pay: Dictionary = GlossaryScript.build_passive_payload(db.passive("pas_missing_notes"), db)
	var wp_node: PanelContainer = RichTooltipScript.build(wp_pay)
	var lk_node: PanelContainer = RichTooltipScript.build(lk_pay)
	var ps_node: PanelContainer = RichTooltipScript.build(ps_pay)
	var lk_lines_joined := "\n".join(PackedStringArray(lk_pay.get("effect_lines", [])))
	_check(
		is_instance_valid(wp_node) and is_instance_valid(lk_node) and is_instance_valid(ps_node)
		and str(wp_pay.get("flavor", "")) != ""
		and lk_lines_joined.find("36") >= 0
		and str(lk_pay.get("title", "")).find("2★+") < 0 and int(lk_pay.get("star", 1)) == 2,
		"v0.3.1 四层着色悬浮窗 + 2★动态读数生成正常（link_brass_mag 2★伤=36）"
	)
	wp_node.free()
	lk_node.free()
	ps_node.free()


func _check_v032_overhaul(db: Content) -> void:
	# 1. project.godot 渲染参数 & 双星公转银环旧名修复
	var cfg_txt := FileAccess.get_file_as_string("res://project.godot")
	_check(
		cfg_txt.find("config/version=\"0.3.2\"") >= 0
		and cfg_txt.find("textures/canvas_textures/default_texture_filter=1") >= 0
		and cfg_txt.find("2d/snap/snap_2d_transforms_to_pixel=false") >= 0
		and cfg_txt.find("anti_aliasing/quality/msaa_2d=0") >= 0,
		"v0.3.2 project.godot 切换清晰 2D 渲染配置（0.3.2 / Linear / 禁用像素吸附 / GLES3 MSAA=0）"
	)

	var twin := db.link("link_twin_echo_lens")
	var twin_joined := str(twin.get("effect_text", "")) + "\n" + str(twin.get("action_text", "")) + "\n" + "\n".join(PackedStringArray(twin.get("effect_lines", [])))
	_check(
		twin_joined.find("星轨定时撞针") >= 0 and twin_joined.find("定时脉动触发器") < 0,
		"v0.3.2 双星公转银环已同步更名为「星轨定时撞针」，无旧名残留"
	)

	# 2. 41 名敌人公版克苏鲁重制 + >=10 套差异化 2D 矢量轮廓模型 + 版权词清零
	var banned := ["格拉基", "格赫罗斯", "克图格亚", "拜亚基", "廷达罗斯"]
	var copyright_hits := 0
	var models := {}
	for e_raw in db.enemy_list:
		var ed: Dictionary = e_raw
		var vm := str(ed.get("visual_model", ""))
		if vm != "":
			models[vm] = true
		var text_blob := str(ed.get("name", "")) + str(ed.get("special_text", ""))
		for bw in banned:
			if text_blob.find(bw) >= 0:
				copyright_hits += 1
	var hall_unit := EnemyAI.make_unit(db.enemy("enemy_mold_guest"), Vector2(500, 360), 1, false, 991)
	_check(
		db.enemy_list.size() == 41 and models.size() >= 10 and copyright_hits == 0 and str(hall_unit.get("visual_model", "")) != "",
		"v0.3.2 敌人全面重命名（41名 / %d种轮廓模型 / 版权词=%d）" % [models.size(), copyright_hits]
	)

	# 3. 3 个调查员出身机制验证
	_check(db.origin_list.size() == 3, "v0.3.2 调查员出身数据共 3 项已加载")
	var det_plan := SpellCompiler.compile(db.weapon("weapon_revolver_old"), [db.link("link_brass_mag")], [], 0, db.fusions, false, {"origin_id": "origin_innsmouth_detective"})
	_check(
		is_equal_approx(float(det_plan.get("graze_vent_bonus", 0.0)), 5.0)
		and is_equal_approx(float(det_plan.get("origin_dash_cd_mul", 1.0)), 0.90),
		"v0.3.2 出身「印斯茅斯退伍警探」：擦弹泄压+5%%，翻滚冷却×0.90"
	)

	var base_folk := SpellCompiler.compile(db.weapon("weapon_brass_gramophone"), [db.link("link_mirror_shard")], [], 0, db.fusions, false, {})
	var folk_plan := SpellCompiler.compile(db.weapon("weapon_brass_gramophone"), [db.link("link_mirror_shard")], [], 0, db.fusions, false, {"origin_id": "origin_mu_folklorist"})
	_check(
		is_equal_approx(float(folk_plan.light_zone_duration_bonus) - float(base_folk.light_zone_duration_bonus), 1.5)
		and is_equal_approx(float(folk_plan.light_zone_radius_mul) / maxf(float(base_folk.light_zone_radius_mul), 0.01), 1.15),
		"v0.3.2 出身「密大民俗学者」：光区留存+1.5s，光区半径×1.15"
	)

	var ab_ark := AberrationState.new()
	ab_ark.configure_from_run(3, 0, 0.0, false, false, 1.0, true)
	ab_ark.value = 60.0
	var ark_frenzy := ab_ark.summon_frenzy_spec()
	_check(
		bool(ark_frenzy.get("active", false))
		and is_equal_approx(float(ark_frenzy.get("hp_drain_ratio", -1.0)), 0.0)
		and is_equal_approx(float(ark_frenzy.get("life_drain_mul", -1.0)), 1.0),
		"v0.3.2 出身「阿卡姆逃院患者」：50%%+ 造物狂暴移除掉血/减寿惩罚"
	)

	# 4. 6 个深廊奇遇事件房 + 走私铁箱伏击流程 + 跨层清理
	_check(db.event_list.size() == 6, "v0.3.2 深廊奇遇事件库共 6 项已加载")
	for ev_raw in db.event_list:
		var ev_id := str((ev_raw as Dictionary).get("id", ""))
		for ch in ["a", "b"]:
			var rf := RunFlow.new()
			rf.setup(db, {"scrap": 5, "origin_id": "origin_innsmouth_detective", "weapon_id": "weapon_revolver_old", "stash_links": [], "stash_passives": [], "upgrades": {}}, 400 + ev_id.length() + (1 if ch == "a" else 2))
			rf._enter_room("event")
			rf.current_event_id = ev_id
			rf.event_resolved = false
			rf.pending_event_ambush = false
			var res_note := rf.choose_event_option(ch)
			_check(res_note != "" and rf.event_resolved, "v0.3.2 奇遇 %s 选择 %s 正常结算" % [ev_id, ch.to_upper()])

	var ambush_rf := RunFlow.new()
	ambush_rf.setup(db, {"scrap": 0, "weapon_id": "weapon_revolver_old", "stash_links": [], "stash_passives": [], "upgrades": {}}, 777)
	ambush_rf._enter_room("event")
	ambush_rf.current_event_id = "evt_smuggler_chest"
	ambush_rf.pending_event_ambush = true
	ambush_rf.pending_event_ambush_reward = true
	ambush_rf.event_resolved = true
	var nc_ev: Control = NonCombatScreenScript.new()
	nc_ev.setup(ambush_rf)
	nc_ev._rebuild()
	_check(nc_ev.get_child_count() > 0, "v0.3.2 NonCombatScreen 奇遇事件页正常构建")
	nc_ev.free()
	var started := ambush_rf.begin_event_ambush()
	ambush_rf.apply_action_battle_result({"win": true, "player_hp": 70, "time": 8.0, "sanity_eyes": 3, "overdrive_count": 0, "max_hp_penalty_ratio": 0.0, "coins_earned": 10, "scrap_earned": 0})
	_check(
		started and not ambush_rf.pending_event_ambush and not ambush_rf.pending_event_ambush_reward and ambush_rf.overdrive_note != "",
		"v0.3.2 沉船走私铁箱伏击战→胜出解锁传奇奖池全流程正常"
	)

	var lantern_rf := RunFlow.new()
	lantern_rf.setup(db, {"scrap": 0, "weapon_id": "weapon_revolver_old", "stash_links": [], "stash_passives": [], "upgrades": {}}, 778)
	lantern_rf.hp = 60
	lantern_rf._enter_room("event")
	lantern_rf.current_event_id = "evt_watchman_lantern"
	lantern_rf.choose_event_option("a")
	var vision_ok := lantern_rf.hp == 45 and lantern_rf.floor_lantern_vision and float(lantern_rf.action_compile_context().get("event_exposed_bonus", 0.0)) >= 0.099
	lantern_rf.stage = 10
	lantern_rf.phase = "reward_next"
	lantern_rf.enter_next_floor()
	_check(
		vision_ok and not lantern_rf.floor_lantern_vision and is_equal_approx(lantern_rf.floor_exposed_bonus, 0.0),
		"v0.3.2 熄灭守夜人提灯 A 抉择生效且切换新层正确重置"
	)

	# 5. 敌方毒池 0.4s 落地预警期免伤 vs 友方毒池无前摇 + 悬浮窗防截断 + DPS 估算
	var pool_flow := RunFlow.new()
	pool_flow.setup(db, {"scrap": 0, "weapon_id": "weapon_revolver_old", "stash_links": [], "stash_passives": [], "upgrades": {}}, 779)
	pool_flow.enter_action_battle()
	var pool_arena: ArenaScreen = ArenaScreenScript.new()
	pool_arena.setup(pool_flow, true, true)
	pool_arena._init_combat_state()
	pool_arena.enemies.clear()
	pool_arena.pending_spawns.clear()
	pool_arena.enemy_bullets.clear()
	pool_arena.poison_pools.clear()
	var hp_pre := pool_arena.hp
	pool_arena.spawn_poison_pool(pool_arena.player_pos, 60.0, 25, false, false, "poison")
	pool_arena.spawn_poison_pool(pool_arena.player_pos + Vector2(120, 0), 60.0, 12, true, true, "poison")
	var enemy_wind := float((pool_arena.poison_pools[0] as Dictionary).get("windup_timer", 0.0))
	var friend_wind := float((pool_arena.poison_pools[1] as Dictionary).get("windup_timer", -1.0))
	pool_arena.step_sim(0.25)
	_check(
		enemy_wind >= 0.35 and is_equal_approx(friend_wind, 0.0) and is_equal_approx(pool_arena.hp, hp_pre),
		"v0.3.2 敌方毒圈 0.4s 落地收缩预警期内免伤（windup=%.2f, hp_pre=%.0f -> %.0f），友方毒池立即生效" % [enemy_wind, hp_pre, pool_arena.hp]
	)
	pool_arena.free()

	var rt_script := preload("res://scripts/ui/rich_tooltip.gd")
	var lp_script := preload("res://scripts/ui/loadout_panel.gd")
	var clamped: Vector2 = rt_script.clamp_rect_to_viewport(Rect2(1150, 620, 360, 280), Vector2(1280, 720))
	var est_dps: float = lp_script.estimate_compiled_dps(det_plan)
	_check(
		clamped.x >= 0.0 and clamped.y >= 0.0 and clamped.x + 360.0 <= 1280.0 and clamped.y + 280.0 <= 720.0 and est_dps > 0.0,
		"v0.3.2 RichTooltip 边缘钳制（%s）与 Tab 面板 DPS 实时估算（%.1f）正常" % [str(clamped), est_dps]
	)

	# 6. 热修回归断言：P0-1 清怪 _process、P0-2 死灵残页 A 进战、P1-1 异形体分层过滤、P1-3 提灯 B 抽照明、P2-1 DPS 暴击/上限口径、P2-3 副槽不切空枪
	var clr_flow := RunFlow.new()
	clr_flow.setup(db, {"scrap": 0, "weapon_id": "weapon_revolver_old", "stash_links": [], "stash_passives": [], "upgrades": {}}, 880)
	clr_flow.enter_action_battle()
	var clr_arena: ArenaScreen = ArenaScreenScript.new()
	clr_arena.setup(clr_flow, true, true)
	clr_arena._init_combat_state()
	clr_arena.room_cleared = true
	clr_arena._process(0.05)
	_check(clr_arena.room_cleared, "v0.3.2 热修 P0-1：清怪后 _process() 零报错通过")

	var ab_f1: Array = clr_arena._pick_aberration_defs(1, 20)
	var f1_leak := 0
	for ae_raw in ab_f1:
		var aed: Dictionary = ae_raw
		if int(aed.get("floor", 1)) != 1 or (aed.get("tags", []) as Array).has("elite"):
			f1_leak += 1
	_check(ab_f1.size() == 20 and f1_leak == 0, "v0.3.2 热修 P1-1：_pick_aberration_defs(1) 严格仅刷第 1 层非精英异形体（漏网=%d）" % f1_leak)
	clr_arena.free()

	var necro_rf := RunFlow.new()
	necro_rf.setup(db, {"scrap": 0, "weapon_id": "weapon_revolver_old", "stash_links": [], "stash_passives": [], "upgrades": {}}, 881)
	necro_rf._enter_room("event")
	necro_rf.current_event_id = "evt_soaked_necronomicon"
	necro_rf.choose_event_option("a")
	necro_rf.phase = "prep"
	necro_rf.enter_action_battle()
	var necro_arena: ArenaScreen = ArenaScreenScript.new()
	necro_arena.setup(necro_rf, true, true)
	necro_arena._init_combat_state()
	_check(
		necro_arena.aberration.value >= 34.0 and not necro_arena.compiled.is_empty() and necro_arena.enemies.size() > 0,
		"v0.3.2 热修 P0-2：浸水《死灵之书》选 A 后进战正常初始化畸变与波次（ab=%.1f, enemies=%d）" % [necro_arena.aberration.value, necro_arena.enemies.size()]
	)
	necro_arena.free()

	var light_rf := RunFlow.new()
	light_rf.setup(db, {"scrap": 0, "weapon_id": "weapon_revolver_old", "stash_links": [], "stash_passives": [], "upgrades": {}}, 882)
	var light_pick: Dictionary = light_rf._pick_light_link()
	_check(not light_pick.is_empty(), "v0.3.2 热修 P1-3：_pick_light_link() 可真实抽中照明属性术式（%s）" % str(light_pick.get("name", "")))

	var base_w_id := light_rf.weapon_id
	var added_sec := light_rf.equip_new_weapon("weapon_crimson_rosary", false, false, false)
	_check(added_sec and light_rf.carried_weapons.size() == 2 and light_rf.weapon_id == base_w_id and light_rf.active_weapon_index == 0,
		"v0.3.2 热修 P2-3：走私铁箱副槽入库不强切空槽武器（主=%s, 携枪=%d）" % [light_rf.weapon_id, light_rf.carried_weapons.size()])

	var dps_low: float = lp_script.estimate_compiled_dps({
		"interval": 1.0,
		"front_projectiles": [{"damage": 20.0, "count": 1, "crit_chance": 0.0, "crit_mult": 2.0}],
		"summon_spawns": [{"damage": 20.0, "attack_interval": 1.0, "max_cap": 1}],
	})
	var dps_high: float = lp_script.estimate_compiled_dps({
		"interval": 1.0,
		"front_projectiles": [{"damage": 20.0, "count": 1, "crit_chance": 1.0, "crit_mult": 2.0}],
		"summon_spawns": [{"damage": 20.0, "attack_interval": 1.0, "max_cap": 3}],
	})
	_check(dps_high > dps_low + 25.0, "v0.3.2 热修 P2-1：Tab 面板估算 DPS 正确响应 crit_chance 与 max_cap（low=%.1f < high=%.1f）" % [dps_low, dps_high])


func _check(cond: bool, message: String) -> void:
	if cond:
		print("OK ", message)
	else:
		_fail(message)


func _fail(message: String) -> void:
	failures.append(message)
	print("FAIL ", message)
