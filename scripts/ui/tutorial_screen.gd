extends Control

const Kit = preload("res://scripts/ui/ui_kit.gd")

signal finished

var step_index := 0
var is_first_run := true
var swapped_order := false


func setup(first_run := true) -> void:
	is_first_run = first_run


func _ready() -> void:
	_rebuild()


func _rebuild() -> void:
	for child in get_children():
		child.free()

	var box := Kit.page(self)
	var top := Kit.row(12)
	var title_col := Kit.column(3)
	title_col.add_child(Kit.label("第零夜 · 潮廊调查入门（%d / 3）" % (step_index + 1), 28, Color("f0e2c4")))
	title_col.add_child(Kit.label("冷雨敲击着走廊尽头的木门。醒来前，你重新核对随身的三条调查铁律。", 15, Color("b7ad9e")))
	top.add_child(title_col)

	var skip_btn := Kit.button("跳过序章 · 直接进旧屋", 40)
	skip_btn.custom_minimum_size = Vector2(210, 40)
	skip_btn.pressed.connect(_complete_tutorial)
	top.add_child(skip_btn)
	box.add_child(top)

	match step_index:
		0:
			_build_step_chain(box)
		1:
			_build_step_world(box)
		_:
			_build_step_house(box)

	var nav := Kit.row(12)
	if step_index > 0:
		var prev_btn := Kit.button("← 上一步", 44)
		prev_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		prev_btn.pressed.connect(func():
			step_index -= 1
			call_deferred("_rebuild")
		)
		nav.add_child(prev_btn)
	if step_index < 2:
		var next_btn := Kit.button("下一步：继续阅读档案 →", 44)
		next_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		next_btn.pressed.connect(func():
			step_index += 1
			call_deferred("_rebuild")
		)
		nav.add_child(next_btn)
	else:
		var done_label := "推开旧屋之门（首次完成领 +2 残屑）" if _needs_welcome_bonus() else "返回旧屋"
		var done_btn := Kit.button(done_label, 46)
		done_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		done_btn.pressed.connect(_complete_tutorial)
		nav.add_child(done_btn)
	box.add_child(nav)


func _build_step_chain(box: VBoxContainer) -> void:
	var db := Kit.db()
	var card := Kit.card(true, "blue")
	var col := Kit.column(10)
	col.add_child(Kit.badge("法则一 · 魔法工艺式有序连携链", Color("9cc4ff")))
	col.add_child(Kit.label("武器本身提供 4~10 个连携卡槽，结算严格按照【从左到右】依次触发。", 17, Color("f3ecdf")))
	col.add_child(Kit.label("• 「先加伤再乘算」通常明显强于「先乘算再加伤」；「放大镜/折返齿轮」只增幅右侧紧邻下一格。\n• 另有少数 4~5 槽「禁忌限槽」武器不可在休息室扩槽，但自带全局翻倍或必定暴击等恐怖特性。", 15, Color("d9d0c2")))

	if db != null:
		var revolver := db.weapon("weapon_revolver_old")
		var brass := db.link("link_brass_mag")
		var chapel := db.link("link_chapel_clasp")
		var ordered := [chapel, brass] if swapped_order else [brass, chapel]
		var preview := CombatSim.build_shot(revolver, ordered, [], 0, [], {}, db.fusions)

		var demo := Kit.card(false, "orange" if not swapped_order else "white")
		var d_col := Kit.column(8)
		d_col.add_child(Kit.label("现场演算演示（武器：旧左轮 基础伤害 12）：", 16, Color("f0e2c4")))
		var seq_row := Kit.row(8)
		for idx in ordered.size():
			if idx > 0:
				seq_row.add_child(Kit.label_fit("→", 20, Color("f2d08b")))
			var item: Dictionary = ordered[idx]
			seq_row.add_child(Kit.badge("%s [%s]" % [str(item.get("name", "")), str(item.get("effect_text", ""))], Kit.rarity_color(str(item.get("rarity", "white")))))
		d_col.add_child(seq_row)
		var ver_txt := "当前单发最终伤害：%d 点  %s" % [
			int(preview.shown_damage),
			"（先 +5 再 ×1.22，多打 1 点核心收益！）" if not swapped_order else "（先 ×1.22 再 +5，乘法没吃到加法基数）"
		]
		d_col.add_child(Kit.label(ver_txt, 17, Color("68cc7d") if not swapped_order else Color("f2d08b")))
		var flip_btn := Kit.button("点击交换两格顺序对比伤害", 38)
		flip_btn.pressed.connect(func():
			swapped_order = not swapped_order
			call_deferred("_rebuild")
		)
		d_col.add_child(flip_btn)
		demo.add_child(d_col)
		col.add_child(demo)

	card.add_child(col)
	box.add_child(card)


func _build_step_world(box: VBoxContainer) -> void:
	var card := Kit.card(true, "purple")
	var col := Kit.column(10)
	col.add_child(Kit.badge("法则二 · 16 大流派、异形体与仪式合成", Color("d475ff")))
	col.add_child(Kit.label("深廊共三层（每层 10 间，五种房型），随层数深入越发不可名状：", 17, Color("f3ecdf")))
	var lines := [
		"1. 【16 大构筑流派与智能武器】：速射、散射、暴击、斩杀、爆发、腐化、引爆、控制、护甲、反伤、破甲、回响、仪式、血祭、贪婪、侵蚀。高阶掉落武器会自动倾向你正在成型的流派！",
		"2. 【6 阶品质（白 → 绿 → 蓝 → 紫 → 橙 → 红）】：越往深层、精英房与 Boss 越容易掉高阶器物；每场战斗自动结算，你只需在战前自由排列连携槽顺序。",
		"3. 【同外形异形体】：走廊里 20 种诡异生物均带独特技能，还可能随机异变出带自愈、反刺、窃甲或深渊护罩的「异形体」，击杀额外赏赐残屑与铜币。",
		"4. 【仪式标签合成与终局外神】：凑齐武器与连携上的隐藏标签（flash/salt/pipe/blood/ink/void 等）可激活额外异象反应；三层通关且满足高阶条件后，可挑战第 4 幕终局外神！",
	]
	for line in lines:
		col.add_child(Kit.label(line, 15, Color("d9d0c2")))
	card.add_child(col)
	box.add_child(card)


func _build_step_house(box: VBoxContainer) -> void:
	var card := Kit.card(true, "orange")
	var col := Kit.column(10)
	col.add_child(Kit.badge("法则三 · 旧屋备战与局外成长", Color("f2d08b")))
	col.add_child(Kit.label("每次从深廊撤回或倒下后，你都会在旧屋醒来。带上战利品「残屑」强化下一轮：", 17, Color("f3ecdf")))
	var lines := [
		"• 【武器仓库】：随时切换已持有的起始武器（永久购置解锁中级许可后可带绿阶开局）。",
		"• 【诡异祭坛】：消耗 1 残屑随机祈求「1 个连携 + 1 个被动」随身带入本局。升级祭坛最高可达红阶，但两者绝不同时为最高阶传说！",
		"• 【永久购置与异物图鉴】：永久提升最大生命、开局基础伤害或商店折扣；随时可在旧屋右上角打开「异物图鉴」查阅全部 32 武器、90 连携、75 被动与 41 敌人档案。",
	]
	for line in lines:
		col.add_child(Kit.label(line, 15, Color("d9d0c2")))
	card.add_child(col)
	box.add_child(card)


func _needs_welcome_bonus() -> bool:
	var ms := Kit.meta_node()
	if ms == null:
		return false
	return not bool(ms.data.get("tutorial_done", false))


func _complete_tutorial() -> void:
	var ms := Kit.meta_node()
	if ms != null and ms.has_method("mark_tutorial_done"):
		ms.mark_tutorial_done()
	finished.emit()
