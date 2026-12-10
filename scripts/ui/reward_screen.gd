extends Control

const Kit = preload("res://scripts/ui/ui_kit.gd")
const GlossaryScript = preload("res://scripts/ui/glossary.gd")

signal advance

var flow: RunFlow
var selected_id := ""


func setup(run: RunFlow) -> void:
	flow = run


func _ready() -> void:
	_rebuild()


func _rebuild() -> void:
	for child in get_children():
		child.free()
	var box := Kit.page(self)
	var weapon := flow.current_weapon()

	var header := Kit.row(12)
	header.add_child(Kit.weapon_icon(weapon, 56))
	var titles := Kit.column(4)
	match flow.phase:
		"route_choice":
			titles.add_child(Kit.label("二选一选路", 28, Color("f0e2c4")))
			titles.add_child(Kit.label("前方的走廊分成两扇门，结合随身铜币与血量决定下一间去向。", 15, Color("d9d0c2")))
		"reward_next":
			titles.add_child(Kit.label("整备完毕", 28, Color("f0e2c4")))
			var next_note := "本间战利品已收入行囊，准备推进下一间。"
			if flow.is_floor_end():
				next_note = "第 %d 层 Boss 已倒下！继续查看本层结算。" % flow.floor
			titles.add_child(Kit.label(next_note, 15, Color("d9d0c2")))
		"reward_weapon":
			titles.add_child(Kit.label("发现独立武器匣", 28, Color("f0e2c4")))
			titles.add_child(Kit.label("武器掉落与连携/被动不冲突，可替换手中武器或折换铜币。", 15, Color("b7ad9e")))
		"reward_passive":
			titles.add_child(Kit.label("被动三选一", 28, Color("f0e2c4")))
			titles.add_child(Kit.label("精英 / Boss 专属：必须选取 1 件被动遗物（同屏不重复）。", 15, Color("b7ad9e")))
		_:
			titles.add_child(Kit.label("连携三选一", 28, Color("f0e2c4")))
			titles.add_child(Kit.label("必须选取 1 件连携部件（同屏三张不重复）。", 15, Color("b7ad9e")))

	var notice_row := Kit.row(8)
	if flow.scrap_notice > 0:
		notice_row.add_child(Kit.badge("残屑 +%d" % flow.scrap_notice, Color("f2d08b")))
	if flow.coins_notice > 0:
		notice_row.add_child(Kit.badge("旧铜币 +%d" % flow.coins_notice, Color("e6c98a")))
	notice_row.add_child(Kit.badge("生命 %d/%d" % [flow.hp, flow.max_hp()], Color("7dba8a")))
	notice_row.add_child(Kit.badge("旧铜币 %d" % flow.coins, Color("e6c98a")))
	notice_row.add_child(Kit.badge("残屑 %d" % int(flow.meta.get("scrap", 0)), Color("c8c0b4")))
	notice_row.add_child(Kit.badge("当前武器：%s（%d槽）" % [str(weapon.get("name", "")), flow.chain_slot_cap()], Color("d9d0c2")))
	titles.add_child(notice_row)
	header.add_child(titles)
	box.add_child(header)

	if flow.phase == "route_choice":
		var routes := Kit.row(14)
		for index in flow.route_choices.size():
			routes.add_child(_route_card(index, str(flow.route_choices[index])))
		box.add_child(routes)
		return

	if flow.phase == "reward_next":
		var next_btn := Kit.button("继续深入走廊", 46)
		next_btn.pressed.connect(func():
			flow.next_stage()
			advance.emit()
		)
		box.add_child(next_btn)
		return

	if flow.phase == "reward_weapon":
		_build_weapon_offer(box, weapon)
		return

	var is_passive := flow.phase == "reward_passive"
	var choices: Array = flow.passive_choices if is_passive else flow.link_choices
	var cards := Kit.row(12)
	for item in choices:
		cards.add_child(_choice(item, is_passive))
	box.add_child(cards)

	var act_row := Kit.row(12)
	var pick := Kit.button("确认选取", 46)
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick.disabled = selected_id == ""
	pick.pressed.connect(_pick)
	act_row.add_child(pick)

	var rr_left := flow.reward_rerolls_left
	var rr_max := flow.max_reward_rerolls()
	var rr_cost := flow.reward_reroll_cost()
	var rr_txt := "刷新三选一（%d 铜币 · 剩 %d/%d 次）" % [rr_cost, rr_left, rr_max] if rr_left > 0 else "本轮刷新次数已用完（上限 %d 次）" % rr_max
	var rr_btn := Kit.button(rr_txt, 46)
	rr_btn.disabled = not flow.can_reroll_reward()
	rr_btn.pressed.connect(func():
		if flow.reroll_current_reward():
			Kit.play_sfx("reward")
			selected_id = ""
			call_deferred("_rebuild")
	)
	act_row.add_child(rr_btn)
	box.add_child(act_row)


func _build_weapon_offer(box: VBoxContainer, cur_weapon: Dictionary) -> void:
	var cur_panel := Kit.card(false, str(cur_weapon.get("rarity", "white")))
	var cur_row := Kit.row(10)
	cur_row.add_child(Kit.weapon_icon(cur_weapon, 44))
	cur_row.add_child(Kit.label("当前主载匣：[%s] %s · %d 槽 · 弹+%d · 召+%d · 间隔 %s · 特性：%s" % [
		Kit.rarity_name(str(cur_weapon.get("rarity", "white"))),
		str(cur_weapon.get("name", "")),
		flow.chain_slot_cap(),
		int(cur_weapon.get("extra_projectiles", 0)),
		int(cur_weapon.get("extra_summons", 0)),
		Kit.seconds(float(cur_weapon.get("attack_interval", 1.0))),
		str(cur_weapon.get("trait_text", "")),
	], 14, Color("e8dfd0")))
	cur_panel.add_child(cur_row)
	box.add_child(cur_panel)

	var cur_slots := flow.chain_slot_cap()
	var w_row := Kit.row(12)
	for w in flow.weapon_choices:
		var wid := str(w.get("id", ""))
		var rarity := str(w.get("rarity", "white"))
		var w_locked := bool(w.get("slot_locked", false))
		var w_slots := clampi(int(w.get("link_slots", 4)), 4, 10) if w_locked else clampi(int(w.get("link_slots", 4)) + flow.bonus_slots_for(wid), 4, 10)
		var diff := w_slots - cur_slots
		var slot_txt := "槽位 %d → %d" % [cur_slots, w_slots]
		if diff > 0:
			slot_txt += " (+%d)" % diff
		elif diff < 0:
			slot_txt += " (%d，多余连携退回背包)" % diff

		var panel := Kit.card(wid == selected_id, rarity)
		panel.custom_minimum_size = Vector2(320, 230)
		panel.tooltip_text = GlossaryScript.weapon_tooltip(w, Kit.db())
		var body := Kit.column(7)
		var head := Kit.row(8)
		head.add_child(Kit.weapon_icon(w, 48))
		var t_col := Kit.column(2)
		var b_row := Kit.row(6)
		b_row.add_child(GlossaryScript.category_badge("weapon", w))
		b_row.add_child(Kit.badge(Kit.rarity_name(rarity), Kit.rarity_color(rarity)))
		b_row.add_child(Kit.badge(slot_txt, Color("e6c98a")))
		if w_locked:
			b_row.add_child(Kit.badge("禁忌限槽", Color("ff7875")))
		t_col.add_child(b_row)
		t_col.add_child(Kit.label(str(w.get("name", "")), 20, Kit.rarity_color(rarity)))
		head.add_child(t_col)
		body.add_child(head)

		body.add_child(Kit.label("额外弹道 +%d · 额外召唤 +%d · 间隔 %s · 暴击 %s" % [
			int(w.get("extra_projectiles", 0)),
			int(w.get("extra_summons", 0)),
			Kit.seconds(float(w.get("attack_interval", 1.0))),
			Kit.percent(float(w.get("crit_chance", 0.0))),
		], 15, Color("f3ecdf")))
		body.add_child(GlossaryScript.weapon_trait_pills(w, Kit.db()))
		body.add_child(Kit.label(str(w.get("flavor", "")), 13, Color("b7ad9e")))
		var mark := Kit.button("已选中此武器" if wid == selected_id else "选择此武器", 38)
		mark.pressed.connect(_select.bind(wid))
		body.add_child(mark)
		panel.add_child(body)
		w_row.add_child(panel)
	box.add_child(w_row)

	var actions := Kit.row(12)
	var equip_btn := Kit.button("收入/换上选中武器", 44)
	equip_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	equip_btn.disabled = selected_id == ""
	equip_btn.pressed.connect(_pick)
	var rr_left_w := flow.reward_rerolls_left
	var rr_max_w := flow.max_reward_rerolls()
	var rr_cost_w := flow.reward_reroll_cost()
	var rr_w := Kit.button(("刷新载匣（%d 铜币 · %d/%d）" % [rr_cost_w, rr_left_w, rr_max_w]) if rr_left_w > 0 else ("刷新已用完（上限 %d）" % rr_max_w), 44)
	rr_w.disabled = not flow.can_reroll_reward()
	rr_w.pressed.connect(func():
		var res := flow.reroll_current_reward()
		if bool(res.get("ok", false)):
			Kit.play_sfx("reward")
			selected_id = ""
			call_deferred("_rebuild")
	)
	var skip_btn := Kit.button("放弃并折换 +15 旧铜币", 44)
	skip_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	skip_btn.pressed.connect(func():
		if flow.skip_weapon_offer():
			selected_id = ""
			advance.emit()
	)
	actions.add_child(equip_btn)
	actions.add_child(rr_w)
	actions.add_child(skip_btn)
	box.add_child(actions)


func _choice(item: Dictionary, is_passive: bool) -> Control:
	var id := str(item.get("id", ""))
	var rarity := str(item.get("rarity", "white"))
	var star := clampi(int(item.get("star", 1)), 1, 3)
	var panel := Kit.card(id == selected_id, rarity)
	panel.custom_minimum_size = Vector2(240, 230)
	panel.tooltip_text = GlossaryScript.passive_tooltip(item) if is_passive else GlossaryScript.link_tooltip(item, Kit.db(), {}, {}, star)
	var body := Kit.column(8)
	var line := Kit.row(8)
	if is_passive:
		line.add_child(Kit.passive_swatch(item, 36))
	else:
		line.add_child(Kit.link_swatch(item, 36))
	var tag_col := Kit.column(2)
	var kind_txt := ("被动 · %s" % Kit.rarity_name(rarity)) if is_passive else ("术式 · %s" % Kit.rarity_name(rarity))
	tag_col.add_child(Kit.label(kind_txt, 14, Kit.rarity_color(rarity)))
	if not is_passive:
		var sk := str(item.get("spell_kind", ""))
		if GlossaryScript.SPELL_KIND_INFO.has(sk):
			var skd: Dictionary = GlossaryScript.SPELL_KIND_INFO[sk]
			tag_col.add_child(Kit.badge(str(skd.name), Color(str(skd.color))))
		if star > 1:
			tag_col.add_child(Kit.badge("%d★%s" % [star, flow.star_suffix(star)], Color("ffd369")))
	line.add_child(tag_col)
	body.add_child(line)
	body.add_child(Kit.label(str(item.get("name", "")) + (flow.star_suffix(star) if not is_passive else ""), 20, Kit.rarity_color(rarity)))
	body.add_child(GlossaryScript.item_tags_row(item, Kit.db()))
	var desc_txt := str(item.get("action_text", item.get("effect_text", ""))) if not is_passive else str(item.get("effect_text", ""))
	body.add_child(Kit.label(desc_txt, 15, Color("f3ecdf")))
	body.add_child(Kit.label(str(item.get("flavor", "")), 13, Color("b7ad9e")))
	var mark := Kit.button("已选中" if id == selected_id else "选中", 38)
	mark.pressed.connect(_select.bind(id))
	body.add_child(mark)
	panel.add_child(body)
	return panel


func _route_card(index: int, kind: String) -> Control:
	var next_room := Kit.db().room(flow.stage + 1, flow.floor)
	var room_name := str(next_room.get("name", ""))
	var desc := ""
	var border_rarity := "white"
	match kind:
		"fight":
			desc = "常规遭遇战。胜利后获得残屑、旧铜币与连携三选一。"
			border_rarity = "white"
		"elite":
			desc = "高危精英战。胜利后固定蓝起品质，连携+被动双三选一+独立武器掉落！"
			border_rarity = "blue"
		"rest":
			desc = "安全火盆旁。可回血 35%、校调机括减冷却、凿开新连携槽或拆解旧物。"
			border_rarity = "green"
		"reward":
			desc = "秘宝祭坛。进房直接随机掉落两样物品（载匣/术式/遗物/金币）。"
			border_rarity = "purple"
		"shop":
			desc = "异界商贩。用旧铜币选购武器、连携、遗物与战地药水。"
			border_rarity = "orange"
		"forge":
			desc = "血肉熔炉。投入 3 件同名同星术式免费融升星级，或固定铜币重铸同阶新品。"
			border_rarity = "red"
	var panel := Kit.card(false, border_rarity)
	panel.custom_minimum_size = Vector2(320, 190)
	var body := Kit.column(10)
	body.add_child(Kit.badge(flow.room_type_label(kind), Kit.rarity_color(border_rarity)))
	var title_txt := flow.room_type_label(kind)
	if room_name != "" and (kind == "fight" or kind == "elite"):
		title_txt += " · " + room_name
	body.add_child(Kit.label(title_txt, 22))
	body.add_child(Kit.label(desc, 15, Color("d9d0c2")))
	var btn := Kit.button("推开这扇门", 44)
	btn.pressed.connect(_choose_route.bind(index))
	body.add_child(btn)
	panel.add_child(body)
	return panel


func _select(id: String) -> void:
	selected_id = id
	call_deferred("_rebuild")


func _pick() -> void:
	if selected_id == "":
		return
	var ok := false
	if flow.phase == "reward_link":
		ok = flow.pick_link(selected_id)
	elif flow.phase == "reward_passive":
		ok = flow.pick_passive(selected_id)
	elif flow.phase == "reward_weapon":
		ok = flow.pick_weapon_offer(selected_id)
	if ok:
		Kit.play_sfx("reward")
		selected_id = ""
		advance.emit()


func _choose_route(index: int) -> void:
	if flow.choose_route(index):
		advance.emit()
