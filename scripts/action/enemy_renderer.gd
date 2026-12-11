class_name EnemyRenderer
extends RefCounted

const INK := Color("0d1018")
const SHADOW_COL := Color(0.03, 0.04, 0.08, 0.42)


static func resolve_model(e: Dictionary) -> String:
	var vm := str(e.get("visual_model", ""))
	if vm != "":
		return vm
	var eid := str(e.get("id", ""))
	if eid.begins_with("outer_god_clock"):
		return "outer_god_clock"
	if eid.begins_with("outer_god_salt"):
		return "outer_god_sea"
	if eid.begins_with("outer_god_hollow"):
		return "outer_god_choir"
	if eid == "boss_floor1_stage10":
		return "boss_landlord"
	if eid == "boss_long_table_master":
		return "boss_table"
	if eid == "boss_seated_below":
		return "boss_seated"
	if "white_glove" in eid:
		return "elite_tophat"
	if "plate_steward" in eid:
		return "elite_priest"
	if "empty_cuff" in eid:
		return "elite_yellow_mc"
	var pat := str(e.get("ai_pattern", "melee_lunge"))
	match pat:
		"melee_lunge":
			return "deep_one"
		"dark_stalker":
			return "shadow_stalker"
		"shield_guard":
			return "shell_shield"
		"fan_shot":
			return "lantern_cultist"
		"homing_orb":
			return "floating_eye"
		"poison_pool":
			return "bloated_bile"
		"summoner":
			return "insect_priest"
		"death_split":
			return "splitting_worm"
		"line_charge":
			return "long_limb_charger"
		_:
			return "deep_one"


static func _outlined_poly(c: CanvasItem, pts: PackedVector2Array, fill: Color, outline_w := 2.2, outline_col := INK) -> void:
	c.draw_colored_polygon(pts, fill)
	if pts.size() >= 3:
		var closed := pts.duplicate()
		closed.append(pts[0])
		c.draw_polyline(closed, outline_col, outline_w, true)


static func _outlined_circle(c: CanvasItem, center: Vector2, rad: float, fill: Color, outline_w := 2.0, outline_col := INK) -> void:
	c.draw_circle(center, rad, fill)
	c.draw_arc(center, rad, 0.0, TAU, 24, outline_col, outline_w, true)


static func _outlined_capsule(c: CanvasItem, a: Vector2, b: Vector2, width: float, fill: Color, outline_col := INK) -> void:
	c.draw_line(a, b, outline_col, width + 3.4, true)
	c.draw_line(a, b, fill, width, true)
	c.draw_circle(a, width * 0.5, fill)
	c.draw_circle(b, width * 0.5, fill)


static func draw_investigator(c: CanvasItem, pos: Vector2, aim_dir: Vector2, vel: Vector2, t: float, berserk: bool, invuln: bool, origin_id := "") -> void:
	var moving := vel.length_squared() > 100.0
	var bob := sin(t * 14.0) * 2.2 if moving else sin(t * 2.4) * 0.8
	var face := 1.0 if aim_dir.x >= 0.0 else -1.0
	var p := pos + Vector2(0.0, bob)
	var sc := 1.15 if berserk else 1.0
	var alpha := 0.50 if invuln else 1.0

	var coat_col := Color("6e563f")
	var trim_col := Color("a88966")
	var hat_col := Color("3b302a")
	if origin_id == "origin_innsmouth_detective":
		coat_col = Color("4f5d6e")
		trim_col = Color("869ab0")
		hat_col = Color("2a323d")
	elif origin_id == "origin_mu_folklorist":
		coat_col = Color("5a4b6b")
		trim_col = Color("b79d76")
		hat_col = Color("2f263b")
	elif origin_id == "origin_arkham_escapee":
		coat_col = Color("7d877f")
		trim_col = Color("c5cbbe")
		hat_col = Color("474f48")
	if berserk:
		coat_col = Color("8e2948")
		trim_col = Color("ff6b8b")
		hat_col = Color("401424")
	coat_col.a = alpha
	trim_col.a = alpha
	hat_col.a = alpha
	var ink := Color(INK.r, INK.g, INK.b, alpha)

	# Ground shadow
	c.draw_circle(pos + Vector2(0, 12.0 * sc), 13.0 * sc, SHADOW_COL)

	# Trenchcoat torso
	var coat := PackedVector2Array([
		p + Vector2(-9.0 * sc, -5.0 * sc),
		p + Vector2(9.0 * sc, -5.0 * sc),
		p + Vector2(12.5 * sc, 13.0 * sc),
		p + Vector2(-12.5 * sc, 13.0 * sc),
	])
	_outlined_poly(c, coat, coat_col, 2.2, ink)
	# Scarf / lapel highlight
	var lapel := PackedVector2Array([
		p + Vector2(-5.5 * sc, -5.0 * sc),
		p + Vector2(5.5 * sc, -5.0 * sc),
		p + Vector2(face * 2.0 * sc, 5.0 * sc),
	])
	_outlined_poly(c, lapel, trim_col, 1.4, ink)

	# Arm & apparatus silhouette pointing at aim_dir
	var adir := aim_dir.normalized()
	_outlined_capsule(c, p + Vector2(face * 4.0 * sc, 0.0), p + adir * (17.0 * sc), 4.6 * sc, trim_col, ink)
	c.draw_circle(p + adir * (18.5 * sc), 2.5 * sc, Color("ffd369", alpha))

	# Head + Fedora Hat
	_outlined_circle(c, p + Vector2(0.0, -10.5 * sc), 6.8 * sc, Color("dfd2bf", alpha), 2.0, ink)
	# Eyes facing aim direction
	var eye_c := Color("ff4f6e", alpha) if berserk else Color("fff4d6", alpha)
	c.draw_circle(p + Vector2(face * 3.2 * sc, -11.0 * sc), 1.6 * sc, eye_c)
	# Hat brim & crown
	var brim := PackedVector2Array([
		p + Vector2(-11.0 * sc, -14.5 * sc),
		p + Vector2(11.0 * sc, -14.5 * sc),
		p + Vector2(8.5 * sc, -12.0 * sc),
		p + Vector2(-8.5 * sc, -12.0 * sc),
	])
	var crown := PackedVector2Array([
		p + Vector2(-6.8 * sc, -14.5 * sc),
		p + Vector2(-4.8 * sc, -21.0 * sc),
		p + Vector2(4.8 * sc, -21.0 * sc),
		p + Vector2(6.8 * sc, -14.5 * sc),
	])
	_outlined_poly(c, crown, hat_col, 1.8, ink)
	_outlined_poly(c, brim, hat_col.darkened(0.15), 1.8, ink)


static func draw_enemy(c: CanvasItem, e: Dictionary, t: float) -> void:
	var pos := e.pos as Vector2
	var facing := (e.facing as Vector2).normalized()
	if facing.length_squared() < 0.01:
		facing = Vector2.LEFT
	var face := 1.0 if facing.x >= 0.0 else -1.0
	var vel := e.vel as Vector2
	var moving := vel.length_squared() > 50.0
	var bob := sin(t * 10.5 + float(int(e.uid))) * 2.0 if moving else sin(t * 2.6 + float(int(e.uid))) * 0.9
	var model := resolve_model(e)
	var sc := clampf(float(e.get("sprite_scale", 1.0)), 0.65, 2.2)
	var is_ab := bool(e.get("mutated_live", false)) or bool(e.get("is_aberration", false))
	var is_min := bool(e.get("is_minion", false))
	var exposed := bool(e.get("exposed", false))
	var flash := float(e.get("flash_timer", 0.0)) > 0.0
	var frozen := float(e.get("freeze_timer", 0.0)) > 0.0
	var w_kind := str(e.get("windup_kind", ""))
	var w_t := float(e.get("windup_timer", 0.0))

	# Stalker cloak transparency when unexposed in darkness
	var alpha := 1.0
	if model == "shadow_stalker" and not exposed and not flash:
		alpha = 0.34

	var p := pos + Vector2(0.0, bob)
	c.draw_circle(pos + Vector2(0.0, 14.0 * sc), 14.0 * sc, Color(0.02, 0.03, 0.06, 0.44 * alpha))

	var ink := Color(INK.r, INK.g, INK.b, alpha)
	var tint_mod := func(col: Color) -> Color:
		var out := col
		if frozen:
			out = out.lerp(Color("7fdcff"), 0.55)
		elif is_ab:
			out = out.lerp(Color("a252d6"), 0.36)
		elif not exposed:
			out = out.darkened(0.18)
		if flash:
			out = Color(1.0, 0.96, 0.92, 1.0)
		out.a = alpha
		return out

	match model:
		"deep_one":
			# Wide hunched shoulders, dorsal fin & heavy claws; 45-deg lunge lean during windup
			var lean := face * (0.45 if (w_kind == "lunge" and w_t > 0.0) else 0.10)
			var torso_top := p + Vector2(lean * 18.0 * sc, -7.0 * sc)
			var body := PackedVector2Array([
				torso_top + Vector2(-12.0 * sc, 0.0),
				torso_top + Vector2(12.0 * sc, 0.0),
				p + Vector2(9.0 * sc, 14.0 * sc),
				p + Vector2(-9.0 * sc, 14.0 * sc),
			])
			# Dorsal ridge
			var fin := PackedVector2Array([
				torso_top + Vector2(-face * 3.0 * sc, -3.0 * sc),
				torso_top + Vector2(-face * 13.0 * sc, -13.0 * sc),
				torso_top + Vector2(-face * 11.0 * sc, 4.0 * sc),
			])
			_outlined_poly(c, fin, tint_mod.call(Color("2f7a6d")), 2.0, ink)
			_outlined_poly(c, body, tint_mod.call(Color("3c6e63")), 2.2, ink)
			# Heavy clawed arm reaching forward
			var claw_end := torso_top + Vector2(face * 19.0 * sc, 4.0 * sc)
			_outlined_capsule(c, torso_top + Vector2(face * 6.0 * sc, 2.0 * sc), claw_end, 5.2 * sc, tint_mod.call(Color("4f8c7d")), ink)
			for ci in [-1, 0, 1]:
				c.draw_line(claw_end, claw_end + Vector2(face * 6.5 * sc, float(ci) * 3.5 * sc), Color("d9e4d7", alpha), 1.8, true)
			_outlined_circle(c, torso_top + Vector2(face * 4.0 * sc, -6.0 * sc), 7.2 * sc, tint_mod.call(Color("528b78")), 2.0, ink)
			c.draw_circle(torso_top + Vector2(face * 7.5 * sc, -7.0 * sc), 2.3 * sc, Color("ffd966", alpha))

		"shadow_stalker":
			# Slender hooded cloak & flowing cape; eerie smoke in dark, sharp ghostly eyes in light
			var sway := sin(t * 7.0 + float(int(e.uid))) * 3.5 * sc
			var cloak := PackedVector2Array([
				p + Vector2(0.0, -17.0 * sc),
				p + Vector2(10.0 * sc, -2.0 * sc),
				p + Vector2(14.0 * sc + sway, 15.0 * sc),
				p + Vector2(0.0, 11.0 * sc),
				p + Vector2(-14.0 * sc + sway, 15.0 * sc),
				p + Vector2(-10.0 * sc, -2.0 * sc),
			])
			_outlined_poly(c, cloak, tint_mod.call(Color("272d44")), 2.0, ink)
			var hood := PackedVector2Array([
				p + Vector2(0.0, -22.0 * sc),
				p + Vector2(8.0 * sc, -9.0 * sc),
				p + Vector2(-8.0 * sc, -9.0 * sc),
			])
			_outlined_poly(c, hood, tint_mod.call(Color("1c2032")), 2.0, ink)
			var eye_col := Color("f0f7ff") if exposed else Color("ff5c7a", 0.85)
			c.draw_circle(p + Vector2(face * 2.5 * sc - 2.2 * sc, -13.0 * sc), 2.1 * sc, eye_col)
			c.draw_circle(p + Vector2(face * 2.5 * sc + 2.2 * sc, -13.0 * sc), 2.1 * sc, eye_col)

		"shell_shield":
			# Wide armored frame + huge bone/iron riveted front shield; shield shatter burst when broken
			var arm_col: Color = tint_mod.call(Color("525e72"))
			var body := PackedVector2Array([
				p + Vector2(-13.0 * sc, -11.0 * sc),
				p + Vector2(13.0 * sc, -11.0 * sc),
				p + Vector2(11.0 * sc, 14.0 * sc),
				p + Vector2(-11.0 * sc, 14.0 * sc),
			])
			_outlined_poly(c, body, arm_col, 2.3, ink)
			_outlined_circle(c, p + Vector2(0.0, -14.0 * sc), 7.5 * sc, tint_mod.call(Color("7b869b")), 2.0, ink)
			c.draw_line(p + Vector2(-4.0 * sc, -14.0 * sc), p + Vector2(4.0 * sc, -14.0 * sc), Color("ff9e5e", alpha), 2.2, true)
			var has_armor := float(e.get("armor", 0.0)) > 0.5 and not exposed
			var ab_t := float(e.get("armor_broken_timer", 0.0))
			if has_armor:
				var sh_x := face * 14.0 * sc
				var shield := PackedVector2Array([
					p + Vector2(sh_x - face * 3.0 * sc, -14.0 * sc),
					p + Vector2(sh_x + face * 5.0 * sc, -11.0 * sc),
					p + Vector2(sh_x + face * 5.0 * sc, 12.0 * sc),
					p + Vector2(sh_x - face * 3.0 * sc, 15.0 * sc),
				])
				_outlined_poly(c, shield, tint_mod.call(Color("b6c4d9")), 2.2, ink)
				c.draw_circle(p + Vector2(sh_x + face * 1.5 * sc, -6.0 * sc), 1.8 * sc, Color("445066", alpha))
				c.draw_circle(p + Vector2(sh_x + face * 1.5 * sc, 6.0 * sc), 1.8 * sc, Color("445066", alpha))
			elif ab_t > 0.0:
				var u := clampf(ab_t / 0.55, 0.0, 1.0)
				for k in 5:
					var ang := (float(k) - 2.0) * 0.45 + (0.0 if face > 0.0 else PI)
					var sp_p := p + Vector2.RIGHT.rotated(ang) * ((1.0 - u) * 26.0 + 12.0) * sc
					var shard := PackedVector2Array([sp_p + Vector2(-3, -3), sp_p + Vector2(4, 0), sp_p + Vector2(-1, 4)])
					c.draw_colored_polygon(shard, Color("cce2ff", u))

		"lantern_cultist":
			# Tall robed acolyte raising an angled crimson lantern; flares brightly 0.3s before fan shot
			var robe := PackedVector2Array([
				p + Vector2(-6.5 * sc, -13.0 * sc),
				p + Vector2(6.5 * sc, -13.0 * sc),
				p + Vector2(11.5 * sc, 15.0 * sc),
				p + Vector2(-11.5 * sc, 15.0 * sc),
			])
			_outlined_poly(c, robe, tint_mod.call(Color("3c243a")), 2.2, ink)
			_outlined_circle(c, p + Vector2(0.0, -17.0 * sc), 6.2 * sc, tint_mod.call(Color("5b334f")), 2.0, ink)
			var l_hand := p + Vector2(face * 13.0 * sc, -14.0 * sc)
			_outlined_capsule(c, p + Vector2(face * 5.0 * sc, -7.0 * sc), l_hand, 3.6 * sc, tint_mod.call(Color("68405a")), ink)
			var lantern_pos := l_hand + Vector2(face * 3.0 * sc, 5.0 * sc)
			c.draw_line(l_hand, lantern_pos, ink, 1.6, true)
			var flare := (w_kind == "fan_charge" and w_t > 0.0)
			var glow_r := (16.0 if flare else 8.5) * sc
			c.draw_circle(lantern_pos, glow_r, Color(1.0, 0.28, 0.36, 0.38 if flare else 0.20))
			_outlined_poly(c, PackedVector2Array([
				lantern_pos + Vector2(-4.0 * sc, -5.0 * sc),
				lantern_pos + Vector2(4.0 * sc, -5.0 * sc),
				lantern_pos + Vector2(5.0 * sc, 5.0 * sc),
				lantern_pos + Vector2(-5.0 * sc, 5.0 * sc),
			]), Color("ff5c72") if flare else Color("9e2c40"), 1.8, ink)

		"floating_eye":
			# Levitating pale giant eyeball with trailing nerve tendrils; pupil pinpoints 0.3s before homing shot
			var hover := sin(t * 4.5 + float(int(e.uid))) * 4.0 * sc
			var ep := p + Vector2(0.0, -5.0 * sc + hover)
			for ti in 5:
				var ox := (float(ti) - 2.0) * 4.2 * sc
				var sw := sin(t * 7.5 + float(ti) + float(int(e.uid))) * 3.5 * sc
				c.draw_line(ep + Vector2(ox * 0.6, 8.0 * sc), ep + Vector2(ox + sw, 21.0 * sc), tint_mod.call(Color("9478a6")), 2.4 * sc, true)
			_outlined_circle(c, ep, 13.0 * sc, tint_mod.call(Color("ece7f2")), 2.4, ink)
			var pinch := 0.55 if (w_kind == "orb_charge" and w_t > 0.0) else 1.0
			var pup_pos := ep + facing * (4.2 * sc)
			c.draw_circle(pup_pos, 6.2 * sc, tint_mod.call(Color("9a42c8")))
			c.draw_circle(pup_pos, 3.2 * sc * pinch, Color("14081f"))
			c.draw_circle(pup_pos + Vector2(-1.4 * sc, -1.4 * sc), 1.4 * sc, Color("fff4f8", alpha))

		"bloated_bile":
			# Heavy sagging spherical mass with pulsing pustules on back
			var pulse := 1.0 + 0.08 * sin(t * 6.0 + float(int(e.uid)))
			_outlined_circle(c, p + Vector2(0.0, 3.0 * sc), 14.5 * sc * pulse, tint_mod.call(Color("4c633b")), 2.4, ink)
			_outlined_circle(c, p + Vector2(face * 3.0 * sc, -10.0 * sc), 7.5 * sc, tint_mod.call(Color("5d7548")), 2.0, ink)
			for b_off in [Vector2(-7.0, -3.0), Vector2(6.0, -5.0), Vector2(-2.0, 7.0)]:
				var bp := p + (b_off as Vector2) * sc
				_outlined_circle(c, bp, (3.6 + 0.6 * sin(t * 8.0 + bp.x)) * sc, Color("b8326a", alpha), 1.4, ink)

		"insect_priest":
			# High bone crown + orbiting runes; arms raised wide when summoning
			var is_sum := (w_kind == "summon" and w_t > 0.0)
			var body := PackedVector2Array([
				p + Vector2(-7.0 * sc, -11.0 * sc),
				p + Vector2(7.0 * sc, -11.0 * sc),
				p + Vector2(12.0 * sc, 15.0 * sc),
				p + Vector2(-12.0 * sc, 15.0 * sc),
			])
			_outlined_poly(c, body, tint_mod.call(Color("3f4d3b")), 2.2, ink)
			var arm_y := -21.0 * sc if is_sum else -4.0 * sc
			_outlined_capsule(c, p + Vector2(-7.0 * sc, -9.0 * sc), p + Vector2(-15.0 * sc, arm_y), 3.4 * sc, tint_mod.call(Color("596d54")), ink)
			_outlined_capsule(c, p + Vector2(7.0 * sc, -9.0 * sc), p + Vector2(15.0 * sc, arm_y), 3.4 * sc, tint_mod.call(Color("596d54")), ink)
			# Tall jagged bone crown
			var crown := PackedVector2Array([
				p + Vector2(-6.5 * sc, -13.0 * sc),
				p + Vector2(-4.5 * sc, -25.0 * sc),
				p + Vector2(0.0, -18.0 * sc),
				p + Vector2(4.5 * sc, -25.0 * sc),
				p + Vector2(6.5 * sc, -13.0 * sc),
			])
			_outlined_poly(c, crown, tint_mod.call(Color("d9cfb8")), 2.0, ink)
			for ri in 3:
				var ra := t * (3.2 if is_sum else 1.5) + float(ri) * TAU / 3.0
				var rp := p + Vector2.RIGHT.rotated(ra) * (20.0 * sc)
				c.draw_circle(rp, 2.6 * sc, Color("86efac", 0.90 if is_sum else 0.55))

		"splitting_worm":
			# Low segmented crawling worm; micro limbs when minion
			var seg_cnt := 2 if is_min else 4
			for si in range(seg_cnt - 1, -1, -1):
				var wave := sin(t * 10.0 + float(si) * 1.1) * 4.0 * sc
				var sp := p + Vector2(-facing.x * float(si) * 6.8 * sc, wave + 4.0 * sc)
				var srad := (8.5 - float(si) * 1.2) * sc
				_outlined_circle(c, sp, srad, tint_mod.call(Color("7d5b54").darkened(float(si) * 0.08)), 2.0, ink)
				if is_min or si % 2 == 1:
					c.draw_line(sp + Vector2(0, srad * 0.4), sp + Vector2(-5.0 * sc, srad + 4.0 * sc), ink, 1.8, true)
					c.draw_line(sp + Vector2(0, srad * 0.4), sp + Vector2(5.0 * sc, srad + 4.0 * sc), ink, 1.8, true)
			c.draw_circle(p + facing * (6.0 * sc) + Vector2(0, 3.0 * sc), 2.5 * sc, Color("ffb3ba", alpha))

		"long_limb_charger":
			# Low spider-like folded long limbs crouching forward
			var c_sc := 1.15 if (w_kind == "charge" and w_t > 0.0) else 1.0
			for side in [-1.0, 1.0]:
				for li in [-1.0, 1.0]:
					var hip := p + Vector2(side * 5.0 * sc, li * 3.0 * sc)
					var knee := hip + Vector2(side * 12.0 * sc * c_sc, -9.0 * sc + li * 4.0 * sc)
					var foot := hip + Vector2(side * 17.0 * sc * c_sc, 9.0 * sc + li * 5.0 * sc)
					c.draw_line(hip, knee, ink, 4.4 * sc, true)
					c.draw_line(knee, foot, ink, 4.0 * sc, true)
					c.draw_line(hip, knee, tint_mod.call(Color("66444a")), 2.2 * sc, true)
					c.draw_line(knee, foot, tint_mod.call(Color("7d525a")), 2.0 * sc, true)
			_outlined_circle(c, p, 8.5 * sc, tint_mod.call(Color("452b34")), 2.2, ink)
			c.draw_circle(p + facing * (5.0 * sc), 2.8 * sc, Color("ff4d6d", alpha))

		"elite_tophat":
			# 1.5x pale top-hatted concierge with clockwork lapel
			var robe := PackedVector2Array([
				p + Vector2(-11.0 * sc, -13.0 * sc),
				p + Vector2(11.0 * sc, -13.0 * sc),
				p + Vector2(15.0 * sc, 19.0 * sc),
				p + Vector2(-15.0 * sc, 19.0 * sc),
			])
			_outlined_poly(c, robe, tint_mod.call(Color("313548")), 2.4, ink)
			_outlined_circle(c, p + Vector2(0.0, -18.0 * sc), 8.2 * sc, tint_mod.call(Color("e6e2dc")), 2.2, ink)
			_outlined_poly(c, PackedVector2Array([
				p + Vector2(-12.0 * sc, -23.0 * sc),
				p + Vector2(12.0 * sc, -23.0 * sc),
				p + Vector2(9.0 * sc, -35.0 * sc),
				p + Vector2(-9.0 * sc, -35.0 * sc),
			]), tint_mod.call(Color("1c1f2b")), 2.2, ink)
			c.draw_circle(p + Vector2(face * 3.0 * sc, -18.0 * sc), 2.2 * sc, Color("ff4f5e", alpha))

		"elite_priest":
			# Deep sunken priest bearing ritual tray & floating sigil
			var robe := PackedVector2Array([
				p + Vector2(-11.0 * sc, -12.0 * sc),
				p + Vector2(11.0 * sc, -12.0 * sc),
				p + Vector2(16.0 * sc, 19.0 * sc),
				p + Vector2(-16.0 * sc, 19.0 * sc),
			])
			_outlined_poly(c, robe, tint_mod.call(Color("24474f")), 2.4, ink)
			_outlined_circle(c, p + Vector2(0.0, -18.0 * sc), 8.5 * sc, tint_mod.call(Color("7fb6b0")), 2.2, ink)
			c.draw_arc(p + Vector2(face * 13.0 * sc, 0.0), 8.0 * sc, 0.0, TAU, 16, Color("ffd369", alpha), 2.6, true)

		"elite_yellow_mc":
			# Yellow King faceless master of ceremonies with empty hanging sleeves & crown
			var cloak := PackedVector2Array([
				p + Vector2(-12.0 * sc, -14.0 * sc),
				p + Vector2(12.0 * sc, -14.0 * sc),
				p + Vector2(17.0 * sc, 20.0 * sc),
				p + Vector2(-17.0 * sc, 20.0 * sc),
			])
			_outlined_poly(c, cloak, tint_mod.call(Color("b88b2e")), 2.4, ink)
			_outlined_circle(c, p + Vector2(0.0, -19.0 * sc), 8.2 * sc, tint_mod.call(Color("dcd0b4")), 2.2, ink)
			var sigil := PackedVector2Array([
				p + Vector2(0.0, -31.0 * sc),
				p + Vector2(7.0 * sc, -25.0 * sc),
				p + Vector2(-7.0 * sc, -25.0 * sc),
			])
			_outlined_poly(c, sigil, Color("ffe082", alpha), 1.8, ink)

		"boss_landlord", "boss_table", "boss_seated", "outer_god_clock", "outer_god_sea", "outer_god_choir":
			# Large 1.7-2.0x Boss / Outer God silhouettes with distinct clockwork / crown / multi-limb base
			var base := PackedVector2Array([
				p + Vector2(-18.0 * sc, -14.0 * sc),
				p + Vector2(18.0 * sc, -14.0 * sc),
				p + Vector2(24.0 * sc, 22.0 * sc),
				p + Vector2(-24.0 * sc, 22.0 * sc),
			])
			var bcol := Color("4b3556") if model.begins_with("boss") else Color("2a1a42")
			_outlined_poly(c, base, tint_mod.call(bcol), 2.8, ink)
			# Floating halo / void crown
			c.draw_arc(p + Vector2(0.0, -24.0 * sc), 16.0 * sc, 0.0, TAU, 24, Color("ff9c42", alpha) if model.begins_with("boss") else Color("c384ff", alpha), 2.4, true)
			if model == "outer_god_clock" or model == "boss_landlord":
				var sw := sin(t * 4.0) * 14.0 * sc
				c.draw_line(p, p + Vector2(sw, 26.0 * sc), Color("ffd369", alpha), 2.8, true)
				_outlined_circle(c, p + Vector2(sw, 26.0 * sc), 5.0 * sc, Color("ffd369", alpha), 1.8, ink)
			elif model == "boss_table" or model == "outer_god_sea":
				for mi in 4:
					var mx := (float(mi) - 1.5) * 10.0 * sc
					c.draw_line(p + Vector2(mx, 8.0 * sc), p + Vector2(mx * 1.4, 26.0 * sc + sin(t * 6.0 + float(mi)) * 4.0 * sc), tint_mod.call(Color("66998a")), 4.0 * sc, true)
			_outlined_circle(c, p + Vector2(0.0, -18.0 * sc), 10.0 * sc, tint_mod.call(Color("cbbce0")), 2.4, ink)
			c.draw_circle(p + Vector2(0.0, -18.0 * sc), 4.0 * sc, Color("ff4f6e", alpha))

	# Aberration / live mutation overlay: glowing void tendrils, crimson veins & erratic extra limbs
	if is_ab:
		for ai in 3:
			var ang := t * 2.8 + float(ai) * TAU / 3.0 + float(int(e.uid))
			var tp0 := p + Vector2.RIGHT.rotated(ang) * (9.0 * sc)
			var tp1 := p + Vector2.RIGHT.rotated(ang + sin(t * 6.0 + float(ai)) * 0.35) * (20.0 * sc)
			c.draw_line(tp0, tp1, INK, 4.2, true)
			c.draw_line(tp0, tp1, Color("c384ff", alpha), 2.2, true)
			c.draw_circle(tp1, 2.2 * sc, Color("ff4f6e", alpha))
