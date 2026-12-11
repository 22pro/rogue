extends Control

const Kit = preload("res://scripts/ui/ui_kit.gd")
const GlossaryScript = preload("res://scripts/ui/glossary.gd")
const LoadoutPanelScript = preload("res://scripts/ui/loadout_panel.gd")

signal leave
signal start_ambush_battle

var flow: RunFlow
var selected_id := ""
var status_msg := ""
var show_loadout := false
var _sac_target_uid := ""
var _sac_fodder_uids: Array[String] = []


func setup(run: RunFlow) -> void:
	flow = run


func _ready() -> void:
	_rebuild()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if ke.keycode == KEY_TAB:
			get_viewport().set_input_as_handled()
			show_loadout = not show_loadout
			call_deferred("_rebuild")


func _rebuild() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()

	var box := Kit.page(self)
	var weapon := flow.current_weapon()

	var head := Kit.row(10)
	head.add_child(Kit.label(flow.room_type_label(flow.room_type), 30, Color("f0e2c4")))
	head.add_child(Kit.badge(flow.stage_label(), Color("e6c98a")))
	head.add_child(Kit.badge("生命 %d/%d" % [flow.hp, flow.max_hp()], Color("7dba8a")))
	head.add_child(Kit.badge("旧铜币 %d" % flow.coins, Color("e6c98a")))
	head.add_child(Kit.badge("残屑 %d" % int(flow.meta.get("scrap", 0)), Color("c8c0b4")))
	head.add_child(Kit.badge("%s（%d槽）" % [str(weapon.get("name", "")), flow.chain_slot_cap()], Color("d9d0c2")))
	var toggle_btn := Kit.button("收起武器链" if show_loadout else "调整武器链 / 背包", 36)
	toggle_btn.custom_minimum_size = Vector2(170, 36)
	toggle_btn.pressed.connect(func():
		show_loadout = not show_loadout
		call_deferred("_rebuild")
	)
	head.add_child(toggle_btn)
	if flow.room_type in ["rest", "shop", "forge"] or (flow.room_type == "reward" and flow.reward_room_mode in ["", "done"]) or (flow.room_type == "event" and flow.event_resolved and not flow.pending_event_ambush):
		var quick_leave := Kit.button("离场前进 →", 36)
		quick_leave.custom_minimum_size = Vector2(130, 36)
		quick_leave.pressed.connect(func(): leave.emit())
		head.add_child(quick_leave)
	box.add_child(head)

	if show_loadout:
		var l_panel := Kit.card(true, "blue")
		var loadout := LoadoutPanelScript.new()
		loadout.setup(flow, false)
		loadout.changed.connect(func(): call_deferred("_rebuild"))
		l_panel.add_child(loadout)
		box.add_child(l_panel)

	var shown_msg := status_msg
	if shown_msg == "" and flow.room_type == "event" and flow.event_note != "":
		shown_msg = flow.event_note
	if shown_msg != "":
		box.add_child(Kit.label(shown_msg, 15, Color("f2d08b")))

	match flow.room_type:
		"rest":
			_build_rest(box)
		"reward":
			_build_reward(box)
		"shop":
			_build_shop(box)
		"forge":
			_build_forge(box)
		"event":
			_build_event(box)
		_:
			box.add_child(_leave_button("继续前进"))


func _build_rest(box: VBoxContainer) -> void:
	box.add_child(Kit.label("火盆还留着余温。你可以选一项整备，并拆解包里多余的旧物。", 16, Color("d9d0c2")))
	var actions := Kit.row(12)

	var c1 := Kit.card(false, "green")
	var b1 := Kit.column(8)
	b1.add_child(Kit.label("喘息包扎", 20))
	b1.add_child(Kit.label("回复 35% 最大生命（至少 20 点）。", 14, Color("d9d0c2")))
	var btn1 := Kit.button("包扎回血", 40)
	btn1.disabled = flow.rest_used or flow.hp >= flow.max_hp()
	btn1.pressed.connect(func():
		status_msg = flow.rest_heal()
		call_deferred("_rebuild")
	)
	b1.add_child(btn1)
	c1.add_child(b1)
	actions.add_child(c1)

	var c2 := Kit.card(false, "blue")
	var b2 := Kit.column(8)
	b2.add_child(Kit.label("校调机括", 20))
	b2.add_child(Kit.label("为当前载匣永久附加 攻击冷却 -8% · 暴击 +4%（本局有效）。", 14, Color("d9d0c2")))
	var btn2 := Kit.button("校调机括", 40)
	btn2.disabled = flow.rest_used
	btn2.pressed.connect(func():
		status_msg = flow.rest_forge_weapon()
		call_deferred("_rebuild")
	)
	b2.add_child(btn2)
	c2.add_child(b2)
	actions.add_child(c2)

	var c3 := Kit.card(false, "purple")
	var b3 := Kit.column(8)
	b3.add_child(Kit.label("凿开卡口", 20))
	var w_locked := bool(flow.current_weapon().get("slot_locked", false))
	var expand_note := "当前载匣因禁忌特性封死了卡口。" if w_locked else "当前载匣术式槽 +1（上限 10 格）。"
	b3.add_child(Kit.label(expand_note, 14, Color("d9d0c2")))
	var btn_txt := "禁忌限槽" if w_locked else ("扩充 1 槽" if flow.chain_slot_cap() < 10 else "已达 10 槽上限")
	var btn3 := Kit.button(btn_txt, 40)
	btn3.disabled = flow.rest_used or w_locked or flow.chain_slot_cap() >= 10
	btn3.pressed.connect(func():
		status_msg = flow.rest_expand_slot()
		call_deferred("_rebuild")
	)
	b3.add_child(btn3)
	c3.add_child(b3)
	actions.add_child(c3)

	var c4 := Kit.card(false, "orange")
	var b4 := Kit.column(8)
	b4.add_child(Kit.label("灵光调谐", 20))
	b4.add_child(Kit.label("法术光区半径 +18% · 持续 +1.0 秒 · 本局畸变积攒 -10%。", 14, Color("d9d0c2")))
	var btn4 := Kit.button("校准提光核心", 40)
	btn4.disabled = flow.rest_used
	btn4.pressed.connect(func():
		status_msg = flow.rest_tune_lantern()
		call_deferred("_rebuild")
	)
	b4.add_child(btn4)
	c4.add_child(b4)
	actions.add_child(c4)
	box.add_child(actions)

	# 拆解区
	box.add_child(Kit.label("拆解多余物品（每件换得 +22 旧铜币 · +1 残屑）", 17, Color("f0e2c4")))
	box.add_child(_inventory_salvage(true))
	box.add_child(_leave_button("离开休息室 · 继续前进"))


func _build_reward(box: VBoxContainer) -> void:
	if flow.reward_room_mode != "":
		_build_legacy_flesh_altar_reward(box)
		return

	var min_r := flow.reward_room_min_rarity()
	var r_name := Kit.rarity_name(min_r)
	var header := Kit.row(10)
	header.add_child(Kit.label("秘宝祭坛 · 本间随机散落两件战利品（第 %d 层保底 %s 起）" % [flow.floor, r_name], 16, Color("d9d0c2")))
	var any_unclaimed := false
	for d in flow.reward_drops:
		if not bool((d as Dictionary).get("claimed", false)):
			any_unclaimed = true
			break
	if any_unclaimed:
		var take_all := Kit.button("一键全部拾取", 36)
		take_all.custom_minimum_size = Vector2(150, 36)
		take_all.pressed.connect(func():
			status_msg = flow.claim_all_reward_drops()
			Kit.play_sfx("reward")
			call_deferred("_rebuild")
		)
		header.add_child(take_all)
	box.add_child(header)

	var drops_row := Kit.row(14)
	drops_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for idx in flow.reward_drops.size():
		drops_row.add_child(_reward_drop_card(idx, flow.reward_drops[idx]))
	box.add_child(drops_row)

	if flow.reward_has_flesh_altar:
		var altar_card := Kit.card(false, "red")
		var a_row := Kit.row(12)
		var a_col := Kit.column(3)
		a_col.add_child(Kit.label("墙缝血肉祭坛（高危奇遇）", 17, Color("ff7875")))
		a_col.add_child(Kit.label("永久献祭 15% 生命上限，必出【铅封理智阀】或禁忌红阶【外神之肉】抉择！", 13, Color("d9d0c2")))
		a_row.add_child(a_col)
		var a_btn := Kit.button("献祭并开启", 38)
		a_btn.custom_minimum_size = Vector2(140, 38)
		a_btn.pressed.connect(func():
			if flow.choose_reward_room_option("flesh_altar"):
				status_msg = flow.reward_room_note
				call_deferred("_rebuild")
		)
		a_row.add_child(a_btn)
		altar_card.add_child(a_row)
		box.add_child(altar_card)

	box.add_child(_leave_button("离开秘宝祭坛 · 继续前进"))


func _reward_drop_card(index: int, entry: Dictionary) -> Control:
	var kind := str(entry.get("kind", "coins"))
	var claimed := bool(entry.get("claimed", false))
	var item: Dictionary = entry.get("item", {})
	var rarity := "orange" if kind == "coins" else str(item.get("rarity", "white"))
	var panel := Kit.card(false, "" if claimed else rarity)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size = Vector2(360, 210)
	var col := Kit.column(8)

	if kind == "coins":
		var amt := int(entry.get("coins", 45))
		var head := Kit.row(8)
		head.add_child(Kit.badge("随机金币", Color("ffd369")))
		head.add_child(Kit.label("+%d 枚旧铜币" % amt, 22, Color("ffd369")))
		col.add_child(head)
		col.add_child(Kit.label("祭坛石台上散落的一捧沉甸甸旧铜币，可在异界商店购买高阶秘宝。", 14, Color("d9d0c2")))
		var pick := Kit.button("已拾取" if claimed else "拾取 +%d 旧铜币" % amt, 38)
		pick.disabled = claimed
		pick.pressed.connect(func():
			status_msg = flow.claim_reward_drop(index, false)
			Kit.play_sfx("reward")
			call_deferred("_rebuild")
		)
		col.add_child(pick)
	else:
		var head := Kit.row(10)
		if kind == "weapon":
			head.add_child(Kit.weapon_icon(item, 48))
		elif kind == "link":
			head.add_child(Kit.link_swatch(item, 44))
		else:
			head.add_child(Kit.passive_swatch(item, 44))
		var t_col := Kit.column(3)
		t_col.add_child(GlossaryScript.category_badge(kind, item))
		var drop_star := clampi(int(item.get("star", 1)), 1, 3)
		var drop_sfx := flow.star_suffix(drop_star) if kind == "link" else ""
		t_col.add_child(Kit.label("[%s] %s%s" % [Kit.rarity_name(rarity), str(item.get("name", "")), drop_sfx], 19, Kit.rarity_color(rarity)))
		head.add_child(t_col)
		col.add_child(head)
		if kind == "weapon":
			GlossaryScript.bind_weapon_tooltip(panel, item, Kit.db())
		elif kind == "link":
			GlossaryScript.bind_link_tooltip(panel, item, Kit.db(), {}, {}, drop_star)
		else:
			GlossaryScript.bind_passive_tooltip(panel, item, Kit.db())

		if kind == "weapon":
			col.add_child(Kit.label("%d 槽 · 弹+%d · 召+%d · 间隔 %s · 暴 %s" % [
				int(item.get("link_slots", 4)),
				int(item.get("extra_projectiles", 0)),
				int(item.get("extra_summons", 0)),
				Kit.seconds(float(item.get("attack_interval", 1.0))),
				Kit.percent(float(item.get("crit_chance", 0.0))),
			], 14, Color("d9d0c2")))
			col.add_child(GlossaryScript.weapon_trait_pills(item, Kit.db()))
			col.add_child(GlossaryScript.build_effect_lines_box(GlossaryScript.weapon_lines(item), 13))
		else:
			col.add_child(GlossaryScript.build_effect_lines_box(GlossaryScript.item_effect_lines(item, drop_star if kind == "link" else 1), 13))
		col.add_child(Kit.label(str(item.get("flavor", "")), 12, Color("8e8999")))

		var act_row := Kit.row(8)
		var pick := Kit.button("已收下" if claimed else ("收下载匣" if kind == "weapon" else "拾取"), 38)
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pick.disabled = claimed
		pick.pressed.connect(func():
			status_msg = flow.claim_reward_drop(index, false)
			Kit.play_sfx("reward")
			call_deferred("_rebuild")
		)
		act_row.add_child(pick)
		if kind == "weapon" and not claimed:
			var salv := Kit.button("折换 +15 币", 38)
			salv.pressed.connect(func():
				status_msg = flow.claim_reward_drop(index, true)
				call_deferred("_rebuild")
			)
			act_row.add_child(salv)
		col.add_child(act_row)

	panel.add_child(col)
	return panel


func _build_legacy_flesh_altar_reward(box: VBoxContainer) -> void:
	if flow.reward_room_mode == "done":
		box.add_child(Kit.label(flow.reward_room_note if flow.reward_room_note != "" else "已收下此间遗物。", 20, Color("68cc7d")))
		box.add_child(_leave_button("离开秘宝祭坛 · 继续前进"))
		return

	if flow.reward_room_mode == "":
		var min_r := flow.reward_room_min_rarity()
		var r_name := Kit.rarity_name(min_r)
		var r_coins := flow.reward_room_coins()
		box.add_child(Kit.label("桌上摆着四只没上锁的盒子。第 %d 层保底品质为【%s】起，只能掀开其中一只。" % [flow.floor, r_name], 16, Color("d9d0c2")))
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 12)
		grid.add_theme_constant_override("v_separation", 10)
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(_reward_dir_card("兵械遗匣", "开启二选一武器掉落（%s起）。" % r_name, min_r, "weapon"))
		grid.add_child(_reward_dir_card("秘物连携箱", "开启三选一连携掉落（%s起）。" % r_name, min_r, "link"))
		grid.add_child(_reward_dir_card("遗物被动箱", "开启三选一被动掉落（%s起）。" % r_name, min_r, "passive"))
		grid.add_child(_reward_dir_card("旧铜币暗袋", "直接拿走 +%d 枚旧铜币，留着去异界商店选购。" % r_coins, "orange", "coins"))
		if flow.floor >= 2:
			grid.add_child(_reward_dir_card("墙缝血肉祭坛（高危奇遇）", "永久献祭 15% 生命上限，必出【铅封理智阀】或禁忌红阶【外神之肉】抉择！", "red", "flesh_altar"))
		box.add_child(grid)
		return

	if flow.reward_room_mode == "weapon":
		box.add_child(Kit.label("兵械遗匣 · 择一替换", 22, Color("f0e2c4")))
		var cards := Kit.row(12)
		for w in flow.weapon_choices:
			cards.add_child(_weapon_reward_card(w))
		box.add_child(cards)
		var pick_w := Kit.button("换上选中武器", 44)
		pick_w.disabled = selected_id == ""
		pick_w.pressed.connect(_pick_room_reward)
		box.add_child(pick_w)
		return

	if flow.reward_room_mode == "link" or flow.reward_room_mode == "passive":
		var is_pas := flow.reward_room_mode == "passive"
		box.add_child(Kit.label(("遗物被动箱 · 三选一" if is_pas else "秘物连携箱 · 三选一"), 22, Color("f0e2c4")))
		if flow.reward_room_note != "":
			box.add_child(Kit.label(flow.reward_room_note, 14, Color("ff7875")))
		var cards := Kit.row(12)
		var pool: Array = flow.passive_choices if is_pas else flow.link_choices
		for item in pool:
			cards.add_child(_link_choice_card(item, is_pas))
		box.add_child(cards)
		var pick_l := Kit.button("收入行囊", 44)
		pick_l.disabled = selected_id == ""
		pick_l.pressed.connect(_pick_room_reward)
		box.add_child(pick_l)


func _build_shop(box: VBoxContainer) -> void:
	var bar := Kit.row(10)
	bar.add_child(Kit.label("各类别分区陈列于单页（悬停商品看完整词条 · 已取消典当，多余术式请前往血肉熔炉重铸）。", 14, Color("d9d0c2")))
	var ref_btn := Kit.button("刷新全部货架（%d 旧铜币）" % flow.shop_refresh_cost, 32)
	ref_btn.disabled = flow.coins < flow.shop_refresh_cost
	ref_btn.pressed.connect(func():
		status_msg = flow.shop_refresh()
		call_deferred("_rebuild")
	)
	bar.add_child(ref_btn)
	box.add_child(bar)

	var buckets := {
		"weapon": [],
		"link": [],
		"passive": [],
		"potion": [],
	}
	for index in flow.shop_items.size():
		var k := str((flow.shop_items[index] as Dictionary).get("kind", "potion"))
		if not buckets.has(k):
			k = "potion"
		(buckets[k] as Array).append(index)

	# 1280×720 单页无滚动：三列分区展示（左：武器+药水；中：术式；右：遗物）
	var cols_row := Kit.row(12)
	cols_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var col_left := Kit.column(6)
	col_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not (buckets["weapon"] as Array).is_empty():
		col_left.add_child(Kit.label("【武器载匣区】", 15, Color("ffd369")))
		for s_idx in buckets["weapon"]:
			col_left.add_child(_shop_card(int(s_idx), flow.shop_items[int(s_idx)]))
	if not (buckets["potion"] as Array).is_empty():
		col_left.add_child(Kit.label("【战地补给区】", 15, Color("68cc7d")))
		for s_idx in buckets["potion"]:
			col_left.add_child(_shop_card(int(s_idx), flow.shop_items[int(s_idx)]))
	cols_row.add_child(col_left)

	var col_mid := Kit.column(6)
	col_mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col_mid.add_child(Kit.label("【槽内术式区】", 15, Color("9cc4ff")))
	for s_idx in buckets["link"]:
		col_mid.add_child(_shop_card(int(s_idx), flow.shop_items[int(s_idx)]))
	cols_row.add_child(col_mid)

	var col_right := Kit.column(6)
	col_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col_right.add_child(Kit.label("【常驻遗物区】", 15, Color("d475ff")))
	for s_idx in buckets["passive"]:
		col_right.add_child(_shop_card(int(s_idx), flow.shop_items[int(s_idx)]))
	cols_row.add_child(col_right)

	box.add_child(cols_row)


func _shop_card(index: int, entry: Dictionary) -> Control:
	var kind := str(entry.get("kind", ""))
	var item: Dictionary = entry.get("item", {})
	var rarity := str(item.get("rarity", "white"))
	var price := int(entry.get("price", 0))
	var sold := bool(entry.get("sold", false))
	var l_star := clampi(int(item.get("star", 1)), 1, 3)
	var panel := Kit.card(false, "" if sold else rarity)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var st := panel.get_theme_stylebox("panel") as StyleBoxFlat
	if st != null:
		st.set_content_margin_all(8)
	if kind == "weapon":
		GlossaryScript.bind_weapon_tooltip(panel, item, Kit.db())
	elif kind == "link":
		GlossaryScript.bind_link_tooltip(panel, item, Kit.db(), {}, {}, l_star)
	elif kind == "passive":
		GlossaryScript.bind_passive_tooltip(panel, item, Kit.db())
	else:
		panel.tooltip_text = str(item.get("effect_text", "战地补给"))
	var body := Kit.column(4)
	var top := Kit.row(8)
	if kind == "weapon":
		top.add_child(Kit.weapon_icon(item, 38))
	elif kind == "link":
		top.add_child(Kit.link_swatch(item, 36))
	elif kind == "passive":
		top.add_child(Kit.passive_swatch(item, 36))
	else:
		top.add_child(Kit.badge("药剂", Color("68cc7d")))
	var t_col := Kit.column(2)
	var tag_r := Kit.row(4)
	tag_r.add_child(GlossaryScript.category_badge(kind, item))
	if kind == "link" and l_star > 1:
		tag_r.add_child(Kit.badge("%d★%s" % [l_star, flow.star_suffix(l_star)], Color("ffd369")))
	t_col.add_child(tag_r)
	var star_txt := flow.star_suffix(l_star) if kind == "link" else ""
	t_col.add_child(Kit.label("[%s] %s%s" % [Kit.rarity_name(rarity), str(item.get("name", "")), star_txt], 14, Kit.rarity_color(rarity)))
	var detail := str(item.get("action_text", item.get("effect_text", item.get("trait_text", ""))))
	if kind == "weapon":
		detail = "%d槽 · 弹+%d · 召+%d · 间隔%s" % [
			int(item.get("link_slots", 4)),
			int(item.get("extra_projectiles", 0)),
			int(item.get("extra_summons", 0)),
			Kit.seconds(float(item.get("attack_interval", 1.0))),
		]
	var d_lbl := Kit.label(detail, 12, Color("e8dfd0"))
	d_lbl.custom_minimum_size = Vector2(0, 34)
	t_col.add_child(d_lbl)
	top.add_child(t_col)
	body.add_child(top)
	if kind == "weapon":
		body.add_child(GlossaryScript.weapon_trait_pills(item, Kit.db()))
	elif kind == "link" or kind == "passive":
		body.add_child(GlossaryScript.item_tags_row(item, Kit.db()))
	var buy := Kit.button("已售出" if sold else "购买（%d 铜币）" % price, 30)
	buy.disabled = sold or flow.coins < price
	buy.pressed.connect(func():
		status_msg = flow.shop_buy(index)
		call_deferred("_rebuild")
	)
	body.add_child(buy)
	panel.add_child(body)
	return panel


func _build_forge(box: VBoxContainer) -> void:
	# Sanitize sacrifice selection against live owned_links
	var owned_by_uid := {}
	for e_raw in flow.owned_links:
		var ed: Dictionary = e_raw
		owned_by_uid[str(ed.get("uid", ""))] = ed
	if _sac_target_uid != "" and (not owned_by_uid.has(_sac_target_uid) or int(owned_by_uid[_sac_target_uid].get("star", 1)) >= 3):
		_sac_target_uid = ""
		_sac_fodder_uids.clear()
	var valid_fodders: Array[String] = []
	for fuid in _sac_fodder_uids:
		if fuid != _sac_target_uid and owned_by_uid.has(fuid):
			valid_fodders.append(fuid)
	_sac_fodder_uids = valid_fodders

	var note_txt := flow.forge_note if flow.forge_note != "" else "血肉熔炉：同名同星 ×3 现已支持随身自动升星；在此可定向献祭 2 枚同阶及以上术式助主术式升 1★（每间限 2 次），或耗费固定铜币同阶重铸。"
	box.add_child(Kit.label(note_txt, 14, Color("e6c98a")))
	var cols := Kit.row(14)
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	# Left: Targeted Sacrifice Upgrade (max 2/room)
	var left_panel := Kit.card(false, "purple")
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_panel.size_flags_stretch_ratio = 0.95
	var left_col := Kit.column(8)
	var max_sac := int(Kit.db().balance.get("forge_max_sacrifices", 2))
	left_col.add_child(Kit.label("【定向献祭升星（余 %d / %d 次）】" % [flow.forge_sacrifices_left, max_sac], 18, Color("ffd369")))
	left_col.add_child(Kit.label("选 1 枚主术式（1★/2★），献祭 2 枚同品阶或更高品阶的术式使其直升 1★（2★=1.65× / 3★=2.60×）。", 12, Color("b7ad9e")))

	if _sac_target_uid != "" and owned_by_uid.has(_sac_target_uid):
		var td: Dictionary = owned_by_uid[_sac_target_uid]
		var tdef := Kit.db().link(str(td.get("id", "")))
		var tstar := clampi(int(td.get("star", 1)), 1, 2)
		var tr := str(tdef.get("rarity", "white"))
		var target_box := Kit.card(true, tr)
		var t_row := Kit.row(8)
		t_row.add_child(Kit.link_swatch(tdef, 32))
		var tc_col := Kit.column(2)
		tc_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tc_col.add_child(Kit.label("主术式：[%s] %s%s → %d★%s" % [Kit.rarity_name(tr), str(tdef.get("name", "")), flow.star_suffix(tstar), tstar + 1, flow.star_suffix(tstar + 1)], 14, Kit.rarity_color(tr)))
		tc_col.add_child(Kit.label("已选祭品：%d / 2（须同阶及以上，不含自身）" % _sac_fodder_uids.size(), 12, Color("68cc7d") if _sac_fodder_uids.size() == 2 else Color("e6c98a")))
		t_row.add_child(tc_col)
		var cancel_btn := Kit.button("换主术式", 30)
		cancel_btn.pressed.connect(func():
			_sac_target_uid = ""
			_sac_fodder_uids.clear()
			call_deferred("_rebuild")
		)
		t_row.add_child(cancel_btn)
		var exec_btn := Kit.button("献祭升星", 30)
		exec_btn.disabled = flow.forge_sacrifices_left <= 0 or _sac_fodder_uids.size() != 2
		exec_btn.pressed.connect(func():
			var res := flow.forge_sacrifice_upgrade(_sac_target_uid, _sac_fodder_uids[0], _sac_fodder_uids[1])
			status_msg = str(res.get("message", ""))
			_sac_target_uid = ""
			_sac_fodder_uids.clear()
			Kit.play_sfx("reward")
			call_deferred("_rebuild")
		)
		t_row.add_child(exec_btn)
		target_box.add_child(t_row)
		left_col.add_child(target_box)

	var sac_scroll := ScrollContainer.new()
	sac_scroll.custom_minimum_size = Vector2(0, 345 if _sac_target_uid != "" else 430)
	sac_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var sac_list := Kit.column(5)
	var target_r_idx := -1
	if _sac_target_uid != "" and owned_by_uid.has(_sac_target_uid):
		var t_def2 := Kit.db().link(str(owned_by_uid[_sac_target_uid].get("id", "")))
		target_r_idx = LootSystem.rarity_index(str(t_def2.get("rarity", "white")))
	var shown_rows := 0
	for entry in flow.owned_links:
		var uid := str(entry.get("uid", ""))
		var lid := str(entry.get("id", ""))
		var lstar := clampi(int(entry.get("star", 1)), 1, 3)
		var ldef := Kit.db().link(lid)
		var r := str(ldef.get("rarity", "white"))
		if _sac_target_uid == "":
			if lstar >= 3:
				continue
		else:
			if uid == _sac_target_uid:
				continue
			if LootSystem.rarity_index(r) < target_r_idx:
				continue
		shown_rows += 1
		var loc := flow._find_equipped_slot(uid)
		var loc_txt := "背包"
		if not loc.is_empty():
			var wi := int(loc.get("w_idx", 0))
			loc_txt = ("主载匣 #%d" % (int(loc.get("slot_idx", 0)) + 1)) if wi == flow.active_weapon_index else ("载匣[%d] #%d" % [wi + 1, int(loc.get("slot_idx", 0)) + 1])
		var is_picked_fodder := _sac_fodder_uids.has(uid)
		var s_card := Kit.card(is_picked_fodder, r)
		var sst := s_card.get_theme_stylebox("panel") as StyleBoxFlat
		if sst != null:
			sst.set_content_margin_all(6)
		GlossaryScript.bind_link_tooltip(s_card, ldef, Kit.db(), {}, {}, lstar)
		var s_row := Kit.row(8)
		s_row.add_child(Kit.link_swatch(ldef, 28))
		var sl_col := Kit.column(1)
		sl_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl_col.add_child(Kit.label("[%s · %s] %s%s" % [Kit.rarity_name(r), loc_txt, str(ldef.get("name", "")), flow.star_suffix(lstar)], 13, Kit.rarity_color(r)))
		sl_col.add_child(Kit.label(" · ".join(GlossaryScript.item_effect_lines(ldef, lstar)), 11, Color("b7ad9e")))
		s_row.add_child(sl_col)
		if _sac_target_uid == "":
			var pick_t_btn := Kit.button("选为主槽", 28)
			pick_t_btn.custom_minimum_size = Vector2(88, 28)
			pick_t_btn.disabled = flow.forge_sacrifices_left <= 0
			pick_t_btn.pressed.connect(func():
				_sac_target_uid = uid
				_sac_fodder_uids.clear()
				call_deferred("_rebuild")
			)
			s_row.add_child(pick_t_btn)
		else:
			var f_btn := Kit.button("✓ 已作祭品" if is_picked_fodder else "选作祭品", 28)
			f_btn.custom_minimum_size = Vector2(96, 28)
			f_btn.disabled = (not is_picked_fodder) and (_sac_fodder_uids.size() >= 2 or flow.forge_sacrifices_left <= 0)
			f_btn.pressed.connect(func():
				if _sac_fodder_uids.has(uid):
					_sac_fodder_uids.erase(uid)
				elif _sac_fodder_uids.size() < 2:
					_sac_fodder_uids.append(uid)
				call_deferred("_rebuild")
			)
			s_row.add_child(f_btn)
		s_card.add_child(s_row)
		sac_list.add_child(s_card)
	if shown_rows == 0:
		sac_list.add_child(Kit.label("暂无符合条件的术式。" if _sac_target_uid == "" else "背包及载匣中没有同阶及以上的可献祭术式。", 13, Color("8d8794")))
	sac_scroll.add_child(sac_list)
	left_col.add_child(sac_scroll)
	left_panel.add_child(left_col)
	cols.add_child(left_panel)

	# Right: Fixed-coin Reforge (max 7/room)
	var right_panel := Kit.card(false, "orange")
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.size_flags_stretch_ratio = 1.05
	var right_col := Kit.column(8)
	var max_rf := int(Kit.db().balance.get("forge_max_reforges", 7))
	right_col.add_child(Kit.label("【同阶固定铜币重铸（余 %d / %d 次）】" % [flow.forge_reforges_left, max_rf], 18, Color("ff9c42")))
	right_col.add_child(Kit.label("白10 / 绿16 / 蓝26 / 紫40 / 橙60 / 红90 铜币（不随次数涨价）。保持原星级与槽位，随机重铸为同品阶不同术式。", 12, Color("b7ad9e")))
	var rf_scroll := ScrollContainer.new()
	rf_scroll.custom_minimum_size = Vector2(0, 430)
	rf_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var rf_list := Kit.column(5)
	for entry in flow.owned_links:
		var uid := str(entry.get("uid", ""))
		var lid := str(entry.get("id", ""))
		var lstar := clampi(int(entry.get("star", 1)), 1, 3)
		var ldef := Kit.db().link(lid)
		var r := str(ldef.get("rarity", "white"))
		var price := flow.forge_reforge_price_for(uid)
		var loc := flow._find_equipped_slot(uid)
		var loc_txt := "背包"
		if not loc.is_empty():
			var wi := int(loc.get("w_idx", 0))
			loc_txt = ("主载匣 #%d" % (int(loc.get("slot_idx", 0)) + 1)) if wi == flow.active_weapon_index else ("载匣[%d] #%d" % [wi + 1, int(loc.get("slot_idx", 0)) + 1])
		var row_card := Kit.card(false, r)
		var rst := row_card.get_theme_stylebox("panel") as StyleBoxFlat
		if rst != null:
			rst.set_content_margin_all(6)
		GlossaryScript.bind_link_tooltip(row_card, ldef, Kit.db(), {}, {}, lstar)
		var r_box := Kit.row(8)
		r_box.add_child(Kit.link_swatch(ldef, 28))
		var rl_col := Kit.column(1)
		rl_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rl_col.add_child(Kit.label("[%s · %s] %s%s" % [Kit.rarity_name(r), loc_txt, str(ldef.get("name", "")), flow.star_suffix(lstar)], 13, Kit.rarity_color(r)))
		rl_col.add_child(Kit.label(" · ".join(GlossaryScript.item_effect_lines(ldef, lstar)), 11, Color("b7ad9e")))
		r_box.add_child(rl_col)
		var rf_btn := Kit.button("重铸 (%d币)" % price, 30)
		rf_btn.custom_minimum_size = Vector2(104, 30)
		rf_btn.disabled = flow.forge_reforges_left <= 0 or flow.coins < price
		rf_btn.pressed.connect(func():
			var res := flow.forge_reforge_link(uid)
			status_msg = str(res.get("message", ""))
			Kit.play_sfx("reward")
			call_deferred("_rebuild")
		)
		r_box.add_child(rf_btn)
		row_card.add_child(r_box)
		rf_list.add_child(row_card)
	rf_scroll.add_child(rf_list)
	right_col.add_child(rf_scroll)
	right_panel.add_child(right_col)
	cols.add_child(right_panel)

	box.add_child(cols)


func _inventory_salvage(is_rest: bool) -> Control:
	var panel := Kit.card(false, "")
	var col := Kit.column(4)
	var has_any := false
	for item in flow.owned_links:
		var uid := str(item.uid)
		if flow.chain.has(uid):
			continue
		has_any = true
		var data := Kit.db().link(str(item.id))
		var r := str(data.get("rarity", "white"))
		var row := Kit.row(8)
		row.add_child(Kit.link_swatch(data, 26))
		row.add_child(Kit.label("[%s] %s · %s" % [Kit.rarity_name(r), str(data.name), str(data.effect_text)], 13, Kit.rarity_color(r)))
		var btn := Kit.button("拆解" if is_rest else "典当", 28)
		btn.custom_minimum_size = Vector2(74, 28)
		btn.pressed.connect(func():
			status_msg = flow.rest_salvage("link", uid) if is_rest else flow.shop_sell("link", uid)
			call_deferred("_rebuild")
		)
		row.add_child(btn)
		col.add_child(row)
	if not has_any:
		col.add_child(Kit.label("背包里暂无未装备的多余术式。", 13, Color("8d8794")))
	panel.add_child(col)
	return panel


func _reward_dir_card(title: String, desc: String, rarity: String, option: String) -> Control:
	var panel := Kit.card(false, rarity)
	var body := Kit.column(8)
	body.add_child(Kit.label(title, 20, Kit.rarity_color(rarity)))
	body.add_child(Kit.label(desc, 14, Color("d9d0c2")))
	var btn := Kit.button("掀开这一只", 40)
	btn.pressed.connect(func():
		if flow.choose_reward_room_option(option):
			status_msg = flow.reward_room_note
			call_deferred("_rebuild")
	)
	body.add_child(btn)
	panel.add_child(body)
	return panel


func _weapon_reward_card(w: Dictionary) -> Control:
	var wid := str(w.get("id", ""))
	var r := str(w.get("rarity", "white"))
	var panel := Kit.card(wid == selected_id, r)
	panel.tooltip_text = GlossaryScript.weapon_tooltip(w, Kit.db())
	var body := Kit.column(6)
	var head := Kit.row(8)
	head.add_child(Kit.weapon_icon(w, 44))
	var col := Kit.column(2)
	col.add_child(GlossaryScript.category_badge("weapon", w))
	col.add_child(Kit.label("[%s] %s（%d 槽）" % [Kit.rarity_name(r), str(w.get("name", "")), int(w.get("link_slots", 4))], 18, Kit.rarity_color(r)))
	head.add_child(col)
	body.add_child(head)
	body.add_child(Kit.label("弹+%d · 召+%d · 间隔 %s · 暴 %s" % [
		int(w.get("extra_projectiles", 0)),
		int(w.get("extra_summons", 0)),
		Kit.seconds(float(w.attack_interval)),
		Kit.percent(float(w.crit_chance)),
	], 14))
	body.add_child(GlossaryScript.weapon_trait_pills(w, Kit.db()))
	var mark := Kit.button("已选中" if wid == selected_id else "选中", 36)
	mark.pressed.connect(func():
		selected_id = wid
		call_deferred("_rebuild")
	)
	body.add_child(mark)
	panel.add_child(body)
	return panel


func _link_choice_card(item: Dictionary, is_passive := false) -> Control:
	var id := str(item.get("id", ""))
	var r := str(item.get("rarity", "white"))
	var panel := Kit.card(id == selected_id, r)
	var body := Kit.column(6)
	var line := Kit.row(8)
	line.add_child(Kit.passive_swatch(item, 32) if is_passive else Kit.link_swatch(item, 32))
	line.add_child(Kit.label("[%s] %s" % [Kit.rarity_name(r), str(item.get("name", ""))], 18, Kit.rarity_color(r)))
	if not is_passive:
		var sk := str(item.get("spell_kind", ""))
		if GlossaryScript.SPELL_KIND_INFO.has(sk):
			var skd: Dictionary = GlossaryScript.SPELL_KIND_INFO[sk]
			line.add_child(Kit.badge(str(skd.name), Color(str(skd.color))))
	body.add_child(line)
	body.add_child(GlossaryScript.item_tags_row(item, Kit.db()))
	var desc_txt := str(item.get("action_text", item.get("effect_text", ""))) if not is_passive else str(item.get("effect_text", ""))
	body.add_child(Kit.label(desc_txt, 14, Color("f3ecdf")))
	body.add_child(Kit.label(str(item.get("flavor", "")), 13, Color("b7ad9e")))
	var mark := Kit.button("已选中" if id == selected_id else "选中", 36)
	mark.pressed.connect(func():
		selected_id = id
		call_deferred("_rebuild")
	)
	body.add_child(mark)
	panel.add_child(body)
	return panel


func _pick_room_reward() -> void:
	if selected_id == "":
		return
	if flow.pick_room_reward(selected_id):
		selected_id = ""
		status_msg = flow.reward_room_note
		call_deferred("_rebuild")


func _build_event(box: VBoxContainer) -> void:
	var ev := flow.current_event()
	if ev.is_empty():
		box.add_child(_leave_button("继续前进 →"))
		return
	var intro := Kit.card(false, "purple")
	var ic := Kit.column(6)
	var h_row := Kit.row(8)
	h_row.add_child(Kit.badge("深廊奇遇", Color("b48cff")))
	h_row.add_child(Kit.label(str(ev.get("name", "未知事件")), 22, Color("f0e2c4")))
	ic.add_child(h_row)
	var d_lbl := Kit.label(str(ev.get("desc", "")), 15, Color("d9d0c2"))
	d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ic.add_child(d_lbl)
	intro.add_child(ic)
	box.add_child(intro)

	if not flow.event_resolved:
		var ca: Dictionary = ev.get("choice_a", {})
		var cb: Dictionary = ev.get("choice_b", {})
		var opt_row := Kit.row(12)
		opt_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for spec in [{"key": "a", "dict": ca, "border": "orange", "col": Color("ff9f5a")}, {"key": "b", "dict": cb, "border": "blue", "col": Color("7cc4ff")}]:
			var sd: Dictionary = spec
			var cd: Dictionary = sd.dict
			var card := Kit.card(false, str(sd.border))
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var col := Kit.column(8)
			col.add_child(Kit.label(str(cd.get("label", "")), 19, sd.col as Color))
			var det := Kit.label(str(cd.get("detail", "")), 14, Color("e6dccb"))
			det.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			col.add_child(det)
			var key_str := str(sd.key)
			var btn := Kit.button("做出此抉择", 42)
			btn.pressed.connect(func():
				status_msg = flow.choose_event_option(key_str)
				call_deferred("_rebuild")
			)
			col.add_child(btn)
			card.add_child(col)
			opt_row.add_child(card)
		box.add_child(opt_row)
	elif flow.pending_event_ambush:
		var fight_btn := Kit.button("迎战异形体（胜出解锁铁箱奖池） →", 48)
		fight_btn.pressed.connect(func(): start_ambush_battle.emit())
		box.add_child(fight_btn)
	else:
		box.add_child(_leave_button("继续深入 →"))


func _leave_button(text: String) -> Button:
	var btn := Kit.button(text, 44)
	btn.pressed.connect(func(): leave.emit())
	return btn
