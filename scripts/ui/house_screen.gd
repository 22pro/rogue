extends Control

const Kit = preload("res://scripts/ui/ui_kit.gd")

signal start_run


func _ready() -> void:
	call_deferred("_rebuild")


func _rebuild() -> void:
	for child in get_children():
		child.free()
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 28
	root.offset_top = 16
	root.offset_right = -28
	root.offset_bottom = -16
	root.add_theme_constant_override("separation", 10)
	add_child(root)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var box := Kit.column(12)
	scroll.add_child(box)
	box.add_child(Kit.label("深廊调查", 36, Color("f0e2c4")))
	box.add_child(Kit.label("你在一间旧屋里醒来。走廊还没开门。", 18, Color("b7ad9e")))
	box.add_child(Kit.label("残屑 %d" % int(MetaState.data.scrap), 22, Color("e6c98a")))

	var db = GameData.db
	box.add_child(Kit.label("仓库", 26))
	box.add_child(Kit.label("只能带走一把初级武器。", 16, Color("b7ad9e")))
	var weapons := Kit.row(12)
	for id in ["weapon_revolver_old", "weapon_folding_knife", "weapon_flashlight_baton"]:
		weapons.add_child(_weapon_card(db.weapon(id)))
	box.add_child(weapons)

	var lower := Kit.row(16)
	box.add_child(lower)

	var altar_col := Kit.column(12)
	altar_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	altar_col.size_flags_stretch_ratio = 1.0
	lower.add_child(altar_col)
	altar_col.add_child(Kit.label("诡异祭坛", 26))
	altar_col.add_child(Kit.label("消耗 1 残屑，随机带上 1 个普通连携和 1 个普通被动。", 16, Color("b7ad9e")))
	altar_col.add_child(_altar(db))
	if not MetaState.data.stash_links.is_empty() or not MetaState.data.stash_passives.is_empty():
		altar_col.add_child(Kit.label("已经带上", 18))
		altar_col.add_child(_stash(db))

	var upgrade_col := Kit.column(12)
	upgrade_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	upgrade_col.size_flags_stretch_ratio = 1.0
	lower.add_child(upgrade_col)
	upgrade_col.add_child(Kit.label("购置", 26))
	var upgrades := Kit.row(12)
	upgrades.add_child(_upgrade("meta_hp_1", "加固身体", "生命上限 +10"))
	upgrades.add_child(_upgrade("meta_damage_1", "磨利武器", "伤害 +1"))
	upgrade_col.add_child(upgrades)

	var footer := Kit.row(12)
	root.add_child(footer)
	var go := Kit.button("出发")
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	go.size_flags_stretch_ratio = 3.0
	go.pressed.connect(func(): start_run.emit())
	footer.add_child(go)
	var reset := Kit.button("清空局外")
	reset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset.size_flags_stretch_ratio = 1.0
	reset.pressed.connect(func():
		MetaState.reset_progress()
		call_deferred("_rebuild")
	)
	footer.add_child(reset)



func _weapon_card(weapon: Dictionary) -> Control:
	var selected = str(MetaState.data.weapon_id) == str(weapon.id)
	var panel := Kit.card(selected)
	var body := Kit.row(10)
	body.add_child(Kit.weapon_icon(weapon, 64))
	var text := Kit.column(4)
	var title = str(weapon.name)
	if selected:
		title += " · 已选择"
	text.add_child(Kit.label(title, 20))
	text.add_child(Kit.label(str(weapon.flavor), 14, Color("b7ad9e")))
	text.add_child(Kit.label("伤害 %d · 间隔 %s · 暴击 %s" % [
		int(weapon.base_damage),
		Kit.seconds(float(weapon.attack_interval)),
		Kit.percent(float(weapon.crit_chance)),
	], 15))
	body.add_child(text)
	var pick := Kit.button("已选择" if selected else "选取")
	pick.disabled = selected
	pick.pressed.connect(_choose_weapon.bind(str(weapon.id)))
	text.add_child(pick)
	panel.add_child(body)
	return panel


func _choose_weapon(id: String) -> void:
	MetaState.choose_weapon(id)
	call_deferred("_rebuild")


func _altar(db) -> Control:
	var panel := Kit.card()
	var body := Kit.column(8)
	var offer_link = str(MetaState.data.altar_link)
	if offer_link == "":
		var spend := Kit.button("消耗 1 残屑")
		spend.disabled = int(MetaState.data.scrap) < 1
		spend.pressed.connect(func():
			if MetaState.altar_spend():
				call_deferred("_rebuild")
		)
		body.add_child(spend)
		if int(MetaState.data.scrap) < 1:
			body.add_child(Kit.label("残屑不足", 15, Color("d08a7a")))
	else:
		var link = db.link(offer_link)
		var passive = db.passive(str(MetaState.data.altar_passive))
		var line := Kit.row(8)
		line.add_child(Kit.link_swatch(link, 32))
		line.add_child(Kit.label("连携 · " + str(link.name), 18))
		line.add_child(Kit.passive_swatch(passive, 32))
		line.add_child(Kit.label("被动 · " + str(passive.name), 18))
		body.add_child(line)
		body.add_child(Kit.label(str(link.effect_text) + "　" + str(passive.effect_text), 15, Color("d9d0c2")))
		var actions := Kit.row(8)
		var take := Kit.button("选取")
		take.pressed.connect(func():
			var message = MetaState.altar_take()
			if message != "":
				_note = message
			else:
				_note = ""
			call_deferred("_rebuild")
		)
		var refresh := Kit.button("刷新（1 残屑）")
		refresh.disabled = int(MetaState.data.scrap) < 1
		refresh.pressed.connect(func():
			if not MetaState.altar_refresh():
				_note = "残屑不足"
			call_deferred("_rebuild")
		)
		actions.add_child(take)
		actions.add_child(refresh)
		body.add_child(actions)
		if _note != "":
			body.add_child(Kit.label(_note, 15, Color("d08a7a")))
	panel.add_child(body)
	return panel


var _note := ""


func _stash(db) -> Control:
	var panel := Kit.card()
	var body := Kit.column(4)
	var index = 0
	for id in MetaState.data.stash_links:
		var item = db.link(str(id))
		var line := Kit.row(8)
		line.add_child(Kit.link_swatch(item, 32))
		line.add_child(Kit.label(str(item.name), 16))
		var drop := Kit.button("丢弃")
		drop.custom_minimum_size = Vector2(88, 36)
		drop.pressed.connect(_drop_link.bind(index))
		line.add_child(drop)
		body.add_child(line)
		index += 1
	index = 0
	for id in MetaState.data.stash_passives:
		var item = db.passive(str(id))
		var line := Kit.row(8)
		line.add_child(Kit.passive_swatch(item, 32))
		line.add_child(Kit.label(str(item.name), 16))
		var drop := Kit.button("丢弃")
		drop.custom_minimum_size = Vector2(88, 36)
		drop.pressed.connect(_drop_passive.bind(index))
		line.add_child(drop)
		body.add_child(line)
		index += 1
	panel.add_child(body)
	return panel


func _drop_link(index: int) -> void:
	MetaState.discard_stash_link(index)
	call_deferred("_rebuild")


func _drop_passive(index: int) -> void:
	MetaState.discard_stash_passive(index)
	call_deferred("_rebuild")


func _upgrade(id: String, title: String, detail: String) -> Control:
	var owned = false
	if id == "meta_hp_1":
		owned = bool(MetaState.data.upgrade_hp)
	elif id == "meta_damage_1":
		owned = bool(MetaState.data.upgrade_damage)
	var panel := Kit.card(owned)
	var body := Kit.column(6)
	body.add_child(Kit.label(title, 18))
	body.add_child(Kit.label(detail + " · 3 残屑", 15, Color("d9d0c2")))
	if owned:
		body.add_child(Kit.label("已购置", 16, Color("e6c98a")))
	else:
		var buy := Kit.button("购置")
		buy.disabled = int(MetaState.data.scrap) < 3
		buy.pressed.connect(func():
			MetaState.buy_upgrade(id)
			call_deferred("_rebuild")
		)
		body.add_child(buy)
		if int(MetaState.data.scrap) < 3:
			body.add_child(Kit.label("残屑不足", 14, Color("d08a7a")))
	panel.add_child(body)
	return panel
