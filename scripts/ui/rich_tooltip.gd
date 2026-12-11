class_name RichTooltip
extends RefCounted


class TooltipPanel:
	extends PanelContainer

	func _make_custom_tooltip(for_text: String) -> Object:
		var rt: Variant = ResourceLoader.load("res://scripts/ui/rich_tooltip.gd")
		return rt.make_for_control(self, for_text) if rt != null else null


class TooltipButton:
	extends Button

	func _make_custom_tooltip(for_text: String) -> Object:
		var rt: Variant = ResourceLoader.load("res://scripts/ui/rich_tooltip.gd")
		return rt.make_for_control(self, for_text) if rt != null else null


class TooltipRow:
	extends HBoxContainer

	func _make_custom_tooltip(for_text: String) -> Object:
		var rt: Variant = ResourceLoader.load("res://scripts/ui/rich_tooltip.gd")
		return rt.make_for_control(self, for_text) if rt != null else null


class TooltipLabel:
	extends Label

	func _make_custom_tooltip(for_text: String) -> Object:
		var rt: Variant = ResourceLoader.load("res://scripts/ui/rich_tooltip.gd")
		return rt.make_for_control(self, for_text) if rt != null else null


static func rarity_color(rarity: String) -> Color:
	match rarity:
		"green":
			return Color("68cc7d")
		"blue", "rare":
			return Color("5ea8ff")
		"purple", "epic":
			return Color("c384ff")
		"orange":
			return Color("ff9c42")
		"red":
			return Color("ff4f5e")
		_:
			return Color("d8d2c5")


static func classify_line_color(line: String) -> Color:
	var s := line.strip_edges()
	if s == "":
		return Color("f3ecdf")
	# 1. 红色：负面代价
	for neg in [
		"冷却 +", "畸变消耗 +", "畸变值 ×2", "伤害 -", "体积 -", "射程 -",
		"消耗 2 点生命", "不可扩充槽位", "残屑 -70%", "掉血保底", "畸变掉血",
	]:
		if s.find(neg) >= 0:
			return Color("ff7875")

	# 2. 金色：核心机关 / 联动 / 触发 / 乘算机制
	for gold in [
		"正向乘算", "第6次", "第 6 ", "第3发", "第 3 轮", "第 4 发", "第 2 次", "第 3 次", "第 4 次",
		"第【1】槽", "最末槽", "单次开火", "召唤数量", "触发", "复读", "复制", "改写", "劫持",
		"公转", "折返", "黑洞", "自爆", "圣盾", "狂暴", "倾泻", "超载", "血脉脐带",
		"畸变永久", "回归外神", "特殊结局", "装在武器", "手持时", "紧跟", "每消耗", "吸附",
		"全屏贯通", "倒流", "反向回响", "逆向共鸣", "护甲存在时", "翻滚",
	]:
		if s.find(gold) >= 0:
			return Color("ffd369")

	# 3. 青色：元素 / 视野 / 光区 / 特殊打击形态
	for cyan in [
		"光区", "光环", "照亮", "微光", "破除隐身", "曝露", "闪电", "冻结", "减速",
		"酸毒池", "深渊侵蚀", "盐蚀", "灼烧", "腐蚀", "流血", "爆破", "震波", "爆炸", "酸爆",
		"穿透", "弹墙", "弹跳", "追踪", "分裂", "齐射", "延时爆雷", "清除周围敌方弹幕",
	]:
		if s.find(cyan) >= 0:
			return Color("7dd3fc")

	# 4. 绿色：正面数值与资源增益
	return Color("68cc7d")


static func _make_pill(text: String, color: Color) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var style := StyleBoxFlat.new()
	style.bg_color = color.lerp(Color("12151f"), 0.80)
	style.border_color = color.lerp(Color("f5f0e5"), 0.18)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 7
	style.content_margin_right = 7
	style.content_margin_top = 2
	style.content_margin_bottom = 2
	pill.add_theme_stylebox_override("panel", style)
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", color.lightened(0.22))
	pill.add_child(lbl)
	return pill


static func _wrap_label(text: String, font_size: int, color: Color, max_w := 336.0) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.custom_minimum_size = Vector2(max_w, 0)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	return lbl


static func clamp_rect_to_viewport(rect: Rect2, vp_size := Vector2(1280.0, 720.0), cursor_pos := Vector2(-1.0, -1.0), margin := 8.0) -> Vector2:
	var pos := rect.position
	var sz := rect.size
	if pos.x + sz.x > vp_size.x - margin:
		if cursor_pos.x >= 0.0:
			pos.x = cursor_pos.x - sz.x - 14.0
		else:
			pos.x = vp_size.x - sz.x - margin
	if pos.y + sz.y > vp_size.y - margin:
		if cursor_pos.y >= 0.0:
			pos.y = cursor_pos.y - sz.y - 14.0
		else:
			pos.y = vp_size.y - sz.y - margin
	pos.x = clampf(pos.x, margin, maxf(vp_size.x - sz.x - margin, margin))
	pos.y = clampf(pos.y, margin, maxf(vp_size.y - sz.y - margin, margin))
	return pos


static func _clamp_panel_to_viewport(panel: PanelContainer) -> void:
	if not is_instance_valid(panel) or not panel.is_inside_tree():
		return
	var vp := panel.get_viewport()
	if vp == null:
		return
	var vp_rect := vp.get_visible_rect()
	var vp_size := vp_rect.size if vp_rect.size.x > 1.0 and vp_rect.size.y > 1.0 else Vector2(1280.0, 720.0)
	var min_sz := panel.get_combined_minimum_size()
	var sz := Vector2(maxf(panel.size.x, min_sz.x), maxf(panel.size.y, min_sz.y))
	var win := panel.get_window()
	if win != null and win != panel.get_tree().root and win.is_inside_tree():
		var is_emb := win.is_embedded() if win.has_method("is_embedded") else true
		var w_sz := Vector2(maxi(win.size.x, int(ceil(sz.x))), maxi(win.size.y, int(ceil(sz.y))))
		if is_emb:
			var root_vp := panel.get_tree().root
			var r_rect := root_vp.get_visible_rect()
			var r_sz := r_rect.size if r_rect.size.x > 1.0 and r_rect.size.y > 1.0 else vp_size
			var rel_emb := clamp_rect_to_viewport(Rect2(Vector2(win.position), w_sz), r_sz, root_vp.get_mouse_position(), 8.0)
			win.position = Vector2i(int(round(rel_emb.x)), int(round(rel_emb.y)))
			return
		var usable := Rect2i(Vector2i.ZERO, Vector2i(1280, 720))
		if DisplayServer.get_name() != "headless":
			usable = DisplayServer.screen_get_usable_rect(win.current_screen)
		var w_pos := Vector2(win.position)
		var m_pos := Vector2(DisplayServer.mouse_get_position())
		var rel := clamp_rect_to_viewport(Rect2(w_pos - Vector2(usable.position), w_sz), Vector2(usable.size), m_pos - Vector2(usable.position), 8.0)
		win.position = usable.position + Vector2i(int(round(rel.x)), int(round(rel.y)))
		return
	var mouse_local := vp.get_mouse_position()
	var clamped := clamp_rect_to_viewport(Rect2(panel.global_position, sz), vp_size, mouse_local, 8.0)
	panel.global_position = clamped


static func make_for_control(ctrl: Control, fallback_text: String) -> Object:
	if ctrl != null and ctrl.has_meta("_rich_tip"):
		var raw_meta = ctrl.get_meta("_rich_tip")
		if raw_meta is Dictionary and not (raw_meta as Dictionary).is_empty():
			return build(raw_meta as Dictionary)
	if fallback_text.strip_edges() == "":
		return null
	return _build_plain(fallback_text)


static func _build_plain(text: String) -> PanelContainer:
	var box := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.07, 0.09, 0.14, 0.97)
	st.border_color = Color("54607d")
	st.set_border_width_all(2)
	st.set_corner_radius_all(6)
	st.set_content_margin_all(10)
	box.add_theme_stylebox_override("panel", st)
	box.custom_minimum_size = Vector2(220, 0)
	var lbl := _wrap_label(text, 13, Color("f3ecdf"))
	lbl.custom_minimum_size = Vector2(200, 0)
	box.add_child(lbl)
	return box


static func build(payload: Dictionary) -> PanelContainer:
	var rarity := str(payload.get("rarity", "white"))
	var r_col := rarity_color(rarity)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(340, 0)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.07, 0.09, 0.14, 0.98)
	st.border_color = r_col.lerp(Color("f5f0e5"), 0.15)
	st.set_border_width_all(2)
	st.set_corner_radius_all(6)
	st.content_margin_left = 12
	st.content_margin_right = 12
	st.content_margin_top = 10
	st.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel", st)

	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(336, 0)
	col.add_theme_constant_override("separation", 6)

	# 1. 名称行（按品质着色 + 术式星级角标）
	var title_text := str(payload.get("title", ""))
	var star := int(payload.get("star", 1))
	if star == 2:
		title_text += "  [2★+]"
	elif star >= 3:
		title_text += "  [3★++]"
	col.add_child(_wrap_label(title_text, 17, r_col))

	# 2. 顶部胶囊标签行（【左轮】【8槽位】 / 【投射】 / 【遗物】）
	var badges: Array = payload.get("badges", [])
	if not badges.is_empty():
		var b_flow := HFlowContainer.new()
		b_flow.add_theme_constant_override("h_separation", 5)
		b_flow.add_theme_constant_override("v_separation", 4)
		for b in badges:
			if b is Dictionary:
				b_flow.add_child(_make_pill(str(b.get("text", "")), Color(str(b.get("color", "d8d2c5")))))
		col.add_child(b_flow)

	# 3a. 基础参数紧凑短行（间隔 / 暴击 / 暴伤 / 畸变等）
	var meta_line := str(payload.get("meta_line", ""))
	if meta_line != "":
		col.add_child(_wrap_label(meta_line, 13, Color("d9d0c2")))

	# 3b. 分行着色特效词条
	var effect_lines: Array = payload.get("effect_lines", [])
	if not effect_lines.is_empty():
		var ef_box := VBoxContainer.new()
		ef_box.add_theme_constant_override("separation", 3)
		for raw_ln in effect_lines:
			var ln := str(raw_ln).strip_edges()
			if ln != "":
				ef_box.add_child(_wrap_label("• " + ln, 13, classify_line_color(ln)))
		col.add_child(ef_box)

	# 3c. 实战槽位动态修饰后数据（仅已装槽位时展示）
	var compiled_lines: Array = payload.get("compiled_lines", [])
	if not compiled_lines.is_empty():
		var sep_c := HSeparator.new()
		sep_c.modulate = Color(1, 1, 1, 0.22)
		col.add_child(sep_c)
		for raw_c in compiled_lines:
			var lc := str(raw_c).strip_edges()
			if lc != "":
				col.add_child(_wrap_label(lc, 12, Color("a8d8ff") if not lc.begins_with("【") else Color("ffd369")))

	# 4. 底部暗灰色故事文案
	var flavor := str(payload.get("flavor", "")).strip_edges()
	if flavor != "":
		var sep_f := HSeparator.new()
		sep_f.modulate = Color(1, 1, 1, 0.18)
		col.add_child(sep_f)
		col.add_child(_wrap_label(flavor, 12, Color("8e8999")))

	var hint := str(payload.get("hint", "")).strip_edges()
	if hint != "":
		col.add_child(_wrap_label(hint, 11, Color("b7ad9e")))

	panel.add_child(col)
	panel.tree_entered.connect(func(): _clamp_panel_to_viewport.call_deferred(panel))
	panel.resized.connect(func(): _clamp_panel_to_viewport.call_deferred(panel))
	return panel
