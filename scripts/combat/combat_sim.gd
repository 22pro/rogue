class_name CombatSim
extends RefCounted

const TIMEOUT_MS := 60000
const CRIT_CAP := 0.75
const MULTICAST_CAP := 3
const INTERVAL_MIN := 0.35

# 锁死的开火顺序：新建 shot_state → 链上先全部 add 再全部 mul → 被动同样先加后乘
# → 连射各自暴击 → 先护甲再生命。同刻玩家先。60 秒未分胜负算玩家失败。


static func floor_damage(value: float) -> int:
	var scaled = round(value * 1000000.0) / 1000000.0
	if scaled <= 0.0:
		return 0
	return int(floor(scaled + 0.0000001))


static func seconds_to_ms(seconds: float) -> int:
	return int(round(seconds * 1000.0))


static func build_shot(
	weapon: Dictionary,
	links: Array,
	passives: Array,
	bonus_damage: int,
	enemy_tags: Array,
	statuses: Dictionary,
	fusions: Array
) -> Dictionary:
	var tags := {}
	for tag in weapon.get("innate_tags", []):
		tags[str(tag)] = true
	var damage_adds: Array = []
	var damage_muls: Array = []
	var interval_adds: Array = []
	var interval_muls: Array = []
	var crit = float(weapon.get("crit_chance", 0.0))
	var multicast = 1
	var dot_dps = 0.0
	var dot_duration = 0.0
	for link in links:
		for effect in link.get("effects", []):
			var kind = str(effect.get("type", ""))
			match kind:
				"add_damage":
					damage_adds.append(float(effect.value))
				"mul_damage":
					damage_muls.append(float(effect.value))
				"add_interval":
					interval_adds.append(float(effect.value))
				"mul_interval":
					interval_muls.append(float(effect.value))
				"add_crit":
					crit += float(effect.value)
				"multicast":
					multicast += int(effect.value)
				"tag":
					tags[str(effect.tag)] = true
				"on_hit_dot":
					dot_dps += float(effect.dps)
					dot_duration = max(dot_duration, float(effect.duration))
	var notes: Array = []
	var delay = 0.0
	for fusion in fusions:
		if not _tags_ready(tags, fusion.get("all_tags", [])):
			continue
		var effect = fusion.get("effect", {})
		var kind = str(effect.get("type", ""))
		match kind:
			"delay_enemy":
				delay = float(effect.value)
			"dot_duration":
				if dot_duration > 0.0:
					dot_duration += float(effect.value)
			"add_damage":
				damage_adds.append(float(effect.value))
		if str(fusion.get("note", "")) != "":
			notes.append(str(fusion.note))
	var damage = float(weapon.get("base_damage", 0.0))
	for value in damage_adds:
		damage += float(value)
	for value in damage_muls:
		damage *= float(value)
	var passive_damage_add = float(bonus_damage)
	var passive_damage_mul = 1.0
	var passive_interval_mul = 1.0
	var dot_bonus = 0.0
	var start_armor = 0
	var max_hp_bonus = 0
	var on_kill_heal = 0
	var incoming_cap = -1.0
	var earpiece_mul = 1.0
	var earpiece_duration = 0.0
	var earpiece_cooldown = 0.0
	var has_earpiece = false
	var enemy_tag_set := {}
	for tag in enemy_tags:
		enemy_tag_set[str(tag)] = true
	for passive in passives:
		for effect in passive.get("effects", []):
			var kind = str(effect.get("type", ""))
			match kind:
				"add_damage":
					passive_damage_add += float(effect.value)
				"mul_damage":
					passive_damage_mul *= float(effect.value)
				"mul_interval":
					passive_interval_mul *= float(effect.value)
				"add_crit":
					crit += float(effect.value)
				"dot_dps_bonus":
					dot_bonus += float(effect.value)
				"combat_start_armor":
					start_armor += int(effect.value)
				"max_hp_bonus":
					max_hp_bonus += int(effect.value)
				"on_kill_heal":
					on_kill_heal += int(effect.value)
				"incoming_damage_cap_ratio":
					var ratio = float(effect.value)
					if incoming_cap < 0.0 or ratio < incoming_cap:
						incoming_cap = ratio
				"mul_damage_vs_tag":
					if enemy_tag_set.has(str(effect.get("tag", ""))):
						passive_damage_mul *= float(effect.value)
				"on_hurt_interval_mul":
					has_earpiece = true
					earpiece_mul *= float(effect.value)
					earpiece_duration = float(effect.duration)
					earpiece_cooldown = float(effect.cooldown)
	damage += passive_damage_add
	damage *= passive_damage_mul
	if dot_dps > 0.0:
		dot_dps += dot_bonus
	else:
		dot_bonus = 0.0
	crit = min(crit, CRIT_CAP)
	multicast = clampi(multicast, 1, MULTICAST_CAP)
	var interval = float(weapon.get("attack_interval", 1.0))
	for value in interval_adds:
		interval += float(value)
	for value in interval_muls:
		interval *= float(value)
	interval *= passive_interval_mul
	if bool(statuses.get("earpiece", false)):
		interval *= earpiece_mul
	interval *= float(statuses.get("slow_mul", 1.0))
	interval = max(interval, INTERVAL_MIN)
	return {
		"damage": damage,
		"shown_damage": floor_damage(damage),
		"crit": crit,
		"interval": interval,
		"multicast": multicast,
		"tags": tags,
		"dot_dps": dot_dps,
		"dot_duration": dot_duration,
		"delay": delay,
		"start_armor": start_armor,
		"max_hp_bonus": max_hp_bonus,
		"on_kill_heal": on_kill_heal,
		"incoming_cap": incoming_cap,
		"earpiece_mul": earpiece_mul,
		"earpiece_duration": earpiece_duration,
		"earpiece_cooldown": earpiece_cooldown,
		"has_earpiece": has_earpiece,
		"notes": notes,
	}


static func resolve(
	weapon: Dictionary,
	links: Array,
	passives: Array,
	bonus_damage: int,
	enemy: Dictionary,
	player_hp_in: int,
	player_max_hp: int,
	rng,
	fusions: Array
) -> Dictionary:
	var battle := Battle.new()
	return battle.run(weapon, links, passives, bonus_damage, enemy, player_hp_in, player_max_hp, rng, fusions)


static func _tags_ready(tags: Dictionary, needed: Array) -> bool:
	for tag in needed:
		if not tags.has(str(tag)):
			return false
	return true


class Battle:
	extends RefCounted

	var events: Array = []
	var over := false
	var win := false
	var reason := ""
	var time_ms := 0
	var player_hp := 0
	var player_max_hp := 0
	var player_armor := 0
	var enemy_hp := 0
	var enemy_max_hp := 0
	var enemy_armor := 0
	var player_next := 0
	var enemy_next := 0
	var dot_next := -1
	var dot_end := -1
	var dot_dps := 0.0
	var bow_charges := 0
	var bow_value := 1.0
	var slow_until := -1
	var slow_mul := 1.0
	var earpiece_until := -1
	var earpiece_ready_ms := 0
	var on_kill_heal := 0
	var incoming_cap := -1.0
	var has_earpiece := false
	var earpiece_mul := 1.0
	var earpiece_duration := 0.0
	var earpiece_cooldown := 0.0
	var weapon_name := ""
	var enemy_name := ""
	var enemy_damage_value := 0
	var enemy_interval_ms := 1000
	var enemy_hit_count := 1
	var enrage_ready := false
	var enrage_used := false
	var enrage_ratio := 0.5
	var enrage_damage_mul := 1.0
	var enrage_interval_mul := 1.0
	var next_fire_damage_mul := 1.0
	var next_attack_interval_mul := 1.0
	var periodic: Array = []
	var on_hits: Array = []
	var weapon: Dictionary = {}
	var links: Array = []
	var passives: Array = []
	var bonus_damage := 0
	var enemy_tags: Array = []
	var fusions: Array = []
	var rng


	func run(
		weapon_in: Dictionary,
		links_in: Array,
		passives_in: Array,
		bonus_in: int,
		enemy: Dictionary,
		player_hp_in: int,
		player_max_in: int,
		rng_in,
		fusions_in: Array
	) -> Dictionary:
		weapon = weapon_in
		links = links_in
		passives = passives_in
		bonus_damage = bonus_in
		fusions = fusions_in
		rng = rng_in
		weapon_name = str(weapon.get("name", "武器"))
		enemy_name = str(enemy.get("name", "对方"))
		enemy_damage_value = int(enemy.get("damage", 0))
		enemy_interval_ms = CombatSim.seconds_to_ms(float(enemy.get("attack_interval", 1.0)))
		enemy_tags = enemy.get("tags", [])
		player_max_hp = max(player_max_in, 1)
		player_hp = clampi(player_hp_in, 0, player_max_hp)
		enemy_max_hp = int(enemy.get("hp", 1))
		enemy_hp = enemy_max_hp
		enemy_armor = int(enemy.get("armor", 0))
		var opening = CombatSim.build_shot(weapon, [], passives, bonus_damage, enemy_tags, {}, fusions)
		player_armor = int(opening.start_armor)
		on_kill_heal = int(opening.on_kill_heal)
		incoming_cap = float(opening.incoming_cap)
		has_earpiece = bool(opening.has_earpiece)
		earpiece_mul = float(opening.earpiece_mul)
		earpiece_duration = float(opening.earpiece_duration)
		earpiece_cooldown = float(opening.earpiece_cooldown)
		if player_armor > 0:
			_log(0, "system", "开战时，你有 %d 点护甲。" % player_armor, 0)
		var script_rows: Array = []
		for script in enemy.get("scripts", []):
			script_rows.append(script)
		script_rows.append_array(_scripts_from_unconnected_text(enemy))
		enemy_hit_count = max(int(enemy.get("hit_count", 1)), 1)
		for script in script_rows:
			if str(script.get("action", "")) == "combat_start_armor":
				var start_gain = int(round(float(script.get("value", 0))))
				enemy_armor += start_gain
				if start_gain != 0:
					_log(0, "enemy", "开战时，%s的护甲增加了 %d 点。" % [enemy_name, start_gain], start_gain)
				continue
			if str(script.get("action", "")) == "enrage_below_hp":
				enrage_ready = true
				enrage_ratio = float(script.get("ratio", 0.5))
				enrage_damage_mul = float(script.get("damage_mul", 1.0))
				enrage_interval_mul = float(script.get("interval_mul", 1.0))
				continue
			if script.has("every_sec"):
				var every = CombatSim.seconds_to_ms(float(script.every_sec))
				periodic.append({
					"action": str(script.action),
					"value": float(script.value),
					"hits": int(script.get("hits", 2)),
					"every": every,
					"next": every,
				})
			else:
				on_hits.append(script)
		var first = CombatSim.build_shot(weapon, links, passives, bonus_damage, enemy_tags, {}, fusions)
		player_next = CombatSim.seconds_to_ms(float(first.interval))
		enemy_next = enemy_interval_ms
		var guard = 0
		while guard < 20000 and not over:
			guard += 1
			var t = _next_time()
			if t < 0 or t > TIMEOUT_MS:
				break
			time_ms = t
			_step(t)
		if not over:
			if enemy_hp <= 0:
				_win(time_ms)
			elif player_hp <= 0:
				_lose_dead(time_ms)
			else:
				_lose_timeout()
		return {
			"win": win,
			"reason": reason,
			"time": time_ms / 1000.0,
			"player_hp": player_hp,
			"player_max_hp": player_max_hp,
			"player_armor": player_armor,
			"enemy_hp": enemy_hp,
			"events": events,
		}


	func _next_time() -> int:
		var best = -1
		var clocks = [player_next, enemy_next]
		if dot_next >= 0:
			clocks.append(dot_next)
		for item in periodic:
			clocks.append(int(item.next))
		for clock in clocks:
			if clock < 0:
				continue
			if best < 0 or clock < best:
				best = clock
		return best


	func _step(t: int) -> void:
		if player_next == t and not over:
			_player_fire(t)
		if dot_next == t and not over:
			_dot_tick(t)
		if over:
			return
		for item in periodic:
			if int(item.next) == t and not over:
				_special(item, t)
		if enemy_next == t and not over:
			_enemy_attack(t)


	func _statuses(t: int) -> Dictionary:
		var slow = 1.0
		if slow_until >= 0 and t <= slow_until:
			slow = slow_mul
		return {
			"earpiece": has_earpiece and earpiece_until >= 0 and t <= earpiece_until,
			"slow_mul": slow,
		}


	func _player_fire(t: int) -> void:
		var shot = CombatSim.build_shot(weapon, links, passives, bonus_damage, enemy_tags, _statuses(t), fusions)
		var count = int(shot.multicast)
		for index in count:
			if enemy_hp <= 0 or over:
				break
			var pressed = 1.0
			var bowed = false
			if bow_charges > 0:
				pressed = bow_value
				bow_charges -= 1
				bowed = true
			var fire_pressed = next_fire_damage_mul
			var is_crit = false
			if float(shot.crit) > 0.0 and rng != null and rng.randf() < float(shot.crit):
				is_crit = true
			var mult = 2.0 if is_crit else 1.0
			var dealt = CombatSim.floor_damage(float(shot.damage) * pressed * fire_pressed * mult)
			var absorbed = _hurt_enemy(dealt)
			var text = ""
			if count > 1:
				text = "%s第 %d 发" % [weapon_name, index + 1]
			else:
				text = "%s开火" % weapon_name
			if is_crit:
				text = "暴击。" + text
			if bowed:
				text += "，被压低"
			text += "，造成 %d 点伤害。" % dealt
			if absorbed > 0:
				text += "护甲挡住 %d 点。" % absorbed
			if float(shot.delay) > 0.0 and enemy_hp > 0:
				enemy_next += CombatSim.seconds_to_ms(float(shot.delay))
				text += "对方的下次行动慢了半拍。"
			if float(shot.dot_dps) > 0.0 and float(shot.dot_duration) > 0.0:
				_refresh_dot(t, float(shot.dot_dps), float(shot.dot_duration))
			_log(t, "player", text, dealt)
			if enemy_hp <= 0:
				_win(t)
				break
		if next_fire_damage_mul != 1.0:
			next_fire_damage_mul = 1.0
		if not over:
			var gap = CombatSim.seconds_to_ms(float(shot.interval))
			if next_attack_interval_mul != 1.0:
				gap = int(round(float(gap) * next_attack_interval_mul))
				next_attack_interval_mul = 1.0
			player_next = t + gap


	func _refresh_dot(t: int, dps: float, duration: float) -> void:
		dot_dps = dps
		dot_end = t + CombatSim.seconds_to_ms(duration)
		if dot_next < 0:
			dot_next = t + 1000


	func _dot_tick(t: int) -> void:
		if t > dot_end or enemy_hp <= 0:
			dot_next = -1
			return
		var dealt = CombatSim.floor_damage(dot_dps)
		var absorbed = _hurt_enemy(dealt)
		var text = "持续伤害，造成 %d 点。" % dealt
		if absorbed > 0:
			text += "护甲挡住 %d 点。" % absorbed
		_log(t, "dot", text, dealt)
		if enemy_hp <= 0:
			_win(t)
			return
		var nxt = t + 1000
		if nxt > dot_end:
			dot_next = -1
		else:
			dot_next = nxt


	func _special(item: Dictionary, t: int) -> void:
		var action = str(item.action)
		if action == "gain_armor":
			var gain = int(round(float(item.value)))
			enemy_armor += gain
			_log(t, "enemy", "%s的护甲增加了 %d 点。" % [enemy_name, gain], gain)
		elif action == "debuff_player_damage_mul":
			bow_charges = int(item.hits)
			bow_value = float(item.value)
			_log(t, "enemy", "%s鞠了一躬。你接下来 %d 次攻击会被压低。" % [enemy_name, bow_charges], 0)
		elif action == "player_next_interval_mul":
			var mul = float(item.value)
			if player_next > t:
				var remaining = player_next - t
				player_next = t + int(round(float(remaining) * mul))
			else:
				next_attack_interval_mul *= mul
			_log(t, "enemy", "%s让你下一次攻击的间隔乘 %s。" % [enemy_name, str(mul)], 0)
		item.next = t + int(item.every)


	func _enemy_attack(t: int) -> void:
		var hits = max(enemy_hit_count, 1)
		for hit_index in hits:
			if over:
				break
			var raw = enemy_damage_value
			if incoming_cap > 0.0:
				var cap = CombatSim.floor_damage(float(player_max_hp) * incoming_cap)
				raw = mini(raw, cap)
			var absorbed = mini(player_armor, raw)
			player_armor -= absorbed
			var loss = raw - absorbed
			player_hp = max(player_hp - loss, 0)
			var text = "%s攻击，造成 %d 点伤害。" % [enemy_name, raw]
			if hits > 1:
				text = "%s第 %d 下，造成 %d 点伤害。" % [enemy_name, hit_index + 1, raw]
			if absorbed > 0:
				text += "护甲挡住 %d 点。" % absorbed
			_log(t, "enemy", text, raw)
			for script in on_hits:
				var action = str(script.get("action", ""))
				if action == "on_hit_player_interval_mul":
					slow_mul = float(script.value)
					slow_until = t + CombatSim.seconds_to_ms(float(script.duration))
				elif action == "on_hit_delay_player_next":
					var delay_ms = CombatSim.seconds_to_ms(float(script.get("value", 0.0)))
					if delay_ms != 0 and player_next > t:
						player_next += delay_ms
						_log(t, "enemy", "你的下一次出手延后了 %s 秒。" % str(script.get("value", 0.0)), 0)
				elif action == "on_hit_next_fire_damage_mul":
					next_fire_damage_mul *= float(script.get("value", 1.0))
					_log(t, "enemy", "你下一次开火的伤害乘 %s。" % str(script.get("value", 1.0)), 0)
			if loss > 0 and has_earpiece and t >= earpiece_ready_ms:
				earpiece_until = t + CombatSim.seconds_to_ms(earpiece_duration)
				earpiece_ready_ms = t + CombatSim.seconds_to_ms(earpiece_cooldown)
				if not over and player_next > t and earpiece_mul < 1.0:
					var remaining = player_next - t
					var pulled = t + int(round(remaining * earpiece_mul))
					player_next = max(pulled, t + 1)
			if player_hp <= 0:
				_lose_dead(t)
				break
		if not over:
			enemy_next = t + enemy_interval_ms


	func _hurt_enemy(dealt: int) -> int:
		var absorbed = mini(enemy_armor, dealt)
		enemy_armor -= absorbed
		enemy_hp = max(enemy_hp - (dealt - absorbed), 0)
		_maybe_enrage()
		return absorbed



	func _maybe_enrage() -> void:
		if not enrage_ready or enrage_used:
			return
		if enemy_max_hp <= 0:
			return
		if float(enemy_hp) >= float(enemy_max_hp) * enrage_ratio:
			return
		enrage_used = true
		enemy_damage_value = CombatSim.floor_damage(float(enemy_damage_value) * enrage_damage_mul)
		enemy_interval_ms = int(round(float(enemy_interval_ms) * enrage_interval_mul))
		_log(time_ms, "enemy", "%s生命低于一半，自身伤害乘 %s，攻击间隔乘 %s。" % [enemy_name, str(enrage_damage_mul), str(enrage_interval_mul)], 0)


	func _scripts_from_unconnected_text(enemy: Dictionary) -> Array:
		var out: Array = []
		var note = str(enemy.get("special_text", ""))
		if not note.contains("未接入"):
			return out
		var existing = enemy.get("scripts", [])
		if typeof(existing) == TYPE_ARRAY and existing.size() > 0:
			return out
		var armor_tick = _regex_groups(note, "每隔\\s*([0-9.]+)\\s*秒，自己的护甲增加\\s*([0-9.]+)\\s*点")
		if armor_tick.size() == 2:
			out.append({
				"every_sec": float(armor_tick[0]),
				"action": "gain_armor",
				"value": float(armor_tick[1]),
			})
		var plate = _regex_groups(note, "每隔\\s*([0-9.]+)\\s*秒获得「空盘」：你下一次攻击的伤害乘\\s*([0-9.]+)")
		if plate.size() == 2:
			out.append({
				"every_sec": float(plate[0]),
				"action": "debuff_player_damage_mul",
				"value": float(plate[1]),
				"hits": 1,
			})
		var interval_tick = _regex_groups(note, "每隔\\s*([0-9.]+)\\s*秒，你下一次攻击的间隔乘\\s*([0-9.]+)")
		if interval_tick.size() == 2:
			out.append({
				"every_sec": float(interval_tick[0]),
				"action": "player_next_interval_mul",
				"value": float(interval_tick[1]),
			})
		var delay_hit = _regex_groups(note, "命中时把你的下一次出手时刻延后\\s*([0-9.]+)\\s*秒")
		if delay_hit.size() == 1:
			out.append({
				"action": "on_hit_delay_player_next",
				"value": float(delay_hit[0]),
			})
		var fire_mul = _regex_groups(note, "命中后，你下一次开火的伤害乘\\s*([0-9.]+)")
		if fire_mul.size() == 1:
			out.append({
				"action": "on_hit_next_fire_damage_mul",
				"value": float(fire_mul[0]),
			})
		var enrage = _regex_groups(note, "生命低于\\s*([0-9.]+)%\\s*后，自身伤害乘\\s*([0-9.]+)，攻击间隔乘\\s*([0-9.]+)")
		if enrage.size() == 3:
			out.append({
				"action": "enrage_below_hp",
				"ratio": float(enrage[0]) / 100.0,
				"damage_mul": float(enrage[1]),
				"interval_mul": float(enrage[2]),
			})
		var start_armor = _regex_groups(note, "战斗开始时，自己的护甲增加\\s*([0-9.]+)\\s*点")
		if start_armor.size() == 1:
			out.append({
				"action": "combat_start_armor",
				"value": float(start_armor[0]),
			})
		return out


	func _regex_groups(text: String, pattern: String) -> Array:
		var regex := RegEx.new()
		var err = regex.compile(pattern)
		if err != OK:
			return []
		var found = regex.search(text)
		if found == null:
			return []
		var groups: Array = []
		for index in range(1, found.get_group_count() + 1):
			groups.append(found.get_string(index))
		return groups


	func _win(t: int) -> void:
		if over:
			return
		var healed = 0
		if on_kill_heal > 0:
			var before = player_hp
			player_hp = mini(player_max_hp, player_hp + on_kill_heal)
			healed = player_hp - before
		over = true
		win = true
		reason = "kill"
		time_ms = t
		var text = "%s倒下了。" % enemy_name
		if healed > 0:
			text += "你收回 %d 点生命。" % healed
		_log(t, "system", text, healed)


	func _lose_dead(t: int) -> void:
		if over:
			return
		over = true
		win = false
		reason = "dead"
		time_ms = t
		_log(t, "system", "你倒下了。", 0)


	func _lose_timeout() -> void:
		if over:
			return
		over = true
		win = false
		reason = "timeout"
		time_ms = TIMEOUT_MS
		_log(TIMEOUT_MS, "system", "一分钟过去了，这一仗算你失败。", 0)


	func _log(t: int, kind: String, text: String, amount: int) -> void:
		events.append({
			"t": t / 1000.0,
			"t_ms": t,
			"kind": kind,
			"text": text,
			"amount": amount,
			"player_hp": player_hp,
			"player_max_hp": player_max_hp,
			"player_armor": player_armor,
			"enemy_hp": enemy_hp,
			"enemy_max_hp": enemy_max_hp,
			"enemy_armor": enemy_armor,
		})
