class_name ArenaScreen
extends Control

const Kit = preload("res://scripts/ui/ui_kit.gd")
const LoadoutPanelScript = preload("res://scripts/ui/loadout_panel.gd")

signal finished(report: Dictionary)
signal retreat_home

const ARENA_W := 1280.0
const ARENA_H := 720.0
const FLOOR_RECT := Rect2(68.0, 154.0, 1124.0, 486.0)

var flow: RunFlow
var compiled := {}
var aberration := AberrationState.new()
var rng := RandomNumberGenerator.new()

# Player live state
var player_pos := Vector2(220.0, 360.0)
var player_vel := Vector2.ZERO
var aim_dir := Vector2.RIGHT
var hp := 100.0
var max_hp_val := 100
var armor := 0.0
var invuln_timer := 0.0
var dash_timer := 0.0
var dash_cd := 0.0
var dash_dir := Vector2.RIGHT
var fire_cd := 0.0
var shot_counter := 0
var first_shot_in_room := true
var ambush_ready := true
var cadence_counter := 0
var devoured_bonus_mul := 1.0
var hp_drain_acc := 0.0
var screen_shake := 0.0
var hitstop_timer := 0.0
var hurt_slow_timer := 0.0
var hurt_slow_cd := 0.0
var hurt_nova_cd := 0.0
var haste_timer := 0.0
var aegis_shield_active := false
var aegis_cd_timer := 0.0

# Combat room state
var pillars: Array = []
var crates: Array = []
var enemies: Array = []
var summons: Array = []
var player_bullets: Array = []
var enemy_bullets: Array = []
var laser_beams: Array = []
var player_lasers: Array = []
var lightning_arcs: Array = []
var poison_pools: Array = []
var pending_spawns: Array = []
var pickups: Array = []
var particles: Array = []
var dash_afterimages: Array = []
var muzzle_flashes: Array = []
var slash_arcs: Array = []
var float_texts: Array = []
var burst_queue: Array = []
var dash_bombs: Array = []
var waves: Array = []
var current_wave := 0
var total_waves := 1
var boss_summon_timer := 7.5
var room_cleared := false
var battle_over := false
var battle_won := false
var finish_delay := 0.0
var emit_sent := false
var next_uid := 1
var room_coins_earned := 0
var room_scrap_earned := 0
var mutated_kills := 0
var overdrive_survived_msg := ""
var sim_elapsed := 0.0
var sandbox_mode := false
var paused_menu := false
var _room_rewards_applied := false
var _no_spell_warn_cd := 0.0
var _door_unlock_grace := 0.0
var _slot_strip_sig := ""
var _passive_rail_sig := ""

# In-room chest & walkable route doors
var chest_state := "none" # "none" | "closed" | "opened"
var chest_pos := Vector2(640.0, 385.0)
var room_doors: Array = []
var chosen_door: Dictionary = {}

# Input simulation overrides (used both by real input and headless tests)
var sim_move_input := Vector2.ZERO
var sim_fire_held := false
var headless_mode := false
var show_loadout_drawer := false

# Scene Nodes
var viewport_container: SubViewportContainer
var world_vp: SubViewport
var world_root: Node2D
var floor_sprite: Sprite2D
var canvas_mod: CanvasModulate
var front_light: PointLight2D
var back_light: PointLight2D
var halo_light: PointLight2D
var moth_lights: Array = []
var player_sprite: Sprite2D
var mirror_sprite: Sprite2D
var enemy_sprites := {}
var fx_layer: Node2D

# HUD Nodes
var hud_root: Control
var hp_bar: ProgressBar
var hp_lbl: Label
var armor_lbl: Label
var ab_bar: ProgressBar
var ab_fill_style: StyleBoxFlat
var ab_lbl: Label
var eyes_row: HBoxContainer
var wave_lbl: Label
var coins_lbl: Label
var slot_strip_panel: PanelContainer
var slot_strip_row: HBoxContainer
var passive_rail: GridContainer
var boss_bar_wrap: Control
var boss_bar: ProgressBar
var boss_lbl: Label
var berserk_banner: Label
var bottom_bar: Label
var clear_banner: PanelContainer
var clear_banner_lbl: Label
var reward_modal: PanelContainer
var loadout_holder: PanelContainer
var pause_overlay: PanelContainer
var sandbox_bar: PanelContainer
var vignette_layer: Control
var status_toast: Label
var toast_timer := 0.0
var _event_mouse_pos := Vector2(640.0, 360.0)
var _has_event_mouse := false

var _cone_tex: Texture2D
var _halo_tex: Texture2D


class AberrationVignette:
	extends Control

	var owner_arena: ArenaScreen

	func _init(arena_ref: ArenaScreen) -> void:
		owner_arena = arena_ref
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if owner_arena == null or owner_arena.aberration == null:
			return
		var t := owner_arena.aberration.tier()
		if t <= 0:
			return
		var pulse := 0.72 + 0.28 * sin(float(Time.get_ticks_msec()) * 0.007)
		var col := Color("f2d08b")
		var alpha := 0.06
		var border := 16.0
		if owner_arena.aberration.fallen_god:
			col = Color("b784ff")
			alpha = 0.16 * pulse
			border = 24.0
		elif t == 1:
			col = Color("d8b464")
			alpha = 0.08 * pulse
			border = 16.0
		elif t == 2:
			col = Color("d475ff")
			alpha = 0.15 * pulse
			border = 24.0
		elif t == 3:
			col = Color("b738ff")
			alpha = 0.24 * pulse
			border = 34.0
		else:
			col = Color("ff2e48")
			alpha = 0.34 * pulse
			border = 42.0
		var w := size.x
		var h := size.y
		var c1 := Color(col.r, col.g, col.b, alpha)
		draw_rect(Rect2(0, 0, w, border), c1)
		draw_rect(Rect2(0, h - border, w, border), c1)
		draw_rect(Rect2(0, border, border, maxf(h - border * 2.0, 0.0)), c1)
		draw_rect(Rect2(w - border, border, border, maxf(h - border * 2.0, 0.0)), c1)
		draw_rect(Rect2(2, 2, w - 4, h - 4), Color(col.r, col.g, col.b, minf(alpha * 1.4, 0.65)), false, 3.0)


class ArenaFxLayer:
	extends Node2D

	var owner_arena: ArenaScreen

	func _init(arena_ref: ArenaScreen) -> void:
		owner_arena = arena_ref
		var mat := CanvasItemMaterial.new()
		mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		material = mat
		z_index = 40

	func _draw() -> void:
		if owner_arena != null:
			owner_arena._draw_world_fx(self)


func setup(run: RunFlow, is_headless := false, is_sandbox := false) -> void:
	flow = run
	headless_mode = is_headless
	sandbox_mode = is_sandbox


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	headless_mode = headless_mode or DisplayServer.get_name() == "headless"
	rng.randomize()
	_cone_tex = _make_cone_light_tex()
	_halo_tex = _make_circle_light_tex()

	_init_combat_state()
	if not headless_mode:
		_build_visual_tree()
		_build_hud()
		_sync_visuals()


func _init_combat_state() -> void:
	enemies.clear()
	summons.clear()
	player_bullets.clear()
	enemy_bullets.clear()
	laser_beams.clear()
	player_lasers.clear()
	lightning_arcs.clear()
	poison_pools.clear()
	pending_spawns.clear()
	pickups.clear()
	particles.clear()
	dash_afterimages.clear()
	muzzle_flashes.clear()
	slash_arcs.clear()
	float_texts.clear()
	waves.clear()
	paused_menu = false
	show_loadout_drawer = false
	_room_rewards_applied = false
	_no_spell_warn_cd = 0.0
	_door_unlock_grace = 0.0
	_slot_strip_sig = ""
	_passive_rail_sig = ""
	chest_state = "none"
	room_doors.clear()
	chosen_door = {}
	room_cleared = false
	battle_over = false
	battle_won = false
	emit_sent = false
	sim_elapsed = 0.0
	room_coins_earned = 0
	room_scrap_earned = 0
	mutated_kills = 0
	overdrive_survived_msg = ""

	var cap_99 := false
	var is_fallen := flow.fallen_god_mode if flow != null else false
	if flow != null:
		for p in flow.equipped_passive_defs():
			for eff in p.get("effects", []):
				var et := str(eff.get("type", ""))
				if et == "lock_aberration_cap":
					cap_99 = true
				elif et == "outer_god_ascension":
					is_fallen = true
					flow.fallen_god_mode = true

	var meta_vent_mul := float(flow.action_compile_context().get("meta_vent_mul", 1.0)) if flow != null else 1.0
	aberration.configure_from_run(
		flow.sanity_eyes if flow != null else 3,
		flow.overdrive_100_count if flow != null else 0,
		flow.max_hp_penalty_ratio if flow != null else 0.0,
		cap_99,
		is_fallen,
		meta_vent_mul
	)
	aberration.reset_room_flags()

	if flow != null:
		compiled = SpellCompiler.compile(
			flow.current_weapon(),
			flow.chain_slot_defs(),
			flow.equipped_passive_defs(),
			flow.bonus_damage(),
			flow.db.fusions,
			aberration.fallen_god,
			flow.action_compile_context()
		)
		max_hp_val = flow.effective_max_hp(aberration.max_hp_penalty_ratio)
		hp = clampf(float(flow.hp), 1.0, float(max_hp_val))
	else:
		max_hp_val = 100
		hp = 100.0

	var pm_init: Dictionary = compiled.get("passive_mechanics", {})
	armor = float(int(compiled.get("on_fire_armor", 0))) + float(int(pm_init.get("room_start_shield", 0)))
	aegis_shield_active = float(pm_init.get("aegis_shield_cd", 0.0)) > 0.0
	aegis_cd_timer = 0.0
	hurt_slow_timer = 0.0
	hurt_slow_cd = 0.0
	hurt_nova_cd = 0.0
	haste_timer = 0.0
	burst_queue.clear()
	dash_bombs.clear()
	player_pos = Vector2(210.0, 360.0)
	aim_dir = Vector2.RIGHT

	_generate_pillars()
	_build_waves()
	_spawn_next_wave()


func _generate_pillars() -> void:
	pillars.clear()
	crates.clear()
	var count := 2 if (flow != null and flow.room_type == "boss") else 3
	var candidates := [
		Rect2(420, 190, 56, 56),
		Rect2(420, 460, 56, 56),
		Rect2(790, 190, 56, 56),
		Rect2(790, 460, 56, 56),
		Rect2(610, 330, 60, 60),
	]
	for i in mini(count, candidates.size()):
		var pick_idx := (i * 2 + (flow.stage if flow != null else 0)) % candidates.size()
		var rect: Rect2 = candidates[pick_idx]
		if not pillars.has(rect):
			pillars.append(rect)
	var crate_spots := [
		Vector2(340, 220),
		Vector2(520, 520),
		Vector2(730, 260),
	]
	for ci in mini(2 if (flow != null and flow.room_type == "boss") else 3, crate_spots.size()):
		var cp: Vector2 = crate_spots[ci]
		var blocked := false
		for r in pillars:
			if (r as Rect2).grow(30.0).has_point(cp):
				blocked = true
				break
		if not blocked:
			crates.append({"pos": cp, "hp": 22.0, "max_hp": 22.0, "radius": 18.0})


func _build_waves() -> void:
	if flow == null:
		return
	var e_def := flow.current_enemy()
	var tags: Array = e_def.get("tags", [])
	var is_boss := tags.has("boss") or tags.has("outer_god")
	var is_elite := tags.has("elite")

	if is_boss:
		var minions := _pick_normal_pool_ids(flow.floor)
		waves = [[{"def": e_def, "is_minion": false}]]
		if not minions.is_empty():
			for _m in 2:
				var mdef := flow.db.enemy(str(minions[rng.randi_range(0, minions.size() - 1)]))
				(waves[0] as Array).append({"def": mdef, "is_minion": true})
	elif is_elite:
		var minions := _pick_normal_pool_ids(flow.floor)
		var w0: Array = [{"def": e_def, "is_minion": false}]
		for _m in 2:
			if not minions.is_empty():
				var mdef := flow.db.enemy(str(minions[rng.randi_range(0, minions.size() - 1)]))
				w0.append({"def": mdef, "is_minion": true})
		waves = [w0]
	else:
		var pool_ids := _pick_normal_pool_ids(flow.floor)
		var early := flow.floor == 1 and flow.stage <= 3
		var w1_count := 3 if early else 3
		var w1: Array = [{"def": e_def, "is_minion": false}]
		for _i in range(1, w1_count):
			var pick_id := str(pool_ids[rng.randi_range(0, pool_ids.size() - 1)]) if not pool_ids.is_empty() else str(e_def.get("id", ""))
			w1.append({"def": flow.db.enemy(pick_id), "is_minion": false})
		waves.append(w1)
		if not early:
			var w2: Array = []
			var w2_count := 3 if flow.floor <= 2 else 4
			for _j in w2_count:
				var pick_id := str(pool_ids[rng.randi_range(0, pool_ids.size() - 1)]) if not pool_ids.is_empty() else str(e_def.get("id", ""))
				var ed := flow.db.enemy(pick_id)
				w2.append({"def": ed, "is_minion": false})
			waves.append(w2)

	total_waves = waves.size()
	current_wave = 0


func _pick_normal_pool_ids(fnum: int) -> Array:
	var out: Array = []
	if flow == null or flow.db == null:
		return out
	for e in flow.db.enemy_list:
		var tags: Array = e.get("tags", [])
		if tags.has("boss") or tags.has("elite") or tags.has("outer_god"):
			continue
		if bool(e.get("is_aberration", false)) and fnum == 1:
			continue
		var eid := str(e.get("id", ""))
		if fnum == 1:
			var allow_late := flow != null and flow.stage >= 4
			if eid.begins_with("enemy_mold") or eid.begins_with("enemy_hall") or eid.begins_with("enemy_pantry"):
				out.append(eid)
			elif allow_late and (eid.begins_with("enemy_side_aisle") or eid.begins_with("enemy_floor1")):
				out.append(eid)
		elif fnum == 2 and (eid.begins_with("enemy_tide") or eid.begins_with("enemy_backward") or eid.begins_with("enemy_multi") or eid.begins_with("enemy_salt")):
			out.append(eid)
		elif fnum >= 3:
			out.append(eid)
	if out.is_empty():
		out.append("enemy_mold_guest")
	return out


func _spawn_next_wave() -> void:
	if current_wave >= waves.size():
		return
	var wave_list: Array = waves[current_wave]
	current_wave += 1
	var immediate := current_wave == 1
	for idx in wave_list.size():
		var item: Dictionary = wave_list[idx]
		var edef: Dictionary = item.get("def", {})
		if edef.is_empty():
			continue
		var pos := _random_spawn_pos(idx, wave_list.size())
		if immediate:
			_spawn_enemy_unit(edef, pos, bool(item.get("is_minion", false)))
		else:
			pending_spawns.append({
				"def": edef,
				"pos": pos,
				"is_minion": bool(item.get("is_minion", false)),
				"timer": 1.2,
			})


func _random_spawn_pos(idx: int, total: int) -> Vector2:
	var frac := (float(idx) + 0.5) / float(maxi(total, 1))
	var px := lerpf(560.0, 940.0, rng.randf())
	var py := lerpf(FLOOR_RECT.position.y + 40.0, FLOOR_RECT.end.y - 40.0, clampf(frac + rng.randf_range(-0.12, 0.12), 0.08, 0.92))
	var p := Vector2(px, py)
	for rect in pillars:
		if (rect as Rect2).grow(34.0).has_point(p):
			p.y = FLOOR_RECT.position.y + 60.0 if p.y > 360.0 else FLOOR_RECT.end.y - 60.0
	return p


func _spawn_enemy_unit(edef: Dictionary, pos: Vector2, is_minion := false) -> Dictionary:
	var u := EnemyAI.make_unit(edef, pos, flow.floor if flow != null else 1, is_minion, next_uid)
	next_uid += 1
	if aberration.tier() >= 3 and not bool(u.is_boss) and not bool(u.is_elite):
		EnemyAI.mutate_live(u)
	enemies.append(u)
	if not headless_mode and world_root != null:
		_create_enemy_sprite(u)
	return u


func spawn_summoned_minion(pos: Vector2, fnum: int) -> void:
	if flow == null or enemies.size() >= 12:
		return
	var base := flow.db.enemy("enemy_mold_guest" if fnum <= 1 else "enemy_tide_resident")
	pending_spawns.append({
		"def": base,
		"pos": _clamp_to_floor(pos, 24.0),
		"is_minion": true,
		"timer": 1.2,
	})


func spawn_enemy_bullet(pos: Vector2, dir: Vector2, speed: float, dmg: int, color: Color, homing: bool) -> void:
	enemy_bullets.append({
		"pos": pos,
		"vel": dir.normalized() * speed,
		"speed": speed,
		"dmg": dmg,
		"radius": 6.0,
		"color": color,
		"homing": homing,
		"homing_timer": 2.0 if homing else 0.0,
		"life": 4.2,
	})


func spawn_poison_pool(pos: Vector2, radius: float, dmg: int, hurt_all := false, friendly := false, pool_kind := "poison") -> void:
	poison_pools.append({
		"pos": _clamp_to_floor(pos, radius * 0.5),
		"radius": radius,
		"dmg": dmg,
		"timer": 4.5,
		"tick_cd": 0.4,
		"hurt_all": hurt_all,
		"friendly": friendly,
		"pool_kind": pool_kind,
	})


func spawn_laser_beam(origin: Vector2, dir: Vector2, length: float, dmg: int) -> void:
	var n_dir := dir.normalized()
	var end_pt := origin + n_dir * length
	laser_beams.append({
		"from": origin,
		"to": end_pt,
		"color": Color("ff4f78"),
		"timer": 0.28,
		"max_timer": 0.28,
	})
	# Point-to-segment distance check against player
	var ab := end_pt - origin
	var denom := maxf(ab.length_squared(), 0.001)
	var t := clampf((player_pos - origin).dot(ab) / denom, 0.0, 1.0)
	var closest := origin + ab * t
	if closest.distance_to(player_pos) <= 18.0:
		_damage_player(dmg)
	# Also fire 3 rapid beam bolts visually down the lane
	for s in 3:
		spawn_enemy_bullet(origin + n_dir * float(s) * 26.0, n_dir, 460.0, maxi(dmg / 2, 5), Color("ff4f78"), false)


func _process(delta: float) -> void:
	if headless_mode:
		return
	var dt := minf(delta, 0.05)
	if vignette_layer != null:
		vignette_layer.queue_redraw()
	if toast_timer > 0.0:
		toast_timer = maxf(toast_timer - dt, 0.0)
		if toast_timer <= 0.0 and status_toast != null:
			status_toast.visible = false
	if _no_spell_warn_cd > 0.0:
		_no_spell_warn_cd = maxf(_no_spell_warn_cd - dt, 0.0)

	var modal_open := reward_modal != null and reward_modal.visible
	if paused_menu or show_loadout_drawer or modal_open:
		return

	if battle_over:
		if not emit_sent:
			finish_delay -= dt
			if finish_delay <= 0.0:
				_emit_finish_if_ready()
		return

	if room_cleared:
		screen_shake = 0.0
		hitstop_timer = 0.0
		aberration.tick(dt, false, true)
		canvas_mod.color = canvas_mod.color.lerp(Color.WHITE, minf(dt * 4.0, 1.0))
		_read_live_input()
		player_vel = sim_move_input * (238.0 * aberration.speed_mul())
		player_pos = _resolve_circle_pillars(_clamp_to_floor(player_pos + player_vel * dt, 16.0), 16.0)
		_step_pickups(dt, true)
		_step_fx(dt)
		if _door_unlock_grace > 0.0:
			_door_unlock_grace = maxf(_door_unlock_grace - dt, 0.0)
		elif chest_state == "opened" and sim_move_input.length_squared() > 0.05 and not sandbox_mode:
			for d in room_doors:
				var drect: Rect2 = d.get("rect", Rect2())
				if drect.grow(8.0).has_point(player_pos):
					_try_enter_door(d)
					break
		_sync_visuals()
		return

	_read_live_input()
	step_sim(dt)
	_sync_visuals()


func _input(event: InputEvent) -> void:
	if headless_mode or battle_over:
		return
	if event is InputEventMouseMotion:
		_event_mouse_pos = (event as InputEventMouseMotion).position
		_has_event_mouse = true
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if ke.keycode == KEY_TAB and not sandbox_mode:
			get_viewport().set_input_as_handled()
			if reward_modal != null and reward_modal.visible:
				return
			_toggle_loadout_drawer()
			return
		elif ke.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			if show_loadout_drawer:
				_toggle_loadout_drawer()
			elif reward_modal != null and reward_modal.visible:
				reward_modal.visible = false
			else:
				_toggle_pause_menu()
			return
		elif paused_menu or show_loadout_drawer or (reward_modal != null and reward_modal.visible):
			return
		elif ke.keycode == KEY_Q:
			get_viewport().set_input_as_handled()
			_swap_live_weapon()
			return
		elif ke.keycode == KEY_1:
			_switch_live_weapon_idx(0)
			return
		elif ke.keycode == KEY_2:
			_switch_live_weapon_idx(1)
			return
		elif ke.keycode == KEY_SPACE and not room_cleared:
			get_viewport().set_input_as_handled()
			_try_dash()
			return
		elif (ke.keycode == KEY_E or ke.keycode == KEY_ENTER) and room_cleared and not sandbox_mode:
			get_viewport().set_input_as_handled()
			_handle_interact_key()
			return
	elif event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and room_cleared and not sandbox_mode:
			if paused_menu or show_loadout_drawer or (reward_modal != null and reward_modal.visible):
				return
			var wpos := _screen_to_world(mb.position)
			if chest_state == "closed" and wpos.distance_to(chest_pos) <= 44.0:
				get_viewport().set_input_as_handled()
				_open_room_chest()
				return
			for d in room_doors:
				var drect: Rect2 = d.get("rect", Rect2())
				if drect.grow(10.0).has_point(wpos):
					get_viewport().set_input_as_handled()
					_try_enter_door(d)
					return


func _screen_to_world(pos: Vector2) -> Vector2:
	var sx := ARENA_W / maxf(size.x, 1.0)
	var sy := ARENA_H / maxf(size.y, 1.0)
	return Vector2(pos.x * sx, pos.y * sy)


func _swap_live_weapon() -> void:
	if flow == null or aberration.berserk_active or aberration.fallen_god:
		return
	if flow.swap_active_weapon():
		_recompile_live_loadout()
		_show_toast("已切换载匣：%s" % str(flow.current_weapon().get("name", "")), Color("a8d8ff"))


func _switch_live_weapon_idx(idx: int) -> void:
	if flow == null or aberration.berserk_active or aberration.fallen_god:
		return
	if flow.switch_weapon_slot(idx):
		_recompile_live_loadout()
		_show_toast("已切换载匣：%s" % str(flow.current_weapon().get("name", "")), Color("a8d8ff"))


func _recompile_live_loadout() -> void:
	if flow == null:
		return
	compiled = SpellCompiler.compile(
		flow.current_weapon(),
		flow.chain_slot_defs(),
		flow.equipped_passive_defs(),
		flow.bonus_damage(),
		flow.db.fusions,
		aberration.fallen_god,
		flow.action_compile_context()
	)
	_slot_strip_sig = ""
	_passive_rail_sig = ""
	_sync_visuals()


func _handle_interact_key() -> void:
	if chest_state == "closed" and player_pos.distance_to(chest_pos) <= 105.0:
		_open_room_chest()
		return
	var best_d := {}
	var best_dist := 125.0
	for d in room_doors:
		var dp: Vector2 = d.get("pos", Vector2.ZERO)
		var dist := player_pos.distance_to(dp)
		if dist <= best_dist:
			best_dist = dist
			best_d = d
	if not best_d.is_empty() and chest_state != "closed":
		_try_enter_door(best_d)
	elif chest_state == "closed":
		_open_room_chest()


func _read_live_input() -> void:
	var mv := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		mv.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		mv.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		mv.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		mv.x += 1.0
	sim_move_input = mv.normalized() if mv.length_squared() > 0.0 else Vector2.ZERO

	var local_mouse := get_local_mouse_position()
	if _has_event_mouse and not Rect2(-Vector2(200.0, 200.0), size + Vector2(400.0, 400.0)).has_point(local_mouse):
		local_mouse = _event_mouse_pos
	var sx := ARENA_W / maxf(size.x, 1.0)
	var sy := ARENA_H / maxf(size.y, 1.0)
	var world_mouse := Vector2(local_mouse.x * sx, local_mouse.y * sy)
	var delta_m := world_mouse - player_pos
	if delta_m.length_squared() > 4.0:
		aim_dir = delta_m.normalized()

	sim_fire_held = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)


func trigger_dash_action() -> bool:
	return _try_dash()


func _try_dash() -> bool:
	if dash_cd > 0.0 or dash_timer > 0.0 or battle_over or room_cleared:
		return false
	var pm: Dictionary = compiled.get("passive_mechanics", {})
	dash_dir = sim_move_input if sim_move_input.length_squared() > 0.01 else aim_dir
	dash_timer = 0.24
	invuln_timer = maxf(invuln_timer, 0.28)
	dash_cd = 0.85 * clampf(float(pm.get("dash_cd_mul", 1.0)), 0.45, 1.0)
	ambush_ready = true
	if not headless_mode:
		Kit.play_sfx("dash")
		for k in 3:
			dash_afterimages.append({
				"pos": player_pos + dash_dir * float(k) * 14.0,
				"timer": 0.22 + float(k) * 0.04,
				"max_timer": 0.28,
			})
	# Execute dash trigger items (chain spells + passive dash effects)
	for trig in compiled.get("dash_triggers", []):
		var vent_amt := float(trig.get("vent_aberration", 0.0))
		if vent_amt > 0.0:
			aberration.vent(vent_amt)
		var kb := float(trig.get("knockback", 110.0))
		slash_arcs.append({"pos": player_pos, "angle": 0.0, "arc": TAU, "radius": 92.0, "color": Color("f2d08b"), "timer": 0.22, "max_timer": 0.22})
		for e in enemies:
			var ep := e.pos as Vector2
			if ep.distance_to(player_pos) <= 105.0:
				var push_dir := (ep - player_pos).normalized()
				e["pos"] = _resolve_circle_pillars(ep + push_dir * kb * 0.45, float(e.radius))
				_damage_enemy(e, 10.0 * aberration.damage_mul(), push_dir, false)
		var sp_spell: Dictionary = trig.get("spawn_spell", {})
		if not sp_spell.is_empty():
			_spawn_projectile_salvo(player_pos, aim_dir, sp_spell, aberration.damage_mul(), aberration.wobble_deg(), false, false, {}, aim_dir, 1)
	if bool(pm.get("dash_clear_bullets", false)):
		for bi in range(enemy_bullets.size() - 1, -1, -1):
			if ((enemy_bullets[bi].pos as Vector2).distance_to(player_pos)) <= 135.0:
				enemy_bullets.remove_at(bi)
	var db_dmg := int(pm.get("dash_bomb", 0))
	if db_dmg > 0:
		dash_bombs.append({"pos": player_pos, "timer": 0.65, "damage": float(db_dmg) * aberration.damage_mul(), "radius": 88.0})
	var dl_cnt := int(pm.get("dash_lightning", 0))
	if dl_cnt > 0:
		_trigger_passive_lightning(player_pos, dl_cnt, 20.0 * aberration.damage_mul())
	return true


func step_sim(dt: float) -> void:
	if battle_over or room_cleared:
		return
	sim_elapsed += dt
	if hitstop_timer > 0.0:
		hitstop_timer = maxf(hitstop_timer - dt, 0.0)
		return
	if screen_shake > 0.0:
		screen_shake = maxf(screen_shake - dt * 28.0, 0.0)

	# Pending wave/minion spawns
	for i in range(pending_spawns.size() - 1, -1, -1):
		var ps: Dictionary = pending_spawns[i]
		ps["timer"] = float(ps.timer) - dt
		if float(ps.timer) <= 0.0:
			_spawn_enemy_unit(ps.def, ps.pos, bool(ps.is_minion))
			pending_spawns.remove_at(i)

	# Timers & player movement
	var pm: Dictionary = compiled.get("passive_mechanics", {})
	if invuln_timer > 0.0:
		invuln_timer = maxf(invuln_timer - dt, 0.0)
	if dash_cd > 0.0:
		dash_cd = maxf(dash_cd - dt, 0.0)
	if fire_cd > 0.0:
		fire_cd = maxf(fire_cd - dt, 0.0)
	if hurt_slow_timer > 0.0:
		hurt_slow_timer = maxf(hurt_slow_timer - dt, 0.0)
	if hurt_slow_cd > 0.0:
		hurt_slow_cd = maxf(hurt_slow_cd - dt, 0.0)
	if hurt_nova_cd > 0.0:
		hurt_nova_cd = maxf(hurt_nova_cd - dt, 0.0)
	if haste_timer > 0.0:
		haste_timer = maxf(haste_timer - dt, 0.0)
	if float(pm.get("aegis_shield_cd", 0.0)) > 0.0 and not aegis_shield_active:
		aegis_cd_timer = maxf(aegis_cd_timer - dt, 0.0)
		if aegis_cd_timer <= 0.0:
			aegis_shield_active = true
			_add_float_text(player_pos + Vector2(0, -34), "护佑重聚", Color("7cc4ff"))

	# Delayed burst queue & dash bombs
	for bi in range(burst_queue.size() - 1, -1, -1):
		var bq: Dictionary = burst_queue[bi]
		bq["timer"] = float(bq.timer) - dt
		if float(bq.timer) <= 0.0:
			_spawn_projectile_salvo(player_pos, bq.dir as Vector2, bq.p_def as Dictionary, float(bq.dmg_mul), float(bq.wobble), bool(bq.forced_crit), bool(bq.clip_cone), bq.cone_spec as Dictionary, bq.cone_dir as Vector2, 0, true)
			burst_queue.remove_at(bi)
	for di in range(dash_bombs.size() - 1, -1, -1):
		var db: Dictionary = dash_bombs[di]
		db["timer"] = float(db.timer) - dt
		if float(db.timer) <= 0.0:
			var bpos := db.pos as Vector2
			var br := float(db.radius)
			slash_arcs.append({"pos": bpos, "angle": 0.0, "arc": TAU, "radius": br, "color": Color("ff8c66"), "timer": 0.24, "max_timer": 0.24})
			for e in enemies:
				if (e.pos as Vector2).distance_to(bpos) <= br + float(e.radius):
					_damage_enemy(e, float(db.damage), ((e.pos as Vector2) - bpos).normalized(), false)
			dash_bombs.remove_at(di)

	if dash_timer > 0.0:
		dash_timer = maxf(dash_timer - dt, 0.0)
		player_vel = dash_dir * 580.0
	else:
		var spd_mul := float(pm.get("move_speed_mul", 1.0)) * (1.28 if haste_timer > 0.0 else 1.0) * (1.0 + float(pm.get("aberration_speed", 0.0)) * float(aberration.tier()))
		var move_spd := 218.0 * aberration.speed_mul() * spd_mul
		player_vel = sim_move_input * move_spd

	player_pos = _resolve_circle_pillars(_clamp_to_floor(player_pos + player_vel * dt, 16.0), 16.0)

	# Aberration tick + continuous drain
	var ab_ev := aberration.tick(dt, true, room_cleared)
	_handle_aberration_events(ab_ev)
	if battle_over:
		return

	var drain_ratio := aberration.hp_drain_per_sec()
	if drain_ratio > 0.0:
		hp_drain_acc += float(max_hp_val) * drain_ratio * dt
		if hp_drain_acc >= 1.0:
			var whole := int(floor(hp_drain_acc))
			hp_drain_acc -= float(whole)
			hp = maxf(hp - float(whole), 0.0)
			if hp <= 0.0:
				_trigger_defeat("躯体在深度畸变反噬中溃败。")
				return

	# Specimen Box aberration floor maintenance
	if str(compiled.get("apparatus_type", "")) == "specimen_box":
		var owned_sum_count := 0
		for s in summons:
			if not bool(s.get("disposable", false)):
				owned_sum_count += 1
		aberration.set_summon_floor(owned_sum_count, minf(float(compiled.get("summon_floor_per_unit", 4.0)), 4.5))

	# Boss periodic minion pressure
	var has_boss := false
	for e in enemies:
		if bool(e.get("is_boss", false)):
			has_boss = true
			break
	if has_boss:
		boss_summon_timer -= dt
		if boss_summon_timer <= 0.0:
			boss_summon_timer = 11.0
			spawn_summoned_minion(Vector2(rng.randf_range(700, 1080), rng.randf_range(140, 560)), flow.floor if flow != null else 1)

	# Firing logic
	var wants_fire := sim_fire_held
	if bool(compiled.get("auto_fire_in_cone", false)) and not aberration.berserk_active and not aberration.fallen_god:
		wants_fire = _has_enemy_in_front_cone()
	if wants_fire and fire_cd <= 0.0:
		_perform_attack()

	# Lighting & Exposure evaluation
	_update_light_exposure()

	# Step summons
	_step_summons(dt)

	# Step enemies
	var enemy_dt := dt * (0.35 if hurt_slow_timer > 0.0 else 1.0)
	for e in enemies:
		EnemyAI.step_enemy(e, player_pos, enemy_dt, self)
		if float(e.dot_timer) > 0.0 and float(e.dot_dps) > 0.0:
			e["dot_timer"] = maxf(float(e.dot_timer) - dt, 0.0)
			_damage_enemy(e, float(e.dot_dps) * dt, Vector2.ZERO, false, false)
		e["pos"] = _resolve_circle_pillars(_clamp_to_floor((e.pos as Vector2) + (e.vel as Vector2) * enemy_dt, float(e.radius)), float(e.radius))
		# Contact damage
		if (e.pos as Vector2).distance_to(player_pos) <= float(e.radius) + 15.0:
			_damage_player(int(e.contact_damage))
			if battle_over:
				return

	# Step projectiles, crates, pickups, pools, visuals
	_step_player_bullets(dt)
	_step_enemy_bullets(dt)
	_step_poison_pools(dt)
	_step_pickups(dt, false)
	_step_fx(dt)

	# Clean up dead enemies + trigger wave advance / clear
	_cleanup_dead_enemies()


func _has_enemy_in_front_cone() -> bool:
	var spec := _front_cone_spec()
	var crange := float(spec.range)
	var half_rad := deg_to_rad(float(spec.angle_deg) * 0.5)
	for e in enemies:
		var v := (e.pos as Vector2) - player_pos
		if v.length() <= crange + float(e.radius):
			if absf(aim_dir.angle_to(v.normalized())) <= half_rad:
				return true
	return false


func _front_cone_spec() -> Dictionary:
	var angle_deg := float(compiled.get("cone_angle_deg", 60.0))
	var crange := float(compiled.get("cone_range", 360.0))
	if str(compiled.get("apparatus_type", "")) == "lantern":
		var t := aberration.tier()
		angle_deg = maxf(angle_deg - float(t) * 5.0, 34.0)
		crange += float(t) * 24.0
	return {"angle_deg": angle_deg, "range": crange}


func _is_point_in_cone(pt: Vector2, cone_dir: Vector2, angle_deg: float, crange: float) -> bool:
	var v := pt - player_pos
	var d := v.length()
	if d <= 0.001:
		return true
	if d > crange:
		return false
	return absf(cone_dir.angle_to(v / d)) <= deg_to_rad(angle_deg * 0.5)


func _update_light_exposure() -> void:
	if aberration.fallen_god or room_cleared:
		for e in enemies:
			e["lit_this_frame"] = true
			e["exposed"] = true
		return
	var spec := _front_cone_spec()
	var is_dual := bool(compiled.get("is_dual_face", false))
	var cone_a := float(spec.angle_deg)
	var cone_r := float(spec.range)

	for e in enemies:
		var ep := e.pos as Vector2
		var er := float(e.radius)
		var lit := false
		# 1. Close halo
		if ep.distance_to(player_pos) <= 105.0 + er:
			lit = true
		# 2. Front cone
		elif _is_point_in_cone(ep, aim_dir, cone_a, cone_r + er):
			lit = true
		# 3. Back cone for Biphase Prism
		elif is_dual and _is_point_in_cone(ep, -aim_dir, cone_a, cone_r + er):
			lit = true
		# 4. Glowing summons (lantern moths, pylons)
		if not lit:
			for s in summons:
				if bool(s.get("glow", false)) and ep.distance_to(s.pos as Vector2) <= float(s.get("light_radius", 100.0)) + er:
					lit = true
					break
		# 5. Glowing player projectiles
		if not lit:
			for pb in player_bullets:
				if bool(pb.get("glow", false)) and ep.distance_to(pb.pos as Vector2) <= float(pb.get("light_radius", 68.0)) + er:
					lit = true
					break
		e["lit_this_frame"] = lit


func _perform_attack() -> void:
	if aberration.berserk_active or aberration.fallen_god:
		_perform_berserk_melee()
		return
	if not bool(compiled.get("has_playable_spell", false)):
		fire_cd = 0.25
		if _no_spell_warn_cd <= 0.0 and not headless_mode:
			_no_spell_warn_cd = 1.4
			_show_toast("载匣内未装入攻击或召唤术式（按 Tab 装入法术）", Color("ff7875"))
		return

	var pm: Dictionary = compiled.get("passive_mechanics", {})
	var base_cd := float(compiled.get("interval", 0.8)) / aberration.speed_mul()
	if str(compiled.get("apparatus_type", "")) == "lantern":
		base_cd = maxf(base_cd / (1.0 + float(aberration.tier()) * 0.12), 0.25)
	if haste_timer > 0.0:
		base_cd *= 0.78
	fire_cd = maxf(base_cd, 0.20)
	shot_counter += 1
	cadence_counter += 1

	var hp_cost := int(compiled.get("hp_cost_per_cast", 0))
	if hp_cost > 0 and hp > float(hp_cost) + 1.0:
		hp -= float(hp_cost)

	var on_fire_arm := int(compiled.get("on_fire_armor", 0))
	if on_fire_arm > 0:
		armor = minf(armor + float(on_fire_arm), 60.0)

	# Add aberration cost & handle venting
	var ab_gain_mul := clampf(float(pm.get("aberration_gain_mul", 1.0)), 0.35, 1.8)
	var ab_ev := aberration.add_aberration(float(compiled.get("aberration_cost", 4.0)) * ab_gain_mul, true)
	_handle_aberration_events(ab_ev)
	if battle_over:
		return
	var vent_amt := float(compiled.get("vent_per_cast", 0.0))
	if vent_amt > 0.0:
		aberration.vent(vent_amt)

	# Every-N cast passive & spell triggers
	for ent in compiled.get("every_n_triggers", []):
		var n_val := maxi(int(ent.get("n", ent.get("every", 3))), 1)
		if shot_counter % n_val == 0:
			var ent_sp: Dictionary = ent.get("spell", ent.get("spawn_spell", {}))
			if not ent_sp.is_empty():
				_spawn_projectile_salvo(player_pos, aim_dir, ent_sp, aberration.damage_mul(), aberration.wobble_deg(), false, false, {}, aim_dir, 1)
	for enc_l_raw in pm.get("every_n_cast_lightning", []):
		var enc_light: Dictionary = enc_l_raw
		if shot_counter % maxi(int(enc_light.get("n", 4)), 1) == 0:
			_trigger_passive_lightning(player_pos, 2, float(enc_light.get("dmg", 18.0)) * aberration.damage_mul())
	for enc_n_raw in pm.get("every_n_cast_nova", []):
		var enc_nova: Dictionary = enc_n_raw
		if shot_counter % maxi(int(enc_nova.get("n", 4)), 1) == 0:
			var nr := float(enc_nova.get("radius", 130.0))
			slash_arcs.append({"pos": player_pos, "angle": 0.0, "arc": TAU, "radius": nr, "color": Color("ff9c42"), "timer": 0.22, "max_timer": 0.22})
			for e in enemies:
				if (e.pos as Vector2).distance_to(player_pos) <= nr + float(e.radius):
					_damage_enemy(e, float(enc_nova.get("dmg", 18.0)) * aberration.damage_mul(), ((e.pos as Vector2) - player_pos).normalized(), false)
	for enc_v_raw in pm.get("every_n_cast_vent", []):
		var enc_vent: Dictionary = enc_v_raw
		if shot_counter % maxi(int(enc_vent.get("n", 3)), 1) == 0:
			aberration.vent(float(enc_vent.get("vent", 4.5)))

	# Revolver 6th shot bonus
	var sixth_bonus := bool(compiled.get("sixth_shot_bonus", false)) and (shot_counter % 6 == 0)
	if sixth_bonus and aberration.tier() >= 2:
		aberration.vent(8.0)

	if not headless_mode:
		Kit.play_sfx("fire")
		muzzle_flashes.append({"pos": player_pos + aim_dir * 18.0, "color": Color("ffe79e"), "timer": 0.08, "max_timer": 0.08})

	# Summons spawned by direct cast (Specimen box / Lantern / Gramophone / Prism)
	for s_def in compiled.get("summon_spawns", []):
		_spawn_summon_from_def(s_def)

	# Direct projectiles blocked on Specimen Box!
	if not bool(compiled.get("direct_fire_blocked", false)):
		var wobble := aberration.wobble_deg()
		var ambush_mul := 1.0
		if first_shot_in_room or ambush_ready:
			first_shot_in_room = false
			ambush_ready = false
		var ab_dmg_mul := aberration.damage_mul()
		var clip_cone := bool(compiled.get("clip_to_cone", false))
		var cone_spec := _front_cone_spec()

		for p_def in compiled.get("front_projectiles", []):
			_spawn_projectile_salvo(player_pos, aim_dir, p_def, ab_dmg_mul * ambush_mul, wobble, sixth_bonus, clip_cone, cone_spec, aim_dir)

		for p_def in compiled.get("back_projectiles", []):
			_spawn_projectile_salvo(player_pos, -aim_dir, p_def, ab_dmg_mul * ambush_mul, wobble, false, clip_cone, cone_spec, -aim_dir)


func _perform_berserk_melee() -> void:
	fire_cd = 0.34 if aberration.fallen_god else 0.36
	var reach := 178.0 if aberration.fallen_god else 162.0
	var half_arc := deg_to_rad(82.0)
	var base_melee := 46.0 * (1.0 + float(aberration.tier()) * 0.25) * devoured_bonus_mul
	if aberration.fallen_god:
		base_melee = 110.0 + float(flow.floor if flow != null else 1) * 42.0
		armor = minf(armor + 2.0, 20.0)
	player_pos = _resolve_circle_pillars(_clamp_to_floor(player_pos + aim_dir * 26.0, 16.0), 16.0)
	slash_arcs.append({
		"pos": player_pos,
		"angle": aim_dir.angle(),
		"arc": deg_to_rad(164.0),
		"radius": reach,
		"color": Color("d455ff") if aberration.fallen_god else Color("ff3b6b"),
		"timer": 0.18,
		"max_timer": 0.18,
	})
	if not headless_mode:
		Kit.play_sfx("melee")
	var hits := 0
	for e in enemies:
		var v := (e.pos as Vector2) - player_pos
		if v.length() <= reach + float(e.radius):
			if v.length() < 20.0 or absf(aim_dir.angle_to(v.normalized())) <= half_arc:
				_damage_enemy(e, base_melee, aim_dir, true)
				hits += 1
	if aberration.fallen_god and hits > 0:
		hp = minf(hp + minf(float(hits), 3.0), float(max_hp_val))


func _spawn_projectile_salvo(
	origin: Vector2,
	dir: Vector2,
	p_def: Dictionary,
	dmg_mul: float,
	wobble_deg: float,
	forced_crit: bool,
	clip_cone: bool,
	cone_spec: Dictionary,
	cone_dir: Vector2,
	split_depth := 0,
	skip_burst := false
) -> void:
	var burst := maxi(int(p_def.get("burst_repeat", 1)), 1)
	if burst > 1 and split_depth == 0 and not skip_burst:
		for bk in range(1, burst):
			burst_queue.append({
				"timer": 0.09 * float(bk),
				"dir": dir,
				"p_def": p_def,
				"dmg_mul": dmg_mul,
				"wobble": wobble_deg,
				"forced_crit": forced_crit,
				"clip_cone": clip_cone,
				"cone_spec": cone_spec,
				"cone_dir": cone_dir,
			})
	var spawn_origin := origin
	if bool(p_def.get("teleport_strike", false)) and split_depth == 0:
		var best_e := _nearest_enemy(origin + dir * 160.0)
		if not best_e.is_empty() and (best_e.pos as Vector2).distance_to(origin) <= 440.0:
			spawn_origin = (best_e.pos as Vector2) - dir * 18.0
	var cnt := maxi(int(p_def.get("count", 1)), 1)
	var ring := bool(p_def.get("ring_360", false))
	var spread_rad := deg_to_rad(float(p_def.get("spread_deg", 0.0)))
	var base_a := dir.angle()
	var is_laser := bool(p_def.get("is_laser", false))
	var sz_mul := float(p_def.get("size_mul", 1.0))
	var ab_scale_mul := 1.0 + float(p_def.get("aberration_scale", 0.0)) * float(aberration.tier()) * 0.25

	if bool(p_def.get("shockwave", false)) and split_depth == 0:
		var sw_rad := maxf(float(p_def.get("aoe", 92.0)), 88.0) * sz_mul
		slash_arcs.append({"pos": spawn_origin, "angle": 0.0, "arc": TAU, "radius": sw_rad, "color": Color(str(p_def.get("color", "ffd369"))), "timer": 0.22, "max_timer": 0.22})
		for e in enemies:
			var ep := e.pos as Vector2
			if ep.distance_to(spawn_origin) <= sw_rad + float(e.radius):
				var pdir := (ep - spawn_origin).normalized() if ep.distance_to(spawn_origin) > 1.0 else dir
				_damage_enemy(e, float(p_def.get("damage", 16.0)) * dmg_mul * ab_scale_mul, pdir, forced_crit)

	for i in cnt:
		var frac := 0.0 if cnt == 1 else ((float(i) / float(cnt - 1)) - 0.5)
		var jitter := deg_to_rad(rng.randf_range(-wobble_deg, wobble_deg)) if wobble_deg > 0.0 else 0.0
		var angle := (base_a + TAU * (float(i) / float(cnt)) + jitter) if ring else (base_a + frac * spread_rad + jitter)
		var fdir := Vector2.RIGHT.rotated(angle)
		var perp := Vector2(-fdir.y, fdir.x)
		var lateral := perp * (frac * 14.0) if (spread_rad < 0.02 and cnt > 1 and not ring) else Vector2.ZERO
		var dmg := float(p_def.get("damage", 12.0)) * dmg_mul * ab_scale_mul * (1.40 if forced_crit else 1.0)
		var crit_c := 1.0 if forced_crit else float(p_def.get("crit_chance", 0.05))
		var b_entry := {
			"pos": spawn_origin + fdir * 14.0 + lateral,
			"dir": fdir,
			"style": str(p_def.get("style", "bullet")),
			"speed": float(p_def.get("speed", 560.0)),
			"range_left": float(p_def.get("range", 500.0)),
			"radius": float(p_def.get("radius", 6.0)),
			"size_mul": sz_mul,
			"color": Color(str(p_def.get("color", "f2d08b"))),
			"glow": bool(p_def.get("glow", false)),
			"light_radius": float(p_def.get("light_radius", 65.0)),
			"pierce": int(p_def.get("pierce", 0)),
			"bounce": int(p_def.get("bounce", 0)),
			"homing": float(p_def.get("homing", 0.0)) * aberration.homing_mul(),
			"aoe": float(p_def.get("aoe", 0.0)),
			"dot_dps": float(p_def.get("dot_dps", 0.0)) + float(compiled.get("dot_dps_bonus", 0.0)) * 0.4,
			"corrupt": int(p_def.get("corrupt", 0)),
			"shred": int(p_def.get("shred", 0)),
			"slow": float(p_def.get("slow", 0.0)),
			"lifesteal": float(p_def.get("lifesteal", 0.0)),
			"coins_on_kill": int(p_def.get("coins_on_kill", 0)),
			"damage": dmg,
			"crit_chance": crit_c,
			"crit_mult": float(p_def.get("crit_mult", 2.0)),
			"vs_exposed_mul": float(p_def.get("vs_exposed_mul", 1.0)),
			"execute_ratio": float(p_def.get("execute_ratio", 0.0)),
			"clip_to_cone": clip_cone,
			"cone_dir": cone_dir,
			"cone_angle_deg": float(cone_spec.get("angle_deg", 60.0)),
			"cone_range": float(cone_spec.get("range", 360.0)),
			"orbit": bool(p_def.get("orbit", false)) and split_depth == 0,
			"is_orbit_anchor": bool(p_def.get("is_orbit_anchor", false)),
			"orbit_angle": angle + float(i) * (TAU / maxf(float(cnt), 1.0)),
			"orbit_radius": float(p_def.get("orbit_radius", 78.0)),
			"orbit_timer": float(p_def.get("orbit_duration", 4.2)),
			"orbit_hit_cd": 0.0,
			"boomerang": bool(p_def.get("boomerang", false)) and split_depth == 0,
			"returning": false,
			"wave_amp": float(p_def.get("wave_amp", 0.0)),
			"age": 0.0,
			"split_on_hit": int(p_def.get("split_on_hit", 0)) if split_depth == 0 else 0,
			"split_on_end": int(p_def.get("split_on_end", 0)) if split_depth == 0 else 0,
			"split_depth": split_depth,
			"chain_lightning": int(p_def.get("chain_lightning", 0)) if split_depth == 0 else 0,
			"pull_radius": float(p_def.get("pull_radius", 0.0)),
			"pull_strength": float(p_def.get("pull_strength", 0.0)),
			"pull_tick_cd": 0.25,
			"poison_pool": bool(p_def.get("poison_pool", false)),
			"fire_pool": bool(p_def.get("fire_pool", false)),
			"erase_enemy_bullets": bool(p_def.get("erase_enemy_bullets", false)),
			"bounce_dmg_mul": float(p_def.get("bounce_dmg_mul", 1.0)),
			"pierce_dmg_mul": float(p_def.get("pierce_dmg_mul", 1.0)),
			"freeze_dur": float(p_def.get("freeze_dur", 0.0)),
			"mine_hover": bool(p_def.get("mine_hover", false)) and split_depth == 0,
			"mine_armed": false,
			"kill_burst": int(p_def.get("kill_burst", 0)) if split_depth == 0 else 0,
			"on_hit_spawn": p_def.get("on_hit_spawn", {}),
			"on_end_spawn": p_def.get("on_end_spawn", {}),
			"on_kill_spawn": p_def.get("on_kill_spawn", {}),
			"on_timer_spawn": p_def.get("on_timer_spawn", {}),
			"on_crit_spawn": p_def.get("on_crit_spawn", {}),
			"on_bounce_spawn": p_def.get("on_bounce_spawn", {}),
			"pulse_cd": 0.65,
			"on_hit_summon": p_def.get("on_hit_summon", {}),
			"on_kill_summon": p_def.get("on_kill_summon", {}),
			"hit_ids": {},
		}
		if is_laser and split_depth == 0 and not bool(b_entry.orbit):
			_fire_player_laser(spawn_origin + fdir * 12.0, fdir, b_entry)
		else:
			player_bullets.append(b_entry)


func _fire_player_laser(origin: Vector2, dir: Vector2, b: Dictionary) -> void:
	var beam_len := clampf(float(b.range_left) * 1.15, 220.0, 960.0)
	if bool(b.get("clip_to_cone", false)):
		beam_len = minf(beam_len, float(b.get("cone_range", 360.0)))
	var end_pt := origin + dir * beam_len
	for step_k in range(1, 32):
		var probe := origin + dir * (beam_len * float(step_k) / 32.0)
		if not FLOOR_RECT.has_point(probe):
			end_pt = probe
			break
		var blocked := false
		for rect in pillars:
			if (rect as Rect2).has_point(probe):
				end_pt = probe
				blocked = true
				break
		if blocked:
			break
	player_lasers.append({
		"from": origin,
		"to": end_pt,
		"color": b.color,
		"width": clampf(float(b.radius) * 1.6, 5.0, 22.0),
		"timer": 0.20,
		"max_timer": 0.20,
	})
	var ab := end_pt - origin
	var denom := maxf(ab.length_squared(), 0.001)
	var hit_rad := clampf(float(b.radius) + 8.0, 12.0, 28.0)
	for e in enemies:
		if float(e.hp) <= 0.0:
			continue
		var ep := e.pos as Vector2
		var t := clampf((ep - origin).dot(ab) / denom, 0.0, 1.0)
		var closest := origin + ab * t
		if closest.distance_to(ep) <= float(e.radius) + hit_rad:
			b["pos"] = ep
			_resolve_bullet_hit(b, e)
	if int(b.get("split_on_end", 0)) > 0:
		_spawn_split_ring(end_pt, b, int(b.split_on_end))


func _spawn_summon_from_def(s_def: Dictionary, at_pos := Vector2.ZERO) -> void:
	var pm: Dictionary = compiled.get("passive_mechanics", {})
	var batch := maxi(int(s_def.get("spawn_batch", 1)), 1)
	var cap := maxi(int(s_def.get("max_cap", 8)) + int(pm.get("summon_cap_plus", 0)), 1)
	var is_disp := bool(s_def.get("disposable", false))
	for _b in batch:
		var same_count := 0
		for s in summons:
			if bool(s.get("disposable", false)) == is_disp:
				same_count += 1
		while same_count >= cap:
			for idx in summons.size():
				if bool(summons[idx].get("disposable", false)) == is_disp:
					summons.remove_at(idx)
					same_count -= 1
					break
			break
		var dir_hint := -aim_dir if bool(s_def.get("spawn_back", false)) else aim_dir
		var pos := at_pos
		if pos == Vector2.ZERO:
			pos = _clamp_to_floor(player_pos + dir_hint.rotated(rng.randf_range(-0.6, 0.6)) * rng.randf_range(34.0, 62.0), 14.0)
		var fnum_s := flow.floor if flow != null else 1
		var max_hp_s := float(s_def.get("hp", 48.0)) * (1.0 + float(maxi(fnum_s - 1, 0)) * 0.45)
		summons.append({
			"uid": next_uid,
			"summon_id": str(s_def.get("summon_id", "tentacle")),
			"name": str(s_def.get("name", "造物")),
			"ai_role": str(s_def.get("ai_role", "shooter")),
			"pos": pos,
			"hp": max_hp_s,
			"max_hp": max_hp_s,
			"damage": float(s_def.get("damage", 13.0)),
			"attack_interval": float(s_def.get("attack_interval", 1.25)),
			"cd": rng.randf_range(0.15, 0.55),
			"duration": float(s_def.get("duration", 16.0)),
			"glow": bool(s_def.get("glow", false)),
			"light_radius": float(s_def.get("light_radius", 0.0)),
			"color": Color(str(s_def.get("color", "9cc4ff"))),
			"speed": float(s_def.get("speed", 105.0)),
			"range": float(s_def.get("range", 260.0)),
			"radius": 12.0,
			"disposable": is_disp,
			"inherits_payload": bool(s_def.get("inherits_payload", false)),
			"payload_idx": 0,
		})
		next_uid += 1


func _step_summons(dt: float) -> void:
	var flags := aberration.summon_behavior_flags()
	var pm: Dictionary = compiled.get("passive_mechanics", {})
	for i in range(summons.size() - 1, -1, -1):
		var s: Dictionary = summons[i]
		s["duration"] = float(s.duration) - dt
		if bool(flags.self_burn):
			s["hp"] = float(s.hp) - float(s.max_hp) * 0.04 * dt
		if float(s.duration) <= 0.0 or float(s.hp) <= 0.0:
			if bool(flags.toxic_aftermath) and float(s.hp) <= 0.0:
				spawn_poison_pool(s.pos as Vector2, 54.0, 9, true)
			var bomb_d := int(pm.get("summon_death_bomb", 0))
			if bomb_d > 0 and float(s.hp) <= 0.0:
				var spos := s.pos as Vector2
				slash_arcs.append({"pos": spos, "angle": 0.0, "arc": TAU, "radius": 82.0, "color": Color("ff7875"), "timer": 0.22, "max_timer": 0.22})
				for e in enemies:
					if (e.pos as Vector2).distance_to(spos) <= 82.0 + float(e.radius):
						_damage_enemy(e, float(bomb_d) * aberration.damage_mul(), ((e.pos as Vector2) - spos).normalized(), false)
			summons.remove_at(i)
			continue

		var sp := s.pos as Vector2
		var role := str(s.get("ai_role", "shooter"))
		var target := _nearest_enemy(sp)
		var move_spd := float(s.speed)
		if bool(s.get("orbit_mode", false)) or role == "watcher":
			var orb_a := float(s.get("orbit_angle", float(s.uid) * 1.4)) + 2.8 * dt
			s["orbit_angle"] = orb_a
			sp = _clamp_to_floor(player_pos + Vector2.RIGHT.rotated(orb_a) * 64.0, 12.0)
			s["pos"] = sp
		elif move_spd > 0.0 and role != "gravity_totem":
			var goal := sp
			if not target.is_empty():
				var ep := target.pos as Vector2
				var pref_dist := clampf(float(s.range) * 0.52, 95.0, 165.0)
				if role == "kamikaze" or bool(flags.wander_aggro) or sp.distance_to(ep) > pref_dist + 35.0:
					goal = ep
				elif sp.distance_to(ep) < pref_dist - 25.0:
					goal = ep + (sp - ep).normalized() * pref_dist
				else:
					goal = sp
			else:
				goal = player_pos + Vector2(-36.0, 0.0)
			var delta := goal - sp
			if delta.length() > (6.0 if role == "kamikaze" else 14.0):
				sp = _resolve_circle_pillars(_clamp_to_floor(sp + delta.normalized() * move_spd * dt, 12.0), 12.0)
				s["pos"] = sp

		# Kamikaze contact detonation
		if role == "kamikaze" and not target.is_empty():
			if sp.distance_to(target.pos as Vector2) <= float(target.radius) + 22.0:
				slash_arcs.append({"pos": sp, "angle": 0.0, "arc": TAU, "radius": 76.0, "color": Color("ff7875"), "timer": 0.22, "max_timer": 0.22})
				for e in enemies:
					if (e.pos as Vector2).distance_to(sp) <= 76.0 + float(e.radius):
						_damage_enemy(e, float(s.damage) * 2.1 * aberration.damage_mul(), ((e.pos as Vector2) - sp).normalized(), true)
				summons.remove_at(i)
				continue

		s["cd"] = float(s.cd) - dt
		if float(s.cd) <= 0.0 and not target.is_empty():
			var cd_val := float(s.attack_interval)
			if aberration.tier() >= 2:
				cd_val *= 0.85
			s["cd"] = cd_val
			if float(flags.spasm_chance) > 0.0 and rng.randf() < float(flags.spasm_chance):
				continue
			if role == "gravity_totem":
				slash_arcs.append({"pos": sp, "angle": 0.0, "arc": TAU, "radius": 148.0, "color": Color("a78bfa"), "timer": 0.24, "max_timer": 0.24})
				for e in enemies:
					var ep_g := e.pos as Vector2
					var d_g := sp.distance_to(ep_g)
					if d_g <= 155.0 and d_g > 8.0:
						var pull_g := (sp - ep_g).normalized() * (14.0 if bool(e.is_boss) else 46.0)
						e["pos"] = _resolve_circle_pillars(_clamp_to_floor(ep_g + pull_g, float(e.radius)), float(e.radius))
						e["slow_ratio"] = maxf(float(e.get("slow_ratio", 0.0)), 0.35)
						e["slow_timer"] = 0.85
						_damage_enemy(e, float(s.damage) * 0.75 * aberration.damage_mul(), Vector2.ZERO, false)
				continue
			if role == "echo_bell":
				slash_arcs.append({"pos": sp, "angle": 0.0, "arc": TAU, "radius": 128.0, "color": Color("ffe79e"), "timer": 0.22, "max_timer": 0.22})
				aberration.vent(2.0)
				for e in enemies:
					if (e.pos as Vector2).distance_to(sp) <= 132.0 + float(e.radius):
						_damage_enemy(e, float(s.damage) * aberration.damage_mul(), ((e.pos as Vector2) - sp).normalized(), false)
				continue
			var ep := target.pos as Vector2
			var fire_range := maxf(float(s.range), 440.0) if (bool(s.get("orbit_mode", false)) or role == "watcher") else float(s.range)
			if sp.distance_to(ep) <= fire_range + 60.0:
				var fdir := (ep - sp).normalized()
				var payload: Array = compiled.get("summon_payload_projectiles", [])
				if bool(s.get("inherits_payload", false)) and not payload.is_empty():
					var p_idx := int(s.get("payload_idx", 0)) % payload.size()
					s["payload_idx"] = p_idx + 1
					var p0: Dictionary = payload[p_idx]
					_spawn_projectile_salvo(sp, fdir, p0, aberration.damage_mul(), aberration.wobble_deg(), false, false, {}, fdir)
				else:
					# Native summon bolt (watcher shoots faster piercing eye beams)
					var jit := deg_to_rad(rng.randf_range(-aberration.wobble_deg(), aberration.wobble_deg())) if aberration.wobble_deg() > 0.0 else 0.0
					player_bullets.append({
						"pos": sp,
						"dir": fdir.rotated(jit),
						"speed": 620.0 if role == "watcher" else 470.0,
						"range_left": float(s.range),
						"radius": 5.0,
						"color": s.color,
						"glow": bool(s.glow),
						"light_radius": float(s.light_radius),
						"pierce": 1 if role == "watcher" else 0,
						"bounce": 0,
						"homing": 0.25 if role == "watcher" else 0.0,
						"aoe": 0.0,
						"dot_dps": 0.0,
						"corrupt": int(pm.get("passive_corrupt", 0)),
						"shred": 0,
						"slow": 0.0,
						"lifesteal": 0.0,
						"coins_on_kill": 0,
						"damage": float(s.damage) * (1.15 if role == "watcher" else 1.0) * aberration.damage_mul(),
						"crit_chance": 0.08 if role == "watcher" else 0.05,
						"crit_mult": 2.0,
						"vs_exposed_mul": 1.0,
						"execute_ratio": 0.0,
						"clip_to_cone": false,
						"hit_ids": {},
					})


func _step_player_bullets(dt: float) -> void:
	for i in range(player_bullets.size() - 1, -1, -1):
		var b: Dictionary = player_bullets[i]
		b["age"] = float(b.get("age", 0.0)) + dt
		var dir := b.dir as Vector2
		var next_pos := b.pos as Vector2
		var hit_wall := false
		var expired := false

		# Black hole gravity pull + periodic collapse damage
		var pr := float(b.get("pull_radius", 0.0))
		if pr > 0.0:
			var pstr := float(b.get("pull_strength", 160.0))
			b["pull_tick_cd"] = float(b.get("pull_tick_cd", 0.25)) - dt
			var do_tick := float(b.pull_tick_cd) <= 0.0
			if do_tick:
				b["pull_tick_cd"] = 0.35
			for e in enemies:
				if float(e.hp) <= 0.0:
					continue
				var delta_e := (b.pos as Vector2) - (e.pos as Vector2)
				var edist := delta_e.length()
				if edist <= pr and edist > 10.0:
					var pull_mul := 0.28 if bool(e.is_boss) else 1.0
					e["pos"] = _resolve_circle_pillars(_clamp_to_floor((e.pos as Vector2) + (delta_e / edist) * pstr * pull_mul * dt, float(e.radius)), float(e.radius))
					if do_tick:
						_damage_enemy(e, float(b.damage) * 0.24, Vector2.ZERO, false, false)

		# Periodic timer nested cast (on_timer_spawn)
		var on_timer: Dictionary = b.get("on_timer_spawn", {})
		if not on_timer.is_empty():
			b["pulse_cd"] = float(b.get("pulse_cd", 0.65)) - dt
			if float(b.pulse_cd) <= 0.0:
				b["pulse_cd"] = 0.65
				var nt := _nearest_enemy(b.pos as Vector2)
				var pdir := ((nt.pos as Vector2) - (b.pos as Vector2)).normalized() if not nt.is_empty() else dir
				_spawn_projectile_salvo(b.pos as Vector2, pdir, on_timer, 0.72, aberration.wobble_deg(), false, false, {}, pdir, 1)

		if bool(b.get("orbit", false)):
			var oa := float(b.get("orbit_angle", 0.0)) + 4.4 * dt
			b["orbit_angle"] = oa
			b["orbit_timer"] = float(b.get("orbit_timer", 4.0)) - dt
			b["orbit_hit_cd"] = float(b.get("orbit_hit_cd", 0.0)) - dt
			if float(b.orbit_hit_cd) <= 0.0:
				b["orbit_hit_cd"] = 0.32
				(b.hit_ids as Dictionary).clear()
			var orad := float(b.get("orbit_radius", 78.0))
			next_pos = _clamp_to_floor(player_pos + Vector2.RIGHT.rotated(oa) * orad, 8.0)
			dir = Vector2.RIGHT.rotated(oa + PI * 0.5)
			b["dir"] = dir
			if float(b.orbit_timer) <= 0.0:
				expired = true
		elif bool(b.get("mine_hover", false)) and float(b.get("age", 0.0)) >= 0.45:
			b["mine_armed"] = true
			next_pos = b.pos as Vector2
			if float(b.get("age", 0.0)) >= 4.8:
				expired = true
		else:
			if bool(b.get("returning", false)):
				var back_vec := player_pos - (b.pos as Vector2)
				if back_vec.length() <= 26.0:
					expired = true
				else:
					dir = back_vec.normalized()
					b["dir"] = dir
			elif float(b.homing) > 0.0:
				var t := _nearest_enemy(b.pos as Vector2)
				if not t.is_empty():
					var want := ((t.pos as Vector2) - (b.pos as Vector2)).normalized()
					var max_turn := 4.8 * float(b.homing) * dt
					dir = dir.rotated(clampf(dir.angle_to(want), -max_turn, max_turn))
					b["dir"] = dir

			var move_dir := dir
			var wamp := float(b.get("wave_amp", 0.0))
			if wamp > 0.0 and not bool(b.get("returning", false)):
				var perp := Vector2(-dir.y, dir.x)
				move_dir = (dir + perp * cos(float(b.age) * 14.0) * (wamp / 45.0)).normalized()

			var step_dist := float(b.speed) * dt
			next_pos = (b.pos as Vector2) + move_dir * step_dist
			b["range_left"] = float(b.range_left) - step_dist

			# Lantern hard cone clip rule (non-orbiting)!
			if bool(b.get("clip_to_cone", false)):
				if not _is_point_in_cone(next_pos, b.cone_dir as Vector2, float(b.cone_angle_deg), float(b.cone_range)):
					player_bullets.remove_at(i)
					continue

			# Wall / pillar bounce
			var did_bounce := false
			if next_pos.x <= FLOOR_RECT.position.x or next_pos.x >= FLOOR_RECT.end.x:
				if int(b.bounce) > 0:
					dir.x = -dir.x
					b["dir"] = dir
					b["bounce"] = int(b.bounce) - 1
					next_pos.x = clampf(next_pos.x, FLOOR_RECT.position.x + 2.0, FLOOR_RECT.end.x - 2.0)
					did_bounce = true
				else:
					hit_wall = true
			elif next_pos.y <= FLOOR_RECT.position.y or next_pos.y >= FLOOR_RECT.end.y:
				if int(b.bounce) > 0:
					dir.y = -dir.y
					b["dir"] = dir
					b["bounce"] = int(b.bounce) - 1
					next_pos.y = clampf(next_pos.y, FLOOR_RECT.position.y + 2.0, FLOOR_RECT.end.y - 2.0)
					did_bounce = true
				else:
					hit_wall = true

			if not hit_wall:
				for rect in pillars:
					if (rect as Rect2).grow(float(b.radius)).has_point(next_pos):
						if int(b.bounce) > 0:
							dir = -dir
							b["dir"] = dir
							b["bounce"] = int(b.bounce) - 1
							next_pos = b.pos as Vector2
							did_bounce = true
						else:
							hit_wall = true
						break

			if did_bounce:
				var bmul := maxf(float(b.get("bounce_dmg_mul", 1.0)), 1.0)
				if bmul > 1.0:
					b["damage"] = float(b.damage) * bmul
				var on_b: Dictionary = b.get("on_bounce_spawn", {})
				if not on_b.is_empty():
					_spawn_projectile_salvo(next_pos, dir, on_b, 0.80, aberration.wobble_deg(), false, false, {}, dir, 1)

			if (hit_wall or float(b.range_left) <= 0.0) and bool(b.get("boomerang", false)) and not bool(b.get("returning", false)):
				b["returning"] = true
				hit_wall = false
				b["range_left"] = 900.0
				(b.hit_ids as Dictionary).clear()
			elif hit_wall or float(b.range_left) <= 0.0:
				expired = true

		b["pos"] = next_pos
		if bool(b.get("erase_enemy_bullets", false)):
			var e_rad := float(b.radius) + 14.0
			for ebi in range(enemy_bullets.size() - 1, -1, -1):
				if ((enemy_bullets[ebi].pos as Vector2).distance_to(next_pos)) <= e_rad:
					enemy_bullets.remove_at(ebi)
		if expired:
			_on_bullet_expired(b)
			player_bullets.remove_at(i)
			continue

		# Crate collision (destructible wooden crates!)
		var hit_crate := false
		for ci in range(crates.size() - 1, -1, -1):
			var cr: Dictionary = crates[ci]
			if (cr.pos as Vector2).distance_to(next_pos) <= float(cr.radius) + float(b.radius):
				_damage_crate(ci, float(b.damage))
				hit_crate = true
				break
		if hit_crate and not bool(b.get("orbit", false)):
			_on_bullet_expired(b)
			player_bullets.remove_at(i)
			continue

		# Enemy collision
		var remove_b := false
		var hit_map: Dictionary = b.hit_ids
		for e in enemies:
			if float(e.hp) <= 0.0:
				continue
			var euid := int(e.uid)
			if hit_map.has(euid):
				continue
			var trig_rad := float(b.radius) + (24.0 if bool(b.get("mine_armed", false)) else 0.0)
			if (e.pos as Vector2).distance_to(next_pos) <= float(e.radius) + trig_rad:
				hit_map[euid] = true
				_resolve_bullet_hit(b, e)
				if bool(b.get("mine_armed", false)):
					var m_aoe := maxf(float(b.aoe), 78.0)
					slash_arcs.append({"pos": next_pos, "angle": 0.0, "arc": TAU, "radius": m_aoe, "color": Color("ff9c42"), "timer": 0.20, "max_timer": 0.20})
					for oe in enemies:
						if int(oe.uid) != euid and (oe.pos as Vector2).distance_to(next_pos) <= m_aoe:
							_damage_enemy(oe, float(b.damage) * 0.75, ((oe.pos as Vector2) - next_pos).normalized(), false)
					remove_b = true
					break
				if bool(b.get("orbit", false)) or bool(b.get("boomerang", false)):
					continue
				if int(b.pierce) > 0:
					b["pierce"] = int(b.pierce) - 1
					var pmul := maxf(float(b.get("pierce_dmg_mul", 1.0)), 1.0)
					if pmul > 1.0:
						b["damage"] = float(b.damage) * pmul
				else:
					remove_b = true
					break
		if remove_b:
			_on_bullet_expired(b)
			player_bullets.remove_at(i)


func _on_bullet_expired(b: Dictionary) -> void:
	var bpos := b.pos as Vector2
	var sp_end := int(b.get("split_on_end", 0))
	if sp_end > 0 and int(b.get("split_depth", 0)) == 0:
		_spawn_split_ring(bpos, b, sp_end)
	if bool(b.get("poison_pool", false)):
		spawn_poison_pool(bpos, 46.0 * clampf(float(b.get("size_mul", 1.0)), 0.7, 1.8), maxi(int(round(float(b.damage) * 0.25)), 5), false, true, "poison")
	if bool(b.get("fire_pool", false)):
		spawn_poison_pool(bpos, 50.0 * clampf(float(b.get("size_mul", 1.0)), 0.7, 1.8), maxi(int(round(float(b.damage) * 0.30)), 6), false, true, "fire")
	var on_end: Dictionary = b.get("on_end_spawn", {})
	if not on_end.is_empty():
		var ndir := (b.dir as Vector2).normalized()
		_spawn_projectile_salvo(bpos, ndir, on_end, 0.80, aberration.wobble_deg(), false, false, {}, ndir, 1)


func _spawn_split_ring(center: Vector2, src_b: Dictionary, count: int, skip_uid := -1) -> void:
	var n := clampi(count, 2, 6)
	var col_hex := (src_b.color as Color).to_html(false)
	var child_def := {
		"style": str(src_b.get("style", "bullet")),
		"damage": maxf(float(src_b.damage) * 0.55, 4.0),
		"speed": maxf(float(src_b.speed) * 0.92, 420.0),
		"range": 260.0,
		"radius": maxf(float(src_b.radius) * 0.72, 4.0),
		"color": col_hex,
		"glow": bool(src_b.get("glow", false)),
		"light_radius": float(src_b.get("light_radius", 50.0)),
		"pierce": 0,
		"bounce": 0,
		"homing": float(src_b.get("homing", 0.0)),
		"aoe": float(src_b.get("aoe", 0.0)) * 0.5,
		"dot_dps": float(src_b.get("dot_dps", 0.0)) * 0.6,
		"corrupt": int(src_b.get("corrupt", 0)),
		"shred": int(src_b.get("shred", 0)),
		"slow": float(src_b.get("slow", 0.0)),
		"lifesteal": float(src_b.get("lifesteal", 0.0)),
		"crit_chance": float(src_b.get("crit_chance", 0.05)),
		"crit_mult": float(src_b.get("crit_mult", 2.0)),
		"count": n,
		"ring_360": true,
	}
	var start_idx := player_bullets.size()
	_spawn_projectile_salvo(center, Vector2.RIGHT, child_def, 1.0, 0.0, false, false, {}, Vector2.RIGHT, 1)
	if skip_uid >= 0:
		for k in range(start_idx, player_bullets.size()):
			(player_bullets[k].hit_ids as Dictionary)[skip_uid] = true


func _resolve_bullet_hit(b: Dictionary, e: Dictionary) -> void:
	var pm: Dictionary = compiled.get("passive_mechanics", {})
	var dmg := float(b.damage)
	var is_crit := rng.randf() < float(b.crit_chance)
	if is_crit:
		dmg *= float(b.crit_mult)
	if bool(e.exposed):
		dmg *= float(b.get("vs_exposed_mul", 1.0)) * (1.0 + float(pm.get("exposed_bonus", 0.0)))
	else:
		dmg *= float(pm.get("dark_ambush_mul", 1.0))
	var exec_r := float(b.get("execute_ratio", 0.0))
	if exec_r > 0.0:
		var missing := 1.0 - clampf(float(e.hp) / maxf(float(e.max_hp), 1.0), 0.0, 1.0)
		dmg *= (1.0 + missing * exec_r)

	# Shield guard frontal check (broken when exposed!)
	if str(e.ai_pattern) == "shield_guard" and not bool(e.exposed):
		var hit_from_front := ((b.pos as Vector2) - (e.pos as Vector2)).normalized().dot(e.facing as Vector2) > 0.35
		if hit_from_front:
			dmg *= 0.30

	var killed := _damage_enemy(e, dmg, b.dir as Vector2, is_crit)

	var total_lifesteal := float(b.lifesteal) + (float(pm.get("aberration_lifesteal", 0.0)) if aberration.tier() >= 1 else 0.0)
	if total_lifesteal > 0.0:
		hp = minf(hp + dmg * total_lifesteal, float(max_hp_val))
	if int(b.shred) > 0:
		e["armor"] = maxf(float(e.armor) - float(b.shred), 0.0)
	if float(b.slow) > 0.0:
		e["slow_ratio"] = maxf(float(e.slow_ratio), float(b.slow))
		e["slow_timer"] = 2.0
	if float(b.get("freeze_dur", 0.0)) > 0.0:
		e["freeze_timer"] = maxf(float(e.get("freeze_timer", 0.0)), float(b.freeze_dur))
	if float(b.dot_dps) > 0.0:
		e["dot_dps"] = float(e.dot_dps) + float(b.dot_dps) * 0.5
		e["dot_timer"] = 3.0
	if int(b.corrupt) > 0:
		e["corrupt_stacks"] = int(e.corrupt_stacks) + int(b.corrupt)
		if int(e.corrupt_stacks) >= 12 and float(e.corrupt_cd) <= 0.0:
			e["corrupt_stacks"] = 0
			e["corrupt_cd"] = 1.4
			var f_scale := 1.0 + float(maxi((flow.floor if flow != null else 1) - 1, 0)) * 0.35
			var c_bonus := 1.0 + float(pm.get("corrupt_burst_bonus", 0.0)) * 0.50
			_damage_enemy(e, 34.0 * f_scale * c_bonus * aberration.damage_mul(), Vector2.ZERO, true)
	if float(b.aoe) > 0.0:
		var aoer := float(b.aoe)
		slash_arcs.append({"pos": b.pos, "angle": 0.0, "arc": TAU, "radius": aoer, "color": b.color, "timer": 0.16, "max_timer": 0.16})
		for other in enemies:
			if int(other.uid) != int(e.uid) and (other.pos as Vector2).distance_to(b.pos as Vector2) <= aoer:
				_damage_enemy(other, dmg * 0.50, Vector2.ZERO, false)

	var on_hit_p: Dictionary = b.get("on_hit_spawn", {})
	if not on_hit_p.is_empty():
		_spawn_projectile_salvo(e.pos as Vector2, b.dir as Vector2, on_hit_p, 0.75, aberration.wobble_deg(), false, false, {}, b.dir as Vector2, 1)
	if is_crit:
		var on_crit_p: Dictionary = b.get("on_crit_spawn", {})
		if not on_crit_p.is_empty():
			_spawn_projectile_salvo(e.pos as Vector2, b.dir as Vector2, on_crit_p, 0.85, aberration.wobble_deg(), false, false, {}, b.dir as Vector2, 1)
		var cl_cnt := int(pm.get("crit_lightning", 0))
		if cl_cnt > 0:
			_trigger_passive_lightning(e.pos as Vector2, cl_cnt, maxf(dmg * 0.45, 10.0), int(e.uid))
		var cv_amt := float(pm.get("crit_vent", 0.0))
		if cv_amt > 0.0:
			aberration.vent(cv_amt)
		var cf_dur := float(pm.get("crit_freeze", 0.0))
		if cf_dur > 0.0:
			e["freeze_timer"] = maxf(float(e.get("freeze_timer", 0.0)), cf_dur)
		var ca_amt := int(pm.get("crit_grant_armor", 0))
		if ca_amt > 0:
			armor = minf(armor + float(ca_amt), 60.0)
		var cs_amt := float(pm.get("crit_shred_armor", 0.0))
		if cs_amt > 0.0:
			e["armor"] = maxf(float(e.armor) - cs_amt, 0.0)
	var sp_hit := int(b.get("split_on_hit", 0))
	if sp_hit > 0 and int(b.get("split_depth", 0)) == 0:
		_spawn_split_ring(e.pos as Vector2, b, sp_hit, int(e.uid))
	var ch_cnt := int(b.get("chain_lightning", 0))
	if ch_cnt > 0 and int(b.get("split_depth", 0)) == 0:
		_trigger_passive_lightning(e.pos as Vector2, ch_cnt, dmg * 0.65, int(e.uid))
	if bool(b.get("poison_pool", false)):
		spawn_poison_pool(e.pos as Vector2, 46.0 * clampf(float(b.get("size_mul", 1.0)), 0.7, 1.8), maxi(int(round(dmg * 0.22)), 4), false, true, "poison")
	if bool(b.get("fire_pool", false)):
		spawn_poison_pool(e.pos as Vector2, 50.0 * clampf(float(b.get("size_mul", 1.0)), 0.7, 1.8), maxi(int(round(dmg * 0.28)), 5), false, true, "fire")
	var on_hit_s: Dictionary = b.get("on_hit_summon", {})
	if not on_hit_s.is_empty():
		_spawn_summon_from_def(on_hit_s, e.pos as Vector2)
	if killed:
		var coins_bonus := int(b.get("coins_on_kill", 0)) + int(pm.get("on_kill_coins", 0))
		if coins_bonus > 0:
			room_coins_earned += coins_bonus
		var kb_cnt := int(b.get("kill_burst", 0))
		if kb_cnt > 0:
			_spawn_split_ring(e.pos as Vector2, b, kb_cnt, int(e.uid))
		var ok_exp := float(pm.get("on_kill_explode_dmg", 0.0))
		var ok_exp_ch := float(pm.get("on_kill_explode_chance", 1.0))
		if ok_exp > 0.0 and rng.randf() <= ok_exp_ch:
			slash_arcs.append({"pos": e.pos, "angle": 0.0, "arc": TAU, "radius": 84.0, "color": Color("ff7875"), "timer": 0.20, "max_timer": 0.20})
			for other in enemies:
				if int(other.uid) != int(e.uid) and (other.pos as Vector2).distance_to(e.pos as Vector2) <= 84.0:
					_damage_enemy(other, ok_exp * aberration.damage_mul(), ((other.pos as Vector2) - (e.pos as Vector2)).normalized(), false)
		var ok_orb := float(pm.get("on_kill_blood_orb_chance", 0.0))
		if ok_orb > 0.0 and rng.randf() < ok_orb:
			pickups.append({"kind": "blood_orb", "pos": e.pos as Vector2, "amount": 5, "life": 20.0})
		var ok_haste := float(pm.get("on_kill_haste_dur", 0.0))
		if ok_haste > 0.0:
			haste_timer = maxf(haste_timer, ok_haste)
		var on_kill_p: Dictionary = b.get("on_kill_spawn", {})
		if not on_kill_p.is_empty():
			_spawn_projectile_salvo(e.pos as Vector2, aim_dir, on_kill_p, 0.85, 0.0, false, false, {}, aim_dir)
		var on_kill_s: Dictionary = b.get("on_kill_summon", {})
		if not on_kill_s.is_empty():
			_spawn_summon_from_def(on_kill_s, e.pos as Vector2)


func _trigger_passive_lightning(origin: Vector2, ch_cnt: int, strike_dmg: float, skip_uid := -1) -> void:
	var visited := {}
	if skip_uid >= 0:
		visited[skip_uid] = true
	var cur_p := origin
	for _step in ch_cnt:
		var best_e := {}
		var best_d := 240.0
		for cand in enemies:
			if float(cand.hp) <= 0.0 or visited.has(int(cand.uid)):
				continue
			var dist_c := cur_p.distance_to(cand.pos as Vector2)
			if dist_c < best_d:
				best_d = dist_c
				best_e = cand
		if best_e.is_empty():
			break
		visited[int(best_e.uid)] = true
		var target_p := best_e.pos as Vector2
		lightning_arcs.append({
			"from": cur_p,
			"to": target_p,
			"color": Color("9ce8ff"),
			"timer": 0.16,
			"max_timer": 0.16,
		})
		_damage_enemy(best_e, strike_dmg, (target_p - cur_p).normalized(), false)
		cur_p = target_p


func _damage_enemy(e: Dictionary, amount: float, knock_dir: Vector2, is_crit: bool, show_pop := true) -> bool:
	if float(e.hp) <= 0.0:
		return false
	var mult := 1.15 if bool(e.exposed) else 0.70
	if aberration.fallen_god or room_cleared:
		mult = 1.0
	var final_dmg := maxf(amount * mult, 1.0)
	if float(e.armor) > 0.0:
		var soaked := minf(float(e.armor) * 0.4, final_dmg * 0.45)
		final_dmg = maxf(final_dmg - soaked, 1.0)
		e["armor"] = maxf(float(e.armor) - 1.0, 0.0)
	e["hp"] = float(e.hp) - final_dmg
	e["flash_timer"] = 0.10
	if knock_dir.length_squared() > 0.01 and not bool(e.is_boss):
		e["pos"] = _resolve_circle_pillars(_clamp_to_floor((e.pos as Vector2) + knock_dir * 6.0, float(e.radius)), float(e.radius))
	if show_pop:
		_add_float_text(e.pos as Vector2 + Vector2(rng.randf_range(-10, 10), -26), "%d%s" % [int(round(final_dmg)), "!" if is_crit else ""], Color("ff9c42") if is_crit else (Color("ffe79e") if bool(e.exposed) else Color("c8c0b4")))
	if is_crit:
		screen_shake = maxf(screen_shake, 3.5)
		hitstop_timer = maxf(hitstop_timer, 0.016)
	return float(e.hp) <= 0.0


func _cleanup_dead_enemies() -> void:
	for i in range(enemies.size() - 1, -1, -1):
		var e: Dictionary = enemies[i]
		if float(e.hp) > 0.0:
			continue
		var epos := e.pos as Vector2
		if str(e.ai_pattern) == "death_split" and not bool(e.death_split_done):
			e["death_split_done"] = true
			if flow != null:
				var base := flow.db.enemy("enemy_mold_guest")
				for _s in 2:
					var sp_unit := _spawn_enemy_unit(base, epos + Vector2(rng.randf_range(-20, 20), rng.randf_range(-20, 20)), true)
					sp_unit["death_split_done"] = true

		# Kill rewards & aberration vent
		aberration.vent(4.5 + float(compiled.get("vent_on_kill", 0.0)))
		if int(compiled.get("aberrant_kill_heal", 0)) > 0 and aberration.tier() >= 2:
			hp = minf(hp + float(int(compiled.aberrant_kill_heal)), float(max_hp_val))
		var is_ab_unit := bool(e.is_aberration) or bool(e.mutated_live)
		if is_ab_unit:
			mutated_kills += 1
			room_scrap_earned += int(compiled.get("aberrant_kill_tithe_scrap", 0))
		var coin_drop := (9 if is_ab_unit else 4) + (int(compiled.get("aberrant_kill_tithe_coins", 0)) if is_ab_unit else 0)
		pickups.append({
			"kind": "coin",
			"pos": epos + Vector2(rng.randf_range(-10, 10), rng.randf_range(-10, 10)),
			"amount": coin_drop,
			"life": 30.0,
		})
		if rng.randf() < (0.28 if is_ab_unit else 0.16):
			pickups.append({
				"kind": "blood_orb",
				"pos": epos + Vector2(rng.randf_range(-14, 14), rng.randf_range(-14, 14)),
				"amount": 8,
				"life": 30.0,
			})
		_spawn_particles(epos, Color("d475ff") if is_ab_unit else Color("ff7875"), 7)

		var sp_node = enemy_sprites.get(int(e.uid))
		if sp_node != null and is_instance_valid(sp_node):
			(sp_node as Node).queue_free()
		enemy_sprites.erase(int(e.uid))
		enemies.remove_at(i)

	if enemies.is_empty() and pending_spawns.is_empty():
		if sandbox_mode:
			_show_toast("靶群已清空，点底部【刷新测试怪群】可继续试射！", Color("68cc7d"))
		elif current_wave < total_waves:
			_spawn_next_wave()
		else:
			_on_all_waves_cleared()


func _step_enemy_bullets(dt: float) -> void:
	for i in range(enemy_bullets.size() - 1, -1, -1):
		var b: Dictionary = enemy_bullets[i]
		b["life"] = float(b.life) - dt
		if float(b.life) <= 0.0:
			enemy_bullets.remove_at(i)
			continue
		if bool(b.homing) and float(b.homing_timer) > 0.0:
			b["homing_timer"] = float(b.homing_timer) - dt
			var want := (player_pos - (b.pos as Vector2)).normalized()
			var vel := (b.vel as Vector2).normalized()
			var max_turn := 1.8 * dt
			vel = vel.rotated(clampf(vel.angle_to(want), -max_turn, max_turn))
			b["vel"] = vel * float(b.speed)

		var next_pos := (b.pos as Vector2) + (b.vel as Vector2) * dt
		if not FLOOR_RECT.has_point(next_pos):
			enemy_bullets.remove_at(i)
			continue
		var hit_pillar := false
		for rect in pillars:
			if (rect as Rect2).has_point(next_pos):
				hit_pillar = true
				break
		if hit_pillar:
			enemy_bullets.remove_at(i)
			continue

		b["pos"] = next_pos
		# Check summon bodyblock (except when tier >= 1 wander_aggro pushes them away!)
		var blocked_by_summon := false
		for s in summons:
			if (s.pos as Vector2).distance_to(next_pos) <= float(s.radius) + float(b.radius):
				s["hp"] = float(s.hp) - float(int(b.dmg))
				blocked_by_summon = true
				break
		if blocked_by_summon:
			enemy_bullets.remove_at(i)
			continue

		if next_pos.distance_to(player_pos) <= 13.0 + float(b.radius):
			_damage_player(int(b.dmg))
			enemy_bullets.remove_at(i)


func _step_poison_pools(dt: float) -> void:
	for i in range(poison_pools.size() - 1, -1, -1):
		var pool: Dictionary = poison_pools[i]
		pool["timer"] = float(pool.timer) - dt
		if float(pool.timer) <= 0.0:
			poison_pools.remove_at(i)
			continue
		pool["tick_cd"] = float(pool.tick_cd) - dt
		if float(pool.tick_cd) <= 0.0:
			pool["tick_cd"] = 0.55
			var pr := float(pool.radius)
			var ppos := pool.pos as Vector2
			var is_friendly := bool(pool.get("friendly", false))
			if not is_friendly and ppos.distance_to(player_pos) <= pr + 8.0:
				_damage_player(int(pool.dmg))
			if is_friendly or bool(pool.get("hurt_all", false)):
				for e in enemies:
					if (e.pos as Vector2).distance_to(ppos) <= pr + float(e.radius):
						_damage_enemy(e, float(int(pool.dmg)) * 1.4, Vector2.ZERO, false)


func _step_fx(dt: float) -> void:
	for i in range(player_lasers.size() - 1, -1, -1):
		var pl: Dictionary = player_lasers[i]
		pl["timer"] = float(pl.timer) - dt
		if float(pl.timer) <= 0.0:
			player_lasers.remove_at(i)
	for i in range(lightning_arcs.size() - 1, -1, -1):
		var la: Dictionary = lightning_arcs[i]
		la["timer"] = float(la.timer) - dt
		if float(la.timer) <= 0.0:
			lightning_arcs.remove_at(i)
	for i in range(slash_arcs.size() - 1, -1, -1):
		var sa: Dictionary = slash_arcs[i]
		sa["timer"] = float(sa.timer) - dt
		if float(sa.timer) <= 0.0:
			slash_arcs.remove_at(i)
	for i in range(float_texts.size() - 1, -1, -1):
		var ft: Dictionary = float_texts[i]
		ft["timer"] = float(ft.timer) - dt
		ft["pos"] = (ft.pos as Vector2) + Vector2(0.0, -24.0 * dt)
		if float(ft.timer) <= 0.0:
			float_texts.remove_at(i)
	for i in range(particles.size() - 1, -1, -1):
		var p: Dictionary = particles[i]
		p["timer"] = float(p.timer) - dt
		p["pos"] = (p.pos as Vector2) + (p.vel as Vector2) * dt
		p["vel"] = (p.vel as Vector2) * (1.0 - minf(dt * 5.0, 0.5))
		if float(p.timer) <= 0.0:
			particles.remove_at(i)
	for i in range(dash_afterimages.size() - 1, -1, -1):
		var da: Dictionary = dash_afterimages[i]
		da["timer"] = float(da.timer) - dt
		if float(da.timer) <= 0.0:
			dash_afterimages.remove_at(i)
	for i in range(muzzle_flashes.size() - 1, -1, -1):
		var mf: Dictionary = muzzle_flashes[i]
		mf["timer"] = float(mf.timer) - dt
		if float(mf.timer) <= 0.0:
			muzzle_flashes.remove_at(i)
	for i in range(laser_beams.size() - 1, -1, -1):
		var lb: Dictionary = laser_beams[i]
		lb["timer"] = float(lb.timer) - dt
		if float(lb.timer) <= 0.0:
			laser_beams.remove_at(i)


func _step_pickups(dt: float, magnet_all: bool) -> void:
	for i in range(pickups.size() - 1, -1, -1):
		var pk: Dictionary = pickups[i]
		pk["life"] = float(pk.life) - dt
		if float(pk.life) <= 0.0:
			pickups.remove_at(i)
			continue
		var ppos := pk.pos as Vector2
		var d := ppos.distance_to(player_pos)
		if magnet_all or d <= 125.0:
			var pull_spd := 460.0 if magnet_all else 320.0
			ppos = ppos.move_toward(player_pos, pull_spd * dt)
			pk["pos"] = ppos
		if ppos.distance_to(player_pos) <= 20.0:
			var kind := str(pk.kind)
			if kind == "coin":
				var amt := int(pk.amount)
				room_coins_earned += amt
				_add_float_text(player_pos + Vector2(0, -24), "+%d 币" % amt, Color("ffd369"))
			elif kind == "blood_orb":
				var heal_v := int(pk.amount)
				hp = minf(hp + float(heal_v), float(max_hp_val))
				_add_float_text(player_pos + Vector2(0, -28), "+%d 血" % heal_v, Color("68cc7d"))
			if not headless_mode:
				Kit.play_sfx("click")
			pickups.remove_at(i)


func _damage_crate(ci: int, dmg: float) -> void:
	if ci < 0 or ci >= crates.size():
		return
	var cr: Dictionary = crates[ci]
	cr["hp"] = float(cr.hp) - dmg
	_spawn_particles(cr.pos as Vector2, Color("b08968"), 4)
	if float(cr.hp) <= 0.0:
		var cpos := cr.pos as Vector2
		_spawn_particles(cpos, Color("d9a066"), 8)
		var pm_c: Dictionary = compiled.get("passive_mechanics", {})
		var c_bonus := float(pm_c.get("crate_bonus", 0.0))
		if rng.randf() < minf(0.65 + c_bonus * 0.35, 0.95):
			var is_heal := rng.randf() < (0.30 + c_bonus * 0.20)
			pickups.append({
				"kind": "blood_orb" if is_heal else "coin",
				"pos": cpos,
				"amount": (10 if c_bonus > 0.0 else 8) if is_heal else (10 if c_bonus > 0.0 else 6),
				"life": 30.0,
			})
		crates.remove_at(ci)


func _spawn_particles(pos: Vector2, col: Color, count: int) -> void:
	if headless_mode:
		return
	for _k in count:
		var ang := rng.randf_range(0.0, TAU)
		var spd := rng.randf_range(55.0, 175.0)
		particles.append({
			"pos": pos,
			"vel": Vector2.RIGHT.rotated(ang) * spd,
			"color": col,
			"size": rng.randf_range(2.5, 5.0),
			"timer": 0.35,
			"max_timer": 0.35,
		})


func _damage_player(amount: int) -> void:
	if invuln_timer > 0.0 or battle_over or room_cleared:
		return
	var pm: Dictionary = compiled.get("passive_mechanics", {})
	if aegis_shield_active:
		aegis_shield_active = false
		aegis_cd_timer = maxf(float(pm.get("aegis_shield_cd", 14.0)), 6.0)
		invuln_timer = 0.55
		slash_arcs.append({"pos": player_pos, "angle": 0.0, "arc": TAU, "radius": 44.0, "color": Color("7cc4ff"), "timer": 0.20, "max_timer": 0.20})
		_add_float_text(player_pos + Vector2(0, -32), "护佑抵消!", Color("7cc4ff"))
		return
	invuln_timer = 0.36
	var raw := float(maxi(amount, 1))
	if aberration.berserk_active:
		raw *= 0.50
	var blocked := minf(armor, raw)
	armor -= blocked
	var real_dmg := raw - blocked
	hp = maxf(hp - real_dmg, 0.0)
	if sandbox_mode and hp < 1.0:
		hp = float(max_hp_val)
	screen_shake = maxf(screen_shake, 6.0)
	if not headless_mode:
		Kit.play_sfx("hurt")
	_add_float_text(player_pos + Vector2(0, -32), "-%d" % int(round(real_dmg)) if real_dmg >= 1.0 else "格挡!", Color("ff7875"))
	# Hurt triggers (spell slots + passive retributions)
	if real_dmg >= 1.0:
		for ht in compiled.get("hurt_triggers", []):
			var vent_h := float(ht.get("vent_aberration", 0.0))
			if vent_h > 0.0:
				aberration.vent(vent_h)
			var hsp: Dictionary = ht.get("spawn_spell", {})
			if not hsp.is_empty():
				_spawn_projectile_salvo(player_pos, aim_dir, hsp, aberration.damage_mul(), 0.0, false, false, {}, aim_dir, 1)
		var slow_d := float(pm.get("on_hurt_time_slow", 0.0))
		if slow_d > 0.0 and hurt_slow_cd <= 0.0:
			hurt_slow_timer = maxf(hurt_slow_timer, slow_d)
			hurt_slow_cd = 6.0
		var nova_d := float(pm.get("on_hurt_nova_dmg", 0.0))
		if nova_d > 0.0 and hurt_nova_cd <= 0.0:
			hurt_nova_cd = 4.5
			slash_arcs.append({"pos": player_pos, "angle": 0.0, "arc": TAU, "radius": 135.0, "color": Color("ff7875"), "timer": 0.24, "max_timer": 0.24})
			for e in enemies:
				if (e.pos as Vector2).distance_to(player_pos) <= 140.0:
					_damage_enemy(e, nova_d * aberration.damage_mul(), ((e.pos as Vector2) - player_pos).normalized(), false)
	if hp <= 0.0:
		_trigger_defeat("调查员倒在了深廊。")


func _handle_aberration_events(ev: Dictionary) -> void:
	if bool(ev.get("mutate_one", false)):
		for e in enemies:
			if not bool(e.is_boss) and not bool(e.is_elite) and not bool(e.mutated_live):
				EnemyAI.mutate_live(e)
				_show_toast("畸变涌动：敌怪发生异变！", Color("d475ff"))
				if not headless_mode:
					Kit.play_sfx("mutate")
				break
	if bool(ev.get("mutate_all", false)):
		var mutated_any := false
		for e in enemies:
			if not bool(e.is_boss) and not bool(e.is_elite) and not bool(e.mutated_live):
				EnemyAI.mutate_live(e)
				mutated_any = true
		if mutated_any:
			_show_toast("深度畸变：全图残余普通敌怪异化！", Color("ff4f5e"))
			if not headless_mode:
				Kit.play_sfx("mutate")
	if bool(ev.get("entered_berserk", false)):
		var devoured := summons.size()
		summons.clear()
		devoured_bonus_mul = 1.0 + float(devoured) * 0.12
		_show_toast("100% 彻底畸变！5秒内清空房间否则即死！", Color("ff3b4e"))
		if not headless_mode:
			Kit.play_sfx("corrupt")
	if bool(ev.get("died", false)):
		if sandbox_mode:
			aberration.dead = false
			aberration.overdrive_count = 0
			aberration.sanity_eyes = 3
			aberration.berserk_active = true
			aberration.berserk_timer = 5.0
			_show_toast("靶场保护：已模拟满100%畸变第3次触顶（正式战将即死）", Color("ff4f5e"))
		else:
			_trigger_defeat(aberration.death_reason)


func _on_all_waves_cleared() -> void:
	if room_cleared or battle_over:
		return
	room_cleared = true
	player_bullets.clear()
	enemy_bullets.clear()
	laser_beams.clear()
	player_lasers.clear()
	lightning_arcs.clear()
	poison_pools.clear()
	muzzle_flashes.clear()
	slash_arcs.clear()
	pending_spawns.clear()
	screen_shake = 0.0
	hitstop_timer = 0.0
	if world_root != null:
		world_root.position = Vector2.ZERO
	var clear_res := aberration.on_room_clear()
	if bool(clear_res.get("survived_overdrive", false)):
		var pen := int(round(float(clear_res.get("penalty_added", 0.10)) * 100.0))
		overdrive_survived_msg = "绝境清图！碎裂 1 枚理智眼瞳（剩余 %d 枚 · 生命上限 -%d%%）" % [int(clear_res.eyes_left), pen]
	if flow != null:
		max_hp_val = flow.effective_max_hp(aberration.max_hp_penalty_ratio)
		var rc_heal := int(compiled.get("passive_mechanics", {}).get("room_clear_heal", 0))
		if rc_heal > 0:
			hp = minf(hp + float(rc_heal), float(max_hp_val))
		hp = minf(hp, float(max_hp_val))
		if not sandbox_mode and not _room_rewards_applied:
			_collect_all_pickups_now()
			_room_rewards_applied = true
			flow.apply_action_battle_result(build_report(true))
		_setup_in_room_chest_and_doors()
	if not headless_mode:
		Kit.play_sfx("victory")
		if canvas_mod != null:
			canvas_mod.color = Color.WHITE
		_refresh_clear_banner()
		if clear_banner != null:
			clear_banner.visible = not sandbox_mode


func _collect_all_pickups_now() -> void:
	for pk in pickups:
		if str(pk.kind) == "coin":
			room_coins_earned += int(pk.amount)
		elif str(pk.kind) == "blood_orb":
			hp = minf(hp + float(int(pk.amount)), float(max_hp_val))
	pickups.clear()


func _setup_in_room_chest_and_doors() -> void:
	if flow == null or sandbox_mode:
		chest_state = "none"
		room_doors.clear()
		return
	chest_pos = Vector2(640.0, 385.0)
	if flow.phase in ["reward_link", "reward_passive", "reward_weapon"]:
		chest_state = "closed"
	else:
		chest_state = "none"
	var raw_doors := flow.prepare_room_clear_doors()
	room_doors.clear()
	var count := raw_doors.size()
	for i in count:
		var d: Dictionary = (raw_doors[i] as Dictionary).duplicate(true)
		var cy := 380.0 if count == 1 else (275.0 if i == 0 else 485.0)
		var pos := Vector2(FLOOR_RECT.end.x - 34.0, cy)
		d["pos"] = pos
		d["rect"] = Rect2(pos - Vector2(32.0, 50.0), Vector2(64.0, 100.0))
		room_doors.append(d)
	_door_unlock_grace = 0.45


func _open_room_chest() -> void:
	if not room_cleared or flow == null or chest_state != "closed":
		return
	Kit.play_sfx("reward")
	_refresh_reward_modal()
	if reward_modal != null:
		reward_modal.visible = true


func _try_enter_door(door: Dictionary) -> void:
	if not room_cleared or emit_sent or sandbox_mode:
		return
	if chest_state == "closed":
		_show_toast("请先靠近或点击开启房间中央的战利品箱！", Color("f2d08b"))
		return
	chosen_door = door.duplicate(true)
	_complete_room_and_advance()


func force_clear_room_for_shot() -> void:
	for uid in enemy_sprites.keys():
		var sp = enemy_sprites[uid]
		if sp != null and is_instance_valid(sp):
			(sp as Node).queue_free()
	enemy_sprites.clear()
	enemies.clear()
	pending_spawns.clear()
	_on_all_waves_cleared()
	_sync_visuals()


func open_tab_loadout() -> void:
	if not show_loadout_drawer:
		_toggle_loadout_drawer()


func _trigger_defeat(reason: String) -> void:
	if battle_over:
		return
	battle_over = true
	battle_won = false
	finish_delay = 0.75
	_show_toast(reason, Color("ff4f5e"))
	if not headless_mode:
		Kit.play_sfx("defeat")


func _complete_room_and_advance() -> void:
	if not room_cleared or emit_sent:
		return
	_collect_all_pickups_now()
	battle_over = true
	battle_won = true
	_emit_finish_if_ready()


func build_report(force_win := false) -> Dictionary:
	return {
		"win": true if force_win else battle_won,
		"player_hp": int(round(hp)),
		"sanity_eyes": aberration.sanity_eyes,
		"overdrive_count": aberration.overdrive_count,
		"max_hp_penalty_ratio": aberration.max_hp_penalty_ratio,
		"coins_earned": room_coins_earned,
		"scrap_earned": room_scrap_earned,
		"mutated_kills": mutated_kills,
		"fallen_god": aberration.fallen_god,
		"overdrive_note": overdrive_survived_msg,
		"rewards_applied": _room_rewards_applied,
		"chosen_door": chosen_door,
	}


func _emit_finish_if_ready() -> void:
	if emit_sent:
		return
	emit_sent = true
	finished.emit(build_report())


func _nearest_enemy(pos: Vector2) -> Dictionary:
	var best := {}
	var best_d := 1e9
	for e in enemies:
		if float(e.hp) <= 0.0:
			continue
		var d := pos.distance_to(e.pos as Vector2)
		if d < best_d:
			best_d = d
			best = e
	return best


func _clamp_to_floor(p: Vector2, pad: float) -> Vector2:
	return Vector2(
		clampf(p.x, FLOOR_RECT.position.x + pad, FLOOR_RECT.end.x - pad),
		clampf(p.y, FLOOR_RECT.position.y + pad, FLOOR_RECT.end.y - pad)
	)


func _resolve_circle_pillars(p: Vector2, radius: float) -> Vector2:
	var out := p
	for rect in pillars:
		var r := (rect as Rect2).grow(radius)
		if r.has_point(out):
			var dl := absf(out.x - r.position.x)
			var dr := absf(r.end.x - out.x)
			var dt := absf(out.y - r.position.y)
			var db := absf(r.end.y - out.y)
			var m := minf(minf(dl, dr), minf(dt, db))
			if m == dl:
				out.x = r.position.x - 0.5
			elif m == dr:
				out.x = r.end.x + 0.5
			elif m == dt:
				out.y = r.position.y - 0.5
			else:
				out.y = r.end.y + 0.5
	return out


func _add_float_text(pos: Vector2, txt: String, color: Color) -> void:
	if headless_mode:
		return
	var stagger := float(float_texts.size() % 4)
	float_texts.append({
		"pos": pos + Vector2(rng.randf_range(-10.0, 10.0), -14.0 * stagger),
		"text": txt,
		"color": color,
		"timer": 0.65,
	})


func _show_toast(txt: String, color: Color) -> void:
	if status_toast == null:
		return
	status_toast.text = txt
	status_toast.add_theme_color_override("font_color", color)
	status_toast.visible = true
	toast_timer = 2.6


# ==============================================================================
# VISUAL TREE & LIGHT CONE / DUAL-FACE RENDERING
# ==============================================================================
func _build_visual_tree() -> void:
	viewport_container = SubViewportContainer.new()
	viewport_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	viewport_container.stretch = true
	viewport_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(viewport_container)

	world_vp = SubViewport.new()
	world_vp.size = Vector2i(int(ARENA_W), int(ARENA_H))
	world_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	world_vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	viewport_container.add_child(world_vp)

	world_root = Node2D.new()
	world_vp.add_child(world_root)

	floor_sprite = Sprite2D.new()
	floor_sprite.centered = false
	var fnum := flow.floor if flow != null else 1
	var bg_path := "res://assets/backgrounds/room_battle_01.png"
	if fnum == 2:
		bg_path = "res://assets/backgrounds/room_battle_floor2.png"
	elif fnum >= 3:
		bg_path = "res://assets/backgrounds/room_battle_floor3.png"
	var bg_tex := _load_tex(bg_path)
	if bg_tex != null:
		floor_sprite.texture = bg_tex
		var ts := bg_tex.get_size()
		floor_sprite.scale = Vector2(ARENA_W / maxf(ts.x, 1.0), ARENA_H / maxf(ts.y, 1.0))
	floor_sprite.modulate = Color(0.82, 0.84, 0.90, 1.0)
	world_root.add_child(floor_sprite)

	canvas_mod = CanvasModulate.new()
	canvas_mod.color = Color.WHITE if aberration.fallen_god else Color("282d3e")
	world_root.add_child(canvas_mod)

	halo_light = PointLight2D.new()
	halo_light.texture = _halo_tex
	halo_light.color = Color("ffe6b0")
	halo_light.energy = 1.15
	halo_light.texture_scale = 2.1
	world_root.add_child(halo_light)

	front_light = PointLight2D.new()
	front_light.texture = _cone_tex
	front_light.color = Color("fff0c4")
	front_light.energy = 1.55
	world_root.add_child(front_light)

	back_light = PointLight2D.new()
	back_light.texture = _cone_tex
	back_light.color = Color("b7dcff")
	back_light.energy = 1.45
	back_light.visible = bool(compiled.get("is_dual_face", false))
	world_root.add_child(back_light)

	mirror_sprite = Sprite2D.new()
	mirror_sprite.texture = _load_tex("res://assets/sprites/investigator_idle.png")
	mirror_sprite.scale = Vector2(-1.45, 1.45)
	mirror_sprite.modulate = Color(0.62, 0.82, 1.0, 0.72)
	mirror_sprite.visible = bool(compiled.get("is_dual_face", false))
	mirror_sprite.z_index = 18
	world_root.add_child(mirror_sprite)

	player_sprite = Sprite2D.new()
	player_sprite.texture = _load_tex("res://assets/sprites/investigator_idle.png")
	player_sprite.scale = Vector2(1.5, 1.5)
	player_sprite.z_index = 20
	world_root.add_child(player_sprite)

	for e in enemies:
		_create_enemy_sprite(e)

	fx_layer = ArenaFxLayer.new(self)
	world_root.add_child(fx_layer)

	moth_lights.clear()
	for _li in 10:
		var ml := PointLight2D.new()
		ml.texture = _halo_tex
		ml.energy = 1.25
		ml.visible = false
		world_root.add_child(ml)
		moth_lights.append(ml)


func _create_enemy_sprite(e: Dictionary) -> void:
	if world_root == null:
		return
	var uid := int(e.uid)
	var sp := Sprite2D.new()
	var tex := _load_tex("res://assets/sprites/%s.png" % str(e.sprite))
	if tex != null:
		sp.texture = tex
	var sc := float(e.get("sprite_scale", 1.0)) * 1.45
	sp.scale = Vector2(sc, sc)
	sp.z_index = 19
	world_root.add_child(sp)
	enemy_sprites[uid] = sp


func _sync_visuals() -> void:
	if world_root == null:
		return
	if screen_shake > 0.1:
		world_root.position = Vector2(rng.randf_range(-screen_shake, screen_shake), rng.randf_range(-screen_shake, screen_shake))
	else:
		world_root.position = Vector2.ZERO

	var is_dual := bool(compiled.get("is_dual_face", false)) and not aberration.berserk_active and not aberration.fallen_god
	var spec := _front_cone_spec()
	var cone_scale := float(spec.range) / 256.0

	if front_light != null:
		front_light.position = player_pos
		front_light.rotation = aim_dir.angle()
		front_light.texture_scale = cone_scale
		front_light.visible = not aberration.fallen_god and not room_cleared
	if back_light != null:
		back_light.position = player_pos
		back_light.rotation = aim_dir.angle() + PI
		back_light.texture_scale = cone_scale
		back_light.visible = is_dual and not room_cleared
	if halo_light != null:
		halo_light.position = player_pos

	if player_sprite != null:
		var p_bob := sin(sim_elapsed * 14.0) * 2.4 if player_vel.length_squared() > 100.0 else 0.0
		player_sprite.position = player_pos + Vector2(0.0, p_bob)
		player_sprite.flip_h = aim_dir.x < 0.0
		if aberration.berserk_active or aberration.fallen_god:
			player_sprite.modulate = Color("ff4f78")
			player_sprite.scale = Vector2(1.75, 1.75)
		elif invuln_timer > 0.0:
			player_sprite.modulate = Color(1.0, 1.0, 1.0, 0.52)
			player_sprite.scale = Vector2(1.5, 1.5)
		else:
			player_sprite.modulate = Color.WHITE
			player_sprite.scale = Vector2(1.5, 1.5)

	if mirror_sprite != null:
		mirror_sprite.visible = is_dual
		if is_dual:
			mirror_sprite.position = player_pos - aim_dir * 16.0
			mirror_sprite.flip_h = aim_dir.x >= 0.0

	# Bind dynamic PointLight2D pool to glowing summons & glowing projectiles
	var light_idx := 0
	if not aberration.fallen_god and not room_cleared:
		for s in summons:
			if light_idx >= moth_lights.size():
				break
			if bool(s.get("glow", false)):
				var ml := moth_lights[light_idx] as PointLight2D
				ml.position = s.pos as Vector2
				ml.color = s.color as Color
				ml.texture_scale = clampf(float(s.get("light_radius", 95.0)) / 52.0, 1.0, 3.2)
				ml.energy = 1.30
				ml.visible = true
				light_idx += 1
		for pb in player_bullets:
			if light_idx >= moth_lights.size():
				break
			if bool(pb.get("glow", false)):
				var ml2 := moth_lights[light_idx] as PointLight2D
				ml2.position = pb.pos as Vector2
				ml2.color = pb.color as Color
				ml2.texture_scale = clampf(float(pb.get("light_radius", 68.0)) / 52.0, 0.85, 2.2)
				ml2.energy = 1.05
				ml2.visible = true
				light_idx += 1
	while light_idx < moth_lights.size():
		(moth_lights[light_idx] as PointLight2D).visible = false
		light_idx += 1

	for e in enemies:
		var uid := int(e.uid)
		var sp = enemy_sprites.get(uid)
		if sp == null or not is_instance_valid(sp):
			continue
		var node := sp as Sprite2D
		var e_bob := sin(sim_elapsed * 11.0 + float(uid)) * 2.0 if (e.vel as Vector2).length_squared() > 60.0 else 0.0
		node.position = (e.pos as Vector2) + Vector2(0.0, e_bob)
		var sc := float(e.get("sprite_scale", 1.0)) * 1.45
		node.scale = Vector2(sc, sc)
		node.flip_h = (e.facing as Vector2).x > 0.0
		if float(e.flash_timer) > 0.0:
			node.modulate = Color(2.2, 2.2, 2.2, 1.0)
		elif float(e.get("freeze_timer", 0.0)) > 0.0:
			node.modulate = Color("88e0ff")
		elif str(e.ai_pattern) == "dark_stalker" and not bool(e.exposed):
			node.modulate = Color(0.55, 0.55, 0.72, 0.30)
		elif bool(e.mutated_live) or bool(e.is_aberration):
			node.modulate = Color("d88cff") if bool(e.exposed) else Color("8a55aa")
		else:
			node.modulate = Color.WHITE if bool(e.exposed) else Color(0.75, 0.78, 0.85, 0.85)

	if fx_layer != null:
		fx_layer.queue_redraw()
	_update_hud()


func _draw_world_fx(c: CanvasItem) -> void:
	var fnt := Kit.font()
	# Arena playable border + Stone pillars + Destructible crates
	c.draw_rect(FLOOR_RECT, Color(0.32, 0.36, 0.48, 0.45), false, 2.0)
	for rect in pillars:
		var r := rect as Rect2
		c.draw_rect(r, Color("1f2330"))
		c.draw_rect(r, Color("5a627a"), false, 2.0)
	for cr in crates:
		var cpos := cr.pos as Vector2
		var crect := Rect2(cpos - Vector2(16, 16), Vector2(32, 32))
		c.draw_rect(crect, Color("61442c"))
		c.draw_rect(crect, Color("b08968"), false, 2.0)
		c.draw_line(crect.position, crect.end, Color("8a6646"), 1.6)
		c.draw_line(Vector2(crect.end.x, crect.position.y), Vector2(crect.position.x, crect.end.y), Color("8a6646"), 1.6)

	# Ground pickups (magnetic coins & blood orbs)
	for pk in pickups:
		var ppos := pk.pos as Vector2
		if str(pk.kind) == "coin":
			c.draw_circle(ppos, 6.5, Color(1.0, 0.85, 0.35, 0.25))
			c.draw_circle(ppos, 4.2, Color("ffd369"))
			c.draw_arc(ppos, 4.2, 0.0, TAU, 12, Color("fff4bd"), 1.2)
		else:
			c.draw_circle(ppos, 7.0, Color(1.0, 0.25, 0.35, 0.28))
			c.draw_circle(ppos, 5.0, Color("ff4f5e"))
			c.draw_circle(ppos + Vector2(-1.5, -1.5), 1.6, Color("ffd0d6"))

	# In-room post-clear Loot Chest & Walkable Route Doors
	if room_cleared and not sandbox_mode:
		if chest_state != "none":
			var is_closed := chest_state == "closed"
			var ch_rect := Rect2(chest_pos - Vector2(22, 16), Vector2(44, 32))
			if is_closed:
				var pulse_r := 30.0 + sin(sim_elapsed * 4.5) * 4.0
				c.draw_circle(chest_pos, pulse_r, Color(0.95, 0.82, 0.42, 0.16))
				c.draw_rect(ch_rect, Color("6e4b28"))
				c.draw_rect(Rect2(chest_pos - Vector2(22, 16), Vector2(44, 11)), Color("8a6136"))
				c.draw_rect(ch_rect, Color("f2d08b"), false, 2.2)
				c.draw_rect(Rect2(chest_pos - Vector2(4, -5), Vector2(8, 10)), Color("ffe79e"))
				c.draw_string(fnt, chest_pos + Vector2(-86, -26), "战利品箱 (E/点击开启)", HORIZONTAL_ALIGNMENT_CENTER, 172, 14, Color("ffe79e"))
			else:
				c.draw_rect(ch_rect, Color("382a1e"))
				c.draw_rect(ch_rect, Color("7d6f5d"), false, 1.5)
				c.draw_string(fnt, chest_pos + Vector2(-42, -22), "已开启", HORIZONTAL_ALIGNMENT_CENTER, 84, 12, Color("9e9588"))

		for d in room_doors:
			var dpos := d.get("pos", Vector2.ZERO) as Vector2
			var drect := d.get("rect", Rect2()) as Rect2
			var dcol := Color(str(d.get("color", "f2d08b")))
			var unlocked := chest_state != "closed"
			var fill_col := dcol.lerp(Color("12151f"), 0.58 if unlocked else 0.80)
			var edge_col := dcol.lightened(0.15) if unlocked else dcol.lerp(Color("6c7592"), 0.45)
			if unlocked:
				c.draw_circle(dpos, 52.0, Color(dcol.r, dcol.g, dcol.b, 0.18))
			c.draw_rect(drect, fill_col)
			c.draw_rect(drect, edge_col, false, 2.8 if unlocked else 1.8)
			c.draw_rect(drect.grow(-8.0), Color(dcol.r, dcol.g, dcol.b, 0.35 if unlocked else 0.14))
			var lbl_txt := str(d.get("label", "下一间"))
			var sub_txt := str(d.get("sub", "")) if unlocked else "开宝箱后解锁"
			# High-contrast label plate beside the door
			var plate_rect := Rect2(dpos + Vector2(-148, -24), Vector2(108, 48))
			c.draw_rect(plate_rect, Color(0.05, 0.07, 0.12, 0.88))
			c.draw_rect(plate_rect, edge_col, false, 1.4)
			c.draw_string(fnt, dpos + Vector2(-144, -4), lbl_txt, HORIZONTAL_ALIGNMENT_CENTER, 100, 15, edge_col.lightened(0.40))
			c.draw_string(fnt, dpos + Vector2(-144, 15), sub_txt, HORIZONTAL_ALIGNMENT_CENTER, 100, 12, Color("f6efe2") if unlocked else Color("e6c98a"))
			c.draw_string(fnt, dpos + Vector2(-18, 6), "→", HORIZONTAL_ALIGNMENT_CENTER, 36, 22, edge_col.lightened(0.4))

	# Dash afterimages
	for da in dash_afterimages:
		var du := clampf(float(da.timer) / maxf(float(da.max_timer), 0.01), 0.0, 1.0)
		c.draw_circle(da.pos as Vector2, 14.0, Color(0.62, 0.84, 1.0, 0.28 * du))

	# Light cone geometric arcs (always readable boundary!)
	if not aberration.fallen_god and not room_cleared:
		var spec := _front_cone_spec()
		_draw_cone_wedge(c, player_pos, aim_dir, float(spec.angle_deg), float(spec.range), Color(1.0, 0.92, 0.65, 0.07), Color(1.0, 0.92, 0.65, 0.22))
		if bool(compiled.get("is_dual_face", false)) and not aberration.berserk_active:
			_draw_cone_wedge(c, player_pos, -aim_dir, float(spec.angle_deg), float(spec.range), Color(0.65, 0.85, 1.0, 0.07), Color(0.65, 0.85, 1.0, 0.22))

	# Ground poison / fire pools
	for pool in poison_pools:
		var ppos := pool.pos as Vector2
		var pr := float(pool.radius)
		var pk := str(pool.get("pool_kind", "poison"))
		var col := Color(0.68, 0.28, 0.82, 0.32) if bool(pool.get("hurt_all", false)) else (Color(0.95, 0.48, 0.18, 0.36) if pk == "fire" else Color(0.38, 0.82, 0.42, 0.32))
		c.draw_circle(ppos, pr, col)
		c.draw_arc(ppos, pr, 0.0, TAU, 28, col.lightened(0.35), 2.0)

	# Dash timed bombs
	for db in dash_bombs:
		var dbp := db.pos as Vector2
		c.draw_circle(dbp, 11.0, Color("ff7875"))
		c.draw_arc(dbp, float(db.radius) * 0.4, 0.0, TAU, 16, Color("ffd369"), 1.5)

	# Aegis protective ring around player
	if aegis_shield_active and not room_cleared:
		c.draw_arc(player_pos, 24.0, 0.0, TAU, 24, Color("7cc4ff"), 2.0)

	# Pending wave/minion 1.2s red warning circles
	for ps in pending_spawns:
		var ppos := ps.pos as Vector2
		var pulse := 26.0 + sin(float(ps.timer) * 14.0) * 5.0
		c.draw_arc(ppos, pulse, 0.0, TAU, 24, Color("ff4f5e"), 2.5)

	# Enemy telegraphs, HP bars, shield arcs & glowing dark eyes
	for e in enemies:
		var ep := e.pos as Vector2
		var er := float(e.radius)
		if float(e.windup_timer) > 0.0:
			var kind := str(e.windup_kind)
			if kind == "lunge" or kind == "charge" or kind == "laser":
				var line_w := 5.0 if kind == "laser" else 3.0
				var line_c := Color(1.0, 0.20, 0.45, 0.92) if kind == "laser" else Color(1.0, 0.25, 0.28, 0.85)
				c.draw_line(e.teleg_from as Vector2, e.teleg_to as Vector2, line_c, line_w)
			elif float(e.teleg_circle_radius) > 0.0:
				c.draw_arc(e.teleg_to as Vector2, float(e.teleg_circle_radius), 0.0, TAU, 24, Color("ff5c6c"), 2.2)

		if str(e.ai_pattern) == "shield_guard" and not bool(e.exposed):
			var fa := (e.facing as Vector2).angle()
			c.draw_arc(ep, er + 7.0, fa - 0.95, fa + 0.95, 14, Color("7cc4ff"), 3.2)

		if bool(e.exposed):
			c.draw_arc(ep, er + 3.0, 0.0, TAU, 22, Color(1.0, 0.86, 0.38, 0.72), 1.8)
		else:
			# Glowing eyes in shadow so enemies remain trackable
			c.draw_circle(ep + Vector2(-4, -8), 2.3, Color("ff5566"))
			c.draw_circle(ep + Vector2(4, -8), 2.3, Color("ff5566"))

		# Compact HP bar above enemy
		var bw := 38.0 if not bool(e.is_boss) else 56.0
		var ratio := clampf(float(e.hp) / maxf(float(e.max_hp), 1.0), 0.0, 1.0)
		var bpos := ep + Vector2(-bw * 0.5, -er - 14.0)
		c.draw_rect(Rect2(bpos, Vector2(bw, 5.0)), Color(0.08, 0.08, 0.12, 0.88))
		c.draw_rect(Rect2(bpos, Vector2(bw * ratio, 5.0)), Color("ff5566") if not bool(e.mutated_live) else Color("d475ff"))

	# Summons (5 distinct procedural silhouettes)
	for s in summons:
		_draw_summon_shape(c, s)

	# Player bullets with Magicraft style visuals (orbit / black_hole / blade / lasers / lightning)
	for b in player_bullets:
		var bp := b.pos as Vector2
		var bdir := (b.dir as Vector2).normalized()
		var col := b.color as Color
		var rad := float(b.radius)
		var bstyle := str(b.get("style", "bullet"))
		var pull_r := float(b.get("pull_radius", 0.0))
		if bool(b.get("orbit", false)):
			c.draw_arc(player_pos, float(b.get("orbit_radius", 78.0)), 0.0, TAU, 32, Color(col.r, col.g, col.b, 0.14), 1.2)
		if bool(b.get("is_orbit_anchor", false)):
			c.draw_circle(bp, rad * 1.45, Color(col.r, col.g, col.b, 0.32))
			c.draw_arc(bp, rad * 1.6, 0.0, TAU, 18, Color("ffe79e"), 1.8)
		if bool(b.get("mine_armed", false)):
			c.draw_arc(bp, rad * 2.2, 0.0, TAU, 16, Color("ff7875"), 1.6)
		if pull_r > 0.0 or bstyle == "black_hole":
			var hole_r := maxf(pull_r, rad * 2.4)
			c.draw_circle(bp, hole_r, Color(0.32, 0.12, 0.52, 0.16))
			c.draw_arc(bp, hole_r, 0.0, TAU, 24, Color("c384ff"), 1.6)
			c.draw_circle(bp, rad, Color("140a24"))
			c.draw_arc(bp, rad, 0.0, TAU, 16, col.lightened(0.35), 2.0)
		elif bstyle == "blade" or bool(b.get("boomerang", false)):
			var rot := sim_elapsed * 18.0
			for k in 2:
				var d := Vector2.RIGHT.rotated(rot + float(k) * PI * 0.5) * (rad * 1.35)
				c.draw_line(bp - d, bp + d, col.lightened(0.25), 2.8)
			c.draw_circle(bp, rad * 0.45, Color.WHITE)
		else:
			c.draw_line(bp - bdir * (rad * 2.0), bp, Color(col.r, col.g, col.b, 0.42), rad * 0.9)
			if bool(b.glow):
				c.draw_circle(bp, rad * 2.1, Color(col.r, col.g, col.b, 0.25))
			c.draw_circle(bp, rad, col)

	# Player lasers & Chain lightning arcs
	for pl in player_lasers:
		var plu := clampf(float(pl.timer) / maxf(float(pl.max_timer), 0.01), 0.0, 1.0)
		var pcol := pl.color as Color
		pcol.a = plu * 0.85
		var w := float(pl.get("width", 10.0)) * plu
		c.draw_line(pl.from as Vector2, pl.to as Vector2, pcol, w)
		c.draw_line(pl.from as Vector2, pl.to as Vector2, Color(1, 1, 1, plu), maxf(w * 0.35, 2.0))
	for la in lightning_arcs:
		var lau := clampf(float(la.timer) / maxf(float(la.max_timer), 0.01), 0.0, 1.0)
		var lcol := la.color as Color
		lcol.a = lau
		var p0 := la.from as Vector2
		var p1 := la.to as Vector2
		var mid := p0.lerp(p1, 0.5) + Vector2(-(p1.y - p0.y), p1.x - p0.x).normalized() * 14.0
		c.draw_line(p0, mid, lcol, 3.2 * lau)
		c.draw_line(mid, p1, lcol, 3.2 * lau)
		c.draw_line(p0, mid, Color(1, 1, 1, lau), 1.4 * lau)
		c.draw_line(mid, p1, Color(1, 1, 1, lau), 1.4 * lau)

	# Laser beams & Muzzle flashes & Impact particles
	for lb in laser_beams:
		var lu := clampf(float(lb.timer) / maxf(float(lb.max_timer), 0.01), 0.0, 1.0)
		var lcol := lb.color as Color
		lcol.a = lu
		c.draw_line(lb.from as Vector2, lb.to as Vector2, lcol, 10.0 * lu)
		c.draw_line(lb.from as Vector2, lb.to as Vector2, Color(1, 1, 1, lu), 3.5 * lu)
	for mf in muzzle_flashes:
		var mu := clampf(float(mf.timer) / maxf(float(mf.max_timer), 0.01), 0.0, 1.0)
		c.draw_circle(mf.pos as Vector2, 11.0 * mu, Color(1.0, 0.90, 0.55, 0.75 * mu))
	for pt in particles:
		var pu := clampf(float(pt.timer) / maxf(float(pt.max_timer), 0.01), 0.0, 1.0)
		var pcol := pt.color as Color
		pcol.a = pu
		c.draw_circle(pt.pos as Vector2, float(pt.size) * pu, pcol)

	# Enemy bullets (high contrast bright unshaded!)
	for b in enemy_bullets:
		var bp := b.pos as Vector2
		var col := b.color as Color
		c.draw_circle(bp, float(b.radius) + 2.0, col)
		c.draw_circle(bp, float(b.radius) * 0.52, Color.WHITE)

	# Slash & explosion arcs
	for sa in slash_arcs:
		var u := clampf(float(sa.timer) / maxf(float(sa.max_timer), 0.01), 0.0, 1.0)
		var col := sa.color as Color
		col.a = 0.72 * u
		var a0 := float(sa.angle) - float(sa.arc) * 0.5
		var a1 := float(sa.angle) + float(sa.arc) * 0.5
		c.draw_arc(sa.pos as Vector2, float(sa.radius), a0, a1, 24, col, 6.0 * u)

	# Aim reticle
	if not room_cleared:
		var ret := player_pos + aim_dir * 42.0
		c.draw_arc(ret, 7.0, 0.0, TAU, 14, Color("ffe79e"), 1.6)

	# Floating combat numbers
	for ft in float_texts:
		c.draw_string(fnt, ft.pos as Vector2, str(ft.text), HORIZONTAL_ALIGNMENT_CENTER, -1, 16, ft.color as Color)


func _draw_cone_wedge(c: CanvasItem, origin: Vector2, dir: Vector2, angle_deg: float, crange: float, fill: Color, border: Color) -> void:
	var half := deg_to_rad(angle_deg * 0.5)
	var base := dir.angle()
	var pts := PackedVector2Array([origin])
	var segs := 14
	for i in segs + 1:
		var a := base - half + (half * 2.0) * (float(i) / float(segs))
		pts.append(origin + Vector2.RIGHT.rotated(a) * crange)
	c.draw_colored_polygon(pts, fill)
	for i in range(1, pts.size()):
		if i > 1:
			c.draw_line(pts[i - 1], pts[i], border, 1.4)
	c.draw_line(origin, pts[1], border, 1.2)
	c.draw_line(origin, pts[-1], border, 1.2)


# ==============================================================================
# OUTER HUD (UNSHADED UI OVERLAY)
# ==============================================================================
func _build_hud() -> void:
	vignette_layer = AberrationVignette.new(self)
	vignette_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(vignette_layer)

	hud_root = Control.new()
	hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hud_root)

	# Top-left player, coins, 5-tier aberration & clickable live slot-chain strip
	var tl_panel := Kit.card(false, "")
	tl_panel.position = Vector2(12, 8)
	tl_panel.custom_minimum_size = Vector2(366, 0)
	tl_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tl_st := tl_panel.get_theme_stylebox("panel") as StyleBoxFlat
	if tl_st != null:
		tl_st.content_margin_top = 5
		tl_st.content_margin_bottom = 5
	var tl_col := Kit.column(3)
	tl_col.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var row1 := Kit.row(6)
	row1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_lbl = Kit.label_fit("生命 100/100", 13, Color("7dba8a"))
	armor_lbl = Kit.label_fit("甲 0", 13, Color("9cc4ff"))
	coins_lbl = Kit.label_fit("币 15", 13, Color("ffd369"))
	wave_lbl = Kit.label_fit("波 1/1", 12, Color("e6c98a"))
	row1.add_child(hp_lbl)
	row1.add_child(armor_lbl)
	row1.add_child(coins_lbl)
	row1.add_child(wave_lbl)
	tl_col.add_child(row1)

	hp_bar = ProgressBar.new()
	hp_bar.custom_minimum_size = Vector2(348, 11)
	hp_bar.show_percentage = false
	hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hp_bg := StyleBoxFlat.new()
	hp_bg.bg_color = Color("161a26")
	hp_bg.border_color = Color("3a4766")
	hp_bg.set_border_width_all(1)
	hp_bg.set_corner_radius_all(3)
	var hp_fill := StyleBoxFlat.new()
	hp_fill.bg_color = Color("52c478")
	hp_fill.set_corner_radius_all(3)
	hp_bar.add_theme_stylebox_override("background", hp_bg)
	hp_bar.add_theme_stylebox_override("fill", hp_fill)
	tl_col.add_child(hp_bar)

	var ab_row := Kit.row(8)
	ab_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ab_lbl = Kit.label_fit("畸变 0% · 清醒", 12, Color("f0e2c4"))
	ab_row.add_child(ab_lbl)
	eyes_row = Kit.row(4)
	eyes_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ab_row.add_child(eyes_row)
	tl_col.add_child(ab_row)

	var ab_wrap := Control.new()
	ab_wrap.custom_minimum_size = Vector2(348, 12)
	ab_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ab_bar = ProgressBar.new()
	ab_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	ab_bar.max_value = 100.0
	ab_bar.show_percentage = false
	ab_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ab_bg := StyleBoxFlat.new()
	ab_bg.bg_color = Color("151220")
	ab_bg.border_color = Color("4b3e68")
	ab_bg.set_border_width_all(1)
	ab_bg.set_corner_radius_all(3)
	ab_fill_style = StyleBoxFlat.new()
	ab_fill_style.bg_color = Color("7dba8a")
	ab_fill_style.set_corner_radius_all(3)
	ab_bar.add_theme_stylebox_override("background", ab_bg)
	ab_bar.add_theme_stylebox_override("fill", ab_fill_style)
	ab_wrap.add_child(ab_bar)
	for pct in [0.25, 0.50, 0.75]:
		var tick := ColorRect.new()
		tick.color = Color(0.95, 0.90, 0.80, 0.55)
		tick.position = Vector2(348.0 * float(pct) - 1.0, 1.0)
		tick.size = Vector2(2.0, 10.0)
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ab_wrap.add_child(tick)
	tl_col.add_child(ab_wrap)

	# Clickable live Apparatus + Slot strip (Magicraft-style always visible top-left)
	slot_strip_panel = PanelContainer.new()
	slot_strip_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	slot_strip_panel.tooltip_text = "点击或按 Tab 随时打开载匣与术式背包（战斗中亦可调节 / 按 Q 切换主副载匣）"
	var st_style := StyleBoxFlat.new()
	st_style.bg_color = Color(0.08, 0.10, 0.15, 0.92)
	st_style.border_color = Color("445275")
	st_style.set_border_width_all(1)
	st_style.set_corner_radius_all(4)
	st_style.set_content_margin_all(4)
	slot_strip_panel.add_theme_stylebox_override("panel", st_style)
	slot_strip_panel.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			if not sandbox_mode and not battle_over:
				_toggle_loadout_drawer()
	)
	slot_strip_row = Kit.row(4)
	slot_strip_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot_strip_panel.add_child(slot_strip_row)
	tl_col.add_child(slot_strip_panel)

	tl_panel.add_child(tl_col)
	hud_root.add_child(tl_panel)

	# Right-edge 2-column compact Passive Relic Rail (supports unlimited passives outside FLOOR_RECT)
	passive_rail = GridContainer.new()
	passive_rail.columns = 2
	passive_rail.add_theme_constant_override("h_separation", 4)
	passive_rail.add_theme_constant_override("v_separation", 4)
	passive_rail.position = Vector2(1196, 108)
	passive_rail.custom_minimum_size = Vector2(72, 0)
	passive_rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(passive_rail)

	# Top-center Boss bar & Berserk 5s Countdown
	boss_bar_wrap = Control.new()
	boss_bar_wrap.position = Vector2(410, 14)
	boss_bar_wrap.custom_minimum_size = Vector2(460, 44)
	boss_bar_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var b_col := Kit.column(3)
	b_col.set_anchors_preset(Control.PRESET_FULL_RECT)
	boss_lbl = Kit.label("", 15, Color("ff9c42"))
	boss_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_bar = ProgressBar.new()
	boss_bar.custom_minimum_size = Vector2(460, 14)
	boss_bar.show_percentage = false
	boss_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var boss_bg := StyleBoxFlat.new()
	boss_bg.bg_color = Color("181119")
	boss_bg.border_color = Color("7a3d46")
	boss_bg.set_border_width_all(1)
	boss_bg.set_corner_radius_all(4)
	var boss_fill := StyleBoxFlat.new()
	boss_fill.bg_color = Color("d9444e")
	boss_fill.set_corner_radius_all(4)
	boss_bar.add_theme_stylebox_override("background", boss_bg)
	boss_bar.add_theme_stylebox_override("fill", boss_fill)
	b_col.add_child(boss_lbl)
	b_col.add_child(boss_bar)
	boss_bar_wrap.add_child(b_col)
	hud_root.add_child(boss_bar_wrap)

	berserk_banner = Kit.label("", 22, Color("ff3b4e"))
	berserk_banner.position = Vector2(390, 56)
	berserk_banner.custom_minimum_size = Vector2(500, 32)
	berserk_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	berserk_banner.visible = false
	hud_root.add_child(berserk_banner)

	status_toast = Kit.label("", 18, Color("d475ff"))
	status_toast.position = Vector2(360, 114 if sandbox_mode else 78)
	status_toast.custom_minimum_size = Vector2(560, 28)
	status_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_toast.visible = false
	hud_root.add_child(status_toast)

	# Non-blocking top room-clear prompt banner
	clear_banner = Kit.card(true, "green")
	clear_banner.position = Vector2(396, 10)
	clear_banner.custom_minimum_size = Vector2(520, 44)
	clear_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clear_banner.visible = false
	clear_banner_lbl = Kit.label("", 14, Color("d8f3dc"))
	clear_banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clear_banner_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clear_banner.add_child(clear_banner_lbl)
	hud_root.add_child(clear_banner)

	# Bottom compact controls strip
	var bot_panel := Kit.card(false, "")
	bot_panel.position = Vector2(14, 654)
	bot_panel.custom_minimum_size = Vector2(1252, 50)
	bot_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_bar = Kit.label("", 14, Color("e8dfd0"))
	bottom_bar.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bot_panel.add_child(bottom_bar)
	hud_root.add_child(bot_panel)

	# In-room Chest Reward Modal (3-choose-1 / 2-choose-1)
	reward_modal = Kit.card(true, "orange")
	reward_modal.position = Vector2(160, 140)
	reward_modal.custom_minimum_size = Vector2(960, 440)
	reward_modal.visible = false
	add_child(reward_modal)

	# Anytime Magicraft Loadout Organizer (Tab)
	loadout_holder = Kit.card(true, "blue")
	loadout_holder.position = Vector2(90, 68)
	loadout_holder.custom_minimum_size = Vector2(1100, 574)
	loadout_holder.visible = false
	add_child(loadout_holder)

	pause_overlay = Kit.card(true, "purple")
	pause_overlay.position = Vector2(360, 150)
	pause_overlay.custom_minimum_size = Vector2(560, 380)
	pause_overlay.visible = false
	_build_pause_overlay()
	add_child(pause_overlay)

	if sandbox_mode:
		sandbox_bar = Kit.card(true, "orange")
		sandbox_bar.position = Vector2(390, 10)
		sandbox_bar.custom_minimum_size = Vector2(876, 86)
		_build_sandbox_bar()
		add_child(sandbox_bar)

	_rebuild_eyes_hud()


func _rebuild_eyes_hud() -> void:
	if eyes_row == null:
		return
	for ch in eyes_row.get_children():
		ch.free()
	if aberration.fallen_god:
		eyes_row.add_child(Kit.badge("虚无眼瞳", Color("b784ff")))
		return
	for idx in 3:
		var intact := idx < aberration.sanity_eyes
		var lbl := Label.new()
		lbl.text = "◎" if intact else "✕"
		lbl.add_theme_font_size_override("font_size", 15)
		lbl.add_theme_color_override("font_color", Color("f2d08b") if intact else Color("ff4f5e"))
		eyes_row.add_child(lbl)


func _update_hud() -> void:
	if hp_bar == null:
		return
	hp_bar.max_value = float(maxi(max_hp_val, 1))
	hp_bar.value = hp
	hp_lbl.text = "生命 %d/%d" % [int(ceil(hp)), max_hp_val]
	armor_lbl.text = "甲 %d" % int(round(armor))
	if coins_lbl != null:
		var live_coins := (flow.coins if flow != null else 0) + (0 if _room_rewards_applied else room_coins_earned)
		coins_lbl.text = "币 %d" % live_coins
	var st_txt := flow.stage_label() if flow != null else "深廊"
	wave_lbl.text = "%s · 波%d/%d · 敌%d" % [st_txt, current_wave, total_waves, enemies.size()]

	ab_bar.value = aberration.value
	var t_col := aberration.tier_color()
	if ab_fill_style != null:
		ab_fill_style.bg_color = t_col
	ab_lbl.text = "畸变 %d%% · %s" % [int(round(aberration.value)), aberration.tier_name()]
	ab_lbl.add_theme_color_override("font_color", t_col)
	_rebuild_eyes_hud()
	_rebuild_slot_strip()
	_rebuild_passive_rail()
	if room_cleared and clear_banner != null and clear_banner.visible:
		_refresh_clear_banner()

	# Boss bar
	var boss_unit := {}
	for e in enemies:
		if bool(e.is_boss):
			boss_unit = e
			break
	if not boss_unit.is_empty():
		boss_bar_wrap.visible = true
		boss_lbl.text = "%s（%d/%d）" % [str(boss_unit.name), int(ceil(float(boss_unit.hp))), int(boss_unit.max_hp)]
		boss_bar.max_value = float(boss_unit.max_hp)
		boss_bar.value = float(boss_unit.hp)
	else:
		boss_bar_wrap.visible = false

	if aberration.berserk_active and not aberration.fallen_god:
		berserk_banner.visible = true
		berserk_banner.text = "【彻底畸变】%0.1fs 内清图存活！（左键利爪横扫）" % aberration.berserk_timer
	else:
		berserk_banner.visible = false

	var wname := str(compiled.get("weapon_name", ""))
	var extra_hint := "WASD移动 · 左键施法 · Space翻滚 · Tab随时调链/背包"
	if flow != null and flow.carried_weapons.size() > 1:
		extra_hint += " · Q切载匣"
	if bool(compiled.get("auto_fire_in_cone", false)):
		extra_hint = "WASD移动 · 鼠标控灯（光锥内自动脉动 · 光外0伤） · Space翻滚 · Tab调链"
	elif bool(compiled.get("dual_resonance", false)):
		extra_hint = "双面镜像共鸣（+25%伤 +15%程 · 1.25×畸变） · Space翻滚 · Tab调链"
	if not bool(compiled.get("has_playable_spell", false)) and not aberration.fallen_god:
		extra_hint = "【警告】载匣内无攻击/召唤术式！请按 Tab 装入法术"
	bottom_bar.text = "[%s] %s\n%s" % [wname, extra_hint, "敌：红眼=暗处(-30%伤) · 金框=曝露(+15%伤) · 随时可按 Tab 打开背包与术式编排"]


func _rebuild_slot_strip() -> void:
	if slot_strip_row == null or flow == null:
		return
	var sig := "%s|%d|%d|%s|%s" % [
		flow.weapon_id,
		flow.active_weapon_index,
		flow.carried_weapons.size(),
		"|".join(flow.chain),
		"1" if aberration.fallen_god else "0",
	]
	if sig == _slot_strip_sig:
		return
	_slot_strip_sig = sig
	for ch in slot_strip_row.get_children():
		slot_strip_row.remove_child(ch)
		ch.queue_free()
	var w := flow.current_weapon()
	var w_icon := Kit.weapon_icon(w, 24)
	w_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot_strip_row.add_child(w_icon)
	if aberration.fallen_god:
		var flbl := Kit.label_fit("外神全异变(Tab查看)", 12, Color("ff7875"))
		flbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_strip_row.add_child(flbl)
		return
	var cap := flow.chain_slot_cap()
	var mid := cap / 2
	var is_dual := str(w.get("apparatus_type", "")) == "prism_box"
	for idx in cap:
		if is_dual and idx == mid:
			var sep := Kit.label_fit("镜", 12, Color("a8d8ff"))
			sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slot_strip_row.add_child(sep)
		var uid := str(flow.chain[idx]) if idx < flow.chain.size() else ""
		var sw: Control
		if uid != "":
			sw = Kit.link_swatch(flow.db.link(flow._link_id(uid)), 20)
		else:
			sw = Kit.empty_slot_swatch(20)
		sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_strip_row.add_child(sw)
	if flow.carried_weapons.size() > 1:
		var q_lbl := Kit.label_fit("Q", 12, Color("a8d8ff"))
		q_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_strip_row.add_child(q_lbl)


func _rebuild_passive_rail() -> void:
	if passive_rail == null or flow == null:
		return
	var sig := "|".join(flow.equipped_passives)
	if sig == _passive_rail_sig:
		return
	_passive_rail_sig = sig
	for ch in passive_rail.get_children():
		passive_rail.remove_child(ch)
		ch.queue_free()
	if flow.equipped_passives.is_empty():
		return
	var cap_lbl := Kit.label_fit("遗物(%d)" % flow.equipped_passives.size(), 11, Color("b7ad9e"))
	cap_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	passive_rail.add_child(cap_lbl)
	var spacer_lbl := Control.new()
	spacer_lbl.custom_minimum_size = Vector2(28, 12)
	spacer_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	passive_rail.add_child(spacer_lbl)
	for uid in flow.equipped_passives:
		var p_def := flow.db.passive(flow._passive_id(str(uid)))
		if p_def.is_empty():
			continue
		var sw := Kit.passive_swatch(p_def, 28)
		sw.mouse_filter = Control.MOUSE_FILTER_STOP
		sw.tooltip_text = Glossary.passive_tooltip(p_def)
		passive_rail.add_child(sw)


func _refresh_clear_banner() -> void:
	if clear_banner_lbl == null:
		return
	var summary := "走廊清空 · 铜币 +%d" % room_coins_earned
	if room_scrap_earned > 0:
		summary += " · 残屑 +%d" % room_scrap_earned
	if chest_state == "closed":
		summary += " · 请开启中央【战利品箱】"
	else:
		summary += " · 请走进右侧通道选择下一间房"
	clear_banner_lbl.text = summary


func _refresh_reward_modal() -> void:
	if reward_modal == null or flow == null:
		return
	for ch in reward_modal.get_children():
		reward_modal.remove_child(ch)
		ch.queue_free()

	var db := flow.db
	var col := Kit.column(10)
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var title := "战利品箱"
	var sub := ""
	var choices: Array = []
	var mode := flow.phase
	if mode == "reward_link":
		title = "战利品箱 · 选择 1 个槽内术式"
		sub = "装入对应载匣即可立即生效，或存入无限背包按 Tab 随时重构"
		choices = flow.link_choices
	elif mode == "reward_passive":
		title = "战利品箱 · 选择 1 件遗物被动"
		sub = "装备后显示在右侧常驻遗物栏，随时悬停查看效果"
		choices = flow.passive_choices
	elif mode == "reward_weapon":
		title = "发现新秘仪载匣 · 选择装备或跳过"
		sub = "若未满 2 把将收入副载匣（Q 切换）；自带初始低阶术式"
		choices = flow.weapon_choices

	var head := Kit.row(10)
	var t_col := Kit.column(2)
	t_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_col.add_child(Kit.label(title, 22, Color("f0e2c4")))
	t_col.add_child(Kit.label(sub, 14, Color("b7ad9e")))
	head.add_child(t_col)
	var defer_btn := Kit.button("稍后再选 (ESC)", 34)
	defer_btn.custom_minimum_size = Vector2(130, 34)
	defer_btn.pressed.connect(func(): reward_modal.visible = false)
	head.add_child(defer_btn)
	col.add_child(head)

	var cards_row := Kit.row(12)
	cards_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for item in choices:
		var it: Dictionary = item
		var iid := str(it.get("id", ""))
		var rarity := str(it.get("rarity", "white"))
		var card := Kit.card(false, rarity)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var c_col := Kit.column(6)

		var c_head := Kit.row(8)
		if mode == "reward_link":
			c_head.add_child(Kit.link_swatch(it, 42))
		elif mode == "reward_passive":
			c_head.add_child(Kit.passive_swatch(it, 42))
		else:
			c_head.add_child(Kit.weapon_icon(it, 48))

		var nm_col := Kit.column(2)
		nm_col.add_child(Kit.badge(Kit.rarity_name(rarity), Kit.rarity_color(rarity)))
		nm_col.add_child(Kit.label(str(it.get("name", "")), 17, Kit.rarity_color(rarity)))
		c_head.add_child(nm_col)
		c_col.add_child(c_head)

		if mode == "reward_link":
			var act := str(it.get("action_text", ""))
			var eff := str(it.get("effect_text", ""))
			c_col.add_child(Kit.label(act if act != "" else eff, 13, Color("f3ecdf")))
			if eff != "" and act != "":
				c_col.add_child(Kit.label(eff, 12, Color("9cc4ff")))
		elif mode == "reward_passive":
			c_col.add_child(Kit.label(str(it.get("effect_text", "")), 14, Color("f3ecdf")))
		else:
			c_col.add_child(Kit.label("%d 槽 · 伤 %d · 间隔 %s" % [int(it.get("link_slots", 4)), int(it.get("base_damage", 10)), Kit.seconds(float(it.get("attack_interval", 0.9)))], 13, Color("e6c98a")))
			c_col.add_child(Kit.label(str(it.get("trait_text", "")), 12, Color("9cc4ff")))

		c_col.add_child(Kit.label(str(it.get("flavor", "")), 12, Color("b7ad9e")))

		var pick_btn := Kit.button("选取", 36)
		pick_btn.pressed.connect(func():
			var ok := false
			if mode == "reward_link":
				ok = flow.pick_link(iid)
			elif mode == "reward_passive":
				ok = flow.pick_passive(iid)
			elif mode == "reward_weapon":
				ok = flow.pick_weapon_offer(iid)
			if ok:
				_on_modal_choice_done()
		)
		c_col.add_child(pick_btn)
		card.add_child(c_col)
		cards_row.add_child(card)
	col.add_child(cards_row)

	if mode == "reward_weapon":
		var skip_btn := Kit.button("跳过此载匣（改领 +15 旧铜币）", 36)
		skip_btn.pressed.connect(func():
			if flow.skip_weapon_offer():
				_on_modal_choice_done()
		)
		col.add_child(skip_btn)

	reward_modal.add_child(col)


func _on_modal_choice_done() -> void:
	_recompile_live_loadout()
	if flow.phase in ["reward_link", "reward_passive", "reward_weapon"]:
		_refresh_reward_modal()
		return
	reward_modal.visible = false
	chest_state = "opened"
	_door_unlock_grace = 0.35
	_refresh_clear_banner()
	_show_toast("战利品已收入！请走向右侧通道选择下一间房", Color("68cc7d"))


func _toggle_loadout_drawer() -> void:
	if flow == null or sandbox_mode:
		return
	show_loadout_drawer = not show_loadout_drawer
	loadout_holder.visible = show_loadout_drawer
	if hud_root != null:
		hud_root.visible = not show_loadout_drawer
	if show_loadout_drawer:
		for ch in loadout_holder.get_children():
			loadout_holder.remove_child(ch)
			ch.queue_free()
		var scroll := ScrollContainer.new()
		scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		var lp := LoadoutPanelScript.new()
		lp.setup(flow, true, true)
		lp.closed.connect(func():
			if show_loadout_drawer:
				_toggle_loadout_drawer()
		)
		lp.changed.connect(func():
			_recompile_live_loadout()
		)
		scroll.add_child(lp)
		loadout_holder.add_child(scroll)
	else:
		_recompile_live_loadout()


func _load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var res = load(path)
		if res is Texture2D:
			return res
	return null


func _make_cone_light_tex() -> Texture2D:
	var size_i := 256
	var img := Image.create(size_i, size_i, false, Image.FORMAT_RGBA8)
	var center := Vector2(float(size_i) * 0.5, float(size_i) * 0.5)
	var half_rad := deg_to_rad(32.0)
	var max_r := float(size_i) * 0.48
	for y in size_i:
		for x in size_i:
			var v := Vector2(float(x), float(y)) - center
			var r := v.length()
			if r <= 2.0:
				img.set_pixel(x, y, Color(1, 1, 1, 1))
				continue
			if r > max_r:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var ang := absf(Vector2.RIGHT.angle_to(v / r))
			if ang > half_rad:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var r_fade := pow(1.0 - r / max_r, 0.75)
			var a_fade := clampf(1.0 - pow(ang / half_rad, 1.6), 0.0, 1.0)
			var val := r_fade * a_fade
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, val))
	return ImageTexture.create_from_image(img)


func _make_circle_light_tex() -> Texture2D:
	var size_i := 128
	var img := Image.create(size_i, size_i, false, Image.FORMAT_RGBA8)
	var center := Vector2(float(size_i) * 0.5, float(size_i) * 0.5)
	var max_r := float(size_i) * 0.48
	for y in size_i:
		for x in size_i:
			var d := Vector2(float(x), float(y)).distance_to(center)
			var val := clampf(1.0 - d / max_r, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, val * val))
	return ImageTexture.create_from_image(img)


func _draw_summon_shape(c: CanvasItem, s: Dictionary) -> void:
	var sp := s.pos as Vector2
	var sc := s.color as Color
	var sid := str(s.get("summon_id", ""))
	if bool(s.glow):
		c.draw_circle(sp, float(s.light_radius) * 0.42, Color(sc.r, sc.g, sc.b, 0.12))
	if sid == "lantern_moth" or sid == "candle_homunculus":
		var flap := 4.0 * sin(sim_elapsed * 18.0 + float(s.uid))
		var lw := PackedVector2Array([sp, sp + Vector2(-14, -7 + flap), sp + Vector2(-11, 7 - flap)])
		var rw := PackedVector2Array([sp, sp + Vector2(14, -7 + flap), sp + Vector2(11, 7 - flap)])
		c.draw_colored_polygon(lw, sc.lightened(0.2))
		c.draw_colored_polygon(rw, sc.lightened(0.2))
		c.draw_circle(sp, 5.5, Color("fff6c4"))
	elif sid in ["abyss_tentacle", "hook_worm", "nameless_tendril"]:
		var base := sp + Vector2(0, 10)
		var sway := sin(sim_elapsed * 8.0 + float(s.uid)) * 8.0
		var mid := sp + Vector2(sway, 0)
		var tip := sp + Vector2(-sway * 0.8, -14)
		c.draw_line(base, mid, sc, 6.0)
		c.draw_line(mid, tip, sc.lightened(0.25), 3.8)
		c.draw_circle(tip, 3.0, Color("ff7875"))
	elif sid in ["prism_pylon", "silver_sentinel", "echo_wraith"]:
		var rot := sim_elapsed * 2.2 + float(s.uid)
		var pts := PackedVector2Array()
		for k in 4:
			pts.append(sp + Vector2.RIGHT.rotated(rot + float(k) * PI * 0.5) * 12.0)
		c.draw_colored_polygon(pts, sc)
		c.draw_polyline(pts + PackedVector2Array([pts[0]]), Color.WHITE, 1.5)
	elif sid in ["coffin_guard", "thorn_golem", "bell_colossus"]:
		var rect := Rect2(sp - Vector2(11, 12), Vector2(22, 24))
		c.draw_rect(rect, sc.darkened(0.2))
		c.draw_rect(rect, Color("e6dccb"), false, 2.0)
		c.draw_line(sp + Vector2(-6, 0), sp + Vector2(6, 0), Color.WHITE, 1.8)
		c.draw_line(sp + Vector2(0, -6), sp + Vector2(0, 6), Color.WHITE, 1.8)
	else:
		var tri := PackedVector2Array([sp + Vector2(11, 0), sp + Vector2(-9, -7), sp + Vector2(-9, 7)])
		c.draw_colored_polygon(tri, sc)
		c.draw_circle(sp + Vector2(4, -2), 1.8, Color("ff5566"))
	var hratio := clampf(float(s.hp) / maxf(float(s.max_hp), 1.0), 0.0, 1.0)
	c.draw_rect(Rect2(sp + Vector2(-12, -18), Vector2(24, 3)), Color(0.1, 0.1, 0.14, 0.85))
	c.draw_rect(Rect2(sp + Vector2(-12, -18), Vector2(24.0 * hratio, 3)), Color("68cc7d"))


func _toggle_pause_menu() -> void:
	paused_menu = not paused_menu
	if pause_overlay != null:
		pause_overlay.visible = paused_menu


func _build_pause_overlay() -> void:
	for ch in pause_overlay.get_children():
		ch.free()
	var col := Kit.column(10)
	col.add_child(Kit.label("调查暂停", 26, Color("f0e2c4")))
	col.add_child(Kit.label("WASD 移动 · 鼠标瞄准 · 左键施法（提灯自动脉动） · Space 无敌帧翻滚 · 战后 Tab 调配槽位", 14, Color("d9d0c2")))
	col.add_child(Kit.label("5 档畸变速查：0–24 清醒 | 25–49 躁动(+伤速/晃弹) | 50–74 变异(异变1怪/掉血) | 75–99 深度(余怪全异变) | 100% 5秒肉搏清图（第3次即死）", 13, Color("d475ff")))
	var row := Kit.row(10)
	var resume_btn := Kit.button("继续战斗 (ESC)", 40)
	resume_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	resume_btn.pressed.connect(_toggle_pause_menu)
	row.add_child(resume_btn)

	var ms := Kit.meta_node()
	if ms != null:
		var m_btn := Kit.button("切换静音", 40)
		m_btn.pressed.connect(func(): ms.toggle_mute())
		row.add_child(m_btn)

	var home_btn := Kit.button("放弃并撤回旧屋", 40)
	home_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	home_btn.pressed.connect(func(): retreat_home.emit())
	row.add_child(home_btn)
	col.add_child(row)
	pause_overlay.add_child(col)


func _build_sandbox_bar() -> void:
	for ch in sandbox_bar.get_children():
		ch.free()
	var col := Kit.column(5)
	var row1 := Kit.row(6)
	row1.add_child(Kit.badge("走廊试射靶场（不消耗存档）", Color("f2d08b")))
	for entry in [
		["旧左轮", "weapon_revolver_old"],
		["旧煤油提灯", "weapon_kerosene_lamp"],
		["手摇留声机", "weapon_brass_gramophone"],
		["活体标本箱", "weapon_living_specimen_box"],
		["双相棱镜盒", "weapon_biphase_prism"],
	]:
		var btn := Kit.button(str(entry[0]), 28)
		btn.pressed.connect(_sandbox_switch_apparatus.bind(str(entry[1])))
		row1.add_child(btn)
	var exit_btn := Kit.button("返回旧屋", 28)
	exit_btn.pressed.connect(func(): retreat_home.emit())
	row1.add_child(exit_btn)
	col.add_child(row1)

	var row2 := Kit.row(6)
	var b_ab25 := Kit.button("+25% 畸变", 28)
	b_ab25.pressed.connect(func(): _sandbox_set_ab(25.0, false))
	var b_ab100 := Kit.button("拉满100%测狂战", 28)
	b_ab100.pressed.connect(func(): _sandbox_set_ab(100.0, true))
	var b_ab0 := Kit.button("清零畸变", 28)
	b_ab0.pressed.connect(func(): _sandbox_set_ab(0.0, true))
	var b_valve := Kit.button("开关 铅封理智阀(99%)", 28)
	b_valve.pressed.connect(func(): _sandbox_toggle_relic("pas_lead_seal_valve"))
	var b_god := Kit.button("开关 外神之肉(堕落)", 28)
	b_god.pressed.connect(func(): _sandbox_toggle_relic("pas_outer_god_flesh"))
	var b_spawn := Kit.button("刷新测试怪群", 28)
	b_spawn.pressed.connect(_sandbox_respawn_targets)
	for b in [b_ab25, b_ab100, b_ab0, b_valve, b_god, b_spawn]:
		row2.add_child(b)
	col.add_child(row2)
	sandbox_bar.add_child(col)


func _sandbox_switch_apparatus(wid: String) -> void:
	if flow == null:
		return
	flow.phase = "prep"
	flow.equip_new_weapon(wid, true)
	flow.clear_chain()
	flow.owned_links.clear()
	var demo_links := ["link_mirror_shard", "link_burnt_page", "link_damp_detonator", "link_dark_tide_core"]
	if wid == "weapon_living_specimen_box":
		demo_links = ["link_amber_bell", "link_dark_tide_core", "link_burnt_page", "link_redirect_gear"]
	elif wid == "weapon_biphase_prism":
		demo_links = ["link_mirror_shard", "link_burnt_page", "link_chapel_clasp", "link_void_conduit", "link_dark_inkstone", "link_black_tape", "link_redirect_gear", "link_salt_needle"]
	elif wid == "weapon_brass_gramophone":
		demo_links = ["link_burnt_page", "link_redirect_gear", "link_salt_needle", "link_amber_bell"]
	for lid in demo_links:
		flow.equip_link(flow._add_link(lid))
	flow.phase = "battle"
	summons.clear()
	player_bullets.clear()
	compiled = SpellCompiler.compile(flow.current_weapon(), flow.chain_slot_defs(), flow.equipped_passive_defs(), flow.bonus_damage(), flow.db.fusions, aberration.fallen_god, flow.action_compile_context())
	_slot_strip_sig = ""
	_passive_rail_sig = ""
	_show_toast("靶场已切换为：%s" % str(flow.current_weapon().get("name", "")), Color("f2d08b"))
	_sync_visuals()


func _sandbox_set_ab(val: float, is_abs: bool) -> void:
	if is_abs:
		aberration.berserk_active = false
		aberration.value = clampf(val, 0.0, 99.0 if aberration.cap_locked_99 else 100.0)
		if aberration.value >= 100.0:
			var ev := aberration.add_aberration(1.0, true)
			_handle_aberration_events(ev)
			if aberration.overdrive_count == 0:
				aberration.overdrive_count = 1
				aberration.berserk_active = true
				aberration.berserk_timer = 5.0
				_handle_aberration_events({"entered_berserk": true})
	else:
		var ev2 := aberration.add_aberration(val, true)
		_handle_aberration_events(ev2)
	_sync_visuals()


func _sandbox_toggle_relic(pid: String) -> void:
	if flow == null:
		return
	flow.phase = "prep"
	var existing_uid := ""
	for uid in flow.equipped_passives:
		if flow._passive_id(uid) == pid:
			existing_uid = uid
			break
	if existing_uid != "":
		flow.toggle_passive(existing_uid)
		if pid == "pas_outer_god_flesh":
			flow.fallen_god_mode = false
			aberration.fallen_god = false
			aberration.berserk_active = false
			aberration.value = 0.0
			aberration.sanity_eyes = 3
		elif pid == "pas_lead_seal_valve":
			aberration.cap_locked_99 = false
	else:
		var new_uid := flow._add_passive(pid)
		flow.toggle_passive(new_uid)
		if pid == "pas_outer_god_flesh":
			flow.fallen_god_mode = true
			aberration.configure_from_run(0, 0, 0.0, false, true)
		elif pid == "pas_lead_seal_valve":
			aberration.cap_locked_99 = true
	flow.phase = "battle"
	if canvas_mod != null:
		canvas_mod.color = Color.WHITE if aberration.fallen_god else Color("282d3e")
	compiled = SpellCompiler.compile(flow.current_weapon(), flow.chain_slot_defs(), flow.equipped_passive_defs(), flow.bonus_damage(), flow.db.fusions, aberration.fallen_god, flow.action_compile_context())
	_slot_strip_sig = ""
	_passive_rail_sig = ""
	_sync_visuals()


func _sandbox_respawn_targets() -> void:
	if flow == null:
		return
	for uid in enemy_sprites.keys():
		var sp = enemy_sprites[uid]
		if sp != null and is_instance_valid(sp):
			(sp as Node).queue_free()
	enemy_sprites.clear()
	enemies.clear()
	enemy_bullets.clear()
	poison_pools.clear()
	aberration.reset_room_flags()
	room_cleared = false
	var target_ids := ["enemy_mold_guest", "enemy_hall_shadow", "enemy_pantry_thing", "enemy_side_aisle"]
	for idx in target_ids.size():
		var ed := flow.db.enemy(target_ids[idx])
		var pos := Vector2(rng.randf_range(640.0, 980.0), 180.0 + float(idx) * 115.0)
		_spawn_enemy_unit(ed, pos, false)
	_show_toast("已刷新 4 名测试目标（含护盾怪与暗影潜行怪）", Color("68cc7d"))
	_sync_visuals()
