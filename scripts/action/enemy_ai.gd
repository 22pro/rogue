class_name EnemyAI
extends RefCounted


static func make_unit(enemy_def: Dictionary, pos: Vector2, floor_num: int, is_minion := false, uid := 1) -> Dictionary:
	var raw_hp := int(enemy_def.get("action_hp", enemy_def.get("hp", 80)))
	if is_minion:
		raw_hp = maxi(int(round(float(raw_hp) * 0.42)), 24)
	var tags: Array = enemy_def.get("tags", [])
	var is_ab := bool(enemy_def.get("is_aberration", false))
	var pat := str(enemy_def.get("ai_pattern", "melee_lunge"))
	var sec := str(enemy_def.get("secondary_pattern", ""))
	return {
		"uid": uid,
		"id": str(enemy_def.get("id", "")),
		"name": str(enemy_def.get("name", "异物")),
		"visual_model": str(enemy_def.get("visual_model", "")),
		"sprite": str(enemy_def.get("sprite", "enemy_basic_01")),
		"sprite_tint": str(enemy_def.get("sprite_tint", "")),
		"pos": pos,
		"vel": Vector2.ZERO,
		"facing": Vector2.LEFT,
		"hp": float(raw_hp),
		"max_hp": float(raw_hp),
		"armor": float(enemy_def.get("armor", 0)) * (0.4 if is_minion else 0.7),
		"prev_armor": float(enemy_def.get("armor", 0)) * (0.4 if is_minion else 0.7),
		"armor_broken_timer": 0.0,
		"move_speed": float(enemy_def.get("move_speed", 95.0)) * (1.15 if is_minion else 1.0),
		"contact_damage": int(enemy_def.get("contact_damage", 8)),
		"bullet_damage": int(enemy_def.get("bullet_damage", 7)),
		"bullet_speed": float(enemy_def.get("bullet_speed", 210.0)),
		"sprite_scale": float(enemy_def.get("sprite_scale", 1.0)) * (0.72 if is_minion else 1.0),
		"radius": (18.0 if is_minion else 22.0) * float(enemy_def.get("sprite_scale", 1.0)),
		"ai_pattern": pat,
		"secondary_pattern": sec,
		"tags": tags.duplicate(),
		"is_boss": tags.has("boss") or tags.has("outer_god"),
		"is_elite": tags.has("elite"),
		"is_aberration": is_ab,
		"is_minion": is_minion,
		"mutated_live": false,
		"death_split_done": is_minion,
		"floor_num": floor_num,
		"exposed_time": 0.0,
		"exposed": false,
		"lit_this_frame": false,
		"slow_timer": 0.0,
		"slow_ratio": 0.0,
		"freeze_timer": 0.0,
		"dot_dps": 0.0,
		"dot_timer": 0.0,
		"corrupt_stacks": 0,
		"corrupt_cd": 0.0,
		"flash_timer": 0.0,
		"cd_timer": 1.05 + float(uid % 4) * 0.28,
		"windup_timer": 0.0,
		"windup_kind": "",
		"charge_timer": 0.0,
		"charge_dir": Vector2.ZERO,
		"teleg_from": Vector2.ZERO,
		"teleg_to": Vector2.ZERO,
		"teleg_circle_radius": 0.0,
		"pattern_toggle": false,
		"minion_spawns": 0,
	}


static func mutate_live(u: Dictionary) -> void:
	if bool(u.get("mutated_live", false)) or bool(u.get("is_boss", false)) or bool(u.get("is_elite", false)):
		return
	var ratio := clampf(float(u.hp) / maxf(float(u.max_hp), 1.0), 0.05, 1.0)
	u["mutated_live"] = true
	u["is_aberration"] = true
	u["max_hp"] = float(u.max_hp) * 1.45
	u["hp"] = maxf(float(u.max_hp) * ratio, 1.0)
	u["move_speed"] = float(u.move_speed) * 1.18
	u["bullet_damage"] = int(round(float(u.bullet_damage) * 1.25))
	u["contact_damage"] = int(round(float(u.contact_damage) * 1.25))
	u["sprite_scale"] = float(u.sprite_scale) * 1.22
	u["radius"] = float(u.radius) * 1.18
	u["name"] = "【异化】" + str(u.name)


static func step_enemy(u: Dictionary, player_pos: Vector2, dt: float, arena: Object) -> void:
	if float(u.hp) <= 0.0:
		return
	if float(u.flash_timer) > 0.0:
		u["flash_timer"] = maxf(float(u.flash_timer) - dt, 0.0)
	if float(u.get("armor_broken_timer", 0.0)) > 0.0:
		u["armor_broken_timer"] = maxf(float(u.armor_broken_timer) - dt, 0.0)
	var cur_arm := float(u.get("armor", 0.0))
	if float(u.get("prev_armor", 0.0)) > 0.5 and cur_arm <= 0.5:
		u["armor_broken_timer"] = 0.55
	u["prev_armor"] = cur_arm
	if float(u.corrupt_cd) > 0.0:
		u["corrupt_cd"] = maxf(float(u.corrupt_cd) - dt, 0.0)
	if float(u.get("phase_invuln_timer", 0.0)) > 0.0:
		u["phase_invuln_timer"] = maxf(float(u.phase_invuln_timer) - dt, 0.0)
	if float(u.slow_timer) > 0.0:
		u["slow_timer"] = maxf(float(u.slow_timer) - dt, 0.0)
		if float(u.slow_timer) <= 0.0:
			u["slow_ratio"] = 0.0
	var is_frozen := false
	if float(u.get("freeze_timer", 0.0)) > 0.0:
		u["freeze_timer"] = maxf(float(u.freeze_timer) - dt, 0.0)
		is_frozen = true
		if not bool(u.is_boss):
			u["vel"] = Vector2.ZERO
			return

	# Exposure decay/rise (0.10s rapid activation inside Spell Light Zones)
	if bool(u.lit_this_frame):
		u["exposed_time"] = minf(float(u.exposed_time) + dt, 1.5)
	else:
		u["exposed_time"] = maxf(float(u.exposed_time) - dt * 1.4, 0.0)
	u["exposed"] = float(u.exposed_time) >= 0.10
	u["lit_this_frame"] = false

	# Active charge movement
	if float(u.charge_timer) > 0.0:
		u["charge_timer"] = maxf(float(u.charge_timer) - dt, 0.0)
		var cspd := 460.0 if str(u.ai_pattern) == "line_charge" else 360.0
		u["vel"] = (u.charge_dir as Vector2) * cspd
		if float(u.charge_timer) <= 0.0:
			u["teleg_from"] = Vector2.ZERO
			u["teleg_to"] = Vector2.ZERO
		return

	# Active telegraph windup
	if float(u.windup_timer) > 0.0:
		u["windup_timer"] = maxf(float(u.windup_timer) - dt, 0.0)
		var wk := str(u.get("windup_kind", ""))
		if wk != "fan_charge" and wk != "orb_charge":
			u["vel"] = Vector2.ZERO
		if float(u.windup_timer) <= 0.0:
			_fire_windup(u, player_pos, arena)
		if wk != "fan_charge" and wk != "orb_charge":
			return

	var to_player := player_pos - (u.pos as Vector2)
	var dist := to_player.length()
	var dir := to_player / maxf(dist, 0.001)
	u["facing"] = dir

	var pat := str(u.ai_pattern)
	var use_sec := false
	if str(u.secondary_pattern) != "":
		if bool(u.is_boss) and float(u.hp) <= float(u.max_hp) * 0.60 and bool(u.pattern_toggle):
			use_sec = true
		elif (bool(u.is_elite) or bool(u.is_aberration)) and bool(u.pattern_toggle):
			use_sec = true
	if use_sec:
		pat = str(u.secondary_pattern)
		var eid := str(u.id)
		if bool(u.is_boss):
			if eid == "boss_floor1_stage10":
				pat = "boss_key_spiral"
			elif eid == "boss_long_table_master":
				pat = "boss_table_tide"
			elif eid == "boss_seated_below" or eid.begins_with("outer_god_"):
				pat = "boss_abyss_gaze"

	var passive_exp_slow := clampf(float(arena.get("_passive_exposed_slow")) if arena != null else 0.0, 0.0, 0.55)
	var eff_slow := maxf(float(u.slow_ratio), passive_exp_slow if bool(u.exposed) else 0.0)
	var spd := float(u.move_speed) * (1.0 - eff_slow) * (0.40 if is_frozen else 1.0)
	if pat == "dark_stalker":
		if bool(u.exposed):
			spd *= 0.65
		else:
			spd *= 1.35

	# Movement by pattern role
	var desired_vel := dir * spd
	match pat:
		"fan_shot", "ring_shot", "homing_orb", "poison_pool":
			if dist < 175.0:
				desired_vel = -dir * spd * 0.65
			elif dist < 275.0:
				var tangent := Vector2(-dir.y, dir.x) * (1.0 if int(u.uid) % 2 == 0 else -1.0)
				desired_vel = tangent * spd * 0.72
		"summoner":
			if dist < 240.0:
				desired_vel = -dir * spd * 0.75
			elif dist < 340.0:
				desired_vel = Vector2(-dir.y, dir.x) * spd * 0.45
		"dark_stalker":
			var flank := (dir + Vector2(-dir.y, dir.x) * (0.65 if int(u.uid) % 2 == 0 else -0.65)).normalized()
			desired_vel = flank * spd
		_:
			desired_vel = dir * spd

	u["vel"] = desired_vel
	var act_dt := dt * (1.0 - clampf(eff_slow, 0.0, 0.65))
	u["cd_timer"] = float(u.cd_timer) - act_dt
	if float(u.cd_timer) <= 0.0:
		_trigger_pattern(u, pat, player_pos, dist, dir, arena)


static func _trigger_pattern(u: Dictionary, pat: String, player_pos: Vector2, dist: float, dir: Vector2, arena: Object) -> void:
	var mutated_mul := 0.80 if bool(u.mutated_live) else 1.0
	u["pattern_toggle"] = not bool(u.pattern_toggle)
	match pat:
		"melee_lunge":
			if dist <= 185.0:
				u["windup_kind"] = "lunge"
				u["windup_timer"] = 0.42
				u["charge_dir"] = dir
				u["teleg_from"] = u.pos
				u["teleg_to"] = (u.pos as Vector2) + dir * 145.0
				u["cd_timer"] = 1.85 * mutated_mul
			else:
				u["cd_timer"] = 0.35
		"line_charge":
			if dist <= 360.0:
				u["windup_kind"] = "charge"
				u["windup_timer"] = 0.65
				u["charge_dir"] = dir
				u["teleg_from"] = u.pos
				u["teleg_to"] = (u.pos as Vector2) + dir * 270.0
				u["cd_timer"] = 2.5 * mutated_mul
			else:
				u["cd_timer"] = 0.4
		"fan_shot":
			u["windup_kind"] = "fan_charge"
			u["windup_timer"] = 0.30
			u["charge_dir"] = dir
			u["cd_timer"] = 1.85 * mutated_mul
		"ring_shot":
			var count := 12 if bool(u.is_boss) else (9 if bool(u.is_elite) or bool(u.mutated_live) else 8)
			var offset := 0.25 if bool(u.pattern_toggle) else 0.0
			for i in count:
				var angle := offset + TAU * float(i) / float(count)
				arena.spawn_enemy_bullet(u.pos, Vector2.RIGHT.rotated(angle), float(u.bullet_speed) * 0.90, int(u.bullet_damage), Color("ff9e5e"), false)
			u["cd_timer"] = 2.35 * mutated_mul
		"homing_orb":
			u["windup_kind"] = "orb_charge"
			u["windup_timer"] = 0.30
			u["charge_dir"] = dir
			u["cd_timer"] = 2.45 * mutated_mul
		"poison_pool":
			u["windup_kind"] = "pool"
			u["windup_timer"] = 0.55
			u["teleg_to"] = player_pos
			u["teleg_circle_radius"] = 62.0 if not bool(u.mutated_live) else 76.0
			u["cd_timer"] = 3.1 * mutated_mul
		"shield_guard":
			# Shield enemy periodically fires 2 short bolts while guarding
			arena.spawn_enemy_bullet(u.pos, dir.rotated(-0.14), float(u.bullet_speed) * 0.85, int(u.bullet_damage), Color("9cc4ff"), false)
			arena.spawn_enemy_bullet(u.pos, dir.rotated(0.14), float(u.bullet_speed) * 0.85, int(u.bullet_damage), Color("9cc4ff"), false)
			u["cd_timer"] = 2.1 * mutated_mul
		"summoner":
			if int(u.minion_spawns) < 4:
				u["windup_kind"] = "summon"
				u["windup_timer"] = 1.0
				var arena_rng = arena.get("rng") if arena != null else null
				var rx := (arena_rng as RandomNumberGenerator).randf_range(-70.0, 70.0) if arena_rng is RandomNumberGenerator else 0.0
				var ry := (arena_rng as RandomNumberGenerator).randf_range(-70.0, 70.0) if arena_rng is RandomNumberGenerator else 0.0
				u["teleg_to"] = (u.pos as Vector2) + Vector2(rx, ry)
				u["teleg_circle_radius"] = 34.0
			else:
				arena.spawn_enemy_bullet(u.pos, dir, float(u.bullet_speed), int(u.bullet_damage), Color("b784ff"), false)
			u["cd_timer"] = 3.6 * mutated_mul
		"death_split", "dark_stalker":
			if dist < 240.0:
				arena.spawn_enemy_bullet(u.pos, dir, float(u.bullet_speed) * 1.05, int(u.bullet_damage), Color("ff6e66"), false)
			u["cd_timer"] = 1.95 * mutated_mul
		"boss_key_spiral":
			var base_a2 := dir.angle()
			for arm in 6:
				var ang := base_a2 + TAU * float(arm) / 6.0
				arena.spawn_enemy_bullet(u.pos, Vector2.RIGHT.rotated(ang), float(u.bullet_speed) * 0.92, int(u.bullet_damage) + 2, Color("ffd369"), false)
				arena.spawn_enemy_bullet(u.pos, Vector2.RIGHT.rotated(ang + 0.22), float(u.bullet_speed) * 0.78, int(u.bullet_damage), Color("ff9e5e"), false)
			u["cd_timer"] = 1.65
		"boss_table_tide":
			var perp := Vector2(-dir.y, dir.x)
			for off in [-95.0, 0.0, 95.0]:
				arena.spawn_poison_pool(player_pos + perp * float(off), 64.0, maxi(int(u.bullet_damage) - 1, 6))
			for j in 5:
				var f := (float(j) / 4.0) - 0.5
				arena.spawn_enemy_bullet(u.pos, dir.rotated(f * 0.85), float(u.bullet_speed), int(u.bullet_damage), Color("88d86b"), false)
			u["cd_timer"] = 2.6
		"boss_abyss_gaze":
			u["windup_kind"] = "laser"
			u["windup_timer"] = 0.75
			u["charge_dir"] = dir
			u["teleg_from"] = u.pos
			u["teleg_to"] = (u.pos as Vector2) + dir * 720.0
			u["cd_timer"] = 2.7


static func _fire_windup(u: Dictionary, _player_pos: Vector2, arena: Object) -> void:
	var kind := str(u.windup_kind)
	u["windup_kind"] = ""
	if kind == "lunge":
		u["charge_timer"] = 0.24
	elif kind == "charge":
		u["charge_timer"] = 0.42
	elif kind == "fan_charge":
		var fdir := (u.charge_dir as Vector2).normalized()
		if fdir.length_squared() < 0.01:
			fdir = (u.facing as Vector2).normalized()
		var count := 5 if (bool(u.is_boss) or bool(u.is_elite) or bool(u.mutated_live)) else 3
		var spread := 0.72
		var base_a := fdir.angle()
		for i in count:
			var frac := (float(i) / float(maxi(count - 1, 1))) - 0.5
			var angle := base_a + frac * spread
			arena.spawn_enemy_bullet(u.pos, Vector2.RIGHT.rotated(angle), float(u.bullet_speed), int(u.bullet_damage), Color("ff6e66"), false)
	elif kind == "orb_charge":
		var odir := (u.charge_dir as Vector2).normalized()
		if odir.length_squared() < 0.01:
			odir = (u.facing as Vector2).normalized()
		arena.spawn_enemy_bullet(u.pos, odir, float(u.bullet_speed) * 0.72, int(u.bullet_damage) + 2, Color("d475ff"), true)
	elif kind == "laser":
		var bdir := (u.charge_dir as Vector2).normalized()
		if arena.has_method("spawn_laser_beam"):
			arena.spawn_laser_beam(u.pos as Vector2, bdir, 720.0, int(u.bullet_damage) + 5)
		u["teleg_from"] = Vector2.ZERO
		u["teleg_to"] = Vector2.ZERO
	elif kind == "pool":
		arena.spawn_poison_pool(u.teleg_to as Vector2, float(u.teleg_circle_radius), maxi(int(u.bullet_damage) - 2, 4))
		u["teleg_circle_radius"] = 0.0
	elif kind == "summon":
		arena.spawn_summoned_minion(u.teleg_to as Vector2, int(u.floor_num))
		u["minion_spawns"] = int(u.minion_spawns) + 2
		u["teleg_circle_radius"] = 0.0
