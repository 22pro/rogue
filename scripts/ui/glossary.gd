class_name Glossary
extends RefCounted

const Kit = preload("res://scripts/ui/ui_kit.gd")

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
	"split_next": "【折射分裂】令右侧紧邻连携槽额外分裂 +1 连射并微幅增幅其效果（置于强力单体件前效果极佳）。",
	"charge_next": "【蓄能过载】把强力能量灌入右侧紧邻格，大幅放大该格数值与暴击率。",
	"amplify_next": "【单格增幅】按比例放大右侧紧邻连携格的全部数值效果（若接在多格连锁后需注意摆放顺序）。",
	"echo_prev": "【复读上一格】再触发一遍左侧紧邻格的所有词条（先放强力单件、右侧紧跟复读器收益极高）。",
	"crit_echo_right": "【暴击追击】当本次开火暴击时，额外激发一次基于本次伤害的追踪追击。",
	"cadence_overclock": "【节拍共振】每第 N 次开火时全链共鸣，显著放大当发总伤害。",
	"apply_corrupt": "【深渊侵蚀】给目标叠加侵蚀层数；积满 12 层（含 1.4 秒冷却保护）即引爆一记无视护甲的真实伤害。",
	"dot_detonate": "【引爆腐化】立刻结算并引爆目标身上一定比例的残余持续伤害。",
	"blood_sacrifice": "【血契献祭】每次开火主动消耗少量自身生命，换取高额乘法伤害加成。",
	"shred_armor": "【破甲】命中先剥除敌方护甲，搭配无甲追伤类词条爆发极高。",
	"execute_missing_hp": "【斩杀】目标已损失生命越高，本发伤害加成越恐怖。",
	"per_fusion_dmg": "【仪式共鸣】链上同时激活的仪式反应种类越多，每触发 1 种都额外抬升总伤。",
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

	var tname := str(weapon.get("trait_name", "武器特性"))
	var ttext := str(weapon.get("trait_text", ""))
	if tname != "":
		var tip := "【%s】\n%s\n\n基础伤害 %d · 攻击间隔 %s · 暴击率 %s · 暴击倍率 %.2fx" % [
			tname, ttext,
			int(weapon.get("base_damage", 0)),
			Kit.seconds(float(weapon.get("attack_interval", 1.0))),
			Kit.percent(float(weapon.get("crit_chance", 0.0))),
			float(weapon.get("crit_multiplier", 2.0)),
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


static func link_tooltip(item: Dictionary, db: Content = null, step_info: Dictionary = {}) -> String:
	if item.is_empty():
		return "空连携槽\n从下方背包左键拖入一件连携件，或右键单击下方背包图标直接装配。"
	var rarity := str(item.get("rarity", "white"))
	var lines: Array[String] = [
		"[%s] %s" % [Kit.rarity_name(rarity), str(item.get("name", ""))],
		str(item.get("effect_text", "")),
	]
	if not step_info.is_empty():
		var note := "当前槽位结算：该格后单发 %d" % int(step_info.get("damage_after", 0))
		if float(step_info.get("amp", 1.0)) > 1.01:
			note += "（受增幅 ×%.2f）" % float(step_info.get("amp", 1.0))
		if int(step_info.get("split_in", 0)) > 0:
			note += "（折射连射 +%d）" % int(step_info.get("split_in", 0))
		if bool(step_info.get("echoed", false)) or bool(step_info.get("repeated", false)):
			note += "（已触发复读）"
		lines.append(note)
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


static func passive_tooltip(item: Dictionary) -> String:
	if item.is_empty():
		return "空被动栏\n右键单击下方被动图标即可装备（最多上场 6 件）。"
	var rarity := str(item.get("rarity", "white"))
	var lines: Array[String] = [
		"[%s] %s" % [Kit.rarity_name(rarity), str(item.get("name", ""))],
		str(item.get("effect_text", "")),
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
