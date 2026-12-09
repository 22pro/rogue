class_name ItemArt
extends RefCounted

# 为全部 205+ 秘仪载匣、槽内术式与被动遗物生成互不雷同的 24x24 克系像素图标并缓存。
static var _cache: Dictionary = {}
static var _empty_tex: Texture2D = null


static func clear_cache() -> void:
	_cache.clear()
	_empty_tex = null


static func empty_slot_texture() -> Texture2D:
	if _empty_tex != null:
		return _empty_tex
	var img := Image.create(24, 24, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var dim := Color("3b435a")
	for i in range(4, 20):
		if i % 3 != 0:
			img.set_pixel(i, 4, dim)
			img.set_pixel(i, 19, dim)
			img.set_pixel(4, i, dim)
			img.set_pixel(19, i, dim)
	for d in range(-2, 3):
		img.set_pixel(12 + d, 12, Color("5a6482"))
		img.set_pixel(12, 12 + d, Color("5a6482"))
	_empty_tex = ImageTexture.create_from_image(img)
	return _empty_tex


static func texture_for(item: Dictionary, kind := "link") -> Texture2D:
	if item.is_empty():
		return empty_slot_texture()
	var iid := str(item.get("id", "unknown"))
	var motif := str(item.get("icon_motif", ""))
	var rarity := str(item.get("rarity", "white"))
	var subkind := str(item.get("apparatus_type", item.get("spell_kind", "")))
	var ckey := "%s|%s|%s|%s|%s" % [kind, iid, motif, subkind, rarity]
	if _cache.has(ckey):
		return _cache[ckey] as Texture2D

	var resolved := motif if motif != "" else _infer_motif(item, kind, subkind)
	var pal := _palette_for(iid, kind, subkind, rarity, item)
	var canvas := Image.create(24, 24, false, Image.FORMAT_RGBA8)
	canvas.fill(Color(0, 0, 0, 0))

	_draw_motif(canvas, resolved, pal, _seed_of(iid))
	_apply_pixel_outline(canvas, pal.rarity_col, rarity)

	var tex := ImageTexture.create_from_image(canvas)
	_cache[ckey] = tex
	return tex


static func _seed_of(s: String) -> int:
	var h: int = 2166136261
	for i in s.length():
		h = int(((h ^ s.unicode_at(i)) * 16777619) & 0x7fffffff)
	return h


static func _infer_motif(item: Dictionary, kind: String, subkind: String) -> String:
	if kind == "weapon":
		match subkind:
			"revolver":
				return "gun_revolver"
			"lantern":
				return "lamp_kerosene"
			"gramophone":
				return "audio_gramophone"
			"specimen_box":
				return "box_specimen"
			"prism_box":
				return "prism_mirror"
		return "gun_revolver"
	if kind == "link":
		match subkind:
			"projectile":
				return "proj_bullet"
			"summon":
				return "sum_tentacle"
			"modifier":
				return "mod_prism"
			"trigger":
				return "trig_valve"
		return "proj_bullet"
	return "pas_amulet"


static func _palette_for(iid: String, kind: String, subkind: String, rarity: String, item: Dictionary) -> Dictionary:
	var h := _seed_of(iid)
	var rar_col := _rarity_col(rarity)
	var base := Color("c9d1dc")
	var accent := Color("f2d08b")
	if kind == "weapon":
		match subkind:
			"revolver":
				base = Color("b69d7e")
				accent = Color("f2d08b")
			"lantern":
				base = Color("8c7653")
				accent = Color("ffe082")
			"gramophone":
				base = Color("d19a52")
				accent = Color("ff9e5e")
			"specimen_box":
				base = Color("4f9482")
				accent = Color("8df0c8")
			"prism_box":
				base = Color("7ba6db")
				accent = Color("d5ecff")
	elif kind == "link":
		var col_hex := str(item.get("action_spec", {}).get("color", ""))
		if col_hex != "" and Color.html_is_valid(col_hex):
			accent = Color(col_hex)
			base = accent.darkened(0.28)
		else:
			match subkind:
				"projectile":
					base = Color("c9985e")
					accent = Color("ffd98e")
				"summon":
					base = Color("4b947f")
					accent = Color("8af0c4")
				"modifier":
					base = Color("6b94d9")
					accent = Color("bfe3ff")
				"trigger":
					base = Color("a669d1")
					accent = Color("f0b8ff")
	else:
		base = Color("9994a8")
		accent = rar_col.lightened(0.22)

	# Deterministic subtle hue/brightness shift per ID so every item is distinct
	var hue_shift := ((h % 13) - 6) * 0.014
	base = Color.from_hsv(fposmod(base.h + hue_shift, 1.0), clampf(base.s + 0.05, 0.15, 0.92), clampf(base.v, 0.42, 0.95))
	accent = Color.from_hsv(fposmod(accent.h - hue_shift * 0.7, 1.0), clampf(accent.s, 0.25, 0.95), clampf(accent.v, 0.65, 1.0))
	return {
		"base": base,
		"dark": base.darkened(0.42),
		"light": base.lightened(0.32),
		"accent": accent,
		"glow": accent.lightened(0.38),
		"rarity_col": rar_col,
	}


static func _rarity_col(r: String) -> Color:
	match r:
		"green":
			return Color("68cc7d")
		"blue", "rare":
			return Color("5ea8ff")
		"purple", "epic":
			return Color("c384ff")
		"orange":
			return Color("ff9c42")
		"red":
			return Color("ff4f5e")
		_:
			return Color("d8d2c5")


static func _px(img: Image, x: int, y: int, col: Color) -> void:
	if x >= 1 and x < 23 and y >= 1 and y < 23:
		img.set_pixel(x, y, col)


static func _rect(img: Image, x0: int, y0: int, w: int, h: int, col: Color) -> void:
	for y in range(y0, y0 + h):
		for x in range(x0, x0 + w):
			_px(img, x, y, col)


static func _disc(img: Image, cx: int, cy: int, rad: float, col: Color) -> void:
	var r2 := rad * rad
	for y in range(1, 23):
		for x in range(1, 23):
			var dx := float(x - cx)
			var dy := float(y - cy)
			if dx * dx + dy * dy <= r2:
				img.set_pixel(x, y, col)


static func _line(img: Image, x0: int, y0: int, x1: int, y1: int, col: Color) -> void:
	var steps := maxi(absi(x1 - x0), absi(y1 - y0))
	if steps == 0:
		_px(img, x0, y0, col)
		return
	for i in steps + 1:
		var t := float(i) / float(steps)
		_px(img, int(round(lerpf(float(x0), float(x1), t))), int(round(lerpf(float(y0), float(y1), t))), col)


static func _draw_motif(img: Image, motif: String, pal: Dictionary, h: int) -> void:
	var b: Color = pal.base
	var d: Color = pal.dark
	var l: Color = pal.light
	var a: Color = pal.accent
	var g: Color = pal.glow
	var v := h % 4

	match motif:
		# === WEAPONS / APPARATUSES ===
		"gun_revolver", "gun_needle":
			_rect(img, 5, 7, 13, 3, l)
			_rect(img, 5, 10, 8, 4, b)
			_rect(img, 8, 8, 4, 4, a) # cylinder
			_line(img, 4, 13, 7, 18, d)
			_line(img, 5, 13, 8, 18, b)
			_px(img, 18, 8, g if v % 2 == 0 else a)
			if motif == "gun_needle":
				_line(img, 17, 8, 21, 8, g)
		"gun_shotgun", "gun_carbine":
			_line(img, 3, 15, 19, 6, b)
			_line(img, 4, 16, 20, 7, l)
			_line(img, 3, 17, 9, 13, d)
			_rect(img, 11, 9, 3, 3, a)
			_px(img, 20, 6, g)
			if motif == "gun_carbine":
				_rect(img, 13, 6, 4, 2, a)
		"gun_sundial":
			_disc(img, 11, 11, 6.2, b)
			_disc(img, 11, 11, 4.2, d)
			_line(img, 11, 11, 19, 7, g)
			_line(img, 11, 5, 11, 17, a)
		"lamp_kerosene", "lamp_signal":
			_line(img, 9, 3, 14, 3, l)
			_rect(img, 8, 5, 8, 2, b)
			_rect(img, 7, 7, 10, 9, Color(0.18, 0.22, 0.30, 0.92))
			_rect(img, 8, 8, 8, 7, a)
			_disc(img, 12, 11, 2.3, g)
			_rect(img, 6, 16, 12, 3, d)
			if motif == "lamp_signal":
				_line(img, 17, 10, 21, 9, g)
				_line(img, 17, 12, 21, 13, g)
		"lamp_censer", "lamp_candelabra":
			if motif == "lamp_candelabra":
				_rect(img, 11, 8, 2, 11, b)
				_rect(img, 6, 11, 12, 2, b)
				for cx in [6, 12, 17]:
					_rect(img, cx, 7, 2, 4, l)
					_px(img, cx, 5, g)
					_px(img, cx + 1, 6, a)
				_rect(img, 8, 19, 8, 2, d)
			else:
				_line(img, 12, 3, 12, 7, l)
				_disc(img, 12, 13, 5.2, b)
				_rect(img, 8, 11, 8, 3, a)
				_px(img, 10, 6, g)
				_px(img, 14, 5, g)
		"audio_gramophone", "audio_choir":
			_rect(img, 5, 15, 12, 5, d)
			_rect(img, 6, 14, 10, 2, b)
			_line(img, 9, 14, 11, 9, l)
			_disc(img, 15, 8, 5.0, a)
			_disc(img, 15, 8, 2.5, d)
			_px(img, 16, 7, g)
			if motif == "audio_choir":
				_px(img, 20, 6, g)
				_px(img, 20, 10, g)
		"audio_organ", "audio_bell", "audio_metronome", "audio_harp":
			if motif == "audio_organ":
				for i in 5:
					var ph := 7 + (i % 3) * 2 + (i / 2)
					_rect(img, 5 + i * 3, 18 - ph, 2, ph, a if i % 2 == 0 else l)
				_rect(img, 4, 17, 16, 3, d)
			elif motif == "audio_harp":
				_line(img, 6, 5, 6, 19, b)
				_line(img, 6, 5, 17, 8, a)
				_line(img, 17, 8, 12, 19, b)
				_rect(img, 5, 18, 10, 2, d)
				for sx in [9, 11, 13]:
					_line(img, sx, 7, sx, 18, g)
			elif motif == "audio_metronome":
				_line(img, 12, 4, 6, 19, d)
				_line(img, 12, 4, 18, 19, d)
				_rect(img, 6, 17, 12, 3, b)
				_line(img, 12, 17, 17, 7, g)
				_rect(img, 14, 9, 3, 3, a)
			else:
				_disc(img, 12, 10, 4.5, a)
				_rect(img, 7, 11, 10, 5, b)
				_rect(img, 6, 15, 12, 2, l)
				_px(img, 12, 18, g)
		"box_specimen", "box_reliquary":
			_rect(img, 5, 5, 14, 14, Color(0.14, 0.24, 0.24, 0.95))
			_rect(img, 4, 5, 16, 2, b)
			_rect(img, 4, 17, 16, 2, d)
			_line(img, 5, 6, 5, 18, b)
			_line(img, 18, 6, 18, 18, b)
			_line(img, 9, 16, 10, 9, a)
			_line(img, 14, 16, 14, 10, g)
			_disc(img, 12, 11, 2.2, g)
		"box_spindle", "box_loom", "box_flute", "box_rosary":
			if motif == "box_flute":
				_line(img, 4, 18, 19, 5, l)
				_line(img, 5, 19, 20, 6, b)
				for k in [8, 11, 14]:
					_px(img, k, 22 - k, g)
			elif motif == "box_rosary":
				for ang in range(0, 12):
					var rx := 12 + int(round(cos(ang * 0.52) * 5.5))
					var ry := 10 + int(round(sin(ang * 0.52) * 5.5))
					_disc(img, rx, ry, 1.1, a if ang % 2 == 0 else b)
				_line(img, 12, 15, 12, 20, g)
			else:
				_rect(img, 5, 6, 14, 12, d)
				_line(img, 6, 8, 18, 16, a)
				_line(img, 6, 16, 18, 8, g)
				_disc(img, 12, 12, 2.4, l)
		"prism_mirror", "prism_hourglass", "prism_lancet", "prism_monolith":
			if motif == "prism_hourglass":
				_rect(img, 6, 4, 12, 2, b)
				_rect(img, 6, 18, 12, 2, b)
				_line(img, 7, 6, 16, 17, l)
				_line(img, 16, 6, 7, 17, l)
				_disc(img, 12, 8, 2.0, a)
				_disc(img, 12, 15, 2.2, g)
			elif motif == "prism_monolith":
				_rect(img, 8, 4, 8, 16, d)
				_rect(img, 9, 5, 6, 14, b)
				_line(img, 12, 7, 12, 17, g)
				_px(img, 10, 10, a)
				_px(img, 14, 13, a)
			else:
				for dy in range(-7, 8):
					var hw := 7 - absi(dy)
					for dx in range(-hw, hw + 1):
						var c := g if dx < 0 else a
						if absi(dx) == hw:
							c = l
						_px(img, 12 + dx, 12 + dy, c)
				_line(img, 12, 4, 12, 19, Color("ffffff"))

		# === SPELLS: PROJECTILES ===
		"proj_bullet":
			_rect(img, 6, 9, 8, 6, b)
			_rect(img, 14, 10, 4, 4, a)
			_px(img, 18, 11, g)
			_px(img, 18, 12, g)
			_line(img, 4, 10, 4, 14, d)
		"proj_spark", "proj_fireball":
			_disc(img, 12, 12, 5.4 if motif == "proj_fireball" else 3.8, a)
			_disc(img, 11, 11, 3.0 if motif == "proj_fireball" else 2.0, g)
			_px(img, 18, 7, g)
			_px(img, 6, 17, a)
			_px(img, 17, 16, a)
		"proj_wave":
			for rx in [4, 6, 8]:
				for ang in range(-5, 6):
					var px := 9 + int(round(cos(ang * 0.22) * float(rx)))
					var py := 12 + int(round(sin(ang * 0.22) * float(rx)))
					_px(img, px, py, g if rx == 8 else a)
		"proj_acid", "proj_bile":
			for y in range(5, 19):
				var rad := clampi((y - 5) / 2, 1, 5)
				if y > 15:
					rad -= (y - 15) * 2
				for dx in range(-rad, rad + 1):
					_px(img, 12 + dx, y, g if dx < 0 and y > 10 else a)
			_px(img, 10, 13, Color("ffffff"))
		"proj_blood_blade":
			_line(img, 5, 18, 18, 5, a)
			_line(img, 6, 18, 19, 6, g)
			_line(img, 5, 14, 9, 18, l)
			_px(img, 15, 14, Color("ff5c6a"))
			_px(img, 16, 16, Color("ff5c6a"))
		"proj_frost_needle":
			_line(img, 4, 17, 19, 5, g)
			_line(img, 5, 17, 18, 6, a)
			_line(img, 10, 8, 15, 13, l)
			_line(img, 15, 8, 10, 13, l)
		"proj_void_ray":
			_disc(img, 12, 12, 4.5, d)
			_disc(img, 12, 12, 2.5, g)
			_line(img, 3, 12, 21, 12, a)
			_line(img, 12, 3, 12, 21, a)
		"proj_lightning":
			_line(img, 14, 4, 8, 12, g)
			_line(img, 8, 12, 14, 12, a)
			_line(img, 14, 12, 9, 20, g)
		"proj_spore":
			_disc(img, 12, 12, 4.2, a)
			for p in [Vector2i(6, 7), Vector2i(17, 8), Vector2i(7, 17), Vector2i(16, 17)]:
				_disc(img, p.x, p.y, 1.3, g)
		"proj_coin_shot":
			_disc(img, 12, 12, 5.8, a)
			_disc(img, 12, 12, 4.2, b)
			_rect(img, 11, 11, 2, 2, Color(0, 0, 0, 0))
			_px(img, 9, 9, g)

		# === SPELLS: SUMMONS ===
		"sum_tentacle", "sum_serpent":
			_line(img, 8, 19, 9, 11, b)
			_line(img, 9, 11, 13, 6, a)
			_line(img, 13, 19, 15, 10, a)
			_line(img, 15, 10, 18, 7, g)
			_px(img, 11, 9, g)
			_px(img, 16, 12, g)
		"sum_moth":
			_rect(img, 11, 8, 2, 9, d)
			_disc(img, 8, 11, 3.6, a)
			_disc(img, 16, 11, 3.6, a)
			_px(img, 7, 10, g)
			_px(img, 16, 10, g)
			_line(img, 10, 8, 8, 5, g)
			_line(img, 13, 8, 15, 5, g)
		"sum_swarm":
			for pos in [Vector2i(8, 8), Vector2i(15, 9), Vector2i(10, 15), Vector2i(16, 16)]:
				_disc(img, pos.x, pos.y, 2.0, b)
				_px(img, pos.x + 1, pos.y, g)
		"sum_pylon":
			_rect(img, 10, 5, 4, 14, a)
			_rect(img, 8, 17, 8, 3, d)
			_disc(img, 12, 9, 2.0, g)
			_px(img, 6, 9, g)
			_px(img, 18, 9, g)
		"sum_golem":
			_rect(img, 8, 6, 8, 6, l)
			_rect(img, 6, 12, 12, 7, b)
			_px(img, 10, 9, g)
			_px(img, 14, 9, g)
		"sum_eye":
			_disc(img, 12, 12, 6.2, l)
			_disc(img, 12, 12, 3.6, a)
			_rect(img, 11, 10, 2, 4, d)
			_px(img, 10, 10, g)
		"sum_loop":
			for i in 16:
				var ang := float(i) * 0.39
				var px := 12 + int(round(cos(ang) * 6.0))
				var py := 12 + int(round(sin(ang) * 4.5))
				_disc(img, px, py, 1.3, g if i % 2 == 0 else a)

		# === SPELLS: MODIFIERS ===
		"mod_prism", "mod_mirror_dual":
			for dy in range(-6, 7):
				var w := (dy + 6) / 2 + 1
				for dx in range(-w, w + 1):
					_px(img, 12 + dx, 12 + dy, g if dx <= 0 else a)
			if motif == "mod_mirror_dual":
				_line(img, 4, 12, 20, 12, Color("ffffff"))
		"mod_gear", "mod_drum":
			_disc(img, 12, 12, 5.0, b)
			_disc(img, 12, 12, 2.2, Color(0, 0, 0, 0))
			for p in [Vector2i(12, 5), Vector2i(12, 19), Vector2i(5, 12), Vector2i(19, 12), Vector2i(7, 7), Vector2i(17, 7), Vector2i(7, 17), Vector2i(17, 17)]:
				_rect(img, p.x - 1, p.y - 1, 2, 2, a)
		"mod_rune_haste":
			_line(img, 6, 7, 11, 12, g)
			_line(img, 6, 17, 11, 12, g)
			_line(img, 12, 7, 17, 12, a)
			_line(img, 12, 17, 17, 12, a)
		"mod_lens", "mod_rail", "mod_coil", "mod_seal_wax":
			if motif == "mod_rail":
				_rect(img, 5, 7, 14, 2, l)
				_rect(img, 5, 15, 14, 2, l)
				_line(img, 7, 12, 17, 12, g)
			elif motif == "mod_coil":
				for y in [7, 10, 13, 16]:
					_rect(img, 7, y, 10, 2, a if y % 2 == 1 else l)
				_line(img, 12, 5, 12, 19, g)
			elif motif == "mod_seal_wax":
				_disc(img, 12, 12, 6.0, a)
				_disc(img, 12, 12, 3.8, b)
				_line(img, 10, 10, 14, 14, g)
				_line(img, 14, 10, 10, 14, g)
			else:
				_disc(img, 12, 12, 6.0, l)
				_disc(img, 12, 12, 4.2, a)
				_px(img, 9, 9, Color("ffffff"))

		# === SPELLS: TRIGGERS ===
		"trig_valve", "trig_bell", "trig_chalice", "trig_eye_gate", "trig_pendulum", "trig_scale":
			if motif == "trig_chalice":
				_rect(img, 7, 6, 10, 6, a)
				_rect(img, 11, 12, 2, 5, b)
				_rect(img, 8, 17, 8, 2, d)
				_px(img, 10, 7, g)
			elif motif == "trig_pendulum":
				_line(img, 12, 4, 16, 14, l)
				_disc(img, 16, 16, 3.2, a)
				_px(img, 15, 15, g)
			elif motif == "trig_scale":
				_rect(img, 11, 5, 2, 14, b)
				_line(img, 5, 8, 19, 8, l)
				_disc(img, 6, 13, 2.5, a)
				_disc(img, 18, 13, 2.5, g)
			else:
				_rect(img, 6, 10, 12, 4, b)
				_rect(img, 10, 6, 4, 12, a)
				_disc(img, 12, 12, 2.6, g)

		# === PASSIVE RELICS ===
		"pas_watch":
			_rect(img, 10, 3, 4, 2, a)
			_disc(img, 12, 13, 6.2, b)
			_disc(img, 12, 13, 4.5, Color("f0e6d2"))
			_line(img, 12, 13, 12, 9, d)
			_line(img, 12, 13, 15, 14, Color("d94f4f"))
		"pas_book", "pas_card", "pas_photo":
			_rect(img, 6, 5, 12, 14, b)
			_rect(img, 7, 6, 9, 12, l)
			_line(img, 9, 9, 14, 9, d)
			_line(img, 9, 12, 13, 12, d)
			_px(img, 15, 16, g)
		"pas_matches", "pas_gauze", "pas_pipe":
			if motif == "pas_pipe":
				_line(img, 5, 16, 18, 7, b)
				_line(img, 6, 17, 19, 8, l)
				_rect(img, 15, 6, 4, 3, a)
			elif motif == "pas_gauze":
				_rect(img, 6, 6, 12, 12, Color("e6ddd0"))
				_line(img, 7, 9, 17, 9, Color("c94444"))
				_line(img, 9, 14, 15, 14, Color("c94444"))
				_disc(img, 13, 11, 2.2, Color("9e202c"))
			else:
				_rect(img, 6, 8, 11, 10, d)
				_rect(img, 7, 9, 9, 8, b)
				_line(img, 13, 5, 13, 11, l)
				_disc(img, 13, 5, 1.5, Color("e65545"))
		"pas_salt", "pas_vial", "pas_bile":
			_rect(img, 10, 4, 4, 3, d)
			_rect(img, 7, 7, 10, 12, Color(0.24, 0.30, 0.38, 0.90))
			_rect(img, 8, 11, 8, 7, a)
			_px(img, 10, 9, g)
			_px(img, 14, 14, l)
		"pas_ring", "pas_crown", "pas_coin":
			if motif == "pas_crown":
				_rect(img, 5, 14, 14, 4, a)
				_line(img, 5, 14, 6, 7, g)
				_line(img, 12, 14, 12, 6, g)
				_line(img, 18, 14, 17, 7, g)
			elif motif == "pas_coin":
				_disc(img, 11, 11, 4.5, a)
				_disc(img, 14, 14, 4.5, b)
				_px(img, 11, 11, g)
			else:
				_disc(img, 12, 13, 5.2, a)
				_disc(img, 12, 13, 3.0, Color(0, 0, 0, 0))
				_disc(img, 12, 7, 2.2, g)
		"pas_valve_lead":
			_disc(img, 12, 12, 6.2, Color("6c768a"))
			_disc(img, 12, 12, 3.8, Color("31394a"))
			_line(img, 6, 12, 18, 12, Color("ff9c42"))
			_line(img, 12, 6, 12, 18, Color("ff9c42"))
			_disc(img, 12, 12, 1.6, Color("ffd88a"))
		"pas_flesh_heart":
			_disc(img, 9, 10, 4.0, Color("9e283b"))
			_disc(img, 14, 10, 4.0, Color("b83249"))
			_disc(img, 12, 14, 4.5, Color("7d1b2c"))
			_line(img, 12, 4, 12, 8, Color("d4506a"))
			_px(img, 9, 9, Color("ff7890"))
			_px(img, 15, 11, Color("ffd0d8"))
		"pas_key":
			_disc(img, 8, 9, 3.5, a)
			_disc(img, 8, 9, 1.5, Color(0, 0, 0, 0))
			_line(img, 11, 9, 19, 17, l)
			_line(img, 16, 14, 14, 17, g)
			_line(img, 18, 16, 16, 19, g)
		"pas_glasses", "pas_monocle", "pas_eye":
			if motif == "pas_glasses":
				_disc(img, 8, 12, 3.4, a)
				_disc(img, 16, 12, 3.4, a)
				_line(img, 11, 12, 13, 12, l)
			else:
				_disc(img, 12, 12, 5.5, l)
				_disc(img, 12, 12, 3.0, a)
				_px(img, 12, 12, d)
				_px(img, 10, 10, g)
		"pas_compass", "pas_amulet", _:
			_disc(img, 12, 12, 5.6, b)
			_disc(img, 12, 12, 3.6, d)
			_line(img, 12, 7, 12, 17, g)
			_line(img, 7, 12, 17, 12, a)

	# Unique micro-signature pixel so even same-motif items differ visually
	var sx := 4 + (h % 3)
	var sy := 18 - ((h / 5) % 3)
	_px(img, sx, sy, g if (h % 2 == 0) else a)


static func _apply_pixel_outline(img: Image, rar_col: Color, rarity: String) -> void:
	var to_outline: Array[Vector2i] = []
	for y in 24:
		for x in 24:
			if img.get_pixel(x, y).a > 0.05:
				continue
			var adj := false
			for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = x + off.x
				var ny: int = y + off.y
				if nx >= 0 and nx < 24 and ny >= 0 and ny < 24 and img.get_pixel(nx, ny).a > 0.05:
					adj = true
					break
			if adj:
				to_outline.append(Vector2i(x, y))
	var outline_col := Color(0.05, 0.06, 0.09, 0.94)
	for p in to_outline:
		img.set_pixel(p.x, p.y, outline_col)
	# Subtle rarity corner glint for blue+ items
	if rarity != "white" and rarity != "common":
		img.set_pixel(2, 2, rar_col)
		img.set_pixel(3, 2, rar_col.lightened(0.25))
		img.set_pixel(2, 3, rar_col.darkened(0.2))
		if rarity == "orange" or rarity == "red":
			img.set_pixel(21, 21, rar_col)
			img.set_pixel(20, 21, rar_col.lightened(0.25))
