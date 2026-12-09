extends Control

const Kit = preload("res://scripts/ui/ui_kit.gd")
const GlossaryScript = preload("res://scripts/ui/glossary.gd")
const LoadoutPanelScript = preload("res://scripts/ui/loadout_panel.gd")

signal confirmed
signal fallen_ending

var flow: RunFlow


func setup(run: RunFlow) -> void:
	flow = run


func _ready() -> void:
	_rebuild()


func _rebuild() -> void:
	for child in get_children():
		child.free()

	var box := Kit.page(self)
	box.add_theme_constant_override("separation", 6)
	var room := flow.current_room()
	var enemy := flow.current_enemy()
	var weapon := flow.current_weapon()
	var slot_cap := flow.chain_slot_cap()

	# 顶部状态条（无剧透流派标签，直接保留资源与快捷开战）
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
	header.add_child(Kit.badge("理智眼瞳 %d/3" % flow.sanity_eyes if not flow.fallen_god_mode else "外神堕落 · 虚无眼瞳", Color("ff9c42") if not flow.fallen_god_mode else Color("d475ff")))
	header.add_child(Kit.badge("旧铜币 %d" % flow.coins, Color("e6c98a")))
	header.add_child(Kit.badge("残屑 %d" % int(flow.meta.get("scrap", 0)), Color("c8c0b4")))
	if flow.can_enter_fallen_ending():
		var ascend_top := Kit.button("回归神的怀抱 →", 36)
		ascend_top.custom_minimum_size = Vector2(160, 36)
		ascend_top.pressed.connect(func():
			if flow.enter_fallen_god_ending():
				fallen_ending.emit()
		)
		header.add_child(ascend_top)
	else:
		var top_go := Kit.button("推门开战 →", 36)
		top_go.custom_minimum_size = Vector2(140, 36)
		top_go.disabled = not flow.can_confirm()
		top_go.pressed.connect(func():
			if flow.enter_action_battle():
				confirmed.emit()
		)
		header.add_child(top_go)
	box.add_child(header)

	if str(room.get("ambience", "")) != "":
		box.add_child(Kit.label(str(room.get("ambience", "")), 14, Color("b7ad9e")))

	if flow.floor <= 3:
		box.add_child(_progress_strip())

	# 对手卡片 + 当前武器卡片（特效以悬停标签呈现）
	var top := Kit.row(14)
	top.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var is_aberration := bool(enemy.get("is_aberration", false))
	var foe := Kit.card(false, "red" if flow.floor >= 4 else ("purple" if is_aberration else ""))
	foe.size_flags_stretch_ratio = 1.0
	var foe_body := Kit.row(10)
	var foe_sprite := Kit.sprite(flow.current_sprite(), 52)
	if str(enemy.get("sprite_tint", "")) != "":
		foe_sprite.modulate = Color(str(enemy.get("sprite_tint", "#ffffff")))
	foe_body.add_child(foe_sprite)
	var foe_text := Kit.column(3)
	var foe_head := Kit.row(6)
	foe_head.add_child(Kit.label(str(enemy.get("name", "")), 19))
	if is_aberration:
		foe_head.add_child(Kit.badge("异形体 · %s" % str(enemy.get("mutation_tag", "异变")), Color("d475ff")))
	foe_text.add_child(foe_head)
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
	arm_body.add_child(Kit.weapon_icon(weapon, 48))
	var arm_text := Kit.column(4)
	var w_title := Kit.row(6)
	w_title.add_child(Kit.badge(Kit.rarity_name(w_rarity), Kit.rarity_color(w_rarity)))
	w_title.add_child(Kit.badge("%d 连携槽" % slot_cap, Color("e6c98a")))
	w_title.add_child(Kit.label(str(weapon.get("name", "")), 19))
	arm_text.add_child(w_title)
	var base_dmg_total := int(weapon.get("base_damage", 0)) + flow.bonus_damage()
	var dmg_note := "%d (+%d)" % [int(weapon.get("base_damage", 0)), flow.bonus_damage()] if flow.bonus_damage() > 0 else "%d" % base_dmg_total
	arm_text.add_child(Kit.label("伤 %s · 间隔 %s · 暴 %s" % [
		dmg_note, Kit.seconds(float(weapon.get("attack_interval", 1.0))),
		Kit.percent(float(weapon.get("crit_chance", 0.0)))
	], 14, Color("e8dfd0")))
	arm_text.add_child(GlossaryScript.weapon_trait_pills(weapon, Kit.db()))
	arm_body.add_child(arm_text)
	arm.add_child(arm_body)
	top.add_child(arm)
	box.add_child(top)

	# 通用可拖拽连携链 + 被动图标栏 + 三合一 + 无限图标背包
	var loadout := LoadoutPanelScript.new()
	loadout.setup(flow, true)
	box.add_child(loadout)

	if flow.can_enter_fallen_ending():
		var ascend := Kit.button("外神之肉共鸣已成 · 跳过头目直接「回归神的怀抱」（局外残屑 -70%）", 46)
		ascend.pressed.connect(func():
			if flow.enter_fallen_god_ending():
				fallen_ending.emit()
		)
		box.add_child(ascend)
	else:
		var go := Kit.button("确认载匣布置 · 推门进入实时深廊战", 38)
		go.disabled = not flow.can_confirm()
		go.pressed.connect(func():
			if flow.enter_action_battle():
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
