extends Control

const HouseScreen = preload("res://scripts/ui/house_screen.gd")
const PrepScreen = preload("res://scripts/ui/prep_screen.gd")
const ArenaScreenScript = preload("res://scripts/action/arena_screen.gd")
const RewardScreen = preload("res://scripts/ui/reward_screen.gd")
const ResultScreen = preload("res://scripts/ui/result_screen.gd")
const NonCombatScreen = preload("res://scripts/ui/non_combat_screen.gd")
const TutorialScreen = preload("res://scripts/ui/tutorial_screen.gd")
const CodexScreen = preload("res://scripts/ui/codex_screen.gd")
const Kit = preload("res://scripts/ui/ui_kit.gd")
const RealGuiPlaytesterScript = preload("res://scripts/real_gui_playtester.gd")

var flow: RunFlow
var current: Control
var shot_mode := ""
var autoplay_mode := false
var in_sandbox := false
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
var route_tex: Texture2D


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = Kit.theme()
	var backdrop := ColorRect.new()
	backdrop.color = Color("0f1118")
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)

	corridor_tex = _load_tex("res://assets/backgrounds/corridor_960x540.png")
	battle_tex = _load_tex("res://assets/backgrounds/room_battle_01.png")
	battle_floor2_tex = _load_tex("res://assets/backgrounds/room_battle_floor2.png")
	battle_floor3_tex = _load_tex("res://assets/backgrounds/room_battle_floor3.png")
	house_tex = _load_tex("res://assets/backgrounds/house_960x540.png")
	result_victory_tex = _load_tex("res://assets/backgrounds/result_victory_960x540.png")
	result_defeat_tex = _load_tex("res://assets/backgrounds/result_defeat_960x540.png")
	route_tex = _load_tex("res://assets/backgrounds/route_960x540.png")

	for kind in ["rest", "reward", "shop"]:
		var tex2 := _load_tex("res://assets/backgrounds/room_%s_floor2.png" % kind)
		if tex2 != null:
			non_combat_floor2_tex[kind] = tex2
		var tex3 := _load_tex("res://assets/backgrounds/room_%s_floor3.png" % kind)
		if tex3 != null:
			non_combat_floor3_tex[kind] = tex3
	if non_combat_floor2_tex.has("rest"):
		non_combat_floor2_tex["forge"] = non_combat_floor2_tex["rest"]
	if non_combat_floor3_tex.has("rest"):
		non_combat_floor3_tex["forge"] = non_combat_floor3_tex["rest"]

	room_art = TextureRect.new()
	room_art.set_anchors_preset(Control.PRESET_FULL_RECT)
	room_art.texture = corridor_tex
	room_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	room_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	room_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room_art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(room_art)

	var shade := ColorRect.new()
	shade.color = Color(0.04, 0.05, 0.08, 0.44)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	_read_shot()
	if shot_mode in ["prep", "prep10", "battle", "arena", "arena_prism", "arena_clear", "arena_tab", "reward_weapon", "reward_altar", "route", "shop", "forge"]:
		_init_run_flow()
		if shot_mode == "prep10":
			flow.phase = "prep"
			flow.equip_new_weapon("weapon_unspoken_choir", true)
			flow.clear_chain()
			for lid in [
				"link_brass_mag", "link_chapel_clasp", "link_double_fuse", "link_corrupt_nucleus", "link_blood_altar_chalice",
				"link_mirror_shard", "link_silver_rail", "link_echo_prism", "link_reverse_needle", "link_wax_seal",
			]:
				flow.equip_link(flow._add_link(lid))
			flow.active_enemy_id = "ab_mold_guest_spore"
			_show_prep()
		elif shot_mode == "battle" or shot_mode == "arena":
			flow.phase = "prep"
			flow.clear_chain()
			for lid in ["link_double_barrel_clamp", "link_mirror_shard", "link_counterweight_plate", "link_burnt_page"]:
				flow.equip_link(flow._add_link(lid))
			for pid in ["pas_salt_crystal", "pas_missing_notes", "pas_lead_seal_valve"]:
				flow._try_equip_passive(flow._add_passive(pid))
			flow.enter_action_battle()
			_show_battle()
			if current is ArenaScreenScript:
				var ar := current as ArenaScreenScript
				if ar.enemies.size() >= 1:
					ar.enemies[0]["pos"] = ar.player_pos + Vector2(280.0, 0.0)
				ar.sim_fire_held = true
				for _s in 6:
					ar.step_sim(0.05)
				ar.spawn_enemy_bullet(ar.player_pos + Vector2(330.0, -40.0), Vector2(-1.0, 0.1), 190.0, 6, Color("ff6e66"), false)
				ar._sync_visuals()
		elif shot_mode == "arena_prism":
			flow.phase = "prep"
			flow.equip_new_weapon("weapon_brass_gramophone", true)
			flow.clear_chain()
			for lid in [
				"link_mirror_shard", "link_burnt_page", "link_chapel_clasp", "link_void_conduit",
				"link_dark_inkstone", "link_formula_scrap", "link_redirect_gear", "link_salt_needle",
			]:
				flow.equip_link(flow._add_link(lid))
			flow.enter_action_battle()
			_show_battle()
			if current is ArenaScreenScript:
				var ar2 := current as ArenaScreenScript
				ar2.player_pos = Vector2(600.0, 380.0)
				if ar2.enemies.size() >= 2:
					ar2.enemies[0]["pos"] = Vector2(880.0, 375.0)
					ar2.enemies[1]["pos"] = Vector2(310.0, 385.0)
				ar2.sim_fire_held = true
				for _s in 5:
					ar2.step_sim(0.05)
				ar2._sync_visuals()
		elif shot_mode == "arena_clear":
			flow.phase = "prep"
			for pid in ["pas_salt_crystal", "pas_missing_notes", "pas_whispering_bile"]:
				flow._try_equip_passive(flow._add_passive(pid))
			flow.enter_action_battle()
			_show_battle()
			if current is ArenaScreenScript:
				var ar_c := current as ArenaScreenScript
				ar_c.force_clear_room_for_shot()
		elif shot_mode == "arena_tab":
			flow.phase = "prep"
			flow.equip_new_weapon("weapon_brass_gramophone", false)
			for lid in ["link_double_barrel_clamp", "link_echo_tuning_fork", "link_mirror_oil", "link_counterweight_plate", "link_peephole_glass"]:
				flow.equip_link(flow._add_link(lid))
			for lid_bag in ["link_revolving_spindle", "link_ash_shard", "link_void_conduit"]:
				flow._add_link(lid_bag)
			for pid in ["pas_salt_crystal", "pas_missing_notes", "pas_lead_seal_valve", "pas_stopped_watch"]:
				var puid := flow._add_passive(pid)
				if pid != "pas_stopped_watch":
					flow._try_equip_passive(puid)
			flow.enter_action_battle()
			_show_battle()
			if current is ArenaScreenScript:
				var ar_t := current as ArenaScreenScript
				ar_t.open_tab_loadout()
		elif shot_mode == "reward_weapon":
			flow.phase = "reward_weapon"
			flow.weapon_choices = [GameData.db.weapon("weapon_abyssal_monolith"), GameData.db.weapon("weapon_nether_harp")]
			_show_reward()
		elif shot_mode == "reward_altar":
			flow.floor = 2
			flow.stage = 4
			flow._enter_room("reward")
			_show_non_combat()
		elif shot_mode == "route":
			flow.phase = "route_choice"
			flow.route_choices = ["shop", "fight"]
			_show_reward()
		elif shot_mode == "shop":
			flow.coins = 180
			for lid in ["link_brass_mag", "link_chapel_clasp", "link_salt_needle", "link_empty_vial", "link_mirror_shard"]:
				flow.equip_link(flow._add_link(lid))
			flow._enter_room("shop")
			_use_non_combat_room()
			var screen := NonCombatScreen.new()
			screen.show_loadout = false
			screen.setup(flow)
			screen.leave.connect(func(): call_deferred("_leave_non_combat"))
			_mount(screen)
		elif shot_mode == "forge":
			flow.coins = 180
			for lid in ["link_brass_mag", "link_mirror_shard", "link_burnt_page", "link_salt_needle"]:
				flow._add_link(lid)
			flow._enter_room("forge")
			_use_non_combat_room()
			var screen := NonCombatScreen.new()
			screen.show_loadout = false
			screen.setup(flow)
			screen.leave.connect(func(): call_deferred("_leave_non_combat"))
			_mount(screen)
		else:
			_show_prep()
	elif shot_mode == "tutorial":
		_show_tutorial()
	elif shot_mode == "codex":
		_show_codex()
	elif shot_mode == "sandbox":
		_show_sandbox()
		if current is ArenaScreenScript:
			var ar_s := current as ArenaScreenScript
			ar_s._sandbox_switch_apparatus("weapon_living_specimen_box")
			ar_s.sim_fire_held = true
			for _s in 6:
				ar_s.step_sim(0.05)
			ar_s._sync_visuals()
	else:
		if not bool(MetaState.data.get("tutorial_done", false)):
			_show_tutorial()
		else:
			_show_house()
		if autoplay_mode:
			var tester := RealGuiPlaytesterScript.new()
			add_child(tester)
	if shot_mode != "":
		_capture_and_quit()


func _load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var res = load(path)
		if res is Texture2D:
			return res
	return null


func _exit_tree() -> void:
	ItemArt.clear_cache()


func _read_shot() -> void:
	var args := OS.get_cmdline_user_args()
	autoplay_mode = args.has("--autoplay")
	if autoplay_mode:
		MetaState.reset_progress()
		MetaState.data.tutorial_done = true
	var index := args.find("--shot")
	if index >= 0 and index + 1 < args.size():
		shot_mode = str(args[index + 1])
		MetaState.reset_progress()
		if shot_mode != "tutorial":
			MetaState.data.tutorial_done = true


func _capture_and_quit() -> void:
	await get_tree().create_timer(0.6).timeout
	var image := get_viewport().get_texture().get_image()
	var path := "user://shot_%s.png" % shot_mode
	image.save_png(path)
	print("SHOT ", ProjectSettings.globalize_path(path))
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


func _use_non_combat_room() -> void:
	if room_art == null:
		return
	room_art.texture = corridor_tex
	if flow == null:
		return
	if flow.floor == 3 and non_combat_floor3_tex.has(flow.room_type):
		room_art.texture = non_combat_floor3_tex[flow.room_type]
	elif non_combat_floor2_tex.has(flow.room_type):
		# 第1层与第2层非战斗房共用同房型底图，避免退回简陋走廊
		room_art.texture = non_combat_floor2_tex[flow.room_type]


func _use_house_bg() -> void:
	if room_art == null:
		return
	room_art.texture = house_tex if house_tex != null else corridor_tex


func _use_route_bg() -> void:
	if room_art == null:
		return
	room_art.texture = route_tex if route_tex != null else corridor_tex


func _use_result_bg(cleared: bool) -> void:
	if room_art == null:
		return
	if cleared and result_victory_tex != null:
		room_art.texture = result_victory_tex
	elif not cleared and result_defeat_tex != null:
		room_art.texture = result_defeat_tex
	else:
		room_art.texture = corridor_tex


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_save_active_run()


func _save_active_run() -> void:
	if in_sandbox or autoplay_mode or shot_mode != "" or flow == null:
		return
	if flow.phase in ["clear", "defeat"]:
		return
	MetaState.save_run_snapshot(flow.to_save_dict())


func _show_house() -> void:
	in_sandbox = false
	_use_house_bg()
	var screen := HouseScreen.new()
	screen.start_run.connect(func(): call_deferred("_start_run"))
	screen.resume_run.connect(func(): call_deferred("_resume_run"))
	screen.open_codex.connect(func(): call_deferred("_show_codex"))
	screen.open_tutorial.connect(func(): call_deferred("_show_tutorial"))
	screen.open_sandbox.connect(func(): call_deferred("_show_sandbox"))
	_mount(screen)


func _show_sandbox() -> void:
	in_sandbox = true
	flow = RunFlow.new()
	var isolated_meta: Dictionary = MetaState.data.duplicate(true)
	flow.setup(GameData.db, isolated_meta, 2026, {})
	for lid in ["link_mirror_shard", "link_burnt_page", "link_anchor_projection", "link_amber_bell"]:
		flow.equip_link(flow._add_link(lid))
	flow.enter_action_battle()
	_use_battle_room(true)
	var screen := ArenaScreenScript.new()
	screen.setup(flow, false, true)
	screen.retreat_home.connect(func(): call_deferred("_show_house"))
	_mount(screen)


func _show_tutorial() -> void:
	_use_house_bg()
	var screen := TutorialScreen.new()
	screen.setup(not bool(MetaState.data.get("tutorial_done", false)))
	screen.finished.connect(func(): call_deferred("_show_house"))
	_mount(screen)


func _show_codex() -> void:
	_use_house_bg()
	var screen := CodexScreen.new()
	screen.closed.connect(func(): call_deferred("_show_house"))
	_mount(screen)


func _init_run_flow() -> void:
	flow = RunFlow.new()
	var stash := MetaState.consume_stash()
	flow.setup(GameData.db, MetaState.data, -1, stash)


func _start_run() -> void:
	in_sandbox = false
	MetaState.clear_run_snapshot()
	_init_run_flow()
	flow.enter_action_battle()
	_save_active_run()
	_show_battle()


func _resume_run() -> void:
	var snap := MetaState.load_run_snapshot()
	if snap.is_empty():
		_start_run()
		return
	in_sandbox = false
	flow = RunFlow.new()
	if not flow.from_save_dict(snap, GameData.db, MetaState.data):
		_start_run()
		return
	if flow.phase == "non_combat":
		_show_non_combat()
	elif flow.phase in ["route_choice", "reward_link", "reward_passive", "reward_weapon", "reward_next"]:
		_show_reward()
	else:
		flow.enter_action_battle()
		_show_battle()


func _show_prep() -> void:
	_use_battle_room(true)
	var screen := PrepScreen.new()
	screen.setup(flow)
	screen.confirmed.connect(func():
		flow.enter_action_battle()
		call_deferred("_show_battle")
	)
	screen.fallen_ending.connect(func():
		MetaState.save_state()
		call_deferred("_show_result", true)
	)
	_mount(screen)


func _show_battle() -> void:
	_use_battle_room(true)
	var screen := ArenaScreenScript.new()
	screen.setup(flow)
	screen.retreat_home.connect(func():
		MetaState.clear_run_snapshot()
		call_deferred("_show_house")
	)
	if screen.has_signal("save_and_retreat_home"):
		screen.connect("save_and_retreat_home", func():
			_save_active_run()
			call_deferred("_show_house")
		)
	screen.finished.connect(func(report: Dictionary):
		call_deferred("_after_battle", report)
	)
	_mount(screen)


func _after_battle(report: Dictionary) -> void:
	if not bool(report.get("rewards_applied", false)):
		flow.apply_action_battle_result(report)
	MetaState.save_state()
	if flow.phase == "defeat":
		MetaState.clear_run_snapshot()
		_show_result(false)
		return
	var door: Dictionary = report.get("chosen_door", {})
	if not door.is_empty():
		var dest := flow.enter_door_from_arena(door)
		MetaState.save_state()
		_save_active_run()
		if dest == "arena":
			_show_battle()
		elif dest == "non_combat":
			_show_non_combat()
		else:
			MetaState.clear_run_snapshot()
			_show_result(true)
		return
	if flow.phase == "clear":
		MetaState.clear_run_snapshot()
		_show_result(true)
	else:
		_save_active_run()
		_show_reward()


func _show_reward() -> void:
	if flow.phase == "route_choice":
		_use_route_bg()
	else:
		_use_battle_room(true)
	var screen := RewardScreen.new()
	screen.setup(flow)
	screen.advance.connect(func(): call_deferred("_after_reward"))
	_mount(screen)


func _after_reward() -> void:
	if flow.phase == "prep":
		flow.enter_action_battle()
		_save_active_run()
		_show_battle()
	elif flow.phase == "clear":
		MetaState.save_state()
		MetaState.clear_run_snapshot()
		_show_result(true)
	elif flow.phase == "non_combat":
		_save_active_run()
		_show_non_combat()
	else:
		_save_active_run()
		_show_reward()


func _show_non_combat() -> void:
	_use_non_combat_room()
	_save_active_run()
	var screen := NonCombatScreen.new()
	screen.setup(flow)
	screen.leave.connect(func(): call_deferred("_leave_non_combat"))
	screen.start_ambush_battle.connect(func(): call_deferred("_enter_event_ambush_battle"))
	_mount(screen)


func _enter_event_ambush_battle() -> void:
	if flow != null and flow.begin_event_ambush():
		_save_active_run()
		_show_battle()


func _leave_non_combat() -> void:
	MetaState.save_state()
	flow.continue_non_combat()
	flow.next_stage()
	_after_reward()


func _show_result(cleared: bool) -> void:
	MetaState.clear_run_snapshot()
	_use_result_bg(cleared)
	var screen := ResultScreen.new()
	screen.setup(flow, cleared)
	screen.home.connect(func(): call_deferred("_show_house"))
	screen.next_floor.connect(func():
		if flow.enter_next_floor():
			flow.enter_action_battle()
			call_deferred("_show_battle")
	)
	screen.enter_outer_god.connect(func():
		if flow.enter_outer_god():
			flow.enter_action_battle()
			call_deferred("_show_battle")
	)
	_mount(screen)
