extends Control

const Kit = preload("res://scripts/ui/ui_kit.gd")

signal finished

var flow: RunFlow
var events: Array = []
var cursor := 0
var skipped := false
var done := false
var ticker: Timer
var log_box: VBoxContainer
var log_scroll: ScrollContainer
var player_fill: ColorRect
var enemy_fill: ColorRect
var player_text: Label
var enemy_text: Label
var status: Label


func setup(run: RunFlow) -> void:
	flow = run
	events = run.last_result.get("events", [])


func _ready() -> void:
	_build()
	_apply_state(_opening_state())
	ticker = Timer.new()
	ticker.wait_time = 0.22
	ticker.timeout.connect(_tick)
	add_child(ticker)
	ticker.start()


func _build() -> void:
	var room = flow.current_room()
	var enemy = flow.current_enemy()
	var weapon = GameData.db.weapon(flow.weapon_id)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	add_child(margin)
	var box := Kit.column(10)
	margin.add_child(box)
	var header := Kit.row()
	status = Kit.label("结算中", 32, Color("f0e2c4"))
	header.add_child(status)
	var title = "%s · %s" % [flow.stage_label(), str(room.name)]
	if bool(room.elite):
		title += " · 精英"
	header.add_child(Kit.label(title, 20, Color("d9d0c2")))
	box.add_child(header)

	var stage := Kit.row(18)
	stage.add_child(_fighter(true, weapon, str(room.sprite)))
	stage.add_child(_fighter(false, enemy, flow.current_sprite()))
	box.add_child(stage)

	log_scroll = ScrollContainer.new()
	log_scroll.custom_minimum_size = Vector2(0, 280)
	log_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	log_box = Kit.column(4)
	log_scroll.add_child(log_box)
	box.add_child(log_scroll)

	var skip := Kit.button("跳过")
	skip.pressed.connect(_skip)
	box.add_child(skip)


func _fighter(is_player: bool, data: Dictionary, enemy_sprite: String) -> Control:
	var panel := Kit.card(is_player)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var body := Kit.column(8)
	var line := Kit.row(10)
	if is_player:
		line.add_child(Kit.plate(Kit.sprite("investigator_idle", 128), Color("243038")))
		line.add_child(Kit.weapon_icon(data, 48))
		var text := Kit.column(4)
		text.add_child(Kit.label("你 · " + str(data.name), 20))
		player_text = Kit.label("", 16)
		text.add_child(player_text)
		player_fill = _bar(text, Color("7dba8a"))
		line.add_child(text)
	else:
		line.add_child(Kit.plate(Kit.sprite(enemy_sprite, 128), Color("2c2836")))
		var text := Kit.column(4)
		text.add_child(Kit.label(str(data.name), 20))
		enemy_text = Kit.label("", 16)
		text.add_child(enemy_text)
		enemy_fill = _bar(text, Color("c46b62"))
		line.add_child(text)
	body.add_child(line)
	panel.add_child(body)
	return panel


func _bar(host: VBoxContainer, color: Color) -> ColorRect:
	var back := ColorRect.new()
	back.custom_minimum_size = Vector2(280, 16)
	back.color = Color("12141c")
	var fill := ColorRect.new()
	fill.color = color
	fill.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.add_child(fill)
	host.add_child(back)
	return fill


func _opening_state() -> Dictionary:
	var enemy = flow.current_enemy()
	return {
		"player_hp": flow.entry_hp,
		"player_max_hp": flow.max_hp(),
		"player_armor": 0,
		"enemy_hp": int(enemy.hp),
		"enemy_max_hp": int(enemy.hp),
		"enemy_armor": int(enemy.armor),
	}


func _tick() -> void:
	if skipped:
		return
	if cursor >= events.size():
		_finish()
		return
	_show_event(events[cursor])
	cursor += 1


func _show_event(event: Dictionary) -> void:
	_apply_state(event)
	var line := Kit.label("%.1f 秒 · %s" % [float(event.t), str(event.text)], 16, _kind_color(str(event.kind)))
	log_box.add_child(line)
	log_scroll.scroll_vertical = 100000


func _apply_state(state: Dictionary) -> void:
	var player_hp = int(state.player_hp)
	var player_max = max(int(state.player_max_hp), 1)
	var enemy_hp = int(state.enemy_hp)
	var enemy_max = max(int(state.enemy_max_hp), 1)
	player_text.text = "生命 %d/%d · 护甲 %d" % [player_hp, player_max, int(state.player_armor)]
	enemy_text.text = "生命 %d/%d · 护甲 %d" % [enemy_hp, enemy_max, int(state.enemy_armor)]
	_set_fill(player_fill, float(player_hp) / float(player_max))
	_set_fill(enemy_fill, float(enemy_hp) / float(enemy_max))


func _set_fill(fill: ColorRect, ratio: float) -> void:
	if fill == null:
		return
	fill.anchor_right = clampf(ratio, 0.0, 1.0)
	fill.offset_right = 0
	fill.offset_left = 0


func _kind_color(kind: String) -> Color:
	match kind:
		"player":
			return Color("c9e0c8")
		"dot":
			return Color("e0c39a")
		"enemy":
			return Color("f0c2ba")
		_:
			return Color("f3ecdf")


func _skip() -> void:
	if skipped:
		return
	skipped = true
	while cursor < events.size():
		_show_event(events[cursor])
		cursor += 1
	_finish()


func _finish() -> void:
	if done:
		return
	done = true
	if ticker:
		ticker.stop()
	finished.emit()
