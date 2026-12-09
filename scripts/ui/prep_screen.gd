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
	var room = flow.current_room()
	var enemy = flow.current_enemy()
	var weapon = GameData.db.weapon(flow.weapon_id)
	var header := Kit.row()
	header.add_child(Kit.label("布置", 32, Color("f0e2c4")))
	var stage_name = "%s · %s" % [flow.stage_label(), str(room.name)]
	if bool(room.elite):
		stage_name += " · 精英"
	header.add_child(Kit.label(stage_name, 20, Color("d9d0c2")))
	box.add_child(header)
	box.add_child(Kit.label("生命 %d/%d · 残屑 %d" % [flow.hp, flow.max_hp(), int(flow.meta.scrap)], 18))

	var top := Kit.row(16)
	var foe := Kit.card(bool(room.elite), "epic" if bool(room.elite) else "")
	var foe_body := Kit.row(10)
	foe_body.add_child(Kit.plate(Kit.sprite(flow.current_sprite(), 128), Color("2c2836")))
	var foe_text := Kit.column(4)
	foe_text.add_child(Kit.label(str(enemy.name), 22))
	foe_text.add_child(Kit.label("生命 %d · 攻击 %d · 间隔 %s · 护甲 %d" % [
		int(enemy.hp), int(enemy.damage), Kit.seconds(float(enemy.attack_interval)), int(enemy.armor)
	], 15))
	foe_text.add_child(Kit.label(str(enemy.special_text), 15, Color("b7ad9e")))
	foe_body.add_child(foe_text)
	foe.add_child(foe_body)
	top.add_child(foe)

	var arm := Kit.card(true)
	var arm_body := Kit.row(10)
	arm_body.add_child(Kit.weapon_icon(weapon, 64))
	var arm_text := Kit.column(4)
	arm_text.add_child(Kit.label(str(weapon.name), 22))
	arm_text.add_child(Kit.label(str(weapon.flavor), 14, Color("b7ad9e")))
	arm_text.add_child(Kit.label("伤害 %d · 间隔 %s · 暴击 %s" % [
		int(weapon.base_damage),
		Kit.seconds(float(weapon.attack_interval)),
		Kit.percent(float(weapon.crit_chance)),
	], 15))
	arm_body.add_child(arm_text)
	arm.add_child(arm_body)
	top.add_child(arm)
	box.add_child(top)

	box.add_child(Kit.label("连携（左 → 右，%d/%d）" % [flow.chain.size(), int(GameData.db.balance.chain_slots)], 22))
	box.add_child(Kit.label("先结算全部加法，再结算全部乘法，然后才是被动。仅战前可改链路，没装上的不生效。", 15, Color("b7ad9e")))
	var slots := Kit.row(8)
	for index in 4:
		slots.add_child(_chain_slot(index))
	box.add_child(slots)
	var chain_buttons := Kit.row(8)
	var left := Kit.button("左移")
	var right := Kit.button("右移")
	var off := Kit.button("卸下")
	left.disabled = selected_chain <= 0 or selected_chain >= flow.chain.size()
	right.disabled = selected_chain < 0 or selected_chain >= flow.chain.size() - 1
	off.disabled = selected_chain < 0 or selected_chain >= flow.chain.size()
	left.pressed.connect(func():
		flow.move_chain(selected_chain, -1)
		selected_chain = maxi(selected_chain - 1, 0)
		_rebuild()
	)
	right.pressed.connect(func():
		flow.move_chain(selected_chain, 1)
		selected_chain = mini(selected_chain + 1, flow.chain.size() - 1)
		_rebuild()
	)
	off.pressed.connect(func():
		flow.unequip_chain(selected_chain)
		selected_chain = -1
		_rebuild()
	)
	chain_buttons.add_child(left)
	chain_buttons.add_child(right)
	chain_buttons.add_child(off)
	box.add_child(chain_buttons)

	box.add_child(Kit.label("持有的连携（%d/%d）" % [flow.owned_links.size(), int(GameData.db.balance.link_hold_cap)], 18))
	box.add_child(_owned_links())
	if flow.over_link_cap():
		box.add_child(Kit.label("连携超过 8 件，先丢弃再确认。", 16, Color("d08a7a")))

	box.add_child(Kit.label("被动（已装 %d/%d · 持有 %d/%d）" % [
		flow.equipped_passives.size(),
		int(GameData.db.balance.passive_equip_cap),
		flow.owned_passives.size(),
		int(GameData.db.balance.passive_hold_cap),
	], 22))
	box.add_child(_owned_passives())
	if flow.over_passive_cap():
		box.add_child(Kit.label("被动超过 8 件，先丢弃再确认。", 16, Color("d08a7a")))

	var preview = flow.preview()
	box.add_child(Kit.label("非暴击伤害 %d · 连射 %d · 间隔 %s · 暴击 %s" % [
		int(preview.shown_damage),
		int(preview.multicast),
		Kit.seconds(float(preview.interval)),
		Kit.percent(float(preview.crit)),
	], 18, Color("e6c98a")))
	for note in preview.notes:
		box.add_child(Kit.label(str(note), 15, Color("c8d7c2")))

	var go := Kit.button("确认布置")
	go.disabled = not flow.can_confirm()
	go.pressed.connect(func():
		if flow.confirm_prep():
			confirmed.emit()
	)
	box.add_child(go)


func _chain_slot(index: int) -> Control:
	var filled = index < flow.chain.size()
	var item := {}
	if filled:
		item = GameData.db.link(flow._link_id(flow.chain[index]))
	var panel := Kit.card(index == selected_chain, str(item.get("rarity", "")) if filled else "")
	panel.custom_minimum_size = Vector2(180, 84)
	var body := Kit.row(8)
	if filled:
		body.add_child(Kit.link_swatch(item, 32))
		body.add_child(Kit.label("%d  %s" % [index + 1, str(item.name)], 16))
	else:
		body.add_child(Kit.empty_slot_swatch(32))
		body.add_child(Kit.label("%d  空" % [index + 1], 16, Color("8d8794")))
	var pick := Kit.button(("已选中" if index == selected_chain else "选中") if filled else "空")
	pick.disabled = not filled
	pick.pressed.connect(_select_chain.bind(index))
	body.add_child(pick)
	panel.add_child(body)
	return panel


func _select_chain(index: int) -> void:
	selected_chain = index
	call_deferred("_rebuild")


func _owned_links() -> Control:
	var wrap := Kit.column(6)
	if flow.owned_links.is_empty():
		wrap.add_child(Kit.label("还没有连携。", 15, Color("8d8794")))
		return wrap
	for item in flow.owned_links:
		var data = GameData.db.link(str(item.id))
		var equipped = flow.chain.has(str(item.uid))
		var line := Kit.row(8)
		line.add_child(Kit.link_swatch(data, 32))
		var rarity_label := Kit.rarity_name(str(data.get("rarity", "")))
		var text = ("[%s] %s" % [rarity_label, str(data.name)]) if rarity_label != "" else str(data.name)
		if equipped:
			text += " · 已装上"
		line.add_child(Kit.label(text + "　" + str(data.effect_text), 16))
		if not equipped:
			var put := Kit.button("装上")
			put.custom_minimum_size = Vector2(88, 36)
			put.disabled = flow.chain.size() >= int(GameData.db.balance.chain_slots)
			put.pressed.connect(_equip_link.bind(str(item.uid)))
			line.add_child(put)
		if flow.over_link_cap():
			var drop := Kit.button("丢弃")
			drop.custom_minimum_size = Vector2(88, 36)
			drop.pressed.connect(_discard_link.bind(str(item.uid)))
			line.add_child(drop)
		wrap.add_child(line)
	return wrap


func _owned_passives() -> Control:
	var wrap := Kit.column(6)
	if flow.owned_passives.is_empty():
		wrap.add_child(Kit.label("还没有被动。", 15, Color("8d8794")))
		return wrap
	for item in flow.owned_passives:
		var data = GameData.db.passive(str(item.id))
		var equipped = flow.equipped_passives.has(str(item.uid))
		var line := Kit.row(8)
		line.add_child(Kit.passive_swatch(data, 32))
		var rarity_label := Kit.rarity_name(str(data.get("rarity", "")))
		var text = ("[%s] %s" % [rarity_label, str(data.name)]) if rarity_label != "" else str(data.name)
		if equipped:
			text += " · 已装上"
		line.add_child(Kit.label(text + "　" + str(data.effect_text), 16))
		var toggle := Kit.button("卸下" if equipped else "装上")
		toggle.custom_minimum_size = Vector2(88, 36)
		toggle.disabled = not equipped and flow.equipped_passives.size() >= int(GameData.db.balance.passive_equip_cap)
		toggle.pressed.connect(_toggle_passive.bind(str(item.uid)))
		line.add_child(toggle)
		if flow.over_passive_cap():
			var drop := Kit.button("丢弃")
			drop.custom_minimum_size = Vector2(88, 36)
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
