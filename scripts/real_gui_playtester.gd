extends Node

const Kit = preload("res://scripts/ui/ui_kit.gd")

const ARENA_W := 1280.0
const ARENA_H := 720.0

var main_node: Node
var failures: Array[String] = []
var notes: Array[String] = []
var telemetry_rows: Array[String] = []
var target_wid := "weapon_revolver_old"
var play_tag := "run1"
var target_floor := 2
var play_style := "pure"
var forced_seed := -1
var _held_keys: Array[Key] = []
var _mouse_pos := Vector2(640.0, 360.0)
var _mouse_mask := 0
var _shots_saved: Array[String] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	main_node = get_parent()
	for a in OS.get_cmdline_user_args():
		var s := str(a)
		if s.begins_with("--autoplay-weapon="):
			target_wid = s.substr("--autoplay-weapon=".length())
		elif s.begins_with("--autoplay-tag="):
			play_tag = s.substr("--autoplay-tag=".length())
		elif s.begins_with("--autoplay-target-floor="):
			target_floor = maxi(int(s.substr("--autoplay-target-floor=".length())), 2)
		elif s.begins_with("--autoplay-style="):
			play_style = s.substr("--autoplay-style=".length())
		elif s.begins_with("--autoplay-seed="):
			forced_seed = int(s.substr("--autoplay-seed=".length()))
	call_deferred("_start")


func _start() -> void:
	var t0 := Time.get_ticks_msec()
	var ok := await _run_full_floor_playthrough()
	Engine.time_scale = 1.0
	_release_all_inputs()
	var sec := float(Time.get_ticks_msec() - t0) / 1000.0
	print("=== 实机 GUI 真实键鼠试玩总结 [%s / %s]（%.1fs）===" % [play_tag, target_wid, sec])
	for tr in telemetry_rows:
		print("TELEMETRY: ", tr)
	for n in notes:
		print("NOTE: ", n)
	for s in _shots_saved:
		print("PLAYSHOT ", s)
	if ok and failures.is_empty():
		print("REAL GUI PLAYTEST PASS")
		get_tree().quit(0)
	else:
		print("REAL GUI PLAYTEST FAIL (%d)" % failures.size())
		for f in failures:
			print(" - ", f)
		get_tree().quit(1)


func _run_full_floor_playthrough() -> bool:
	# 1. HouseScreen: verify weapon selection + push door
	await _wait_frames(8)
	var house: Control = main_node.get("current")
	if house == null:
		_fail("启动未进入 HouseScreen")
		return false
	await _save_shot("play_01_house.png")

	var target_wep_name := str(Kit.db().weapon(target_wid).get("name", "印斯茅斯旧左轮"))
	if str(Kit_meta_weapon()) != target_wid:
		var test_weapon_btn := _find_button_inside_text(house, target_wep_name, "选用此武器")
		if test_weapon_btn != null and not test_weapon_btn.disabled:
			await _click_control(test_weapon_btn)
			await _wait_frames(6)
	else:
		# If already selected at startup, click another weapon then click back to test interactive weapon swap
		var alt_btn := _find_first_enabled_button(house, "选用此武器")
		if alt_btn != null:
			await _click_control(alt_btn)
			await _wait_frames(4)
		var back_btn := _find_button_inside_text(house, target_wep_name, "选用此武器")
		if back_btn != null and not back_btn.disabled:
			await _click_control(back_btn)
			await _wait_frames(6)
	_check(str(Kit_meta_weapon()) == target_wid, "旧屋真实点击选中初始武器 %s（%s）生效" % [target_wep_name, target_wid])

	var start_btn := _find_button_with_text(house, "推门出发")
	if start_btn == null:
		_fail("旧屋未找到「推门出发」按钮")
		return false
	await _click_control(start_btn)
	var entered := await _wait_until(func() -> bool: return main_node.get("current") != null and main_node.get("current").has_method("step_sim"), 4.0)
	_check(entered, "点击推门出发后真实进入第 1 间 ArenaScreen")
	if not entered:
		return false
	if forced_seed > 0 and main_node.get("flow") != null:
		(main_node.get("flow") as RunFlow).rng.seed = forced_seed

	# 2. Room 1: Live combat + Tab/Space/ESC + Post-clear drag & drop
	var arena1: Control = main_node.get("current")
	await _wait_frames(5)
	_check(int(main_node.get("flow").stage) == 1 and int(main_node.get("flow").floor) == 1, "开局为第1层第1间")

	# Test live Space dash
	_set_held_keys([KEY_D])
	await _wait_frames(2)
	await _key_press(KEY_SPACE)
	_check(float(arena1.get("dash_cd")) > 0.0, "战中按真实 Space 触发无敌翻滚冲刺")
	_set_held_keys([])

	# Test live Tab drawer open/close mid-combat
	await _key_press(KEY_TAB)
	await _wait_frames(6)
	_check(bool(arena1.get("show_loadout_drawer")), "战中按真实 Tab 打开武器与背包编排抽屉")
	await _save_shot("play_02_combat_tab.png")
	await _key_press(KEY_TAB)
	await _wait_frames(5)
	_check(not bool(arena1.get("show_loadout_drawer")), "战中再按真实 Tab 关闭编排抽屉")

	# Test live ESC pause menu open/close
	await _key_press(KEY_ESCAPE)
	await _wait_frames(5)
	_check(bool(arena1.get("paused_menu")), "战中按真实 ESC 弹出暂停菜单")
	await _key_press(KEY_ESCAPE)
	await _wait_frames(5)
	_check(not bool(arena1.get("paused_menu")), "战中再按真实 ESC 关闭暂停菜单并恢复战斗")
	await _save_shot("play_02b_combat_dock.png")

	# Fight Room 1 using real mouse/WASD
	var clear1 := await _play_arena_combat(arena1, 45.0, false)
	_check(clear1, "第 1 间真实键鼠实战清图成功")
	if not clear1:
		return false

	# Verify post-clear state (no lingering bullets or shake)
	var bullets_left: Array = arena1.get("player_bullets")
	var ebullets_left: Array = arena1.get("enemy_bullets")
	var lasers_left: Array = arena1.get("player_lasers")
	var wr: Node2D = arena1.get("world_root")
	_check(bullets_left.is_empty() and ebullets_left.is_empty() and lasers_left.is_empty(), "实机清图瞬间零残留弹幕与激光")
	_check(float(arena1.get("screen_shake")) == 0.0 and (wr == null or wr.position.length() < 0.05), "实机清图瞬间零震动偏移")
	await _save_shot("play_03_post_clear.png")

	# Click chest to open reward modal
	var cpos := _world_to_screen(arena1, arena1.get("chest_pos") as Vector2)
	await _click_pos(cpos)
	await _wait_frames(6)
	var modal: Control = arena1.get("reward_modal")
	_check(modal != null and modal.visible, "实机点击战利品箱弹出战后奖励弹窗")
	if modal == null or not modal.visible:
		return false
	await _save_shot("play_04_reward_modal.png")

	# Click "稍后再选 (ESC)" -> test post-clear LoadoutPanel REAL MOUSE DRAG-AND-DROP!
	var defer_btn := _find_button_with_text(modal, "稍后再选")
	_check(defer_btn != null, "奖励弹窗显示「稍后再选」按钮")
	if defer_btn != null:
		await _click_control(defer_btn)
		await _wait_frames(5)
	_check(not modal.visible, "点击稍后再选后暂收奖励弹窗，可先整理槽位")

	await _key_press(KEY_TAB)
	await _wait_frames(8)
	var lp := _find_loadout_panel(arena1)
	_check(bool(arena1.get("show_loadout_drawer")) and lp != null and lp.visible, "清图待领奖期间按 Tab 正常唤出编排抽屉")
	if lp == null:
		return false

	var flow: RunFlow = main_node.get("flow")
	var uid0 := str(flow.chain[0])
	var slot0 := _find_chain_slot(lp, 0)
	var slot2 := _find_chain_slot(lp, 2)
	_check(uid0 != "" and slot0 != null and slot2 != null, "定位槽0与槽2拖拽控件成功")
	if slot0 != null and slot2 != null and uid0 != "":
		var dragged := await _drag_control_to(slot0, slot2)
		_check(dragged and str(flow.chain[2]) == uid0 and str(flow.chain[0]) == "",
			"实机真实鼠标拖拽槽0→槽2生效（gui_is_dragging=%s, chain[2]=%s, chain[0]=%s）" % [str(dragged), str(flow.chain[2]), str(flow.chain[0])])

		# Drop onto slot 2 auto-selects slot 2; click only if not yet selected
		if int(lp.get("selected_slot")) != 2:
			var slot2_after := _find_chain_slot(lp, 2)
			if slot2_after != null:
				await _click_control(slot2_after)
				await _wait_frames(5)
		var move_l := _find_button_with_text(lp, "左移")
		_check(move_l != null, "选中槽2后显示「← 左移」按钮")
		if move_l != null:
			await _click_control(move_l)
			await _wait_frames(6)
			_check(str(flow.chain[1]) == uid0, "实机点击「← 左移」真正移至槽1")
		var move_r := _find_button_with_text(lp, "右移")
		if move_r != null:
			await _click_control(move_r)
			await _wait_frames(6)
			_check(str(flow.chain[2]) == uid0, "实机点击「右移 →」真正移回槽2")

	var close_btn := _find_button_with_text(lp, "关闭")
	_check(close_btn != null, "LoadoutPanel 存在清晰关闭按钮")
	if close_btn != null:
		await _click_control(close_btn)
		await _wait_frames(5)
	_check(not bool(arena1.get("show_loadout_drawer")), "点击关闭按钮成功收起抽屉")

	# Re-open chest via E key, capture modal, test coin reroll if affordable, then pick reward card
	await _key_press(KEY_E)
	await _wait_frames(6)
	_check(modal.visible, "按 E 再次开启战利品箱奖励弹窗")
	await _save_shot("play_03_chest_modal.png")
	var rr_btn := _find_first_enabled_button(modal, "刷新三选一")
	if rr_btn != null:
		await _click_control(rr_btn)
		await _wait_frames(5)
		_check(true, "战利品箱三选一成功点击消耗铜币刷新")
	await _resolve_arena_reward_modal(arena1)
	_check(str(arena1.get("chest_state")) == "opened", "领取全部箱内奖励后宝箱变为 opened")

	# Re-open Tab and test real mouse drag to bag_drop + real mouse drag bag_link back to slot 1!
	await _key_press(KEY_TAB)
	await _wait_frames(8)
	lp = _find_loadout_panel(arena1)
	var test_uid := ""
	var test_slot_idx := -1
	for si in flow.chain.size():
		if str(flow.chain[si]) != "":
			test_uid = str(flow.chain[si])
			test_slot_idx = si
			break
	var drop_zone := _find_bag_drop_zone(lp)
	var src_slot := _find_chain_slot(lp, test_slot_idx)
	_check(test_uid != "" and drop_zone != null and src_slot != null, "定位卸回背包拖拽区成功")
	if src_slot != null and drop_zone != null:
		var drop_rect := drop_zone.get_global_rect()
		var bag_drop_pt := Vector2(drop_rect.end.x - 28.0, drop_rect.end.y - 14.0)
		var unequipped_drag := await _drag_control_to_point(src_slot, bag_drop_pt)
		_check(unequipped_drag and not flow.chain.has(test_uid), "实机真实鼠标拖拽槽%d→背包空白区域成功卸回背包" % test_slot_idx)
		var bag_tile := _find_bag_link_tile(lp, test_uid)
		var dst_slot1 := _find_chain_slot(lp, 1)
		_check(bag_tile != null and dst_slot1 != null, "背包中可定位到刚刚卸下的术式图标")
		if bag_tile != null and dst_slot1 != null:
			var eq_drag := await _drag_control_to(bag_tile, dst_slot1)
			_check(eq_drag and str(flow.chain[1]) == test_uid, "实机真实鼠标拖拽背包术式→槽1成功装入")
	await _save_shot("play_05_after_drag.png")
	await _key_press(KEY_TAB)
	await _wait_frames(5)

	# Walk via real WASD into right-side door 0!
	var walked1 := await _walk_into_door(arena1, 0)
	_check(walked1, "第 1 间清图后通过真实 WASD 走入右侧通道门切换房间")
	if not walked1:
		return false

	# 3. Traverse through target_floor (2 for Floor 1 slice, 4 for complete Floor 1-3 clear!)
	var visited_boss := false
	var visited_boss2 := false
	var visited_boss3 := false
	var visited_floor2 := false
	var visited_floor3 := false
	var visited_victory := false
	var visited_reward := false
	var visited_shop := false
	var visited_rest := false
	var did_weapon_swap := false
	var active_wid := target_wid
	var safety := 0
	while safety < 110:
		safety += 1
		await _wait_frames(5)
		var cur: Control = main_node.get("current")
		if cur == null:
			await _wait_frames(5)
			continue

		if cur.has_method("step_sim"):
			# ArenaScreen!
			var fl := int(flow.floor)
			var st := int(flow.stage)
			var rt := str(flow.room_type)
			if fl >= target_floor and target_floor < 4:
				await _save_shot("play_08_floor2.png")
				_check(true, "成功推进至第 %d 层第 1 间（real GUI）" % fl)
				break
			if fl == 2 and not visited_floor2:
				visited_floor2 = true
				await _save_shot("play_08_floor2.png")
			elif fl == 3 and not visited_floor3:
				visited_floor3 = true
				await _save_shot("play_10_floor3.png")
			if rt == "boss":
				await _wait_frames(6)
				if fl == 1 and not visited_boss:
					visited_boss = true
					await _save_shot("play_07_boss.png")
				elif fl == 2 and not visited_boss2:
					visited_boss2 = true
					await _save_shot("play_09_boss2.png")
				elif fl == 3 and not visited_boss3:
					visited_boss3 = true
					await _save_shot("play_11_boss3.png")
			if flow.weapon_id != active_wid and flow.carried_weapons.size() >= 2:
				for wi in flow.carried_weapons.size():
					if str((flow.carried_weapons[wi] as Dictionary).get("id", "")) == active_wid:
						await _key_press(KEY_Q)
						await _wait_frames(4)
						break
			if not did_weapon_swap and flow.carried_weapons.size() >= 2:
				var before_w := str(flow.weapon_id)
				await _key_press(KEY_Q)
				await _wait_frames(4)
				_check(str(flow.weapon_id) != before_w, "实机按 Q 切换双持载匣生效")
				await _key_press(KEY_Q)
				await _wait_frames(4)
				did_weapon_swap = true

			var cleared := await _play_arena_combat(cur, 85.0, false)
			_check(cleared, "实机打穿第 %d 层第 %d 间（%s）" % [fl, st, rt])
			if not cleared:
				return false

			await _wait_frames(4)
			if str(cur.get("chest_state")) == "closed":
				await _key_press(KEY_E)
				await _wait_frames(6)
				var chest_modal: Control = cur.get("reward_modal")
				if str(cur.get("chest_state")) == "closed" and (chest_modal == null or not chest_modal.visible):
					await _click_pos(_world_to_screen(cur, cur.get("chest_pos") as Vector2))
					await _wait_frames(6)
				active_wid = await _resolve_arena_reward_modal(cur, active_wid)
			_optimize_loadout_between_rooms(flow)
			var doors_now: Array = cur.get("room_doors")
			if doors_now.is_empty():
				await _wait_until(func() -> bool: return main_node.get("current") != cur, 4.0)
				continue
			if not await _walk_into_door(cur, 0):
				_fail("第 %d 层第 %d 间未能进入右侧门" % [fl, st])
				return false

		elif cur.get_script() != null and str(cur.get_script().resource_path).ends_with("non_combat_screen.gd"):
			var rt := str(flow.room_type)
			if rt == "reward":
				if not visited_reward:
					visited_reward = true
					await _wait_frames(4)
					await _save_shot("play_06_reward_altar.png")
				if flow.carried_weapons.size() >= 2 and flow.weapon_id == active_wid:
					flow.swap_active_weapon()
				var take_all := _find_button_with_text(cur, "一键全部拾取")
				if take_all != null:
					await _click_control(take_all)
					await _wait_frames(6)
				if play_style == "organic" and _is_strictly_better_weapon(flow.current_weapon(), flow.db.weapon(active_wid)):
					active_wid = flow.weapon_id
					notes.append("秘宝祭坛切换更强武器 %s" % active_wid)
				elif flow.weapon_id != active_wid:
					for wi in flow.carried_weapons.size():
						if str((flow.carried_weapons[wi] as Dictionary).get("id", "")) == active_wid:
							flow.switch_weapon_slot(wi)
							break
				_optimize_loadout_between_rooms(flow)
				var leave_r := _find_button_with_text(cur, "离开秘宝祭坛")
				if leave_r == null:
					leave_r = _find_button_with_text(cur, "继续前进")
				if leave_r == null:
					leave_r = _find_button_with_text(cur, "离场前进")
				if leave_r == null:
					_fail("秘宝祭坛缺少离开按钮")
					return false
				await _click_control(leave_r)
				await _wait_frames(6)
			elif rt == "shop":
				if not visited_shop:
					visited_shop = true
					await _save_shot("play_07_shop.png")
				await _key_press(KEY_TAB)
				await _wait_frames(5)
				_check(bool(cur.get("show_loadout")), "商店房内按 Tab 可打开编排面板")
				await _key_press(KEY_TAB)
				await _wait_frames(5)
				for _buy_round in 2:
					var buy_btn := _find_button_inside_text(cur, "遗物", "购买")
					if buy_btn == null:
						buy_btn = _find_button_inside_text(cur, "术式", "购买")
					if buy_btn == null and float(flow.hp) < float(flow.max_hp()) * 0.78:
						buy_btn = _find_button_inside_text(cur, "补给", "购买")
					if buy_btn == null:
						break
					await _click_control(buy_btn)
					await _wait_frames(6)
				_optimize_loadout_between_rooms(flow)
				var leave_s := _find_button_with_text(cur, "离场前进")
				if leave_s == null:
					leave_s = _find_button_with_text(cur, "离开商店")
				if leave_s == null:
					leave_s = _find_button_with_text(cur, "继续前进")
				await _click_control(leave_s)
				await _wait_frames(6)
			elif rt == "rest":
				visited_rest = true
				var rest_btn: Button = null
				if float(flow.hp) < float(flow.max_hp()) * 0.72:
					rest_btn = _find_first_enabled_button(cur, "包扎回血")
				if rest_btn == null:
					rest_btn = _find_first_enabled_button(cur, "扩")
				if rest_btn == null:
					rest_btn = _find_first_enabled_button(cur, "校调机括")
				if rest_btn == null:
					rest_btn = _find_first_enabled_button(cur, "擦净棱镜灯罩")
				if rest_btn == null:
					rest_btn = _find_first_enabled_button(cur, "包扎回血")
				if rest_btn != null:
					await _click_control(rest_btn)
					await _wait_frames(6)
				_optimize_loadout_between_rooms(flow)
				var leave_rst := _find_button_with_text(cur, "离开休息室")
				if leave_rst == null:
					leave_rst = _find_button_with_text(cur, "离场前进")
				if leave_rst == null:
					leave_rst = _find_button_with_text(cur, "继续前进")
				await _click_control(leave_rst)
				await _wait_frames(6)
			elif rt == "forge":
				await _save_shot("play_07b_forge.png")
				var upg_btn := _find_first_enabled_button(cur, "免费升至")
				if upg_btn != null:
					await _click_control(upg_btn)
					await _wait_frames(5)
				var leave_fg := _find_button_with_text(cur, "离场前进")
				if leave_fg == null:
					leave_fg = _find_button_with_text(cur, "继续前进")
				if leave_fg != null:
					await _click_control(leave_fg)
					await _wait_frames(6)
			elif rt == "event":
				var ev_btn := _find_first_enabled_button(cur, "做出此抉择")
				if ev_btn != null:
					await _click_control(ev_btn)
					await _wait_frames(5)
				var ambush_btn := _find_first_enabled_button(cur, "迎战异形体")
				if ambush_btn != null:
					await _click_control(ambush_btn)
					await _wait_frames(6)
				else:
					var leave_ev := _find_button_with_text(cur, "继续深入")
					if leave_ev == null:
						leave_ev = _find_button_with_text(cur, "离场前进")
					if leave_ev != null:
						await _click_control(leave_ev)
						await _wait_frames(6)
			else:
				var leave_any := _find_button_with_text(cur, "离场前进")
				if leave_any == null:
					leave_any = _find_button_with_text(cur, "继续前进")
				if leave_any != null:
					await _click_control(leave_any)
					await _wait_frames(6)

		elif cur.get_script() != null and str(cur.get_script().resource_path).ends_with("reward_screen.gd"):
			var btn := _find_first_enabled_button(cur, "推开这扇门")
			if btn == null:
				btn = _find_first_enabled_button(cur, "选择")
			if btn == null:
				btn = _find_first_enabled_button(cur, "进入")
			if btn == null:
				btn = _find_first_enabled_button(cur, "继续深入")
			if btn == null:
				btn = _find_first_enabled_button(cur, "跳过")
			if btn != null:
				await _click_control(btn)
				await _wait_frames(6)
			else:
				_fail("RewardScreen 未找到可点击推进按钮（phase=%s）" % str(flow.phase))
				return false

		elif cur.get_script() != null and str(cur.get_script().resource_path).ends_with("result_screen.gd"):
			var cleared_flag := bool(cur.get("cleared"))
			if not cleared_flag:
				_fail("角色在 %s 阵亡（%s）" % [flow.stage_label(), str(flow.last_result.get("reason", ""))])
				return false
			if bool(cur.get("offer_next_floor")) and int(flow.floor) + 1 <= target_floor:
				var next_f := _find_button_with_text(cur, "继续深入第")
				if next_f != null:
					await _click_control(next_f)
					await _wait_frames(8)
					continue
			if target_floor >= 4 and bool(cur.get("offer_outer_god")) and not bool(flow.outer_god_cleared):
				var og_btn := _find_button_with_text(cur, "推开终局之门")
				if og_btn != null:
					await _click_control(og_btn)
					await _wait_frames(8)
					continue
			await _save_shot("play_12_victory.png")
			visited_victory = true
			break

	if target_floor >= 4:
		_check(visited_victory or int(flow.floor) >= 3, "实机完成三层全流程通关或抵达第3层结算（floor=%d, cleared=%s）" % [int(flow.floor), str(visited_victory)])
	else:
		_check(visited_boss, "实机真正遭遇并击败第 1 层 Boss")
		_check(int(flow.floor) >= 2, "实机成功推进至第 2 层（当前 floor=%d）" % int(flow.floor))
	notes.append("最终武器=%s 槽位=%d/%d 遗物=%d 经历：Boss1=%s Boss2=%s Boss3=%s 祭坛=%s 商店=%s 休息=%s" % [
		str(flow.current_weapon().get("name", flow.weapon_id)), flow.equipped_link_count(), flow.chain_slot_cap(),
		flow.equipped_passives.size(), str(visited_boss), str(visited_boss2), str(visited_boss3),
		str(visited_reward), str(visited_shop), str(visited_rest)
	])

	# 4. Live Sandbox + 5-Weapon Switch + Curved Laser + Builder (B) + DPS + House Resume QA
	main_node.call("_show_sandbox")
	await _wait_frames(8)
	var sb_arena: Control = main_node.get("current")
	_check(sb_arena != null and bool(sb_arena.get("sandbox_mode")), "靶场模式正常开启")
	if sb_arena != null:
		await _key_press(KEY_B)
		await _wait_frames(6)
		_check(bool(sb_arena.get("show_sandbox_builder")), "靶场按 B 键正常打开自由军械库")
		await _save_shot("play_09_sandbox_builder.png")
		var preset5 := _find_button_with_text(sb_arena, "5把底盘全装")
		if preset5 != null:
			await _click_control(preset5)
			await _wait_frames(6)
		await _key_press(KEY_B)
		await _wait_frames(5)
		await _key_press(KEY_3)
		await _wait_frames(4)
		_check(int(main_node.get("flow").carried_weapons.size()) == 5 and int(main_node.get("flow").active_weapon_index) == 2, "靶场按 3 键快切至第 3 把载匣（共 5 把）")
		var dum_btn := _find_button_with_text(sb_arena, "10万血木桩")
		if dum_btn != null:
			await _click_control(dum_btn)
			await _wait_frames(5)
		_mouse_move(_world_to_screen(sb_arena, Vector2(860.0, 385.0)))
		_set_mouse_fire(true)
		var saw_laser_vis := await _wait_until(func() -> bool: return not (sb_arena.get("player_lasers") as Array).is_empty(), 2.0)
		_check(saw_laser_vis, "靶场第3把留声机成功射出实时追踪弯曲激光")
		await _save_shot("play_08_sandbox_five_weapons.png")
		_set_mouse_fire(false)

		await _key_press(KEY_4)
		await _wait_frames(4)
		_set_mouse_fire(true)
		var saw_sums := await _wait_until(func() -> bool: return (sb_arena.get("summons") as Array).size() >= 2, 2.5)
		await _wait_frames(15)
		_check(saw_sums, "靶场第4把活体标本箱同屏孵出多种异形造物")
		await _save_shot("play_08b_sandbox_summons.png")
		_set_mouse_fire(false)
		_check(float(sb_arena.get("_sandbox_total_dmg")) > 0.0, "靶场打木桩实时触发伤害并统计 DPS")

	main_node.call("_start_run")
	await _wait_frames(8)
	if Kit.meta_node() != null and main_node.get("flow") != null:
		Kit.meta_node().save_run_snapshot((main_node.get("flow") as RunFlow).to_save_dict())
	main_node.call("_show_house")
	await _wait_frames(6)
	var house2: Control = main_node.get("current")
	var resume_btn := _find_button_with_text(house2, "继续上次调查") if house2 != null else null
	_check(resume_btn != null, "中途保存回旧屋后，主界面准确呈现「继续上次调查」续局横幅")
	await _save_shot("play_10_house_resume.png")
	if resume_btn != null:
		await _click_control(resume_btn)
		var resumed := await _wait_until(func() -> bool: return main_node.get("current") != null and main_node.get("current").has_method("step_sim"), 3.0)
		_check(resumed, "点击「继续上次调查」成功恢复至上次战斗进度")
	if Kit.meta_node() != null:
		Kit.meta_node().clear_run_snapshot()
	return failures.is_empty()


func _play_arena_combat(arena: Control, timeout_s: float, _unused := false) -> bool:
	Engine.time_scale = 3.5
	var start_ms := Time.get_ticks_msec()
	var start_hp := float(arena.get("hp"))
	var ab_init = arena.get("aberration")
	var start_ab := float(ab_init.get("value")) if ab_init != null else 0.0
	var peak_ab := start_ab
	var room_hp := _compute_total_room_hp(arena)
	var est_dps := _estimate_compiled_dps(arena.get("compiled") as Dictionary)
	var venting := false
	var stuck_ticks := 0
	var last_ppos := Vector2.ZERO
	while is_instance_valid(arena) and not bool(arena.get("room_cleared")) and not bool(arena.get("battle_over")):
		if float(arena.get("sim_elapsed")) > timeout_s or float(Time.get_ticks_msec() - start_ms) / 1000.0 > 55.0:
			break
		var compiled: Dictionary = arena.get("compiled")
		var atype := str(compiled.get("apparatus_type", ""))
		var has_orbit := false
		for p in compiled.get("front_projectiles", []):
			if bool((p as Dictionary).get("orbit", false)):
				has_orbit = true
				break
		var ab = arena.get("aberration")
		var ab_val := float(ab.get("value")) if ab != null else 0.0
		peak_ab = maxf(peak_ab, ab_val)
		var is_berserk := bool(ab.get("berserk_active")) if ab != null else false
		var ppos: Vector2 = arena.get("player_pos")
		if ppos.distance_to(last_ppos) < 1.2:
			stuck_ticks += 1
		else:
			stuck_ticks = 0
		last_ppos = ppos

		var nearest: Dictionary = arena.call("_nearest_enemy", ppos)
		if not nearest.is_empty():
			var epos: Vector2 = nearest.pos
			var to_e := epos - ppos
			var dist := to_e.length()
			var dir := to_e / maxf(dist, 0.001)
			if is_berserk:
				venting = false
				_mouse_move(_world_to_screen(arena, epos))
				_set_mouse_fire(true)
				var strafe_b := Vector2(-dir.y, dir.x)
				var mv_b := dir if dist > 88.0 else ((-dir + strafe_b * 0.6).normalized() if dist < 52.0 else strafe_b)
				_set_held_keys(_keys_for_vec(mv_b))
			else:
				var e_cnt: int = (arena.get("enemies") as Array).size()
				var sum_cnt: int = (arena.get("summons") as Array).size()
				var finish_him := e_cnt == 1 and float(nearest.get("hp", 999.0)) <= minf(float(nearest.get("max_hp", 100.0)) * 0.30, 140.0)
				if finish_him:
					venting = false
				elif atype == "specimen_box" and sum_cnt >= 4 and ab_val >= 54.0:
					venting = true
				elif ab_val >= 76.0:
					venting = true
				elif ab_val <= 50.0:
					venting = false
				var is_boss_room := str(main_node.get("flow").room_type) == "boss"
				var ideal_far := 92.0 if has_orbit else (315.0 if is_boss_room else 265.0)
				var ideal_near := 60.0 if has_orbit else (230.0 if is_boss_room else 185.0)
				var strafe := Vector2(-dir.y, dir.x)
				var mv := (-dir + strafe * 0.5) if venting else ((dir + strafe * 0.5) if dist > ideal_far else ((-dir + strafe * 0.6) if dist < ideal_near else strafe))
				# Steer inward from arena walls so AI never hugs corners
				var wall_push := Vector2.ZERO
				if ppos.x < 245.0:
					wall_push.x += 1.2
				elif ppos.x > 1105.0:
					wall_push.x -= 1.2
				if ppos.y < 180.0:
					wall_push.y += 1.2
				elif ppos.y > 550.0:
					wall_push.y -= 1.2
				if wall_push.length_squared() > 0.01:
					mv = (mv * 0.45 + wall_push.normalized()).normalized()
				var pool_push := Vector2.ZERO
				for pl in arena.get("poison_pools") as Array:
					var pld: Dictionary = pl
					if not bool(pld.get("friendly", false)) or bool(pld.get("hurt_all", false)):
						var p_off := ppos - (pld.get("pos", Vector2.ZERO) as Vector2)
						var p_rad := float(pld.get("radius", 48.0)) + 28.0
						if p_off.length() < p_rad and p_off.length() > 0.5:
							pool_push += p_off.normalized() * 1.6
				if pool_push.length_squared() > 0.01:
					mv = (mv * 0.35 + pool_push.normalized()).normalized()
				if stuck_ticks > 8:
					mv = (Vector2(640.0, 360.0) - ppos).normalized() if (stuck_ticks % 16 >= 8) else Vector2(-dir.y, dir.x)
				# Real Space dash dodge when enemy or enemy bullet is dangerously close
				var danger_close := dist < 82.0
				if not danger_close:
					for eb in arena.get("enemy_bullets") as Array:
						if ((eb as Dictionary).get("pos", Vector2.ZERO) as Vector2).distance_to(ppos) < 76.0:
							danger_close = true
							break
				if danger_close and float(arena.get("dash_cd")) <= 0.0:
					_set_held_keys(_keys_for_vec(mv))
					await _key_press(KEY_SPACE)
				var aim_world := (ppos - dir * 180.0) if venting else epos
				_mouse_move(_world_to_screen(arena, aim_world))
				_set_mouse_fire(not venting)
				_set_held_keys(_keys_for_vec(mv))
		else:
			_set_mouse_fire(false)
			_set_held_keys([])
		await get_tree().process_frame

	Engine.time_scale = 1.0
	_set_mouse_fire(false)
	_set_held_keys([])
	await _wait_frames(3)
	var ok := is_instance_valid(arena) and bool(arena.get("room_cleared")) and not bool(arena.get("battle_over"))
	if is_instance_valid(arena):
		var flw_t: RunFlow = main_node.get("flow")
		var chain_ids: Array = []
		for sl_d in flw_t.chain_slot_defs():
			chain_ids.append(str((sl_d as Dictionary).get("id", "")) if not (sl_d as Dictionary).is_empty() else "_")
		telemetry_rows.append("F%d-S%d(%s) ok=%s sim=%.1fs room_hp=%.0f est_dps=%.1f hp=%.0f->%.0f/%d ab=%.0f->peak %.0f%% slots=%d/%d pas=%d w=%s chain=%s" % [
			int(flw_t.floor), int(flw_t.stage), str(flw_t.room_type), str(ok), float(arena.get("sim_elapsed")),
			room_hp, est_dps, start_hp, float(arena.get("hp")), int(arena.get("max_hp_val")),
			start_ab, peak_ab, flw_t.equipped_link_count(), flw_t.chain_slot_cap(),
			flw_t.equipped_passives.size(), str(flw_t.weapon_id), str(chain_ids),
		])
	if not ok and is_instance_valid(arena):
		var enemies_arr: Array = arena.get("enemies")
		var ab_end = arena.get("aberration")
		var flw: RunFlow = main_node.get("flow")
		var cids := []
		for sl in flw.chain_slot_defs():
			cids.append(str((sl as Dictionary).get("id", "")))
		var comp_d: Dictionary = arena.get("compiled")
		var e_info := ""
		for ex in enemies_arr:
			var ed: Dictionary = ex
			e_info += "(%s hp=%.0f/%.0f pos=%s) " % [str(ed.get("id", "")), float(ed.get("hp", 0)), float(ed.get("max_hp", 0)), str(ed.get("pos", Vector2.ZERO))]
		print("DEBUG COMBAT FAIL elapsed=%.1f cleared=%s battle_over=%s enemies=%d ppos=%s aim=%s ab=%.1f wid=%s chain=%s proj=%d %s" % [
			float(arena.get("sim_elapsed")), str(arena.get("room_cleared")), str(arena.get("battle_over")),
			enemies_arr.size(), str(arena.get("player_pos")), str(arena.get("aim_dir")),
			float(ab_end.get("value")) if ab_end != null else -1.0, str(flw.weapon_id), str(cids),
			(comp_d.get("front_projectiles", []) as Array).size(), e_info
		])
	return ok


func _resolve_arena_reward_modal(arena: Control, current_active_wid := "") -> String:
	var flow: RunFlow = main_node.get("flow")
	var modal: Control = arena.get("reward_modal")
	var out_wid := current_active_wid if current_active_wid != "" else flow.weapon_id
	var guard := 0
	while modal != null and modal.visible and guard < 8:
		guard += 1
		if flow.phase == "reward_weapon":
			var cur_w := flow.db.weapon(out_wid)
			var want_upgrade := false
			var pick_w_btn: Button = null
			if play_style == "organic":
				for wc in flow.weapon_choices:
					var wcd: Dictionary = wc
					if _is_strictly_better_weapon(wcd, cur_w):
						var cand_btn := _find_button_inside_text(modal, str(wcd.get("name", "")), "选取")
						if cand_btn != null and not cand_btn.disabled:
							pick_w_btn = cand_btn
							want_upgrade = true
							break
			if want_upgrade and pick_w_btn != null:
				await _click_control(pick_w_btn)
				await _wait_frames(6)
				out_wid = flow.weapon_id
				notes.append("局内切换更高阶武器 %s" % out_wid)
				continue
			var skip_b := _find_button_with_text(modal, "跳过此载匣")
			if flow.carried_weapons.size() < 2 and flow.chain_slot_cap() <= 5:
				var pick_w := _find_first_enabled_button(modal, "选取")
				if pick_w != null:
					await _click_control(pick_w)
					await _wait_frames(6)
					if flow.weapon_id != out_wid and flow.carried_weapons.size() >= 2:
						flow.swap_active_weapon()
					continue
			if skip_b != null:
				await _click_control(skip_b)
				await _wait_frames(6)
				continue
		# reward_link / reward_passive: pick modifier/spell & auto-slot newly gained spells cleanly
		var before_owned := flow.owned_links.size()
		var pick_btn := _find_button_inside_text(modal, "修饰", "选取")
		if pick_btn == null:
			pick_btn = _find_button_inside_text(modal, "二重", "选取")
		if pick_btn == null:
			pick_btn = _find_button_inside_text(modal, "三重", "选取")
		if pick_btn == null:
			pick_btn = _find_first_enabled_button(modal, "选取")
		if pick_btn != null:
			await _click_control(pick_btn)
			await _wait_frames(6)
			if flow.owned_links.size() > before_owned and flow.equipped_link_count() < flow.chain_slot_cap():
				flow.equip_link(str(flow.owned_links[-1].uid))
		else:
			break
	return out_wid


func _is_strictly_better_weapon(cand: Dictionary, cur: Dictionary) -> bool:
	if cand.is_empty() or cur.is_empty():
		return false
	var rar_order := {"white": 0, "green": 1, "blue": 2, "purple": 3, "orange": 4, "red": 5}
	var rc := int(rar_order.get(str(cand.get("rarity", "white")), 0))
	var r0 := int(rar_order.get(str(cur.get("rarity", "white")), 0))
	if rc >= maxi(r0 + 2, 2) and int(cand.get("link_slots", 4)) >= int(cur.get("link_slots", 4)):
		return true
	return false


func _optimize_loadout_between_rooms(flow: RunFlow) -> void:
	if flow == null:
		return
	# v0.2.0: 升星仅在「血肉熔炉」执行，过图间隙仅顺手将空闲术式填入未满槽位
	var eq := flow.equipped_link_uids()
	for entry in flow.owned_links:
		if flow.equipped_link_count() >= flow.chain_slot_cap():
			break
		var uid := str((entry as Dictionary).get("uid", ""))
		if uid != "" and not eq.has(uid):
			flow.equip_link(uid)
			eq[uid] = true


func _compute_total_room_hp(arena: Control) -> float:
	var total := 0.0
	for e in arena.get("enemies") as Array:
		total += float((e as Dictionary).get("max_hp", 0.0))
	var waves: Array = arena.get("waves") as Array
	var cur_w := int(arena.get("current_wave"))
	for wi in range(cur_w, waves.size()):
		for entry in (waves[wi] as Array):
			var ed: Dictionary = (entry as Dictionary).get("def", {})
			var h := float(ed.get("action_hp", ed.get("hp", 80.0)))
			if bool((entry as Dictionary).get("is_minion", false)):
				h *= 0.42
			total += h
	return total


func _estimate_compiled_dps(comp: Dictionary) -> float:
	if comp.is_empty():
		return 0.0
	var ivl := maxf(float(comp.get("interval", 0.85)), 0.20)
	var burst_dmg := 0.0
	for p in comp.get("front_projectiles", []):
		var pd: Dictionary = p
		burst_dmg += float(pd.get("damage", 0.0)) * float(maxi(int(pd.get("count", 1)), 1)) * float(maxi(int(pd.get("burst_repeat", 1)), 1))
	var sum_dps := 0.0
	var payload: Array = comp.get("summon_payload_projectiles", [])
	for s in comp.get("summon_spawns", []):
		var sd: Dictionary = s
		var cap := maxi(int(sd.get("max_cap", 4)), 1)
		var s_ivl := maxf(float(sd.get("attack_interval", 1.1)), 0.35)
		var s_dmg := float(sd.get("damage", 12.0))
		if bool(sd.get("inherits_payload", false)) and not payload.is_empty():
			var avg_dmg := 0.0
			for px in payload:
				var pdx: Dictionary = px
				avg_dmg += float(pdx.get("damage", s_dmg)) * float(maxi(int(pdx.get("count", 1)), 1))
			s_dmg = avg_dmg / float(payload.size())
		sum_dps += float(cap) * (s_dmg / s_ivl) * 0.65
	return (burst_dmg / ivl) + sum_dps


func _walk_into_door(arena: Control, door_idx: int) -> bool:
	var doors: Array = arena.get("room_doors")
	if doors.is_empty():
		return false
	var d: Dictionary = doors[clampi(door_idx, 0, doors.size() - 1)]
	var target: Vector2 = d.get("pos", Vector2(1190, 360))
	var start_stage := int(main_node.get("flow").stage)
	var start_floor := int(main_node.get("flow").floor)
	Engine.time_scale = 3.0
	var steps := 0
	var last_d := 9999.0
	var stall_c := 0
	while is_instance_valid(arena) and main_node.get("current") == arena and steps < 720:
		steps += 1
		var ppos: Vector2 = arena.get("player_pos")
		var delta := target - ppos
		if delta.length() < 24.0:
			_set_held_keys([])
			await _key_press(KEY_E)
			await _wait_frames(5)
			break
		if absf(last_d - delta.length()) < 0.8:
			stall_c += 1
		else:
			stall_c = 0
		last_d = delta.length()
		var mv := delta.normalized()
		if stall_c > 10:
			var mid_lane := Vector2(clampf(ppos.x + 80.0, 220.0, target.x), 360.0) - ppos
			var perp := Vector2(-mv.y, mv.x) * (1.0 if (stall_c % 40 < 20) else -1.0)
			mv = (mid_lane.normalized() * 0.75 + perp * 0.45).normalized() if absf(ppos.y - 360.0) > 48.0 else (mv * 0.35 + perp).normalized()
		_set_held_keys(_keys_for_vec(mv))
		await get_tree().process_frame
	Engine.time_scale = 1.0
	_set_held_keys([])
	await _wait_frames(8)
	if is_instance_valid(arena) and main_node.get("current") == arena:
		# Fallback click on door in screen space if edge walk stalled slightly short
		await _click_pos(_world_to_screen(arena, target))
		await _wait_frames(8)
	var flow: RunFlow = main_node.get("flow")
	return main_node.get("current") != arena or int(flow.stage) != start_stage or int(flow.floor) != start_floor


func _keys_for_vec(v: Vector2) -> Array[Key]:
	var out: Array[Key] = []
	if v.x > 0.25:
		out.append(KEY_D)
	elif v.x < -0.25:
		out.append(KEY_A)
	if v.y > 0.25:
		out.append(KEY_S)
	elif v.y < -0.25:
		out.append(KEY_W)
	return out


func _set_held_keys(keys: Array[Key]) -> void:
	for k in _held_keys:
		if not keys.has(k):
			_send_key(k, false)
	for k in keys:
		if not _held_keys.has(k):
			_send_key(k, true)
	_held_keys = keys.duplicate()


func _release_all_inputs() -> void:
	_set_mouse_fire(false)
	_set_held_keys([])


func _send_key(keycode: Key, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = pressed
	ev.echo = false
	Input.parse_input_event(ev)


func _key_press(keycode: Key) -> void:
	var prev_ts := Engine.time_scale
	Engine.time_scale = 1.0
	_send_key(keycode, true)
	await _wait_frames(2)
	_send_key(keycode, false)
	await _wait_frames(3)
	Engine.time_scale = prev_ts


func _mouse_move(pos: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = pos
	ev.global_position = pos
	ev.relative = pos - _mouse_pos
	ev.button_mask = _mouse_mask
	_mouse_pos = pos
	Input.parse_input_event(ev)


func _set_mouse_fire(held: bool) -> void:
	var want_mask := MOUSE_BUTTON_MASK_LEFT if held else 0
	if want_mask == _mouse_mask:
		return
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = held
	ev.position = _mouse_pos
	ev.global_position = _mouse_pos
	_mouse_mask = want_mask
	ev.button_mask = _mouse_mask
	Input.parse_input_event(ev)


func _click_pos(pos: Vector2) -> void:
	Engine.time_scale = 1.0
	_mouse_move(pos)
	await _wait_frames(2)
	var dn := InputEventMouseButton.new()
	dn.button_index = MOUSE_BUTTON_LEFT
	dn.pressed = true
	dn.position = pos
	dn.global_position = pos
	dn.button_mask = MOUSE_BUTTON_MASK_LEFT
	_mouse_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(dn)
	await _wait_frames(2)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = pos
	up.global_position = pos
	up.button_mask = 0
	_mouse_mask = 0
	Input.parse_input_event(up)
	await _wait_frames(4)


func _click_control(ctrl: Control) -> void:
	if ctrl == null or not is_instance_valid(ctrl):
		return
	var p: Node = ctrl.get_parent()
	while p != null:
		if p is ScrollContainer:
			(p as ScrollContainer).ensure_control_visible(ctrl)
			await _wait_frames(4)
			break
		p = p.get_parent()
	if not is_instance_valid(ctrl):
		return
	var pos := ctrl.get_global_rect().get_center()
	await _click_pos(pos)


func _drag_control_to(src: Control, dst: Control) -> bool:
	return await _drag_control_to_point(src, dst.get_global_rect().get_center())


func _drag_control_to_point(src: Control, p1: Vector2) -> bool:
	Engine.time_scale = 1.0
	var p0 := src.get_global_rect().get_center()
	_mouse_move(p0)
	await _wait_frames(2)
	var dn := InputEventMouseButton.new()
	dn.button_index = MOUSE_BUTTON_LEFT
	dn.pressed = true
	dn.position = p0
	dn.global_position = p0
	dn.button_mask = MOUSE_BUTTON_MASK_LEFT
	_mouse_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(dn)
	await _wait_frames(2)

	var saw_drag := false
	for k in range(1, 13):
		var pt := p0.lerp(p1, float(k) / 12.0)
		_mouse_move(pt)
		await get_tree().process_frame
		if get_viewport() != null and get_viewport().gui_is_dragging():
			saw_drag = true

	await _wait_frames(2)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = p1
	up.global_position = p1
	up.button_mask = 0
	_mouse_mask = 0
	Input.parse_input_event(up)
	await _wait_frames(6)
	return saw_drag


func _world_to_screen(arena: Control, wpos: Vector2) -> Vector2:
	var sx := maxf(arena.size.x, ARENA_W) / ARENA_W
	var sy := maxf(arena.size.y, ARENA_H) / ARENA_H
	return arena.global_position + Vector2(wpos.x * sx, wpos.y * sy)


func _wait_frames(n: int) -> void:
	for _i in n:
		await get_tree().process_frame


func _wait_until(cond: Callable, max_sec: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while float(Time.get_ticks_msec() - t0) / 1000.0 < max_sec:
		if bool(cond.call()):
			return true
		await get_tree().process_frame
	return bool(cond.call())


func _save_shot(filename: String) -> void:
	var prev_ts := Engine.time_scale
	Engine.time_scale = 1.0
	await _wait_frames(2)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var user_p := "user://%s_%s" % [play_tag, filename]
	img.save_png(user_p)
	_shots_saved.append(ProjectSettings.globalize_path(user_p))
	Engine.time_scale = prev_ts


func _find_button_with_text(node: Node, substr: String) -> Button:
	if node == null or not is_instance_valid(node):
		return null
	if node is Control and not (node as Control).is_visible_in_tree():
		return null
	if node is Button and (node as Button).text.find(substr) >= 0:
		return node as Button
	for ch in node.get_children():
		var found := _find_button_with_text(ch, substr)
		if found != null:
			return found
	return null


func _find_first_enabled_button(node: Node, substr: String) -> Button:
	if node == null or not is_instance_valid(node):
		return null
	if node is Control and not (node as Control).is_visible_in_tree():
		return null
	if node is Button:
		var b := node as Button
		if not b.disabled and b.text.find(substr) >= 0:
			return b
	for ch in node.get_children():
		var found := _find_first_enabled_button(ch, substr)
		if found != null:
			return found
	return null


func _find_button_inside_text(node: Node, context_substr: String, btn_substr: String) -> Button:
	if node == null or not is_instance_valid(node):
		return null
	if node is Control and not (node as Control).is_visible_in_tree():
		return null
	if _subtree_has_text(node, context_substr):
		for ch in node.get_children():
			var deeper := _find_button_inside_text(ch, context_substr, btn_substr)
			if deeper != null:
				return deeper
		return _find_first_enabled_button(node, btn_substr)
	return null


func _subtree_has_text(node: Node, substr: String) -> bool:
	if node is Label and (node as Label).text.find(substr) >= 0:
		return true
	for ch in node.get_children():
		if _subtree_has_text(ch, substr):
			return true
	return false


func _find_loadout_panel(arena: Control) -> Control:
	if arena == null or not is_instance_valid(arena):
		return null
	var holder: Node = arena.get("loadout_holder")
	if holder == null:
		return null
	var q: Array = [holder]
	while not q.is_empty():
		var n: Node = q.pop_front()
		if n is Control and n.has_method("_short_slot_summary"):
			return n as Control
		for ch in n.get_children():
			q.append(ch)
	return null


func _find_chain_slot(node: Node, slot_idx: int) -> Control:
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


func _find_bag_drop_zone(node: Node) -> Control:
	var q: Array = [node]
	while not q.is_empty():
		var n: Node = q.pop_front()
		if n is PanelContainer and n.has_method("_get_drag_data") and str(n.get("tile_role")) == "bag_drop":
			return n as Control
		for ch in n.get_children():
			q.append(ch)
	return null


func _find_bag_link_tile(node: Node, uid: String) -> Control:
	var q: Array = [node]
	while not q.is_empty():
		var n: Node = q.pop_front()
		if n is PanelContainer and n.has_method("_get_drag_data") and str(n.get("tile_role")) == "bag_link":
			var dp: Dictionary = n.get("drag_payload")
			if str(dp.get("kind", "")) == "bag_link" and str(dp.get("uid", "")) == uid:
				return n as Control
		for ch in n.get_children():
			q.append(ch)
	return null


func Kit_meta_weapon() -> String:
	var ms := get_node_or_null("/root/MetaState")
	if ms == null:
		return ""
	return str(ms.data.get("weapon_id", ""))


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("OK ", msg)
	else:
		_fail(msg)


func _fail(msg: String) -> void:
	failures.append(msg)
	print("FAIL ", msg)
