class_name ArenaScreen
extends Control

const Kit = preload("res://scripts/ui/ui_kit.gd")
const LoadoutPanelScript = preload("res://scripts/ui/loadout_panel.gd")
const GlossaryScript = preload("res://scripts/ui/glossary.gd")
const SandboxBuilderScript = preload("res://scripts/ui/sandbox_builder_panel.gd")
const RichTooltipScript = preload("res://scripts/ui/rich_tooltip.gd")
const EnemyRendererScript = preload("res://scripts/action/enemy_renderer.gd")

signal finished(report: Dictionary)
signal retreat_home
signal save_and_retreat_home

const ARENA_W := 1280.0
const ARENA_H := 720.0
const FLOOR_RECT := Rect2(198.0, 154.0, 994.0, 486.0)
const MAX_PLAYER_BULLETS := 220
const MAX_BURST_QUEUE := 24
const BASE_PERSONAL_LIGHT_RADIUS := 125.0
const MAX_LIGHT_ZONES := 42
const MAX_LIGHT_SEGMENTS := 24

var flow: RunFlow
var compiled := {}
var aberration := AberrationState.new()
var rng := RandomNumberGenerator.new()

# Player live state
var player_pos := Vector2(256.0, 360.0)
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
var shake_scale := 1.0
var hurt_slow_timer := 0.0
var hurt_slow_cd := 0.0
var hurt_nova_cd := 0.0
var haste_timer := 0.0
var room_start_haste_timer := 0.0
var room_start_haste_mul := 1.0
var aegis_shield_active := false
var aegis_cd_timer := 0.0
var _last_proj_end_pos := Vector2.ZERO
var _has_last_proj_end := false
var blood_frenzy_stacks := 0
var _fanatic_echo_cd := 0.0
var _auto_pulse_cd := 0.0
var _rear_mirror_vis_timer := 0.0

# Combat room state
var pillars: Array = []
var crates: Array = []
var enemies: Array = []
var summons: Array = []
var player_bullets: Array = []
var enemy_bullets: Array = []
var laser_beams: Array = []
var player_lasers: Array = []
var light_zones: Array = []
var light_segments: Array = []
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
var _weapon_dock_sig := ""

# In-room chest & walkable route doors
var chest_state := "none" # "none" | "closed" | "opened"
var chest_pos := Vector2(695.0, 385.0)
var room_doors: Array = []
var chosen_door: Dictionary = {}

# Input simulation overrides (used both by real input and headless tests)
var sim_move_input := Vector2.ZERO
var sim_fire_held := false
var headless_mode := false
var show_loadout_drawer := false
var show_sandbox_builder := false
var _sandbox_dmg_events: Array = []
var _sandbox_total_dmg := 0.0
var _sandbox_peak_hit := 0.0
var _frame_proc_budget := 28
var _dash_perfect_done := false
var _weapon_switch_vent_cd := 0.0
var _last_sixth_vent_id := -1
var _passive_exposed_slow := 0.0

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
var ground_layer: Node2D
var actor_layer: Node2D
var fog_mask_rect: ColorRect
var fog_shader_mat: ShaderMaterial
var fx_layer: Node2D
var switch_vent_lbl: Label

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
var weapon_dock: VBoxContainer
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
var sandbox_builder_holder: PanelContainer
var pause_overlay: PanelContainer
var sandbox_bar: PanelContainer
var sandbox_dps_panel: PanelContainer
var sandbox_dps_lbl: Label
var vignette_layer: Control
var status_toast: Label
var toast_timer := 0.0
var _event_mouse_pos := Vector2(640.0, 360.0)
var _has_event_mouse := false

var _cone_tex: Texture2D
var _halo_tex: Texture2D


class DockSlotTile:
	extends PanelContainer

	var w_idx := -1
	var slot_idx := -1
	var uid := ""
	var item_def := {}
	var star := 1
	var locked := false
	var drop_cb := Callable()

	func _get_drag_data(_at_position: Vector2):
		if uid == "" or locked:
			return null
		var sw := Kit.link_swatch(item_def, 22)
		set_drag_preview(sw)
		return {
			"kind": "dock_slot",
			"w_idx": w_idx,
			"slot_idx": slot_idx,
			"uid": uid,
		}

	func _can_drop_data(_at_position: Vector2, data) -> bool:
		if locked or not (data is Dictionary):
			return false
		var k := str((data as Dictionary).get("kind", ""))
		return k == "dock_slot" or k == "bag_link"

	func _drop_data(_at_position: Vector2, data) -> void:
		if drop_cb.is_valid() and data is Dictionary:
			drop_cb.call(w_idx, slot_idx, data as Dictionary)

	func _make_custom_tooltip(for_text: String) -> Object:
		return RichTooltipScript.make_for_control(self, for_text)


class AberrationVignette:
	extends Control

	var owner_arena: ArenaScreen

	func _init(arena_ref: ArenaScreen) -> void:
		owner_arena = arena_ref
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if owner_arena == null or owner_arena.aberration == null:
			return
		var ab_val := owner_arena.aberration.value
		var t := owner_arena.aberration.tier()
		if t <= 0 and ab_val < 50.0:
			return
		var pulse := 0.72 + 0.28 * sin(float(Time.get_ticks_msec()) * 0.007)
		var col := Color("f2d08b")
		var alpha := 0.06
		var border := 16.0
		if owner_arena.aberration.fallen_god:
			col = Color("b784ff")
			alpha = 0.16 * pulse
			border = 24.0
		elif t >= 4 or ab_val >= 100.0:
			col = Color("ff2e48")
			alpha = 0.36 * pulse
			border = 44.0
		elif ab_val >= 75.0 or t == 3:
			col = Color("d9264e")
			alpha = 0.28 * pulse
			border = 38.0
		elif ab_val >= 50.0 or t == 2:
			col = Color("b5263f")
			alpha = 0.19 * pulse
			border = 28.0
		elif t == 1:
			col = Color("d8b464")
			alpha = 0.08 * pulse
			border = 16.0
		var w := size.x
		var h := size.y
		var c1 := Color(col.r, col.g, col.b, alpha)
		draw_rect(Rect2(0, 0, w, border), c1)
		draw_rect(Rect2(0, h - border, w, border), c1)
		draw_rect(Rect2(0, border, border, maxf(h - border * 2.0, 0.0)), c1)
		draw_rect(Rect2(w - border, border, border, maxf(h - border * 2.0, 0.0)), c1)
		draw_rect(Rect2(2, 2, w - 4, h - 4), Color(col.r, col.g, col.b, minf(alpha * 1.4, 0.65)), false, 3.0)


class ArenaGroundLayer:
	extends Node2D

	var owner_arena: ArenaScreen

	func _init(arena_ref: ArenaScreen) -> void:
		owner_arena = arena_ref
		z_index = 12

	func _draw() -> void:
		if owner_arena != null:
			owner_arena._draw_ground_fx(self)


class ArenaActorLayer:
	extends Node2D

	var owner_arena: ArenaScreen

	func _init(arena_ref: ArenaScreen) -> void:
		owner_arena = arena_ref
		z_index = 20

	func _draw() -> void:
		if owner_arena != null:
			owner_arena._draw_actors(self)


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
	if is_headless and run != null:
		rng.seed = int(run.rng.seed) + run.floor * 1009 + run.stage * 97


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	headless_mode = headless_mode or DisplayServer.get_name() == "headless"
	if not headless_mode:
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
	light_zones.clear()
	light_segments.clear()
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
	_weapon_dock_sig = ""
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

	var no_sum_pen := flow != null and flow.origin_id == "origin_arkham_escapee"
	var meta_vent_mul := float(flow.action_compile_context().get("meta_vent_mul", 1.0)) if flow != null else 1.0
	aberration.configure_from_run(
		flow.sanity_eyes if flow != null else 3,
		flow.overdrive_100_count if flow != null else 0,
		flow.max_hp_penalty_ratio if flow != null else 0.0,
		cap_99,
		is_fallen,
		meta_vent_mul,
		no_sum_pen
	)
	aberration.reset_room_flags()
	if flow != null and flow.next_combat_aberration_offset != 0.0:
		var ab_off := flow.next_combat_aberration_offset
		flow.next_combat_aberration_offset = 0.0
		if ab_off > 0.0:
			aberration.add(ab_off)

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
	_passive_exposed_slow = float(pm_init.get("exposed_slow_bonus", 0.0))
	_dash_perfect_done = false
	_weapon_switch_vent_cd = 0.0
	_last_sixth_vent_id = -1
	armor = float(int(compiled.get("on_fire_armor", 0))) + float(int(pm_init.get("room_start_shield", 0))) + (float(flow.floor_bell_armor_bonus) if flow != null else 0.0)
	aegis_shield_active = float(pm_init.get("aegis_shield_cd", 0.0)) > 0.0
	aegis_cd_timer = 0.0
	hurt_slow_timer = 0.0
	hurt_slow_cd = 0.0
	hurt_nova_cd = 0.0
	haste_timer = 0.0
	room_start_haste_timer = float(pm_init.get("room_start_haste_dur", 0.0))
	room_start_haste_mul = float(pm_init.get("room_start_haste_mul", 1.0))
	burst_queue.clear()
	dash_bombs.clear()
	_last_proj_end_pos = Vector2(560.0, 360.0)
	_has_last_proj_end = false
	blood_frenzy_stacks = 0
	_fanatic_echo_cd = 0.0
	_auto_pulse_cd = 0.0
	_rear_mirror_vis_timer = 0.0
	player_pos = Vector2(256.0, 360.0)
	aim_dir = Vector2.RIGHT

	_generate_pillars()
	_build_waves()
	_spawn_next_wave()


func _generate_pillars() -> void:
	pillars.clear()
	crates.clear()
	var count := 2 if (flow != null and flow.room_type == "boss") else 3
	var candidates := [
		Rect2(470, 190, 56, 56),
		Rect2(470, 460, 56, 56),
		Rect2(840, 190, 56, 56),
		Rect2(840, 460, 56, 56),
		Rect2(655, 330, 60, 60),
	]
	for i in mini(count, candidates.size()):
		var pick_idx := (i * 2 + (flow.stage if flow != null else 0)) % candidates.size()
		var rect: Rect2 = candidates[pick_idx]
		if not pillars.has(rect):
			pillars.append(rect)
	var crate_spots := [
		Vector2(375, 220),
		Vector2(565, 520),
		Vector2(785, 260),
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
	if flow.pending_event_ambush:
		var ambush_defs := _pick_aberration_defs(flow.floor, 2)
		var ambush_w: Array = []
		for ad in ambush_defs:
			ambush_w.append({"def": ad, "is_minion": false})
		if ambush_w.is_empty():
			ambush_w.append({"def": flow.current_enemy(), "is_minion": false})
		waves = [ambush_w]
		total_waves = 1
		current_wave = 0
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

	if flow.next_combat_extra_aberrations > 0 and not waves.is_empty():
		var extra_defs := _pick_aberration_defs(flow.floor, flow.next_combat_extra_aberrations)
		flow.next_combat_extra_aberrations = 0
		for xd in extra_defs:
			(waves[0] as Array).append({"def": xd, "is_minion": false})
	total_waves = waves.size()
	current_wave = 0


func _pick_aberration_defs(fnum: int, count: int) -> Array:
	var pool: Array = []
	if flow == null or flow.db == null:
		return pool
	for e in flow.db.enemy_list:
		var ed: Dictionary = e
		if not bool(ed.get("is_aberration", false)):
			continue
		var eid := str(ed.get("id", ""))
		if fnum == 1 and (eid.begins_with("enemy_mold") or eid.begins_with("enemy_hall") or eid.begins_with("enemy_pantry") or eid.begins_with("enemy_side_aisle") or eid.begins_with("enemy_floor1")):
			pool.append(ed)
		elif fnum == 2 and (eid.begins_with("enemy_tide") or eid.begins_with("enemy_backward") or eid.begins_with("enemy_multi") or eid.begins_with("enemy_salt")):
			pool.append(ed)
		elif fnum >= 3:
			pool.append(ed)
	if pool.is_empty():
		for e in flow.db.enemy_list:
			if bool((e as Dictionary).get("is_aberration", false)):
				pool.append(e)
	var out: Array = []
	if pool.is_empty():
		return out
	for _i in maxi(count, 0):
		out.append(pool[rng.randi_range(0, pool.size() - 1)])
	return out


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
	var px := lerpf(FLOOR_RECT.position.x + FLOOR_RECT.size.x * 0.42, FLOOR_RECT.end.x - 130.0, rng.randf())
	var py := lerpf(FLOOR_RECT.position.y + 40.0, FLOOR_RECT.end.y - 40.0, clampf(frac + rng.randf_range(-0.12, 0.12), 0.08, 0.92))
	var p := Vector2(px, py)
	for rect in pillars:
		if (rect as Rect2).grow(34.0).has_point(p):
			p.y = FLOOR_RECT.position.y + 60.0 if p.y > 360.0 else FLOOR_RECT.end.y - 60.0
	return p


func _spawn_enemy_unit(edef: Dictionary, pos: Vector2, is_minion := false) -> Dictionary:
	var u := EnemyAI.make_unit(edef, pos, flow.floor if flow != null else 1, is_minion, next_uid)
	next_uid += 1
	if flow != null and flow.floor_enemy_hp_mul > 1.0:
		u["max_hp"] = maxi(int(round(float(u.max_hp) * flow.floor_enemy_hp_mul)), 1)
		u["hp"] = int(u["max_hp"])
	var eid := str(u.get("id", ""))
	if eid == "boss_seated_below" or eid.begins_with("outer_god_"):
		u["has_phase_lock"] = true
		u["phase_66_done"] = false
		u["phase_33_done"] = false
		u["phase_invuln_timer"] = 0.0
		u["last_phase_mech"] = -1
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
	var windup := 0.0 if friendly else 0.40
	poison_pools.append({
		"pos": _clamp_to_floor(pos, radius * 0.5),
		"radius": radius,
		"dmg": dmg,
		"windup_timer": windup,
		"max_windup": maxf(windup, 0.01),
		"timer": 4.5 + windup,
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
	if paused_menu or show_loadout_drawer or show_sandbox_builder or modal_open:
		return

	if battle_over:
		if not emit_sent:
			finish_delay -= dt
			if finish_delay <= 0.0:
				_emit_finish_if_ready()
		return

	if room_cleared:
		_frame_proc_budget = 28
		screen_shake = 0.0
		hitstop_timer = 0.0
		aberration.tick(dt, false, true)
		canvas_mod.color = canvas_mod.color.lerp(Color.WHITE, minf(dt * 4.0, 1.0))
		_read_live_input()
		player_vel = sim_move_input * (238.0 * aberration.speed_mul())
		player_pos = _resolve_circle_pillars(_clamp_to_floor(player_pos + player_vel * dt, 16.0), 16.0)
		fire_cd = maxf(fire_cd - dt, 0.0)
		dash_cd = maxf(dash_cd - dt, 0.0)
		dash_timer = maxf(dash_timer - dt, 0.0)
		if dash_timer > 0.0:
			player_pos = _resolve_circle_pillars(_clamp_to_floor(player_pos + dash_dir * 520.0 * dt, 16.0), 16.0)
		var ui_open := paused_menu or show_loadout_drawer or (reward_modal != null and reward_modal.visible)
		if not ui_open and not sandbox_mode and sim_fire_held and fire_cd <= 0.0 and not _pointer_over_chest_or_door():
			_perform_attack(true)
		_step_player_bullets(dt)
		_step_summons(dt)
		_step_poison_pools(dt)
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
		if ke.keycode == KEY_TAB:
			get_viewport().set_input_as_handled()
			if reward_modal != null and reward_modal.visible:
				return
			if show_sandbox_builder:
				_toggle_sandbox_builder()
			_toggle_loadout_drawer()
			return
		elif ke.keycode == KEY_B and sandbox_mode:
			get_viewport().set_input_as_handled()
			if reward_modal != null and reward_modal.visible:
				return
			if show_loadout_drawer:
				_toggle_loadout_drawer()
			_toggle_sandbox_builder()
			return
		elif ke.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			if show_sandbox_builder:
				_toggle_sandbox_builder()
			elif show_loadout_drawer:
				_toggle_loadout_drawer()
			elif reward_modal != null and reward_modal.visible:
				reward_modal.visible = false
			else:
				_toggle_pause_menu()
			return
		elif paused_menu or show_loadout_drawer or show_sandbox_builder or (reward_modal != null and reward_modal.visible):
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
		elif ke.keycode == KEY_3:
			_switch_live_weapon_idx(2)
			return
		elif ke.keycode == KEY_4:
			_switch_live_weapon_idx(3)
			return
		elif ke.keycode == KEY_5:
			_switch_live_weapon_idx(4)
			return
		elif ke.keycode == KEY_SPACE:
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
	var prev_idx := flow.active_weapon_index
	if flow.swap_active_weapon():
		_recompile_live_loadout()
		if not room_cleared and not battle_over and flow.active_weapon_index != prev_idx and _weapon_switch_vent_cd <= 0.0:
			aberration.vent(8.0)
			_weapon_switch_vent_cd = 3.0
			_add_float_text(player_pos + Vector2(0, -30), "切枪泄压 -8%", Color("9cc4ff"))
		_show_toast("已切换载匣：%s" % str(flow.current_weapon().get("name", "")), Color("a8d8ff"))


func _switch_live_weapon_idx(idx: int) -> void:
	if flow == null or aberration.berserk_active or aberration.fallen_god:
		return
	var prev_idx := flow.active_weapon_index
	if flow.switch_weapon_slot(idx):
		_recompile_live_loadout()
		if not room_cleared and not battle_over and flow.active_weapon_index != prev_idx and _weapon_switch_vent_cd <= 0.0:
			aberration.vent(8.0)
			_weapon_switch_vent_cd = 3.0
			_add_float_text(player_pos + Vector2(0, -30), "切枪泄压 -8%", Color("9cc4ff"))
		_show_toast("已切换载匣：%s" % str(flow.current_weapon().get("name", "")), Color("a8d8ff"))


func _recompile_live_loadout() -> void:
	if flow == null:
		return
	if sandbox_mode:
		var has_valve := false
		var has_flesh := false
		for p_uid in flow.equipped_passives:
			var pid := flow._passive_id(str(p_uid))
			if pid == "pas_lead_seal_valve":
				has_valve = true
			elif pid == "pas_outer_god_flesh":
				has_flesh = true
		aberration.cap_locked_99 = has_valve
		flow.fallen_god_mode = has_flesh
		if has_flesh and not aberration.fallen_god:
			aberration.configure_from_run(0, 0, 0.0, false, true)
		elif not has_flesh and aberration.fallen_god:
			aberration.fallen_god = false
			aberration.berserk_active = false
			aberration.value = 0.0
			aberration.sanity_eyes = 3
		if canvas_mod != null:
			canvas_mod.color = Color.WHITE if aberration.fallen_god else Color("11141e")
	compiled = SpellCompiler.compile(
		flow.current_weapon(),
		flow.chain_slot_defs(),
		flow.equipped_passive_defs(),
		flow.bonus_damage(),
		flow.db.fusions,
		aberration.fallen_god,
		flow.action_compile_context()
	)
	_passive_exposed_slow = float(compiled.get("passive_mechanics", {}).get("exposed_slow_bonus", 0.0))
	_slot_strip_sig = ""
	_passive_rail_sig = ""
	_weapon_dock_sig = ""
	_sync_visuals()


func _pointer_over_chest_or_door() -> bool:
	var wpos := _screen_to_world(_event_mouse_pos if _has_event_mouse else get_local_mouse_position())
	if chest_state == "closed" and wpos.distance_to(chest_pos) <= 46.0:
		return true
	for d in room_doors:
		var drect: Rect2 = d.get("rect", Rect2())
		if drect.grow(10.0).has_point(wpos):
			return true
	return false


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
	if dash_cd > 0.0 or dash_timer > 0.0 or battle_over:
		return false
	var pm: Dictionary = compiled.get("passive_mechanics", {})
	dash_dir = sim_move_input if sim_move_input.length_squared() > 0.01 else aim_dir
	dash_timer = 0.24
	invuln_timer = maxf(invuln_timer, 0.28)
	dash_cd = 0.85 * clampf(float(pm.get("dash_cd_mul", 1.0)), 0.45, 1.0) * float(compiled.get("origin_dash_cd_mul", 1.0))
	_dash_perfect_done = false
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
	_frame_proc_budget = 28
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
	if room_start_haste_timer > 0.0:
		room_start_haste_timer = maxf(room_start_haste_timer - dt, 0.0)
	if _weapon_switch_vent_cd > 0.0:
		_weapon_switch_vent_cd = maxf(_weapon_switch_vent_cd - dt, 0.0)
	if _fanatic_echo_cd > 0.0:
		_fanatic_echo_cd = maxf(_fanatic_echo_cd - dt, 0.0)
	if _auto_pulse_cd > 0.0:
		_auto_pulse_cd = maxf(_auto_pulse_cd - dt, 0.0)
	if _rear_mirror_vis_timer > 0.0:
		_rear_mirror_vis_timer = maxf(_rear_mirror_vis_timer - dt, 0.0)
	for li in range(light_zones.size() - 1, -1, -1):
		var lz: Dictionary = light_zones[li]
		lz["timer"] = float(lz.timer) - dt
		if float(lz.timer) <= 0.0:
			light_zones.remove_at(li)
	for lsi in range(light_segments.size() - 1, -1, -1):
		var lseg: Dictionary = light_segments[lsi]
		lseg["timer"] = float(lseg.timer) - dt
		if float(lseg.timer) <= 0.0:
			light_segments.remove_at(lsi)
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
			var bq_origin: Vector2 = bq.get("origin_pos", player_pos) as Vector2
			_spawn_projectile_salvo(bq_origin, bq.dir as Vector2, bq.p_def as Dictionary, float(bq.dmg_mul), float(bq.wobble), bool(bq.forced_crit), bool(bq.clip_cone), bq.cone_spec as Dictionary, bq.cone_dir as Vector2, 0, true)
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
	if dash_timer > 0.0 and not _dash_perfect_done:
		var grazed := false
		for eb in enemy_bullets:
			if (eb.pos as Vector2).distance_to(player_pos) <= 46.0:
				grazed = true
				break
		if not grazed:
			for e in enemies:
				if (e.pos as Vector2).distance_to(player_pos) <= float(e.radius) + 54.0:
					grazed = true
					break
		if grazed:
			_dash_perfect_done = true
			var g_vent := 10.0 + float(compiled.get("graze_vent_bonus", 0.0))
			aberration.vent(g_vent)
			_add_float_text(player_pos + Vector2(0, -34), "完美擦弹 -%d%%" % int(round(g_vent)), Color("9cc4ff"))
			_spawn_particles(player_pos, Color("9cc4ff"), 8)

	# Aberration tick + continuous drain
	var ab_ev := aberration.tick(dt, true, room_cleared)
	_handle_aberration_events(ab_ev)
	if battle_over:
		return

	var drain_ratio := aberration.hp_drain_per_sec()
	if drain_ratio > 0.0:
		var bf_active := bool(compiled.get("blood_frenzy_active", false))
		var bf_spec: Dictionary = compiled.get("blood_frenzy_spec", {})
		hp_drain_acc += float(max_hp_val) * drain_ratio * dt
		if hp_drain_acc >= 1.0:
			var whole := int(floor(hp_drain_acc))
			hp_drain_acc -= float(whole)
			if bf_active:
				if hp > 1.0:
					hp = maxf(hp - float(whole), 1.0)
				var bf_max := int(bf_spec.get("max_stacks", 12))
				if blood_frenzy_stacks < bf_max:
					blood_frenzy_stacks = mini(blood_frenzy_stacks + whole, bf_max)
					_add_float_text(player_pos + Vector2(0, -36), "以血养狂 %d层" % blood_frenzy_stacks, Color("ff5c7c"))
			else:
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

	# Auto pulse lantern triggers (Phase 2: fire when any enemy enters light zone / aura and refresh timer)
	var auto_trigs: Array = compiled.get("auto_light_triggers", [])
	if not auto_trigs.is_empty() and _auto_pulse_cd <= 0.0 and not enemies.is_empty() and not aberration.berserk_active and not aberration.fallen_god and _frame_proc_budget > 0:
		var trig_target: Dictionary = {}
		var best_td := 999999.0
		var r_mul_al := clampf(float(compiled.get("light_zone_radius_mul", 1.0)), 0.7, 2.5)
		var personal_r_al := BASE_PERSONAL_LIGHT_RADIUS * minf(r_mul_al, 1.35)
		for e in enemies:
			if float(e.hp) <= 0.0:
				continue
			var ep_al := e.pos as Vector2
			var er_al := float(e.radius)
			var in_light := bool(e.exposed) or ep_al.distance_to(player_pos) <= personal_r_al + er_al
			if not in_light:
				for lz in light_zones:
					if ep_al.distance_to(lz.pos as Vector2) <= float(lz.radius) + er_al:
						in_light = true
						break
			if in_light:
				var d_al := ep_al.distance_to(player_pos)
				if d_al < best_td:
					best_td = d_al
					trig_target = e
		if not trig_target.is_empty():
			var tp_al := trig_target.pos as Vector2
			var ref_sec := float((auto_trigs[0] as Dictionary).get("refresh_light_sec", 3.5))
			var refreshed_any := false
			for li in light_zones.size():
				var lz: Dictionary = light_zones[li]
				if tp_al.distance_to(lz.pos as Vector2) <= float(lz.radius) + float(trig_target.radius):
					lz["timer"] = maxf(float(lz.timer), ref_sec)
					lz["max_timer"] = maxf(float(lz.max_timer), ref_sec)
					refreshed_any = true
			if not refreshed_any:
				_spawn_light_zone(tp_al, 96.0, ref_sec, Color("ffe79e"))
			var min_ivl := 1.15
			for raw_at in auto_trigs:
				if _frame_proc_budget <= 0:
					break
				var at: Dictionary = raw_at
				min_ivl = minf(min_ivl, float(at.get("interval", 1.15)))
				var akind := str(at.get("kind", "projectile"))
				var asp: Dictionary = at.get("spell", {})
				var pdir_al := (tp_al - player_pos).normalized()
				if pdir_al.length_squared() < 0.001:
					pdir_al = aim_dir
				if akind == "summon":
					_spawn_summon_from_def(asp, tp_al)
				else:
					_spawn_projectile_salvo(player_pos, pdir_al, asp, aberration.damage_mul(), aberration.wobble_deg() * 0.5, false, false, {}, pdir_al, 1)
				_frame_proc_budget -= 1
			_auto_pulse_cd = maxf(min_ivl, 0.45)

	# Firing logic
	if sim_fire_held and fire_cd <= 0.0:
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
	return {"angle_deg": 360.0, "range": BASE_PERSONAL_LIGHT_RADIUS * float(compiled.get("light_zone_radius_mul", 1.0))}


func _point_to_seg_dist(pt: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var lsq := ab.length_squared()
	if lsq < 0.001:
		return pt.distance_to(a)
	var t := clampf((pt - a).dot(ab) / lsq, 0.0, 1.0)
	return pt.distance_to(a + ab * t)


func _spawn_light_zone(pos: Vector2, base_radius: float, base_duration: float, col: Color) -> void:
	if aberration.fallen_god or room_cleared:
		return
	var r_mul := clampf(float(compiled.get("light_zone_radius_mul", 1.0)), 0.7, 2.5)
	var d_add := float(compiled.get("light_zone_duration_bonus", 0.0))
	var rad := clampf(base_radius * r_mul, 60.0, 260.0)
	var dur := clampf(base_duration + d_add, 1.5, 9.0)
	var cpos := _clamp_to_floor(pos, 16.0)
	for li in light_zones.size():
		var lz: Dictionary = light_zones[li]
		if (lz.pos as Vector2).distance_to(cpos) <= 32.0:
			lz["radius"] = maxf(float(lz.radius), rad)
			lz["timer"] = maxf(float(lz.timer), dur)
			lz["max_timer"] = maxf(float(lz.max_timer), dur)
			return
	if light_zones.size() >= MAX_LIGHT_ZONES:
		light_zones.remove_at(0)
	light_zones.append({
		"pos": cpos,
		"radius": rad,
		"timer": dur,
		"max_timer": dur,
		"color": col,
	})


func _spawn_light_segment(a: Vector2, b: Vector2, base_width: float, base_duration: float, col: Color) -> void:
	if aberration.fallen_god or room_cleared:
		return
	var r_mul := clampf(float(compiled.get("light_zone_radius_mul", 1.0)), 0.7, 2.5)
	var d_add := float(compiled.get("light_zone_duration_bonus", 0.0))
	var dur := clampf(base_duration + d_add, 1.5, 9.0)
	if light_segments.size() >= MAX_LIGHT_SEGMENTS:
		light_segments.remove_at(0)
	light_segments.append({
		"a": a,
		"b": b,
		"width": clampf(base_width * r_mul, 44.0, 140.0),
		"timer": dur,
		"max_timer": dur,
		"color": col,
	})


func _update_light_exposure() -> void:
	if aberration.fallen_god or room_cleared:
		for e in enemies:
			e["lit_this_frame"] = true
			e["exposed"] = true
		return
	var r_mul := clampf(float(compiled.get("light_zone_radius_mul", 1.0)), 0.7, 2.5)
	var personal_r := BASE_PERSONAL_LIGHT_RADIUS * minf(r_mul, 1.35)
	var tether_w := 42.0 * r_mul

	for e in enemies:
		var ep := e.pos as Vector2
		var er := float(e.radius)
		var lit := false
		# 1. Near-body safety dim glow
		if ep.distance_to(player_pos) <= personal_r + er:
			lit = true
		# 2. Persistent spell light zones (cast by glowing projectiles/summons/impacts)
		if not lit:
			for lz in light_zones:
				if ep.distance_to(lz.pos as Vector2) <= float(lz.radius) + er:
					lit = true
					break
		# 3. Active glowing summons & umbilical tether illumination
		if not lit:
			for s in summons:
				if bool(s.get("glow", false)) and ep.distance_to(s.pos as Vector2) <= float(s.get("light_radius", 96.0)) * r_mul + er:
					lit = true
					break
				if bool(s.get("umbilical_tether", false)) and _point_to_seg_dist(ep, player_pos, s.pos as Vector2) <= tether_w + er:
					lit = true
					break
		# 4. Laser light trail segments
		if not lit:
			for lseg in light_segments:
				if _point_to_seg_dist(ep, lseg.a as Vector2, lseg.b as Vector2) <= float(lseg.width) * 0.5 + er:
					lit = true
					break
		# 5. Live glowing projectiles
		if not lit:
			for pb in player_bullets:
				if (bool(pb.get("glow", false)) or float(pb.get("light_radius", 0.0)) > 0.0) and ep.distance_to(pb.pos as Vector2) <= maxf(float(pb.get("light_radius", 68.0)), 68.0) * r_mul + er:
					lit = true
					break
		e["lit_this_frame"] = lit


func _perform_attack(practice_mode := false) -> void:
	if (aberration.berserk_active or aberration.fallen_god) and not (practice_mode and not aberration.fallen_god):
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
	if haste_timer > 0.0:
		base_cd *= 0.78
	if room_start_haste_timer > 0.0:
		base_cd *= room_start_haste_mul
	fire_cd = maxf(base_cd, 0.20)
	shot_counter += 1
	cadence_counter += 1

	if not practice_mode:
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

	# Revolver 6th shot: guaranteed crit + 1.45x overload + -8% aberration vent on first hit
	var sixth_bonus := bool(compiled.get("sixth_shot_bonus", false)) and (shot_counter % 6 == 0)
	var sixth_vent_tag := shot_counter if sixth_bonus else -1
	var overload_mul := 1.45 if sixth_bonus else 1.0
	if sixth_bonus and not headless_mode:
		hitstop_timer = maxf(hitstop_timer, 0.035)
		screen_shake = maxf(screen_shake, 3.8 * shake_scale)

	if not headless_mode:
		Kit.play_sfx("fire")
		muzzle_flashes.append({"pos": player_pos + aim_dir * 18.0, "color": Color("ffe79e"), "timer": 0.08, "max_timer": 0.08})

	# Summons spawned by direct cast (Revolver / Gramophone / Specimen Box)
	for s_def in compiled.get("summon_spawns", []):
		_spawn_summon_from_def(s_def, Vector2.ZERO, sixth_vent_tag, overload_mul)

	# Direct projectiles
	if not bool(compiled.get("direct_fire_blocked", false)):
		var wobble := aberration.wobble_deg()
		var ambush_mul := 1.0
		if first_shot_in_room or ambush_ready:
			first_shot_in_room = false
			ambush_ready = false
		var ab_dmg_mul := aberration.damage_mul() * overload_mul
		var cone_spec := _front_cone_spec()

		for p_def in compiled.get("front_projectiles", []):
			_spawn_projectile_salvo(player_pos, aim_dir, p_def, ab_dmg_mul * ambush_mul, wobble, sixth_bonus, false, cone_spec, aim_dir, 0, false, sixth_vent_tag)

		if bool(compiled.get("has_rear_mirror", false)):
			_rear_mirror_vis_timer = 0.45
			var rear_end := _clamp_to_floor(player_pos - aim_dir * 160.0, 14.0)
			_spawn_light_segment(player_pos, rear_end, 44.0, float(compiled.get("rear_mirror_trail", 3.0)), Color("a8d8ff"))

		for p_def in compiled.get("back_projectiles", []):
			_spawn_projectile_salvo(player_pos, -aim_dir, p_def, ab_dmg_mul * ambush_mul, wobble, false, false, cone_spec, -aim_dir, 0, false, sixth_vent_tag)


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
	skip_burst := false,
	sixth_vent_id := -1
) -> void:
	if split_depth >= 3 or _frame_proc_budget <= 0:
		return
	var hijack_mode := str(p_def.get("origin_hijack", ""))
	if hijack_mode == "all_summons" and not bool(p_def.get("_hijack_resolved", false)):
		var hosts: Array = []
		for s in summons:
			if float(s.hp) > 0.0:
				hosts.append(s)
				if hosts.size() >= 12:
					break
		if not hosts.is_empty():
			var h_ratio := clampf(float(p_def.get("host_dmg_ratio", 0.60)), 0.25, 1.2)
			var host_def: Dictionary = p_def.duplicate(true)
			host_def["_hijack_resolved"] = true
			host_def["origin_hijack"] = ""
			for hs in hosts:
				if _frame_proc_budget <= 0 or player_bullets.size() >= MAX_PLAYER_BULLETS:
					break
				var hpos := (hs as Dictionary).pos as Vector2
				var nt_h := _nearest_enemy(hpos)
				var hdir := ((nt_h.pos as Vector2) - hpos).normalized() if not nt_h.is_empty() else dir
				slash_arcs.append({"pos": hpos, "angle": 0.0, "arc": TAU, "radius": 24.0, "color": Color("b784ff"), "timer": 0.16, "max_timer": 0.16})
				_spawn_projectile_salvo(hpos, hdir, host_def, dmg_mul * h_ratio, wobble_deg, forced_crit, clip_cone, cone_spec, hdir, maxi(split_depth, 1), skip_burst, sixth_vent_id)
				_frame_proc_budget -= 1
			return

	var eff_ab_for_cast := aberration.value
	if bool(p_def.get("sanity_discharge", false)) and split_depth == 0 and not bool(p_def.get("_discharge_consumed", false)) and not aberration.fallen_god:
		if eff_ab_for_cast >= 1.0:
			var step_sd := maxf(float(p_def.get("discharge_step", 10.0)), 4.0)
			var max_ex := clampi(int(p_def.get("discharge_max_extra", 8)), 1, 14)
			var extra_n := mini(int(floor(eff_ab_for_cast / step_sd)), max_ex)
			aberration.value = 0.0
			if not headless_mode:
				hitstop_timer = maxf(hitstop_timer, 0.042)
				screen_shake = maxf(screen_shake, 4.6 * shake_scale)
			_add_float_text(player_pos + Vector2(0, -40), "理智倾泻 -%d%% · +%d波" % [int(round(eff_ab_for_cast)), extra_n], Color("ffe79e"))
			var dis_def: Dictionary = p_def.duplicate(true)
			dis_def["_discharge_consumed"] = true
			dis_def["sanity_discharge"] = false
			for bk in range(1, extra_n + 1):
				if burst_queue.size() >= MAX_BURST_QUEUE:
					break
				burst_queue.append({
					"timer": 0.06 * float(bk),
					"origin_pos": origin,
					"dir": dir.rotated(rng.randf_range(-0.14, 0.14)),
					"p_def": dis_def,
					"dmg_mul": dmg_mul,
					"wobble": wobble_deg,
					"forced_crit": forced_crit,
					"clip_cone": clip_cone,
					"cone_spec": cone_spec,
					"cone_dir": cone_dir,
				})

	var burst := maxi(int(p_def.get("burst_repeat", 1)), 1)
	if burst > 1 and split_depth == 0 and not skip_burst:
		for bk in range(1, burst):
			if burst_queue.size() >= MAX_BURST_QUEUE:
				break
			burst_queue.append({
				"timer": 0.09 * float(bk),
				"origin_pos": origin,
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
	var aim_override := dir
	if hijack_mode == "last_projectile_end":
		if _has_last_proj_end:
			spawn_origin = _clamp_to_floor(_last_proj_end_pos, 14.0)
			var nt_a := _nearest_enemy(spawn_origin)
			if not nt_a.is_empty():
				aim_override = ((nt_a.pos as Vector2) - spawn_origin).normalized()
		else:
			spawn_origin = _clamp_to_floor(origin + dir * 160.0, 14.0)
		slash_arcs.append({"pos": spawn_origin, "angle": 0.0, "arc": TAU, "radius": 26.0, "color": Color("7cc4ff"), "timer": 0.18, "max_timer": 0.18})
	elif hijack_mode == "highest_exposed_enemy":
		var best_exp: Dictionary = {}
		var best_hp := -1.0
		for e in enemies:
			if float(e.hp) > 0.0 and bool(e.exposed) and float(e.hp) > best_hp:
				best_hp = float(e.hp)
				best_exp = e
		if not best_exp.is_empty():
			spawn_origin = _clamp_to_floor(best_exp.pos as Vector2, 14.0)
			dmg_mul *= float(p_def.get("sky_drop_mul", 1.15))
		else:
			var safe_floor := FLOOR_RECT.grow(-56.0)
			spawn_origin = Vector2(
				rng.randf_range(safe_floor.position.x, safe_floor.end.x),
				rng.randf_range(safe_floor.position.y, safe_floor.end.y)
			)
		_spawn_light_zone(spawn_origin, 110.0, 3.8, Color("ffd369"))
		slash_arcs.append({"pos": spawn_origin, "angle": 0.0, "arc": TAU, "radius": 44.0, "color": Color("ffd369"), "timer": 0.24, "max_timer": 0.24})
	elif bool(p_def.get("teleport_strike", false)) and split_depth == 0:
		var best_e := _nearest_enemy(origin + dir * 160.0)
		if not best_e.is_empty() and (best_e.pos as Vector2).distance_to(origin) <= 440.0:
			spawn_origin = (best_e.pos as Vector2) - dir * 18.0
	var cnt := maxi(int(p_def.get("count", 1)), 1)
	var is_laser := bool(p_def.get("is_laser", false))
	var sz_mul := float(p_def.get("size_mul", 1.0))
	var spread_deg_use := float(p_def.get("spread_deg", 0.0))
	if bool(p_def.get("aberration_overload", false)):
		var o_step := maxf(float(p_def.get("overload_step", 20.0)), 10.0)
		var o_stacks := clampi(int(floor(eff_ab_for_cast / o_step)), 0, 5)
		if o_stacks > 0:
			cnt = mini(cnt + o_stacks, 14)
			sz_mul = clampf(sz_mul * (1.0 + float(p_def.get("overload_size_per_step", 0.20)) * float(o_stacks)), 0.5, 4.0)
			spread_deg_use = maxf(spread_deg_use, minf(8.0 * float(cnt - 1), 65.0))
	var ring := bool(p_def.get("ring_360", false))
	var spread_rad := deg_to_rad(spread_deg_use)
	var base_a := aim_override.angle()
	var ab_scale_mul := 1.0 + float(p_def.get("aberration_scale", 0.0)) * float(aberration.tier()) * 0.25

	var absorbed_dmg := 0.0
	var absorbed_cnt := 0
	if bool(p_def.get("gravity_converge", false)) and split_depth == 0:
		var speed_cap := float(p_def.get("converge_speed_cap", 480.0))
		var max_abs := maxi(int(p_def.get("converge_max_absorb", 24)), 1)
		for bi in range(player_bullets.size() - 1, -1, -1):
			var sb: Dictionary = player_bullets[bi]
			if bool(sb.get("is_orbit_anchor", false)) or bool(sb.get("is_converged_orb", false)):
				continue
			if float(sb.get("speed", 999.0)) <= speed_cap:
				absorbed_dmg += float(sb.get("damage", 0.0))
				absorbed_cnt += 1
				lightning_arcs.append({"a": sb.pos as Vector2, "b": spawn_origin, "color": Color("ffe38a"), "timer": 0.18, "max_timer": 0.18})
				player_bullets.remove_at(bi)
				if absorbed_cnt >= max_abs:
					break
		if absorbed_cnt > 0:
			if not headless_mode:
				hitstop_timer = maxf(hitstop_timer, 0.045)
				screen_shake = maxf(screen_shake, 5.2 * shake_scale)
			_add_float_text(spawn_origin + Vector2(0, -28), "引力聚合 ×%d" % absorbed_cnt, Color("ffe38a"))
			_spawn_particles(spawn_origin, Color("ffe38a"), 12)

	if bool(p_def.get("shockwave", false)) and split_depth == 0:
		var sw_rad := maxf(float(p_def.get("aoe", 92.0)), 88.0) * sz_mul
		slash_arcs.append({"pos": spawn_origin, "angle": 0.0, "arc": TAU, "radius": sw_rad, "color": Color(str(p_def.get("color", "ffd369"))), "timer": 0.22, "max_timer": 0.22})
		for e in enemies:
			var ep := e.pos as Vector2
			if ep.distance_to(spawn_origin) <= sw_rad + float(e.radius):
				var pdir := (ep - spawn_origin).normalized() if ep.distance_to(spawn_origin) > 1.0 else aim_override
				_damage_enemy(e, float(p_def.get("damage", 16.0)) * dmg_mul * ab_scale_mul, pdir, forced_crit)

	for i in cnt:
		var frac := 0.0 if cnt == 1 else ((float(i) / float(cnt - 1)) - 0.5)
		var jitter := deg_to_rad(rng.randf_range(-wobble_deg, wobble_deg)) if wobble_deg > 0.0 else 0.0
		var angle := (base_a + TAU * (float(i) / float(cnt)) + jitter) if ring else (base_a + frac * spread_rad + jitter)
		var fdir := Vector2.RIGHT.rotated(angle)
		var perp := Vector2(-fdir.y, fdir.x)
		var lateral := perp * (frac * 14.0) if (spread_rad < 0.02 and cnt > 1 and not ring) else Vector2.ZERO
		var dmg := float(p_def.get("damage", 12.0)) * dmg_mul * ab_scale_mul
		var extra_rad_bonus := 1.0
		var dis_lr := float(p_def.get("discharge_light_radius", 0.0)) if bool(p_def.get("_discharge_consumed", false)) or bool(p_def.get("sanity_discharge", false)) else 0.0
		if i == 0 and bool(p_def.get("gravity_converge", false)) and absorbed_cnt > 0:
			var conv_mul := maxf(float(p_def.get("converge_mul", 1.25)), 1.0)
			dmg = (dmg + absorbed_dmg) * conv_mul
			extra_rad_bonus = 1.0 + minf(float(absorbed_cnt) * 0.10, 1.35)
		var crit_c := 1.0 if forced_crit else float(p_def.get("crit_chance", 0.05))
		var eff_aoe_b := float(p_def.get("aoe", 0.0)) * clampf(sz_mul / maxf(float(p_def.get("size_mul", 1.0)), 0.01), 1.0, 2.0) * extra_rad_bonus
		var eff_light_r := maxf(float(p_def.get("light_radius", 65.0)) * extra_rad_bonus, dis_lr)
		var b_spawn_pos := spawn_origin if hijack_mode in ["last_projectile_end", "highest_exposed_enemy"] else (spawn_origin + fdir * 14.0 + lateral)
		var b_entry := {
			"pos": _clamp_to_floor(b_spawn_pos, 10.0),
			"dir": fdir,
			"style": str(p_def.get("style", "bullet")),
			"speed": float(p_def.get("speed", 560.0)),
			"range_left": float(p_def.get("range", 500.0)),
			"radius": clampf(float(p_def.get("radius", 6.0)) * (sz_mul / maxf(float(p_def.get("size_mul", 1.0)), 0.01)) * extra_rad_bonus, 3.0, 36.0),
			"size_mul": sz_mul * extra_rad_bonus,
			"color": Color(str(p_def.get("color", "f2d08b"))),
			"glow": bool(p_def.get("glow", false)) or dis_lr > 0.0,
			"light_radius": eff_light_r,
			"discharge_light_radius": dis_lr,
			"is_converged_orb": bool(p_def.get("gravity_converge", false)) and absorbed_cnt > 0,
			"tether_resplit": bool(p_def.get("tether_resplit", false)),
			"tether_split_done": false,
			"fanatic_echo_payload": p_def.get("fanatic_echo_payload", {}),
			"pierce": int(p_def.get("pierce", 0)),
			"bounce": int(p_def.get("bounce", 0)),
			"homing": float(p_def.get("homing", 0.0)) * aberration.homing_mul(),
			"aoe": eff_aoe_b,
			"dot_dps": float(p_def.get("dot_dps", 0.0)) + float(compiled.get("dot_dps_bonus", 0.0)) * 0.4,
			"corrupt": int(p_def.get("corrupt", 0)),
			"shred": int(p_def.get("shred", 0)),
			"slow": float(p_def.get("slow", 0.0)),
			"exposed_slow": float(p_def.get("exposed_slow", 0.0)),
			"sixth_vent_id": sixth_vent_id,
			"light_trail_cd": 0.08,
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
			"split_on_hit": int(p_def.get("split_on_hit", 0)) if split_depth < 2 else 0,
			"split_on_end": int(p_def.get("split_on_end", 0)) if split_depth < 2 else 0,
			"split_depth": split_depth,
			"chain_lightning": int(p_def.get("chain_lightning", 0)) if split_depth < 2 else 0,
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
			"kill_burst": int(p_def.get("kill_burst", 0)) if split_depth < 2 else 0,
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
			_fire_player_laser(b_entry.pos as Vector2, fdir, b_entry)
		else:
			if player_bullets.size() >= MAX_PLAYER_BULLETS:
				break
			player_bullets.append(b_entry)


func _fire_player_laser(origin: Vector2, dir: Vector2, b: Dictionary) -> void:
	var beam_len := clampf(float(b.range_left) * 1.15, 220.0, 960.0)
	if bool(b.get("clip_to_cone", false)):
		beam_len = minf(beam_len, float(b.get("cone_range", 360.0)))
	var homing_str := float(b.get("homing", 0.0))
	var pts := PackedVector2Array([origin])
	var cur := origin
	var cur_dir := dir.normalized()
	if cur_dir.length_squared() < 0.001:
		cur_dir = Vector2.RIGHT
	if homing_str > 0.0:
		var steps := 14
		var seg_len := beam_len / float(steps)
		var turn_cap := clampf(homing_str * 0.16, 0.08, 0.42)
		for _sk in steps:
			var lock_e := {}
			var best_score := 999999.0
			for cand in enemies:
				if float(cand.hp) <= 0.0:
					continue
				var to_c := (cand.pos as Vector2) - cur
				var dist_c := to_c.length()
				if dist_c > beam_len * 0.95 or dist_c < 4.0:
					continue
				var ang := absf(cur_dir.angle_to(to_c.normalized()))
				var score := dist_c + (ang * 240.0 if ang > 0.85 else 0.0)
				if score < best_score:
					best_score = score
					lock_e = cand
			if not lock_e.is_empty():
				var want_dir := ((lock_e.pos as Vector2) - cur).normalized()
				var diff_a := cur_dir.angle_to(want_dir)
				cur_dir = cur_dir.rotated(clampf(diff_a, -turn_cap, turn_cap)).normalized()
			var nxt := cur + cur_dir * seg_len
			if not FLOOR_RECT.has_point(nxt):
				pts.append(_clamp_to_floor(nxt, 2.0))
				break
			var blocked := false
			for rect in pillars:
				if (rect as Rect2).has_point(nxt):
					blocked = true
					break
			if blocked:
				pts.append(nxt)
				break
			pts.append(nxt)
			cur = nxt
	else:
		var end_pt := origin + cur_dir * beam_len
		for step_k in range(1, 32):
			var probe := origin + cur_dir * (beam_len * float(step_k) / 32.0)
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
		pts.append(end_pt)
	var final_end := pts[pts.size() - 1]
	player_lasers.append({
		"from": pts[0],
		"to": final_end,
		"points": pts,
		"color": b.color,
		"width": clampf(float(b.radius) * 1.6, 5.0, 22.0),
		"timer": 0.20,
		"max_timer": 0.20,
	})
	var hit_rad := clampf(float(b.radius) + 8.0, 12.0, 28.0)
	var laser_visited := {}
	for k in range(pts.size() - 1):
		var seg_a := pts[k]
		var seg_b := pts[k + 1]
		_spawn_light_segment(seg_a, seg_b, maxf(float(b.radius) * 4.5, 58.0), 3.5, b.color as Color)
		var ab := seg_b - seg_a
		var denom := maxf(ab.length_squared(), 0.001)
		for e in enemies:
			if float(e.hp) <= 0.0 or laser_visited.has(int(e.uid)):
				continue
			var ep := e.pos as Vector2
			var t := clampf((ep - seg_a).dot(ab) / denom, 0.0, 1.0)
			var closest := seg_a + ab * t
			if closest.distance_to(ep) <= float(e.radius) + hit_rad:
				laser_visited[int(e.uid)] = true
				b["pos"] = ep
				_resolve_bullet_hit(b, e)
	if int(b.get("split_on_end", 0)) > 0 and int(b.get("split_depth", 0)) < 2:
		_spawn_split_ring(final_end, b, int(b.split_on_end), -1, int(b.get("split_depth", 0)) + 1)


func _spawn_summon_from_def(s_def: Dictionary, at_pos := Vector2.ZERO, sixth_vent_id := -1, overload_mul := 1.0) -> void:
	var pm: Dictionary = compiled.get("passive_mechanics", {})
	var batch := maxi(int(s_def.get("spawn_batch", 1)), 1)
	var sum_sz := float(s_def.get("size_mul", 1.0))
	if bool(s_def.get("aberration_overload", false)):
		var s_step := maxf(float(s_def.get("overload_step", 20.0)), 10.0)
		var s_stacks := clampi(int(floor(aberration.value / s_step)), 0, 5)
		if s_stacks > 0:
			batch = mini(batch + maxi(s_stacks / 2, 1), 6)
			sum_sz = clampf(sum_sz * (1.0 + float(s_def.get("overload_size_per_step", 0.20)) * float(s_stacks)), 0.7, 2.5)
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
			"summon_id": str(s_def.get("summon_id", "vial_wisp")),
			"name": str(s_def.get("name", "造物")),
			"ai_role": str(s_def.get("ai_role", "shooter")),
			"attack_style": str(s_def.get("attack_style", "bolt")),
			"flying": bool(s_def.get("flying", false)),
			"pos": pos,
			"hp": max_hp_s,
			"max_hp": max_hp_s,
			"damage": float(s_def.get("damage", 13.0)) * overload_mul,
			"attack_interval": float(s_def.get("attack_interval", 1.25)),
			"cd": rng.randf_range(0.15, 0.55),
			"duration": float(s_def.get("duration", 16.0)),
			"glow": bool(s_def.get("glow", false)),
			"light_radius": float(s_def.get("light_radius", 0.0)),
			"light_trail_cd": 0.15,
			"sixth_vent_id": sixth_vent_id,
			"forced_crit": sixth_vent_id > 0,
			"color": Color(str(s_def.get("color", "9cc4ff"))),
			"speed": float(s_def.get("speed", 105.0)),
			"range": float(s_def.get("range", 260.0)),
			"radius": 12.0 * clampf(sum_sz, 0.7, 2.2),
			"size_mul": clampf(sum_sz, 0.7, 2.2),
			"multicast": maxi(int(s_def.get("multicast", 1)), 1),
			"umbilical_tether": bool(s_def.get("umbilical_tether", false)),
			"tether_dps": float(s_def.get("tether_dps", 24.0)),
			"tether_cd": 0.0,
			"fanatic_echo_payload": (s_def.get("fanatic_echo_payload", {}) as Dictionary).duplicate(true),
			"override_attack_proj": (s_def.get("override_attack_proj", {}) as Dictionary).duplicate(true),
			"mods": (s_def.get("mods", {}) as Dictionary).duplicate(true),
			"on_attack_spawn": (s_def.get("on_attack_spawn", {}) as Dictionary).duplicate(true),
			"on_crit_spawn": (s_def.get("on_crit_spawn", {}) as Dictionary).duplicate(true),
			"on_death_spawn": (s_def.get("on_death_spawn", {}) as Dictionary).duplicate(true),
			"on_attack_summon": (s_def.get("on_attack_summon", {}) as Dictionary).duplicate(true),
			"on_crit_summon": (s_def.get("on_crit_summon", {}) as Dictionary).duplicate(true),
			"on_death_summon": (s_def.get("on_death_summon", {}) as Dictionary).duplicate(true),
			"disposable": is_disp,
			"inherits_payload": bool(s_def.get("inherits_payload", false)),
			"payload_idx": 0,
		})
		next_uid += 1


func _segment_hits_pillar(a: Vector2, b: Vector2, pad := 10.0) -> bool:
	var ab := b - a
	var steps := clampi(int(ceil(ab.length() / 24.0)), 2, 10)
	for k in range(1, steps + 1):
		var pt := a.lerp(b, float(k) / float(steps))
		for rect in pillars:
			if (rect as Rect2).grow(pad).has_point(pt):
				return true
	return false


func _steer_around_pillars(sp: Vector2, goal: Vector2, step_len: float, radius := 12.0) -> Vector2:
	var direct := goal - sp
	if direct.length_squared() < 1.0:
		return sp
	var d_norm := direct.normalized()
	var cand := _clamp_to_floor(sp + d_norm * step_len, radius)
	if not _segment_hits_pillar(sp, cand, radius + 2.0):
		return _resolve_circle_pillars(cand, radius)
	var best_pt := sp
	var best_score := 999999.0
	for deg_off in [38.0, -38.0, 72.0, -72.0, 108.0, -108.0, 145.0, -145.0]:
		var try_dir := d_norm.rotated(deg_to_rad(float(deg_off)))
		var try_pt := _clamp_to_floor(sp + try_dir * step_len, radius)
		if _segment_hits_pillar(sp, try_pt, radius + 1.0):
			continue
		var score := try_pt.distance_to(goal)
		if score < best_score:
			best_score = score
			best_pt = try_pt
	if best_score < 999990.0:
		return _resolve_circle_pillars(best_pt, radius)
	# 若被柱角卡住，沿最近阻挡柱体法向+切向绕行脱困
	for rect in pillars:
		var r := (rect as Rect2).grow(radius + 4.0)
		if r.has_point(sp) or r.has_point(cand):
			var rc := r.get_center()
			var push := (sp - rc).normalized()
			if push.length_squared() < 0.01:
				push = d_norm.rotated(PI * 0.5)
			var tang1 := Vector2(-push.y, push.x)
			var tang2 := Vector2(push.y, -push.x)
			var chosen_tang := tang1 if tang1.dot(d_norm) >= tang2.dot(d_norm) else tang2
			var esc_dir := (push * 0.45 + chosen_tang * 0.85).normalized()
			return _resolve_circle_pillars(_clamp_to_floor(sp + esc_dir * step_len, radius), radius)
	return _resolve_circle_pillars(best_pt, radius)


func _resolve_summon_hit(s: Dictionary, e: Dictionary, raw_dmg: float, knock_dir: Vector2) -> void:
	var mods: Dictionary = s.get("mods", {})
	var sz_m := clampf(float(s.get("size_mul", 1.0)), 0.7, 2.2)
	var bf_mul := 1.0
	if blood_frenzy_stacks > 0 and bool(compiled.get("blood_frenzy_active", false)):
		var bf_sp: Dictionary = compiled.get("blood_frenzy_spec", {})
		bf_mul = 1.0 + float(blood_frenzy_stacks) * float(bf_sp.get("stack_dmg", 0.14))
	var syn_b := {
		"pos": e.pos,
		"dir": knock_dir if knock_dir.length_squared() > 0.001 else Vector2.RIGHT,
		"style": "bullet",
		"radius": 6.0 * sz_m,
		"color": s.get("color", Color("9cc4ff")),
		"damage": raw_dmg * bf_mul,
		"crit_chance": 1.0 if bool(s.get("forced_crit", false)) else clampf(0.05 + float(mods.get("crit_chance", 0.0)), 0.0, 0.85),
		"crit_mult": maxf(float(mods.get("crit_mult", 2.0)), 1.5),
		"vs_exposed_mul": float(mods.get("vs_exposed_mul", 1.0)),
		"exposed_slow": float(mods.get("exposed_slow", 0.0)),
		"execute_ratio": float(mods.get("execute_ratio", 0.0)),
		"lifesteal": float(mods.get("lifesteal", 0.0)),
		"shred": int(mods.get("shred", 0)),
		"slow": float(mods.get("slow", 0.0)),
		"sixth_vent_id": int(s.get("sixth_vent_id", -1)),
		"freeze_dur": float(mods.get("freeze_dur", 0.0)),
		"dot_dps": float(mods.get("dot_dps", 0.0)),
		"corrupt": int(mods.get("corrupt", 0)) + int(compiled.get("passive_mechanics", {}).get("passive_corrupt", 0)),
		"aoe": float(mods.get("aoe", mods.get("aoe_bonus", 0.0))) * 0.45,
		"pierce": int(mods.get("pierce", mods.get("pierce_bonus", 0))),
		"bounce": int(mods.get("bounce", mods.get("bounce_bonus", 0))),
		"homing": float(mods.get("homing", mods.get("homing_bonus", 0.0))),
		"chain_lightning": int(mods.get("chain_lightning", 0)),
		"poison_pool": bool(mods.get("poison_pool", false)),
		"fire_pool": bool(mods.get("fire_pool", false)),
		"split_on_hit": int(mods.get("split_on_hit", 0)),
		"coins_on_kill": int(mods.get("coins_on_kill", 0)),
		"kill_burst": int(mods.get("kill_burst", 0)),
		"size_mul": sz_m,
		"speed": 480.0,
		"glow": bool(s.get("glow", false)),
		"light_radius": float(s.get("light_radius", 50.0)),
		"split_depth": 1,
		"fanatic_echo_payload": (s.get("fanatic_echo_payload", {}) as Dictionary).duplicate(true),
		"on_hit_spawn": {},
		"on_crit_spawn": (s.get("on_crit_spawn", {}) as Dictionary).duplicate(true),
		"on_kill_spawn": {},
		"on_hit_summon": {},
		"on_crit_summon": (s.get("on_crit_summon", {}) as Dictionary).duplicate(true),
		"on_kill_summon": {},
	}
	_resolve_bullet_hit(syn_b, e)


func _trigger_summon_death(s: Dictionary, spos: Vector2, flags: Dictionary, pm: Dictionary, frenzy := {}) -> void:
	if bool(flags.toxic_aftermath):
		spawn_poison_pool(spos, 54.0, 9, true)
	if bool(frenzy.get("death_explode", false)):
		var aoe_bf_mul := 1.0
		var dmg_bf_mul := 1.0
		if blood_frenzy_stacks > 0 and bool(compiled.get("blood_frenzy_active", false)):
			var bf_sp2: Dictionary = compiled.get("blood_frenzy_spec", {})
			aoe_bf_mul = minf(1.0 + float(blood_frenzy_stacks) * float(bf_sp2.get("stack_aoe", 0.12)), 2.4)
			dmg_bf_mul = 1.0 + float(blood_frenzy_stacks) * float(bf_sp2.get("stack_dmg", 0.14))
		var fr_r := 92.0 * clampf(float(s.get("size_mul", 1.0)), 0.75, 1.8) * aoe_bf_mul
		slash_arcs.append({"pos": spos, "angle": 0.0, "arc": TAU, "radius": fr_r, "color": Color("ff4f78"), "timer": 0.24, "max_timer": 0.24})
		for e in enemies:
			if (e.pos as Vector2).distance_to(spos) <= fr_r + float(e.radius):
				_damage_enemy(e, maxf(float(s.damage) * 1.45 * dmg_bf_mul * aberration.damage_mul(), 14.0), ((e.pos as Vector2) - spos).normalized(), false)
	var bomb_d := int(pm.get("summon_death_bomb", 0))
	if bomb_d > 0:
		slash_arcs.append({"pos": spos, "angle": 0.0, "arc": TAU, "radius": 82.0, "color": Color("ff7875"), "timer": 0.22, "max_timer": 0.22})
		for e in enemies:
			if (e.pos as Vector2).distance_to(spos) <= 82.0 + float(e.radius):
				_damage_enemy(e, float(bomb_d) * aberration.damage_mul(), ((e.pos as Vector2) - spos).normalized(), false)
	var on_d_p: Dictionary = s.get("on_death_spawn", {})
	if not on_d_p.is_empty():
		var ddir := aim_dir if aim_dir.length_squared() > 0.01 else Vector2.RIGHT
		_spawn_projectile_salvo(spos, ddir, on_d_p, aberration.damage_mul() * 0.85, aberration.wobble_deg(), false, false, {}, ddir, 1)
	var on_d_s: Dictionary = s.get("on_death_summon", {})
	if not on_d_s.is_empty() and summons.size() < 24:
		_spawn_summon_from_def(on_d_s, spos)


func _step_summons(dt: float) -> void:
	var flags := aberration.summon_behavior_flags()
	var frenzy := aberration.summon_frenzy_spec()
	var pm: Dictionary = compiled.get("passive_mechanics", {})
	for i in range(summons.size() - 1, -1, -1):
		var s: Dictionary = summons[i]
		s["duration"] = float(s.duration) - dt * float(frenzy.get("life_drain_mul", 1.0))
		if bool(frenzy.get("active", false)):
			s["hp"] = float(s.hp) - float(s.max_hp) * float(frenzy.get("hp_drain_ratio", 0.12)) * dt
		elif bool(flags.self_burn):
			s["hp"] = float(s.hp) - float(s.max_hp) * 0.04 * dt
		if float(s.duration) <= 0.0 or float(s.hp) <= 0.0:
			if float(s.hp) <= 0.0 or bool(frenzy.get("death_explode", false)):
				_trigger_summon_death(s, s.pos as Vector2, flags, pm, frenzy)
			summons.remove_at(i)
			continue

		var sp := s.pos as Vector2
		if bool(s.get("glow", false)) or float(s.get("light_radius", 0.0)) > 0.0:
			s["light_trail_cd"] = float(s.get("light_trail_cd", 0.15)) - dt
			if float(s.light_trail_cd) <= 0.0:
				s["light_trail_cd"] = 0.45
				_spawn_light_zone(sp, maxf(float(s.get("light_radius", 96.0)), 86.0), 3.2, s.color as Color)
		var role := str(s.get("ai_role", "shooter"))
		var astyle := str(s.get("attack_style", "bolt"))
		var is_flying := bool(s.get("flying", false))
		var sz_m := clampf(float(s.get("size_mul", 1.0)), 0.7, 1.8)
		var multicast_n := maxi(int(s.get("multicast", 1)), 1)
		var mods: Dictionary = s.get("mods", {})
		var target := _nearest_enemy(sp)
		var move_spd := float(s.speed) * clampf(float(mods.get("speed_mul", 1.0)), 0.75, 1.8) * float(frenzy.get("speed_mul", 1.0))
		if bool(s.get("orbit_mode", false)) or role == "watcher":
			var orb_a := float(s.get("orbit_angle", float(s.uid) * 1.4)) + 2.8 * dt
			s["orbit_angle"] = orb_a
			sp = _clamp_to_floor(player_pos + Vector2.RIGHT.rotated(orb_a) * 64.0, 12.0)
			s["pos"] = sp
		elif move_spd > 0.0 and role != "gravity_totem" and astyle != "black_hole":
			var goal := sp
			if not target.is_empty():
				var ep := target.pos as Vector2
				var melee_like := role == "kamikaze" or astyle in ["kamikaze", "melee_cleave", "melee_spin"]
				var pref_dist := 34.0 if melee_like else clampf(float(s.range) * 0.52, 95.0, 165.0)
				if melee_like or bool(flags.wander_aggro) or sp.distance_to(ep) > pref_dist + 35.0:
					goal = ep
				elif sp.distance_to(ep) < pref_dist - 25.0:
					goal = ep + (sp - ep).normalized() * pref_dist
				else:
					goal = sp
			else:
				goal = player_pos + Vector2(-36.0, 0.0)
			var delta := goal - sp
			var stop_thresh := 4.0 if (role == "kamikaze" or astyle in ["kamikaze", "melee_cleave", "melee_spin"]) else 14.0
			if delta.length() > stop_thresh:
				var eff_spd := move_spd
				if (role == "kamikaze" or astyle == "kamikaze") and not target.is_empty() and delta.length() <= 260.0:
					eff_spd *= 1.35
				var step_len := eff_spd * dt
				if is_flying:
					sp = _clamp_to_floor(sp + delta.normalized() * step_len, 12.0)
				else:
					sp = _steer_around_pillars(sp, goal, step_len, 12.0 * sz_m)
				s["pos"] = sp

		# 血脉共鸣脐带：本体与召唤物连线对穿过敌怪电击+微减速
		if bool(s.get("umbilical_tether", false)):
			s["tether_cd"] = float(s.get("tether_cd", 0.0)) - dt
			if float(s.tether_cd) <= 0.0:
				s["tether_cd"] = 0.35
				var seg := sp - player_pos
				var seg_len_sq := maxf(seg.length_squared(), 1.0)
				var tdmg := maxf(float(s.get("tether_dps", 24.0)) * 0.35 * aberration.damage_mul(), 4.0)
				for te in enemies:
					if float(te.hp) <= 0.0:
						continue
					var tp := te.pos as Vector2
					var tproj := clampf((tp - player_pos).dot(seg) / seg_len_sq, 0.0, 1.0)
					var closest_pt := player_pos + seg * tproj
					if tp.distance_to(closest_pt) <= float(te.radius) + 18.0:
						_damage_enemy(te, tdmg, (tp - closest_pt).normalized(), false)
						te["slow_ratio"] = maxf(float(te.get("slow_ratio", 0.0)), 0.22)
						te["slow_timer"] = maxf(float(te.get("slow_timer", 0.0)), 0.6)

		# Kamikaze contact detonation
		if (role == "kamikaze" or astyle == "kamikaze") and not target.is_empty():
			if sp.distance_to(target.pos as Vector2) <= float(target.radius) + 32.0 * sz_m:
				var aoe_b := float(mods.get("aoe", mods.get("aoe_bonus", 0.0)))
				var boom_r := (84.0 + aoe_b * 0.75) * sz_m
				slash_arcs.append({"pos": sp, "angle": 0.0, "arc": TAU, "radius": boom_r, "color": Color("ff7875"), "timer": 0.24, "max_timer": 0.24})
				for e in enemies:
					if (e.pos as Vector2).distance_to(sp) <= boom_r + float(e.radius):
						_resolve_summon_hit(s, e, float(s.damage) * 2.1 * aberration.damage_mul(), ((e.pos as Vector2) - sp).normalized())
				_trigger_summon_death(s, sp, flags, pm, frenzy)
				summons.remove_at(i)
				continue

		s["cd"] = float(s.cd) - dt
		if float(s.cd) <= 0.0 and not target.is_empty():
			if role == "kamikaze" or astyle == "kamikaze":
				continue
			var cd_val := float(s.attack_interval) * float(frenzy.get("interval_mul", 1.0))
			s["cd"] = maxf(cd_val, 0.22)
			if float(flags.spasm_chance) > 0.0 and rng.randf() < float(flags.spasm_chance):
				continue

			var ab_dmg := aberration.damage_mul()
			var base_dmg := float(s.damage) * ab_dmg
			var fdir := ((target.pos as Vector2) - sp).normalized()
			if fdir.length_squared() < 0.001:
				fdir = aim_dir

			# Dispatch on_attack triggers chained onto this summon
			var on_att_p: Dictionary = s.get("on_attack_spawn", {})
			if not on_att_p.is_empty():
				_spawn_projectile_salvo(sp, fdir, on_att_p, ab_dmg * 0.85, aberration.wobble_deg(), false, false, {}, fdir, 1)
			var on_att_s: Dictionary = s.get("on_attack_summon", {})
			if not on_att_s.is_empty() and summons.size() < 24:
				_spawn_summon_from_def(on_att_s, sp)

			# 仅在明确插接了召唤普攻改写修饰时才替换造物原生攻击方式
			var ov_proj: Dictionary = s.get("override_attack_proj", {})
			if not ov_proj.is_empty():
				_spawn_projectile_salvo(sp, fdir, ov_proj, ab_dmg, aberration.wobble_deg(), false, false, {}, fdir, 1)
				continue

			if astyle == "black_hole" or role == "gravity_totem":
				var bh_r := (155.0 + float(mods.get("aoe_bonus", 0.0)) * 0.75) * sz_m
				slash_arcs.append({"pos": sp, "angle": 0.0, "arc": TAU, "radius": bh_r, "color": Color("a78bfa"), "timer": 0.24, "max_timer": 0.24})
				if bool(mods.get("erase_enemy_bullets", false)):
					for ebi in range(enemy_bullets.size() - 1, -1, -1):
						if (enemy_bullets[ebi].pos as Vector2).distance_to(sp) <= bh_r * 0.85:
							enemy_bullets.remove_at(ebi)
				for e in enemies:
					var ep_g := e.pos as Vector2
					var d_g := sp.distance_to(ep_g)
					if d_g <= bh_r + float(e.radius) and d_g > 8.0:
						var pull_g := (sp - ep_g).normalized() * (14.0 if bool(e.is_boss) else 48.0 * sz_m)
						e["pos"] = _resolve_circle_pillars(_clamp_to_floor(ep_g + pull_g, float(e.radius)), float(e.radius))
						e["slow_ratio"] = maxf(float(e.get("slow_ratio", 0.0)), 0.38)
						e["slow_timer"] = 0.85
						_resolve_summon_hit(s, e, base_dmg * 0.82, (sp - ep_g).normalized())
				continue

			if astyle == "echo_nova" or role == "echo_bell":
				var echo_r := (132.0 + float(mods.get("aoe_bonus", 0.0)) * 0.65) * sz_m
				aberration.vent(2.2)
				for _mc in mini(multicast_n, 3):
					var r_k := echo_r * (1.0 + float(_mc) * 0.16)
					slash_arcs.append({"pos": sp, "angle": 0.0, "arc": TAU, "radius": r_k, "color": Color("ffe79e"), "timer": 0.22, "max_timer": 0.22})
					for e in enemies:
						if (e.pos as Vector2).distance_to(sp) <= r_k + float(e.radius):
							_resolve_summon_hit(s, e, base_dmg * (1.0 if _mc == 0 else 0.55), ((e.pos as Vector2) - sp).normalized())
				continue

			var ep := target.pos as Vector2
			var eff_range := float(s.range) * clampf(float(mods.get("range_mul", 1.0)), 0.75, 2.0)
			var fire_range := maxf(eff_range, 440.0) if (bool(s.get("orbit_mode", false)) or role == "watcher" or astyle in ["laser", "ground_spike", "light_beam"]) else eff_range
			if sp.distance_to(ep) > fire_range + 60.0:
				continue

			if astyle == "ground_spike":
				var spike_r := (42.0 + float(mods.get("aoe_bonus", 0.0)) * 0.6) * sz_m
				var cands := []
				for cand in enemies:
					if float(cand.hp) > 0.0 and (cand.pos as Vector2).distance_to(sp) <= fire_range + 80.0:
						cands.append(cand)
				cands.sort_custom(func(a, b): return (a.pos as Vector2).distance_to(sp) < (b.pos as Vector2).distance_to(sp))
				var n_spikes := mini(multicast_n, maxi(cands.size(), 1))
				for sk in n_spikes:
					var targ_pos := (cands[sk % cands.size()].pos as Vector2) if not cands.is_empty() else ep
					slash_arcs.append({"pos": targ_pos, "shape": "spike", "angle": 0.0, "arc": TAU, "radius": spike_r, "color": s.color, "timer": 0.28, "max_timer": 0.28})
					for e in enemies:
						if (e.pos as Vector2).distance_to(targ_pos) <= spike_r + float(e.radius):
							_resolve_summon_hit(s, e, base_dmg * (1.0 if sk == 0 else 0.75), Vector2.UP)
				continue

			if astyle == "melee_cleave":
				var cleave_r := (82.0 + float(mods.get("aoe_bonus", 0.0)) * 0.55) * sz_m
				for mk in mini(multicast_n, 3):
					var cdir := fdir.rotated((float(mk) - float(mini(multicast_n, 3) - 1) * 0.5) * 0.35)
					slash_arcs.append({"pos": sp, "angle": cdir.angle(), "arc": deg_to_rad(145.0), "radius": cleave_r, "color": s.color, "timer": 0.20, "max_timer": 0.20})
					for e in enemies:
						var dv := (e.pos as Vector2) - sp
						if dv.length() <= cleave_r + float(e.radius):
							if dv.length() < 22.0 or absf(cdir.angle_to(dv.normalized())) <= deg_to_rad(76.0):
								_resolve_summon_hit(s, e, base_dmg * (1.15 if mk == 0 else 0.70), cdir)
				continue

			if astyle == "melee_spin":
				var spin_r := (88.0 + float(mods.get("aoe_bonus", 0.0)) * 0.55) * sz_m
				for sk in mini(multicast_n, 3):
					slash_arcs.append({"pos": sp, "angle": sim_elapsed * 4.0 + float(sk), "arc": TAU * 0.92, "radius": spin_r, "color": s.color, "timer": 0.22, "max_timer": 0.22})
					for e in enemies:
						if (e.pos as Vector2).distance_to(sp) <= spin_r + float(e.radius):
							_resolve_summon_hit(s, e, base_dmg * (0.95 if sk == 0 else 0.60), ((e.pos as Vector2) - sp).normalized())
				continue

			if astyle == "laser" or astyle == "light_beam":
				var beam_cnt := mini(multicast_n, 5)
				var is_light := astyle == "light_beam"
				var base_homing := maxf(float(mods.get("homing_bonus", 0.0)), 0.85 if astyle == "laser" else 0.0)
				for bk in beam_cnt:
					var b_ang := (float(bk) - float(beam_cnt - 1) * 0.5) * 0.14
					var b_def := {
						"pos": sp,
						"dir": fdir.rotated(b_ang),
						"range_left": maxf(eff_range, 460.0),
						"radius": (6.5 if is_light else 5.5) * sz_m,
						"color": s.color,
						"homing": base_homing * aberration.homing_mul(),
						"damage": base_dmg * (1.12 if not is_light else 1.05),
						"crit_chance": 0.08 + float(mods.get("crit_chance", 0.0)),
						"crit_mult": 2.0,
						"vs_exposed_mul": float(mods.get("vs_exposed_mul", 1.0)),
						"execute_ratio": float(mods.get("execute_ratio", 0.0)),
						"lifesteal": float(mods.get("lifesteal", 0.0)),
						"shred": int(mods.get("shred", 0)),
						"slow": float(mods.get("slow", 0.0)),
						"freeze_dur": float(mods.get("freeze_dur", 0.0)),
						"dot_dps": float(mods.get("dot_dps", 0.0)),
						"corrupt": int(mods.get("corrupt", 0)) + int(pm.get("passive_corrupt", 0)),
						"aoe": float(mods.get("aoe_bonus", 0.0)),
						"chain_lightning": int(mods.get("chain_lightning", 0)),
						"poison_pool": bool(mods.get("poison_pool", false)),
						"fire_pool": bool(mods.get("fire_pool", false)),
						"split_on_hit": int(mods.get("split_on_hit", 0)),
						"split_on_end": int(mods.get("split_on_end", 0)),
						"split_depth": 1,
						"size_mul": sz_m,
					}
					_fire_player_laser(sp, fdir.rotated(b_ang), b_def)
				continue

			# Projectile / Mortar / Inherited payload fire
			var payload: Array = compiled.get("summon_payload_projectiles", [])
			if bool(s.get("inherits_payload", false)) and not payload.is_empty():
				var p_idx := int(s.get("payload_idx", 0)) % payload.size()
				s["payload_idx"] = p_idx + 1
				var p0: Dictionary = payload[p_idx]
				_spawn_projectile_salvo(sp, fdir, p0, ab_dmg, aberration.wobble_deg(), false, false, {}, fdir, 1)
			else:
				var is_mortar := (astyle == "mortar_fire")
				var proj_def := {
					"style": "bomb" if is_mortar else ("poison_bolt" if str(s.get("summon_id", "")) == "vial_wisp" else "bullet"),
					"count": mini(multicast_n, 6),
					"spread_deg": 22.0 if multicast_n > 1 else 0.0,
					"damage": base_dmg * (1.10 if is_mortar else 1.0),
					"speed": (380.0 if is_mortar else 480.0) * clampf(float(mods.get("speed_mul", 1.0)), 0.7, 2.0),
					"range": eff_range,
					"radius": (6.5 if is_mortar else 5.2) * sz_m,
					"size_mul": sz_m,
					"color": (s.color as Color).to_html(false),
					"glow": bool(s.glow),
					"light_radius": float(s.light_radius),
					"pierce": int(mods.get("pierce", mods.get("pierce_bonus", 0))) + (1 if role == "watcher" else 0),
					"bounce": int(mods.get("bounce", mods.get("bounce_bonus", 0))),
					"homing": float(mods.get("homing", mods.get("homing_bonus", 0.0))) * aberration.homing_mul(),
					"aoe": (58.0 if is_mortar else 0.0) + float(mods.get("aoe", mods.get("aoe_bonus", 0.0))),
					"dot_dps": (6.0 if is_mortar else 0.0) + float(mods.get("dot_dps", 0.0)),
					"corrupt": int(mods.get("corrupt", 0)) + int(pm.get("passive_corrupt", 0)),
					"shred": int(mods.get("shred", 0)),
					"slow": float(mods.get("slow", 0.0)),
					"lifesteal": float(mods.get("lifesteal", 0.0)),
					"coins_on_kill": int(mods.get("coins_on_kill", 0)),
					"crit_chance": 0.06 + float(mods.get("crit_chance", 0.0)),
					"crit_mult": maxf(float(mods.get("crit_mult", 2.0)), 1.5),
					"vs_exposed_mul": float(mods.get("vs_exposed_mul", 1.0)),
					"execute_ratio": float(mods.get("execute_ratio", 0.0)),
					"chain_lightning": int(mods.get("chain_lightning", 0)),
					"poison_pool": bool(mods.get("poison_pool", false)),
					"fire_pool": is_mortar or bool(mods.get("fire_pool", false)),
					"freeze_dur": float(mods.get("freeze_dur", 0.0)),
					"split_on_hit": int(mods.get("split_on_hit", 0)),
					"split_on_end": int(mods.get("split_on_end", 0)),
					"pull_radius": float(mods.get("pull_radius", 0.0)),
					"pull_strength": float(mods.get("pull_strength", 0.0)),
					"erase_enemy_bullets": bool(mods.get("erase_enemy_bullets", false)),
					"kill_burst": int(mods.get("kill_burst", 0)),
				}
				_spawn_projectile_salvo(sp, fdir, proj_def, 1.0, aberration.wobble_deg(), false, false, {}, fdir, 1)


func _step_player_bullets(dt: float) -> void:
	for i in range(player_bullets.size() - 1, -1, -1):
		if i >= player_bullets.size():
			continue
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
			if bool(b.get("glow", false)) or float(b.get("light_radius", 0.0)) > 0.0:
				b["light_trail_cd"] = float(b.get("light_trail_cd", 0.08)) - dt
				if float(b.light_trail_cd) <= 0.0:
					b["light_trail_cd"] = 0.16
					_spawn_light_zone(next_pos, maxf(float(b.get("light_radius", 68.0)) * 0.85, 68.0), 3.2, b.color as Color)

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
		if bool(b.get("tether_resplit", false)) and not bool(b.get("tether_split_done", false)) and int(b.get("split_depth", 0)) < 2:
			for s in summons:
				if bool((s as Dictionary).get("umbilical_tether", false)):
					if _point_to_seg_dist(next_pos, player_pos, (s as Dictionary).pos as Vector2) <= float(b.radius) + 18.0:
						b["tether_split_done"] = true
						_spawn_split_ring(next_pos, b, 3, -1, int(b.get("split_depth", 0)) + 1)
						_add_float_text(next_pos + Vector2(0, -18), "脐带裂变!", Color("9cc4ff"))
						break
		if bool(b.get("erase_enemy_bullets", false)):
			var e_rad := float(b.radius) + 14.0
			for ebi in range(enemy_bullets.size() - 1, -1, -1):
				if ((enemy_bullets[ebi].pos as Vector2).distance_to(next_pos)) <= e_rad:
					enemy_bullets.remove_at(ebi)
		if expired:
			_on_bullet_expired(b)
			if i < player_bullets.size():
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
			if i < player_bullets.size():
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
			if i < player_bullets.size():
				player_bullets.remove_at(i)


func _on_bullet_expired(b: Dictionary) -> void:
	var bpos := b.pos as Vector2
	_last_proj_end_pos = bpos
	_has_last_proj_end = true
	var dis_r := float(b.get("discharge_light_radius", 0.0))
	if dis_r > 0.0:
		_spawn_light_zone(bpos, dis_r, 5.0, b.color as Color)
	elif bool(b.get("glow", false)) or float(b.get("light_radius", 0.0)) > 0.0:
		_spawn_light_zone(bpos, maxf(float(b.get("light_radius", 78.0)), 78.0), 4.5, b.color as Color)
	var depth := int(b.get("split_depth", 0))
	var sp_end := int(b.get("split_on_end", 0))
	if sp_end > 0 and depth < 2:
		_spawn_split_ring(bpos, b, sp_end, -1, depth + 1)
	if bool(b.get("poison_pool", false)):
		spawn_poison_pool(bpos, 46.0 * clampf(float(b.get("size_mul", 1.0)), 0.7, 1.8), maxi(int(round(float(b.damage) * 0.25)), 5), false, true, "poison")
	if bool(b.get("fire_pool", false)):
		spawn_poison_pool(bpos, 50.0 * clampf(float(b.get("size_mul", 1.0)), 0.7, 1.8), maxi(int(round(float(b.damage) * 0.30)), 6), false, true, "fire")
	var on_end: Dictionary = b.get("on_end_spawn", {})
	if not on_end.is_empty() and depth < 2:
		var ndir := (b.dir as Vector2).normalized()
		_spawn_projectile_salvo(bpos, ndir, on_end, 0.80, aberration.wobble_deg(), false, false, {}, ndir, depth + 1)


func _spawn_split_ring(center: Vector2, src_b: Dictionary, count: int, skip_uid := -1, split_depth := 1) -> void:
	if split_depth >= 3 or _frame_proc_budget <= 0 or player_bullets.size() >= MAX_PLAYER_BULLETS:
		return
	_frame_proc_budget -= 1
	var n := clampi(count, 2, 6)
	var raw_col = src_b.get("color", Color("9cc4ff"))
	var col_hex := (raw_col as Color).to_html(false) if raw_col is Color else str(raw_col)
	var child_def := {
		"style": str(src_b.get("style", "bullet")),
		"damage": maxf(float(src_b.get("damage", 8.0)) * 0.55, 4.0),
		"speed": maxf(float(src_b.get("speed", 480.0)) * 0.92, 420.0),
		"range": 260.0,
		"radius": maxf(float(src_b.get("radius", 6.0)) * 0.72, 4.0),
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
	_spawn_projectile_salvo(center, Vector2.RIGHT, child_def, 1.0, 0.0, false, false, {}, Vector2.RIGHT, split_depth)
	if skip_uid >= 0:
		for k in range(start_idx, player_bullets.size()):
			(player_bullets[k].hit_ids as Dictionary)[skip_uid] = true


func _resolve_bullet_hit(b: Dictionary, e: Dictionary) -> void:
	var sv_id := int(b.get("sixth_vent_id", -1))
	if sv_id > 0 and sv_id != _last_sixth_vent_id:
		_last_sixth_vent_id = sv_id
		aberration.vent(8.0)
		_add_float_text(player_pos + Vector2(0, -32), "尾弹泄压 -8%", Color("ffd369"))
	_last_proj_end_pos = e.pos as Vector2
	_has_last_proj_end = true
	var dis_hr := float(b.get("discharge_light_radius", 0.0))
	if dis_hr > 0.0:
		_spawn_light_zone(e.pos as Vector2, dis_hr, 5.0, b.color as Color)
	elif bool(b.get("glow", false)) or float(b.get("light_radius", 0.0)) > 0.0:
		_spawn_light_zone(e.pos as Vector2, maxf(float(b.get("light_radius", 80.0)), 80.0), 4.5, b.color as Color)
	var pm: Dictionary = compiled.get("passive_mechanics", {})
	var dmg := float(b.damage)
	var crit_c := float(b.crit_chance)
	if bool(e.exposed):
		crit_c = minf(crit_c + float(pm.get("exposed_crit_bonus", 0.0)), 1.0)
	var is_crit := rng.randf() < crit_c
	if is_crit:
		dmg *= float(b.crit_mult)
	if bool(e.exposed):
		dmg *= float(b.get("vs_exposed_mul", 1.0)) * (1.0 + float(pm.get("exposed_bonus", 0.0)))
		var exp_slow := maxf(float(b.get("exposed_slow", 0.0)), float(pm.get("exposed_slow_bonus", 0.0)))
		if exp_slow > 0.0:
			e["slow_ratio"] = maxf(float(e.slow_ratio), exp_slow)
			e["slow_timer"] = maxf(float(e.slow_timer), 1.5)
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

	var depth := int(b.get("split_depth", 0))
	var on_hit_p: Dictionary = b.get("on_hit_spawn", {})
	if not on_hit_p.is_empty() and depth < 2 and _frame_proc_budget > 0:
		_frame_proc_budget -= 1
		_spawn_projectile_salvo(e.pos as Vector2, b.dir as Vector2, on_hit_p, 0.75, aberration.wobble_deg(), false, false, {}, b.dir as Vector2, depth + 1)
	if is_crit:
		var on_crit_p: Dictionary = b.get("on_crit_spawn", {})
		if not on_crit_p.is_empty() and depth < 2 and _frame_proc_budget > 0:
			_frame_proc_budget -= 1
			_spawn_projectile_salvo(e.pos as Vector2, b.dir as Vector2, on_crit_p, 0.85, aberration.wobble_deg(), false, false, {}, b.dir as Vector2, depth + 1)
		var on_crit_s: Dictionary = b.get("on_crit_summon", {})
		if not on_crit_s.is_empty() and depth < 2 and summons.size() < 24 and _frame_proc_budget > 0:
			_frame_proc_budget -= 1
			_spawn_summon_from_def(on_crit_s, e.pos as Vector2)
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
	if sp_hit > 0 and depth < 2:
		_spawn_split_ring(e.pos as Vector2, b, sp_hit, int(e.uid), depth + 1)
	var ch_cnt := int(b.get("chain_lightning", 0))
	if ch_cnt > 0 and depth < 2:
		_trigger_passive_lightning(e.pos as Vector2, ch_cnt, dmg * 0.65, int(e.uid))
	if bool(b.get("poison_pool", false)):
		spawn_poison_pool(e.pos as Vector2, 46.0 * clampf(float(b.get("size_mul", 1.0)), 0.7, 1.8), maxi(int(round(dmg * 0.22)), 4), false, true, "poison")
	if bool(b.get("fire_pool", false)):
		spawn_poison_pool(e.pos as Vector2, 50.0 * clampf(float(b.get("size_mul", 1.0)), 0.7, 1.8), maxi(int(round(dmg * 0.28)), 5), false, true, "fire")
	var on_hit_s: Dictionary = b.get("on_hit_summon", {})
	if not on_hit_s.is_empty() and depth < 2 and summons.size() < 24 and _frame_proc_budget > 0:
		_frame_proc_budget -= 1
		_spawn_summon_from_def(on_hit_s, e.pos as Vector2)
	if (is_crit or killed):
		var fe_payload: Dictionary = b.get("fanatic_echo_payload", {})
		if not fe_payload.is_empty() and _fanatic_echo_cd <= 0.0 and depth < 2 and _frame_proc_budget > 0:
			_fanatic_echo_cd = maxf(float(fe_payload.get("cd", 0.50)), 0.40)
			_frame_proc_budget -= 1
			if not room_cleared and not aberration.berserk_active and not aberration.fallen_god:
				var ab_extra := float(compiled.get("aberration_cost", 4.0)) * float(fe_payload.get("ab_mul", 2.0))
				var fe_ab_ev := aberration.add_aberration(ab_extra, true)
				_handle_aberration_events(fe_ab_ev)
			if not battle_over:
				_add_float_text(player_pos + Vector2(0, -36), "狂热回响!", Color("ff9c42"))
				var fe_dir := b.dir as Vector2
				if fe_dir.length_squared() < 0.001:
					fe_dir = aim_dir
				for fe_p in (fe_payload.get("projs", []) as Array):
					if player_bullets.size() >= MAX_PLAYER_BULLETS:
						break
					_spawn_projectile_salvo(player_pos, aim_dir, fe_p as Dictionary, aberration.damage_mul(), aberration.wobble_deg(), false, false, {}, aim_dir, depth + 1, true)
				for fe_s in (fe_payload.get("sums", []) as Array):
					if summons.size() >= 24:
						break
					_spawn_summon_from_def(fe_s as Dictionary, e.pos as Vector2)

	if killed:
		var coins_bonus := int(b.get("coins_on_kill", 0)) + int(pm.get("on_kill_coins", 0))
		if coins_bonus > 0:
			room_coins_earned += coins_bonus
		var kb_cnt := int(b.get("kill_burst", 0))
		if kb_cnt > 0 and depth < 2:
			_spawn_split_ring(e.pos as Vector2, b, kb_cnt, int(e.uid), depth + 1)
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
		if not on_kill_p.is_empty() and depth < 2 and _frame_proc_budget > 0:
			_frame_proc_budget -= 1
			_spawn_projectile_salvo(e.pos as Vector2, aim_dir, on_kill_p, 0.85, 0.0, false, false, {}, aim_dir, depth + 1)
		var on_kill_s: Dictionary = b.get("on_kill_summon", {})
		if not on_kill_s.is_empty() and depth < 2 and summons.size() < 24 and _frame_proc_budget > 0:
			_frame_proc_budget -= 1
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
	if float(e.get("phase_invuln_timer", 0.0)) > 0.0:
		if show_pop:
			_add_float_text(e.pos as Vector2 + Vector2(0, -26), "阶段无敌", Color("d475ff"))
		return false
	var mult := 1.20 if bool(e.exposed) else 0.75
	if aberration.fallen_god or room_cleared:
		mult = 1.0
	var final_dmg := maxf(amount * mult, 1.0)
	if float(e.armor) > 0.0:
		var soaked := minf(float(e.armor) * 0.4, final_dmg * 0.45)
		final_dmg = maxf(final_dmg - soaked, 1.0)
		e["armor"] = maxf(float(e.armor) - 1.0, 0.0)
	var new_hp := float(e.hp) - final_dmg
	if bool(e.get("has_phase_lock", false)) and not bool(e.get("immortal_dummy", false)):
		var thr66 := ceilf(float(e.max_hp) * 0.66)
		var thr33 := ceilf(float(e.max_hp) * 0.33)
		if not bool(e.get("phase_66_done", false)) and new_hp <= thr66:
			e["hp"] = maxf(thr66, 1.0)
			e["phase_66_done"] = true
			_trigger_boss_phase_transition(e, 66)
			return false
		elif not bool(e.get("phase_33_done", false)) and new_hp <= thr33:
			e["hp"] = maxf(thr33, 1.0)
			e["phase_33_done"] = true
			_trigger_boss_phase_transition(e, 33)
			return false
	e["hp"] = new_hp
	if bool(e.get("immortal_dummy", false)) and float(e.hp) <= 1.0:
		e["hp"] = float(e.max_hp)
	e["flash_timer"] = 0.10
	if knock_dir.length_squared() > 0.01 and not bool(e.is_boss):
		e["pos"] = _resolve_circle_pillars(_clamp_to_floor((e.pos as Vector2) + knock_dir * 6.0, float(e.radius)), float(e.radius))
	if show_pop:
		_add_float_text(e.pos as Vector2 + Vector2(rng.randf_range(-10, 10), -26), "%d%s" % [int(round(final_dmg)), "!" if is_crit else ""], Color("ff9c42") if is_crit else (Color("ffe79e") if bool(e.exposed) else Color("c8c0b4")))
	if is_crit and not headless_mode:
		screen_shake = maxf(screen_shake, 3.2 * shake_scale)
		hitstop_timer = maxf(hitstop_timer, 0.016)
	if sandbox_mode:
		_record_sandbox_damage(final_dmg)
	return float(e.hp) <= 0.0


func _trigger_boss_phase_transition(e: Dictionary, pct: int) -> void:
	e["phase_invuln_timer"] = 2.0
	player_bullets.clear()
	enemy_bullets.clear()
	player_lasers.clear()
	var ep := e.pos as Vector2
	slash_arcs.append({"pos": ep, "angle": 0.0, "arc": TAU, "radius": 180.0, "color": Color("d475ff"), "timer": 0.35, "max_timer": 0.35})
	var last_m := int(e.get("last_phase_mech", -1))
	var pool: Array[int] = []
	for m in [0, 1, 2]:
		if m != last_m:
			pool.append(m)
	var picked_m := pool[int(rng.randi_range(0, pool.size() - 1))]
	e["last_phase_mech"] = picked_m
	var msg := ""
	match picked_m:
		0:
			light_zones.clear()
			light_segments.clear()
			msg = "【%d%% 阶段转场】深渊熄灭全场光区！" % pct
		1:
			var ab_ev := aberration.add_aberration(38.0, true)
			_handle_aberration_events(ab_ev)
			msg = "【%d%% 阶段转场】精神灌注 +38%% 畸变！" % pct
		_:
			if flow != null and flow.db != null:
				var fnum := maxi(flow.floor, 3)
				var ab_cands: Array = []
				for cand in flow.db.enemy_list:
					if bool((cand as Dictionary).get("is_aberration", false)) and int((cand as Dictionary).get("floor", 1)) >= mini(fnum, 3):
						ab_cands.append(cand)
				if ab_cands.is_empty():
					ab_cands.append(flow.db.enemy("enemy_mold_guest"))
				for k in 2:
					var mdef: Dictionary = ab_cands[int(rng.randi_range(0, ab_cands.size() - 1))]
					var mpos := _clamp_to_floor(ep + Vector2(110.0 if k == 0 else -110.0, rng.randf_range(-50.0, 50.0)), 24.0)
					_spawn_enemy_unit(mdef, mpos, true)
			msg = "【%d%% 阶段转场】唤出 2 只高危异形体！" % pct
	_add_float_text(ep + Vector2(0, -44), msg, Color("d475ff"))
	if not headless_mode:
		_show_toast(msg, Color("d475ff"))


func _record_sandbox_damage(dmg: float) -> void:
	_sandbox_dmg_events.append({"t": sim_elapsed, "d": dmg})
	_sandbox_total_dmg += dmg
	_sandbox_peak_hit = maxf(_sandbox_peak_hit, dmg)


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

		# Kill rewards & active aberration vent (only aberrant kills or explicit vent_on_kill vent)
		var v_kill := float(compiled.get("vent_on_kill", 0.0))
		if v_kill > 0.0:
			aberration.vent(v_kill)
		if int(compiled.get("aberrant_kill_heal", 0)) > 0 and aberration.tier() >= 2:
			hp = minf(hp + float(int(compiled.aberrant_kill_heal)), float(max_hp_val))
		var is_ab_unit := bool(e.is_aberration) or bool(e.mutated_live)
		if is_ab_unit:
			mutated_kills += 1
			aberration.vent(22.0)
			_add_float_text(player_pos + Vector2(0, -34), "斩杀异形 -22%", Color("68cc7d"))
			room_scrap_earned += 1 + int(compiled.get("aberrant_kill_tithe_scrap", 0))
		var coin_drop := (10 if is_ab_unit else 4) + (int(compiled.get("aberrant_kill_tithe_coins", 0)) if is_ab_unit else 0)
		pickups.append({
			"kind": "coin",
			"pos": epos + Vector2(rng.randf_range(-10, 10), rng.randf_range(-10, 10)),
			"amount": coin_drop,
			"life": 30.0,
		})
		if (is_ab_unit and (hp < float(max_hp_val) * 0.85 or rng.randf() < 0.50)) or (not is_ab_unit and rng.randf() < 0.16):
			pickups.append({
				"kind": "blood_orb",
				"pos": epos + Vector2(rng.randf_range(-14, 14), rng.randf_range(-14, 14)),
				"amount": 10 if is_ab_unit else 8,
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
		if i >= enemy_bullets.size():
			continue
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
			if i < enemy_bullets.size():
				enemy_bullets.remove_at(i)


func _step_poison_pools(dt: float) -> void:
	for i in range(poison_pools.size() - 1, -1, -1):
		var pool: Dictionary = poison_pools[i]
		pool["timer"] = float(pool.timer) - dt
		if float(pool.timer) <= 0.0:
			poison_pools.remove_at(i)
			continue
		var wu := float(pool.get("windup_timer", 0.0))
		if wu > 0.0:
			pool["windup_timer"] = maxf(wu - dt, 0.0)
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
	light_zones.clear()
	light_segments.clear()
	burst_queue.clear()
	_rear_mirror_vis_timer = 0.0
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
	chest_pos = Vector2(FLOOR_RECT.position.x + FLOOR_RECT.size.x * 0.5, 385.0)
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
	player_bullets.clear()
	player_lasers.clear()
	summons.clear()
	sim_fire_held = false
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
	player_bullets.clear()
	player_lasers.clear()
	summons.clear()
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
	world_vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
	world_vp.msaa_2d = Viewport.MSAA_4X
	viewport_container.add_child(world_vp)

	world_root = Node2D.new()
	world_vp.add_child(world_root)

	floor_sprite = Sprite2D.new()
	floor_sprite.centered = false
	floor_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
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
	floor_sprite.modulate = Color(0.90, 0.91, 0.95, 1.0)
	world_root.add_child(floor_sprite)

	ground_layer = ArenaGroundLayer.new(self)
	world_root.add_child(ground_layer)

	actor_layer = ArenaActorLayer.new(self)
	world_root.add_child(actor_layer)

	# Darkness fog-of-war subtraction mask (Max/Lighten blending, zero solid blue fill)
	var fog_shader := Shader.new()
	fog_shader.code = """
shader_type canvas_item;

uniform vec4 u_lights[28];
uniform int u_light_count = 0;
uniform vec4 u_segs[10];
uniform float u_seg_widths[10];
uniform int u_seg_count = 0;
uniform float u_darkness = 0.78;
uniform vec2 u_vp_size = vec2(1280.0, 720.0);

void fragment() {
	vec2 world_pos = UV * u_vp_size;
	float lit = 0.0;
	for (int i = 0; i < 28; i++) {
		if (i >= u_light_count) {
			break;
		}
		vec4 lt = u_lights[i];
		float r = max(lt.z, 1.0);
		float d = distance(world_pos, lt.xy);
		float falloff = clamp(1.0 - smoothstep(r * 0.56, r, d), 0.0, 1.0) * lt.w;
		lit = max(lit, falloff);
	}
	for (int j = 0; j < 10; j++) {
		if (j >= u_seg_count) {
			break;
		}
		vec4 sg = u_segs[j];
		vec2 a = sg.xy;
		vec2 b = sg.zw;
		vec2 ab = b - a;
		float lsq = max(dot(ab, ab), 0.001);
		float t = clamp(dot(world_pos - a, ab) / lsq, 0.0, 1.0);
		float d_seg = distance(world_pos, a + ab * t);
		float sw = max(u_seg_widths[j], 1.0);
		float seg_lit = clamp(1.0 - smoothstep(sw * 0.55, sw, d_seg), 0.0, 1.0);
		lit = max(lit, seg_lit);
	}
	float alpha = u_darkness * (1.0 - clamp(lit, 0.0, 1.0));
	COLOR = vec4(0.035, 0.045, 0.085, alpha);
}
"""
	fog_shader_mat = ShaderMaterial.new()
	fog_shader_mat.shader = fog_shader
	fog_mask_rect = ColorRect.new()
	fog_mask_rect.position = Vector2.ZERO
	fog_mask_rect.size = Vector2(ARENA_W, ARENA_H)
	fog_mask_rect.color = Color.WHITE
	fog_mask_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fog_mask_rect.material = fog_shader_mat
	fog_mask_rect.z_index = 26
	world_root.add_child(fog_mask_rect)

	fx_layer = ArenaFxLayer.new(self)
	world_root.add_child(fx_layer)

	moth_lights.clear()


func _create_enemy_sprite(_e: Dictionary) -> void:
	# v0.3.2: All enemies render via crisp 2D dark-outlined EnemyRenderer inside actor_layer
	pass


func _sync_visuals() -> void:
	if world_root == null:
		return
	if screen_shake > 0.1:
		world_root.position = Vector2(rng.randf_range(-screen_shake, screen_shake), rng.randf_range(-screen_shake, screen_shake))
	else:
		world_root.position = Vector2.ZERO

	if fog_shader_mat != null:
		var dark_amt := 0.0 if (aberration.fallen_god or room_cleared) else 0.78
		fog_shader_mat.set_shader_parameter("u_darkness", dark_amt)
		var l_arr: Array[Vector4] = []
		var r_mul := clampf(float(compiled.get("light_zone_radius_mul", 1.0)), 0.7, 2.5)
		var p_rad := BASE_PERSONAL_LIGHT_RADIUS * r_mul * (1.45 if (flow != null and bool(flow.action_compile_context().get("event_lantern_vision", false))) else 1.0)
		l_arr.append(Vector4(player_pos.x, player_pos.y, p_rad, 1.0))
		if not aberration.fallen_god and not room_cleared:
			for lz in light_zones:
				if l_arr.size() >= 28:
					break
				var lzp := lz.pos as Vector2
				var fade := clampf(float(lz.get("timer", 1.0)) / maxf(float(lz.get("max_timer", 1.0)), 0.1), 0.35, 1.0)
				l_arr.append(Vector4(lzp.x, lzp.y, float(lz.get("radius", 90.0)), clampf(0.88 + 0.12 * fade, 0.0, 1.0)))
			for s in summons:
				if l_arr.size() >= 28:
					break
				if bool(s.get("glow", false)):
					var sp := s.pos as Vector2
					l_arr.append(Vector4(sp.x, sp.y, maxf(float(s.get("light_radius", 100.0)), 60.0), 0.95))
			for pb in player_bullets:
				if l_arr.size() >= 28:
					break
				if bool(pb.get("glow", false)) or float(pb.get("light_radius", 0.0)) > 0.0:
					var bp := pb.pos as Vector2
					l_arr.append(Vector4(bp.x, bp.y, maxf(float(pb.get("light_radius", 72.0)), 52.0), 0.85))
		var l_cnt := l_arr.size()
		while l_arr.size() < 28:
			l_arr.append(Vector4.ZERO)
		fog_shader_mat.set_shader_parameter("u_lights", l_arr)
		fog_shader_mat.set_shader_parameter("u_light_count", l_cnt)

		var s_arr: Array[Vector4] = []
		var sw_arr: Array[float] = []
		if not aberration.fallen_god and not room_cleared:
			for ls in light_segments:
				if s_arr.size() >= 10:
					break
				var la := ls.a as Vector2
				var lb := ls.b as Vector2
				s_arr.append(Vector4(la.x, la.y, lb.x, lb.y))
				sw_arr.append(float(ls.get("width", 42.0)))
		var s_cnt := s_arr.size()
		while s_arr.size() < 10:
			s_arr.append(Vector4.ZERO)
			sw_arr.append(0.0)
		fog_shader_mat.set_shader_parameter("u_segs", s_arr)
		fog_shader_mat.set_shader_parameter("u_seg_widths", sw_arr)
		fog_shader_mat.set_shader_parameter("u_seg_count", s_cnt)

	if ground_layer != null:
		ground_layer.queue_redraw()
	if actor_layer != null:
		actor_layer.queue_redraw()
	if fx_layer != null:
		fx_layer.queue_redraw()
	if vignette_layer != null:
		vignette_layer.queue_redraw()
	_update_hud()


func _draw_dashed_circle(c: CanvasItem, center: Vector2, rad: float, color: Color, width := 1.6, dash_count := 28) -> void:
	for di in dash_count:
		if di % 2 == 1:
			continue
		var a0 := TAU * float(di) / float(dash_count)
		var a1 := TAU * float(di + 1) / float(dash_count)
		c.draw_arc(center, rad, a0, a1, 4, color, width, true)


func _draw_ground_fx(c: CanvasItem) -> void:
	# Arena playable border + clear 2D outlined Stone pillars + Destructible crates
	c.draw_rect(FLOOR_RECT, Color(0.32, 0.36, 0.48, 0.48), false, 2.0)
	for rect in pillars:
		var r := rect as Rect2
		c.draw_rect(Rect2(r.position + Vector2(3, 5), r.size), Color(0.02, 0.03, 0.06, 0.45))
		c.draw_rect(r, Color("222736"))
		c.draw_rect(r.grow(-4.0), Color("2c3347"))
		c.draw_rect(r, Color("0d1018"), false, 2.4)
		c.draw_rect(r, Color("66708c"), false, 1.2)
	for cr in crates:
		var cpos := cr.pos as Vector2
		var crect := Rect2(cpos - Vector2(16, 16), Vector2(32, 32))
		c.draw_rect(Rect2(crect.position + Vector2(2, 4), crect.size), Color(0.02, 0.03, 0.06, 0.38))
		c.draw_rect(crect, Color("69492f"))
		c.draw_rect(crect, Color("0d1018"), false, 2.2)
		c.draw_rect(crect.grow(-1.5), Color("b88e6b"), false, 1.4)
		c.draw_line(crect.position + Vector2(2, 2), crect.end - Vector2(2, 2), Color("8a6646"), 1.6, true)
		c.draw_line(Vector2(crect.end.x - 2, crect.position.y + 2), Vector2(crect.position.x + 2, crect.end.y - 2), Color("8a6646"), 1.6, true)

	# Ground poison / fire pools interiors (under actors so monsters remain clear)
	for pool in poison_pools:
		var ppos := pool.pos as Vector2
		var pr := float(pool.radius)
		var pk := str(pool.get("pool_kind", "poison"))
		var is_friendly := bool(pool.get("friendly", false))
		var wu := float(pool.get("windup_timer", 0.0))
		if is_friendly:
			var fill_c := Color("ff8c42", 0.18) if pk == "fire" else Color("2dd4bf", 0.17)
			c.draw_circle(ppos, pr, fill_c)
			# Slowly rising tiny cyan bubbles
			var bub_col := Color("7ee8ff", 0.65) if pk != "fire" else Color("ffd369", 0.65)
			for bi in 5:
				var phase := fmod(sim_elapsed * 0.75 + float(bi) * 0.23, 1.0)
				var bx := ppos.x + sin(float(bi) * 2.1 + ppos.x * 0.05) * (pr * 0.55)
				var by := ppos.y + (0.45 - phase) * (pr * 0.85)
				c.draw_circle(Vector2(bx, by), 2.4 * (1.0 - phase * 0.4), bub_col)
		else:
			if wu > 0.0:
				var max_w := maxf(float(pool.get("max_windup", 0.40)), 0.01)
				var prog := 1.0 - clampf(wu / max_w, 0.0, 1.0)
				c.draw_circle(ppos, pr, Color("7a1c38", 0.16))
				c.draw_arc(ppos, pr * maxf(1.0 - prog * 0.75, 0.2), 0.0, TAU, 28, Color("ff3b5c", 0.85), 2.0, true)
			else:
				c.draw_circle(ppos, pr, Color("7a1c38", 0.35))
				# Inward-contracting diagonal warning hatch texture
				var shift := fmod(sim_elapsed * 18.0, 14.0)
				for di in range(-2, 3):
					var off := float(di) * 14.0 + shift - 7.0
					if absf(off) < pr * 0.78:
						var half_len := sqrt(maxf(pr * pr - off * off, 0.0)) * 0.65
						c.draw_line(ppos + Vector2(off - half_len, -half_len * 0.55), ppos + Vector2(off + half_len, half_len * 0.55), Color("ff3b5c", 0.24), 1.4, true)


func _draw_actors(c: CanvasItem) -> void:
	if _rear_mirror_vis_timer > 0.0 and not aberration.berserk_active and not aberration.fallen_god and not room_cleared:
		EnemyRendererScript.draw_investigator(c, player_pos - aim_dir * 16.0, -aim_dir, player_vel, sim_elapsed, false, true, flow.origin_id if flow != null else "")
	EnemyRendererScript.draw_investigator(
		c,
		player_pos,
		aim_dir,
		player_vel,
		sim_elapsed,
		aberration.berserk_active or aberration.fallen_god,
		invuln_timer > 0.0,
		flow.origin_id if flow != null else ""
	)
	for e in enemies:
		EnemyRendererScript.draw_enemy(c, e, sim_elapsed)


func _draw_world_fx(c: CanvasItem) -> void:
	var fnt := Kit.font()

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

	# Spell Lighting rims ONLY (zero opaque blue fill): warm-white dashed perimeter, flickering < 1.0s
	if not aberration.fallen_god and not room_cleared:
		_draw_dashed_circle(c, player_pos, BASE_PERSONAL_LIGHT_RADIUS * clampf(float(compiled.get("light_zone_radius_mul", 1.0)), 0.7, 2.5), Color("fff4d6", 0.22), 1.4, 30)
		for lz in light_zones:
			var lzp := lz.pos as Vector2
			var lzr := float(lz.get("radius", 90.0))
			var rem_t := float(lz.get("timer", 1.0))
			var alpha_rim := 0.30
			if rem_t < 1.0:
				alpha_rim = 0.10 + 0.22 * (0.5 + 0.5 * sin(sim_elapsed * 16.0))
			_draw_dashed_circle(c, lzp, lzr, Color("fff4d6", alpha_rim), 1.6, 32)
		for ls in light_segments:
			var rem_s := float(ls.get("timer", 1.0))
			var alpha_s := 0.28 if rem_s >= 1.0 else (0.10 + 0.18 * (0.5 + 0.5 * sin(sim_elapsed * 16.0)))
			var la := ls.a as Vector2
			var lb := ls.b as Vector2
			var lperp := (lb - la).rotated(PI * 0.5).normalized() * float(ls.get("width", 42.0))
			c.draw_line(la + lperp, lb + lperp, Color("fff4d6", alpha_s), 1.4, true)
			c.draw_line(la - lperp, lb - lperp, Color("fff4d6", alpha_s), 1.4, true)

	# Poison pool boundaries (high readability above fog: cyan dashed for friendly vs crimson warning rim for enemy)
	for pool in poison_pools:
		var ppos := pool.pos as Vector2
		var pr := float(pool.radius)
		var pk := str(pool.get("pool_kind", "poison"))
		if bool(pool.get("friendly", false)):
			var edge_col := Color("ff9e5e", 0.55) if pk == "fire" else Color("38bdf8", 0.55)
			_draw_dashed_circle(c, ppos, pr, edge_col, 1.8, 26)
		else:
			var wu := float(pool.get("windup_timer", 0.0))
			if wu > 0.0:
				c.draw_arc(ppos, pr, 0.0, TAU, 30, Color("ff3b5c", 0.80), 2.0, true)
			else:
				c.draw_arc(ppos, pr, 0.0, TAU, 32, Color("ff3b5c", 0.94), 2.5, true)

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

	# Enemy telegraphs, HP bars, shield arcs & exposed floating break icon
	for e in enemies:
		var ep := e.pos as Vector2
		var er := float(e.radius)
		if float(e.windup_timer) > 0.0:
			var kind := str(e.windup_kind)
			if kind == "lunge" or kind == "charge" or kind == "laser":
				var t_from := e.teleg_from as Vector2
				var t_to := e.teleg_to as Vector2
				var t_dir := (t_to - t_from).normalized()
				var t_perp := Vector2(-t_dir.y, t_dir.x) * (10.0 if kind == "charge" else 7.0)
				if kind == "laser":
					c.draw_line(t_from, t_to, Color(1.0, 0.20, 0.45, 0.92), 5.0, true)
				else:
					c.draw_line(t_from + t_perp, t_to + t_perp, Color(1.0, 0.24, 0.36, 0.65), 1.8, true)
					c.draw_line(t_from - t_perp, t_to - t_perp, Color(1.0, 0.24, 0.36, 0.65), 1.8, true)
					c.draw_line(t_from, t_to, Color(1.0, 0.22, 0.34, 0.88), 3.0, true)
					c.draw_circle(t_to, 7.0, Color(1.0, 0.24, 0.36, 0.55))
			elif float(e.teleg_circle_radius) > 0.0:
				c.draw_arc(e.teleg_to as Vector2, float(e.teleg_circle_radius), 0.0, TAU, 24, Color("ff3b5c"), 2.2, true)

		if str(e.ai_pattern) == "shield_guard" and not bool(e.exposed):
			var fa := (e.facing as Vector2).angle()
			c.draw_arc(ep, er + 7.0, fa - 0.95, fa + 0.95, 14, Color("7cc4ff"), 3.2, true)

		if bool(e.exposed):
			c.draw_arc(ep, er + 3.0, 0.0, TAU, 22, Color(1.0, 0.86, 0.38, 0.72), 1.8, true)
			# High-contrast golden eye / armor-break icon floating above exposed enemy
			var eye_c := ep + Vector2(0.0, -er - 24.0)
			var diamond := PackedVector2Array([
				eye_c + Vector2(-8.0, 0.0),
				eye_c + Vector2(0.0, -5.0),
				eye_c + Vector2(8.0, 0.0),
				eye_c + Vector2(0.0, 5.0),
			])
			c.draw_colored_polygon(diamond, Color("ffd369"))
			c.draw_polyline(diamond + PackedVector2Array([diamond[0]]), Color("0d1018"), 1.6, true)
			c.draw_circle(eye_c, 2.4, Color("140a24"))
		else:
			# Subtle dark threat glint when lurking in darkness
			c.draw_circle(ep + Vector2(-4, -8), 2.3, Color("ff5566"))
			c.draw_circle(ep + Vector2(4, -8), 2.3, Color("ff5566"))
		if float(e.get("phase_invuln_timer", 0.0)) > 0.0:
			c.draw_arc(ep, er + 10.0, 0.0, TAU, 24, Color("d475ff"), 3.0, true)

		# Compact HP bar above enemy
		var bw := 38.0 if not bool(e.is_boss) else 56.0
		var ratio := clampf(float(e.hp) / maxf(float(e.max_hp), 1.0), 0.0, 1.0)
		var bpos := ep + Vector2(-bw * 0.5, -er - 14.0)
		c.draw_rect(Rect2(bpos, Vector2(bw, 5.0)), Color(0.08, 0.08, 0.12, 0.88))
		c.draw_rect(Rect2(bpos, Vector2(bw * ratio, 5.0)), Color("ff5566") if not bool(e.mutated_live) else Color("d475ff"))

	# Umbilical electric tethers + Summons
	for s in summons:
		if bool(s.get("umbilical_tether", false)):
			var sp_t := s.pos as Vector2
			var mid_t := player_pos.lerp(sp_t, 0.5) + (sp_t - player_pos).rotated(PI * 0.5).normalized() * sin(sim_elapsed * 22.0 + float(s.uid)) * 9.0
			c.draw_line(player_pos, mid_t, Color(1.0, 0.38, 0.45, 0.80), 3.0)
			c.draw_line(mid_t, sp_t, Color(1.0, 0.38, 0.45, 0.80), 3.0)
			c.draw_line(player_pos, mid_t, Color(0.75, 0.92, 1.0, 0.85), 1.2)
			c.draw_line(mid_t, sp_t, Color(0.75, 0.92, 1.0, 0.85), 1.2)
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
			c.draw_line(bp - bdir * (rad * 2.0), bp, Color(col.r, col.g, col.b, 0.42), rad * 0.9, true)
			if bool(b.glow):
				c.draw_circle(bp, rad * 2.0, Color(col.r, col.g, col.b, 0.22))
			c.draw_circle(bp, rad + 1.6, Color("0d1018"))
			c.draw_circle(bp, rad, col)

	# Player lasers & Chain lightning arcs
	for pl in player_lasers:
		var plu := clampf(float(pl.timer) / maxf(float(pl.max_timer), 0.01), 0.0, 1.0)
		var pcol := pl.color as Color
		pcol.a = plu * 0.85
		var w := float(pl.get("width", 10.0)) * plu
		var pts_var = pl.get("points", null)
		if pts_var is PackedVector2Array and (pts_var as PackedVector2Array).size() >= 2:
			var p_arr := pts_var as PackedVector2Array
			c.draw_polyline(p_arr, pcol, w)
			c.draw_polyline(p_arr, Color(1, 1, 1, plu), maxf(w * 0.35, 2.0))
		else:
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

	# Enemy bullets (forced glowing halo + dark outline + bright core for dark-area clarity)
	for b in enemy_bullets:
		var bp := b.pos as Vector2
		var br := float(b.radius)
		var col := b.color as Color
		c.draw_circle(bp, br + 6.5, Color(col.r, col.g, col.b, 0.28))
		c.draw_circle(bp, br + 3.4, Color("0d1018"))
		c.draw_circle(bp, br + 1.8, col.lightened(0.15))
		c.draw_circle(bp, br * 0.56, Color.WHITE)

	# Slash, ground spike & explosion arcs
	for sa in slash_arcs:
		var u := clampf(float(sa.timer) / maxf(float(sa.max_timer), 0.01), 0.0, 1.0)
		var col := sa.color as Color
		col.a = 0.78 * u
		var sp_c := sa.pos as Vector2
		var sr := float(sa.radius)
		if str(sa.get("shape", "")) == "spike":
			c.draw_circle(sp_c, sr * 0.55, Color(col.r, col.g, col.b, 0.25 * u))
			var spike_h := sr * (0.65 + 0.55 * sin(u * PI))
			var tri_main := PackedVector2Array([sp_c + Vector2(0, -spike_h), sp_c + Vector2(-9.0, 6.0), sp_c + Vector2(9.0, 6.0)])
			var tri_l := PackedVector2Array([sp_c + Vector2(-12.0, -spike_h * 0.58), sp_c + Vector2(-17.0, 5.0), sp_c + Vector2(-6.0, 5.0)])
			var tri_r := PackedVector2Array([sp_c + Vector2(12.0, -spike_h * 0.58), sp_c + Vector2(6.0, 5.0), sp_c + Vector2(17.0, 5.0)])
			c.draw_colored_polygon(tri_l, col.darkened(0.2))
			c.draw_colored_polygon(tri_r, col.darkened(0.2))
			c.draw_colored_polygon(tri_main, col)
		else:
			var a0 := float(sa.angle) - float(sa.arc) * 0.5
			var a1 := float(sa.angle) + float(sa.arc) * 0.5
			c.draw_arc(sp_c, sr, a0, a1, 24, col, 6.0 * u)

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
			if not battle_over:
				_toggle_loadout_drawer()
	)
	slot_strip_row = Kit.row(4)
	slot_strip_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot_strip_panel.add_child(slot_strip_row)
	tl_col.add_child(slot_strip_panel)

	tl_panel.add_child(tl_col)
	hud_root.add_child(tl_panel)

	# Left-side always-visible 1-5 Weapon Dock (shows chassis icon, color, & slotted link swatches)
	weapon_dock = Kit.column(5)
	weapon_dock.position = Vector2(10, 138)
	weapon_dock.custom_minimum_size = Vector2(180, 0)
	weapon_dock.mouse_filter = Control.MOUSE_FILTER_PASS
	hud_root.add_child(weapon_dock)

	# Right-edge 2-column compact Passive Relic Rail (supports unlimited passives outside FLOOR_RECT)
	passive_rail = GridContainer.new()
	passive_rail.columns = 2
	passive_rail.add_theme_constant_override("h_separation", 4)
	passive_rail.add_theme_constant_override("v_separation", 4)
	passive_rail.position = Vector2(1196, 136 if sandbox_mode else 108)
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
	status_toast.position = Vector2(368, 138 if sandbox_mode else 78)
	status_toast.custom_minimum_size = Vector2(550, 28)
	status_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_toast.visible = false
	hud_root.add_child(status_toast)

	if sandbox_mode:
		sandbox_dps_panel = Kit.card(false, "blue")
		sandbox_dps_panel.position = Vector2(928, 136)
		sandbox_dps_panel.custom_minimum_size = Vector2(260, 38)
		sandbox_dps_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sandbox_dps_lbl = Kit.label("秒伤 0 | 峰值 0 | 总伤 0", 13, Color("a8e6ff"))
		sandbox_dps_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sandbox_dps_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		sandbox_dps_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sandbox_dps_panel.add_child(sandbox_dps_lbl)
		hud_root.add_child(sandbox_dps_panel)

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

	# Sandbox Free-Build Arsenal Drawer (B)
	sandbox_builder_holder = Kit.card(true, "orange")
	sandbox_builder_holder.position = Vector2(90, 68)
	sandbox_builder_holder.custom_minimum_size = Vector2(1100, 574)
	sandbox_builder_holder.visible = false
	add_child(sandbox_builder_holder)

	pause_overlay = Kit.card(true, "purple")
	pause_overlay.position = Vector2(360, 150)
	pause_overlay.custom_minimum_size = Vector2(560, 380)
	pause_overlay.visible = false
	_build_pause_overlay()
	add_child(pause_overlay)

	if sandbox_mode:
		sandbox_bar = Kit.card(true, "orange")
		sandbox_bar.position = Vector2(400, 10)
		sandbox_bar.custom_minimum_size = Vector2(864, 0)
		sandbox_bar.size = Vector2(864, 0)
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
	_rebuild_weapon_dock()
	_rebuild_passive_rail()
	if room_cleared and clear_banner != null and clear_banner.visible:
		_refresh_clear_banner()

	if sandbox_mode and sandbox_dps_lbl != null:
		var cutoff := sim_elapsed - 5.0
		var sum_5s := 0.0
		for di in range(_sandbox_dmg_events.size() - 1, -1, -1):
			var ev_d: Dictionary = _sandbox_dmg_events[di]
			if float(ev_d.get("t", 0.0)) < cutoff:
				_sandbox_dmg_events.remove_at(di)
			else:
				sum_5s += float(ev_d.get("d", 0.0))
		var dps_val := sum_5s / 5.0
		sandbox_dps_lbl.text = "5s秒伤 %.0f | 单跳峰值 %d | 总伤 %d" % [dps_val, int(round(_sandbox_peak_hit)), int(round(_sandbox_total_dmg))]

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
	var extra_hint := "WASD移动 · 左键施法 · Space闪避(贴弹-10%畸变) · Tab调链"
	if flow != null and flow.carried_weapons.size() > 1:
		extra_hint += " · Q切枪(-8%畸变)"
	if not bool(compiled.get("has_playable_spell", false)) and not aberration.fallen_god:
		extra_hint = "【警告】载匣内无攻击/召唤术式！请按 Tab 装入法术"
	bottom_bar.text = "[%s] %s\n%s" % [wname, extra_hint, "敌：暗处(0.75×伤) · 术法光区曝露(1.20×伤且破潜/破盾) · 击杀异变体-22%畸变"]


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
	var slot_stats: Dictionary = compiled.get("slot_compiled_stats", {})
	for idx in cap:
		var uid := str(flow.chain[idx]) if idx < flow.chain.size() else ""
		var sw: Control
		if uid != "":
			var ld := flow.db.link(flow._link_id(uid))
			sw = Kit.link_swatch(ld, 20)
			sw.mouse_filter = Control.MOUSE_FILTER_PASS
			GlossaryScript.bind_link_tooltip(sw, ld, flow.db, {}, slot_stats.get(str(idx), {}), flow.link_star(uid))
		else:
			sw = Kit.empty_slot_swatch(20)
			sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_strip_row.add_child(sw)
	if flow.carried_weapons.size() > 1:
		var q_lbl := Kit.label_fit("1-%d/Q切" % flow.carried_weapons.size(), 11, Color("a8d8ff"))
		q_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_strip_row.add_child(q_lbl)


func _rebuild_weapon_dock() -> void:
	if weapon_dock == null or flow == null:
		return
	if switch_vent_lbl == null:
		switch_vent_lbl = Kit.label_fit("", 11, Color("7ee8ff"))
		switch_vent_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if flow.carried_weapons.size() > 1:
		switch_vent_lbl.visible = true
		if _weapon_switch_vent_cd <= 0.0:
			switch_vent_lbl.text = "⚡ 切枪泄压 就绪 (-8% 畸变)"
			switch_vent_lbl.add_theme_color_override("font_color", Color("ffd369"))
		else:
			switch_vent_lbl.text = "切枪泄压 冷却 %.1fs" % _weapon_switch_vent_cd
			switch_vent_lbl.add_theme_color_override("font_color", Color("8f9ab0"))
	else:
		switch_vent_lbl.visible = false
	var sig := "%s|%d|%d|" % [flow.weapon_id, flow.active_weapon_index, flow.carried_weapons.size()]
	for cw in flow.carried_weapons:
		var cwd: Dictionary = cw
		var wid_s := str(cwd.get("id", ""))
		var star_sig := ""
		for u in (cwd.get("chain", []) as Array):
			var us := str(u)
			star_sig += "%s@%d," % [us, flow.link_star(us) if us != "" else 0]
		sig += "%s#%d:%s;" % [wid_s, flow.weapon_forge_bonus_lvl_for(wid_s), star_sig]
	sig += "F" if aberration.fallen_god else "N"
	if sig == _weapon_dock_sig:
		return
	_weapon_dock_sig = sig
	for ch in weapon_dock.get_children():
		if ch == switch_vent_lbl:
			continue
		weapon_dock.remove_child(ch)
		ch.queue_free()
	if switch_vent_lbl.get_parent() != weapon_dock:
		weapon_dock.add_child(switch_vent_lbl)
	else:
		weapon_dock.move_child(switch_vent_lbl, 0)
	if flow.carried_weapons.is_empty():
		return
	var cap_hdr := Kit.label_fit("随身载匣 (%d/%d · 1-5切 · 槽可跨拖)" % [flow.carried_weapons.size(), RunFlow.MAX_CARRIED_WEAPONS], 11, Color("b7ad9e"))
	cap_hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	weapon_dock.add_child(cap_hdr)
	for widx in flow.carried_weapons.size():
		var cw: Dictionary = flow.carried_weapons[widx]
		var wid := str(cw.get("id", ""))
		var w_def := flow.db.weapon(wid)
		if w_def.is_empty():
			continue
		var is_act := widx == flow.active_weapon_index
		var rarity := str(w_def.get("rarity", "white"))
		var card := Kit.card(is_act, "orange" if is_act else rarity)
		card.custom_minimum_size = Vector2(180, 0)
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		GlossaryScript.bind_weapon_tooltip(card, w_def, flow.db, flow.weapon_forge_bonus_lvl_for(wid), flow.bonus_slots_for(wid), "点击或按数字键 %d 切换；下方术式格可直接跨载匣拖拽换位。" % (widx + 1))
		var st := card.get_theme_stylebox("panel") as StyleBoxFlat
		if st != null:
			st.content_margin_left = 5
			st.content_margin_right = 5
			st.content_margin_top = 4
			st.content_margin_bottom = 4
		card.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				_switch_live_weapon_idx(widx)
		)
		var col := Kit.column(3)
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var top_r := Kit.row(4)
		top_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var k_lbl := Kit.label_fit("[%d]" % (widx + 1), 12, Color("ffd369") if is_act else Color("9eb3cc"))
		k_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_r.add_child(k_lbl)
		var w_ic := Kit.weapon_icon(w_def, 22)
		w_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_r.add_child(w_ic)
		var atype := str(w_def.get("apparatus_type", ""))
		var a_info: Dictionary = GlossaryScript.APPARATUS_INFO.get(atype, {"name": "载匣", "color": "d9d0c2"})
		var nm_col := Kit.column(0)
		nm_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var nm_lbl := Kit.label_fit(str(w_def.get("name", "")), 11, Kit.rarity_color(rarity))
		nm_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nm_col.add_child(nm_lbl)
		var ch_lbl := Kit.label_fit(str(a_info.get("name", "底盘")), 10, Color(str(a_info.get("color", "d9d0c2"))))
		ch_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nm_col.add_child(ch_lbl)
		top_r.add_child(nm_col)
		col.add_child(top_r)

		var c_arr: Array = cw.get("chain", []) as Array
		var w_cap := clampi(int(w_def.get("link_slots", 4)) + (0 if bool(w_def.get("slot_locked", false)) else flow.bonus_slots_for(wid)), 4, 10)
		var w_slot_stats: Dictionary = compiled.get("slot_compiled_stats", {}) if is_act else SpellCompiler.compile(
			w_def,
			flow.weapon_chain_slot_defs(widx),
			flow.equipped_passive_defs(),
			flow.bonus_damage(),
			flow.db.fusions,
			aberration.fallen_god,
			{"weapon_forge_bonus_lvl": flow.weapon_forge_bonus_lvl_for(wid)}
		).get("slot_compiled_stats", {})
		var grid := GridContainer.new()
		grid.columns = 5
		grid.add_theme_constant_override("h_separation", 3)
		grid.add_theme_constant_override("v_separation", 2)
		grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for sidx in w_cap:
			var uid := str(c_arr[sidx]) if sidx < c_arr.size() else ""
			var tile := DockSlotTile.new()
			tile.w_idx = widx
			tile.slot_idx = sidx
			tile.uid = uid
			tile.locked = aberration.fallen_god
			tile.drop_cb = Callable(self, "_handle_dock_drop")
			tile.mouse_filter = Control.MOUSE_FILTER_STOP
			tile.custom_minimum_size = Vector2(20, 20)
			var t_st := StyleBoxFlat.new()
			t_st.bg_color = Color("161c28")
			t_st.set_corner_radius_all(3)
			t_st.set_border_width_all(1)
			t_st.border_color = Color("3a4358")
			t_st.set_content_margin_all(1)
			var sw: Control
			if uid != "":
				var l_def := flow.db.link(flow._link_id(uid))
				var l_star := flow.link_star(uid)
				tile.item_def = l_def
				tile.star = l_star
				t_st.border_color = Kit.rarity_color(str(l_def.get("rarity", "white")))
				GlossaryScript.bind_link_tooltip(tile, l_def, flow.db, {}, w_slot_stats.get(str(sidx), {}), l_star, "左键按住可跨载匣拖至任意槽位。")
				sw = Kit.link_swatch(l_def, 16)
				sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
			else:
				tile.tooltip_text = "空槽 %d：可将其他载匣中的术式直接拖入此格。" % (sidx + 1)
				sw = Kit.empty_slot_swatch(16)
				sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tile.add_theme_stylebox_override("panel", t_st)
			tile.add_child(sw)
			grid.add_child(tile)
		col.add_child(grid)
		card.add_child(col)
		weapon_dock.add_child(card)


func _handle_dock_drop(dst_w: int, dst_slot: int, data: Dictionary) -> void:
	if flow == null or aberration.fallen_god:
		return
	var kind := str(data.get("kind", ""))
	var changed := false
	if kind == "dock_slot":
		changed = flow.move_or_swap_link_between_weapons(int(data.get("w_idx", -1)), int(data.get("slot_idx", -1)), dst_w, dst_slot)
	elif kind == "bag_link":
		var uid := str(data.get("uid", ""))
		if uid != "":
			if dst_w != flow.active_weapon_index:
				flow.switch_weapon_slot(dst_w)
			flow.place_link_in_slot(uid, dst_slot)
			changed = true
	if changed:
		_recompile_live_loadout()
		_show_toast("已调整载匣术式编排", Color("a8d8ff"))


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
		GlossaryScript.bind_passive_tooltip(sw, p_def)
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
		sub = "装入对应载匣即可立即生效，或存入背包（上限 %d 格）按 Tab 随时重构" % RunFlow.MAX_BAG_LINKS
		choices = flow.link_choices
	elif mode == "reward_passive":
		title = "战利品箱 · 选择 1 件遗物被动"
		sub = "装备后显示在右侧常驻遗物栏，随时悬停查看效果"
		choices = flow.passive_choices
	elif mode == "reward_weapon":
		title = "发现新秘仪载匣 · 选择装备或跳过"
		sub = "若未满 %d 把将自动收入左侧武器位（按 1-5 或 Q 快切）；新载匣为空槽，可用背包术式装配" % RunFlow.MAX_CARRIED_WEAPONS
		choices = flow.weapon_choices

	var head := Kit.row(10)
	var t_col := Kit.column(2)
	t_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_col.add_child(Kit.label(title, 22, Color("f0e2c4")))
	t_col.add_child(Kit.label(sub, 14, Color("b7ad9e")))
	head.add_child(t_col)
	if mode in ["reward_link", "reward_passive", "reward_weapon"]:
		var rr_left := flow.reward_rerolls_left
		var rr_max := flow.max_reward_rerolls()
		var rr_cost := flow.reward_reroll_cost()
		var rr_txt := ("刷新候选（%d 铜币 · 剩 %d/%d 次）" % [rr_cost, rr_left, rr_max]) if rr_left > 0 else ("刷新已用完（上限 %d 次）" % rr_max)
		var rr_btn := Kit.button(rr_txt, 34)
		rr_btn.disabled = not flow.can_reroll_reward()
		rr_btn.pressed.connect(func():
			var res := flow.reroll_current_reward()
			if bool(res.get("ok", false)):
				Kit.play_sfx("reward")
				_refresh_reward_modal()
		)
		head.add_child(rr_btn)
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
		var it_star := clampi(int(it.get("star", 1)), 1, 3)
		if mode == "reward_link":
			GlossaryScript.bind_link_tooltip(card, it, db, {}, {}, it_star)
		elif mode == "reward_passive":
			GlossaryScript.bind_passive_tooltip(card, it, db)
		else:
			GlossaryScript.bind_weapon_tooltip(card, it, db)
		var c_col := Kit.column(6)

		var c_head := Kit.row(8)
		if mode == "reward_link":
			c_head.add_child(Kit.link_swatch(it, 42))
		elif mode == "reward_passive":
			c_head.add_child(Kit.passive_swatch(it, 42))
		else:
			c_head.add_child(Kit.weapon_icon(it, 48))

		var nm_col := Kit.column(3)
		var badge_r := Kit.row(4)
		var c_kind := "link" if mode == "reward_link" else ("passive" if mode == "reward_passive" else "weapon")
		badge_r.add_child(GlossaryScript.category_badge(c_kind, it))
		if mode == "reward_weapon":
			badge_r.add_child(Kit.badge("【%d槽位】" % int(it.get("link_slots", 4)), Color("e6c98a")))
			if bool(it.get("slot_locked", false)):
				badge_r.add_child(Kit.badge("【限槽】", Color("ff7875")))
		badge_r.add_child(Kit.badge(Kit.rarity_name(rarity), Kit.rarity_color(rarity)))
		if mode == "reward_link" and it_star > 1:
			badge_r.add_child(Kit.badge("%d★%s" % [it_star, flow.star_suffix(it_star)], Color("ffd369")))
		nm_col.add_child(badge_r)
		nm_col.add_child(Kit.label(str(it.get("name", "")) + (flow.star_suffix(it_star) if mode == "reward_link" else ""), 17, Kit.rarity_color(rarity)))
		c_head.add_child(nm_col)
		c_col.add_child(c_head)

		if mode == "reward_link" or mode == "reward_passive":
			c_col.add_child(GlossaryScript.build_effect_lines_box(GlossaryScript.item_effect_lines(it, it_star if mode == "reward_link" else 1), 13))
		else:
			c_col.add_child(Kit.label("间隔 %s · 暴 %s · 弹+%d · 召+%d" % [
				Kit.seconds(float(it.get("attack_interval", 0.9))),
				Kit.percent(float(it.get("crit_chance", 0.0))),
				int(it.get("extra_projectiles", 0)),
				int(it.get("extra_summons", 0)),
			], 12, Color("d9d0c2")))
			c_col.add_child(GlossaryScript.build_effect_lines_box(GlossaryScript.weapon_lines(it), 13))

		c_col.add_child(Kit.label(str(it.get("flavor", "")), 12, Color("8e8999")))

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
	var merges := flow.consume_auto_merge_notices()
	if not merges.is_empty():
		Kit.play_sfx("reward")
		var m_parts: Array[String] = []
		for mn in merges:
			var mnd: Dictionary = mn
			var star_txt := "★★" if int(mnd.get("star", 2)) == 2 else "★★★"
			m_parts.append("%s → %s" % [str(mnd.get("name", "术式")), star_txt])
		_show_toast("【随身自动升星】%s" % " · ".join(m_parts), Color("ffd369"))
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
	if flow == null:
		return
	if show_sandbox_builder:
		_toggle_sandbox_builder()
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


func _toggle_sandbox_builder() -> void:
	if flow == null or not sandbox_mode or sandbox_builder_holder == null:
		return
	if show_loadout_drawer:
		_toggle_loadout_drawer()
	show_sandbox_builder = not show_sandbox_builder
	sandbox_builder_holder.visible = show_sandbox_builder
	if hud_root != null:
		hud_root.visible = not show_sandbox_builder
	if sandbox_bar != null:
		sandbox_bar.visible = not show_sandbox_builder
	if show_sandbox_builder:
		for ch in sandbox_builder_holder.get_children():
			sandbox_builder_holder.remove_child(ch)
			ch.queue_free()
		var sb := SandboxBuilderScript.new()
		sb.setup(flow)
		sb.closed.connect(func():
			if show_sandbox_builder:
				_toggle_sandbox_builder()
		)
		sb.changed.connect(func():
			_recompile_live_loadout()
		)
		sandbox_builder_holder.add_child(sb)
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
	var sm := clampf(float(s.get("size_mul", 1.0)), 0.7, 1.8)
	var mods: Dictionary = s.get("mods", {})
	if bool(s.glow):
		c.draw_circle(sp, maxf(float(s.light_radius) * 0.42, 24.0) * sm, Color(sc.r, sc.g, sc.b, 0.14))

	# Inherited modifier rings / visual cues
	if int(mods.get("chain_lightning", 0)) > 0:
		var ang_l := sim_elapsed * 6.0 + float(s.uid)
		c.draw_arc(sp, 16.0 * sm, ang_l, ang_l + 2.4, 10, Color("72e5ff"), 1.6)
	if bool(mods.get("poison_pool", false)):
		c.draw_arc(sp, 18.0 * sm, 0.0, TAU, 16, Color("5cd67a", 0.55), 1.4)
	if bool(mods.get("fire_pool", false)):
		c.draw_arc(sp, 19.5 * sm, 0.0, TAU, 16, Color("ff8c42", 0.55), 1.4)
	if float(mods.get("homing_bonus", 0.0)) > 0.0:
		c.draw_circle(sp + Vector2(12.0 * sm, -12.0 * sm), 2.5, Color("ffd369"))
	if not (s.get("on_attack_spawn", {}) as Dictionary).is_empty() or not (s.get("on_death_spawn", {}) as Dictionary).is_empty():
		c.draw_arc(sp, 14.5 * sm, -1.2, 1.2, 10, Color("c384ff"), 1.8)

	match sid:
		"cult_tentacle":
			var base := sp + Vector2(0, 11.0 * sm)
			var sway := sin(sim_elapsed * 8.0 + float(s.uid)) * 7.5 * sm
			var mid := sp + Vector2(sway, 0)
			var tip := sp + Vector2(-sway * 0.85, -15.0 * sm)
			c.draw_line(base, mid, sc.darkened(0.15), 7.0 * sm)
			c.draw_line(mid, tip, sc.lightened(0.25), 4.2 * sm)
			c.draw_circle(mid + Vector2(2.5 * sm, 0), 2.2 * sm, Color("ff8ab4"))
			c.draw_circle(tip, 3.2 * sm, Color("ff4d6d"))
		"watcher_eye":
			c.draw_circle(sp, 11.0 * sm, Color("eef4ff"))
			c.draw_arc(sp, 11.5 * sm, 0.0, TAU, 16, sc, 2.2)
			var pupil_off := aim_dir * (3.2 * sm)
			c.draw_circle(sp + pupil_off, 5.2 * sm, sc)
			c.draw_circle(sp + pupil_off, 2.2 * sm, Color("140a24"))
		"abyss_spawn":
			var body := PackedVector2Array([
				sp + Vector2(0, -12.0 * sm),
				sp + Vector2(12.0 * sm, -2.0 * sm),
				sp + Vector2(8.0 * sm, 11.0 * sm),
				sp + Vector2(-8.0 * sm, 11.0 * sm),
				sp + Vector2(-12.0 * sm, -2.0 * sm),
			])
			c.draw_colored_polygon(body, sc)
			c.draw_line(sp + Vector2(8 * sm, 0), sp + Vector2(16 * sm, -6 * sm), Color("ff9c42"), 2.6 * sm)
			c.draw_line(sp + Vector2(-8 * sm, 0), sp + Vector2(-16 * sm, -6 * sm), Color("ff9c42"), 2.6 * sm)
			c.draw_circle(sp + Vector2(-3.5 * sm, -4 * sm), 2.0 * sm, Color("ffe79e"))
			c.draw_circle(sp + Vector2(3.5 * sm, -4 * sm), 2.0 * sm, Color("ffe79e"))
		"gravity_pylon":
			var rot := sim_elapsed * 2.4 + float(s.uid)
			c.draw_circle(sp, 13.0 * sm, Color(0.14, 0.08, 0.26, 0.85))
			var pts := PackedVector2Array()
			for k in 4:
				pts.append(sp + Vector2.RIGHT.rotated(rot + float(k) * PI * 0.5) * (12.0 * sm))
			c.draw_colored_polygon(pts, sc)
			c.draw_polyline(pts + PackedVector2Array([pts[0]]), Color("e9d5ff"), 1.6)
			c.draw_circle(sp, 4.0 * sm, Color("140a24"))
		"clock_beetle":
			var pulse := 0.5 + 0.5 * sin(sim_elapsed * 16.0 + float(s.uid))
			c.draw_circle(sp, 9.0 * sm, sc.darkened(0.2))
			c.draw_arc(sp, 10.5 * sm, 0.0, TAU, 14, Color(1.0, 0.45, 0.25, 0.4 + 0.5 * pulse), 2.0)
			c.draw_line(sp + Vector2(-10 * sm, 0), sp + Vector2(10 * sm, 0), Color("ffe79e"), 1.6)
			c.draw_circle(sp + Vector2(5.0 * sm, 0), 3.0 * sm, Color("ff4d4f"))
		"echo_bell":
			var swing := sin(sim_elapsed * 7.0 + float(s.uid)) * 2.5 * sm
			var bell := PackedVector2Array([
				sp + Vector2(swing, -12.0 * sm),
				sp + Vector2(10.0 * sm + swing * 0.3, 6.0 * sm),
				sp + Vector2(-10.0 * sm + swing * 0.3, 6.0 * sm),
			])
			c.draw_colored_polygon(bell, sc)
			c.draw_polyline(bell + PackedVector2Array([bell[0]]), Color("fff3c4"), 1.5)
			c.draw_circle(sp + Vector2(swing * 0.4, 8.5 * sm), 2.8 * sm, Color("ffd369"))
		"thorn_doll":
			var s_rot := sim_elapsed * 7.5 + float(s.uid)
			for k in 6:
				var d := Vector2.RIGHT.rotated(s_rot + float(k) * TAU / 6.0) * (13.0 * sm)
				c.draw_line(sp, sp + d, Color("d9d0c2"), 2.0 * sm)
			c.draw_circle(sp, 7.5 * sm, sc)
			c.draw_circle(sp + Vector2(-2.5 * sm, -2.0 * sm), 1.6 * sm, Color("ff5566"))
			c.draw_circle(sp + Vector2(2.5 * sm, -2.0 * sm), 1.6 * sm, Color("ff5566"))
		"vial_wisp":
			var bob := Vector2(0, sin(sim_elapsed * 5.0 + float(s.uid)) * 3.0)
			var vp := sp + bob
			c.draw_rect(Rect2(vp - Vector2(6.5 * sm, 6.0 * sm), Vector2(13.0 * sm, 14.0 * sm)), Color(0.18, 0.35, 0.25, 0.9))
			c.draw_rect(Rect2(vp - Vector2(5.0 * sm, 1.0 * sm), Vector2(10.0 * sm, 8.0 * sm)), sc)
			c.draw_rect(Rect2(vp - Vector2(6.5 * sm, 6.0 * sm), Vector2(13.0 * sm, 14.0 * sm)), Color("c8f5d2"), false, 1.5)
			c.draw_rect(Rect2(vp - Vector2(3.5 * sm, 10.0 * sm), Vector2(7.0 * sm, 4.0 * sm)), Color("9e7b56"))
		"wax_wisp":
			var w_bob := Vector2(0, sin(sim_elapsed * 6.0 + float(s.uid)) * 2.5)
			var wp := sp + w_bob
			c.draw_rect(Rect2(wp - Vector2(5.5 * sm, 4.0 * sm), Vector2(11.0 * sm, 14.0 * sm)), Color("f2e6d0"))
			c.draw_circle(wp + Vector2(0, -8.5 * sm), 5.0 * sm, Color("ff8c42"))
			c.draw_circle(wp + Vector2(0, -8.5 * sm), 2.5 * sm, Color("fff6c4"))
		"amber_moth":
			var flap := 4.5 * sm * sin(sim_elapsed * 18.0 + float(s.uid))
			var lw := PackedVector2Array([sp, sp + Vector2(-15.0 * sm, -7.0 * sm + flap), sp + Vector2(-11.0 * sm, 8.0 * sm - flap)])
			var rw := PackedVector2Array([sp, sp + Vector2(15.0 * sm, -7.0 * sm + flap), sp + Vector2(11.0 * sm, 8.0 * sm - flap)])
			c.draw_colored_polygon(lw, sc.lightened(0.2))
			c.draw_colored_polygon(rw, sc.lightened(0.2))
			c.draw_circle(sp, 5.5 * sm, Color("fff6c4"))
		_:
			var tri := PackedVector2Array([sp + Vector2(11 * sm, 0), sp + Vector2(-9 * sm, -7 * sm), sp + Vector2(-9 * sm, 7 * sm)])
			c.draw_colored_polygon(tri, sc)
			c.draw_circle(sp + Vector2(4 * sm, -2 * sm), 1.8 * sm, Color("ff5566"))
	var hratio := clampf(float(s.hp) / maxf(float(s.max_hp), 1.0), 0.0, 1.0)
	c.draw_rect(Rect2(sp + Vector2(-12 * sm, -18 * sm), Vector2(24 * sm, 3)), Color(0.1, 0.1, 0.14, 0.85))
	c.draw_rect(Rect2(sp + Vector2(-12 * sm, -18 * sm), Vector2(24.0 * sm * hratio, 3)), Color("68cc7d"))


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

	if not sandbox_mode:
		var save_btn := Kit.button("保存并回旧屋", 40)
		save_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		save_btn.pressed.connect(func(): save_and_retreat_home.emit())
		row.add_child(save_btn)

	var home_btn := Kit.button("放弃并回旧屋", 40)
	home_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	home_btn.pressed.connect(func(): retreat_home.emit())
	row.add_child(home_btn)
	col.add_child(row)
	pause_overlay.add_child(col)


func _build_sandbox_bar() -> void:
	for ch in sandbox_bar.get_children():
		ch.free()
	var col := Kit.column(4)
	var row1 := Kit.row(5)
	row1.add_child(Kit.badge("自由试射靶场", Color("f2d08b")))
	var b_arsenal := Kit.button("自由军械库 (B)", 26)
	b_arsenal.add_theme_color_override("font_color", Color("ffd369"))
	b_arsenal.pressed.connect(_toggle_sandbox_builder)
	row1.add_child(b_arsenal)
	var b_tab := Kit.button("调配连携槽 (Tab)", 26)
	b_tab.pressed.connect(_toggle_loadout_drawer)
	row1.add_child(b_tab)
	for entry in [
		["左轮", "weapon_revolver_old"],
		["留声机", "weapon_brass_gramophone"],
		["标本箱", "weapon_living_specimen_box"],
	]:
		var btn := Kit.button(str(entry[0]), 26)
		btn.pressed.connect(_sandbox_switch_apparatus.bind(str(entry[1])))
		row1.add_child(btn)
	var exit_btn := Kit.button("回旧屋", 26)
	exit_btn.pressed.connect(func(): retreat_home.emit())
	row1.add_child(exit_btn)
	col.add_child(row1)

	var row2 := Kit.row(5)
	var b_ab25 := Kit.button("+25%畸变", 26)
	b_ab25.pressed.connect(func(): _sandbox_set_ab(25.0, false))
	var b_ab100 := Kit.button("100%狂战", 26)
	b_ab100.pressed.connect(func(): _sandbox_set_ab(100.0, true))
	var b_ab0 := Kit.button("清零畸变", 26)
	b_ab0.pressed.connect(func(): _sandbox_set_ab(0.0, true))
	var b_reset_dps := Kit.button("重置DPS", 26)
	b_reset_dps.pressed.connect(func():
		_sandbox_dmg_events.clear()
		_sandbox_total_dmg = 0.0
		_sandbox_peak_hit = 0.0
		_sync_visuals()
	)
	for b in [b_ab25, b_ab100, b_ab0, b_reset_dps]:
		row2.add_child(b)
	col.add_child(row2)

	var row3 := Kit.row(5)
	var b_spawn := Kit.button("标准4怪群", 26)
	b_spawn.pressed.connect(func(): _sandbox_respawn_targets("group"))
	var b_elite := Kit.button("高甲精英靶", 26)
	b_elite.pressed.connect(func(): _sandbox_respawn_targets("elite"))
	var b_boss2 := Kit.button("F2长桌主", 26)
	b_boss2.pressed.connect(func(): _sandbox_respawn_targets("boss_f2"))
	var b_boss3 := Kit.button("F3最终Boss", 26)
	b_boss3.pressed.connect(func(): _sandbox_respawn_targets("boss_f3"))
	var b_dummy := Kit.button("10万血木桩", 26)
	b_dummy.pressed.connect(func(): _sandbox_respawn_targets("dummy"))
	for b in [b_spawn, b_elite, b_boss2, b_boss3, b_dummy]:
		row3.add_child(b)
	col.add_child(row3)
	sandbox_bar.add_child(col)


func _sandbox_switch_apparatus(wid: String) -> void:
	if flow == null:
		return
	flow.phase = "prep"
	flow.equip_new_weapon(wid, true)
	flow.clear_chain()
	flow.owned_links.clear()
	var demo_links := ["link_mirror_shard", "link_burnt_page", "link_formula_scrap", "link_dark_tide_core"]
	if wid == "weapon_living_specimen_box":
		demo_links = ["link_amber_bell", "link_dark_tide_core", "link_burnt_page", "link_redirect_gear"]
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
	_weapon_dock_sig = ""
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
	_weapon_dock_sig = ""
	_sync_visuals()


func _sandbox_respawn_targets(mode := "group") -> void:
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
	if mode == "dummy":
		var ed_d := flow.db.enemy("enemy_mold_guest")
		var dum := _spawn_enemy_unit(ed_d, Vector2(860.0, 385.0), false)
		dum["name"] = "十万血测伤木桩"
		dum["hp"] = 100000.0
		dum["max_hp"] = 100000.0
		dum["speed"] = 0.0
		dum["ai_pattern"] = "dummy"
		dum["immortal_dummy"] = true
		dum["radius"] = 24.0
		_show_toast("已放置 10万血不死木桩（可长期测算稳定 5s DPS）", Color("a8e6ff"))
	elif mode == "boss_f2":
		var ed_b2 := flow.db.enemy("boss_long_table_master")
		if not ed_b2.is_empty():
			_spawn_enemy_unit(ed_b2, Vector2(860.0, 385.0), false)
			_show_toast("已刷新第 2 层层主：长桌尽头的主人", Color("ff9c42"))
	elif mode == "boss_f3":
		var ed_b3 := flow.db.enemy("boss_seated_below")
		if not ed_b3.is_empty():
			_spawn_enemy_unit(ed_b3, Vector2(860.0, 385.0), false)
			_show_toast("已刷新第 3 层终极 Boss：坐在底下的那位（高甲 44 / 14500 血）", Color("ff4f5e"))
	elif mode == "elite":
		var e_ids := ["enemy_pantry_thing", "enemy_side_aisle"]
		for idx in e_ids.size():
			var ed_e := flow.db.enemy(e_ids[idx])
			var u := _spawn_enemy_unit(ed_e, Vector2(820.0 + float(idx) * 70.0, 290.0 + float(idx) * 165.0), true)
			u["armor"] = maxf(float(u.get("armor", 0.0)), 14.0)
			u["hp"] = float(u.get("max_hp", 200.0)) * 2.5
			u["max_hp"] = float(u.hp)
		_show_toast("已刷新 2 名高甲异变精英靶", Color("c384ff"))
	else:
		var target_ids := ["enemy_mold_guest", "enemy_hall_shadow", "enemy_pantry_thing", "enemy_side_aisle"]
		for idx in target_ids.size():
			var ed := flow.db.enemy(target_ids[idx])
			var pos := Vector2(rng.randf_range(640.0, 980.0), 190.0 + float(idx) * 115.0)
			_spawn_enemy_unit(ed, pos, false)
		_show_toast("已刷新 4 名测试目标（含护盾怪与暗影潜行怪）", Color("68cc7d"))
	_sync_visuals()
