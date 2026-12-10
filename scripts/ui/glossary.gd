class_name Glossary
extends RefCounted

const Kit = preload("res://scripts/ui/ui_kit.gd")

const APPARATUS_INFO := {
	"revolver": {"name": "左轮底盘", "color": "f2d08b", "tip": "【左轮转轮载匣】自由装填飞弹或召唤术式（可直出造物）；第 6 发「热膛尾弹」伤害 1.45× 且必定暴击，命中后主动降低 8% 畸变值（每次击发防连续刷屏）。"},
	"gramophone": {"name": "留声机底盘", "color": "ff9c42", "tip": "【手摇留声机/风琴】单次激发同时释放 2–3 组法术块并共享修饰；单位时间倾泻密集火力，代价是每次激发积累较高畸变值。"},
	"specimen_box": {"name": "活体标本箱", "color": "68bfa8", "tip": "【活体标本箱】纯召唤增幅底盘：每次孵化数量 +1、造物上限 +2、生命 +25% 且攻击更快；不主动吞噬槽内投射物（如需让造物改射飞弹需装入专门的改写修饰）。"},
}

const SPELL_KIND_INFO := {
	"projectile": {"name": "投射类", "color": "f2d08b"},
	"summon": {"name": "召唤类", "color": "68bfa8"},
	"modifier": {"name": "修饰传导类", "color": "9cc4ff"},
	"trigger": {"name": "触发仪式类", "color": "d475ff"},
}

const TAG_DEFS := {}

const KEYWORD_TIPS := {
	"split_next": "【折射分裂】令右侧相邻术式额外多发射 1 颗飞弹或附加多重分支。",
	"charge_next": "【蓄能过载】把强力能量灌入右侧相邻术式，放大其单格效果与暴击率。",
	"amplify_next": "【单格增幅】按比例放大右侧相邻修饰或触发格的效果（置于强力效果前收益更高）。",
	"echo_prev": "【复读上一格】再复制一遍左侧相邻格的法术或修饰效果。",
	"mimic_adj": "【拟态复写】自动复制右侧相邻格（右侧为空则复制左侧），多释放一份相同效果。",
	"umbilical_tether": "【血脉脐带】在主角与召唤物之间拉出自带微光的导电血线，穿过连线的敌怪会持续受到电击与减速并被照亮曝露。",
	"override_summon_attack": "【召唤普攻改写】不再保留左侧造物原生攻击形态，改为直接按倍率发射右侧插接的投射物。",
	"crit_echo_right": "【暴击触发】左侧术式（含飞弹与召唤造物）发生暴击时，自动在命中处激发右侧术式。",
	"cadence_overclock": "【计数共振】每累计施放固定次数后额外触发右侧术式。",
	"apply_corrupt": "【深渊侵蚀】给目标叠加侵蚀层数；积满 12 层（含 1.4 秒冷却保护）即引爆无视护甲的真实伤害。",
	"dot_detonate": "【引爆腐化】立刻结算目标身上累计的持续伤害。",
	"blood_sacrifice": "【血契献祭】每次激发主动消耗少量自身生命，换取高额伤害乘法加成。",
	"shred_armor": "【破甲】命中先削减敌方护甲，搭配无甲追伤类词条爆发极高。",
	"execute_missing_hp": "【斩杀】目标已损失生命越高，本次伤害加成越高。",
	"exposed_slow": "【强光致盲】照射处于「曝露」状态的敌人时附带强效减速（同时法术发光将在原地留下持续光区）。",
	"origin_hijack": "【原点劫持】重定向右侧相邻法术的施法起点（上一发终点 / 全体造物宿体 / 最高血量曝露目标头顶）。",
	"sanity_discharge": "【理智倾泻】消耗全部当前畸变值，按步长追加多轮齐射并在落点残留大范围强光区。",
	"aberration_overload": "【畸变超载】根据当前畸变阶梯实时增加右侧法术并发数与弹体判定体积。",
	"blood_frenzy_aura": "【以血养狂】≥50% 畸变持续反噬掉血保底 1 血不致死，并为友方造物叠加狂暴输出与自爆半径。",
	"trigger_fanatic_echo": "【狂热回响】左侧暴击或击杀时完整复读左侧法术链（含 0.5 秒防死锁冷却与 2× 畸变代价）。",
	"rear_mirror": "【背向镜像】施法同时生成背后虚影逆序施放镜像法术，并在身后铺设 3 秒微光尾迹。",
	"trigger_auto_light_pulse": "【自律脉灯】有敌人踏入我方任意光区或自身微光时自动周期激发右侧法术并续满光区倒计时。",
	"gravity_converge": "【引力聚合】出膛瞬间吸收场上低速己方弹幕融合为 1.25× 超大高光球；穿过血脉脐带再触发二次分裂。",
}


static func tag_name(tag: String) -> String:
	var def: Dictionary = TAG_DEFS.get(tag, {})
	return str(def.get("name", tag))


static func tag_color(tag: String) -> Color:
	var def: Dictionary = TAG_DEFS.get(tag, {})
	return Color(str(def.get("color", "9eb3cc")))


static func tag_tooltip(tag: String, _db: Content = null) -> String:
	return "【%s】" % tag_name(tag)


static func tag_pill(text: String, tip: String, color: Color) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_STOP
	pill.tooltip_text = tip
	pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var style := StyleBoxFlat.new()
	style.bg_color = color.lerp(Color("12151f"), 0.80)
	style.border_color = color.lerp(Color("f5f0e5"), 0.15)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 7
	style.content_margin_right = 7
	style.content_margin_top = 2
	style.content_margin_bottom = 2
	pill.add_theme_stylebox_override("panel", style)
	var lbl := Label.new()
	lbl.text = text
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", color.lightened(0.25))
	pill.add_child(lbl)
	return pill


static func weapon_trait_pills(weapon: Dictionary, db: Content = null) -> HFlowContainer:
	var flow_box := HFlowContainer.new()
	flow_box.add_theme_constant_override("h_separation", 5)
	flow_box.add_theme_constant_override("v_separation", 4)
	flow_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var atype := str(weapon.get("apparatus_type", ""))
	if APPARATUS_INFO.has(atype):
		var adef: Dictionary = APPARATUS_INFO[atype]
		flow_box.add_child(tag_pill(str(adef.name), str(adef.tip), Color(str(adef.color))))

	var tname := str(weapon.get("trait_name", "武器特性"))
	var ttext := str(weapon.get("trait_text", ""))
	if tname != "":
		var tip := "【%s】\n%s\n\n攻击间隔 %s · 暴击率 %s · 暴击倍率 %.2fx · 额外弹道 +%d · 额外召唤 +%d" % [
			tname, ttext,
			Kit.seconds(float(weapon.get("attack_interval", 1.0))),
			Kit.percent(float(weapon.get("crit_chance", 0.0))),
			float(weapon.get("crit_multiplier", 2.0)),
			int(weapon.get("extra_projectiles", 0)),
			int(weapon.get("extra_summons", 0)),
		]
		flow_box.add_child(tag_pill("特效·" + tname, tip, Color("68cc7d")))

	if bool(weapon.get("slot_locked", false)):
		flow_box.add_child(tag_pill("禁忌限槽", "【禁忌限槽】此武器不可在休息室扩充卡槽，以固定短链换取极致单槽倍率或特殊规律。", Color("ff7875")))

	for t in weapon.get("innate_tags", []):
		var tk := str(t)
		flow_box.add_child(tag_pill(tag_name(tk), tag_tooltip(tk, db), tag_color(tk)))
	return flow_box


static func _spec_truthy(v) -> bool:
	match typeof(v):
		TYPE_BOOL:
			return bool(v)
		TYPE_INT, TYPE_FLOAT:
			return float(v) != 0.0
		TYPE_STRING:
			return str(v) != ""
	return v != null


static func item_tags_row(item: Dictionary, db: Content = null) -> HFlowContainer:
	var flow_box := HFlowContainer.new()
	flow_box.add_theme_constant_override("h_separation", 5)
	flow_box.add_theme_constant_override("v_separation", 4)
	flow_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var seen_kw := {}
	for eff in item.get("effects", []):
		var kind := str(eff.get("type", ""))
		if KEYWORD_TIPS.has(kind) and not seen_kw.has(kind):
			seen_kw[kind] = true
			var kw_tip := str(KEYWORD_TIPS[kind])
			var kw_title := kw_tip.substr(1, kw_tip.find("】") - 1) if kw_tip.find("】") > 1 else kind
			flow_box.add_child(tag_pill(kw_title, kw_tip, Color("e6c98a")))
	var asp: Dictionary = item.get("action_spec", {})
	for k in asp.keys():
		var kw_key := str(asp[k]) if str(k) == "trigger_kind" else str(k)
		if KEYWORD_TIPS.has(kw_key) and not seen_kw.has(kw_key) and _spec_truthy(asp[k]):
			seen_kw[kw_key] = true
			var kw_tip2 := str(KEYWORD_TIPS[kw_key])
			var kw_title2 := kw_tip2.substr(1, kw_tip2.find("】") - 1) if kw_tip2.find("】") > 1 else kw_key
			flow_box.add_child(tag_pill(kw_title2, kw_tip2, Color("a8d8ff")))
	return flow_box


static func link_tooltip(item: Dictionary, db: Content = null, step_info: Dictionary = {}, compiled_stat: Dictionary = {}, star_override := 0) -> String:
	if item.is_empty():
		return "空连携槽\n从下方背包左键拖入一件术式，或跨载匣拖拽换位；右键可卸回背包。"
	var rarity := str(item.get("rarity", "white"))
	var star := star_override if star_override > 0 else clampi(int(item.get("star", int(compiled_stat.get("star", 1)))), 1, 3)
	var star_txt := ""
	if star == 2:
		star_txt = " [2★+]"
	elif star >= 3:
		star_txt = " [3★++]"
	var sk := str(item.get("spell_kind", ""))
	var sk_txt := str(SPELL_KIND_INFO.get(sk, {}).get("name", ""))
	var action_desc := str(item.get("action_text", item.get("effect_text", "")))
	var lines: Array[String] = [
		"[%s%s]%s %s" % [Kit.rarity_name(rarity), (" · " + sk_txt) if sk_txt != "" else "", star_txt, str(item.get("name", ""))],
		action_desc,
	]
	if not compiled_stat.is_empty():
		var ckind := str(compiled_stat.get("kind", ""))
		var trig := str(compiled_stat.get("triggered_by", "主槽"))
		var stat_parts: Array[String] = []
		if ckind == "projectile":
			stat_parts.append("单发伤害 %d" % int(round(float(compiled_stat.get("damage", 0.0)))))
			var cnt := int(compiled_stat.get("count", 1))
			var br := int(compiled_stat.get("burst_repeat", 1))
			stat_parts.append("弹道 %d发%s" % [cnt, ("×%d连发" % br) if br > 1 else ""])
			stat_parts.append("暴击 %d%% (%.1f×)" % [int(round(float(compiled_stat.get("crit_chance", 0.0)) * 100.0)), float(compiled_stat.get("crit_mult", 2.0))])
			var ex_parts: Array[String] = []
			if int(compiled_stat.get("pierce", 0)) > 0:
				ex_parts.append("穿透+%d" % int(compiled_stat.get("pierce", 0)))
			if int(compiled_stat.get("bounce", 0)) > 0:
				ex_parts.append("弹跳+%d" % int(compiled_stat.get("bounce", 0)))
			if float(compiled_stat.get("homing", 0.0)) > 0.01:
				ex_parts.append("追踪%d%%" % int(round(float(compiled_stat.get("homing", 0.0)) * 100.0)))
			if float(compiled_stat.get("aoe", 0.0)) > 1.0:
				ex_parts.append("爆破半径%d" % int(round(float(compiled_stat.get("aoe", 0.0)))))
			if int(compiled_stat.get("chain_lightning", 0)) > 0:
				ex_parts.append("闪电链%d" % int(compiled_stat.get("chain_lightning", 0)))
			if float(compiled_stat.get("dot_dps", 0.0)) > 0.5:
				ex_parts.append("持续%d/s" % int(round(float(compiled_stat.get("dot_dps", 0.0)))))
			lines.append("")
			lines.append("【当前槽位修饰后实战面板（%s）】" % trig)
			lines.append(" · ".join(stat_parts))
			if not ex_parts.is_empty():
				lines.append("附带词条：" + " · ".join(ex_parts))
		elif ckind == "summon":
			stat_parts.append("单击伤害 %d" % int(round(float(compiled_stat.get("damage", 0.0)))))
			stat_parts.append("造物血量 %d" % int(round(float(compiled_stat.get("hp", 50.0)))))
			stat_parts.append("每批+%d · 上限%d · 间隔%.2fs" % [
				int(compiled_stat.get("spawn_batch", 1)),
				int(compiled_stat.get("max_cap", 6)),
				float(compiled_stat.get("attack_interval", 1.1)),
			])
			lines.append("")
			lines.append("【当前槽位修饰后实战面板（%s）】" % trig)
			lines.append(" · ".join(stat_parts))
			var s_ex: Array[String] = []
			if str(compiled_stat.get("override_attack_name", "")) != "":
				s_ex.append("已改写普攻→" + str(compiled_stat.get("override_attack_name", "")))
			if bool(compiled_stat.get("umbilical_tether", false)):
				s_ex.append("血脉脐带电弧 %d/s" % int(round(float(compiled_stat.get("tether_dps", 24.0)))))
			if int(compiled_stat.get("multicast", 0)) > 0:
				s_ex.append("多重+%d" % int(compiled_stat.get("multicast", 0)))
			if not s_ex.is_empty():
				lines.append("附带词条：" + " · ".join(s_ex))
	if not step_info.is_empty():
		var tags_live: Array[String] = []
		if float(step_info.get("amp", 1.0)) > 1.01:
			tags_live.append("受左侧蓄能/增幅 ×%.2f" % float(step_info.get("amp", 1.0)))
		if int(step_info.get("split_in", 0)) > 0:
			tags_live.append("获前置折射散射 +%d" % int(step_info.get("split_in", 0)))
		if bool(step_info.get("echoed", false)) or bool(step_info.get("repeated", false)):
			tags_live.append("已触发复读回响")
		if not tags_live.is_empty():
			lines.append("当前实时连携状态：" + " · ".join(tags_live))
	var extra_tips: Array[String] = []
	for eff in item.get("effects", []):
		var kind := str(eff.get("type", ""))
		if KEYWORD_TIPS.has(kind):
			extra_tips.append(str(KEYWORD_TIPS[kind]))
	var asp_l: Dictionary = item.get("action_spec", {})
	for k in asp_l.keys():
		var kw_key_l := str(asp_l[k]) if str(k) == "trigger_kind" else str(k)
		if KEYWORD_TIPS.has(kw_key_l) and _spec_truthy(asp_l[k]):
			var tip_l := str(KEYWORD_TIPS[kw_key_l])
			if not extra_tips.has(tip_l):
				extra_tips.append(tip_l)
	if not extra_tips.is_empty():
		lines.append("")
		for t in extra_tips:
			lines.append(t)
	var flv := str(item.get("flavor", ""))
	if flv != "":
		lines.append("")
		lines.append("「%s」" % flv)
	return "\n".join(lines)


static func passive_tooltip(item: Dictionary, _db: Content = null) -> String:
	if item.is_empty():
		return "遗物栏\n拾取遗物后将永久自动激活生效，无数量上限且不可卸除。"
	var rarity := str(item.get("rarity", "white"))
	var sk := str(item.get("spell_kind", ""))
	var sk_txt := str(SPELL_KIND_INFO.get(sk, {}).get("name", ""))
	var action_desc := str(item.get("action_text", item.get("effect_text", "")))
	var lines: Array[String] = [
		"[常驻遗物 · %s%s] %s" % [Kit.rarity_name(rarity), (" · " + sk_txt) if sk_txt != "" else "", str(item.get("name", ""))],
		action_desc,
	]
	for eff in item.get("effects", []):
		var kind := str(eff.get("type", ""))
		if KEYWORD_TIPS.has(kind):
			lines.append("")
			lines.append(str(KEYWORD_TIPS[kind]))
	var flv := str(item.get("flavor", ""))
	if flv != "":
		lines.append("")
		lines.append("「%s」" % flv)
	return "\n".join(lines)


static func weapon_tooltip(weapon: Dictionary, db: Content = null, bonus_forge_lvl := 0, bonus_slots := 0) -> String:
	if weapon.is_empty():
		return "未装备武器载匣"
	var rarity := str(weapon.get("rarity", "white"))
	var atype := str(weapon.get("apparatus_type", "revolver"))
	var ainfo: Dictionary = APPARATUS_INFO.get(atype, {"name": atype, "tip": ""})
	var base_slots := int(weapon.get("link_slots", 4))
	var w_locked := bool(weapon.get("slot_locked", false))
	var eff_slots := clampi(base_slots + (0 if w_locked else bonus_slots), 4, 10)
	var ep := int(weapon.get("extra_projectiles", 0))
	var es := int(weapon.get("extra_summons", 0))
	var eff_interval := float(weapon.get("attack_interval", 0.9)) * pow(0.92, float(maxi(bonus_forge_lvl, 0)))
	var eff_crit := float(weapon.get("crit_chance", 0.0)) + float(maxi(bonus_forge_lvl, 0)) * 0.04
	var starter_names: Array[String] = []
	for raw_st in weapon.get("starter_spells", []):
		var sid := str(raw_st)
		if sid == "":
			continue
		if db != null and not db.link(sid).is_empty():
			starter_names.append(str(db.link(sid).get("name", sid)))
		else:
			starter_names.append(sid)
	var lines: Array[String] = [
		"[武器载匣 · %s] %s" % [Kit.rarity_name(rarity), str(weapon.get("name", ""))],
		"底盘类型：%s" % str(ainfo.get("name", atype)),
		"底盘机制：%s" % str(ainfo.get("tip", "")),
		"术式槽位：%d 槽%s | 额外弹道：+%d | 额外召唤：+%d" % [
			eff_slots,
			"（禁忌限槽）" if w_locked else (("（含锻槽+%d）" % bonus_slots) if bonus_slots > 0 else ""),
			ep,
			es,
		],
		"间隔：%s | 暴击：%s (%.2f×) | 激发畸变：+%s%%%s" % [
			Kit.seconds(eff_interval),
			Kit.percent(eff_crit),
			float(weapon.get("crit_multiplier", 2.0)),
			"%.1f" % float(weapon.get("aberration_per_cast", 4.0)),
			(" | 机括校调Lv.%d" % bonus_forge_lvl) if bonus_forge_lvl > 0 else "",
		],
		"说明：武器本身无基础攻击力，伤害完全由槽内术式与连携链决定。",
	]
	if not starter_names.is_empty():
		lines.append("开局携带时初始自带：%s（局内拾获新载匣默认为空槽）" % "、".join(starter_names))
	var trait_txt := str(weapon.get("trait_text", ""))
	if trait_txt != "":
		lines.append("专属特性：%s" % trait_txt)
	var flv := str(weapon.get("flavor", ""))
	if flv != "":
		lines.append("")
		lines.append("「%s」" % flv)
	return "\n".join(lines)


static func category_badge(kind: String, item: Dictionary) -> Control:
	if kind == "weapon":
		var atype := str(item.get("apparatus_type", ""))
		var ad: Dictionary = APPARATUS_INFO.get(atype, {})
		var aname := str(ad.get("name", "载匣"))
		var col := Color(str(ad.get("color", "ffd369")))
		return Kit.badge("武器 · %s" % aname, col)
	if kind == "link":
		var sk := str(item.get("spell_kind", "modifier"))
		var sd: Dictionary = SPELL_KIND_INFO.get(sk, {"name": "术式", "color": "9cc4ff"})
		return Kit.badge("术式 · %s" % str(sd.get("name", "术式")), Color(str(sd.get("color", "9cc4ff"))))
	if kind == "passive":
		return Kit.badge("遗物 · 常驻被动", Color("d475ff"))
	return Kit.badge("补给 · 战地药水", Color("68cc7d"))
