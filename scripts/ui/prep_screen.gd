extends Control

const Kit = preload("res://scripts/ui/ui_kit.gd")

signal confirmed

var flow: RunFlow
var selected_chain := -1


func setup(run: RunFlow) -> void:
	flow = run


func _ready() -> void:
	_rebuild()


func _rebuild() -> void:
	for child in get_children():
		child.free()
	if selected_chain >= flow.chain.size():
		selected_chain = -1

	var box := Kit.page(self)
	var room := flow.current_room()
	var enemy := flow.current_enemy()
	var weapon := flow.current_weapon()
	var profile := flow.build_profile()
	var slot_cap := flow.chain_slot_cap()

	# 顶部状态条
	var header := Kit.row(10)
	header.add_child(Kit.label("战前布置", 28, Color("f0e2c4")))
	header.add_child(Kit.badge("%s · %s" % [flow.stage_label(), str(room.get("name", ""))], Color("e6c98a")))
	if flow.floor >= 4:
		header.add_child(Kit.badge("终局 · 面见外神", Color("ff4f5e")))
	elif flow.room_type == "elite":
		header.add_child(Kit.badge("精英房", Color("5ea8ff")))
	elif flow.room_type == "boss":
		header.add_child(Kit.badge("层主 Boss", Color("ff9c42")))
	header.add_child(Kit.badge("生命 %d/%d" % [flow.hp, flow.max_hp()], Color("7dba8a")))
	header.add_child(Kit.badge("旧铜币 %d" % flow.coins, Color("e6c98a")))
	header.add_child(Kit.badge("残屑 %d" % int(flow.meta.get("scrap", 0)), Color("c8c0b4")))
	header.add_child(Kit.badge("流派：%s" % str(profile.get("label", "待成型")), Color("9cc4ff")))
	var top_go := Kit.button("开始自动战斗 →", 36)
	top_go.custom_minimum_size = Vector2(150, 36)
	top_go.disabled = not flow.can_confirm()
	top_go.pressed.connect(func():
		if flow.confirm_prep():
			confirmed.emit()
	)
	header.add_child(top_go)
	box.add_child(header)

	var ambience := str(room.get("ambience", ""))
	if ambience != "":
		box.add_child(Kit.label("「%s」" % ambience, 14, Color("9fa8bc")))

	# 10间走廊进度条
	if flow.floor <= 3:
		box.add_child(_progress_strip())

	# 敌人与当前武器双卡
	var top := Kit.row(12)
	var is_aber := bool(enemy.get("is_aberration", false))
	var foe_rarity := "orange" if flow.room_type == "boss" else ("purple" if is_aber else ("blue" if flow.room_type == "elite" else ""))
	var foe := Kit.card(false, foe_rarity)
	foe.size_flags_stretch_ratio = 1.0
	var foe_body := Kit.row(10)
	var foe_spr := Kit.sprite(flow.current_sprite(), 96)
	if is_aber:
		foe_spr.modulate = Color(str(enemy.get("sprite_tint", "ffffff")))
	foe_body.add_child(Kit.plate(foe_spr, Color("262230")))
	var foe_text := Kit.column(3)
	var foe_title_row := Kit.row(6)
	foe_title_row.add_child(Kit.label_fit(str(enemy.get("name", "")), 20))
	if is_aber:
		foe_title_row.add_child(Kit.badge("异形体 · %s" % str(enemy.get("mutation_tag", "变异")), Color("ff8ae2")))
	foe_text.add_child(foe_title_row)
	foe_text.add_child(Kit.label("生命 %d · 攻击 %d · 间隔 %s · 护甲 %d" % [
		int(enemy.get("hp", 0)), int(enemy.get("damage", 0)),
		Kit.seconds(float(enemy.get("attack_interval", 1.0))), int(enemy.get("armor", 0))
	], 14, Color("e8dfd0")))
	foe_text.add_child(Kit.label(str(enemy.get("special_text", "")), 13, Color("b7ad9e")))
	foe_body.add_child(foe_text)
	foe.add_child(foe_body)
	top.add_child(foe)

	var w_rarity := str(weapon.get("rarity", "white"))
	var arm := Kit.card(true, w_rarity)
	arm.size_flags_stretch_ratio = 1.0
	var arm_body := Kit.row(10)
	arm_body.add_child(Kit.weapon_icon(weapon, 60))
	var arm_text := Kit.column(3)
	var w_title := Kit.row(6)
	w_title.add_child(Kit.badge(Kit.rarity_name(w_rarity), Kit.rarity_color(w_rarity)))
	w_title.add_child(Kit.badge("%d 连携槽" % slot_cap, Color("e6c98a")))
	if bool(weapon.get("slot_locked", false)):
		w_title.add_child(Kit.badge("禁忌限槽", Color("ff7875")))
	w_title.add_child(Kit.label(str(weapon.get("name", "")), 20))
	arm_text.add_child(w_title)
	var base_dmg_total := int(weapon.get("base_damage", 0)) + flow.bonus_damage()
	var dmg_note := "%d (+%d)" % [int(weapon.get("base_damage", 0)), flow.bonus_damage()] if flow.bonus_damage() > 0 else "%d" % base_dmg_total
	arm_text.add_child(Kit.label("伤 %s · 间隔 %s · 暴 %s · %s" % [
		dmg_note, Kit.seconds(float(weapon.get("attack_interval", 1.0))),
		Kit.percent(float(weapon.get("crit_chance", 0.0))), Kit.archetype_text(weapon)
	], 14, Color("e8dfd0")))
	arm_text.add_child(Kit.label("特性 · %s：%s" % [str(weapon.get("trait_name", "")), str(weapon.get("trait_text", ""))], 13, Color("9fe0b0")))
	arm_body.add_child(arm_text)
	arm.add_child(arm_body)
	top.add_child(arm)
	box.add_child(top)

	# 魔方/Noita 式有序连携槽位区
	var preview_data := flow.preview()
	var steps: Array = preview_data.get("slot_steps", [])
	var chain_head := Kit.row(10)
	chain_head.add_child(Kit.label("连携链（严格从左 → 右依次演算，%d/%d 槽）" % [flow.chain.size(), slot_cap], 19, Color("f0e2c4")))
	var left_btn := Kit.button("← 左移", 32)
	var right_btn := Kit.button("右移 →", 32)
	var off_btn := Kit.button("卸下", 32)
	left_btn.disabled = selected_chain <= 0 or selected_chain >= flow.chain.size()
	right_btn.disabled = selected_chain < 0 or selected_chain >= flow.chain.size() - 1
	off_btn.disabled = selected_chain < 0 or selected_chain >= flow.chain.size()
	left_btn.pressed.connect(func():
		flow.move_chain(selected_chain, -1)
		selected_chain = maxi(selected_chain - 1, 0)
		_rebuild()
	)
	right_btn.pressed.connect(func():
		flow.move_chain(selected_chain, 1)
		selected_chain = mini(selected_chain + 1, flow.chain.size() - 1)
		_rebuild()
	)
	off_btn.pressed.connect(func():
		flow.unequip_chain(selected_chain)
		selected_chain = -1
		_rebuild()
	)
	chain_head.add_child(left_btn)
	chain_head.add_child(right_btn)
	chain_head.add_child(off_btn)
	box.add_child(chain_head)

	var per_row := 5 if slot_cap >= 6 else slot_cap
	var slots_box := Kit.column(6)
	var cur_row := Kit.row(6)
	for index in slot_cap:
		if index > 0 and index % per_row == 0:
			slots_box.add_child(cur_row)
			cur_row = Kit.row(6)
			var wrap_arrow := Kit.label_fit("↳", 18, Color("8d8794"))
			wrap_arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			cur_row.add_child(wrap_arrow)
		elif index > 0:
			var arrow := Kit.label_fit("→", 18, Color("8d8794"))
			arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			cur_row.add_child(arrow)
		var step_info: Dictionary = steps[index] if index < steps.size() else {}
		cur_row.add_child(_chain_slot(index, step_info))
	slots_box.add_child(cur_row)
	box.add_child(slots_box)

	# 实时输出摘要与触发的合成反应
	var est_dps := float(preview_data.damage) * (1.0 + float(preview_data.crit) * (float(preview_data.crit_mult) - 1.0)) * float(preview_data.multicast) / maxf(float(preview_data.interval), 0.3)
	var stats_text := "单发 %d × %d 连射 · 间隔 %s · 暴击 %s（%.2fx） · 估算 DPS %.1f" % [
		int(preview_data.shown_damage),
		int(preview_data.multicast),
		Kit.seconds(float(preview_data.interval)),
		Kit.percent(float(preview_data.crit)),
		float(preview_data.crit_mult),
		est_dps,
	]
	if float(preview_data.dot_dps) > 0.0:
		stats_text += " · 腐化 %.1f/秒" % float(preview_data.dot_dps)
	if float(preview_data.delay) > 0.0:
		stats_text += " · 推迟 %.2f秒" % float(preview_data.delay)
	if int(preview_data.on_fire_armor) > 0:
		stats_text += " · 开火甲+%d" % int(preview_data.on_fire_armor)
	var summary_panel := Kit.card(false, "")
	var sum_col := Kit.column(4)
	sum_col.add_child(Kit.label(stats_text, 15, Color("f2d08b")))
	var f_notes: Array = preview_data.get("notes", [])
	if not f_notes.is_empty():
		var f_row := Kit.row(6)
		f_row.add_child(Kit.badge("已激活反应", Color("68cc7d")))
		f_row.add_child(Kit.label("  ".join(PackedStringArray(f_notes)), 13, Color("b7e3c2")))
		sum_col.add_child(f_row)
	summary_panel.add_child(sum_col)
	box.add_child(summary_panel)

	# 背包区：左右并排（连携库 vs 被动库）
	var inv_row := Kit.row(14)
	inv_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var link_col := Kit.column(6)
	link_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	link_col.size_flags_stretch_ratio = 1.0
	link_col.add_child(Kit.label("持有的连携（%d/%d）" % [flow.owned_links.size(), int(Kit.db().balance.link_hold_cap)], 17))
	if flow.over_link_cap():
		link_col.add_child(Kit.label("连携超出持有上限，请先丢弃！", 14, Color("ff7875")))
	link_col.add_child(_owned_links())
	inv_row.add_child(link_col)

	var pas_col := Kit.column(6)
	pas_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pas_col.size_flags_stretch_ratio = 1.0
	pas_col.add_child(Kit.label("被动（已装 %d/%d · 持有 %d/%d）" % [
		flow.equipped_passives.size(), int(Kit.db().balance.passive_equip_cap),
		flow.owned_passives.size(), int(Kit.db().balance.passive_hold_cap)
	], 17))
	if flow.over_passive_cap():
		pas_col.add_child(Kit.label("被动超出持有上限，请先丢弃！", 14, Color("ff7875")))
	pas_col.add_child(_owned_passives())
	inv_row.add_child(pas_col)
	box.add_child(inv_row)

	var go := Kit.button("确认布置 · 开始自动战斗", 46)
	go.disabled = not flow.can_confirm()
	go.pressed.connect(func():
		if flow.confirm_prep():
			confirmed.emit()
	)
	box.add_child(go)


func _progress_strip() -> Control:
	var row := Kit.row(4)
	var total := Kit.db().floor_stage_count(flow.floor)
	for s in range(1, total + 1):
		var lbl := "%d" % s
		if s == total:
			lbl = "Boss"
		elif s < flow.stage and s - 1 < flow.path_types.size():
			lbl = flow.room_type_label(str(flow.path_types[s - 1])).substr(0, 1)
		elif s == flow.stage:
			lbl = "%d·当前" % s
		var color := Color("757080")
		if s < flow.stage:
			color = Color("68cc7d")
		elif s == flow.stage:
			color = Color("f2d08b")
		elif s == total:
			color = Color("ff9c42")
		var b := Kit.badge(lbl, color)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	return row


func _chain_slot(index: int, step_info: Dictionary) -> Control:
	var filled := index < flow.chain.size()
	var item := {}
	if filled:
		item = Kit.db().link(flow._link_id(flow.chain[index]))
	var rarity := str(item.get("rarity", "")) if filled else ""
	var panel := Kit.card(index == selected_chain, rarity)
	panel.custom_minimum_size = Vector2(128, 82) if flow.chain_slot_cap() >= 6 else Vector2(140, 88)
	var body := Kit.column(4)
	var top := Kit.row(6)
	if filled:
		top.add_child(Kit.link_swatch(item, 30))
		var t_col := Kit.column(1)
		t_col.add_child(Kit.label("%d. %s" % [index + 1, str(item.get("name", ""))], 14, Kit.rarity_color(rarity)))
		var sub := ""
		if not step_info.is_empty():
			sub = "→ 伤%d" % int(step_info.get("damage_after", 0))
			if float(step_info.get("amp", 1.0)) > 1.01:
				sub += " 增幅×%.1f" % float(step_info.amp)
			if bool(step_info.get("repeated", false)) or bool(step_info.get("echoed", false)):
				sub += " 复读"
		t_col.add_child(Kit.label(sub, 12, Color("e6c98a")))
		top.add_child(t_col)
	else:
		top.add_child(Kit.empty_slot_swatch(30))
		top.add_child(Kit.label("%d. 空槽" % (index + 1), 14, Color("7d7886")))
	body.add_child(top)
	var pick := Kit.button("选中" if index != selected_chain else "已选中", 28)
	pick.disabled = not filled
	pick.pressed.connect(_select_chain.bind(index))
	body.add_child(pick)
	panel.add_child(body)
	return panel


func _select_chain(index: int) -> void:
	selected_chain = index
	call_deferred("_rebuild")


func _owned_links() -> Control:
	var wrap := Kit.column(5)
	if flow.owned_links.is_empty():
		wrap.add_child(Kit.label("还没有连携。", 14, Color("8d8794")))
		return wrap
	var slot_cap := flow.chain_slot_cap()
	for item in flow.owned_links:
		var data := Kit.db().link(str(item.id))
		var rarity := str(data.get("rarity", "white"))
		var equipped := flow.chain.has(str(item.uid))
		var line := Kit.row(8)
		line.add_child(Kit.link_swatch(data, 30))
		var info := "[%s] %s" % [Kit.rarity_name(rarity), str(data.get("name", ""))]
		if equipped:
			info += "（槽%d）" % (flow.chain.find(str(item.uid)) + 1)
		info += " · " + str(data.get("effect_text", ""))
		line.add_child(Kit.label(info, 14, Kit.rarity_color(rarity)))
		if not equipped:
			var put := Kit.button("装上", 30)
			put.custom_minimum_size = Vector2(72, 30)
			put.disabled = flow.chain.size() >= slot_cap
			put.pressed.connect(_equip_link.bind(str(item.uid)))
			line.add_child(put)
		if flow.over_link_cap():
			var drop := Kit.button("丢弃", 30)
			drop.custom_minimum_size = Vector2(72, 30)
			drop.pressed.connect(_discard_link.bind(str(item.uid)))
			line.add_child(drop)
		wrap.add_child(line)
	return wrap


func _owned_passives() -> Control:
	var wrap := Kit.column(5)
	if flow.owned_passives.is_empty():
		wrap.add_child(Kit.label("还没有被动。", 14, Color("8d8794")))
		return wrap
	for item in flow.owned_passives:
		var data := Kit.db().passive(str(item.id))
		var rarity := str(data.get("rarity", "white"))
		var equipped := flow.equipped_passives.has(str(item.uid))
		var line := Kit.row(8)
		line.add_child(Kit.passive_swatch(data, 30))
		var info := "[%s] %s" % [Kit.rarity_name(rarity), str(data.get("name", ""))]
		if equipped:
			info += "（已装）"
		info += " · " + str(data.get("effect_text", ""))
		line.add_child(Kit.label(info, 14, Kit.rarity_color(rarity)))
		var toggle := Kit.button("卸下" if equipped else "装上", 30)
		toggle.custom_minimum_size = Vector2(72, 30)
		toggle.disabled = not equipped and flow.equipped_passives.size() >= int(Kit.db().balance.passive_equip_cap)
		toggle.pressed.connect(_toggle_passive.bind(str(item.uid)))
		line.add_child(toggle)
		if flow.over_passive_cap():
			var drop := Kit.button("丢弃", 30)
			drop.custom_minimum_size = Vector2(72, 30)
			drop.pressed.connect(_discard_passive.bind(str(item.uid)))
			line.add_child(drop)
		wrap.add_child(line)
	return wrap


func _equip_link(uid: String) -> void:
	flow.equip_link(uid)
	_rebuild()


func _discard_link(uid: String) -> void:
	flow.discard_link(uid)
	_rebuild()


func _toggle_passive(uid: String) -> void:
	flow.toggle_passive(uid)
	_rebuild()


func _discard_passive(uid: String) -> void:
	flow.discard_passive(uid)
	_rebuild()
