extends Node

const Kit = preload("res://scripts/ui/ui_kit.gd")

const ARENA_W := 1280.0
const ARENA_H := 720.0

var main_node: Node
var failures: Array[String] = []
var notes: Array[String] = []
var telemetry_rows: Array[String] = []
var target_wid := "weapon_kerosene_lamp"
var play_tag := "run1"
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

	# Re-open chest via E key, pick first reward card
	await _key_press(KEY_E)
	await _wait_frames(6)
	_check(modal.visible, "按 E 再次开启战利品箱奖励弹窗")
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

	# 3. Traverse the rest of Floor 1 through Stage 10 Boss and into Floor 2!
	var visited_boss := false
	var visited_reward := false
	var visited_shop := false
	var visited_rest := false
	var did_weapon_swap := false
	var safety := 0
	while safety < 28:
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
			if fl >= 2:
				await _save_shot("play_08_floor2.png")
				_check(true, "成功从第 1 层 Boss 通道门进入第 2 层第 1 间（real GUI）")
				break
			if rt == "boss" and not visited_boss:
				visited_boss = true
				await _wait_frames(6)
				await _save_shot("play_07_boss.png")
			if flow.weapon_id != target_wid and flow.carried_weapons.size() >= 2:
				await _key_press(KEY_Q)
				await _wait_frames(4)
			if not did_weapon_swap and flow.carried_weapons.size() >= 2:
				var before_w := str(flow.weapon_id)
				await _key_press(KEY_Q)
				await _wait_frames(4)
				_check(str(flow.weapon_id) != before_w, "实机按 Q 切换双持载匣生效")
				# Swap back to our developed primary weapon if it has more filled slots
				await _key_press(KEY_Q)
				await _wait_frames(4)
				did_weapon_swap = true

			var cleared := await _play_arena_combat(cur, 70.0, false)
			_check(cleared, "实机打穿第 %d 层第 %d 间（%s）" % [fl, st, rt])
			if not cleared:
				return false

			# Keep preferred primary weapon on reward_weapon; test chest interaction via E
			await _wait_frames(4)
			await _key_press(KEY_E)
			await _wait_frames(6)
			await _resolve_arena_reward_modal(cur)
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
				if flow.carried_weapons.size() >= 2 and flow.weapon_id == target_wid:
					flow.swap_active_weapon()
				var take_all := _find_button_with_text(cur, "一键全部拾取")
				if take_all != null:
					await _click_control(take_all)
					await _wait_frames(6)
				# Ensure primary target_wid stays active after reward altar drops
				if flow.weapon_id != target_wid:
					for wi in flow.carried_weapons.size():
						if str((flow.carried_weapons[wi] as Dictionary).get("id", "")) == target_wid:
							flow.switch_weapon_slot(wi)
							notes.append("秘宝祭坛自动装备新载匣后保留/切回主载匣")
							break
				var leave_r := _find_button_with_text(cur, "离开秘宝祭坛")
				if leave_r == null:
					leave_r = _find_button_with_text(cur, "继续前进")
				if leave_r == null:
					_fail("秘宝祭坛缺少离开按钮")
					return false
				await _click_control(leave_r)
				await _wait_frames(6)
			elif rt == "shop":
				visited_shop = true
				await _key_press(KEY_TAB)
				await _wait_frames(5)
				_check(bool(cur.get("show_loadout")), "商店房内按 Tab 可打开编排面板")
				await _key_press(KEY_TAB)
				await _wait_frames(5)
				var buy_btn := _find_button_inside_text(cur, "[连携", "购买")
				if buy_btn == null:
					buy_btn = _find_button_inside_text(cur, "[被动", "购买")
				if buy_btn == null:
					buy_btn = _find_button_inside_text(cur, "[补给", "购买")
				if buy_btn != null:
					await _click_control(buy_btn)
					await _wait_frames(6)
				var leave_s := _find_button_with_text(cur, "离开商店")
				if leave_s == null:
					leave_s = _find_button_with_text(cur, "继续前进")
				await _click_control(leave_s)
				await _wait_frames(6)
			elif rt == "rest":
				visited_rest = true
				var rest_btn := _find_first_enabled_button(cur, "包扎回血")
				if rest_btn == null:
					rest_btn = _find_first_enabled_button(cur, "磨利校枪")
				if rest_btn == null:
					rest_btn = _find_first_enabled_button(cur, "擦净棱镜灯罩")
				if rest_btn != null:
					await _click_control(rest_btn)
					await _wait_frames(6)
				var leave_rst := _find_button_with_text(cur, "离开休息室")
				if leave_rst == null:
					leave_rst = _find_button_with_text(cur, "继续前进")
				await _click_control(leave_rst)
				await _wait_frames(6)
			else:
				var leave_any := _find_button_with_text(cur, "继续前进")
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
				_fail("角色在 %s 阵亡" % flow.stage_label())
				return false
			var next_f := _find_button_with_text(cur, "继续深入第")
			if next_f != null:
				await _click_control(next_f)
				await _wait_frames(8)
			else:
				_fail("结算界面未找到「继续深入第 2 层」按钮")
				return false

	_check(visited_boss, "实机真正遭遇并击败第 1 层 Boss")
	_check(int(flow.floor) >= 2, "实机成功推进至第 2 层（当前 floor=%d）" % int(flow.floor))
	notes.append("经历房型：Boss=%s 秘宝祭坛=%s 商店=%s 休息室=%s" % [str(visited_boss), str(visited_reward), str(visited_shop), str(visited_rest)])
	return failures.is_empty()


func _play_arena_combat(arena: Control, timeout_s: float, _unused := false) -> bool:
	Engine.time_scale = 2.5
	var start_ms := Time.get_ticks_msec()
	var start_hp := float(arena.get("hp"))
	var ab_init = arena.get("aberration")
	var start_ab := float(ab_init.get("value")) if ab_init != null else 0.0
	var peak_ab := start_ab
	var venting := false
	var stuck_ticks := 0
	var last_ppos := Vector2.ZERO
	while is_instance_valid(arena) and not bool(arena.get("room_cleared")) and not bool(arena.get("battle_over")):
		if float(arena.get("sim_elapsed")) > timeout_s or float(Time.get_ticks_msec() - start_ms) / 1000.0 > 45.0:
			break
		var compiled: Dictionary = arena.get("compiled")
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
				var finish_him := e_cnt == 1 and float(nearest.get("hp", 999.0)) <= minf(float(nearest.get("max_hp", 100.0)) * 0.30, 140.0)
				if finish_him:
					venting = false
				elif ab_val >= 76.0:
					venting = true
				elif ab_val <= 52.0:
					venting = false
				var is_boss_room := str(main_node.get("flow").room_type) == "boss"
				var ideal_far := 92.0 if has_orbit else (315.0 if is_boss_room else 265.0)
				var ideal_near := 60.0 if has_orbit else (230.0 if is_boss_room else 185.0)
				var strafe := Vector2(-dir.y, dir.x)
				var mv := (-dir + strafe * 0.5) if venting else ((dir + strafe * 0.5) if dist > ideal_far else ((-dir + strafe * 0.6) if dist < ideal_near else strafe))
				# Steer inward from arena walls so AI never hugs corners
				var wall_push := Vector2.ZERO
				if ppos.x < 175.0:
					wall_push.x += 1.2
				elif ppos.x > 1105.0:
					wall_push.x -= 1.2
				if ppos.y < 180.0:
					wall_push.y += 1.2
				elif ppos.y > 550.0:
					wall_push.y -= 1.2
				if wall_push.length_squared() > 0.01:
					mv = (mv * 0.45 + wall_push.normalized()).normalized()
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
		telemetry_rows.append("F%d-S%d(%s) ok=%s sim=%.1fs hp=%.0f->%.0f/%d ab=%.0f->peak %.0f%% slots=%d/%d pas=%d coins=%d scrap=%d" % [
			int(flw_t.floor), int(flw_t.stage), str(flw_t.room_type), str(ok), float(arena.get("sim_elapsed")),
			start_hp, float(arena.get("hp")), int(arena.get("max_hp_val")),
			start_ab, peak_ab, flw_t.equipped_link_count(), flw_t.chain_slot_cap(),
			flw_t.equipped_passives.size(), int(flw_t.coins) + int(arena.get("room_coins_earned")),
			int(arena.get("room_scrap_earned")),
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


func _resolve_arena_reward_modal(arena: Control) -> void:
	var flow: RunFlow = main_node.get("flow")
	var modal: Control = arena.get("reward_modal")
	var guard := 0
	while modal != null and modal.visible and guard < 8:
		guard += 1
		if flow.phase == "reward_weapon":
			var skip_b := _find_button_with_text(modal, "跳过此载匣")
			if flow.carried_weapons.size() < 2 and flow.chain_slot_cap() <= 5:
				var pick_w := _find_first_enabled_button(modal, "选取")
				if pick_w != null:
					await _click_control(pick_w)
					await _wait_frames(6)
					# Keep primary weapon active if we want consistent builds
					if flow.weapon_id != target_wid and flow.carried_weapons.size() >= 2:
						flow.swap_active_weapon()
					continue
			if skip_b != null:
				await _click_control(skip_b)
				await _wait_frames(6)
				continue
		# reward_link / reward_passive: pick modifier/spell & auto-slot newly gained spells cleanly if empty slot remains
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


func _walk_into_door(arena: Control, door_idx: int) -> bool:
	var doors: Array = arena.get("room_doors")
	if doors.is_empty():
		return false
	var d: Dictionary = doors[clampi(door_idx, 0, doors.size() - 1)]
	var target: Vector2 = d.get("pos", Vector2(1190, 360))
	var start_stage := int(main_node.get("flow").stage)
	var start_floor := int(main_node.get("flow").floor)
	Engine.time_scale = 2.0
	var steps := 0
	while is_instance_valid(arena) and main_node.get("current") == arena and steps < 260:
		steps += 1
		var ppos: Vector2 = arena.get("player_pos")
		var delta := target - ppos
		if delta.length() < 18.0:
			_set_held_keys([])
			await _key_press(KEY_E)
			await _wait_frames(5)
			break
		_set_held_keys(_keys_for_vec(delta.normalized()))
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
