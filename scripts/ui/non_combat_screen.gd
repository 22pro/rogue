extends Control

const Kit = preload("res://scripts/ui/ui_kit.gd")

signal leave

var flow: RunFlow
var selected_id := ""


func setup(run: RunFlow) -> void:
	flow = run


func _ready() -> void:
	var box := Kit.page(self)
	box.add_child(Kit.label(flow.room_type_label(flow.room_type), 36, Color("f0e2c4")))
	box.add_child(Kit.label(flow.stage_label(), 18, Color("b7ad9e")))
	match flow.room_type:
		"rest":
			box.add_child(Kit.label("先坐一会儿。", 22, Color("d9d0c2")))
			box.add_child(_leave_button("下一关"))
		"reward":
			if flow.room_reward_pool == "":
				box.add_child(Kit.label("这里不用打。拿一件就走。", 22, Color("d9d0c2")))
				box.add_child(_leave_button("下一关"))
			else:
				_build_room_reward(box)
		"shop":
			box.add_child(Kit.label("看看就好，也可以换走一件。", 22, Color("d9d0c2")))
			var actions := Kit.row(12)
			var trade := Kit.button("换走")
			trade.disabled = true
			actions.add_child(trade)
			actions.add_child(_leave_button("离开"))
			box.add_child(actions)
		_:
			box.add_child(_leave_button("下一关"))



func _build_room_reward(box: VBoxContainer) -> void:
	var is_passive = flow.room_reward_pool == "passive"
	box.add_child(Kit.label("被动三选一" if is_passive else "连携三选一", 28, Color("f0e2c4")))
	box.add_child(Kit.label("这里不用打。拿一件就走。", 22, Color("d9d0c2")))
	var cards := Kit.row(12)
	for item in flow.room_reward_choices():
		cards.add_child(_choice(item, is_passive))
	box.add_child(cards)
	var pick := Kit.button("选取")
	pick.disabled = selected_id == ""
	pick.pressed.connect(_pick_room_reward)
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


func _pick_room_reward() -> void:
	if selected_id == "":
		return
	if flow.pick_room_reward(selected_id):
		selected_id = ""
		leave.emit()


func _rebuild() -> void:
	for child in get_children():
		child.free()
	_ready()


func _leave_button(text: String) -> Button:
	var button := Kit.button(text)
	button.pressed.connect(func(): leave.emit())
	return button
