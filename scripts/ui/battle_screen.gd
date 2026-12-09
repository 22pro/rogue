extends Control

const Kit = preload("res://scripts/ui/ui_kit.gd")
const GlossaryScript = preload("res://scripts/ui/glossary.gd")

signal finished

var flow: RunFlow
var events: Array = []
var cursor := 0
var skipped := false
var done := false
var speed_mult := 1.0
var ticker: Timer
var log_box: VBoxContainer
var log_scroll: ScrollContainer
var player_fill: ColorRect
var enemy_fill: ColorRect
var player_text: Label
var enemy_text: Label
var timer_label: Label
var center_note: Label
var banner_flow: HFlowContainer
var player_sprite: TextureRect
var enemy_sprite: TextureRect
var player_float_anchor: Control
var enemy_float_anchor: Control
var float_seq := 0
var enemy_base_tint := Color.WHITE
var chain_nodes: Array = []
var speed_btn: Button


func setup(run: RunFlow) -> void:
	flow = run
	events = run.last_result.get("events", [])


func _ready() -> void:
	_build()
	_apply_state(_opening_state())
	ticker = Timer.new()
	ticker.one_shot = true
	ticker.timeout.connect(_tick)
	add_child(ticker)
	_schedule_next(0.18)


func _build() -> void:
	var room := flow.current_room()
	var enemy := flow.current_enemy()
	var weapon := flow.current_weapon()

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	add_child(margin)

	var box := Kit.column(10)
	margin.add_child(box)

	var header := Kit.row(10)
	header.add_child(Kit.label("自动战斗", 28, Color("f0e2c4")))
	header.add_child(Kit.badge("%s · %s" % [flow.stage_label(), str(room.get("name", ""))], Color("e6c98a")))
	timer_label = Kit.badge("0.0 秒", Color("9cc4ff")).get_child(0) as Label
	header.add_child(timer_label.get_parent())
	speed_btn = Kit.button("倍速 1x", 36)
	speed_btn.custom_minimum_size = Vector2(106, 36)
	speed_btn.pressed.connect(_cycle_speed)
	header.add_child(speed_btn)
	var ms := Kit.meta_node()
	var mute_txt := "声音：静音" if (ms != null and bool(ms.data.get("muted", false))) else "声音：开"
	var mute_btn := Kit.button(mute_txt, 36)
	mute_btn.custom_minimum_size = Vector2(106, 36)
	mute_btn.pressed.connect(func():
		if ms != null and ms.has_method("toggle_mute"):
			var muted_now: bool = bool(ms.toggle_mute())
			mute_btn.text = "声音：静音" if muted_now else "声音：开"
	)
	header.add_child(mute_btn)
	var skip := Kit.button("跳过结算", 36)
	skip.custom_minimum_size = Vector2(120, 36)
	skip.pressed.connect(_skip)
	header.add_child(skip)
	box.add_child(header)

	# 战斗舞台
	var stage_panel := Kit.card(false, "")
	stage_panel.custom_minimum_size = Vector2(0, 236)
	var stage_row := Kit.row(16)
	stage_row.alignment = BoxContainer.ALIGNMENT_CENTER
	stage_panel.add_child(stage_row)

	stage_row.add_child(_fighter_panel(true, weapon, "investigator_idle"))

	var mid_col := Kit.column(8)
	mid_col.custom_minimum_size = Vector2(240, 0)
	mid_col.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mid_col.alignment = BoxContainer.ALIGNMENT_CENTER
	mid_col.add_child(Kit.badge("VS", Color("f2d08b")))
	center_note = Kit.label("开火序列就绪……", 15, Color("e8dfd0"))
	center_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mid_col.add_child(center_note)
	banner_flow = HFlowContainer.new()
	banner_flow.alignment = FlowContainer.ALIGNMENT_CENTER
	banner_flow.add_theme_constant_override("h_separation", 6)
	banner_flow.add_theme_constant_override("v_separation", 4)
	mid_col.add_child(banner_flow)
	var preview := flow.preview()
	var fusions: Array = preview.get("triggered_fusions", [])
	if not fusions.is_empty():
		mid_col.add_child(Kit.badge("反应：" + " · ".join(PackedStringArray(fusions)), Color("68cc7d")))
	stage_row.add_child(mid_col)

	stage_row.add_child(_fighter_panel(false, enemy, flow.current_sprite()))
	box.add_child(stage_panel)

	# 下方连携槽逐格亮起条
	box.add_child(_build_chain_bar(weapon))

	# 战报滚动区
	log_scroll = ScrollContainer.new()
	log_scroll.custom_minimum_size = Vector2(0, 140)
	log_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	log_box = Kit.column(3)
	log_scroll.add_child(log_box)
	box.add_child(log_scroll)


func _fighter_panel(is_player: bool, data: Dictionary, sprite_key: String) -> Control:
	var is_aber := (not is_player) and bool(data.get("is_aberration", false))
	var panel := Kit.card(is_player, str(data.get("rarity", "")) if is_player else ("purple" if is_aber else ""))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var col := Kit.column(8)
	var top := Kit.row(12)

	var sprite_host := Control.new()
	sprite_host.custom_minimum_size = Vector2(128, 128)
	var spr := Kit.sprite(sprite_key, 120)
	spr.position = Vector2(4, 4)
	sprite_host.add_child(spr)

	var float_anchor := Control.new()
	float_anchor.position = Vector2(100, 12) if is_player else Vector2(-54, 12)
	sprite_host.add_child(float_anchor)

	if is_player:
		player_sprite = spr
		player_float_anchor = float_anchor
		top.add_child(sprite_host)
		var info := Kit.column(4)
		info.add_child(Kit.label("调查员 · " + str(data.get("name", "")), 19))
		player_text = Kit.label("", 15)
		info.add_child(player_text)
		player_fill = _bar(info, Color("68cc7d"))
		top.add_child(info)
	else:
		var info := Kit.column(4)
		var e_title := Kit.row(6)
		e_title.add_child(Kit.label_fit(str(data.get("name", "")), 19))
		if is_aber:
			e_title.add_child(Kit.badge("异形体 · %s" % str(data.get("mutation_tag", "变异")), Color("ff8ae2")))
			enemy_base_tint = Color(str(data.get("sprite_tint", "ffffff")))
		else:
			enemy_base_tint = Color.WHITE
		spr.modulate = enemy_base_tint
		info.add_child(e_title)
		enemy_text = Kit.label("", 15)
		info.add_child(enemy_text)
		enemy_fill = _bar(info, Color("d46a62"))
		top.add_child(info)
		enemy_sprite = spr
		enemy_float_anchor = float_anchor
		top.add_child(sprite_host)

	col.add_child(top)
	panel.add_child(col)
	return panel


func _build_chain_bar(weapon: Dictionary) -> Control:
	var panel := Kit.card(false, "")
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 4)
	chain_nodes.clear()
	var w_badge := Kit.badge(str(weapon.get("name", "武器")), Kit.rarity_color(str(weapon.get("rarity", "white"))))
	row.add_child(w_badge)
	chain_nodes.append(w_badge)
	for uid in flow.chain:
		if str(uid) == "":
			continue
		row.add_child(Kit.label_fit("→", 16, Color("8d8794")))
		var l_def := Kit.db().link(flow._link_id(str(uid)))
		var b := Kit.badge(str(l_def.get("name", "")), Kit.rarity_color(str(l_def.get("rarity", "white"))))
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		b.tooltip_text = GlossaryScript.link_tooltip(l_def, Kit.db())
		row.add_child(b)
		chain_nodes.append(b)
	if flow.equipped_link_count() == 0:
		row.add_child(Kit.label("（未装填连携，空手直击）", 14, Color("8d8794")))
	panel.add_child(row)
	return panel


func _bar(host: VBoxContainer, color: Color) -> ColorRect:
	var back := ColorRect.new()
	back.custom_minimum_size = Vector2(240, 16)
	back.color = Color("12141c")
	var fill := ColorRect.new()
	fill.color = color
	fill.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.add_child(fill)
	host.add_child(back)
	return fill


func _opening_state() -> Dictionary:
	var enemy := flow.current_enemy()
	return {
		"player_hp": flow.entry_hp,
		"player_max_hp": flow.max_hp(),
		"player_armor": 0,
		"enemy_hp": int(enemy.get("hp", 1)),
		"enemy_max_hp": int(enemy.get("hp", 1)),
		"enemy_armor": int(enemy.get("armor", 0)),
	}


func _cycle_speed() -> void:
	if is_equal_approx(speed_mult, 1.0):
		speed_mult = 2.0
		speed_btn.text = "倍速 2x"
	elif is_equal_approx(speed_mult, 2.0):
		speed_mult = 4.0
		speed_btn.text = "倍速 4x"
	else:
		speed_mult = 1.0
		speed_btn.text = "倍速 1x"


func _schedule_next(delay_sec: float) -> void:
	if ticker == null or done or skipped:
		return
	ticker.wait_time = maxf(delay_sec / speed_mult, 0.04)
	ticker.start()


func _tick() -> void:
	if skipped or done:
		return
	if cursor >= events.size():
		_finish()
		return
	var ev: Dictionary = events[cursor]
	_show_event(ev)
	cursor += 1
	if cursor >= events.size():
		_schedule_next(0.55)
	else:
		var nxt_t := float(events[cursor].get("t", 0.0))
		var cur_t := float(ev.get("t", 0.0))
		var gap := clampf((nxt_t - cur_t) * 0.55, 0.14, 0.55)
		_schedule_next(gap)


func _show_event(event: Dictionary) -> void:
	_apply_state(event)
	var t_val := float(event.get("t", 0.0))
	if timer_label != null:
		timer_label.text = "%.1f 秒" % t_val
	var kind := str(event.get("kind", ""))
	var txt := str(event.get("text", ""))
	if center_note != null:
		center_note.text = txt
	var line := Kit.label("%.1f 秒 · %s" % [t_val, txt], 15, _kind_color(kind))
	log_box.add_child(line)
	log_scroll.scroll_vertical = 100000
	if not skipped and is_inside_tree():
		_animate_event(event)


func _animate_event(event: Dictionary) -> void:
	var kind := str(event.get("kind", ""))
	var amount := int(event.get("amount", 0))
	if kind == "player":
		_dash_sprite(player_sprite, 18.0)
		_hit_flash(enemy_sprite, -6.0)
		_pulse_chain_nodes(bool(event.get("reverse_echo", false)))
		_show_banners(event.get("banners", []))
		var is_crit := bool(event.get("is_crit", false))
		Kit.play_sfx("crit" if is_crit else "fire")
		if amount > 0:
			var tag := "暴击 -%d!" % amount if is_crit else "-%d" % amount
			var col := Color("ffcf5c") if is_crit else Color("f3ecdf")
			_spawn_float_text(enemy_float_anchor, tag, col, 22 if is_crit else 18)
		if float(event.get("enemy_delayed", 0.0)) > 0.0:
			_spawn_float_text(enemy_float_anchor, "延后!", Color("7be3ff"), 14, 24.0)
	elif kind == "dot":
		_hit_flash(enemy_sprite, -3.0)
		Kit.play_sfx("corrupt")
		if amount > 0:
			_spawn_float_text(enemy_float_anchor, "腐化 -%d" % amount, Color("b7ff8f"), 16)
	elif kind == "enemy":
		_dash_sprite(enemy_sprite, -18.0)
		if amount > 0:
			_hit_flash(player_sprite, 6.0)
			var loss := int(event.get("hp_loss", amount))
			var abs_val := int(event.get("absorbed", 0))
			Kit.play_sfx("hurt" if loss > 0 else "armor")
			if loss > 0:
				_spawn_float_text(player_float_anchor, "-%d" % loss, Color("ff7875"), 18)
			if abs_val > 0:
				_spawn_float_text(player_float_anchor, "格挡 %d" % abs_val, Color("7cbaff"), 14, 22.0)


func _dash_sprite(spr: TextureRect, dx: float) -> void:
	if spr == null or not is_instance_valid(spr):
		return
	var tw := create_tween()
	tw.tween_property(spr, "position:x", 4.0 + dx, 0.07)
	tw.tween_property(spr, "position:x", 4.0, 0.11)


func _hit_flash(spr: TextureRect, dx: float) -> void:
	if spr == null or not is_instance_valid(spr):
		return
	var rest_tint := enemy_base_tint if spr == enemy_sprite else Color.WHITE
	var tw := create_tween()
	tw.tween_property(spr, "modulate", Color(1.4, 0.65, 0.65, 1.0), 0.05)
	tw.parallel().tween_property(spr, "position:x", 4.0 + dx, 0.05)
	tw.tween_property(spr, "modulate", rest_tint, 0.12)
	tw.parallel().tween_property(spr, "position:x", 4.0, 0.12)


func _show_banners(banners) -> void:
	if banner_flow == null or not is_instance_valid(banner_flow):
		return
	if not (banners is Array) or (banners as Array).is_empty():
		return
	for ch in banner_flow.get_children():
		ch.queue_free()
	for b in banners:
		var txt := str(b)
		var col := Color("f2d08b")
		if txt.begins_with("仪式"):
			col = Color("68cc7d")
		elif txt.begins_with("深渊"):
			col = Color("d475ff")
		elif txt.begins_with("血契"):
			col = Color("ff7875")
		elif txt.begins_with("暴击"):
			col = Color("ffcf5c")
		elif txt.begins_with("折射") or txt.begins_with("逆序"):
			col = Color("9cc4ff")
		banner_flow.add_child(GlossaryScript.tag_pill(txt, txt, col))


func _pulse_chain_nodes(reverse := false) -> void:
	var n := chain_nodes.size()
	for i in n:
		var idx := (n - 1 - i) if reverse else i
		var node: Control = chain_nodes[idx]
		if not is_instance_valid(node):
			continue
		var delay := float(i) * 0.04 / speed_mult
		var tw := create_tween()
		tw.tween_interval(delay)
		tw.tween_property(node, "modulate", Color(1.45, 1.35, 1.0, 1.0), 0.06)
		tw.tween_property(node, "modulate", Color.WHITE, 0.12)


func _spawn_float_text(anchor: Control, txt: String, col: Color, fsize: int, y_off := 0.0) -> void:
	if anchor == null or not is_instance_valid(anchor):
		return
	var lbl := Label.new()
	lbl.text = txt
	lbl.add_theme_font_size_override("font_size", fsize)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", Color("0b0d14"))
	lbl.add_theme_constant_override("outline_size", 4)
	float_seq = (float_seq + 1) % 3
	var start_y := y_off + 14.0 + float(float_seq) * 20.0
	lbl.position = Vector2(-10, start_y)
	anchor.add_child(lbl)
	var tw := create_tween()
	tw.tween_property(lbl, "position:y", start_y - 28.0, 0.55)
	tw.parallel().tween_property(lbl, "modulate:a", 0.0, 0.55)
	tw.tween_callback(func():
		if is_instance_valid(lbl):
			lbl.queue_free()
	)


func _apply_state(state: Dictionary) -> void:
	var p_hp := int(state.player_hp)
	var p_max := maxi(int(state.player_max_hp), 1)
	var e_hp := int(state.enemy_hp)
	var e_max := maxi(int(state.enemy_max_hp), 1)
	player_text.text = "生命 %d/%d · 护甲 %d" % [p_hp, p_max, int(state.player_armor)]
	enemy_text.text = "生命 %d/%d · 护甲 %d" % [e_hp, e_max, int(state.enemy_armor)]
	_set_fill(player_fill, float(p_hp) / float(p_max))
	_set_fill(enemy_fill, float(e_hp) / float(e_max))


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
			return Color("b7ff8f")
		"enemy":
			return Color("f0c2ba")
		_:
			return Color("f3ecdf")


func _skip() -> void:
	if skipped:
		return
	skipped = true
	if ticker:
		ticker.stop()
	while cursor < events.size():
		_show_event(events[cursor])
		cursor += 1
	_finish()


func _finish() -> void:
	if done:
		return
	done = true
	if not skipped:
		Kit.play_sfx("victory" if bool(flow.last_result.get("win", false)) else "defeat")
	if ticker:
		ticker.stop()
	finished.emit()
