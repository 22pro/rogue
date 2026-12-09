extends Control

const Kit = preload("res://scripts/ui/ui_kit.gd")

signal home
signal next_floor

var cleared := false
var stage := 1
var floor := 1
var offer_next_floor := false


func setup(did_clear: bool, reached: int, floor_in: int = 1, offer_next: bool = false) -> void:
	cleared = did_clear
	stage = reached
	floor = floor_in
	offer_next_floor = did_clear and offer_next


func _ready() -> void:
	var box := Kit.page(self)
	if cleared:
		box.add_child(Kit.label("这一层走完了", 36, Color("f0e2c4")))
		box.add_child(Kit.label("走廊还长，后面的门还锁着。", 20, Color("d9d0c2")))
		if offer_next_floor:
			box.add_child(Kit.label("第 %d 层的关卡骨架已经接上，房间名和敌人还是占位。" % (floor + 1), 16, Color("b7ad9e")))
		elif floor > 1:
			box.add_child(Kit.label("第 %d 层到此为止。" % floor, 16, Color("b7ad9e")))
		else:
			box.add_child(Kit.label("本层到此为止。岔路、商店和更深处都还没建。", 16, Color("b7ad9e")))
	else:
		box.add_child(Kit.label("调查中断", 36, Color("f0c2ba")))
		if floor > 1:
			box.add_child(Kit.label("你倒在第 %d 层 · 第 %d 间。" % [floor, stage], 22))
		else:
			box.add_child(Kit.label("你倒在第 %d 关。" % stage, 22))
		box.add_child(Kit.label("带出去的只有残屑。连携和被动留在了走廊里。", 16, Color("b7ad9e")))
	if offer_next_floor:
		var go := Kit.button("进入第 %d 层" % (floor + 1))
		go.pressed.connect(func(): next_floor.emit())
		box.add_child(go)
	var back := Kit.button("回到房子")
	back.pressed.connect(func(): home.emit())
	box.add_child(back)
