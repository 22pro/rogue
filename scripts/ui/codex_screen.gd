extends Control

const Kit = preload("res://scripts/ui/ui_kit.gd")
const GlossaryScript = preload("res://scripts/ui/glossary.gd")
const EnemyRendererScript = preload("res://scripts/action/enemy_renderer.gd")


class EnemyPreviewControl extends Control:
	var enemy_def: Dictionary = {}

	func _init() -> void:
		custom_minimum_size = Vector2(54, 54)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if enemy_def.is_empty():
			return
		var sc := clampf(float(enemy_def.get("sprite_scale", 1.0)) * 0.72, 0.52, 0.92)
		var unit := {
			"pos": Vector2(size.x * 0.5, size.y * 0.56),
			"facing": Vector2.LEFT,
			"vel": Vector2.ZERO,
			"uid": 1,
			"id": str(enemy_def.get("id", "")),
			"visual_model": str(enemy_def.get("visual_model", "")),
			"sprite_scale": sc,
			"exposed": true,
			"is_aberration": bool(enemy_def.get("is_aberration", false)),
			"tags": enemy_def.get("tags", []),
			"armor": int(enemy_def.get("armor", 0)),
		}
		EnemyRendererScript.draw_enemy(self, unit, 0.0)

signal closed

var tab_index := 0
var rarity_filter := "all"
var seen_only := false


func _ready() -> void:
	call_deferred("_rebuild")


func _rebuild() -> void:
	for child in get_children():
		child.free()

	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 24
	root.offset_top = 14
	root.offset_right = -24
	root.offset_bottom = -14
	root.add_theme_constant_override("separation", 10)
	add_child(root)

	var db := Kit.db()
	var ms := Kit.meta_node()
	var top := Kit.row(10)
	var title_col := Kit.column(2)
	title_col.add_child(Kit.label("克苏鲁异物图鉴", 28, Color("f0e2c4")))
	var stat_txt := _collection_summary(db, ms)
	title_col.add_child(Kit.label(stat_txt, 14, Color("b7ad9e")))
	top.add_child(title_col)

	var toggle_seen := Kit.button("当前：仅看已遭遇" if seen_only else "当前：全部浏览", 38)
	toggle_seen.custom_minimum_size = Vector2(180, 38)
	toggle_seen.pressed.connect(func():
		seen_only = not seen_only
		call_deferred("_rebuild")
	)
	top.add_child(toggle_seen)

	var back_btn := Kit.button("返回旧屋", 38)
	back_btn.custom_minimum_size = Vector2(130, 38)
	back_btn.pressed.connect(func(): closed.emit())
	top.add_child(back_btn)
	root.add_child(top)

	var tabs := Kit.row(8)
	var tab_names := [
		"武器库 (%d)" % db.weapon_list.size(),
		"连携秘物 (%d)" % db.link_list.size(),
		"被动遗物 (%d)" % db.passive_list.size(),
		"诡异档案 (%d)" % db.enemy_list.size(),
	]
	for i in tab_names.size():
		var b := Kit.button(tab_names[i], 38)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if i == tab_index:
			b.modulate = Color("f2d08b")
		b.pressed.connect(func():
			tab_index = i
			call_deferred("_rebuild")
		)
		tabs.add_child(b)
	root.add_child(tabs)

	if tab_index != 3:
		var r_row := Kit.row(6)
		var r_opts := ["all", "white", "green", "blue", "purple", "orange", "red"]
		for r in r_opts:
			var r_lbl := "全部品质" if r == "all" else Kit.rarity_name(r)
			var rb := Kit.button(r_lbl, 30)
			rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			if r == rarity_filter:
				rb.modulate = Kit.rarity_color(r) if r != "all" else Color("f2d08b")
			rb.pressed.connect(func():
				rarity_filter = r
				call_deferred("_rebuild")
			)
			r_row.add_child(rb)
		root.add_child(r_row)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	var content_col := Kit.column(12)
	content_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content_col)

	match tab_index:
		0:
			_fill_weapons(content_col, db, ms)
		1:
			_fill_items(content_col, db.link_list, "links", ms, true)
		2:
			_fill_items(content_col, db.passive_list, "passives", ms, false)
		_:
			_fill_enemies_and_fusions(content_col, db, ms)


func _collection_summary(db: Content, ms: Node) -> String:
	if ms == null:
		return "共收录 %d 武器 · %d 连携 · %d 被动 · %d 敌怪档案" % [
			db.weapon_list.size(), db.link_list.size(), db.passive_list.size(), db.enemy_list.size()
		]
	return "遭遇进度：武器 %d/%d · 连携 %d/%d · 被动 %d/%d · 诡异 %d/%d" % [
		ms.data.get("seen_weapons", []).size(), db.weapon_list.size(),
		ms.data.get("seen_links", []).size(), db.link_list.size(),
		ms.data.get("seen_passives", []).size(), db.passive_list.size(),
		ms.data.get("seen_enemies", []).size(), db.enemy_list.size(),
	]


func _is_seen(ms: Node, cat: String, id: String) -> bool:
	if ms != null and ms.has_method("is_seen"):
		return bool(ms.is_seen(cat, id))
	return false


func _fill_weapons(host: VBoxContainer, db: Content, ms: Node) -> void:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for w in db.weapon_list:
		var rarity := str(w.get("rarity", "white"))
		if rarity_filter != "all" and rarity != rarity_filter:
			continue
		var wid := str(w.get("id", ""))
		var seen := _is_seen(ms, "weapons", wid)
		if seen_only and not seen:
			continue
		var card := Kit.card(seen, rarity)
		var col := Kit.column(5)
		var head := Kit.row(8)
		head.add_child(Kit.weapon_icon(w, 42))
		var t_col := Kit.column(2)
		var b_row := Kit.row(4)
		b_row.add_child(Kit.badge(Kit.rarity_name(rarity), Kit.rarity_color(rarity)))
		var atype := str(w.get("apparatus_type", ""))
		if GlossaryScript.APPARATUS_INFO.has(atype):
			var ad: Dictionary = GlossaryScript.APPARATUS_INFO[atype]
			b_row.add_child(Kit.badge(str(ad.name), Color(str(ad.color))))
		b_row.add_child(Kit.badge("%d 槽" % int(w.get("link_slots", 4)), Color("e6c98a")))
		if bool(w.get("slot_locked", false)):
			b_row.add_child(Kit.badge("限槽", Color("ff7875")))
		if seen:
			b_row.add_child(Kit.badge("已持有", Color("68cc7d")))
		t_col.add_child(b_row)
		t_col.add_child(Kit.label(str(w.get("name", "")), 17, Kit.rarity_color(rarity)))
		head.add_child(t_col)
		col.add_child(head)
		col.add_child(Kit.label("弹+%d · 召+%d · 间隔 %s · 暴 %s" % [
			int(w.get("extra_projectiles", 0)),
			int(w.get("extra_summons", 0)),
			Kit.seconds(float(w.get("attack_interval", 1.0))),
			Kit.percent(float(w.get("crit_chance", 0.0))),
		], 13, Color("d9d0c2")))
		col.add_child(GlossaryScript.weapon_trait_pills(w, db))
		col.add_child(GlossaryScript.build_effect_lines_box(GlossaryScript.weapon_lines(w), 12))
		col.add_child(Kit.label(str(w.get("flavor", "")), 11, Color("8e8999")))
		GlossaryScript.bind_weapon_tooltip(card, w, db)
		card.add_child(col)
		grid.add_child(card)
	host.add_child(grid)


func _fill_items(host: VBoxContainer, items: Array, cat: String, ms: Node, is_link: bool) -> void:
	var db := Kit.db()
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for item in items:
		var rarity := str(item.get("rarity", "white"))
		if rarity_filter != "all" and rarity != rarity_filter:
			continue
		var iid := str(item.get("id", ""))
		var seen := _is_seen(ms, cat, iid)
		if seen_only and not seen:
			continue
		var card := Kit.card(seen, rarity)
		var col := Kit.column(5)
		var head := Kit.row(8)
		head.add_child(Kit.link_swatch(item, 36) if is_link else Kit.passive_swatch(item, 36))
		var t_col := Kit.column(2)
		var b_row := Kit.row(4)
		b_row.add_child(Kit.badge(Kit.rarity_name(rarity), Kit.rarity_color(rarity)))
		if is_link:
			var sk := str(item.get("spell_kind", ""))
			if GlossaryScript.SPELL_KIND_INFO.has(sk):
				var skd: Dictionary = GlossaryScript.SPELL_KIND_INFO[sk]
				b_row.add_child(Kit.badge(str(skd.name), Color(str(skd.color))))
		if seen:
			b_row.add_child(Kit.badge("已记录", Color("68cc7d")))
		t_col.add_child(b_row)
		t_col.add_child(Kit.label(str(item.get("name", "")), 17, Kit.rarity_color(rarity)))
		head.add_child(t_col)
		col.add_child(head)
		col.add_child(GlossaryScript.build_effect_lines_box(GlossaryScript.item_effect_lines(item, 1), 13))
		col.add_child(Kit.label(str(item.get("flavor", "")), 12, Color("8e8999")))
		if is_link:
			GlossaryScript.bind_link_tooltip(card, item, db)
		else:
			GlossaryScript.bind_passive_tooltip(card, item, db)
		card.add_child(col)
		grid.add_child(card)
	host.add_child(grid)


func _fill_enemies_and_fusions(host: VBoxContainer, db: Content, ms: Node) -> void:
	host.add_child(Kit.label("诡异档案（原体 · 同形异变体 · 终局外神）", 20, Color("f0e2c4")))
	var e_grid := GridContainer.new()
	e_grid.columns = 3
	e_grid.add_theme_constant_override("h_separation", 10)
	e_grid.add_theme_constant_override("v_separation", 10)
	e_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for e in db.enemy_list:
		var eid := str(e.get("id", ""))
		var seen := _is_seen(ms, "enemies", eid)
		if seen_only and not seen:
			continue
		var is_ab := bool(e.get("is_aberration", false))
		var e_tags: Array = e.get("tags", [])
		var is_og: bool = e_tags.has("outer_god")
		var border := "red" if is_og else ("purple" if is_ab else "")
		var card := Kit.card(seen, border)
		var col := Kit.column(5)
		var head := Kit.row(8)
		var prev := EnemyPreviewControl.new()
		prev.enemy_def = e
		head.add_child(prev)
		var t_col := Kit.column(2)
		var b_row := Kit.row(4)
		if is_og:
			b_row.add_child(Kit.badge("终局外神", Color("ff7875")))
		elif is_ab:
			b_row.add_child(Kit.badge("异形体 · %s" % str(e.get("mutation_tag", "畸变")), Color("d475ff")))
		else:
			b_row.add_child(Kit.badge("第 %d 层" % int(e.get("floor", 1)), Color("9eb3cc")))
		if seen:
			b_row.add_child(Kit.badge("已遭遇", Color("68cc7d")))
		t_col.add_child(b_row)
		t_col.add_child(Kit.label(str(e.get("name", "")), 17, Color("f0e2c4")))
		head.add_child(t_col)
		col.add_child(head)
		var ai_names := {
			"melee_lunge": "扑击",
			"line_charge": "红线冲锋",
			"fan_shot": "扇形弹幕",
			"ring_shot": "环形弹幕",
			"homing_orb": "追踪紫球",
			"poison_pool": "腐化毒池",
			"shield_guard": "方向护盾",
			"summoner": "召唤增援",
			"death_split": "亡语分裂",
			"dark_stalker": "暗影潜行",
		}
		var ai_lbl := str(ai_names.get(str(e.get("ai_pattern", "")), ""))
		col.add_child(Kit.label("动作血量 %d · 触伤 %d · 模式：%s" % [
			int(e.get("action_hp", e.get("hp", 0))),
			int(e.get("contact_damage", e.get("damage", 0))),
			ai_lbl,
		], 13, Color("e8dfd0")))
		col.add_child(Kit.label(str(e.get("special_text", "")), 13, Color("b7ad9e")))
		card.add_child(col)
		e_grid.add_child(card)
	host.add_child(e_grid)
