extends Control

const Kit = preload("res://scripts/ui/ui_kit.gd")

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
	var weapon = GameData.db.weapon(flow.weapon_id)
	var header := Kit.row(12)
	header.add_child(Kit.weapon_icon(weapon, 64))
	var titles := Kit.column(4)
	if flow.phase == "route_choice":
		titles.add_child(Kit.label("二选一选路", 32, Color("f0e2c4")))
		titles.add_child(Kit.label("选一条路。", 16, Color("d9d0c2")))
	elif flow.phase == "reward_next":
		titles.add_child(Kit.label("已选取", 32, Color("f0e2c4")))
		var next_note := "本关奖励已选取，可进入下一关。"
		if flow.is_floor_end():
			next_note = "第 5 关精英已击败，继续查看本层结果。" if flow.floor <= 1 else "本层 Boss 已击败，继续查看本层结果。"
		titles.add_child(Kit.label(next_note, 16, Color("d9d0c2")))
	elif flow.phase == "reward_passive":
		titles.add_child(Kit.label("被动三选一", 32, Color("f0e2c4")))
		titles.add_child(Kit.label("必须选取 1 件（同屏三张不重复，跨场可再抽到同一件）。", 16, Color("b7ad9e")))
	else:
		titles.add_child(Kit.label("连携三选一", 32, Color("f0e2c4")))
		titles.add_child(Kit.label("必须选取 1 件（同屏三张不重复，跨场可再抽到同一件）。", 16, Color("b7ad9e")))
	titles.add_child(Kit.label("残屑 +%d" % flow.scrap_notice, 22, Color("e6c98a")))
	titles.add_child(Kit.label(str(weapon.name), 16, Color("b7ad9e")))
	header.add_child(titles)
	box.add_child(header)

	if flow.phase == "route_choice":
		var routes := Kit.row(12)
		for index in flow.route_choices.size():
			var route := Kit.button(_route_label(str(flow.route_choices[index])))
			route.pressed.connect(_choose_route.bind(index))
			routes.add_child(route)
		box.add_child(routes)
		return

	if flow.phase == "reward_next":
		var next := Kit.button("下一关")
		next.pressed.connect(func():
			flow.next_stage()
			advance.emit()
		)
		box.add_child(next)
		return

	var choices = flow.link_choices if flow.phase == "reward_link" else flow.passive_choices
	var cards := Kit.row(12)
	for item in choices:
		cards.add_child(_choice(item, flow.phase == "reward_passive"))
	box.add_child(cards)
	var pick := Kit.button("选取")
	pick.disabled = selected_id == ""
	pick.pressed.connect(_pick)
	box.add_child(pick)


func _choice(item: Dictionary, is_passive: bool) -> Control:
	var id = str(item.id)
	var panel := Kit.card(id == selected_id, str(item.rarity))
	panel.custom_minimum_size = Vector2(240, 220)
	var body := Kit.column(8)
	var line := Kit.row(8)
	var rarity_text := Kit.rarity_name(str(item.rarity))
	var tag_color := Kit.passive_color(str(item.rarity)) if is_passive else Kit.rarity_color(str(item.rarity))
	var kind_text := ("被动 · %s" % rarity_text) if is_passive else ("连携 · %s" % rarity_text)
	if is_passive:
		line.add_child(Kit.passive_swatch(item, 32))
	else:
		line.add_child(Kit.link_swatch(item, 32))
	line.add_child(Kit.label(kind_text, 14, tag_color))
	body.add_child(line)
	body.add_child(Kit.label(str(item.name), 22))
	body.add_child(Kit.label(str(item.flavor), 15, Color("b7ad9e")))
	body.add_child(Kit.label(str(item.effect_text), 16, Color("f3ecdf")))
	var mark := Kit.button("已选中" if id == selected_id else "选中")
	mark.pressed.connect(_select.bind(id))
	body.add_child(mark)
	panel.add_child(body)
	return panel


func _select(id: String) -> void:
	selected_id = id
	call_deferred("_rebuild")


func _pick() -> void:
	if selected_id == "":
		return
	var ok = false
	if flow.phase == "reward_link":
		ok = flow.pick_link(selected_id)
	elif flow.phase == "reward_passive":
		ok = flow.pick_passive(selected_id)
	if ok:
		selected_id = ""
		advance.emit()


func _choose_route(index: int) -> void:
	if flow.choose_route(index):
		advance.emit()


func _route_label(kind: String) -> String:
	var label = flow.room_type_label(kind)
	var next_room = GameData.db.room(flow.stage + 1, flow.floor)
	var short_name = str(next_room.get("name", ""))
	if short_name == "":
		return label
	return "%s · %s" % [label, short_name]
