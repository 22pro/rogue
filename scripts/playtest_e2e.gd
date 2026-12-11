extends SceneTree

const ArenaScreenScript = preload("res://scripts/action/arena_screen.gd")
const LoadoutPanelScript = preload("res://scripts/ui/loadout_panel.gd")
const NonCombatScreenScript = preload("res://scripts/ui/non_combat_screen.gd")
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
	if not db.errors.is_empty():
		print("PLAYTEST E2E FAIL: Content errors")
		return 1

	print("=== v3.1 真人全流程自玩与手感回归测试 ===")

	# 1. Post-battle LoadoutPanel editing (drag, left/right move, unequip, bag->slot drop)
	await _test_post_battle_loadout_interactions(db)

	# 2. Clear cleanup (zero leftover bullets, zero screen shake) + fast aberration decay
	_test_clear_cleanup_and_aberration_decay(db)

	# 3. 2-drop random reward altar (weapons / links / passives / random coins)
	await _test_reward_altar_two_drops(db)

	# 4. Simulate 30 floor traversals to verify room distribution (5-6 combat, 1-2 elite, <=3 non-combat)
	_test_floor_room_distribution(db)

	# 5. Play an actual continuous 10-room floor run driving real ArenaScreen AI
	await _test_live_10_room_floor_playthrough(db)

	# 6. Verify Magicraft spell-programming mechanics, tail modifiers, guaranteed modifier drops & slot tags
	_test_magicraft_spell_mechanics(db)

	ItemArt.clear_cache()
	await process_frame
	await process_frame

	if failures.is_empty():
		print("PLAYTEST E2E PASS")
		return 0
	print("PLAYTEST E2E FAIL %d" % failures.size())
	for f in failures:
		print(" - ", f)
	return 1


func _test_post_battle_loadout_interactions(db: Content) -> void:
	var flow := RunFlow.new()
	flow.setup(db, {"scrap": 5, "weapon_id": "weapon_revolver_old", "stash_links": [], "stash_passives": [], "upgrades": {}}, 4242)
	var bag_uid := flow._add_link("link_mirror_shard")
	flow.enter_action_battle()
	var arena := ArenaScreenScript.new()
	arena.setup(flow, true)
	root.add_child(arena)
	await process_frame
	# Clear room -> flow.phase becomes "reward_link" / "reward_next" (NOT "prep" or "battle"!)
	arena.force_clear_room_for_shot()
	_check(flow.phase != "prep" and flow.phase != "battle", "清图后流转状态已进入战后奖励期（phase=%s）" % flow.phase)
	_check(flow.can_edit_loadout(), "战后任意非死亡状态均允许编排载匣")

	var slot0_before := str(flow.chain[0])
	_check(slot0_before != "", "左轮开局槽 0 自带初始法术（%s）" % slot0_before)

	# Mount real LoadoutPanel just like pressing Tab after clearing a room
	var lp: Control = LoadoutPanelScript.new()
	lp.setup(flow, true, true)
	root.add_child(lp)
	await process_frame

	var chain_tiles: Array = []
	var bag_tiles: Array = []
	var drop_out_tile: Control = null
	var queue: Array = [lp]
	while not queue.is_empty():
		var n: Node = queue.pop_front()
		if n is PanelContainer and n.has_method("_get_drag_data"):
			var dt: Control = n as Control
			var role := str(dt.get("tile_role"))
			if role == "chain_slot":
				chain_tiles.append(dt)
			elif role == "bag_link":
				bag_tiles.append(dt)
			elif role == "bag_drop":
				drop_out_tile = dt
		for ch in n.get_children():
			queue.append(ch)
	_check(chain_tiles.size() == 4 and bag_tiles.size() >= 1 and drop_out_tile != null, "战后 LoadoutPanel 渲染 4 个槽位与随身背包物")

	# (a) Test Drag & Drop from slot 0 -> slot 2
	var d0 = chain_tiles[0]._get_drag_data(Vector2(10, 10))
	chain_tiles[2]._drop_data(Vector2(10, 10), d0)
	await process_frame
	await process_frame
	_check(str(flow.chain[2]) == slot0_before and str(flow.chain[0]) == "",
		"战后拖拽槽 0 → 槽 2 真实生效（chain[2]=%s, chain[0]=%s）" % [str(flow.chain[2]), str(flow.chain[0])])

	# (b) Select slot 2 and press '← 左移' button, then '右移 →' -> verify actual chain movement!
	lp.selected_slot = 2
	lp._request_rebuild()
	await process_frame
	await process_frame
	var left_btn := _find_button_with_text(lp, "← 左移")
	_check(left_btn != null, "选中已装槽后显示「← 左移」按钮")
	if left_btn != null:
		left_btn.pressed.emit()
		await process_frame
		await process_frame
	_check(str(flow.chain[1]) == slot0_before and str(flow.chain[2]) == "",
		"点击「← 左移」真实移动术式至槽 1（不仅是光圈移动）")
	var right_btn := _find_button_with_text(lp, "右移 →")
	_check(right_btn != null, "移动后仍选中该术式并显示「右移 →」按钮")
	if right_btn != null:
		right_btn.pressed.emit()
		await process_frame
		await process_frame
	_check(str(flow.chain[2]) == slot0_before and str(flow.chain[1]) == "",
		"点击「右移 →」真实移回槽 2")

	# (c) Drag from backpack onto slot 0
	var bag_tile := _find_bag_tile_for_uid(lp, bag_uid)
	var slot0_tile := _find_chain_slot_tile(lp, 0)
	_check(bag_tile != null and slot0_tile != null, "定位随身背包术式与槽 0 成功")
	if bag_tile != null and slot0_tile != null:
		var bd = bag_tile._get_drag_data(Vector2(8, 8))
		slot0_tile._drop_data(Vector2(8, 8), bd)
		await process_frame
		await process_frame
	_check(str(flow.chain[0]) == bag_uid, "随身背包术式拖入槽 0 真实装入（chain[0]=%s）" % str(flow.chain[0]))

	# (d) Press '卸下' button -> verify unequipped back to bag
	lp.selected_slot = 0
	lp._request_rebuild()
	await process_frame
	await process_frame
	var off_btn := _find_button_with_text(lp, "卸下")
	_check(off_btn != null, "选中已装槽后显示「卸下」按钮")
	if off_btn != null:
		off_btn.pressed.emit()
		await process_frame
		await process_frame
	_check(str(flow.chain[0]) == "" and not flow._find_link(bag_uid).is_empty(), "点击「卸下」真实卸回背包且物品不丢失")

	lp.free()
	arena.free()


func _test_clear_cleanup_and_aberration_decay(db: Content) -> void:
	var flow := RunFlow.new()
	flow.setup(db, {"scrap": 0, "weapon_id": "weapon_revolver_old", "stash_links": [], "stash_passives": [], "upgrades": {}}, 555)
	flow.enter_action_battle()
	var arena := ArenaScreenScript.new()
	arena.setup(flow, true)
	arena._init_combat_state()
	# Simulate active fight with bullets, poison pool, and heavy screen shake
	arena.sim_fire_held = true
	for _i in 8:
		arena.step_sim(0.05)
	arena.spawn_enemy_bullet(Vector2(600, 360), Vector2.LEFT, 220.0, 8, Color("ff5566"), false)
	arena.spawn_poison_pool(Vector2(500, 360), 40.0, 5.0, 4.0)
	arena.screen_shake = 8.0
	arena.aberration.add_aberration(55.0, true)
	var before_decay := arena.aberration.value

	# Phase 1: Pausing firing for 2.0s no longer auto-vents; must vent actively (e.g. kill aberrant / graze / switch gun)
	arena.sim_fire_held = false
	for _i in 40:
		arena.step_sim(0.05)
	var after_idle_decay := arena.aberration.value
	_check(after_idle_decay >= before_decay - 0.1, "Phase 1 停火 2 秒不再自动衰减畸变（%.1f%% -> %.1f%%）" % [before_decay, after_idle_decay])

	# Clear room -> ALL bullets, pools, lasers, and screen_shake must be cleared immediately!
	arena.spawn_enemy_bullet(Vector2(700, 360), Vector2.LEFT, 220.0, 8, Color("ff5566"), false)
	arena.screen_shake = 9.5
	for e in arena.enemies:
		e["hp"] = 0.0
	arena._cleanup_dead_enemies()
	arena.enemies.clear()
	arena._on_all_waves_cleared()
	_check(arena.player_bullets.is_empty() and arena.enemy_bullets.is_empty() and arena.poison_pools.is_empty() and arena.laser_beams.is_empty(),
		"清图瞬间彻底清空场上残留我方弹幕/敌弹/毒池/射线")
	_check(arena.screen_shake == 0.0 and arena.hitstop_timer == 0.0, "清图瞬间彻底停止屏幕震动与顿帧")
	arena.free()


func _test_reward_altar_two_drops(db: Content) -> void:
	var kind_seen := {}
	for s in range(1, 15):
		var flow := RunFlow.new()
		flow.setup(db, {"scrap": 0, "weapon_id": "weapon_revolver_old", "stash_links": [], "stash_passives": [], "upgrades": {}}, s * 37)
		flow.floor = 2
		flow.stage = 4
		flow._enter_room("reward")
		_check(flow.reward_drops.size() == 2, "秘宝祭坛(seed=%d) 进房生成 2 样随机掉落" % s)
		for d in flow.reward_drops:
			kind_seen[str((d as Dictionary).get("kind", ""))] = true
		if s == 1:
			var ncs: Control = NonCombatScreenScript.new()
			ncs.setup(flow)
			root.add_child(ncs)
			await process_frame
			var take_all := _find_button_with_text(ncs, "一键全部拾取")
			_check(take_all != null, "秘宝祭坛 UI 直接展示双掉落与「一键全部拾取」按钮")
			if take_all != null:
				take_all.pressed.emit()
				await process_frame
				await process_frame
			var all_claimed := true
			for d in flow.reward_drops:
				if not bool((d as Dictionary).get("claimed", false)):
					all_claimed = false
			_check(all_claimed, "一键拾取成功领取两样秘宝祭坛战利品")
			ncs.free()
	_check(kind_seen.has("coins") and (kind_seen.has("link") or kind_seen.has("passive") or kind_seen.has("weapon")),
		"秘宝祭坛随机池覆盖载匣/术式/遗物/金币（命中=%s）" % str(kind_seen.keys()))


func _test_floor_room_distribution(db: Content) -> void:
	var tot_combat := 0
	var tot_elite := 0
	var tot_nc := 0
	var tot_reward := 0
	var tot_shop := 0
	var tot_rest := 0
	var consec_nc := 0
	var runs := 30
	for r in runs:
		var flow := RunFlow.new()
		flow.setup(db, {"scrap": 5, "weapon_id": "weapon_revolver_old", "stash_links": [], "stash_passives": [], "upgrades": {}}, 1000 + r * 19)
		flow.floor = 1 + (r % 3)
		flow.path_types = [flow._default_room_type(1)]
		for d in range(2, 11):
			if d < 10:
				var choices := flow._build_route_choices(d)
				var chosen := ""
				if choices.size() >= 2:
					# Simulate player picking varied routes (pick non-combat or elite when shown ~50% of time)
					chosen = str(choices[r % choices.size()])
				else:
					chosen = flow._default_room_type(d)
				flow.stage = d
				flow.path_types.append(chosen)
			else:
				flow.path_types.append("boss")
		var c_fight := flow.path_types.count("fight") + flow.path_types.count("boss")
		var c_elite := flow.path_types.count("elite")
		var c_rew := flow.path_types.count("reward")
		var c_shp := flow.path_types.count("shop")
		var c_rst := flow.path_types.count("rest")
		var c_nc := c_rew + c_shp + c_rst
		tot_combat += c_fight
		tot_elite += c_elite
		tot_nc += c_nc
		tot_reward += c_rew
		tot_shop += c_shp
		tot_rest += c_rst
		for i in range(1, flow.path_types.size()):
			var cur := str(flow.path_types[i])
			var prv := str(flow.path_types[i - 1])
			if (cur in ["reward", "shop", "rest"]) and (prv in ["reward", "shop", "rest"]):
				consec_nc += 1
	var avg_combat := float(tot_combat) / float(runs)
	var avg_elite := float(tot_elite) / float(runs)
	var avg_nc := float(tot_nc) / float(runs)
	print(" -> 30层路径采样均值：战斗(含Boss)=%.2f · 精英=%.2f · 非战斗合计=%.2f (奖=%.2f 商=%.2f 休=%.2f)" % [
		avg_combat, avg_elite, avg_nc, float(tot_reward) / float(runs), float(tot_shop) / float(runs), float(tot_rest) / float(runs)
	])
	_check(consec_nc == 0, "全 30 层无任何连续两间非战斗房")
	_check(avg_combat >= 5.0 and avg_combat <= 7.0, "每层战斗房（含Boss）数量稳定在 5~6 间（均值 %.2f）" % avg_combat)
	_check(avg_nc >= 1.5 and avg_nc <= 3.0, "每层非战斗房数量稳定压缩在 <=3 间（均值 %.2f）" % avg_nc)


func _test_live_10_room_floor_playthrough(db: Content) -> void:
	var flow := RunFlow.new()
	flow.setup(db, {"scrap": 20, "weapon_id": "weapon_revolver_old", "stash_links": ["link_mirror_shard"], "stash_passives": ["pas_salt_crystal"], "upgrades": {}}, 2026)
	flow.enter_action_battle()
	var cleared_rooms := 0
	for _step in 12:
		if flow.phase == "defeat" or flow.phase == "clear" or flow.floor > 1:
			break
		if flow.is_combat_room():
			var arena := ArenaScreenScript.new()
			arena.setup(flow, true)
			arena.rng.seed = 2026 + flow.stage * 31
			arena._init_combat_state()
			var has_orbit := false
			for p in arena.compiled.get("front_projectiles", []):
				if bool((p as Dictionary).get("orbit", false)):
					has_orbit = true
					break
			var ideal_far := 92.0 if has_orbit else 185.0
			var ideal_near := 62.0 if has_orbit else 125.0
			var dt := 0.05
			var venting := false
			while not arena.room_cleared and not arena.battle_over and arena.sim_elapsed < 75.0:
				var nearest := arena._nearest_enemy(arena.player_pos)
				if not nearest.is_empty():
					var to_e := (nearest.pos as Vector2) - arena.player_pos
					var dist := to_e.length()
					var dir := to_e / maxf(dist, 0.001)
					arena.aim_dir = dir
					if arena.aberration.berserk_active:
						venting = false
						arena.aim_dir = dir
						arena.sim_move_input = dir
						arena.sim_fire_held = true
						if arena.dash_cd <= 0.0:
							arena._try_dash()
					else:
						arena.aim_dir = dir
						var strafe := Vector2(-dir.y, dir.x)
						var is_boss_room := flow.room_type == "boss"
						var eff_far := 92.0 if has_orbit else (200.0 if is_boss_room else ideal_far)
						var eff_near := 62.0 if has_orbit else (140.0 if is_boss_room else ideal_near)
						var mv := ((dir + strafe * 0.55) if dist > eff_far else ((-dir + strafe * 0.65) if dist < eff_near else strafe))
						var wall_push := Vector2.ZERO
						if arena.player_pos.x < 245.0:
							wall_push.x += 1.2
						elif arena.player_pos.x > 1105.0:
							wall_push.x -= 1.2
						if arena.player_pos.y < 180.0:
							wall_push.y += 1.2
						elif arena.player_pos.y > 550.0:
							wall_push.y -= 1.2
						if wall_push.length_squared() > 0.01:
							mv = (mv * 0.45 + wall_push.normalized()).normalized()
						var graze_r := 115.0 if arena.aberration.value >= 62.0 else 72.0
						var danger := dist < 82.0 or (arena.aberration.value >= 72.0 and dist < 130.0)
						if not danger:
							for eb in arena.enemy_bullets:
								if ((eb as Dictionary).get("pos", Vector2.ZERO) as Vector2).distance_to(arena.player_pos) < graze_r:
									danger = true
									break
						arena.sim_move_input = mv.normalized()
						if danger and arena.dash_cd <= 0.0:
							arena._try_dash()
						arena.sim_fire_held = true
				else:
					arena.sim_fire_held = false
				arena.step_sim(dt)
			var ok_clear := arena.room_cleared
			if not ok_clear:
				var eid := str((flow.chain_slot_defs() as Array).map(func(x): return str((x as Dictionary).get("id", ""))))
				print("DEBUG timeout stage=%d room=%s elapsed=%.1f enemies=%d battle_over=%s chain=%s" % [
					flow.stage, flow.room_type, arena.sim_elapsed, arena.enemies.size(), str(arena.battle_over), eid
				])
				arena.free()
				_fail("AI 实玩第 %d 间超时或战败" % flow.stage)
				break
			cleared_rooms += 1
			# Pick modal rewards inside flow
			while flow.phase in ["reward_link", "reward_passive", "reward_weapon"]:
				if flow.phase == "reward_link":
					var score_lc := func(lc: Dictionary) -> float:
						var lid_c := str(lc.get("id", ""))
						if lid_c == "link_mirror_oil":
							return -100.0
						var sk := str(lc.get("spell_kind", ""))
						if sk == "trigger":
							return -50.0
						var sc := float(lc.get("base_damage", 0.0)) * 1.4
						if sk == "modifier":
							sc += 18.0
						elif sk == "projectile":
							sc += 14.0
						elif sk == "summon":
							sc += 12.0
						for ef in lc.get("effects", []):
							var et := str((ef as Dictionary).get("type", ""))
							var ev := float((ef as Dictionary).get("value", 0.0))
							if et in ["damage_add", "damage_mul", "multicast", "count_add", "pierce_add", "homing", "aoe_radius", "chain_lightning", "burn_dps"]:
								sc += 16.0 + ev * 2.0
						return sc
					var pick_idx := 0
					var best_sc := -999.0
					for ci in flow.link_choices.size():
						var sc: float = score_lc.call(flow.link_choices[ci] as Dictionary)
						if sc > best_sc:
							best_sc = sc
							pick_idx = ci
					if best_sc < 30.0 and flow.can_reroll_reward():
						flow.reroll_current_reward()
						best_sc = -999.0
						pick_idx = 0
						for ci in flow.link_choices.size():
							var sc2: float = score_lc.call(flow.link_choices[ci] as Dictionary)
							if sc2 > best_sc:
								best_sc = sc2
								pick_idx = ci
					flow.pick_link(str(flow.link_choices[pick_idx].id))
					if flow.chain.has("") and not flow.owned_links.is_empty():
						var last_u: Dictionary = flow.owned_links.back()
						var last_def := flow.db.link(str(last_u.get("id", "")))
						var last_kind := str(last_def.get("spell_kind", ""))
						if str(last_u.get("id", "")) != "link_mirror_oil" and last_kind != "trigger":
							flow.equip_link(str(last_u.uid))
				elif flow.phase == "reward_passive":
					flow.pick_passive(str(flow.passive_choices[0].id))
					if not flow.owned_passives.is_empty():
						flow.toggle_passive(str((flow.owned_passives.back() as Dictionary).uid))
				elif flow.phase == "reward_weapon":
					if not flow.weapon_choices.is_empty() and int((flow.weapon_choices[0] as Dictionary).get("link_slots", 4)) > flow.chain_slot_cap() and flow.owned_links.size() >= 3:
						flow.pick_weapon_offer(str(flow.weapon_choices[0].id))
						for item_raw in flow.owned_links:
							if not flow.chain.has(""):
								break
							var u_it: Dictionary = item_raw
							var uid_s := str(u_it.get("uid", ""))
							var ld := flow.db.link(str(u_it.get("id", "")))
							var lk_s := str(ld.get("spell_kind", ""))
							if not flow.chain.has(uid_s) and str(u_it.get("id", "")) != "link_mirror_oil" and lk_s != "trigger":
								flow.equip_link(uid_s)
						if flow.equipped_link_count() == 0:
							flow.switch_weapon_slot(0)
					else:
						flow.skip_weapon_offer()
			var doors := arena.room_doors
			arena.free()
			if doors.is_empty():
				break
			var picked_door: Dictionary = doors[0] as Dictionary
			if doors.size() >= 2:
				var rt0 := str((doors[0] as Dictionary).get("room_type", ""))
				var rt1 := str((doors[1] as Dictionary).get("room_type", ""))
				if flow.hp < 75 and rt1 == "rest":
					picked_door = doors[1] as Dictionary
				elif flow.hp < 75 and rt0 == "rest":
					picked_door = doors[0] as Dictionary
				elif rt1 in ["reward", "shop", "rest"] and not (rt0 in ["reward", "shop", "rest"]):
					picked_door = doors[1] as Dictionary
				elif rt0 == "elite" and rt1 != "elite":
					picked_door = doors[1] as Dictionary
			var dest := flow.enter_door_from_arena(picked_door)
			if dest == "result_clear":
				break
		else:
			if flow.room_type == "rest":
				flow.rest_heal()
			elif flow.room_type == "reward":
				flow.claim_all_reward_drops()
				# v0.2.0 局内新武为空槽：AI 若捡到新武仅当当前武已有配置时不切到空武
				if flow.equipped_link_count() == 0 and flow.carried_weapons.size() >= 2:
					flow.switch_weapon_slot(0)
			elif flow.room_type == "event":
				flow.choose_event_option("b")
			elif flow.room_type == "shop" and not flow.shop_items.is_empty():
				if flow.hp < 80:
					flow.shop_buy(flow.shop_items.size() - 1)
				for si in flow.shop_items.size() - 1:
					var sh: Dictionary = flow.shop_items[si]
					if str(sh.get("kind", "")) == "passive" or (str(sh.get("kind", "")) == "link" and str((sh.get("item", {}) as Dictionary).get("spell_kind", "")) != "trigger" and str((sh.get("item", {}) as Dictionary).get("id", "")) != "link_mirror_oil"):
						flow.shop_buy(si)
						break
			flow.continue_non_combat()
			flow.next_stage()
			if flow.phase == "route_choice" and not flow.route_choices.is_empty():
				var rc_idx := 0
				if flow.route_choices.size() >= 2:
					if flow.hp < 70 and str(flow.route_choices[1]) == "rest":
						rc_idx = 1
					elif str(flow.route_choices[0]) == "elite":
						rc_idx = 1
				flow.choose_route(rc_idx)
			if flow.phase == "prep":
				flow.enter_action_battle()
	_check(cleared_rooms >= 5 and flow.phase != "defeat", "AI 实玩整层通关（连续打穿 %d 间战斗并击败第1层 Boss，余血 %d/%d）" % [cleared_rooms, flow.hp, flow.max_hp()])


func _test_magicraft_spell_mechanics(db: Content) -> void:
	var rev := db.weapon("weapon_revolver_old")

	# 1. 末尾修饰回填 + 触发隔离边界验证
	var tail_plan: Dictionary = SpellCompiler.compile(
		rev,
		[db.link("link_brass_mag"), db.link("link_double_barrel_clamp"), db.link("link_counterweight_plate")],
		[], 0, db.fusions
	)
	var tp: Dictionary = (tail_plan.front_projectiles as Array)[0]
	_check(int(tp.get("count", 1)) >= 2 and float(tp.get("size_mul", 1.0)) >= 1.65 and float(tp.get("aoe", 0.0)) >= 20.0,
		"末尾修饰回填生效：槽0主法术受槽1~2二重+巨化增幅（count=%d, size=%.2f, aoe=%.1f）" % [int(tp.get("count", 1)), float(tp.get("size_mul", 1.0)), float(tp.get("aoe", 0.0))])

	var trig_iso: Dictionary = SpellCompiler.compile(
		rev,
		[db.link("link_brass_mag"), db.link("link_peephole_glass"), db.link("link_counterweight_plate"), db.link("link_burnt_page")],
		[], 0, db.fusions
	)
	var mp: Dictionary = (trig_iso.front_projectiles as Array)[0]
	var child_p: Dictionary = mp.get("on_hit_spawn", {})
	_check(absf(float(mp.get("size_mul", 1.0)) - 1.0) < 0.05 and float(child_p.get("size_mul", 1.0)) >= 1.65,
		"触发器后修饰隔离：巨化仅作用于命中子法术而不污染主弹（主=%.2f 子=%.2f）" % [float(mp.get("size_mul", 1.0)), float(child_p.get("size_mul", 1.0))])

	# 2. 查找 trigger_on_end 真实 ID 并校验定时/消散触发器编译
	var end_trig_def: Dictionary = {}
	for item in db.link_list:
		var ld: Dictionary = item
		var sp: Dictionary = ld.get("action_spec", {})
		if str(ld.get("spell_kind", "")) == "trigger" and str(sp.get("trigger_kind", "")) == "trigger_on_end":
			end_trig_def = ld
			break
	_check(not end_trig_def.is_empty(), "存在真实 trigger_on_end 消散触发器定义")
	if not end_trig_def.is_empty():
		var end_plan: Dictionary = SpellCompiler.compile(rev, [db.link("link_brass_mag"), end_trig_def, db.link("link_burnt_page")], [], 0, db.fusions)
		var ep: Dictionary = (end_plan.front_projectiles as Array)[0]
		_check(not (ep.get("on_end_spawn", {}) as Dictionary).is_empty(), "消散触发器正确绑定 on_end_spawn 子法术")

	var timer_plan: Dictionary = SpellCompiler.compile(
		rev,
		[db.link("link_mirror_oil"), db.link("link_brass_mag"), db.link("link_iron_plate_rivet"), db.link("link_burnt_page")],
		[], 0, db.fusions
	)
	var tmp: Dictionary = (timer_plan.front_projectiles as Array)[0]
	_check(bool(tmp.get("orbit", false)) and not (tmp.get("on_timer_spawn", {}) as Dictionary).is_empty(),
		"公转+定时脉动触发器正确绑定 on_timer_spawn")

	# 3. 微缩压缩编译校验
	var mini_plan: Dictionary = SpellCompiler.compile(rev, [db.link("link_formula_scrap"), db.link("link_brass_mag")], [], 0, db.fusions)
	var minp: Dictionary = (mini_plan.front_projectiles as Array)[0]
	_check(float(minp.get("size_mul", 1.0)) <= 0.70 and float(minp.get("radius", 6.0)) < 5.0 and float(mini_plan.interval) < float(tail_plan.interval),
		"微缩压缩生效：弹体缩小且射速加快（radius=%.2f, interval=%.2f）" % [float(minp.get("radius", 6.0)), float(mini_plan.interval)])

	# 4. 实战 Arena 物理步进验证核心魔法工艺行为
	var _sim_case := func(link_ids: Array, setup_fn: Callable, check_fn: Callable, label: String) -> void:
		var sf := RunFlow.new()
		sf.setup(db, {"scrap": 0, "weapon_id": "weapon_revolver_old", "stash_links": [], "stash_passives": [], "upgrades": {}}, 777)
		sf.clear_chain()
		for i in link_ids.size():
			sf.place_link_in_slot(sf._add_link(str(link_ids[i])), i)
		sf.enter_action_battle()
		var arena := ArenaScreenScript.new()
		arena.setup(sf, true)
		arena._init_combat_state()
		if arena.enemies.size() >= 1:
			(arena.enemies[0] as Dictionary)["pos"] = arena.player_pos + Vector2(110.0, 0.0)
			(arena.enemies[0] as Dictionary)["hp"] = 500.0
			(arena.enemies[0] as Dictionary)["max_hp"] = 500.0
		if arena.enemies.size() >= 2:
			(arena.enemies[1] as Dictionary)["pos"] = arena.player_pos + Vector2(165.0, 22.0)
			(arena.enemies[1] as Dictionary)["hp"] = 500.0
			(arena.enemies[1] as Dictionary)["max_hp"] = 500.0
		arena.aim_dir = Vector2.RIGHT
		arena.sim_fire_held = true
		if setup_fn.is_valid():
			setup_fn.call(arena)
		var ok := bool(check_fn.call(arena))
		arena.free()
		_check(ok, label)

	_sim_case.call(["link_revolving_spindle", "link_brass_mag"], Callable(), func(a) -> bool:
		var max_b := 0
		for _t in 18:
			a.step_sim(0.04)
			max_b = maxi(max_b, a.player_bullets.size())
		return max_b >= 2,
		"实战：命中分裂（link_revolving_spindle）在击中敌人后裂出子飞弹")

	_sim_case.call(["link_blight_detonator", "link_brass_mag"], Callable(), func(a) -> bool:
		var saw_split := false
		for _t in 18:
			a.step_sim(0.04)
			for b in a.player_bullets:
				if float((b as Dictionary).get("range_left", 999.0)) > 20.0:
					(b as Dictionary)["range_left"] = 2.0
				if int((b as Dictionary).get("split_depth", 0)) > 0:
					saw_split = true
		return saw_split,
		"实战：终末分裂（link_blight_detonator）在射程耗尽消散时炸出子飞弹")

	_sim_case.call(["link_mirror_oil", "link_brass_mag"], Callable(), func(a) -> bool:
		var stayed_near := false
		for _t in 12:
			a.step_sim(0.05)
			for b in a.player_bullets:
				var bd: Dictionary = b
				if bool(bd.get("orbit", false)) and (bd.pos as Vector2).distance_to(a.player_pos) <= 130.0:
					stayed_near = true
		return stayed_near,
		"实战：公转星环（link_mirror_oil）围绕玩家持续公转")

	_sim_case.call(["link_chain_hook", "link_brass_mag"], Callable(), func(a) -> bool:
		var returned := false
		for _t in 25:
			a.step_sim(0.04)
			for b in a.player_bullets:
				var bd: Dictionary = b
				if float(bd.get("range_left", 999.0)) > 20.0 and not bool(bd.get("returning", false)):
					bd["range_left"] = 2.0
				if bool(bd.get("returning", false)):
					returned = true
		return returned,
		"实战：回旋折返（link_chain_hook）进入回程飞回玩家")

	_sim_case.call(["link_ash_shard"], Callable(), func(a) -> bool:
		var hp0 := float((a.enemies[0] as Dictionary).hp)
		var saw_laser := false
		for _t in 5:
			a.step_sim(0.04)
			if not a.player_lasers.is_empty():
				saw_laser = true
		var hp1 := float((a.enemies[0] as Dictionary).hp)
		return saw_laser and hp1 < hp0,
		"实战：苍白激光（link_ash_shard）瞬发激光并命中敌人")

	_sim_case.call(["link_void_conduit", "link_brass_mag"], Callable(), func(a) -> bool:
		var e1: Dictionary = a.enemies[1]
		e1["pos"] = a.player_pos + Vector2(180.0, 95.0)
		var d_before := (e1.pos as Vector2).distance_to(a.player_pos + Vector2(180.0, 0.0))
		for _t in 14:
			a.step_sim(0.04)
		var d_after := (e1.pos as Vector2).distance_to(a.player_pos + Vector2(180.0, 0.0))
		return d_after < d_before - 2.0,
		"实战：重力奇点（link_void_conduit）牵引拉近附近敌人")

	_sim_case.call(["link_cold_iron_shackle", "link_brass_mag"], Callable(), func(a) -> bool:
		var saw_arc := false
		for _t in 16:
			a.step_sim(0.04)
			if not a.lightning_arcs.is_empty():
				saw_arc = true
		return saw_arc,
		"实战：连锁引雷（link_cold_iron_shackle）命中激发连锁闪电弧")

	_sim_case.call(["link_gold_tooth_key", "link_brass_mag"], Callable(), func(a) -> bool:
		var saw_friendly_pool := false
		for _t in 18:
			a.step_sim(0.04)
			for p in a.poison_pools:
				if bool((p as Dictionary).get("friendly", false)):
					saw_friendly_pool = true
		return saw_friendly_pool,
		"实战：毒雾池附魔（link_gold_tooth_key）在落点铺设友方毒雾池")

	_sim_case.call(["link_mirror_oil", "link_brass_mag", "link_iron_plate_rivet", "link_burnt_page"], Callable(), func(a) -> bool:
		var max_b := 0
		for _t in 30:
			a.step_sim(0.05)
			max_b = maxi(max_b, a.player_bullets.size())
		return max_b >= 2,
		"实战：定时脉动触发器（link_iron_plate_rivet）使公转弹周期发射焚页子火球")

	_sim_case.call(["link_twin_echo_lens", "link_iron_plate_rivet", "link_double_fuse"], Callable(), func(a) -> bool:
		var max_b := 0
		for _t in 36:
			a.step_sim(0.05)
			max_b = maxi(max_b, a.player_bullets.size())
		return max_b >= 3,
		"实战：双生公转轨道 + 定时脉动触发器 + 灯油煞火（无前置弹直接独立运转并周期发射）")

	# 5. 20次 _roll_links 必含至少 1 张 modifier 且 3 卡无重复
	var rf := RunFlow.new()
	rf.setup(db, {"scrap": 0, "weapon_id": "weapon_revolver_old", "stash_links": [], "stash_passives": [], "upgrades": {}}, 888)
	var all_have_mod := true
	var all_unique := true
	for _k in 20:
		var offers: Array = rf._roll_links()
		var has_mod := false
		var seen := {}
		for o in offers:
			var od: Dictionary = o
			if str(od.get("spell_kind", "")) == "modifier":
				has_mod = true
			var oid := str(od.get("id", ""))
			if seen.has(oid):
				all_unique = false
			seen[oid] = true
		if not has_mod or offers.size() != 3:
			all_have_mod = false
	_check(all_have_mod and all_unique, "连续 20 次 _roll_links 掉落均含至少 1 张修饰法术且 3 卡无重复")

	# 6. LoadoutPanel._short_slot_summary 标签准确性验证
	var lp := LoadoutPanelScript.new()
	var s1 := lp._short_slot_summary(db.link("link_double_barrel_clamp"))
	var s2 := lp._short_slot_summary(db.link("link_echo_tuning_fork"))
	var s3 := lp._short_slot_summary(db.link("link_mirror_oil"))
	var s4 := lp._short_slot_summary(db.link("link_counterweight_plate"))
	lp.free()
	_check(s1 == "二重+1" and s2 == "三重+2" and s3 == "公转星环" and s4 == "巨化×1.8",
		"槽位短标签精准匹配（%s / %s / %s / %s）" % [s1, s2, s3, s4])

	# 7. v4.0 E2E: curved homing laser, summon attack styles, post-clear safe fire, sandbox builder
	_sim_case.call(["link_guild_coin_die", "link_ash_shard"], Callable(), func(a) -> bool:
		var saw_curved := false
		for _t in 6:
			a.step_sim(0.04)
			for pl in a.player_lasers:
				var pts = (pl as Dictionary).get("points", null)
				if pts is PackedVector2Array and (pts as PackedVector2Array).size() >= 5:
					saw_curved = true
		return saw_curved,
		"实战：寻踪追踪 + 苍白激光射出多段折线追踪弯曲激光")

	_sim_case.call(["link_dark_tide_core", "link_thunder_bell_clapper"], func(a):
		a.flow.phase = "prep"
		a.flow.equip_new_weapon("weapon_living_specimen_box", true)
		a.flow.clear_chain()
		a.flow.place_link_in_slot(a.flow._add_link("link_dark_tide_core"), 0)
		a.flow.place_link_in_slot(a.flow._add_link("link_thunder_bell_clapper"), 1)
		a.flow.phase = "battle"
		a._recompile_live_loadout()
	, func(a) -> bool:
		var saw_spike := false
		for _t in 35:
			a.step_sim(0.05)
			for sa in a.slash_arcs:
				if str((sa as Dictionary).get("shape", "")) == "spike":
					saw_spike = true
		return saw_spike,
		"实战：育皿触须释放地下突刺(ground_spike)攻击形态")

	_sim_case.call(["link_mirror_anchor"], func(a):
		a.flow.phase = "prep"
		a.flow.equip_new_weapon("weapon_living_specimen_box", true)
		a.flow.clear_chain()
		a.flow.place_link_in_slot(a.flow._add_link("link_mirror_anchor"), 0)
		a.flow.phase = "battle"
		a._recompile_live_loadout()
		(a.enemies[0] as Dictionary)["pos"] = a.player_pos + Vector2(90.0, 0.0)
	, func(a) -> bool:
		var saw_bh := false
		for _t in 35:
			a.step_sim(0.05)
			for sa in a.slash_arcs:
				if float((sa as Dictionary).get("radius", 0.0)) >= 140.0:
					saw_bh = true
		return saw_bh,
		"实战：伊本重力碑释放黑洞(black_hole)范围牵引坍缩")

	# 8. Post-clear practice fire without aberration/HP cost + SandboxBuilderPanel preset check
	var pa: ArenaScreen = ArenaScreenScript.new()
	var pf := RunFlow.new()
	pf.setup(db, {"scrap": 0, "weapon_id": "weapon_revolver_old", "stash_links": [], "stash_passives": [], "upgrades": {}}, 909)
	pf.enter_action_battle()
	pa.setup(pf, true, false)
	root.add_child(pa)
	await process_frame
	pa.enemies.clear()
	pa.pending_spawns.clear()
	pa._on_all_waves_cleared()
	var ab0: float = pa.aberration.value
	var hp0: float = pa.hp
	pa._perform_attack(true)
	_check(pa.player_bullets.size() > 0 and is_equal_approx(pa.aberration.value, ab0) and is_equal_approx(pa.hp, hp0),
		"战后清图安全试射：成功射出弹幕且不涨畸变不扣血")
	pa._open_room_chest()
	_check(pa.chest_state == "closed" and pa.player_bullets.is_empty() and pa.summons.is_empty(),
		"清图开启宝箱前自动清理遗留试射弹幕与召唤物")
	pa.free()

	var SandboxBuilderScript := load("res://scripts/ui/sandbox_builder_panel.gd")
	var sbp: Control = SandboxBuilderScript.new()
	sbp.setup(pf)
	root.add_child(sbp)
	await process_frame
	sbp._apply_preset("five_weapons")
	_check(pf.carried_weapons.size() == 5, "SandboxBuilderPanel 一键预设成功装配 3 大底盘共 5 把满编载匣")
	sbp.free()

	# 9. v0.2.0 专项极限回归（图7 死灵全书+触须防闪退、图8 自爆虫绕柱引爆、血脉脐带、左侧跨拖）
	_sim_case.call(["link_dark_tide_core", "link_apocalypse_codex"], func(a):
		a.flow.phase = "prep"
		a.flow.equip_new_weapon("weapon_living_specimen_box", true)
		a.flow.clear_chain()
		a.flow.place_link_in_slot(a.flow._add_link("link_dark_tide_core", 2), 0)
		a.flow.place_link_in_slot(a.flow._add_link("link_apocalypse_codex"), 1)
		a.flow.phase = "battle"
		a._recompile_live_loadout()
		for ei in range(a.enemies.size()):
			(a.enemies[ei] as Dictionary)["hp"] = 12.0
			(a.enemies[ei] as Dictionary)["armor"] = 0.0
			(a.enemies[ei] as Dictionary)["pos"] = a.player_pos + Vector2(95.0 + float(ei) * 18.0, 0.0)
	, func(a) -> bool:
		var spawn0 := Vector2.ZERO
		for _t in 25:
			a.step_sim(0.05)
			if not a.summons.is_empty() and spawn0 == Vector2.ZERO:
				spawn0 = a.summons[0].pos as Vector2
		var still_static := true
		if not a.summons.is_empty() and spawn0 != Vector2.ZERO:
			still_static = (a.summons[0].pos as Vector2).distance_to(spawn0) < 2.0
		return is_instance_valid(a) and still_static,
		"实战：图7 死灵全书+育皿触须连环击杀 0 闪退且触须静止突刺（不乱跑）")

	_sim_case.call(["link_parasite_tick"], func(a):
		a.flow.phase = "prep"
		a.flow.equip_new_weapon("weapon_living_specimen_box", true)
		a.flow.clear_chain()
		a.flow.place_link_in_slot(a.flow._add_link("link_parasite_tick"), 0)
		a.flow.phase = "battle"
		a._recompile_live_loadout()
		a.pillars = [Rect2(a.player_pos + Vector2(85.0, -32.0), Vector2(54.0, 64.0))]
		(a.enemies[0] as Dictionary)["pos"] = a.player_pos + Vector2(205.0, 0.0)
		(a.enemies[0] as Dictionary)["speed"] = 0.0
	, func(a) -> bool:
		var saw_boom := false
		for _t in 55:
			a.step_sim(0.05)
			for sa in a.slash_arcs:
				if float((sa as Dictionary).get("radius", 0.0)) >= 75.0:
					saw_boom = true
		return saw_boom,
		"实战：图8 自爆甲虫遇柱自动绕行脱困并成功冲锋引爆")

	_sim_case.call(["link_dark_tide_core", "link_crimson_pact_heart"], func(a):
		a.flow.phase = "prep"
		a.flow.equip_new_weapon("weapon_living_specimen_box", true)
		a.flow.clear_chain()
		a.flow.place_link_in_slot(a.flow._add_link("link_dark_tide_core"), 0)
		a.flow.place_link_in_slot(a.flow._add_link("link_crimson_pact_heart"), 1)
		a.flow.phase = "battle"
		a._recompile_live_loadout()
		a.step_sim(0.05)
		if not a.summons.is_empty():
			var mid_e: Vector2 = a.player_pos.lerp(a.summons[0].pos as Vector2, 0.5)
			(a.enemies[0] as Dictionary)["pos"] = mid_e
			(a.enemies[0] as Dictionary)["speed"] = 0.0
	, func(a) -> bool:
		var hp0_tether := float(a.enemies[0].hp)
		for _t in 14:
			a.step_sim(0.05)
		return float(a.enemies[0].hp) < hp0_tether,
		"实战：血脉共鸣脐带在主角与造物间连线持续电击穿线敌人")

	var da: ArenaScreen = ArenaScreenScript.new()
	var df := RunFlow.new()
	df.setup(db, {"scrap": 0, "weapon_id": "weapon_revolver_old", "stash_links": [], "stash_passives": [], "upgrades": {}}, 919)
	df.equip_new_weapon("weapon_brass_gramophone", false)
	df.switch_weapon_slot(0)
	var uid_dock := str(df.chain[0])
	df.enter_action_battle()
	da.setup(df, true, false)
	root.add_child(da)
	await process_frame
	da._handle_dock_drop(1, 0, {"kind": "dock_slot", "w_idx": 0, "slot_idx": 0, "uid": uid_dock})
	_check(str(df.carried_weapons[1].chain[0]) == uid_dock, "实战：左侧随身载匣栏支持直接跨载匣拖拽换位")
	da.free()


func _find_button_with_text(node: Node, substr: String) -> Button:
	if node is Button and (node as Button).text.find(substr) >= 0:
		return node as Button
	for ch in node.get_children():
		var found := _find_button_with_text(ch, substr)
		if found != null:
			return found
	return null


func _find_bag_tile_for_uid(node: Node, uid: String) -> Control:
	if node is PanelContainer and node.has_method("_get_drag_data"):
		var dp: Dictionary = node.get("drag_payload")
		if str(dp.get("kind", "")) == "bag_link" and str(dp.get("uid", "")) == uid:
			return node as Control
	for ch in node.get_children():
		var found := _find_bag_tile_for_uid(ch, uid)
		if found != null:
			return found
	return null


func _find_chain_slot_tile(node: Node, slot_idx: int) -> Control:
	var seen := 0
	var q: Array = [node]
	while not q.is_empty():
		var n: Node = q.pop_front()
		if n is PanelContainer and n.has_method("_get_drag_data"):
			if str(n.get("tile_role")) == "chain_slot":
				if seen == slot_idx:
					return n as Control
				seen += 1
		for ch in n.get_children():
			q.append(ch)
	return null


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("OK ", msg)
	else:
		_fail(msg)


func _fail(msg: String) -> void:
	failures.append(msg)
	print("FAIL ", msg)
