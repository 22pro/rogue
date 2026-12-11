class_name LoadoutPanel
extends VBoxContainer

const Kit = preload("res://scripts/ui/ui_kit.gd")
const GlossaryScript = preload("res://scripts/ui/glossary.gd")
const RichTooltipScript = preload("res://scripts/ui/rich_tooltip.gd")

signal changed
signal closed

var flow: RunFlow
var show_header := true
var show_close_button := false
var status_note := ""
var selected_slot := -1
var hovered_slot := -1
var _slot_tiles: Array = []
var _slot_rarities: Array = []
var _cur_slot_links: Array = []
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

	func _make_custom_tooltip(for_text: String) -> Object:
		return RichTooltipScript.make_for_control(self, for_text)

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
			tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			row.add_child(tr)
		var lbl := Label.new()
		lbl.text = str(drag_payload.get("label", "术式"))
		lbl.add_theme_font_size_override("font_size", 14)
		lbl.add_theme_color_override("font_color", Color("f2e6cf"))
		row.add_child(lbl)
		preview.add_child(row)
		if get_viewport() != null and is_inside_tree() and DisplayServer.get_name() != "headless":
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
	_slot_tiles.clear()
	_slot_rarities.clear()
	_cur_slot_links.clear()
	hovered_slot = -1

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
		var cw_wid := str(cw.get("id", ""))
		var cw_def := db.weapon(cw_wid)
		var is_active := widx == flow.active_weapon_index
		var at_name := str(GlossaryScript.APPARATUS_INFO.get(str(cw_def.get("apparatus_type", "")), {}).get("name", ""))
		var w_pill := Kit.row(2)
		var tab_btn := Kit.button("[%d] %s(%s·%d槽)%s" % [
			widx + 1,
			str(cw_def.get("name", "载匣")),
			at_name.substr(0, 2),
			flow._weapon_slot_cap_at(widx),
			"·用" if is_active else "",
		], 34)
		tab_btn.disabled = is_active
		GlossaryScript.bind_weapon_tooltip(tab_btn, cw_def, db, flow.weapon_forge_bonus_lvl_for(cw_wid), flow.bonus_slots_for(cw_wid))
		tab_btn.pressed.connect(func():
			flow.switch_weapon_slot(widx)
			selected_slot = -1
			_emit_rebuild()
		)
		w_pill.add_child(tab_btn)
		if not is_active and flow.carried_weapons.size() > 1:
			var drop_w := Kit.button("×", 34)
			drop_w.custom_minimum_size = Vector2(26, 34)
			drop_w.add_theme_color_override("font_color", Color("ff7875"))
			drop_w.tooltip_text = "丢弃此闲置载匣（其槽内术式自动退回背包）"
			drop_w.pressed.connect(func():
				var dres := flow.discard_carried_weapon(widx)
				status_note = str(dres.get("message", ""))
				if bool(dres.get("ok", false)):
					selected_slot = -1
					_emit_rebuild()
				else:
					_request_rebuild()
			)
			w_pill.add_child(drop_w)
		w_tabs.add_child(w_pill)
	if flow.carried_weapons.size() > 1:
		w_tabs.add_child(Kit.badge("战斗按 1-5 / Q 快切", Color("a8d8ff")))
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
	_cur_slot_links = compiled_plan.get("slot_links", [])
	var slot_compiled_stats: Dictionary = compiled_plan.get("slot_compiled_stats", {})
	var steps: Array = preview_data.get("slot_steps", [])
	var eq_cnt := flow.equipped_link_count()

	var chain_head := Kit.row(8)
	var w_ic := Kit.weapon_icon(w_def, 36)
	w_ic.mouse_filter = Control.MOUSE_FILTER_STOP
	GlossaryScript.bind_weapon_tooltip(w_ic, w_def, db, flow.weapon_forge_bonus_lvl_for(str(w_def.get("id", ""))), flow.bonus_slots_for(str(w_def.get("id", ""))))
	chain_head.add_child(w_ic)
	chain_head.add_child(GlossaryScript.category_badge("weapon", w_def))
	var chain_title := "载匣术式槽（%d/%d · 左键拖拽换位 · 右键卸回背包）" % [eq_cnt, slot_cap]
	if not show_header:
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
	var per_row := 5 if slot_cap >= 6 else slot_cap
	var slots_col := Kit.column(6)
	var cur_row := Kit.row(6)
	var step_cursor := 0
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
		var is_filled := idx < flow.chain.size() and str(flow.chain[idx]) != ""
		var step_info: Dictionary = {}
		if is_filled and step_cursor < steps.size():
			step_info = steps[step_cursor]
			step_cursor += 1
		var link_info: Dictionary = _cur_slot_links[idx] if idx < _cur_slot_links.size() else {}
		var cstat: Dictionary = slot_compiled_stats.get(str(idx), {})
		var tile := _build_chain_slot(idx, step_info, link_info, db, slot_cap, cstat)
		cur_row.add_child(tile)
	slots_col.add_child(cur_row)
	add_child(slots_col)
	_apply_slot_link_highlights(selected_slot)

	# 3. Live compiled summary + active chain reactions
	var front_n: int = (compiled_plan.get("front_projectiles", []) as Array).size()
	var sum_n: int = (compiled_plan.get("summon_spawns", []) as Array).size()
	var payload_n: int = (compiled_plan.get("summon_payload_projectiles", []) as Array).size()
	var has_spell := bool(compiled_plan.get("has_playable_spell", false))

	var summary_panel := Kit.card(false, "" if has_spell else "red")
	var sum_col := Kit.column(5)
	if not has_spell and not flow.fallen_god_mode:
		sum_col.add_child(Kit.label("⚠ 当前载匣尚未装入有效的【投射】或【召唤】术式，将无法施法！请从下方背包拖入或右键装入。", 14, Color("ff7875")))
	else:
		var est_dps := estimate_compiled_dps(compiled_plan)
		var stats_text := "单发冷却 %s · 每次激发 +%s%% 畸变 · 预估DPS %d" % [
			Kit.seconds(float(compiled_plan.get("interval", 0.8))),
			"%.1f" % float(compiled_plan.get("aberration_cost", 4.0)),
			int(round(est_dps)),
		]
		if atype == "specimen_box":
			stats_text += " · 每次孵2只(共%d类) · 造物继承弹道 %d(0.40×)" % [sum_n, payload_n]
		else:
			stats_text += " · 主发弹道 %d · 召唤物 %d" % [front_n, sum_n]
		if int(compiled_plan.get("on_fire_armor", 0)) > 0:
			stats_text += " · 开火+%d甲" % int(compiled_plan.get("on_fire_armor", 0))
		sum_col.add_child(Kit.label(stats_text, 14, Color("9fe0b0")))

	var reactions: Array = preview_data.get("chain_reactions", [])
	if not reactions.is_empty():
		var react_flow := HFlowContainer.new()
		react_flow.add_theme_constant_override("h_separation", 6)
		react_flow.add_theme_constant_override("v_separation", 4)
		for cr in reactions:
			react_flow.add_child(GlossaryScript.tag_pill("传导：" + str(cr.get("label", "")), "连锁传导已就绪：左侧部件直接重塑了右侧部件的弹道或倍率。", Color("f2d08b")))
		sum_col.add_child(react_flow)
	summary_panel.add_child(sum_col)
	add_child(summary_panel)

	# 4. Equipped passives (unlimited & permanent on pickup)
	var pas_head := Kit.row(10)
	pas_head.add_child(Kit.label_fit("已激活遗物（共 %d 件 · 拾取永久生效，不可卸除 · 悬停看效果）" % flow.equipped_passives.size(), 15, Color("f0e2c4")))
	var pas_row := HFlowContainer.new()
	pas_row.add_theme_constant_override("h_separation", 6)
	pas_row.add_theme_constant_override("v_separation", 6)
	pas_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if flow.equipped_passives.is_empty():
		pas_row.add_child(Kit.label_fit("（尚未持有遗物）", 13, Color("8d8794")))
	else:
		for uid_raw in flow.equipped_passives:
			var uid := str(uid_raw)
			var item := db.passive(flow._passive_id(uid))
			if not item.is_empty():
				pas_row.add_child(_build_equipped_passive_icon(uid, item))
	add_child(pas_head)
	add_child(pas_row)

	# 5. Status / Discard note (3-in-1 star fusion moved to 「血肉熔炉」 room)
	if status_note != "":
		add_child(Kit.label(status_note, 13, Color("ffd369")))

	# 6. 10-slot spell backpack (entire panel accepts chain_slot drops to unequip!)
	var bag_drop_fn := func(data: Dictionary):
		var idx := int(data.get("index", -1))
		if idx >= 0:
			if not flow.unequip_chain(idx):
				status_note = "背包已满（%d/%d），请先丢弃一件多余术式或直接拖拽互换。" % [flow.bag_link_count(), RunFlow.MAX_BAG_LINKS]
			selected_slot = -1
			_emit_rebuild()

	var bag_panel := DragTile.new()
	bag_panel.tile_role = "bag_drop"
	bag_panel.accept_kinds = ["chain_slot"]
	bag_panel.on_drop_cb = bag_drop_fn
	var bag_st := StyleBoxFlat.new()
	bag_st.bg_color = Color(0.11, 0.13, 0.19, 0.94)
	bag_st.border_color = Color("3a4258")
	bag_st.set_border_width_all(1)
	bag_st.set_corner_radius_all(6)
	bag_st.set_content_margin_all(10)
	bag_panel.add_theme_stylebox_override("panel", bag_st)
	bag_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var bag_col := Kit.column(6)
	bag_col.mouse_filter = Control.MOUSE_FILTER_PASS
	var bag_head := Kit.row(10)
	bag_head.mouse_filter = Control.MOUSE_FILTER_PASS
	var unequipped_links := flow.bag_link_count()
	var bag_title := Kit.label("术式背包（%d/%d · 拖拽至上方装配 / 点×丢弃 · 升星请进血肉熔炉）" % [unequipped_links, RunFlow.MAX_BAG_LINKS], 14, Color("e6c98a"))
	bag_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bag_head.add_child(bag_title)
	bag_col.add_child(bag_head)

	var equipped_all: Dictionary = flow.equipped_link_uids()
	var l_grid := HFlowContainer.new()
	l_grid.add_theme_constant_override("h_separation", 6)
	l_grid.add_theme_constant_override("v_separation", 6)
	l_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l_grid.mouse_filter = Control.MOUSE_FILTER_PASS
	var shown_bag_links := 0
	for entry in flow.owned_links:
		var uid := str(entry.uid)
		if equipped_all.has(uid):
			continue
		shown_bag_links += 1
		l_grid.add_child(_build_bag_link_tile(uid, db.link(str(entry.id)), db, bag_drop_fn, clampi(int(entry.get("star", 1)), 1, 3)))
	if shown_bag_links == 0:
		var empty_bag := Kit.label_fit("（背包空：将上方槽位拖至此区域可卸回，上限 %d 格）" % RunFlow.MAX_BAG_LINKS, 13, Color("8d8794"))
		empty_bag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l_grid.add_child(empty_bag)
	bag_col.add_child(l_grid)
	bag_panel.add_child(bag_col)
	add_child(bag_panel)


static func estimate_compiled_dps(plan: Dictionary) -> float:
	if plan.is_empty():
		return 0.0
	var interval := maxf(float(plan.get("interval", 0.9)), 0.12)
	var burst := 0.0
	for fp_raw in plan.get("front_projectiles", []):
		var fp: Dictionary = fp_raw
		var crit_c := clampf(float(fp.get("crit", 0.05)), 0.0, 1.0)
		var crit_m := maxf(float(fp.get("crit_mult", 2.0)), 1.0)
		var avg_crit := 1.0 + crit_c * (crit_m - 1.0)
		var cnt := maxf(float(fp.get("count", 1)), 1.0)
		burst += float(fp.get("damage", 0.0)) * cnt * avg_crit + float(fp.get("dot_dps", 0.0)) * 2.5
	if bool(plan.get("has_rear_mirror", false)):
		var ratio := float(plan.get("rear_mirror_ratio", 0.85))
		for bp_raw in plan.get("back_projectiles", []):
			var bp: Dictionary = bp_raw
			var crit_c2 := clampf(float(bp.get("crit", 0.05)), 0.0, 1.0)
			var crit_m2 := maxf(float(bp.get("crit_mult", 2.0)), 1.0)
			var cnt2 := maxf(float(bp.get("count", 1)), 1.0)
			burst += float(bp.get("damage", 0.0)) * cnt2 * (1.0 + crit_c2 * (crit_m2 - 1.0)) * ratio
	var summon_dps := 0.0
	for sp_raw in plan.get("summon_spawns", []):
		var sp: Dictionary = sp_raw
		var s_cd := maxf(float(sp.get("attack_interval", 1.1)), 0.18)
		var s_cap := clampf(float(sp.get("max_count", 2)), 1.0, 8.0)
		var s_dmg := float(sp.get("damage", 0.0))
		summon_dps += (s_dmg / s_cd) * minf(s_cap, 3.0) * 0.65
	return (burst / interval) + summon_dps


func _build_chain_slot(index: int, step_info: Dictionary, link_info: Dictionary, db: Content, slot_cap: int, compiled_stat: Dictionary = {}) -> Control:
	var uid := str(flow.chain[index]) if index < flow.chain.size() else ""
	var filled := uid != ""
	var item := db.link(flow._link_id(uid)) if filled else {}
	var l_star := flow.link_star(uid) if filled else 1
	var rarity := str(item.get("rarity", "")) if filled else ""

	var tile := DragTile.new()
	tile.tile_role = "chain_slot"
	tile.add_theme_stylebox_override("panel", _tile_style(index == selected_slot, rarity))
	tile.custom_minimum_size = Vector2(142, 60) if slot_cap >= 6 else Vector2(154, 64)
	var mod_labels: PackedStringArray = link_info.get("mod_labels", PackedStringArray())
	var linked_ids: Array = link_info.get("linked_slots", [])
	GlossaryScript.bind_link_tooltip(tile, item, db, step_info, compiled_stat, l_star, "", mod_labels, linked_ids)
	tile.accept_kinds = ["chain_slot", "bag_link"]
	_slot_tiles.append(tile)
	_slot_rarities.append(rarity)
	tile.mouse_entered.connect(func():
		hovered_slot = index
		_apply_slot_link_highlights(hovered_slot)
	)
	tile.mouse_exited.connect(func():
		if hovered_slot == index:
			hovered_slot = -1
		_apply_slot_link_highlights(selected_slot)
	)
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
		var nm := Kit.label_fit("%d.%s%s%s" % [index + 1, sk_prefix, str(item.get("name", "")), flow.star_suffix(l_star)], 12)
		nm.add_theme_color_override("font_color", Kit.rarity_color(rarity))
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nm.custom_minimum_size = Vector2(92, 0)
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(nm)
		var sub := _short_slot_summary(item)
		if not compiled_stat.is_empty() and str(compiled_stat.get("kind", "")) in ["projectile", "summon"]:
			sub = "伤%d" % int(round(float(compiled_stat.get("damage", 0.0))))
			if str(compiled_stat.get("kind", "")) == "projectile" and int(compiled_stat.get("count", 1)) > 1:
				sub += "·%d弹" % int(compiled_stat.get("count", 1))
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


func _build_equipped_passive_icon(_uid: String, item: Dictionary) -> Control:
	var rarity := str(item.get("rarity", "white"))
	var tile := RichTooltipScript.TooltipPanel.new()
	tile.add_theme_stylebox_override("panel", _tile_style(true, rarity))
	tile.custom_minimum_size = Vector2(40, 40)
	tile.mouse_filter = Control.MOUSE_FILTER_STOP
	GlossaryScript.bind_passive_tooltip(tile, item)
	var sw := Kit.passive_swatch(item, 32)
	_ignore_mouse_tree(sw)
	tile.add_child(sw)
	return tile


func _build_bag_link_tile(uid: String, item: Dictionary, db: Content, bag_drop_fn := Callable(), l_star := 1) -> Control:
	var rarity := str(item.get("rarity", "white"))
	var wrap := HBoxContainer.new()
	wrap.add_theme_constant_override("separation", 2)
	var tile := DragTile.new()
	tile.tile_role = "bag_link"
	tile.accept_kinds = ["chain_slot"]
	if bag_drop_fn.is_valid():
		tile.on_drop_cb = bag_drop_fn
	tile.add_theme_stylebox_override("panel", _tile_style(false, rarity))
	tile.custom_minimum_size = Vector2(46, 46)
	GlossaryScript.bind_link_tooltip(tile, item, db, {}, {}, l_star, "左键拖入上方载匣槽放置/互换；单击或右键自动装入空槽；点右侧 × 丢弃。")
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
			status_note = "载匣槽已满，请先右键或拖拽卸下一件，或直接将术式拖入目标槽位替换。"
		_emit_rebuild()
	tile.on_right_cb = quick_equip
	tile.on_left_cb = quick_equip
	var col_in := Kit.column(0)
	col_in.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sw := Kit.link_swatch(item, 32)
	_ignore_mouse_tree(sw)
	col_in.add_child(sw)
	if l_star > 1:
		var st_lbl := Kit.label_fit(flow.star_suffix(l_star), 10, Color("ffd369"))
		st_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		st_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col_in.add_child(st_lbl)
	tile.add_child(col_in)
	wrap.add_child(tile)
	var drop_btn := Kit.button("×", 22)
	drop_btn.custom_minimum_size = Vector2(20, 46)
	drop_btn.add_theme_color_override("font_color", Color("ff7875"))
	drop_btn.tooltip_text = "丢弃这枚背包术式（腾出 1 格空间）"
	drop_btn.pressed.connect(func():
		var res := flow.discard_bag_link(uid)
		status_note = str(res.get("message", ""))
		_emit_rebuild()
	)
	wrap.add_child(drop_btn)
	return wrap


func _apply_slot_link_highlights(focus_slot: int) -> void:
	var partner_set := {}
	if focus_slot >= 0 and focus_slot < _cur_slot_links.size():
		var info: Dictionary = _cur_slot_links[focus_slot]
		for p_idx in info.get("linked_slots", []):
			partner_set[int(p_idx)] = true
	for i in _slot_tiles.size():
		var tile := _slot_tiles[i] as PanelContainer
		if tile == null or not is_instance_valid(tile):
			continue
		var r := str(_slot_rarities[i]) if i < _slot_rarities.size() else ""
		if i == selected_slot:
			tile.add_theme_stylebox_override("panel", _tile_style(true, r))
		elif i == focus_slot:
			var st := _tile_style(false, r)
			st.border_color = Color("a8e6ff")
			st.set_border_width_all(3)
			tile.add_theme_stylebox_override("panel", st)
		elif partner_set.has(i):
			var st2 := _tile_style(false, r)
			st2.border_color = Color("5be0a0")
			st2.bg_color = Color(0.14, 0.23, 0.24, 0.96)
			st2.set_border_width_all(3)
			tile.add_theme_stylebox_override("panel", st2)
		else:
			tile.add_theme_stylebox_override("panel", _tile_style(false, r))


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
			if float(sp.get("vent_aberration", 0.0)) > 0.0 and tk == "trigger_on_dash":
				return "翻滚泄压"
			if tk == "on_dash_trigger" or tk == "trigger_on_dash":
				return "翻滚触发"
			if tk == "trigger_on_kill":
				return "击杀→右"
			if tk == "trigger_on_end":
				return "消散→右"
			if tk == "trigger_on_timer":
				return "定时→右"
			if tk == "trigger_on_crit":
				return "暴击→右"
			if tk == "trigger_on_bounce":
				return "弹跳→右"
			if tk == "trigger_on_hurt":
				return "受击反击"
			if tk == "trigger_every_n":
				return "每%d发→右" % maxi(int(sp.get("every", 3)), 1)
			if tk.begins_with("trigger_on"):
				return "命中→右"
			return "触发仪式"
		_:
			var em := maxi(int(sp.get("multicast", 0)), int(sp.get("extra_multicast", 0)))
			if bool(sp.get("bridge_mirror", false)):
				return "左×2+右触"
			if bool(sp.get("orbit", false)):
				return "双生公转" if em > 0 else "公转星环"
			if bool(sp.get("ring_360", false)):
				return "万向环形" if em <= 0 else "万向+%d发" % em
			if em > 0:
				var labels := {1: "二重+1", 2: "三重+2", 3: "四重+3"}
				return str(labels.get(em, "齐射+%d" % em))
			if int(sp.get("burst_repeat", 1)) > 1:
				return "%d连脉冲" % int(sp.get("burst_repeat", 2))
			if bool(sp.get("erase_enemy_bullets", false)):
				return "燃池消弹"
			if float(sp.get("freeze_dur", 0.0)) > 0.0:
				return "冰冻控场"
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
			if float(sp.get("aoe_mul", 1.0)) > 1.05:
				return "爆域×%.1f" % float(sp.get("aoe_mul", 1.0))
			if float(sp.get("speed_mul", 1.0)) > 1.1:
				return "弹速×%.1f" % float(sp.get("speed_mul", 1.0))
			if float(sp.get("interval_mul", 1.0)) < 0.99:
				return "冷却×%.2f" % float(sp.get("interval_mul", 1.0))
			if float(sp.get("aberration_mul", 1.0)) < 0.99:
				return "稳心×%.2f" % float(sp.get("aberration_mul", 1.0))
			return str(item.get("name", "修饰")).substr(0, 6)
