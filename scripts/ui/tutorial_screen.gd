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
	col.add_child(Kit.badge("法则一 · 顶视角实时动作 × 5大载匣 × 4类术式", Color("9cc4ff")))
	col.add_child(Kit.label("本作已进化为顶视角实时动作肉鸽！WASD 移动、鼠标瞄准并按住左键施法、Space 翻滚冲刺（含无敌帧），战后按 Tab 调整载匣：", 17, Color("f3ecdf")))
	var lines := [
		"• 【载匣（怎么放）× 术式（放什么）】：5 大原型底盘各有独特法则——左轮纯弹道热膛尾弹、煤油提灯自动光域脉动、留声机多块共振、活体标本箱纯召唤指挥、双相棱镜盒「双面人」前后双光锥镜像解析。",
		"• 【槽内 4 大类术式】：投射弹道、召唤造物（如提灯飞蛾自带移动照明）、修饰传导（分裂/穿透/反弹/追踪/命中触发右侧）、触发仪式（泄压阀/翻滚触发器/曝露斩杀）。",
		"• 【同阶三合一与自由拖拽】：背包无限容量，左键拖拽即可调整排序（双相棱镜盒按中央「镜」轴对称解析）。",
	]
	for line in lines:
		col.add_child(Kit.label(line, 15, Color("d9d0c2")))
	card.add_child(col)
	box.add_child(card)


func _build_step_world(box: VBoxContainer) -> void:
	var card := Kit.card(true, "purple")
	var col := Kit.column(10)
	col.add_child(Kit.badge("法则二 · 提灯光锥曝露与 5 档畸变博弈", Color("d475ff")))
	col.add_child(Kit.label("不拼传统蓝条——你的每次施法都在推动【畸变槽】，同时手中提灯划开暗影：", 17, Color("f3ecdf")))
	var lines := [
		"1. 【提灯光锥曝露】：未照亮的暗处敌人减伤 30%（带发光眼点）；被光锥、发光弹幕或提灯飞蛾照亮 ≥0.25 秒即陷入「曝露」，破盾且受额外 15% 伤害！",
		"2. 【5 档畸变（0-24 / 25-49 / 50-74 / 75-99 / 100%）】：越狂乱伤害与移速越飙升，但弹道越来越飘、造物会嗜血偏航甚至炸毒池，且在 50%/75% 现场将走廊怪异化成高收益异形体并持续掉血！",
		"3. 【3 枚理智眼瞳与 5 秒肉身狂战】：每次触及 100% 强制进入 5 秒近战肉搏清图倒计时——清光即可碎裂 1 枚眼瞳并扣血上限存活；超时或整局第 3 次触及 100% 当场即死！（亦可寻找「铅封理智阀」锁在 99%，或吞下「外神之肉」彻底堕落！）",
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
