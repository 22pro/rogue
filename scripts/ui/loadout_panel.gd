class_name LoadoutPanel
extends VBoxContainer

const Kit = preload("res://scripts/ui/ui_kit.gd")
const GlossaryScript = preload("res://scripts/ui/glossary.gd")

signal changed
signal closed

var flow: RunFlow
var show_header := true
var show_close_button := false
var status_note := ""
var selected_slot := -1
var _rebuild_queued := false


class DragTile:
	extends PanelContainer

	var drag_payload: Dictionary = {}
	var tile_role := ""
	var accept_kinds: Array = []
	var on_drop_cb: Callable
	var on_right_cb: Callable
	var on_left_cb: Callable
	var _press_pos := Vector2.ZERO
	var _left_armed := false

	func _get_drag_data(_at_position: Vector2) -> Variant:
		if drag_payload.is_empty():
			return null
		_left_armed = false
		var preview := PanelContainer.new()
		var st := StyleBoxFlat.new()
		st.bg_color = Color(0.14, 0.18, 0.28, 0.96)
		st.border_color = Color("f2d08b")
		st.set_border_width_all(2)
		st.set_corner_radius_all(4)
		st.set_content_margin_all(4)
		preview.add_theme_stylebox_override("panel", st)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var item_def: Dictionary = drag_payload.get("item", {})
		var item_kind := str(drag_payload.get("item_kind", "link"))
		if not item_def.is_empty():
			var tex := ItemArt.texture_for(item_def, item_kind)
			var tr := TextureRect.new()
			tr.texture = tex
			tr.custom_minimum_size = Vector2(24, 24)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			row.add_child(tr)
		var lbl := Label.new()
		lbl.text = str(drag_payload.get("label", "术式"))
		lbl.add_theme_font_size_override("font_size", 14)
		lbl.add_theme_color_override("font_color", Color("f2e6cf"))
		row.add_child(lbl)
		preview.add_child(row)
		if get_viewport() != null and get_viewport().gui_is_dragging():
			set_drag_preview(preview)
		else:
			preview.free()
		return drag_payload

	func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
		if typeof(data) != TYPE_DICTIONARY or accept_kinds.is_empty():
			return false
		var k := str((data as Dictionary).get("kind", ""))
		return accept_kinds.has(k)

	func _drop_data(_at_position: Vector2, data: Variant) -> void:
		_left_armed = false
		if on_drop_cb.is_valid() and typeof(data) == TYPE_DICTIONARY:
			on_drop_cb.call_deferred(data as Dictionary)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed and on_right_cb.is_valid():
				accept_event()
				on_right_cb.call_deferred()
			elif mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					# Never rebuild or accept_event on press: Godot needs the tile alive for drag initiation.
					_press_pos = mb.position
					_left_armed = true
				else:
					if _left_armed and _press_pos.distance_to(mb.position) < 6.0 and on_left_cb.is_valid():
						on_left_cb.call_deferred()
					_left_armed = false


func setup(run: RunFlow, show_title := true, allow_close := false) -> void:
	flow = run
	show_header = show_title
	show_close_button = allow_close
	if is_inside_tree():
		_request_rebuild()


func _ready() -> void:
	add_theme_constant_override("separation", 6)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if flow != null:
		_request_rebuild()


func _request_rebuild() -> void:
	if _rebuild_queued:
		return
	_rebuild_queued = true
	call_deferred("_rebuild")


func _clear_children_safe() -> void:
	var children := get_children()
	for c in children:
		remove_child(c)
		c.queue_free()


func _rebuild() -> void:
	_rebuild_queued = false
	_clear_children_safe()
	if flow == null:
		return
	flow._normalize_chain()
	var db := Kit.db()
	var slot_cap := flow.chain_slot_cap()
	if selected_slot >= slot_cap:
		selected_slot = -1

	if flow.fallen_god_mode:
		var god_warn := Kit.card(true, "red")
		god_warn.add_child(Kit.label("【外神之肉已吞噬一切】畸变永久锁死 100%（全图常明 · 眼瞳虚无 · 载匣与常规道具失效），抵达第 3 层尽头可直接「回归神的怀抱」。", 14, Color("ff7875")))
		add_child(god_warn)

	# 0. Top header: dual-apparatus tabs + explicit Close button
	var top_bar := Kit.row(10)
	top_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var w_tabs := Kit.row(6)
	w_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for widx in flow.carried_weapons.size():
		var cw: Dictionary = flow.carried_weapons[widx]
		var cw_def := db.weapon(str(cw.get("id", "")))
		var is_active := widx == flow.active_weapon_index
		var tab_btn := Kit.button("[%d] %s（%d槽）%s" % [
			widx + 1,
			str(cw_def.get("name", "载匣")),
			int(cw_def.get("link_slots", 4)) + flow.bonus_slots_for(str(cw.get("id", ""))),
			" · 使用中" if is_active else " · 点击切换",
		], 34)
		tab_btn.disabled = is_active
		tab_btn.pressed.connect(func():
			flow.switch_weapon_slot(widx)
			selected_slot = -1
			_emit_rebuild()
		)
		w_tabs.add_child(tab_btn)
	if flow.carried_weapons.size() > 1:
		w_tabs.add_child(Kit.badge("战斗中按 Q 快切", Color("a8d8ff")))
	top_bar.add_child(w_tabs)

	if show_close_button:
		var close_btn := Kit.button("× 关闭 (Tab / ESC)", 34)
		close_btn.custom_minimum_size = Vector2(150, 34)
		close_btn.add_theme_color_override("font_color", Color("ffd08a"))
		close_btn.pressed.connect(func(): closed.emit())
		top_bar.add_child(close_btn)
	add_child(top_bar)

	# 1. Active apparatus slot-chain header + fine controls
	var w_def := flow.current_weapon()
	var atype := str(w_def.get("apparatus_type", "revolver"))
	var slot_defs := flow.chain_slot_defs()
	var preview_data := flow.preview()
	var compiled_plan := SpellCompiler.compile(w_def, slot_defs, flow.equipped_passive_defs(), flow.bonus_damage(), db.fusions, flow.fallen_god_mode, flow.action_compile_context())
	var steps: Array = preview_data.get("slot_steps", [])
	var eq_cnt := flow.equipped_link_count()

	var chain_head := Kit.row(8)
	chain_head.add_child(Kit.weapon_icon(w_def, 34))
	var chain_title := "载匣术式槽（%d/%d · 左键拖拽换位 · 右键卸回背包）" % [eq_cnt, slot_cap]
	if atype == "prism_box":
		chain_title = "双相棱镜槽（%d/%d · 左半区→朝前 | 【镜】 | ←右半区朝后）" % [eq_cnt, slot_cap]
	elif not show_header:
		chain_title = "载匣术式槽（%d/%d · 拖拽重排 / 右键卸下）" % [eq_cnt, slot_cap]
	chain_head.add_child(Kit.label(chain_title, 15, Color("f0e2c4")))
	if selected_slot >= 0 and selected_slot < slot_cap:
		var sel_filled := selected_slot < flow.chain.size() and str(flow.chain[selected_slot]) != ""
		if sel_filled:
			var left_btn := Kit.button("← 左移", 28)
			left_btn.disabled = selected_slot <= 0
			left_btn.pressed.connect(func():
				flow.move_chain(selected_slot, -1)
				selected_slot = maxi(selected_slot - 1, 0)
				_emit_rebuild()
			)
			var right_btn := Kit.button("右移 →", 28)
			right_btn.disabled = selected_slot >= slot_cap - 1
			right_btn.pressed.connect(func():
				flow.move_chain(selected_slot, 1)
				selected_slot = mini(selected_slot + 1, slot_cap - 1)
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

	# 2. Sparse drag-and-drop spell slots
	var per_row := (slot_cap / 2) if atype == "prism_box" else (5 if slot_cap >= 6 else slot_cap)
	var slots_col := Kit.column(6)
	var cur_row := Kit.row(6)
	var step_cursor := 0
	for idx in slot_cap:
		if atype == "prism_box" and idx == per_row:
			cur_row.add_child(Kit.badge("【镜 · 折射 0.75×】", Color("a8d8ff")))
			slots_col.add_child(cur_row)
			cur_row = Kit.row(6)
			var mirror_lbl := Kit.label_fit("←背向镜像", 13, Color("9cc4ff"))
			mirror_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			cur_row.add_child(mirror_lbl)
		elif idx > 0 and idx % per_row == 0:
			slots_col.add_child(cur_row)
			cur_row = Kit.row(6)
			var wrap_arrow := Kit.label_fit("↳", 18, Color("8d8794"))
			wrap_arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			cur_row.add_child(wrap_arrow)
		elif idx > 0:
			var arrow_sym := "←" if (atype == "prism_box" and idx > per_row) else "→"
			var arrow := Kit.label_fit(arrow_sym, 18, Color("8d8794"))
			arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			cur_row.add_child(arrow)
		var is_filled := idx < flow.chain.size() and str(flow.chain[idx]) != ""
		var step_info: Dictionary = {}
		if is_filled and step_cursor < steps.size():
			step_info = steps[step_cursor]
			step_cursor += 1
		cur_row.add_child(_build_chain_slot(idx, step_info, db, slot_cap))
	slots_col.add_child(cur_row)
	add_child(slots_col)

	# 3. Live compiled summary + active chain reactions
	var front_n: int = (compiled_plan.get("front_projectiles", []) as Array).size()
	var back_n: int = (compiled_plan.get("back_projectiles", []) as Array).size()
	var sum_n: int = (compiled_plan.get("summon_spawns", []) as Array).size()
	var payload_n: int = (compiled_plan.get("summon_payload_projectiles", []) as Array).size()
	var has_spell := bool(compiled_plan.get("has_playable_spell", false))

	var summary_panel := Kit.card(false, "" if has_spell else "red")
	var sum_col := Kit.column(5)
	if not has_spell and not flow.fallen_god_mode:
		sum_col.add_child(Kit.label("⚠ 当前载匣尚未装入有效的【投射】或【召唤】术式，将无法施法！请从下方背包拖入或右键装入。", 14, Color("ff7875")))
	else:
		var stats_text := "单发冷却 %s · 每次激发 +%s%% 畸变" % [
			Kit.seconds(float(compiled_plan.get("interval", 0.8))),
			"%.1f" % float(compiled_plan.get("aberration_cost", 4.0)),
		]
		if atype == "prism_box":
			stats_text += " · 正向术式 %d / 背面镜像 %d" % [front_n, back_n]
			if bool(compiled_plan.get("dual_resonance", false)):
				stats_text += "（双相共鸣 +25%伤 +15%程）"
		elif atype == "specimen_box":
			stats_text += " · 每次孵2只(共%d类) · 造物继承弹道 %d(0.32×)" % [sum_n, payload_n]
		else:
			stats_text += " · 主发弹道 %d · 召唤物 %d" % [front_n, sum_n]
		if bool(compiled_plan.get("clip_to_cone", false)):
			stats_text += " · 光锥自动脉动（光外消散）"
		if int(compiled_plan.get("on_fire_armor", 0)) > 0:
			stats_text += " · 开火+%d甲" % int(compiled_plan.get("on_fire_armor", 0))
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

	# 4. Equipped passives (6 slots)
	var pas_head := Kit.row(10)
	pas_head.add_child(Kit.label_fit("已上场遗物（%d/%d · 悬停看特效 · 右键卸下）" % [flow.equipped_passives.size(), int(db.balance.passive_equip_cap)], 15, Color("f0e2c4")))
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
			empty_tile.custom_minimum_size = Vector2(44, 44)
			empty_tile.tooltip_text = GlossaryScript.passive_tooltip({})
			empty_tile.accept_kinds = ["bag_passive"]
			empty_tile.on_drop_cb = func(data: Dictionary):
				flow.toggle_passive(str(data.get("uid", "")))
				_emit_rebuild()
			var sw := Kit.empty_slot_swatch(36)
			_ignore_mouse_tree(sw)
			empty_tile.add_child(sw)
			pas_row.add_child(empty_tile)
	add_child(pas_head)
	add_child(pas_row)

	# 5. 3-in-1 Synthesis bar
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
				var btn := Kit.button("3×[%s术式]→1件[%s]（存%d）" % [Kit.rarity_name(r), Kit.rarity_name(nr), int(g.get("count", 3))], 30)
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
				var btn := Kit.button("3×[%s遗物]→1件[%s]（存%d）" % [Kit.rarity_name(r), Kit.rarity_name(nr), int(g.get("count", 3))], 30)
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

	# 6. Infinite backpack (bag links + bag passives + explicit unequip drop pad)
	var bag_panel := Kit.card(false, "")
	var bag_col := Kit.column(6)
	var bag_head := Kit.row(10)
	bag_head.add_child(Kit.label("随身背包（无限容量 · 左键拖拽至上方槽位 / 单击或右键快速装入）", 14, Color("d9d0c2")))
	var drop_out := DragTile.new()
	drop_out.tile_role = "bag_drop"
	drop_out.accept_kinds = ["chain_slot"]
	var do_st := StyleBoxFlat.new()
	do_st.bg_color = Color(0.18, 0.13, 0.16, 0.90)
	do_st.border_color = Color("b06878")
	do_st.set_border_width_all(1)
	do_st.set_corner_radius_all(4)
	do_st.set_content_margin_all(4)
	drop_out.add_theme_stylebox_override("panel", do_st)
	drop_out.custom_minimum_size = Vector2(180, 28)
	drop_out.on_drop_cb = func(data: Dictionary):
		var idx := int(data.get("index", -1))
		if idx >= 0:
			flow.unequip_chain(idx)
			selected_slot = -1
			_emit_rebuild()
	var do_lbl := Kit.label_fit("↓ 拖至此处卸回背包", 12, Color("f0a8b8"))
	do_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	do_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drop_out.add_child(do_lbl)
	bag_head.add_child(drop_out)
	bag_col.add_child(bag_head)
	var bag_split := Kit.row(14)
	bag_split.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var l_col := Kit.column(5)
	l_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var unequipped_links := maxi(flow.owned_links.size() - eq_cnt, 0)
	l_col.add_child(Kit.label("术式背包（未装入当前载匣 %d / 共 %d）" % [unequipped_links, flow.owned_links.size()], 14, Color("e6c98a")))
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
		l_grid.add_child(Kit.label_fit("（全部术式均已装入当前载匣）", 13, Color("8d8794")))
	l_col.add_child(l_grid)
	bag_split.add_child(l_col)

	var p_col := Kit.column(5)
	p_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var unequipped_pas := maxi(flow.owned_passives.size() - flow.equipped_passives.size(), 0)
	p_col.add_child(Kit.label("遗物背包（未上场 %d / 共 %d）" % [unequipped_pas, flow.owned_passives.size()], 14, Color("9cc4ff")))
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
		p_grid.add_child(Kit.label_fit("（没有未上场的遗物）", 13, Color("8d8794")))
	p_col.add_child(p_grid)
	bag_split.add_child(p_col)

	bag_col.add_child(bag_split)
	bag_panel.add_child(bag_col)
	add_child(bag_panel)


func _build_chain_slot(index: int, step_info: Dictionary, db: Content, slot_cap: int) -> Control:
	var uid := str(flow.chain[index]) if index < flow.chain.size() else ""
	var filled := uid != ""
	var item := db.link(flow._link_id(uid)) if filled else {}
	var rarity := str(item.get("rarity", "")) if filled else ""

	var tile := DragTile.new()
	tile.tile_role = "chain_slot"
	tile.add_theme_stylebox_override("panel", _tile_style(index == selected_slot, rarity))
	tile.custom_minimum_size = Vector2(142, 60) if slot_cap >= 6 else Vector2(154, 64)
	tile.tooltip_text = GlossaryScript.link_tooltip(item, db, step_info)
	tile.accept_kinds = ["chain_slot", "bag_link"]
	if filled:
		tile.drag_payload = {
			"kind": "chain_slot",
			"index": index,
			"uid": uid,
			"item": item,
			"item_kind": "link",
			"label": str(item.get("name", "")),
		}
	tile.on_drop_cb = func(data: Dictionary):
		var dkind := str(data.get("kind", ""))
		if dkind == "chain_slot":
			var from_idx := int(data.get("index", -1))
			if from_idx >= 0:
				flow.swap_chain_slots(from_idx, index)
				selected_slot = index
				_emit_rebuild()
		elif dkind == "bag_link":
			flow.place_link_in_slot(str(data.get("uid", "")), index)
			selected_slot = index
			_emit_rebuild()
	tile.on_right_cb = func():
		if filled:
			flow.unequip_chain(index)
			selected_slot = -1
			_emit_rebuild()
	tile.on_left_cb = func():
		if selected_slot >= 0 and selected_slot != index and selected_slot < flow.chain_slot_cap():
			flow.swap_chain_slots(selected_slot, index)
			selected_slot = -1
			_emit_rebuild()
		elif filled:
			selected_slot = -1 if selected_slot == index else index
			_request_rebuild()

	var row := Kit.row(6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if filled:
		var sw := Kit.link_swatch(item, 32)
		_ignore_mouse_tree(sw)
		row.add_child(sw)
		var col := Kit.column(1)
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sk := str(item.get("spell_kind", "modifier"))
		var sk_prefix := "[投]" if sk == "projectile" else ("[召]" if sk == "summon" else ("[触]" if sk == "trigger" else "[修]"))
		var nm := Kit.label_fit("%d.%s%s" % [index + 1, sk_prefix, str(item.get("name", ""))], 12)
		nm.add_theme_color_override("font_color", Kit.rarity_color(rarity))
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nm.custom_minimum_size = Vector2(92, 0)
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(nm)
		var sub := _short_slot_summary(item)
		var sub_lbl := Kit.label_fit(sub, 11, Color("e6c98a"))
		sub_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		sub_lbl.custom_minimum_size = Vector2(92, 0)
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
	tile.custom_minimum_size = Vector2(44, 44)
	tile.tooltip_text = GlossaryScript.passive_tooltip(item)
	tile.on_right_cb = func():
		flow.toggle_passive(uid)
		_emit_rebuild()
	tile.on_left_cb = func():
		flow.toggle_passive(uid)
		_emit_rebuild()
	var sw := Kit.passive_swatch(item, 36)
	_ignore_mouse_tree(sw)
	tile.add_child(sw)
	return tile


func _build_bag_link_tile(uid: String, item: Dictionary, db: Content) -> Control:
	var rarity := str(item.get("rarity", "white"))
	var tile := DragTile.new()
	tile.tile_role = "bag_link"
	tile.add_theme_stylebox_override("panel", _tile_style(false, rarity))
	tile.custom_minimum_size = Vector2(46, 46)
	tile.tooltip_text = GlossaryScript.link_tooltip(item, db) + "\n\n【操作】左键拖入上方载匣槽可放置/互换；单击或右键自动装入空槽。"
	tile.drag_payload = {
		"kind": "bag_link",
		"uid": uid,
		"item": item,
		"item_kind": "link",
		"label": str(item.get("name", "")),
	}
	var quick_equip := func():
		if selected_slot >= 0 and selected_slot < flow.chain_slot_cap() and (selected_slot >= flow.chain.size() or str(flow.chain[selected_slot]) == ""):
			flow.place_link_in_slot(uid, selected_slot)
		elif flow.equipped_link_count() < flow.chain_slot_cap():
			flow.equip_link(uid)
		elif selected_slot >= 0 and selected_slot < flow.chain_slot_cap():
			flow.place_link_in_slot(uid, selected_slot)
		else:
			status_note = "载匣槽已满，请先右键卸下一件，或直接将术式拖入目标槽位替换。"
		_emit_rebuild()
	tile.on_right_cb = quick_equip
	tile.on_left_cb = quick_equip
	var sw := Kit.link_swatch(item, 34)
	_ignore_mouse_tree(sw)
	tile.add_child(sw)
	return tile


func _build_bag_passive_tile(uid: String, item: Dictionary) -> Control:
	var rarity := str(item.get("rarity", "white"))
	var tile := DragTile.new()
	tile.tile_role = "bag_link"
	tile.add_theme_stylebox_override("panel", _tile_style(false, rarity))
	tile.custom_minimum_size = Vector2(46, 46)
	tile.tooltip_text = GlossaryScript.passive_tooltip(item) + "\n\n【操作】左键或右键点击直接上场（最多 6 件）。"
	tile.drag_payload = {
		"kind": "bag_passive",
		"uid": uid,
		"item": item,
		"item_kind": "passive",
		"label": str(item.get("name", "")),
	}
	tile.on_right_cb = func():
		if flow.equipped_passives.size() >= int(Kit.db().balance.passive_equip_cap):
			status_note = "上场遗物已满 6 件，请先右键卸下一件。"
		else:
			flow.toggle_passive(uid)
		_emit_rebuild()
	tile.on_left_cb = func():
		if flow.equipped_passives.size() >= int(Kit.db().balance.passive_equip_cap):
			status_note = "上场遗物已满 6 件，请先右键卸下一件。"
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
	_request_rebuild()


func _short_slot_summary(item: Dictionary) -> String:
	var sk := str(item.get("spell_kind", "modifier"))
	var sp: Dictionary = item.get("action_spec", {})
	match sk:
		"projectile":
			var ex := ""
			if bool(sp.get("is_laser", false)):
				ex += "·激光"
			if float(sp.get("pull_radius", 0.0)) > 0.0:
				ex += "·黑洞"
			if bool(sp.get("boomerang", false)):
				ex += "·回旋"
			if int(sp.get("chain_lightning", 0)) > 0:
				ex += "·电×%d" % int(sp.get("chain_lightning", 0))
			if int(sp.get("pierce", 0)) > 0:
				ex += "·穿"
			if float(sp.get("aoe", 0.0)) > 0.0:
				ex += "·爆"
			if bool(sp.get("glow", false)):
				ex += "·光"
			return "威力%d%s" % [int(sp.get("damage", 12)), ex]
		"summon":
			return "召唤:%s" % str(sp.get("name", "造物")).substr(0, 5)
		"trigger":
			var tk := str(sp.get("trigger_kind", ""))
			if float(sp.get("vent_aberration", 0.0)) > 0.0:
				return "泄压-%.0f%%" % float(sp.get("vent_aberration", 0.0))
			if tk == "on_dash_trigger":
				return "翻滚触发"
			if tk == "trigger_on_kill":
				return "击杀→右"
			if tk == "trigger_on_end":
				return "消散→右"
			if tk == "trigger_on_timer":
				return "定时→右"
			if tk.begins_with("trigger_on"):
				return "命中→右"
			return "触发仪式"
		_:
			var em := maxi(int(sp.get("multicast", 0)), int(sp.get("extra_multicast", 0)))
			if bool(sp.get("ring_360", false)):
				return "万向环形" if em <= 0 else "万向+%d发" % em
			if em > 0:
				var labels := {1: "二重+1", 2: "三重+2", 3: "四重+3"}
				return str(labels.get(em, "齐射+%d" % em))
			if bool(sp.get("orbit", false)):
				return "公转星环"
			if bool(sp.get("boomerang", false)):
				return "回旋折返"
			if int(sp.get("split_on_hit", 0)) > 0:
				return "命中裂×%d" % int(sp.get("split_on_hit", 0))
			if int(sp.get("split_on_end", 0)) > 0:
				return "消散裂×%d" % int(sp.get("split_on_end", 0))
			if int(sp.get("chain_lightning", 0)) > 0:
				return "连锁电×%d" % int(sp.get("chain_lightning", 0))
			if float(sp.get("pull_radius", 0.0)) > 0.0:
				return "黑洞牵引"
			var sz := float(sp.get("size_mul", 1.0))
			if sz >= 1.15:
				return "巨化×%.1f" % sz
			if sz <= 0.85:
				return "微缩×%.1f" % sz
			if bool(sp.get("poison_pool", false)):
				return "毒雾附魔"
			if sp.has("spread_mul") and float(sp.get("spread_mul", 1.0)) <= 0.1:
				return "精准聚焦"
			if maxf(float(sp.get("spread_deg", 0.0)), float(sp.get("spread_deg_add", 0.0))) >= 10.0:
				return "广角散射"
			var rm := float(sp.get("range_mul", 1.0))
			if rm >= 1.15:
				return "射程×%.1f" % rm
			if rm <= 0.85:
				return "短距×%.1f" % rm
			if int(sp.get("pierce", 0)) > 0:
				return "穿透+%d" % int(sp.get("pierce", 0))
			if int(sp.get("bounce", 0)) > 0:
				return "反弹+%d" % int(sp.get("bounce", 0))
			if float(sp.get("homing", 0.0)) > 0.0:
				return "寻踪追踪"
			if float(sp.get("amplify_next", 1.0)) > 1.0:
				return "右×%.1f" % float(sp.get("amplify_next", 1.0))
			if float(sp.get("charge_next", 1.0)) > 1.0:
				return "右蓄×%.1f" % float(sp.get("charge_next", 1.0))
			if bool(sp.get("echo_prev", false)):
				return "复读左格"
			if int(sp.get("split_next", 0)) > 0 or int(sp.get("split", 0)) > 0:
				return "分裂+%d" % maxi(int(sp.get("split_next", 0)), int(sp.get("split", 0)))
			if bool(sp.get("trigger_on_hit", false)):
				return "命中→右"
			if float(sp.get("dmg_mul", 1.0)) > 1.0:
				return "伤×%.2f" % float(sp.get("dmg_mul", 1.0))
			if float(sp.get("per_fusion_dmg", 0.0)) > 0.0:
				return "仪式增伤"
			if float(sp.get("aoe_mul", 1.0)) > 1.05:
				return "爆域×%.1f" % float(sp.get("aoe_mul", 1.0))
			if float(sp.get("speed_mul", 1.0)) > 1.1:
				return "弹速×%.1f" % float(sp.get("speed_mul", 1.0))
			if float(sp.get("interval_mul", 1.0)) < 0.99:
				return "冷却×%.2f" % float(sp.get("interval_mul", 1.0))
			if float(sp.get("aberration_mul", 1.0)) < 0.99:
				return "稳心×%.2f" % float(sp.get("aberration_mul", 1.0))
			return str(item.get("name", "修饰")).substr(0, 6)
