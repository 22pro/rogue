class_name Glossary
extends RefCounted

const Kit = preload("res://scripts/ui/ui_kit.gd")

const APPARATUS_INFO := {
	"revolver": {"name": "左轮底盘", "color": "f2d08b", "tip": "【左轮转轮载匣】仅能使用投射弹道作为主发（可接触发召唤）；第 6 发「热膛尾弹」伤害 +40% 且必定暴击，当自身畸变值 ≥ 50% 时额外降低 8% 畸变值。"},
	"lantern": {"name": "煤油提灯底盘", "color": "ffe79e", "tip": "【煤油提灯载匣】手电光锥内存在敌人时自动按节拍施法，投射物飞出光锥即消散（无伤害）；畸变越高施法越快，但光锥会随畸变略微收窄。"},
	"gramophone": {"name": "留声机底盘", "color": "ff9c42", "tip": "【手摇留声机/风琴】单次激发同时释放 2–3 组法术块并共享修饰；单位时间倾泻多标签，代价是每次激发积累较高畸变值。"},
	"specimen_box": {"name": "活体标本箱", "color": "68bfa8", "tip": "【活体标本箱】纯召唤增幅底盘：每次孵化数量 +1、造物上限 +2、生命 +25% 且攻击更快；不主动吞噬槽内投射物（如需让造物改射飞弹需装入专门的改写修饰）。"},
	"prism_box": {"name": "双相棱镜盒", "color": "a8d8ff", "tip": "【双相棱镜盒】角色异化为「双面人」并投射前后双光锥：左半槽正向朝前、右半槽逆序朝后（紧邻中线修饰按 0.75× 跨镜折射），双侧都有主术式时产生共鸣增伤 +35%。"},
}

const SPELL_KIND_INFO := {
	"projectile": {"name": "投射类", "color": "f2d08b"},
	"summon": {"name": "召唤类", "color": "68bfa8"},
	"modifier": {"name": "修饰传导类", "color": "9cc4ff"},
	"trigger": {"name": "触发仪式类", "color": "d475ff"},
}

const TAG_DEFS := {
	"flash": {"name": "强光", "color": "f2e28b", "desc": "强光类仪式标签。可与粗盐/裂镜/受潮/虚空激活反应。"},
	"salt": {"name": "粗盐", "color": "d8e6f2", "desc": "粗盐类仪式标签。可与强光/空瓶/裂镜/虚空激活反应。"},
	"pipe": {"name": "铜管", "color": "d99a6c", "desc": "铜管类仪式标签。可与受潮/空瓶/秘墨激活反应。"},
	"damp": {"name": "受潮", "color": "68bfa8", "desc": "受潮类仪式标签。可与铜管/圣银/强光激活反应。"},
	"vessel": {"name": "空瓶", "color": "9cc4ff", "desc": "空瓶类仪式标签。可与粗盐/铜管/血契激活反应。"},
	"silver": {"name": "圣银", "color": "d4e0f0", "desc": "圣银类仪式标签。可与受潮/血契激活反应。"},
	"mirror": {"name": "裂镜", "color": "a8d8ff", "desc": "裂镜类仪式标签。可与强光/粗盐/秘墨激活反应。"},
	"blood": {"name": "血契", "color": "e66c75", "desc": "血契类仪式标签。可与圣银/空瓶/虚空激活反应。"},
	"ink": {"name": "秘墨", "color": "8a99c4", "desc": "秘墨类仪式标签。可与裂镜/铜管/虚空激活反应。"},
	"void": {"name": "虚空", "color": "b784ff", "desc": "虚空类仪式标签。可与粗盐/强光/血契/秘墨激活反应。"},
}

const KEYWORD_TIPS := {
	"split_next": "【折射分裂】令右侧相邻术式额外多发射 1 颗飞弹或附加多重分支。",
	"charge_next": "【蓄能过载】把强力能量灌入右侧相邻术式，放大其单格效果与暴击率。",
	"amplify_next": "【单格增幅】按比例放大右侧相邻修饰或触发格的效果（置于强力效果前收益更高）。",
	"echo_prev": "【复读上一格】再复制一遍左侧相邻格的法术或修饰效果。",
	"mimic_adj": "【拟态复写】自动复制右侧相邻格（右侧为空则复制左侧），多释放一份相同效果。",
	"umbilical_tether": "【血脉脐带】在主角与召唤物之间拉出导电血线，穿过连线的敌怪会持续受到电击与减速。",
	"override_summon_attack": "【召唤普攻改写】不再保留左侧造物原生攻击形态，改为直接按倍率发射右侧插接的投射物。",
	"crit_echo_right": "【暴击触发】左侧术式（含飞弹与召唤造物）发生暴击时，自动在命中处激发右侧术式。",
	"cadence_overclock": "【计数共振】每累计施放固定次数后额外触发右侧术式。",
	"apply_corrupt": "【深渊侵蚀】给目标叠加侵蚀层数；积满 12 层（含 1.4 秒冷却保护）即引爆无视护甲的真实伤害。",
	"dot_detonate": "【引爆腐化】立刻结算目标身上累计的持续伤害。",
	"blood_sacrifice": "【血契献祭】每次激发主动消耗少量自身生命，换取高额伤害乘法加成。",
	"shred_armor": "【破甲】命中先削减敌方护甲，搭配无甲追伤类词条爆发极高。",
	"execute_missing_hp": "【斩杀】目标已损失生命越高，本次伤害加成越高。",
	"per_fusion_dmg": "【仪式共鸣】链上同时激活的仪式反应种类越多，伤害倍率越高。",
}


static func tag_name(tag: String) -> String:
	var def: Dictionary = TAG_DEFS.get(tag, {})
	return str(def.get("name", tag))


static func tag_color(tag: String) -> Color:
	var def: Dictionary = TAG_DEFS.get(tag, {})
	return Color(str(def.get("color", "9eb3cc")))


static func tag_tooltip(tag: String, db: Content = null) -> String:
	var def: Dictionary = TAG_DEFS.get(tag, {})
	var cname := str(def.get("name", tag))
	var base := str(def.get("desc", "仪式标签：与特定标签同时出现在连携链或武器上时触发额外反应。"))
	if db == null:
		return "【%s】（%s）\n%s" % [cname, tag, base]
	var lines: Array[String] = ["【%s】仪式标签" % cname, base, "", "可触发的合成公式："]
	for f in db.fusions:
		var req: Array = f.get("all_tags", [])
		if req.has(tag):
			var c_tags: PackedStringArray = []
			for rt in req:
				c_tags.append("【%s】" % tag_name(str(rt)))
			lines.append("• %s ＝ %s（%s）" % [" + ".join(c_tags), str(f.get("name", "")), str(f.get("note", ""))])
	return "\n".join(lines)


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


static func item_tags_row(item: Dictionary, db: Content = null) -> HFlowContainer:
	var flow_box := HFlowContainer.new()
	flow_box.add_theme_constant_override("h_separation", 5)
	flow_box.add_theme_constant_override("v_separation", 4)
	flow_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var seen_kw := {}
	for eff in item.get("effects", []):
		var kind := str(eff.get("type", ""))
		if kind == "tag":
			var tk := str(eff.get("tag", ""))
			flow_box.add_child(tag_pill(tag_name(tk), tag_tooltip(tk, db), tag_color(tk)))
		elif KEYWORD_TIPS.has(kind) and not seen_kw.has(kind):
			seen_kw[kind] = true
			var kw_tip := str(KEYWORD_TIPS[kind])
			var kw_title := kw_tip.substr(1, kw_tip.find("】") - 1) if kw_tip.find("】") > 1 else kind
			flow_box.add_child(tag_pill(kw_title, kw_tip, Color("e6c98a")))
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
		if kind == "tag":
			var tk := str(eff.get("tag", ""))
			extra_tips.append(tag_tooltip(tk, db))
		elif KEYWORD_TIPS.has(kind):
			extra_tips.append(str(KEYWORD_TIPS[kind]))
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
