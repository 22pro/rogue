extends Control

const Kit = preload("res://scripts/ui/ui_kit.gd")
const GlossaryScript = preload("res://scripts/ui/glossary.gd")

signal start_run
signal resume_run
signal open_codex
signal open_tutorial
signal open_sandbox

var _note := ""


func _ready() -> void:
	call_deferred("_rebuild")


func _rebuild() -> void:
	for child in get_children():
		child.free()

	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 24
	root.offset_top = 14
	root.offset_right = -24
	root.offset_bottom = -14
	root.add_theme_constant_override("separation", 10)
	add_child(root)

	var top_bar := Kit.row(12)
	var title_col := Kit.column(2)
	title_col.add_child(Kit.label("深廊调查", 32, Color("f0e2c4")))
	title_col.add_child(Kit.label("你在旧屋里醒来。清点枪械、祈求祭坛，再推门向下。", 15, Color("b7ad9e")))
	top_bar.add_child(title_col)

	var ms := Kit.meta_node()
	var db: Content = Kit.db()
	var status_row := Kit.row(8)
	var ver_str := str(ProjectSettings.get_setting("application/config/version", "0.2.0"))
	status_row.add_child(Kit.badge("v%s" % ver_str, Color("9cc4ff")))
	status_row.add_child(Kit.badge("残屑 %d" % int(ms.data.scrap), Color("f2d08b")))
	status_row.add_child(Kit.badge("通关 %d 次" % int(ms.data.get("runs_cleared", 0)), Color("b7d9b2")))
	var codex_btn := Kit.button("异物图鉴", 38)
	codex_btn.custom_minimum_size = Vector2(96, 38)
	codex_btn.pressed.connect(func(): open_codex.emit())
	status_row.add_child(codex_btn)
	var sandbox_btn := Kit.button("试射靶场", 38)
	sandbox_btn.custom_minimum_size = Vector2(96, 38)
	sandbox_btn.tooltip_text = "不消耗存档，免费试用 3 大载匣、术法照明与主动泄压机制"
	sandbox_btn.pressed.connect(func(): open_sandbox.emit())
	status_row.add_child(sandbox_btn)
	var tut_btn := Kit.button("调查指南", 38)
	tut_btn.custom_minimum_size = Vector2(92, 38)
	tut_btn.pressed.connect(func(): open_tutorial.emit())
	status_row.add_child(tut_btn)
	var mute_btn := Kit.button("声音：静音" if bool(ms.data.get("muted", false)) else "声音：开", 38)
	mute_btn.custom_minimum_size = Vector2(96, 38)
	mute_btn.pressed.connect(func():
		ms.toggle_mute()
		call_deferred("_rebuild")
	)
	status_row.add_child(mute_btn)
	var reset_btn := Kit.button("清档", 38)
	reset_btn.custom_minimum_size = Vector2(64, 38)
	reset_btn.tooltip_text = "清空局外永久存档与残屑记录"
	reset_btn.pressed.connect(func():
		Kit.meta_node().reset_progress()
		_note = ""
		call_deferred("_rebuild")
	)
	status_row.add_child(reset_btn)
	var go_top := Kit.button("推门出发 →", 42)
	go_top.custom_minimum_size = Vector2(130, 42)
	go_top.pressed.connect(func(): start_run.emit())
	status_row.add_child(go_top)
	top_bar.add_child(status_row)
	root.add_child(top_bar)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	var box := Kit.column(8)
	scroll.add_child(box)

	if ms.has_run_snapshot():
		var snap: Dictionary = ms.run_snapshot_summary()
		var res_card := Kit.card(true, "orange")
		var res_row := Kit.row(12)
		res_row.add_child(Kit.badge("发现未完成调查存档", Color("ffd369")))
		res_row.add_child(Kit.label("第 %d 层 · 第 %d 间 | 当前武器：%s（生命 %d）" % [
			int(snap.get("floor", 1)), int(snap.get("stage", 1)), str(snap.get("weapon_name", "")), int(snap.get("hp", 100))
		], 15, Color("f0e2c4")))
		var res_btn := Kit.button("继续上次调查 →", 36)
		res_btn.custom_minimum_size = Vector2(160, 36)
		res_btn.pressed.connect(func(): resume_run.emit())
		res_row.add_child(res_btn)
		var drop_btn := Kit.button("清除临时档", 36)
		drop_btn.custom_minimum_size = Vector2(110, 36)
		drop_btn.pressed.connect(func():
			ms.clear_run_snapshot()
			call_deferred("_rebuild")
		)
		res_row.add_child(drop_btn)
		res_card.add_child(res_row)
		box.add_child(res_card)

	var o_header := Kit.row(10)
	o_header.add_child(Kit.label("调查员出身 · 选择初始特性", 22, Color("f0e2c4")))
	o_header.add_child(Kit.badge("选中出身时自动切换对应初始载匣（下方仓库仍可手动替换）", Color("b7ad9e")))
	box.add_child(o_header)

	var o_grid := GridContainer.new()
	o_grid.columns = 3
	o_grid.add_theme_constant_override("h_separation", 10)
	o_grid.add_theme_constant_override("v_separation", 6)
	o_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cur_oid := str(ms.data.get("origin_id", "origin_innsmouth_detective"))
	for orig in db.origin_list:
		var od: Dictionary = orig
		var oid := str(od.get("id", ""))
		var is_sel := oid == cur_oid
		var op := Kit.card(is_sel, "gold" if is_sel else "")
		var oc := Kit.column(5)
		var o_top := Kit.row(6)
		o_top.add_child(Kit.badge(str(od.get("badge", "")), Color("f2d08b") if is_sel else Color("7cc4ff")))
		o_top.add_child(Kit.label(str(od.get("name", "")) + (" · 当前" if is_sel else ""), 17, Color("f6ebd6") if is_sel else Color("d9d0c2")))
		oc.add_child(o_top)
		var sum_lbl := Kit.label(str(od.get("summary", "")), 13, Color("9fe0b0"))
		sum_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		oc.add_child(sum_lbl)
		var flv_lbl := Kit.label(str(od.get("flavor", "")), 12, Color("8d8794"))
		flv_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		oc.add_child(flv_lbl)
		var obtn := Kit.button("已选出身" if is_sel else "采用此出身", 34)
		obtn.disabled = is_sel
		obtn.pressed.connect(func():
			ms.set_origin(oid, db)
			call_deferred("_rebuild")
		)
		oc.add_child(obtn)
		op.add_child(oc)
		o_grid.add_child(op)
	box.add_child(o_grid)

	var w_header := Kit.row(10)
	w_header.add_child(Kit.label("仓库 · 选择起始武器", 22, Color("f0e2c4")))
	if ms.allows_blue_weapons():
		w_header.add_child(Kit.badge("已解锁：可携带中级异物 + 指定蓝色秘物武器", Color("66b2ff")))
	elif ms.allows_mid_weapons():
		w_header.add_child(Kit.badge("已解锁：可携带中级异物武器（解锁『秘物卷』可带蓝武）", Color("68cc7d")))
	else:
		w_header.add_child(Kit.badge("在购置区解锁『军械暗格』后可带绿色异物 / 蓝色秘物开局", Color("b7ad9e")))
	box.add_child(w_header)

	var w_grid := GridContainer.new()
	w_grid.columns = 3
	w_grid.add_theme_constant_override("h_separation", 10)
	w_grid.add_theme_constant_override("v_separation", 6)
	w_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var available_weapons: Array = db.weapons_by_warehouse_tier(ms.allows_mid_weapons(), ms.allows_blue_weapons())
	for w in available_weapons:
		w_grid.add_child(_weapon_card(w))
	box.add_child(w_grid)

	var lower := Kit.row(14)
	lower.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(lower)

	var altar_col := Kit.column(8)
	altar_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	altar_col.size_flags_stretch_ratio = 1.0
	lower.add_child(altar_col)
	altar_col.add_child(Kit.label("诡异祭坛", 22, Color("f0e2c4")))
	altar_col.add_child(_altar(db))
	if not ms.data.stash_links.is_empty() or not ms.data.stash_passives.is_empty():
		altar_col.add_child(Kit.label("随身带入本局的祭品", 17, Color("d9d0c2")))
		altar_col.add_child(_stash(db))

	var upgrade_col := Kit.column(8)
	upgrade_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	upgrade_col.size_flags_stretch_ratio = 1.0
	lower.add_child(upgrade_col)
	upgrade_col.add_child(Kit.label("永久购置（共 %d 项 · 向下滚动查看更多，含蓝武暗格）" % (db.balance.get("upgrades", []) as Array).size(), 22, Color("f0e2c4")))
	var u_grid := GridContainer.new()
	u_grid.columns = 3
	u_grid.add_theme_constant_override("h_separation", 8)
	u_grid.add_theme_constant_override("v_separation", 8)
	u_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for up_def in db.balance.get("upgrades", []):
		u_grid.add_child(_upgrade_card(up_def))
	upgrade_col.add_child(u_grid)


func _weapon_card(weapon: Dictionary) -> Control:
	var wid := str(weapon.get("id", ""))
	var rarity := str(weapon.get("rarity", "white"))
	var selected := str(Kit.meta_node().data.weapon_id) == wid
	var panel := Kit.card(selected, rarity)
	var body := Kit.column(6)
	var head := Kit.row(8)
	head.add_child(Kit.weapon_icon(weapon, 48))
	var t_col := Kit.column(2)
	var tags_row := Kit.row(6)
	tags_row.add_child(Kit.badge(Kit.rarity_name(rarity), Kit.rarity_color(rarity)))
	tags_row.add_child(Kit.badge("%d 槽" % int(weapon.get("link_slots", 4)), Color("e6c98a")))
	t_col.add_child(tags_row)
	t_col.add_child(Kit.label(str(weapon.name) + (" · 已选" if selected else ""), 18))
	head.add_child(t_col)
	body.add_child(head)

	var ep := int(weapon.get("extra_projectiles", 0))
	var es := int(weapon.get("extra_summons", 0))
	body.add_child(Kit.label("间隔 %s · 暴 %s · 弹道+%d · 召唤+%d" % [
		Kit.seconds(float(weapon.attack_interval)),
		Kit.percent(float(weapon.crit_chance)),
		ep,
		es,
	], 14, Color("e6dccb")))
	body.add_child(GlossaryScript.weapon_trait_pills(weapon, Kit.db()))
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	GlossaryScript.bind_weapon_tooltip(panel, weapon, Kit.db())
	var pick := Kit.button("已装备" if selected else "选用此武器", 36)
	pick.disabled = selected
	pick.pressed.connect(_choose_weapon.bind(wid))
	body.add_child(pick)
	panel.add_child(body)
	return panel


func _choose_weapon(id: String) -> void:
	Kit.meta_node().choose_weapon(id)
	call_deferred("_rebuild")


func _altar(db: Content) -> Control:
	var ms := Kit.meta_node()
	var panel := Kit.card()
	var body := Kit.column(8)
	var lvl := int(ms.data.get("altar_level", 1))
	var tier_def: Dictionary = db.altar_tier_def(lvl)
	var max_r := str(tier_def.get("max_rarity", "white"))
	var next_def: Dictionary = db.altar_tier_def(lvl + 1)

	var top := Kit.row(8)
	top.add_child(Kit.badge("Lv.%d %s" % [lvl, str(tier_def.get("name", ""))], Kit.rarity_color(max_r)))
	top.add_child(Kit.label("最高品级：%s" % Kit.rarity_name(max_r), 15, Kit.rarity_color(max_r)))
	if not next_def.is_empty():
		var next_cost := int(next_def.get("cost", 99))
		var up_btn := Kit.button("升至 Lv.%d（%d 残屑）" % [lvl + 1, next_cost], 34)
		up_btn.disabled = int(ms.data.scrap) < next_cost
		up_btn.pressed.connect(func():
			if ms.upgrade_altar():
				_note = "祭坛已升至 Lv.%d！" % int(ms.data.altar_level)
				call_deferred("_rebuild")
		)
		top.add_child(up_btn)
	else:
		top.add_child(Kit.badge("已至最高阶", Color("ff4f5e")))
	body.add_child(top)
	body.add_child(Kit.label("耗 1 残屑随 1 连携 + 1 被动；每局最多带走 1+1，再次收下会替换前一次。", 13, Color("b7ad9e")))

	var offer_link := str(ms.data.altar_link)
	if offer_link == "":
		var spend := Kit.button("祈求祭品（1 残屑）", 38)
		spend.disabled = int(ms.data.scrap) < 1
		spend.pressed.connect(func():
			if ms.altar_spend():
				_note = ""
				call_deferred("_rebuild")
		)
		body.add_child(spend)
		if int(ms.data.scrap) < 1:
			body.add_child(Kit.label("残屑不足", 14, Color("d08a7a")))
	else:
		var link: Dictionary = db.link(offer_link)
		var passive: Dictionary = db.passive(str(ms.data.altar_passive))
		var line1 := Kit.row(8)
		line1.mouse_filter = Control.MOUSE_FILTER_STOP
		GlossaryScript.bind_link_tooltip(line1, link, db)
		var sw1 := Kit.link_swatch(link, 34)
		sw1.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var lb1 := Kit.label("[%s] %s · %s" % [Kit.rarity_name(str(link.get("rarity", "white"))), str(link.name), " / ".join(GlossaryScript.item_effect_lines(link, 1))], 14, Kit.rarity_color(str(link.get("rarity", "white"))))
		lb1.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line1.add_child(sw1)
		line1.add_child(lb1)
		body.add_child(line1)

		var line2 := Kit.row(8)
		line2.mouse_filter = Control.MOUSE_FILTER_STOP
		GlossaryScript.bind_passive_tooltip(line2, passive, db)
		var sw2 := Kit.passive_swatch(passive, 34)
		sw2.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var lb2 := Kit.label("[%s] %s · %s" % [Kit.rarity_name(str(passive.get("rarity", "white"))), str(passive.name), " / ".join(GlossaryScript.item_effect_lines(passive, 1))], 14, Kit.rarity_color(str(passive.get("rarity", "white"))))
		lb2.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line2.add_child(sw2)
		line2.add_child(lb2)
		body.add_child(line2)

		var actions := Kit.row(8)
		var take := Kit.button("收下带走", 38)
		take.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		take.pressed.connect(func():
			_note = ms.altar_take()
			call_deferred("_rebuild")
		)
		var refresh := Kit.button("刷新（1 残屑）", 38)
		refresh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		refresh.disabled = int(ms.data.scrap) < 1
		refresh.pressed.connect(func():
			if not ms.altar_refresh():
				_note = "残屑不足"
			else:
				_note = ""
			call_deferred("_rebuild")
		)
		actions.add_child(take)
		actions.add_child(refresh)
		body.add_child(actions)
	if _note != "":
		body.add_child(Kit.label(_note, 14, Color("e6c98a")))
	panel.add_child(body)
	return panel


func _stash(db: Content) -> Control:
	var ms := Kit.meta_node()
	var panel := Kit.card()
	var body := Kit.column(5)
	for index in ms.data.stash_links.size():
		var item: Dictionary = db.link(str(ms.data.stash_links[index]))
		var line := Kit.row(8)
		line.mouse_filter = Control.MOUSE_FILTER_STOP
		GlossaryScript.bind_link_tooltip(line, item, db)
		var sw := Kit.link_swatch(item, 28)
		sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var lb := Kit.label("术式 · %s" % str(item.get("name", "")), 14, Kit.rarity_color(str(item.get("rarity", "white"))))
		lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(sw)
		line.add_child(lb)
		var drop := Kit.button("丢弃", 30)
		drop.custom_minimum_size = Vector2(72, 30)
		drop.pressed.connect(_drop_link.bind(index))
		line.add_child(drop)
		body.add_child(line)
	for index in ms.data.stash_passives.size():
		var item: Dictionary = db.passive(str(ms.data.stash_passives[index]))
		var line := Kit.row(8)
		line.mouse_filter = Control.MOUSE_FILTER_STOP
		GlossaryScript.bind_passive_tooltip(line, item, db)
		var sw_p := Kit.passive_swatch(item, 28)
		sw_p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var lb_p := Kit.label("遗物 · %s" % str(item.get("name", "")), 14, Kit.rarity_color(str(item.get("rarity", "white"))))
		lb_p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(sw_p)
		line.add_child(lb_p)
		var drop := Kit.button("丢弃", 30)
		drop.custom_minimum_size = Vector2(72, 30)
		drop.pressed.connect(_drop_passive.bind(index))
		line.add_child(drop)
		body.add_child(line)
	panel.add_child(body)
	return panel


func _drop_link(index: int) -> void:
	Kit.meta_node().discard_stash_link(index)
	call_deferred("_rebuild")


func _drop_passive(index: int) -> void:
	Kit.meta_node().discard_stash_passive(index)
	call_deferred("_rebuild")


func _upgrade_card(def: Dictionary) -> Control:
	var ms := Kit.meta_node()
	var id := str(def.get("id", ""))
	var req := str(def.get("requires", ""))
	var cost := int(def.get("cost", 3))
	var owned: bool = ms.has_upgrade(id)
	var req_met: bool = req == "" or ms.has_upgrade(req)
	var panel := Kit.card(owned, "green" if owned else "")
	var body := Kit.column(5)
	body.add_child(Kit.label(str(def.get("name", id)), 16))
	body.add_child(Kit.label(str(def.get("text", "")) + " · %d 残屑" % cost, 14, Color("d9d0c2")))
	if owned:
		body.add_child(Kit.badge("已购置", Color("68cc7d")))
	elif not req_met:
		var req_def: Dictionary = Kit.db().upgrade_def(req)
		body.add_child(Kit.label("需先购置：%s" % str(req_def.get("name", req)), 13, Color("8d8794")))
	else:
		var buy := Kit.button("购置（%d 残屑）" % cost, 34)
		buy.disabled = int(ms.data.scrap) < cost
		buy.pressed.connect(func():
			if ms.buy_upgrade(id):
				call_deferred("_rebuild")
		)
		body.add_child(buy)
	panel.add_child(body)
	return panel
