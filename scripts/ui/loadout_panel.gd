class_name LoadoutPanel
extends VBoxContainer

const Kit = preload("res://scripts/ui/ui_kit.gd")
const GlossaryScript = preload("res://scripts/ui/glossary.gd")

signal changed

var flow: RunFlow
var show_header := true
var status_note := ""
var selected_slot := -1


class DragTile:
	extends PanelContainer

	var drag_payload: Dictionary = {}
	var accept_kinds: Array = []
	var on_drop_cb: Callable
	var on_right_cb: Callable
	var on_left_cb: Callable

	func _get_drag_data(_at_position: Vector2) -> Variant:
		if drag_payload.is_empty():
			return null
		var preview := PanelContainer.new()
		var lbl := Label.new()
		lbl.text = str(drag_payload.get("label", "道具"))
		lbl.add_theme_font_size_override("font_size", 14)
		preview.add_child(lbl)
		set_drag_preview(preview)
		return drag_payload

	func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
		if typeof(data) != TYPE_DICTIONARY or accept_kinds.is_empty():
			return false
		var k := str((data as Dictionary).get("kind", ""))
		return accept_kinds.has(k)

	func _drop_data(_at_position: Vector2, data: Variant) -> void:
		if on_drop_cb.is_valid() and typeof(data) == TYPE_DICTIONARY:
			on_drop_cb.call(data as Dictionary)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed:
				if mb.button_index == MOUSE_BUTTON_RIGHT and on_right_cb.is_valid():
					accept_event()
					on_right_cb.call()
				elif mb.button_index == MOUSE_BUTTON_LEFT and on_left_cb.is_valid():
					accept_event()
					on_left_cb.call()


func setup(run: RunFlow, show_title := true) -> void:
	flow = run
	show_header = show_title
	if is_inside_tree():
		_rebuild()


func _ready() -> void:
	add_theme_constant_override("separation", 8)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if flow != null:
		_rebuild()


func _rebuild() -> void:
	for c in get_children():
		c.free()
	if flow == null:
		return
	var db := Kit.db()
	var slot_cap := flow.chain_slot_cap()
	if selected_slot >= flow.chain.size():
		selected_slot = -1

	# 1. 连携链标题与辅助微调条
	var preview_data := flow.preview()
	var steps: Array = preview_data.get("slot_steps", [])
	var chain_head := Kit.row(8)
	if show_header:
		chain_head.add_child(Kit.label("武器连携链（%d/%d 槽 · 左键拖拽重排/换位 · 右键单击快速上下场）" % [flow.chain.size(), slot_cap], 16, Color("f0e2c4")))
	else:
		chain_head.add_child(Kit.label("连携链（%d/%d 槽 · 拖拽换位 / 右键卸下）" % [flow.chain.size(), slot_cap], 15, Color("f0e2c4")))
	if selected_slot >= 0 and selected_slot < flow.chain.size():
		var left_btn := Kit.button("← 左移", 28)
		left_btn.disabled = selected_slot <= 0
		left_btn.pressed.connect(func():
			flow.move_chain(selected_slot, -1)
			selected_slot = maxi(selected_slot - 1, 0)
			_emit_rebuild()
		)
		var right_btn := Kit.button("右移 →", 28)
		right_btn.disabled = selected_slot >= flow.chain.size() - 1
		right_btn.pressed.connect(func():
			flow.move_chain(selected_slot, 1)
			selected_slot = mini(selected_slot + 1, flow.chain.size() - 1)
			_emit_rebuild()
		)
		var off_btn := Kit.button("卸下", 28)
		off_btn.pressed.connect(func():
			flow.unequip_chain(selected_slot)
			selected_slot = -1
			_emit_rebuild()
		)
		chain_head.add_child(left_btn)
		chain_head.add_child(right_btn)
		chain_head.add_child(off_btn)
	add_child(chain_head)

	# 2. 可拖拽连携槽（4-10 槽，>=6 自动两行）
	var per_row := 5 if slot_cap >= 6 else slot_cap
	var slots_col := Kit.column(6)
	var cur_row := Kit.row(6)
	for idx in slot_cap:
		if idx > 0 and idx % per_row == 0:
			slots_col.add_child(cur_row)
			cur_row = Kit.row(6)
			var wrap_arrow := Kit.label_fit("↳", 18, Color("8d8794"))
			wrap_arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			cur_row.add_child(wrap_arrow)
		elif idx > 0:
			var arrow := Kit.label_fit("→", 18, Color("8d8794"))
			arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			cur_row.add_child(arrow)
		var step_info: Dictionary = steps[idx] if idx < steps.size() else {}
		cur_row.add_child(_build_chain_slot(idx, step_info, db, slot_cap))
	slots_col.add_child(cur_row)
	add_child(slots_col)

	# 3. 实时输出、已激活传导链路与仪式反应胶囊（悬停出说明）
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
		stats_text += " · 开火+%d甲" % int(preview_data.on_fire_armor)

	var summary_panel := Kit.card(false, "")
	var sum_col := Kit.column(5)
	sum_col.add_child(Kit.label(stats_text, 14, Color("9fe0b0")))
	var reactions: Array = preview_data.get("chain_reactions", [])
	var fusions: Array = preview_data.get("triggered_fusions", [])
	if not reactions.is_empty() or not fusions.is_empty():
		var react_flow := HFlowContainer.new()
		react_flow.add_theme_constant_override("h_separation", 6)
		react_flow.add_theme_constant_override("v_separation", 4)
		for cr in reactions:
			react_flow.add_child(GlossaryScript.tag_pill("传导：" + str(cr.get("label", "")), "连锁传导已就绪：左侧部件直接重塑了右侧部件的弹道或倍率。", Color("f2d08b")))
		for fname in fusions:
			var fnote := str(fname)
			for fd in db.fusions:
				if str(fd.get("name", "")) == str(fname):
					fnote = str(fd.get("note", fname))
					break
			react_flow.add_child(GlossaryScript.tag_pill("仪式·" + str(fname), fnote, Color("68cc7d")))
		sum_col.add_child(react_flow)
	summary_panel.add_child(sum_col)
	add_child(summary_panel)

	# 4. 已上场被动栏（紧凑图标，悬停看特效，右键卸下）
	var pas_head := Kit.row(10)
	pas_head.add_child(Kit.label_fit("已上场被动（%d/%d · 悬停看特效 · 右键卸下）" % [flow.equipped_passives.size(), int(db.balance.passive_equip_cap)], 15, Color("f0e2c4")))
	var pas_row := HFlowContainer.new()
	pas_row.add_theme_constant_override("h_separation", 8)
	pas_row.add_theme_constant_override("v_separation", 6)
	pas_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pas_cap := int(db.balance.passive_equip_cap)
	for idx in pas_cap:
		if idx < flow.equipped_passives.size():
			var uid := str(flow.equipped_passives[idx])
			var item := db.passive(flow._passive_id(uid))
			pas_row.add_child(_build_equipped_passive_icon(uid, item))
		else:
			var empty_tile := DragTile.new()
			var est := _tile_style(false, "")
			empty_tile.add_theme_stylebox_override("panel", est)
			empty_tile.custom_minimum_size = Vector2(52, 52)
			empty_tile.tooltip_text = GlossaryScript.passive_tooltip({})
			empty_tile.accept_kinds = ["bag_passive"]
			empty_tile.on_drop_cb = func(data: Dictionary):
				flow.toggle_passive(str(data.get("uid", "")))
				_emit_rebuild()
			var sw := Kit.empty_slot_swatch(38)
			_ignore_mouse_tree(sw)
			empty_tile.add_child(sw)
			pas_row.add_child(empty_tile)
	add_child(pas_head)
	add_child(pas_row)

	# 5. 三合一合成条（存在同阶 >= 3 件非红阶时显示）
	var link_synths := flow.synthesizable_groups("link")
	var pas_synths := flow.synthesizable_groups("passive")
	if not link_synths.is_empty() or not pas_synths.is_empty() or status_note != "":
		var syn_panel := Kit.card(false, "purple")
		var syn_col := Kit.column(5)
		if not link_synths.is_empty() or not pas_synths.is_empty():
			var syn_row := HFlowContainer.new()
			syn_row.add_theme_constant_override("h_separation", 8)
			syn_row.add_theme_constant_override("v_separation", 6)
			syn_row.add_child(Kit.label_fit("同阶三合一晋阶：", 14, Color("f0e2c4")))
			for g in link_synths:
				var r := str(g.get("rarity", "white"))
				var nr := str(g.get("next_rarity", "green"))
				var btn := Kit.button("3×[%s连携]→1件[%s]（存%d）" % [Kit.rarity_name(r), Kit.rarity_name(nr), int(g.get("count", 3))], 30)
				btn.pressed.connect(func():
					var res := flow.synthesize_upgrade("link", r)
					status_note = str(res.get("message", ""))
					Kit.play_sfx("reward")
					_emit_rebuild()
				)
				syn_row.add_child(btn)
			for g in pas_synths:
				var r := str(g.get("rarity", "white"))
				var nr := str(g.get("next_rarity", "green"))
				var btn := Kit.button("3×[%s被动]→1件[%s]（存%d）" % [Kit.rarity_name(r), Kit.rarity_name(nr), int(g.get("count", 3))], 30)
				btn.pressed.connect(func():
					var res := flow.synthesize_upgrade("passive", r)
					status_note = str(res.get("message", ""))
					Kit.play_sfx("reward")
					_emit_rebuild()
				)
				syn_row.add_child(btn)
			syn_col.add_child(syn_row)
		if status_note != "":
			syn_col.add_child(Kit.label(status_note, 13, Color("68cc7d")))
		syn_panel.add_child(syn_col)
		add_child(syn_panel)

	# 6. 下方道具背包（无限容量，紧凑图标格：拖入槽位 / 右键快速上场 / 悬停看说明）
	var bag_panel := Kit.card(false, "")
	var bag_col := Kit.column(6)
	bag_col.add_child(Kit.label("道具背包（无限容量 · 悬停看完整属性 · 右键快速上场 · 连携可直接拖入上方槽位）", 14, Color("d9d0c2")))
	var bag_split := Kit.row(14)
	bag_split.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var l_col := Kit.column(5)
	l_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var unequipped_links := maxi(flow.owned_links.size() - flow.chain.size(), 0)
	l_col.add_child(Kit.label("连携背包（未上场 %d / 共 %d）" % [unequipped_links, flow.owned_links.size()], 14, Color("e6c98a")))
	var l_grid := HFlowContainer.new()
	l_grid.add_theme_constant_override("h_separation", 6)
	l_grid.add_theme_constant_override("v_separation", 6)
	l_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var shown_bag_links := 0
	for entry in flow.owned_links:
		var uid := str(entry.uid)
		if flow.chain.has(uid):
			continue
		shown_bag_links += 1
		l_grid.add_child(_build_bag_link_tile(uid, db.link(str(entry.id)), db))
	if shown_bag_links == 0:
		l_grid.add_child(Kit.label_fit("（全部连携均已装上武器）", 13, Color("8d8794")))
	l_col.add_child(l_grid)
	bag_split.add_child(l_col)

	var p_col := Kit.column(5)
	p_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var unequipped_pas := maxi(flow.owned_passives.size() - flow.equipped_passives.size(), 0)
	p_col.add_child(Kit.label("被动背包（未上场 %d / 共 %d）" % [unequipped_pas, flow.owned_passives.size()], 14, Color("9cc4ff")))
	var p_grid := HFlowContainer.new()
	p_grid.add_theme_constant_override("h_separation", 6)
	p_grid.add_theme_constant_override("v_separation", 6)
	p_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var shown_bag_pas := 0
	for entry in flow.owned_passives:
		var uid := str(entry.uid)
		if flow.equipped_passives.has(uid):
			continue
		shown_bag_pas += 1
		p_grid.add_child(_build_bag_passive_tile(uid, db.passive(str(entry.id))))
	if shown_bag_pas == 0:
		p_grid.add_child(Kit.label_fit("（没有未上场的被动）", 13, Color("8d8794")))
	p_col.add_child(p_grid)
	bag_split.add_child(p_col)

	bag_col.add_child(bag_split)
	bag_panel.add_child(bag_col)
	add_child(bag_panel)


func _build_chain_slot(index: int, step_info: Dictionary, db: Content, slot_cap: int) -> Control:
	var filled := index < flow.chain.size()
	var uid := str(flow.chain[index]) if filled else ""
	var item := db.link(flow._link_id(uid)) if filled else {}
	var rarity := str(item.get("rarity", "")) if filled else ""

	var tile := DragTile.new()
	tile.add_theme_stylebox_override("panel", _tile_style(index == selected_slot, rarity))
	tile.custom_minimum_size = Vector2(130, 74) if slot_cap >= 6 else Vector2(146, 78)
	tile.tooltip_text = GlossaryScript.link_tooltip(item, db, step_info)
	tile.accept_kinds = ["chain_slot", "bag_link"]
	if filled:
		tile.drag_payload = {
			"kind": "chain_slot",
			"index": index,
			"uid": uid,
			"label": str(item.get("name", "")),
		}
	tile.on_drop_cb = func(data: Dictionary):
		var dkind := str(data.get("kind", ""))
		if dkind == "chain_slot":
			var from_idx := int(data.get("index", -1))
			if from_idx >= 0:
				flow.swap_chain_slots(from_idx, index)
				selected_slot = index if index < flow.chain.size() else -1
				_emit_rebuild()
		elif dkind == "bag_link":
			flow.place_link_in_slot(str(data.get("uid", "")), index)
			selected_slot = mini(index, flow.chain.size() - 1)
			_emit_rebuild()
	tile.on_right_cb = func():
		if filled:
			flow.unequip_chain(index)
			selected_slot = -1
			_emit_rebuild()
	tile.on_left_cb = func():
		if filled:
			if selected_slot >= 0 and selected_slot != index and selected_slot < flow.chain.size():
				flow.swap_chain_slots(selected_slot, index)
				selected_slot = -1
			else:
				selected_slot = -1 if selected_slot == index else index
			_rebuild()

	var row := Kit.row(6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if filled:
		var sw := Kit.link_swatch(item, 32)
		_ignore_mouse_tree(sw)
		row.add_child(sw)
		var col := Kit.column(1)
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var nm := Kit.label("%d.%s" % [index + 1, str(item.get("name", ""))], 13, Kit.rarity_color(rarity))
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(nm)
		var sub := "→%d" % int(step_info.get("damage_after", 0)) if not step_info.is_empty() else ""
		if float(step_info.get("amp", 1.0)) > 1.01:
			sub += " ×%.1f" % float(step_info.get("amp", 1.0))
		if int(step_info.get("split_in", 0)) > 0:
			sub += " 分裂"
		if bool(step_info.get("echoed", false)) or bool(step_info.get("repeated", false)):
			sub += " 复读"
		var sub_lbl := Kit.label(sub, 12, Color("e6c98a"))
		sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(sub_lbl)
		row.add_child(col)
	else:
		var sw := Kit.empty_slot_swatch(32)
		_ignore_mouse_tree(sw)
		row.add_child(sw)
		var empty_lbl := Kit.label("%d.空槽" % (index + 1), 13, Color("7d7886"))
		empty_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(empty_lbl)
	tile.add_child(row)
	return tile


func _build_equipped_passive_icon(uid: String, item: Dictionary) -> Control:
	var rarity := str(item.get("rarity", "white"))
	var tile := DragTile.new()
	tile.add_theme_stylebox_override("panel", _tile_style(true, rarity))
	tile.custom_minimum_size = Vector2(52, 52)
	tile.tooltip_text = GlossaryScript.passive_tooltip(item)
	tile.on_right_cb = func():
		flow.toggle_passive(uid)
		_emit_rebuild()
	tile.on_left_cb = func():
		flow.toggle_passive(uid)
		_emit_rebuild()
	var sw := Kit.passive_swatch(item, 40)
	_ignore_mouse_tree(sw)
	tile.add_child(sw)
	return tile


func _build_bag_link_tile(uid: String, item: Dictionary, db: Content) -> Control:
	var rarity := str(item.get("rarity", "white"))
	var tile := DragTile.new()
	tile.add_theme_stylebox_override("panel", _tile_style(false, rarity))
	tile.custom_minimum_size = Vector2(46, 46)
	tile.tooltip_text = GlossaryScript.link_tooltip(item, db) + "\n\n【操作】左键拖到上方连携槽可替换/插入；右键直接上场。"
	tile.drag_payload = {
		"kind": "bag_link",
		"uid": uid,
		"label": str(item.get("name", "")),
	}
	tile.on_right_cb = func():
		if flow.chain.size() < flow.chain_slot_cap():
			flow.equip_link(uid)
		elif selected_slot >= 0 and selected_slot < flow.chain.size():
			flow.place_link_in_slot(uid, selected_slot)
		else:
			status_note = "连携槽已满，请先右键卸下一件，或直接将连携拖入目标槽位替换。"
		_emit_rebuild()
	var sw := Kit.link_swatch(item, 34)
	_ignore_mouse_tree(sw)
	tile.add_child(sw)
	return tile


func _build_bag_passive_tile(uid: String, item: Dictionary) -> Control:
	var rarity := str(item.get("rarity", "white"))
	var tile := DragTile.new()
	tile.add_theme_stylebox_override("panel", _tile_style(false, rarity))
	tile.custom_minimum_size = Vector2(46, 46)
	tile.tooltip_text = GlossaryScript.passive_tooltip(item) + "\n\n【操作】右键或左键点击直接上场（最多 6 件）。"
	tile.drag_payload = {
		"kind": "bag_passive",
		"uid": uid,
		"label": str(item.get("name", "")),
	}
	tile.on_right_cb = func():
		if flow.equipped_passives.size() >= int(Kit.db().balance.passive_equip_cap):
			status_note = "上场被动已满 6 件，请先右键卸下一件。"
		else:
			flow.toggle_passive(uid)
		_emit_rebuild()
	tile.on_left_cb = func():
		if flow.equipped_passives.size() >= int(Kit.db().balance.passive_equip_cap):
			status_note = "上场被动已满 6 件，请先右键卸下一件。"
		else:
			flow.toggle_passive(uid)
		_emit_rebuild()
	var sw := Kit.passive_swatch(item, 34)
	_ignore_mouse_tree(sw)
	tile.add_child(sw)
	return tile


func _tile_style(selected: bool, rarity: String) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.14, 0.17, 0.24, 0.94)
	style.border_color = Color("f2d08b") if selected else (Kit.rarity_color(rarity).lerp(Color("454d66"), 0.35) if rarity != "" else Color("343b50"))
	style.set_border_width_all(2)
	style.set_corner_radius_all(5)
	style.set_content_margin_all(5)
	return style


func _ignore_mouse_tree(node: Control) -> void:
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for ch in node.get_children():
		if ch is Control:
			_ignore_mouse_tree(ch as Control)


func _emit_rebuild() -> void:
	changed.emit()
	call_deferred("_rebuild")
