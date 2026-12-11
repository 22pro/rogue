class_name AberrationState
extends RefCounted

const TIER_NAMES := ["清醒", "躁动", "身体变异", "深度畸变", "彻底畸变"]
const TIER_COLORS := ["7dba8a", "f2d08b", "ff9c42", "d475ff", "ff3b4e"]
const TIER_DAMAGE_MUL := [1.0, 1.15, 1.32, 1.55, 2.25]
const TIER_SPEED_MUL := [1.0, 1.10, 1.18, 1.25, 1.42]
const TIER_WOBBLE_DEG := [0.0, 4.0, 9.0, 15.0, 0.0]
const TIER_HOMING_MUL := [1.0, 0.95, 0.85, 0.75, 0.0]
const TIER_HP_DRAIN := [0.0, 0.0, 0.015, 0.030, 0.0]

var value := 0.0
var sanity_eyes := 3
var overdrive_count := 0
var berserk_active := false
var berserk_timer := 5.0
var room_mutated_50 := false
var room_mutated_75 := false
var cap_locked_99 := false
var fallen_god := false
var min_floor := 0.0
var idle_timer := 0.0
var max_hp_penalty_ratio := 0.0
var vent_speed_mul := 1.0
var no_summon_hp_penalty := false
var dead := false
var death_reason := ""


func configure_from_run(eyes: int, count_100: int, penalty: float, cap_99: bool, is_fallen: bool, vent_mul_in := 1.0, no_sum_hp_pen := false) -> void:
	sanity_eyes = clampi(eyes, 0, 3)
	overdrive_count = maxi(count_100, 0)
	max_hp_penalty_ratio = clampf(penalty, 0.0, 0.75)
	cap_locked_99 = cap_99
	fallen_god = is_fallen
	vent_speed_mul = maxf(vent_mul_in, 0.5)
	no_summon_hp_penalty = no_sum_hp_pen
	dead = false
	death_reason = ""
	if fallen_god:
		value = 100.0
		cap_locked_99 = false
		berserk_active = true
		berserk_timer = 9999.0
		sanity_eyes = 0


func reset_room_flags() -> void:
	room_mutated_50 = false
	room_mutated_75 = false
	idle_timer = 0.0
	if not fallen_god:
		berserk_active = false
		berserk_timer = 5.0
		value = clampf(value, min_floor, 99.0 if cap_locked_99 else 99.0)


func set_summon_floor(summon_count: int, per_summon_floor := 4.5) -> void:
	if fallen_god:
		return
	min_floor = clampf(float(maxi(summon_count, 0)) * per_summon_floor, 0.0, 85.0)
	if not berserk_active and value < min_floor:
		value = min_floor


func tier() -> int:
	if fallen_god or berserk_active or value >= 100.0:
		return 4
	if value >= 75.0:
		return 3
	if value >= 50.0:
		return 2
	if value >= 25.0:
		return 1
	return 0


func tier_name() -> String:
	if fallen_god:
		return "外神堕落"
	return str(TIER_NAMES[tier()])


func tier_color() -> Color:
	return Color(str(TIER_COLORS[tier()]))


func damage_mul() -> float:
	return float(TIER_DAMAGE_MUL[tier()])


func speed_mul() -> float:
	return float(TIER_SPEED_MUL[tier()])


func wobble_deg() -> float:
	return float(TIER_WOBBLE_DEG[tier()])


func homing_mul() -> float:
	return float(TIER_HOMING_MUL[tier()])


func hp_drain_per_sec() -> float:
	if berserk_active or fallen_god:
		return 0.0
	return float(TIER_HP_DRAIN[tier()])


func summon_behavior_flags() -> Dictionary:
	var t := tier()
	return {
		"wander_aggro": t >= 1,
		"self_burn": t == 2 or t == 3,
		"spasm_chance": 0.10 if t >= 2 else 0.0,
		"toxic_aftermath": t == 3,
		"devour_all": t >= 4,
	}


func summon_frenzy_spec() -> Dictionary:
	# v0.3 Phase 1: 畸变 ≥ 50% 时造物狂暴异化，拉高攻速与移速但寿命减半、持续扣血且阵亡自爆
	var active := not fallen_god and (tier() >= 2 or value >= 50.0)
	if not active:
		return {
			"active": false,
			"speed_mul": 1.0,
			"interval_mul": 1.0,
			"hp_drain_ratio": 0.0,
			"life_drain_mul": 1.0,
			"death_explode": false,
		}
	return {
		"active": true,
		"speed_mul": 1.38 if tier() < 3 else 1.50,
		"interval_mul": 0.72 if tier() < 3 else 0.64,
		"hp_drain_ratio": 0.0 if no_summon_hp_penalty else (0.12 if tier() < 3 else 0.18),
		"life_drain_mul": 1.0 if no_summon_hp_penalty else 2.0,
		"death_explode": true,
	}


func add_aberration(amount: float, in_combat: bool) -> Dictionary:
	var ev := _empty_events()
	if fallen_god or dead or berserk_active:
		return ev
	if amount <= 0.0:
		return ev
	idle_timer = 0.0
	var max_v := 99.0 if cap_locked_99 else 100.0
	value = clampf(value + amount, min_floor, max_v)
	return _check_thresholds(in_combat)


func vent(amount: float) -> void:
	if fallen_god or berserk_active or dead:
		return
	if amount <= 0.0:
		return
	value = maxf(min_floor, value - amount * vent_speed_mul)


func tick(dt: float, in_combat: bool, room_cleared: bool) -> Dictionary:
	var ev := _empty_events()
	if dead:
		return ev
	if fallen_god:
		value = 100.0
		return ev

	if berserk_active:
		if not room_cleared:
			berserk_timer -= dt
			if berserk_timer <= 0.0:
				berserk_timer = 0.0
				dead = true
				death_reason = "彻底畸变 5 秒内未清空房间，理智彻底沦陷。"
				ev["died"] = true
		return ev

	idle_timer += dt
	if room_cleared and not fallen_god:
		value = maxf(min_floor, value - 24.0 * vent_speed_mul * dt)
		return ev
	# v0.3 Phase 1: 废弃战斗中停火自然泄压，强制走击杀异形体 / 完美翻滚 / 切枪主动泄压闭环
	return ev


func on_room_clear() -> Dictionary:
	var res := {
		"survived_overdrive": false,
		"eyes_left": sanity_eyes,
		"penalty_added": 0.0,
	}
	if fallen_god:
		value = 100.0
		return res
	if berserk_active:
		berserk_active = false
		berserk_timer = 5.0
		sanity_eyes = maxi(sanity_eyes - 1, 0)
		var add_pen := 0.10 if overdrive_count <= 1 else 0.15
		max_hp_penalty_ratio = clampf(max_hp_penalty_ratio + add_pen, 0.0, 0.75)
		value = clampf(maxf(40.0, min_floor), 0.0, 99.0)
		res["survived_overdrive"] = true
		res["eyes_left"] = sanity_eyes
		res["penalty_added"] = add_pen
	else:
		value = maxf(min_floor, value - 35.0)
	return res


func _check_thresholds(in_combat: bool) -> Dictionary:
	var ev := _empty_events()
	if in_combat and value >= 50.0 and not room_mutated_50:
		room_mutated_50 = true
		ev["mutate_one"] = true
	if in_combat and value >= 75.0 and not room_mutated_75:
		room_mutated_75 = true
		ev["mutate_all"] = true
	if not cap_locked_99 and value >= 100.0:
		overdrive_count += 1
		if overdrive_count >= 3:
			sanity_eyes = 0
			dead = true
			death_reason = "整局第 3 次达到 100% 彻底畸变，三枚理智眼瞳尽碎。"
			ev["died"] = true
		else:
			berserk_active = true
			berserk_timer = 5.0
			ev["entered_berserk"] = true
	return ev


func _empty_events() -> Dictionary:
	return {
		"mutate_one": false,
		"mutate_all": false,
		"entered_berserk": false,
		"died": false,
	}
