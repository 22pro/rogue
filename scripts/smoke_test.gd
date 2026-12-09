extends SceneTree

const Kit = preload("res://scripts/ui/ui_kit.gd")

var failures: Array = []


func _init() -> void:
	var code = _run()
	quit(code)


func _run() -> int:
	var db := Content.new()
	db.load_all()
	for err in db.errors:
		_fail(err)
	_check(db.errors.is_empty(), "数据校验通过")
	for icon_path in [
		"res://assets/icons/weapon_old_revolver.png",
		"res://assets/icons/weapon_folding_knife.png",
		"res://assets/icons/weapon_flashlight_baton.png",
		"res://assets/icons/link_brass_magazine.png",
		"res://assets/icons/link_black_tape_roll.png",
		"res://assets/icons/link_copper_pipe.png",
		"res://assets/icons/link_damp_detonator.png",
		"res://assets/icons/link_cracked_lens.png",
		"res://assets/icons/link_coarse_salt_packet.png",
		"res://assets/icons/link_formula_scrap.png",
		"res://assets/icons/link_empty_vial.png",
		"res://assets/icons/link_fishhooks.png",
		"res://assets/icons/link_silver_spoon.png",
		"res://assets/icons/link_burnt_page.png",
		"res://assets/icons/passive_expired_library_card.png",
		"res://assets/icons/passive_cracked_glasses.png",
		"res://assets/icons/passive_dry_ink_bottle.png",
		"res://assets/icons/passive_molar.png",
		"res://assets/icons/passive_cold_amulet.png",
		"res://assets/icons/passive_salt_crystal_vial.png",
		"res://assets/icons/passive_stopped_pocket_watch.png",
		"res://assets/icons/passive_torn_notebook.png",
		"res://assets/icons/passive_polished_silver_ring.png",
		"res://assets/icons/passive_damp_matches.png",
		"res://assets/icons/passive_faded_group_photo.png",
		"res://assets/icons/passive_one_sided_earpiece.png",
		"res://assets/backgrounds/room_battle_01.png",
	]:
		_check(load(icon_path) != null, "能加载 " + icon_path)
	_check_icon_wiring(db)
	_check_shot_math(db)
	_check_fights(db)
	_check_offers(db)
	_check_flow(db)
	if failures.is_empty():
		print("SMOKE PASS")
		return 0
	print("SMOKE FAIL %d" % failures.size())
	for item in failures:
		print(" - ", item)
	return 1


func _check_icon_wiring(db: Content) -> void:
	var bound_weapons := {
		"weapon_revolver_old": "res://assets/icons/weapon_old_revolver.png",
		"weapon_folding_knife": "res://assets/icons/weapon_folding_knife.png",
		"weapon_flashlight_baton": "res://assets/icons/weapon_flashlight_baton.png",
	}
	for id in bound_weapons:
		_check(Content.resolve_icon_path(db.weapon(id)) == bound_weapons[id], "已绑武器图标路径一致：" + id)
	var bound_links := {
		"link_brass_mag": "res://assets/icons/link_brass_magazine.png",
		"link_black_tape": "res://assets/icons/link_black_tape_roll.png",
		"link_copper_pipe": "res://assets/icons/link_copper_pipe.png",
		"link_damp_detonator": "res://assets/icons/link_damp_detonator.png",
		"link_cracked_lens": "res://assets/icons/link_cracked_lens.png",
		"link_salt_packet": "res://assets/icons/link_coarse_salt_packet.png",
		"link_formula_scrap": "res://assets/icons/link_formula_scrap.png",
		"link_empty_vial": "res://assets/icons/link_empty_vial.png",
		"link_fishhooks": "res://assets/icons/link_fishhooks.png",
		"link_silver_spoon": "res://assets/icons/link_silver_spoon.png",
		"link_burnt_page": "res://assets/icons/link_burnt_page.png",
	}
	for id in bound_links:
		_check(Content.resolve_icon_path(db.link(id)) == bound_links[id], "已绑连携图标路径一致：" + id)
	var bound_passives := {
		"pas_stopped_watch": "res://assets/icons/passive_stopped_pocket_watch.png",
		"pas_missing_notes": "res://assets/icons/passive_torn_notebook.png",
		"pas_silver_ring": "res://assets/icons/passive_polished_silver_ring.png",
		"pas_damp_matches": "res://assets/icons/passive_damp_matches.png",
		"pas_faded_photo": "res://assets/icons/passive_faded_group_photo.png",
		"pas_one_earpiece": "res://assets/icons/passive_one_sided_earpiece.png",
		"pas_library_card": "res://assets/icons/passive_expired_library_card.png",
		"pas_cracked_glasses": "res://assets/icons/passive_cracked_glasses.png",
		"pas_dry_ink": "res://assets/icons/passive_dry_ink_bottle.png",
		"pas_molar": "res://assets/icons/passive_molar.png",
		"pas_cold_amulet": "res://assets/icons/passive_cold_amulet.png",
		"pas_salt_crystal": "res://assets/icons/passive_salt_crystal_vial.png",
	}
	for id in bound_passives:
		_check(Content.resolve_icon_path(db.passive(id)) == bound_passives[id], "已绑被动图标路径一致：" + id)
	var chapel := db.link("link_chapel_clasp")
	var chapel_candidates := Content.icon_candidates(chapel)
	_check(chapel_candidates == PackedStringArray(["link_church_copper_button", "church_copper_button"]), "教堂铜扣候选图标名按约定优先")
	var expected_chapel := ""
	for candidate in chapel_candidates:
		var path := "res://assets/icons/" + candidate + ".png"
		if FileAccess.file_exists(path):
			expected_chapel = path
			break
	_check(Content.resolve_icon_path(chapel) == expected_chapel, "教堂铜扣解析与文件存在状态一致")
	var swatch := Kit.link_swatch(chapel, 32)
	_check(swatch != null and swatch is Control, "教堂铜扣缺图或有图均可生成控件")
	if swatch != null:
		swatch.free()


func _check_shot_math(db: Content) -> void:
	var revolver = db.weapon("weapon_revolver_old")
	var brass = db.link("link_brass_mag")
	var chapel = db.link("link_chapel_clasp")
	var burnt = db.link("link_burnt_page")
	var tape = db.link("link_black_tape")
	var formula = db.link("link_formula_scrap")
	var lens = db.link("link_cracked_lens")
	var hooks = db.link("link_fishhooks")
	var left = CombatSim.build_shot(revolver, [brass, chapel], [], 0, [], {}, db.fusions)
	var right = CombatSim.build_shot(revolver, [chapel, brass], [], 0, [], {}, db.fusions)
	_check(left.shown_damage == 18 and right.shown_damage == 18, "先加后乘，左右顺序不改变乘积，结果 18")
	var both = CombatSim.build_shot(revolver, [brass, chapel, burnt], [], 0, [], {}, db.fusions)
	_check(both.shown_damage == 23, "加法之后连乘得到 23")
	var ivl_a = CombatSim.build_shot(revolver, [formula, tape], [], 0, [], {}, db.fusions)
	var ivl_b = CombatSim.build_shot(revolver, [tape, formula], [], 0, [], {}, db.fusions)
	_check(is_equal_approx(ivl_a.interval, 1.012) and is_equal_approx(ivl_b.interval, ivl_a.interval), "间隔也是先加后乘")
	var watch = CombatSim.build_shot(revolver, [], [db.passive("pas_stopped_watch")], 0, [], {}, db.fusions)
	_check(is_equal_approx(watch.interval, 1.14), "怀表在被动阶段乘间隔")
	var lenses: Array = []
	for _i in 8:
		lenses.append(lens)
	var capped = CombatSim.build_shot(revolver, lenses, [], 0, [], {}, db.fusions)
	_check(is_equal_approx(capped.crit, 0.75), "暴击率上限 0.75")
	var many_hooks: Array = []
	for _i in 5:
		many_hooks.append(hooks)
	var multi = CombatSim.build_shot(revolver, many_hooks, [], 0, [], {}, db.fusions)
	_check(multi.multicast == 3, "连射最多 3")
	var fast = revolver.duplicate(true)
	fast.attack_interval = 0.4
	var floored = CombatSim.build_shot(fast, [formula, formula], [], 0, [], {}, db.fusions)
	_check(is_equal_approx(floored.interval, 0.35), "间隔下限 0.35 秒")
	var baton = db.weapon("weapon_flashlight_baton")
	var salted = CombatSim.build_shot(baton, [db.link("link_salt_packet")], [], 0, [], {}, db.fusions)
	_check(is_equal_approx(salted.delay, 0.2), "闪光加盐会推迟对方")
	var vial = CombatSim.build_shot(revolver, [db.link("link_empty_vial"), db.link("link_salt_packet"), chapel], [], 0, [], {}, db.fusions)
	_check(vial.shown_damage == 16, "瓶子加盐的伤害进加法，再乘铜扣")
	var dot = CombatSim.build_shot(revolver, [db.link("link_copper_pipe"), db.link("link_damp_detonator")], [db.passive("pas_damp_matches")], 0, [], {}, db.fusions)
	_check(is_equal_approx(dot.dot_dps, 4.0) and is_equal_approx(dot.dot_duration, 4.0), "雷管、火柴和铜管叠加持续伤害")
	var crystal = CombatSim.build_shot(revolver, [], [db.passive("pas_salt_crystal"), db.passive("pas_cracked_glasses"), db.passive("pas_dry_ink")], 0, ["eldritch"], {}, db.fusions)
	_check(crystal.shown_damage == CombatSim.floor_damage((12.0 + 2.0) * 1.1 * 1.1), "被动先加后乘，诡异再乘盐晶")


func _check_fights(db: Content) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var revolver = db.weapon("weapon_revolver_old").duplicate(true)
	revolver.crit_chance = 0
	var mold = db.enemy("enemy_mold_guest")
	var stage1 = CombatSim.resolve(revolver, [], [], 0, mold, 100, 100, rng, db.fusions)
	_check(stage1.win and stage1.reason == "kill" and stage1.player_hp == 88, "空装旧左轮稳定打下第一关，生命剩 88")
	var same = _blank_enemy("同刻", 100, 5, 1.0, 0)
	var weapon = _blank_weapon("试枪", 5, 1.0, 0.0)
	var tied = CombatSim.resolve(weapon, [], [], 0, same, 100, 100, rng, [])
	_check(tied.events[0].kind == "player" and tied.events[0].t_ms == 1000, "同刻玩家先开火")
	_check(tied.events[1].kind == "enemy" and tied.events[1].t_ms == 1000, "同一时刻敌人排在玩家后面")
	var fragile = _blank_enemy("脆", 10, 100, 1.0, 0)
	var heavy = _blank_weapon("重", 100, 1.0, 0.0)
	var burst = CombatSim.resolve(heavy, [], [], 0, fragile, 100, 100, rng, [])
	_check(burst.win and burst.player_hp == 100 and _count_kind(burst.events, "enemy") == 0, "同刻击杀后敌人来不及还手")
	var armored = _blank_enemy("甲", 100, 0, 5.0, 8)
	var shot = _blank_weapon("旧左轮", 12, 5.0, 0.0)
	var armor_hit = CombatSim.resolve(shot, [], [], 0, armored, 100, 100, rng, [])
	var first_player = _first_kind(armor_hit.events, "player")
	_check(first_player.enemy_armor == 0 and first_player.enemy_hp == 96, "先扣护甲再扣生命")
	var ring = [db.passive("pas_silver_ring")]
	var poke = _blank_enemy("刺", 50, 6, 1.0, 0)
	var slow_gun = _blank_weapon("慢", 0, 10.0, 0.0)
	var guarded = CombatSim.resolve(slow_gun, [], ring, 0, poke, 100, 100, rng, [])
	var first_enemy = _first_kind(guarded.events, "enemy")
	_check(first_enemy.player_armor == 2 and first_enemy.player_hp == 100, "银戒开局护甲先挡伤害")
	var chunk = _blank_enemy("重击", 80, 40, 1.0, 0)
	var amulet = CombatSim.resolve(slow_gun, [], [db.passive("pas_cold_amulet")], 0, chunk, 100, 100, rng, [])
	var capped = _first_kind(amulet.events, "enemy")
	_check(capped.amount == 25 and capped.player_hp == 75, "冷护身符把单次伤害压到生命上限的四分之一")
	var tooth_enemy = _blank_enemy("牙", 8, 0, 5.0, 0)
	var tooth_gun = _blank_weapon("枪", 10, 1.0, 0.0)
	var tooth = CombatSim.resolve(tooth_gun, [], [db.passive("pas_molar")], 0, tooth_enemy, 80, 100, rng, [])
	_check(tooth.win and tooth.player_hp == 85, "臼齿击杀后回复 5 点生命，不超过上限")
	var full_tooth = CombatSim.resolve(tooth_gun, [], [db.passive("pas_molar")], 0, tooth_enemy, 100, 100, rng, [])
	_check(full_tooth.win and full_tooth.player_hp == 100, "臼齿在满血时不会把生命加上限")
	var ear_enemy = _blank_enemy("听", 99999, 3, 1.0, 0)
	var ear_gun = _blank_weapon("慢枪", 1, 2.0, 0.0)
	var ear = CombatSim.resolve(ear_gun, [], [db.passive("pas_one_earpiece")], 0, ear_enemy, 99999, 99999, rng, [])
	var ear_times: Array = []
	for event in ear.events:
		if str(event.kind) == "player":
			ear_times.append(int(event.t_ms))
	_check(ear_times.size() >= 3 and ear_times[0] == 1850 and ear_times[1] == 3550 and ear_times[2] == 5550, "单边听筒受伤后，已经排好的下一次攻击也提前（%s）" % str(ear_times.slice(0, 3)))
	var idle_enemy = _blank_enemy("磨", 50, 0, 1.0, 0)
	var idle_weapon = _blank_weapon("空", 0, 1.0, 0.0)
	var timeout = CombatSim.resolve(idle_weapon, [], [], 0, idle_enemy, 50, 50, rng, [])
	_check(not timeout.win and timeout.reason == "timeout" and is_equal_approx(timeout.time, 60.0), "60 秒超时判负")
	var patient = _blank_enemy("等", 99999, 0, 2.0, 0)
	var lamp = db.weapon("weapon_flashlight_baton").duplicate(true)
	lamp.crit_chance = 0
	lamp.attack_interval = 1.0
	var delayed = CombatSim.resolve(lamp, [db.link("link_salt_packet")], [], 0, patient, 100, 100, rng, db.fusions)
	var enemy_time = _first_kind(delayed.events, "enemy").t_ms
	_check(enemy_time == 2400, "每发命中把对方下次行动推迟 0.2 秒")
	var dot_enemy = _blank_enemy("燃", 99999, 0, 30.0, 0)
	var dot_weapon = _blank_weapon("慢枪", 1, 10.0, 0.0)
	var dotted = CombatSim.resolve(
		dot_weapon,
		[db.link("link_copper_pipe"), db.link("link_damp_detonator")],
		[db.passive("pas_damp_matches")],
		0,
		dot_enemy,
		100,
		100,
		rng,
		db.fusions
	)
	var dots = _events_before(dotted.events, "dot", 16000)
	_check(dots.size() == 4 and dots[0].amount == 4, "持续伤害每秒 4 点，铜管把它延长到 4 秒")
	var bow_enemy = _blank_enemy("礼", 500, 0, 9.0, 0)
	bow_enemy.scripts = [{"every_sec": 5.0, "action": "debuff_player_damage_mul", "value": 0.7, "hits": 2}]
	var bow_weapon = _blank_weapon("枪", 10, 1.2, 0.0)
	var bowed = CombatSim.resolve(bow_weapon, [], [], 0, bow_enemy, 100, 100, rng, [])
	var shots = _events_before(bowed.events, "player", 9000)
	_check(shots.size() >= 7 and shots[3].amount == 10 and shots[4].amount == 7 and shots[5].amount == 7 and shots[6].amount == 10, "鞠躬压低接下来两次攻击")
	var elite = db.enemy("elite_white_glove")
	var strong_links = [
		db.link("link_brass_mag"),
		db.link("link_chapel_clasp"),
		db.link("link_burnt_page"),
		db.link("link_fishhooks"),
	]
	var strong_passives = [
		db.passive("pas_dry_ink"),
		db.passive("pas_salt_crystal"),
		db.passive("pas_cracked_glasses"),
		db.passive("pas_silver_ring"),
	]
	var elite_fight = CombatSim.resolve(revolver, strong_links, strong_passives, 0, elite, 100, 100, rng, db.fusions)
	_check(elite_fight.win and elite_fight.player_hp > 0, "成型配装能打下提亮图对应的精英")


func _check_offers(db: Content) -> void:
	var weights = db.weight_row(2)
	_check(int(weights.common) == 70 and int(weights.rare) == 28 and int(weights.epic) == 2, "第 2 关权重按口径表，不是平均插值")
	var biased = db.weights_for(1, [db.passive("pas_library_card")])
	_check(biased.common == 75 and biased.rare == 25 and biased.epic == 0, "借书证把 5 点权重从普通挪到稀有")
	var fake := FakeRng.new()
	fake.ints = [1, 81, 100]
	var rolled = [
		db.roll_rarity(db.weight_row(1), fake),
		db.roll_rarity(db.weight_row(1), fake),
		db.roll_rarity(db.weight_row(1), fake),
	]
	_check(rolled == ["common", "rare", "rare"], "权重掷骰落在普通和稀有")
	var offer_rng := RandomNumberGenerator.new()
	offer_rng.seed = 7
	for _i in 30:
		var offer = db.roll_offer(db.link_list, db.weight_row(1), offer_rng, 3)
		var seen := {}
		_check(offer.size() == 3, "三选一有三张")
		for card in offer:
			_check(not seen.has(card.id), "同一屏不重复")
			_check(card.rarity != "epic", "第 1 关权重没有史诗")
			seen[card.id] = true
	var again_a = db.roll_offer([db.link("link_brass_mag")], {"common": 1, "rare": 0, "epic": 0}, offer_rng, 1)
	var again_b = db.roll_offer([db.link("link_brass_mag")], {"common": 1, "rare": 0, "epic": 0}, offer_rng, 1)
	_check(again_a[0].id == again_b[0].id, "跨场可以再抽到同一件")


func _check_flow(db: Content) -> void:
	var meta = {
		"scrap": 2,
		"weapon_id": "weapon_revolver_old",
		"stash_links": [],
		"stash_passives": [],
		"upgrade_hp": false,
		"upgrade_damage": false,
	}
	var flow := RunFlow.new()
	flow.setup(db, meta, 3)
	_check(flow.weapon_id == "weapon_revolver_old" and flow.hp == 100 and flow.stage == 1, "开局默认旧左轮，生命 100")
	_check(flow.confirm_prep(), "可以确认布置")
	_check(flow.phase == "reward_link" and flow.scrap_notice == 1 and int(meta.scrap) == 3, "第一关胜利残屑 +1")
	_check(meta.stash_links.is_empty(), "局内奖励不写进仓库存货")
	var ids := {}
	for card in flow.link_choices:
		ids[card.id] = true
	_check(flow.link_choices.size() == 3 and ids.size() == 3, "连携三选一")
	_check(flow.pick_link(flow.link_choices[0].id), "必须能选取连携")
	_check(flow.phase == "reward_passive" and flow.passive_choices.size() == 3, "随后被动三选一")
	_check(flow.pick_passive(flow.passive_choices[0].id), "必须能选取被动")
	flow.next_stage()
	_check(flow.stage == 2 and flow.phase == "prep", "下一关进入第 2 关")
	flow.stage = 5
	flow.phase = "prep"
	flow.chain.clear()
	flow.owned_links.clear()
	flow.equipped_passives.clear()
	flow.owned_passives.clear()
	for id in ["link_brass_mag", "link_chapel_clasp", "link_burnt_page", "link_fishhooks"]:
		flow.equip_link(flow._add_link(id))
	for id in ["pas_dry_ink", "pas_salt_crystal", "pas_cracked_glasses", "pas_silver_ring"]:
		flow._try_equip_passive(flow._add_passive(id))
	flow.hp = flow.max_hp()
	var before = int(meta.scrap)
	_check(flow.confirm_prep() and flow.last_result.win and flow.scrap_notice == 3, "精英胜利")
	_check(int(meta.scrap) == before + 3, "精英残屑 +3")
	flow.pick_link(flow.link_choices[0].id)
	flow.pick_passive(flow.passive_choices[0].id)
	flow.next_stage()
	_check(flow.phase == "clear", "第五关之后本层结束")
	_check(flow.floor == 1 and flow.can_enter_next_floor(), "第一层结束后可以进入第二层骨架")
	_check(db.floor_stage_count(2) == 10 and bool(db.room(10, 2).get("boss", false)), "第二层骨架 10 间，第 10 间为当层 Boss")
	_check(flow.enter_next_floor() and flow.floor == 2 and flow.stage == 1 and flow.phase == "prep", "进入第二层从第 1 间开始")
	var floor2_steps = 0
	var floor2_labels_ok = true
	var route_offers = 0
	var route_violations = 0
	for index in 10:
		if flow.phase == "route_choice":
			route_offers += 1
			var offered = flow.route_choices.duplicate()
			if offered.size() != 2 or str(offered[0]) == str(offered[1]):
				route_violations += 1
			if flow.stage + 1 <= 2 and (offered.has("elite") or offered.has("rest") or offered.has("shop")):
				route_violations += 1
			if flow.path_types.count("elite") >= 1 and offered.has("elite"):
				route_violations += 1
			if not flow.path_types.is_empty() and str(flow.path_types[-1]) == "rest" and offered.has("rest"):
				route_violations += 1
			flow.choose_route(0)
		if flow.stage_label() != "第 2 层 · 第 %d 间" % (index + 1):
			floor2_labels_ok = false
		if flow.phase == "non_combat":
			floor2_steps += 1
			flow.continue_non_combat()
			flow.next_stage()
			if flow.phase == "clear":
				break
			continue
		flow.hp = flow.max_hp()
		while flow.over_link_cap() and not flow.owned_links.is_empty():
			flow.discard_link(str(flow.owned_links[0].uid))
		while flow.over_passive_cap() and not flow.owned_passives.is_empty():
			flow.discard_passive(str(flow.owned_passives[0].uid))
		if not flow.confirm_prep():
			break
		floor2_steps += 1
		if not bool(flow.last_result.win):
			flow.phase = "reward_link"
			flow.link_choices = flow._roll_links()
		flow.pick_link(flow.link_choices[0].id)
		flow.pick_passive(flow.passive_choices[0].id)
		flow.next_stage()
		if flow.phase == "clear":
			break
	_check(floor2_steps == 10 and flow.stage == 10 and flow.phase == "clear" and floor2_labels_ok, "第二层骨架流程能从第 1 间走到第 10 间 Boss 并结束本层（走了 %d 间）" % floor2_steps)
	_check(route_offers > 0 and route_violations == 0, "第二层选路每次给两个不同房型，且符合第 1–2 步、精英次数、连续休息的约束（选路 %d 次，违规 %d 次）" % [route_offers, route_violations])
	var linear := RunFlow.new()
	linear.setup(db, {"scrap": 0}, 3)
	linear.confirm_prep()
	linear.pick_link(linear.link_choices[0].id)
	linear.pick_passive(linear.passive_choices[0].id)
	linear.next_stage()
	_check(linear.floor == 1 and linear.stage == 2 and linear.phase == "prep", "第一层仍是线性推进，不出现选路")
	_check(flow.floor == 2 and flow.can_enter_next_floor(), "第二层结束后可以进入第三层")
	_check(db.floor_stage_count(3) == 10 and bool(db.room(10, 3).get("boss", false)), "第三层有 10 间，第 10 间是 Boss")
	_check(flow.enter_next_floor() and flow.floor == 3 and flow.stage == 1 and flow.phase == "prep", "进入第三层从第 1 间开始")
	var floor3_steps = 0
	var floor3_labels_ok = true
	var floor3_route_offers = 0
	var floor3_route_violations = 0
	var floor3_saw_boss = false
	for index in 10:
		if flow.phase == "route_choice":
			floor3_route_offers += 1
			var offered3 = flow.route_choices.duplicate()
			if offered3.size() != 2 or str(offered3[0]) == str(offered3[1]):
				floor3_route_violations += 1
			if flow.stage + 1 <= 2 and (offered3.has("elite") or offered3.has("rest") or offered3.has("shop")):
				floor3_route_violations += 1
			if flow.path_types.count("elite") >= 1 and offered3.has("elite"):
				floor3_route_violations += 1
			if not flow.path_types.is_empty() and str(flow.path_types[-1]) == "rest" and offered3.has("rest"):
				floor3_route_violations += 1
			flow.choose_route(0)
		if flow.stage_label() != "第 3 层 · 第 %d 间" % (index + 1):
			floor3_labels_ok = false
		if flow.room_type == "boss" or bool(flow.current_room().get("boss", false)):
			floor3_saw_boss = true
		if flow.phase == "non_combat":
			floor3_steps += 1
			flow.continue_non_combat()
			flow.next_stage()
			if flow.phase == "clear":
				break
			continue
		flow.hp = flow.max_hp()
		while flow.over_link_cap() and not flow.owned_links.is_empty():
			flow.discard_link(str(flow.owned_links[0].uid))
		while flow.over_passive_cap() and not flow.owned_passives.is_empty():
			flow.discard_passive(str(flow.owned_passives[0].uid))
		if not flow.confirm_prep():
			break
		floor3_steps += 1
		if not bool(flow.last_result.win):
			flow.phase = "reward_link"
			flow.link_choices = flow._roll_links()
		flow.pick_link(flow.link_choices[0].id)
		flow.pick_passive(flow.passive_choices[0].id)
		flow.next_stage()
		if flow.phase == "clear":
			break
	_check(floor3_steps == 10 and flow.stage == 10 and flow.phase == "clear" and floor3_labels_ok and floor3_saw_boss, "第三层流程能按选路从第 1 间走到第 10 间 Boss 并结束本层（走了 %d 间）" % floor3_steps)
	_check(floor3_route_offers > 0 and floor3_route_violations == 0, "第三层选路每次给两个不同房型，且符合第 1–2 步、精英次数、连续休息的约束（选路 %d 次，违规 %d 次）" % [floor3_route_offers, floor3_route_violations])


func _blank_weapon(title: String, damage: int, interval: float, crit: float) -> Dictionary:
	return {
		"id": "test",
		"name": title,
		"base_damage": damage,
		"attack_interval": interval,
		"crit_chance": crit,
		"innate_tags": [],
	}


func _blank_enemy(title: String, hp: int, damage: int, interval: float, armor: int) -> Dictionary:
	return {
		"id": "test",
		"name": title,
		"hp": hp,
		"damage": damage,
		"attack_interval": interval,
		"armor": armor,
		"tags": [],
		"scripts": [],
	}


func _count_kind(events: Array, kind: String) -> int:
	var count = 0
	for event in events:
		if str(event.kind) == kind:
			count += 1
	return count


func _first_kind(events: Array, kind: String) -> Dictionary:
	for event in events:
		if str(event.kind) == kind:
			return event
	return {}


func _events_before(events: Array, kind: String, t_ms: int) -> Array:
	var out: Array = []
	for event in events:
		if str(event.kind) == kind and int(event.t_ms) < t_ms:
			out.append(event)
	return out


func _check(cond: bool, message: String) -> void:
	if cond:
		print("OK ", message)
	else:
		_fail(message)


func _fail(message: String) -> void:
	failures.append(message)
	print("FAIL ", message)


class FakeRng:
	extends RefCounted
	var ints: Array = []
	var index := 0

	func randi_range(_a: int, _b: int) -> int:
		var value = int(ints[index])
		index += 1
		return value
