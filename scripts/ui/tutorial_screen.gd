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
	var card := Kit.card(true, "blue")
	var col := Kit.column(10)
	col.add_child(Kit.badge("法则一 · 顶视角实时动作 × 3大载匣 × 4类术式", Color("9cc4ff")))
	col.add_child(Kit.label("本作是顶视角实时动作肉鸽！WASD 移动、鼠标瞄准并按住左键施法、Space 翻滚冲刺（含无敌帧），随时按 Tab / 1-5 调配载匣：", 17, Color("f3ecdf")))
	var lines := [
		"• 【3 大载匣原型】：左轮转轮（自由装填飞弹或召唤，第 6 发热膛尾弹 1.45× 必暴且命中 -8% 畸变）、留声机/风琴（多块共振脉冲）、活体标本箱（专注孵化召唤增幅）。",
		"• 【槽内 4 大类术式】：投射弹道、召唤造物（如提灯飞蛾自带移动照明）、修饰传导（分裂/穿透/反弹/追踪/命中触发右侧）、触发仪式（泄压阀/翻滚触发器/曝露斩杀）。",
		"• 【随身自动升星 & 定向献祭】：同名同星 ×3 自动合成为更高星（2★ 1.65× / 3★ 2.60×），血肉熔炉额外提供定向献祭 2 枚同阶以上术式直接升星。",
	]
	for line in lines:
		col.add_child(Kit.label(line, 15, Color("d9d0c2")))
	card.add_child(col)
	box.add_child(card)


func _build_step_world(box: VBoxContainer) -> void:
	var card := Kit.card(true, "purple")
	var col := Kit.column(10)
	col.add_child(Kit.badge("法则二 · 法术照明曝露与主动泄压搏命", Color("d475ff")))
	col.add_child(Kit.label("周身仅留微弱自保微光——用会发光的法术、激光或提灯飞蛾点亮走廊，并在高畸变风险下主动泄压：", 17, Color("f3ecdf")))
	var lines := [
		"1. 【法术照明与曝露】：暗处敌人仅受 0.75× 伤害；发光弹幕/激光/召唤光区照亮 ≥0.10 秒即挂上「曝露」，破潜行、破盾且受 1.20× 伤害！",
		"2. 【5 档畸变与主动泄压】：随施法升至 50% 后召唤物同步嗜血狂暴（攻速飙升但限寿半减+自爆）。脱战不再自动降畸变，请靠【击杀异变体 -22% / 贴弹完美闪避 -10% / 切枪 -8% / 左轮尾弹 -8%】主动压住理智！",
		"3. 【3 枚理智眼瞳与 5 秒肉身狂战】：每次触及 100% 强制进入 5 秒近战肉搏清图倒计时——清光即可碎裂 1 枚眼瞳并扣血上限存活；超时或整局第 3 次触及 100% 当场即死！",
	]
	for line in lines:
		col.add_child(Kit.label(line, 15, Color("d9d0c2")))
	card.add_child(col)
	box.add_child(card)


func _build_step_house(box: VBoxContainer) -> void:
	var card := Kit.card(true, "orange")
	var col := Kit.column(10)
	var db := Kit.db()
	col.add_child(Kit.badge("法则三 · 旧屋备战与局外成长", Color("f2d08b")))
	col.add_child(Kit.label("每次从深廊撤回或倒下后，你都会在旧屋醒来。带上战利品「残屑」强化下一轮：", 17, Color("f3ecdf")))
	var lines := [
		"• 【武器仓库】：随时切换已持有的起始武器（永久购置解锁中级许可后可带绿阶开局）。",
		"• 【诡异祭坛】：消耗 1 残屑随机祈求「1 个连携 + 1 个被动」随身带入本局。升级祭坛最高可达红阶，但两者绝不同时为最高阶传说！",
		"• 【永久购置与异物图鉴】：永久提升最大生命、开局基础伤害、光区范围或商店折扣；随时可在旧屋右上角打开「异物图鉴」查阅全部 %d 武器、%d 连携、%d 被动与 %d 敌人档案。" % [db.weapon_list.size(), db.link_list.size(), db.passive_list.size(), db.enemy_list.size()],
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
