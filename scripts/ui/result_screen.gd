extends Control

const Kit = preload("res://scripts/ui/ui_kit.gd")

signal home
signal next_floor
signal enter_outer_god

var flow: RunFlow
var cleared := false
var stage := 1
var floor := 1
var offer_next_floor := false
var offer_outer_god := false


func setup(run_or_clear, did_clear: bool = false, reached: int = 1, floor_in: int = 1, offer_next: bool = false) -> void:
	if run_or_clear is RunFlow:
		flow = run_or_clear as RunFlow
		cleared = did_clear
		stage = flow.stage
		floor = flow.floor
		offer_next_floor = did_clear and flow.can_enter_next_floor()
		offer_outer_god = did_clear and flow.can_enter_outer_god()
	else:
		cleared = bool(run_or_clear)
		stage = reached
		floor = floor_in
		offer_next_floor = cleared and offer_next
		offer_outer_god = false


func _ready() -> void:
	var box := Kit.page(self)
	if cleared and flow != null and flow.fallen_ending:
		box.add_child(Kit.label("隐藏终局 · 回归神的怀抱", 34, Color("d475ff")))
		box.add_child(Kit.label("外神之肉早已与你融为一体。深廊尽头的黑影向你俯首，黑暗不再遮蔽你的视线；作为代价，留在旧屋里的残屑产出缩减 70%。", 18, Color("f3ecdf")))
	elif cleared and flow != null and flow.outer_god_cleared:
		var og_enemy := flow.current_enemy()
		box.add_child(Kit.label("终局破晓 · 门外再无回响", 34, Color("ff9c42")))
		box.add_child(Kit.label("你直面并击溃了「%s」。整座深廊的潮痕与错位钟声同时静止。" % str(og_enemy.get("name", "外神")), 18, Color("f3ecdf")))
	elif cleared:
		box.add_child(Kit.label("第 %d 层走完了" % floor, 34, Color("f0e2c4")))
		box.add_child(Kit.label("这一层的门已经从里侧掀开，后面的通道更湿、更暗。" if floor < 3 else "三层深廊已经走到尽头。", 18, Color("d9d0c2")))
	else:
		box.add_child(Kit.label("调查中断", 34, Color("ff8c82")))
		box.add_child(Kit.label("你倒在 %s。" % (flow.stage_label() if flow != null else ("第 %d 层 · 第 %d 间" % [floor, stage])), 20, Color("f3ecdf")))
		box.add_child(Kit.label("随身的连携与被动留在了深廊里，只有残屑被带回了旧屋。", 15, Color("b7ad9e")))

	if flow != null:
		var panel := Kit.card(false, "red" if flow.outer_god_cleared else "")
		var col := Kit.column(6)
		var w := flow.current_weapon()
		col.add_child(Kit.label("本局总结", 20, Color("f2d08b")))
		col.add_child(Kit.label("最终武器：[%s] %s（%d 槽）" % [
			Kit.rarity_name(str(w.get("rarity", "white"))),
			str(w.get("name", "")),
			flow.chain_slot_cap(),
		], 15))
		col.add_child(Kit.label("当前残屑总额：%d · 剩余旧铜币：%d · 装备被动 %d 件 · 击败精英 %d" % [
			int(flow.meta.get("scrap", 0)),
			flow.coins,
			flow.equipped_passives.size(),
			flow.elites_defeated,
		], 15, Color("d9d0c2")))
		if cleared and floor == 3 and not flow.outer_god_cleared and not flow.fallen_ending:
			var og_status := flow.outer_god_condition_status()
			if bool(og_status.get("unlocked", false)):
				var reasons: Array = og_status.get("reasons", [])
				col.add_child(Kit.label("终局之门已显现（%s）" % "；".join(PackedStringArray(reasons)), 15, Color("ff4f5e")))
			else:
				col.add_child(Kit.label("终局之门未开启：" + str(og_status.get("hint", "")), 14, Color("b7ad9e")))
		panel.add_child(col)
		box.add_child(panel)

	var actions := Kit.row(12)
	if offer_outer_god:
		var og_btn := Kit.button("推开终局之门 · 面见外神", 48)
		og_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		og_btn.pressed.connect(func(): enter_outer_god.emit())
		actions.add_child(og_btn)
	elif offer_next_floor:
		var go := Kit.button("继续深入第 %d 层" % (floor + 1), 46)
		go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		go.pressed.connect(func(): next_floor.emit())
		actions.add_child(go)
	var back := Kit.button("回到旧屋", 46)
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	back.pressed.connect(func(): home.emit())
	actions.add_child(back)
	box.add_child(actions)
