extends Control

const HouseScreen = preload("res://scripts/ui/house_screen.gd")
const PrepScreen = preload("res://scripts/ui/prep_screen.gd")
const BattleScreen = preload("res://scripts/ui/battle_screen.gd")
const RewardScreen = preload("res://scripts/ui/reward_screen.gd")
const ResultScreen = preload("res://scripts/ui/result_screen.gd")
const NonCombatScreen = preload("res://scripts/ui/non_combat_screen.gd")
const Kit = preload("res://scripts/ui/ui_kit.gd")

var flow: RunFlow
var current: Control
var shot_mode := ""
var room_art: TextureRect
var corridor_tex: Texture2D
var battle_tex: Texture2D
var battle_floor2_tex: Texture2D
var battle_floor3_tex: Texture2D
var non_combat_floor2_tex := {}
var non_combat_floor3_tex := {}
var house_tex: Texture2D
var result_victory_tex: Texture2D
var result_defeat_tex: Texture2D


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = Kit.theme()
	var backdrop := ColorRect.new()
	backdrop.color = Color("12141c")
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	corridor_tex = load("res://assets/backgrounds/corridor_960x540.png")
	battle_tex = load("res://assets/backgrounds/room_battle_01.png")
	if ResourceLoader.exists("res://assets/backgrounds/room_battle_floor2.png"):
		battle_floor2_tex = load("res://assets/backgrounds/room_battle_floor2.png")
	if ResourceLoader.exists("res://assets/backgrounds/room_battle_floor3.png"):
		battle_floor3_tex = load("res://assets/backgrounds/room_battle_floor3.png")
	if ResourceLoader.exists("res://assets/backgrounds/house_960x540.png"):
		house_tex = load("res://assets/backgrounds/house_960x540.png")
	if ResourceLoader.exists("res://assets/backgrounds/result_victory_960x540.png"):
		result_victory_tex = load("res://assets/backgrounds/result_victory_960x540.png")
	if ResourceLoader.exists("res://assets/backgrounds/result_defeat_960x540.png"):
		result_defeat_tex = load("res://assets/backgrounds/result_defeat_960x540.png")
	for kind in ["rest", "reward", "shop"]:
		var path = "res://assets/backgrounds/room_%s_floor2.png" % kind
		if ResourceLoader.exists(path):
			non_combat_floor2_tex[kind] = load(path)
		var path3 = "res://assets/backgrounds/room_%s_floor3.png" % kind
		if ResourceLoader.exists(path3):
			non_combat_floor3_tex[kind] = load(path3)
	room_art = TextureRect.new()
	room_art.set_anchors_preset(Control.PRESET_FULL_RECT)
	room_art.texture = corridor_tex
	room_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	room_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	room_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room_art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(room_art)
	_read_shot()
	if shot_mode == "prep" or shot_mode == "battle":
		_start_run()
		if shot_mode == "battle":
			flow.confirm_prep()
			_show_battle()
		else:
			_show_prep()
	else:
		_show_house()
	if shot_mode != "":
		_capture_and_quit()


func _read_shot() -> void:
	var args = OS.get_cmdline_user_args()
	var index = args.find("--shot")
	if index >= 0 and index + 1 < args.size():
		shot_mode = str(args[index + 1])
		MetaState.reset_progress()


func _capture_and_quit() -> void:
	await get_tree().create_timer(0.6).timeout
	var image = get_viewport().get_texture().get_image()
	var path = "/tmp/shenlang-%s.png" % shot_mode
	image.save_png(path)
	print("SHOT ", path)
	get_tree().quit()


func _mount(screen: Control) -> void:
	if current != null and is_instance_valid(current):
		remove_child(current)
		current.free()
	current = screen
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(screen)


func _use_battle_room(enabled: bool) -> void:
	if room_art == null:
		return
	if not enabled:
		room_art.texture = corridor_tex
	elif flow != null and flow.floor == 3 and battle_floor3_tex != null:
		room_art.texture = battle_floor3_tex
	elif flow != null and flow.floor == 2 and battle_floor2_tex != null:
		room_art.texture = battle_floor2_tex
	else:
		room_art.texture = battle_tex


# 第二层、第三层非战斗房按房型用 room_rest/reward/shop_floorN.png；没有对应文件或不是这两层时，用走廊底图。
func _use_non_combat_room() -> void:
	if room_art == null:
		return
	room_art.texture = corridor_tex
	if flow == null:
		return
	if flow.floor == 3 and non_combat_floor3_tex.has(flow.room_type):
		room_art.texture = non_combat_floor3_tex[flow.room_type]
	elif flow.floor == 2 and non_combat_floor2_tex.has(flow.room_type):
		room_art.texture = non_combat_floor2_tex[flow.room_type]



# 房子专用底图：assets/backgrounds/house_960x540.png。文件没有时继续用走廊底图。
func _use_house_bg() -> void:
	if room_art == null:
		return
	room_art.texture = house_tex if house_tex != null else corridor_tex


# 结算胜利：assets/backgrounds/result_victory_960x540.png
# 结算失败：assets/backgrounds/result_defeat_960x540.png
# 对应文件没有时继续用走廊底图。
func _use_result_bg(cleared: bool) -> void:
	if room_art == null:
		return
	if cleared and result_victory_tex != null:
		room_art.texture = result_victory_tex
	elif not cleared and result_defeat_tex != null:
		room_art.texture = result_defeat_tex
	else:
		room_art.texture = corridor_tex


func _show_house() -> void:
	_use_house_bg()
	var screen = HouseScreen.new()
	screen.start_run.connect(func(): call_deferred("_start_run"))
	_mount(screen)


func _start_run() -> void:
	flow = RunFlow.new()
	flow.setup(GameData.db, MetaState.data)
	_show_prep()


func _show_prep() -> void:
	_use_battle_room(true)
	var screen = PrepScreen.new()
	screen.setup(flow)
	screen.confirmed.connect(func(): call_deferred("_show_battle"))
	_mount(screen)


func _show_battle() -> void:
	_use_battle_room(true)
	var screen = BattleScreen.new()
	screen.setup(flow)
	screen.finished.connect(func(): call_deferred("_after_battle"))
	_mount(screen)


func _after_battle() -> void:
	MetaState.save_state()
	if flow.phase == "defeat":
		_show_result(false)
	else:
		_show_reward()


func _show_reward() -> void:
	_use_battle_room(true)
	var screen = RewardScreen.new()
	screen.setup(flow)
	screen.advance.connect(func(): call_deferred("_after_reward"))
	_mount(screen)


func _after_reward() -> void:
	if flow.phase == "prep":
		_show_prep()
	elif flow.phase == "clear":
		_show_result(true)
	elif flow.phase == "non_combat":
		_show_non_combat()
	else:
		_show_reward()


func _show_non_combat() -> void:
	_use_non_combat_room()
	var screen = NonCombatScreen.new()
	screen.setup(flow)
	screen.leave.connect(func(): call_deferred("_leave_non_combat"))
	_mount(screen)


func _leave_non_combat() -> void:
	flow.continue_non_combat()
	flow.next_stage()
	_after_reward()


func _show_result(cleared: bool) -> void:
	_use_result_bg(cleared)
	var screen = ResultScreen.new()
	screen.setup(cleared, flow.stage, flow.floor, flow.can_enter_next_floor())
	screen.home.connect(func(): call_deferred("_show_house"))
	screen.next_floor.connect(func():
		if flow.enter_next_floor():
			call_deferred("_show_prep")
	)
	_mount(screen)
