class_name SandboxBuilderPanel
extends VBoxContainer

const Kit = preload("res://scripts/ui/ui_kit.gd")
const GlossaryScript = preload("res://scripts/ui/glossary.gd")

signal changed
signal closed

var flow: RunFlow
var active_tab := "link" # "weapon" | "link" | "passive"
var rarity_filter := "all"
var sub_filter := "all"
var pick_star := 1
var status_line := ""


func setup(run: RunFlow) -> void:
	flow = run
	if is_inside_tree():
		call_deferred("_rebuild")


func _ready() -> void:
	add_theme_constant_override("separation", 8)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if flow != null:
		call_deferred("_rebuild")


func _clear_children_safe() -> void:
	for ch in get_children():
		remove_child(ch)
		ch.queue_free()


func _rebuild() -> void:
	_clear_children_safe()
	if flow == null:
		return
	var db := Kit.db()

	# 1. Header + close
	var top := Kit.row(10)
	var title := Kit.label("【魔法工艺式 · 自由试射军械库】点击任意载匣/术式/遗物即刻装入或开关（共 %d 载匣 · %d 术式 · %d 遗物）" % [
		db.weapons.size(),
		db.links.size(),
		db.passives.size(),
	], 15, Color("f2d08b"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var close_btn := Kit.button("× 关闭军械库 (B / ESC)", 32)
	close_btn.custom_minimum_size = Vector2(180, 32)
	close_btn.pressed.connect(func(): closed.emit())
	top.add_child(close_btn)
	add_child(top)

	# 2. Combo presets + quick reset
	var p_row := Kit.row(6)
	p_row.add_child(Kit.badge("一键连携预设：", Color("a8d8ff")))
	for preset in [
		{"id": "curved_laser", "label": "弯曲追踪激光"},
		{"id": "mirror_summon", "label": "双相神镜召唤链"},
		{"id": "blackhole_storm", "label": "黑洞雷毒齐射"},
		{"id": "p2_hijack_nuke", "label": "锚点天罚倾泻"},
		{"id": "p2_spirit_bomb", "label": "脐带聚合脉灯"},
		{"id": "five_weapons", "label": "全底盘5把满装(1-5切)"},
	]:
		var pid := str(preset.id)
		var pb := Kit.button(str(preset.label), 30)
		pb.pressed.connect(func(): _apply_preset(pid))
		p_row.add_child(pb)
	var clr_btn := Kit.button("清空当前载匣槽", 30)
	clr_btn.pressed.connect(func():
		flow.phase = "prep"
		flow.clear_chain()
		flow.phase = "battle"
		status_line = "已清空当前载匣全部槽位，可按 Tab 或在下方点选术式重排。"
		changed.emit()
		call_deferred("_rebuild")
	)
	p_row.add_child(clr_btn)
	add_child(p_row)

	if status_line != "":
		add_child(Kit.label(status_line, 13, Color("68cc7d")))

	# 3. Category tabs & filter chips
	var tab_row := Kit.row(8)
	for t in [
		{"id": "weapon", "txt": "武器载匣 (%d)" % db.weapons.size()},
		{"id": "link", "txt": "槽内术式 (%d)" % db.links.size()},
		{"id": "passive", "txt": "常驻遗物 (%d)" % db.passives.size()},
	]:
		var tid := str(t.id)
		var tb := Kit.button(str(t.txt), 32)
		tb.disabled = (active_tab == tid)
		tb.pressed.connect(func():
			active_tab = tid
			rarity_filter = "all"
			sub_filter = "all"
			call_deferred("_rebuild")
		)
		tab_row.add_child(tb)

	tab_row.add_child(Kit.label("品质：", 13, Color("b7ad9e")))
	for rk in ["all", "white", "green", "blue", "purple", "orange", "red"]:
		var rname := "全部" if rk == "all" else Kit.rarity_name(rk)
		var rb := Kit.button(rname, 26)
		rb.disabled = (rarity_filter == rk)
		rb.pressed.connect(func():
			rarity_filter = rk
			call_deferred("_rebuild")
		)
		tab_row.add_child(rb)
	add_child(tab_row)

	if active_tab == "link":
		var srow := HFlowContainer.new()
		srow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		srow.add_theme_constant_override("h_separation", 5)
		srow.add_theme_constant_override("v_separation", 4)
		srow.add_child(Kit.label("术式分类：", 13, Color("b7ad9e")))
		for sk in [["all", "全部"], ["projectile", "投射"], ["summon", "召唤"], ["modifier", "修饰"], ["trigger", "触发"]]:
			var sk_id := str(sk[0])
			var sb := Kit.button(str(sk[1]), 26)
			sb.disabled = (sub_filter == sk_id)
			sb.pressed.connect(func():
				sub_filter = sk_id
				call_deferred("_rebuild")
			)
			srow.add_child(sb)
		srow.add_child(Kit.label(" · 放入星级：", 13, Color("ffd369")))
		for st_lvl in [1, 2, 3]:
			var st_lbl := "%d★%s" % [st_lvl, flow.star_suffix(st_lvl)]
			var st_b := Kit.button(st_lbl, 26)
			st_b.disabled = (pick_star == st_lvl)
			st_b.pressed.connect(func():
				pick_star = st_lvl
				call_deferred("_rebuild")
			)
			srow.add_child(st_b)
		var boost_all := Kit.button("当前载匣全设此星", 26)
		boost_all.pressed.connect(func():
			var cnt := 0
			for raw_u in flow.chain:
				var u := str(raw_u)
				if u != "":
					for oi in flow.owned_links.size():
						if str(flow.owned_links[oi].get("uid", "")) == u:
							flow.owned_links[oi]["star"] = pick_star
							cnt += 1
							break
			status_line = "已将当前载匣内 %d 枚术式全部设为 %d★%s！" % [cnt, pick_star, flow.star_suffix(pick_star)]
			changed.emit()
			call_deferred("_rebuild")
		)
		srow.add_child(boost_all)
		add_child(srow)
	elif active_tab == "weapon":
		var wrow := Kit.row(6)
		wrow.add_child(Kit.label("底盘分类：", 13, Color("b7ad9e")))
		for ak in [["all", "全部"], ["revolver", "左轮"], ["gramophone", "留声机"], ["specimen_box", "标本箱"]]:
			var ak_id := str(ak[0])
			var wb := Kit.button(str(ak[1]), 26)
			wb.disabled = (sub_filter == ak_id)
			wb.pressed.connect(func():
				sub_filter = ak_id
				call_deferred("_rebuild")
			)
			wrow.add_child(wb)
		add_child(wrow)

	# 4. Items Grid inside ScrollContainer
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 355)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED

	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var list: Array = db.weapon_list if active_tab == "weapon" else (db.link_list if active_tab == "link" else db.passive_list)
	for raw in list:
		var item: Dictionary = raw
		var r := str(item.get("rarity", "white"))
		if rarity_filter != "all" and r != rarity_filter:
			continue
		if active_tab == "link" and sub_filter != "all" and str(item.get("spell_kind", "modifier")) != sub_filter:
			continue
		if active_tab == "weapon" and sub_filter != "all" and str(item.get("apparatus_type", "revolver")) != sub_filter:
			continue
		grid.add_child(_item_card(item, db))

	scroll.add_child(grid)
	add_child(scroll)


func _item_card(item: Dictionary, db: Content) -> Control:
	var iid := str(item.get("id", ""))
	var rarity := str(item.get("rarity", "white"))
	var equipped_pas := false
	if active_tab == "passive":
		for uid in flow.equipped_passives:
			if flow._passive_id(str(uid)) == iid:
				equipped_pas = true
				break

	var panel := Kit.card(equipped_pas, rarity)
	panel.custom_minimum_size = Vector2(246, 86)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	if active_tab == "weapon":
		GlossaryScript.bind_weapon_tooltip(panel, item, db)
	elif active_tab == "link":
		GlossaryScript.bind_link_tooltip(panel, item, db, {}, {}, pick_star)
	else:
		GlossaryScript.bind_passive_tooltip(panel, item, db)

	var row := Kit.row(6)
	if active_tab == "weapon":
		row.add_child(Kit.weapon_icon(item, 36))
	elif active_tab == "link":
		row.add_child(Kit.link_swatch(item, 34))
	else:
		row.add_child(Kit.passive_swatch(item, 34))

	var col := Kit.column(3)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var nm := Kit.label("[%s] %s" % [Kit.rarity_name(rarity), str(item.get("name", ""))], 13, Kit.rarity_color(rarity))
	nm.autowrap_mode = TextServer.AUTOWRAP_OFF
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(nm)

	var sub := ""
	if active_tab == "weapon":
		var aname := str(GlossaryScript.APPARATUS_INFO.get(str(item.get("apparatus_type", "")), {}).get("name", "载匣"))
		sub = "%s·%d槽·弹+%d·召+%d" % [aname.substr(0, 3), int(item.get("link_slots", 4)), int(item.get("extra_projectiles", 0)), int(item.get("extra_summons", 0))]
	elif active_tab == "link":
		sub = " · ".join(GlossaryScript.item_effect_lines(item, pick_star))
	else:
		sub = ("已激活·点击卸除" if equipped_pas else " · ".join(GlossaryScript.item_effect_lines(item, 1)))
	var sub_lbl := Kit.label(sub, 11, Color("d9d0c2"))
	sub_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	sub_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(sub_lbl)
	var spc := Control.new()
	spc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(spc)

	var act_btn := Kit.button(
		"放入/替换" if active_tab == "weapon" else ("装入载匣" if active_tab == "link" else ("已装备(点卸)" if equipped_pas else "装备遗物")),
		24
	)
	act_btn.pressed.connect(func(): _on_pick_item(item))
	col.add_child(act_btn)
	row.add_child(col)
	panel.add_child(row)
	return panel


func _on_pick_item(item: Dictionary) -> void:
	if flow == null:
		return
	var iid := str(item.get("id", ""))
	flow.phase = "prep"
	if active_tab == "weapon":
		var existing_idx := -1
		for idx in flow.carried_weapons.size():
			if str((flow.carried_weapons[idx] as Dictionary).get("id", "")) == iid:
				existing_idx = idx
				break
		if existing_idx >= 0:
			flow.switch_weapon_slot(existing_idx)
			status_line = "已切换至已有载匣 [%d]：%s" % [existing_idx + 1, str(item.get("name", ""))]
		elif flow.carried_weapons.size() < RunFlow.MAX_CARRIED_WEAPONS:
			flow.equip_new_weapon(iid, false)
			status_line = "已收入第 %d 武器位：%s（按 1–5 快切）" % [flow.carried_weapons.size(), str(item.get("name", ""))]
		else:
			flow.equip_new_weapon(iid, true)
			status_line = "已替换当前武器位为：%s" % str(item.get("name", ""))
	elif active_tab == "link":
		var uid := flow._add_link(iid, pick_star)
		if flow.equipped_link_count() < flow.chain_slot_cap():
			flow.equip_link(uid)
			status_line = "已装入【%s%s】(%d★) 至当前载匣空槽。" % [str(item.get("name", "")), flow.star_suffix(pick_star), pick_star]
		else:
			status_line = "当前载匣槽已满，【%s%s】已放入背包（按 Tab 可拖拽调整）。" % [str(item.get("name", "")), flow.star_suffix(pick_star)]
	else:
		var found_uid := ""
		for uid in flow.equipped_passives:
			if flow._passive_id(str(uid)) == iid:
				found_uid = str(uid)
				break
		if found_uid != "":
			flow._remove_passive(found_uid)
			status_line = "已卸除测试遗物：%s" % str(item.get("name", ""))
		else:
			var puid := flow._add_passive(iid)
			flow.toggle_passive(puid)
			status_line = "已激活测试遗物：%s" % str(item.get("name", ""))
	flow.phase = "battle"
	Kit.play_sfx("reward")
	changed.emit()
	call_deferred("_rebuild")


func _apply_preset(preset_id: String) -> void:
	if flow == null:
		return
	flow.phase = "prep"
	flow.carried_weapons.clear()
	flow.owned_links.clear()
	flow.active_weapon_index = 0
	var setups: Array = []
	match preset_id:
		"curved_laser":
			setups = [
				{"wid": "weapon_brass_gramophone", "links": ["link_guild_coin_die", "link_burnt_page", "link_thunder_bell_clapper", "link_ash_shard", "link_outer_corrupt_eye"]},
			]
			status_line = "已加载【弯曲追踪激光】流派：左键试射观察多段追踪弯曲射线与连锁雷弧！"
		"mirror_summon":
			setups = [
				{"wid": "weapon_living_specimen_box", "links": ["link_thunder_bell_clapper", "link_dark_tide_core", "link_crimson_pact_heart", "link_phase_mirror", "link_parasite_tick"]},
			]
			status_line = "已加载【血脉脐带神镜召唤链】流派：静止突刺触手连出导电血线，神镜再触发甲虫！"
		"blackhole_storm":
			setups = [
				{"wid": "weapon_brass_gramophone", "links": ["link_dark_inkstone", "link_thunder_bell_clapper", "link_void_conduit", "link_black_coral_spore", "link_burnt_page", "link_mirror_shard", "link_empty_vial", "link_amber_bell"]},
			]
			status_line = "已加载【深渊黑洞雷毒雨】流派：黑洞聚怪脉冲 + 裂变追踪 + 蛾子魂灵！"
		"p2_hijack_nuke":
			setups = [
				{"wid": "weapon_revolver_old", "links": ["link_anchor_projection", "link_burnt_page", "link_fanatic_echo", "link_heavenly_coordinates", "link_sanity_discharge", "link_aberration_overload", "link_dark_inkstone"]},
			]
			status_line = "已加载 Phase 2【锚点天罚倾泻】：原点劫持 + 暴击复读 + 清空畸变多轮大光区轰炸！"
		"p2_spirit_bomb":
			setups = [
				{"wid": "weapon_living_specimen_box", "links": ["link_dark_tide_core", "link_crimson_pact_heart", "link_blood_frenzy", "link_vessel_possession", "link_gravity_convergence", "link_auto_pulse_lantern", "link_burnt_page", "link_rear_mirror"]},
			]
			status_line = "已加载 Phase 2【脐带聚合脉灯】：血肉造物借壳 + 引力聚爆穿脐带二次分裂 + 自律脉灯与背向镜像！"
		_:
			setups = [
				{"wid": "weapon_revolver_old", "links": ["link_mirror_shard", "link_burnt_page", "link_salt_spike", "link_formula_scrap"]},
				{"wid": "weapon_keymaster_lantern", "links": ["link_thunder_bell_clapper", "link_burnt_page", "link_boiling_bile", "link_copper_pipe"]},
				{"wid": "weapon_brass_gramophone", "links": ["link_guild_coin_die", "link_ash_shard", "link_outer_corrupt_eye", "link_dark_inkstone"]},
				{"wid": "weapon_living_specimen_box", "links": ["link_thunder_bell_clapper", "link_dark_tide_core", "link_grafted_barrel", "link_burnt_page", "link_crimson_pact_heart"]},
				{"wid": "weapon_starless_carbine", "links": ["link_dark_inkstone", "link_black_coral_spore", "link_phase_mirror", "link_elder_corrupt_seal", "link_wax_seal", "link_mirror_anchor", "link_amber_bell", "link_parasite_tick"]},
			]
			status_line = "已加载 3 大底盘共 5 把满编载匣预设！含拟态复写/嫁接枪管/血脉脐带，按 1–5 快切实测。"

	for idx in setups.size():
		var sp: Dictionary = setups[idx]
		flow.equip_new_weapon(str(sp.wid), false)
		flow.switch_weapon_slot(idx)
		flow.clear_chain()
		for lid in sp.links:
			flow.equip_link(flow._add_link(str(lid)))
	flow.switch_weapon_slot(0)
	flow.phase = "battle"
	Kit.play_sfx("reward")
	changed.emit()
	call_deferred("_rebuild")
