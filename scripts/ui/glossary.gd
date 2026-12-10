class_name Glossary
extends RefCounted

const Kit = preload("res://scripts/ui/ui_kit.gd")
const RichTooltipScript = preload("res://scripts/ui/rich_tooltip.gd")

const APPARATUS_INFO := {
	"revolver": {"name": "左轮", "color": "f2d08b", "tip": "自由装配投射/召唤/触发术式；第 6 发「热膛尾弹」必暴、+45% 伤并降低 8% 畸变值。"},
	"gramophone": {"name": "留声机", "color": "ff9c42", "tip": "单次开火同时触发 2–3 组相邻术式并共享全部修饰，瞬间倾泻密集弹雨。"},
	"specimen_box": {"name": "标本箱", "color": "68bfa8", "tip": "纯召唤增幅底盘：同批额外召唤并提高造物上限与攻速，如需改射飞弹需装入改写契约。"},
}

const SPELL_KIND_INFO := {
	"projectile": {"name": "投射", "color": "f2d08b"},
	"summon": {"name": "召唤", "color": "68bfa8"},
	"modifier": {"name": "修饰", "color": "9cc4ff"},
	"trigger": {"name": "触发", "color": "d475ff"},
}

const TAG_DEFS := {}

const KEYWORD_TIPS := {
	"split_next": "【折射分裂】令右侧相邻术式额外多发射 1 颗飞弹或附加多重分支。",
	"charge_next": "【蓄能过载】把强力能量灌入右侧相邻术式，放大其单格效果与暴击率。",
	"amplify_next": "【正向乘算增幅】按正向乘算放大右侧紧邻 1 格的正面增益与减免，负面代价不变。",
	"echo_prev": "【复读上一格】再复制一遍左侧相邻格的法术或修饰效果。",
	"mimic_adj": "【拟态复写】自动复制右侧相邻格（右侧为空则复制左侧），多释放一份相同效果。",
	"umbilical_tether": "【血脉脐带】在主角与召唤物之间拉出自带微光的导电血线，触线敌人持续受伤并减速。",
	"override_summon_attack": "【召唤普攻改写】改写左侧造物普攻方式，改为发射紧邻右侧插接的投射物。",
	"crit_echo_right": "【暴击触发】左侧术式（含飞弹与召唤造物）发生暴击时，自动在命中处激发右侧术式。",
	"cadence_overclock": "【计数共振】每累计施放固定次数后额外触发右侧术式。",
	"apply_corrupt": "【深渊侵蚀】给目标叠加侵蚀层数；积满 12 层（含 1.4 秒冷却保护）即引爆无视护甲的真实伤害。",
	"dot_detonate": "【引爆腐化】立刻结算目标身上累计的持续伤害。",
	"blood_sacrifice": "【血契献祭】每次激发主动消耗少量自身生命，换取高额伤害乘法加成。",
	"shred_armor": "【破甲】命中先削减敌方护甲。",
	"execute_missing_hp": "【斩杀】目标已损失生命越高，本次伤害加成越高。",
	"exposed_slow": "【强光致盲】照射处于「曝露」状态的敌人时附带强效减速。",
	"origin_hijack": "【原点劫持】重定向右侧相邻法术的施法起点（上发终点 / 全体造物宿体 / 最高血量曝露敌头顶）。",
	"sanity_discharge": "【理智倾泻】消耗全部当前畸变值，按步长追加多轮齐射并在落点残留大范围强光区。",
	"aberration_overload": "【畸变超载】根据当前畸变值实时增加右侧法术并发数与弹体体积。",
	"blood_frenzy_aura": "【以血养狂】≥50% 畸变持续掉血保底 1 血不致死，并为友方造物叠加狂暴输出与爆径。",
	"trigger_fanatic_echo": "【狂热回响】左侧暴击或击杀时完整复读左侧法术链（含 0.5 秒冷却与 2× 畸变代价）。",
	"rear_mirror": "【背向镜像】施法同时生成背后虚影逆序施放镜像法术，并在身后留下 3 秒微光尾迹。",
	"trigger_auto_light_pulse": "【自律脉灯】有敌人踏入任意友方光区时自动周期激发右侧术式并续满光区倒计时。",
	"gravity_converge": "【引力聚合】出膛瞬间吸收场上低速己方弹幕融合为 1.25× 超大高光球；穿过血脉脐带二次分裂。",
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
	var pill := RichTooltipScript.TooltipPanel.new()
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


static func weapon_lines(weapon: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var raw_lines = weapon.get("trait_lines", [])
	if raw_lines is Array and not (raw_lines as Array).is_empty():
		for ln in raw_lines:
			var s := str(ln).strip_edges()
			if s != "":
				out.append(s)
		return out
	var fallback := str(weapon.get("trait_text", "")).strip_edges()
	if fallback != "":
		for part in fallback.split("\n", false):
			var sp := part.strip_edges()
			if sp != "":
				out.append(sp)
	return out


static func item_effect_lines(item: Dictionary, star := 1) -> Array[String]:
	var out: Array[String] = []
	var raw_lines = item.get("effect_lines", [])
	if raw_lines is Array and not (raw_lines as Array).is_empty():
		for ln in raw_lines:
			var s := str(ln).strip_edges()
			if s != "":
				out.append(s)
	else:
		var fallback := str(item.get("effect_text", item.get("action_text", ""))).strip_edges()
		if fallback != "":
			for part in fallback.split("\n", false):
				var sp := part.strip_edges()
				if sp != "":
					out.append(sp)

	if star >= 2 and not item.is_empty() and str(item.get("spell_kind", "")) != "passive":
		var scaled_item := item.duplicate(true)
		scaled_item["star"] = star
		scaled_item["_star"] = star
		var base_sp: Dictionary = item.get("action_spec", {})
		var scaled_sp: Dictionary = SpellCompiler._scaled_action_spec(scaled_item)
		var sk := str(item.get("spell_kind", ""))
		if sk == "projectile" or sk == "summon":
			var dmg_base := float(base_sp.get("damage", 0.0))
			var dmg_new := float(scaled_sp.get("damage", 0.0))
			if dmg_base > 0.0 and not out.is_empty():
				var new_d_int := int(round(dmg_new))
				var old_d_int := int(round(dmg_base))
				for i in out.size():
					if out[i].find("伤害 %d" % old_d_int) >= 0:
						out[i] = out[i].replace("伤害 %d" % old_d_int, "伤害 %d" % new_d_int)
					elif out[i].find("%d 伤害" % old_d_int) >= 0:
						out[i] = out[i].replace("%d 伤害" % old_d_int, "%d 伤害" % new_d_int)
					elif out[i].find("（%d 伤害）" % old_d_int) >= 0:
						out[i] = out[i].replace("（%d 伤害）" % old_d_int, "（%d 伤害）" % new_d_int)
			if sk == "summon":
				var cap_old := int(base_sp.get("max_cap", 0))
				var cap_new := int(scaled_sp.get("max_cap", 0))
				var hp_old := int(round(float(base_sp.get("hp", 0.0))))
				var hp_new := int(round(float(scaled_sp.get("hp", 0.0))))
				for i in out.size():
					if cap_old > 0 and cap_new != cap_old:
						out[i] = out[i].replace("最多存在 %d 只" % cap_old, "最多存在 %d 只" % cap_new)
						out[i] = out[i].replace("最多存在 %d 座" % cap_old, "最多存在 %d 座" % cap_new)
					if hp_old > 0 and hp_new != hp_old:
						out[i] = out[i].replace("生命 %d" % hp_old, "生命 %d" % hp_new)
			var star_bits: Array[String] = []
			if dmg_new > dmg_base + 0.1:
				star_bits.append("伤害 %.0f" % dmg_new)
			if float(scaled_sp.get("aoe", 0.0)) > float(base_sp.get("aoe", 0.0)) + 0.5:
				star_bits.append("爆径 %.0f" % float(scaled_sp.aoe))
			if float(scaled_sp.get("dot_dps", 0.0)) > float(base_sp.get("dot_dps", 0.0)) + 0.2:
				star_bits.append("持续 %.1f/秒" % float(scaled_sp.dot_dps))
			if not star_bits.is_empty():
				out.append("【%d★ 成长】" % star + " · ".join(star_bits))
		else:
			var mod_bits: Array[String] = []
			if scaled_sp.has("amplify_next"):
				mod_bits.append("右侧全属性 +%d%%" % int(round((float(scaled_sp.amplify_next) - 1.0) * 100.0)))
			if scaled_sp.has("dmg_mul") and float(scaled_sp.dmg_mul) > 1.0:
				mod_bits.append("伤害 +%d%%" % int(round((float(scaled_sp.dmg_mul) - 1.0) * 100.0)))
			if scaled_sp.has("interval_mul") and float(scaled_sp.interval_mul) < 1.0:
				mod_bits.append("冷却 -%d%%" % int(round((1.0 - float(scaled_sp.interval_mul)) * 100.0)))
			if scaled_sp.has("aberration_mul") and float(scaled_sp.aberration_mul) < 1.0:
				mod_bits.append("畸变消耗 -%d%%" % int(round((1.0 - float(scaled_sp.aberration_mul)) * 100.0)))
			if scaled_sp.has("crit_bonus"):
				mod_bits.append("暴击 +%d%%" % int(round(float(scaled_sp.crit_bonus) * 100.0)))
			for ik in [["multicast", "并发+"], ["pierce", "穿透+"], ["bounce", "弹墙+"], ["chain_lightning", "连雷"], ["split_on_hit", "命中分裂"], ["split_on_end", "消散分裂"], ["kill_burst", "击杀裂变"]]:
				var kv := str(ik[0])
				if int(scaled_sp.get(kv, 0)) > int(base_sp.get(kv, 0)):
					mod_bits.append("%s%d" % [str(ik[1]), int(scaled_sp[kv])])
			if float(scaled_sp.get("tether_dps", 0.0)) > float(base_sp.get("tether_dps", 0.0)) + 0.5:
				mod_bits.append("脐带 %.0f/秒" % float(scaled_sp.tether_dps))
			if float(scaled_sp.get("vent_aberration", 0.0)) > float(base_sp.get("vent_aberration", 0.0)) + 0.2:
				mod_bits.append("泄压 %.1f%%" % float(scaled_sp.vent_aberration))
			if float(scaled_sp.get("vent_on_kill", 0.0)) > float(base_sp.get("vent_on_kill", 0.0)) + 0.2:
				mod_bits.append("击杀泄压 %.1f%%" % float(scaled_sp.vent_on_kill))
			if float(scaled_sp.get("pulse_interval", 0.0)) > 0.0:
				mod_bits.append("间隔 %.2fs (%.0f%%伤)" % [float(scaled_sp.pulse_interval), float(scaled_sp.get("pulse_dmg_ratio", 0.8)) * 100.0])
			if scaled_sp.has("echo_dmg_mul"):
				mod_bits.append("回响 %d%%伤 (CD %.2fs)" % [int(round(float(scaled_sp.echo_dmg_mul) * 100.0)), float(scaled_sp.get("echo_cd", 0.5))])
			if not mod_bits.is_empty():
				out.append("【%d★ 成长】" % star + " · ".join(mod_bits))
	return out


static func build_effect_lines_box(lines: Array, font_size := 13, prefix := "• ") -> VBoxContainer:
	var box := Kit.column(2)
	for raw_ln in lines:
		var ln := str(raw_ln).strip_edges()
		if ln == "":
			continue
		var lbl := Kit.label(prefix + ln, font_size, RichTooltipScript.classify_line_color(ln))
		box.add_child(lbl)
	return box


static func weapon_trait_pills(weapon: Dictionary, db: Content = null) -> HFlowContainer:
	var flow_box := HFlowContainer.new()
	flow_box.add_theme_constant_override("h_separation", 5)
	flow_box.add_theme_constant_override("v_separation", 4)
	flow_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var atype := str(weapon.get("apparatus_type", ""))
	if APPARATUS_INFO.has(atype):
		var adef: Dictionary = APPARATUS_INFO[atype]
		flow_box.add_child(tag_pill("【%s】" % str(adef.name), str(adef.tip), Color(str(adef.color))))
	flow_box.add_child(tag_pill("【%d槽位】" % int(weapon.get("link_slots", 4)), "", Color("e6c98a")))
	if bool(weapon.get("slot_locked", false)):
		flow_box.add_child(tag_pill("【限槽】", "不可扩充槽位，全部槽内术式享受高额正向乘算增幅。", Color("ff7875")))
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


static func item_tags_row(item: Dictionary, _db: Content = null) -> HFlowContainer:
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


static func _payload_to_plain_text(payload: Dictionary) -> String:
	if payload.is_empty():
		return ""
	var out: Array[String] = []
	var star := int(payload.get("star", 1))
	var star_txt := " [2★+]" if star == 2 else (" [3★++]" if star >= 3 else "")
	out.append(str(payload.get("title", "")) + star_txt)
	var b_strs: Array[String] = []
	for b in payload.get("badges", []):
		if b is Dictionary:
			b_strs.append(str(b.get("text", "")))
	if not b_strs.is_empty():
		out.append("".join(b_strs))
	var ml := str(payload.get("meta_line", ""))
	if ml != "":
		out.append(ml)
	for ln in payload.get("effect_lines", []):
		out.append("• " + str(ln))
	for cl in payload.get("compiled_lines", []):
		out.append(str(cl))
	var flv := str(payload.get("flavor", "")).strip_edges()
	if flv != "":
		out.append("")
		out.append(flv)
	var hint := str(payload.get("hint", "")).strip_edges()
	if hint != "":
		out.append(hint)
	return "\n".join(out)


static func build_link_payload(item: Dictionary, _db: Content = null, step_info: Dictionary = {}, compiled_stat: Dictionary = {}, star_override := 0, extra_hint := "", mod_labels: PackedStringArray = PackedStringArray(), linked_ids: Array = []) -> Dictionary:
	if item.is_empty():
		return {}
	var rarity := str(item.get("rarity", "white"))
	var star := star_override if star_override > 0 else clampi(int(item.get("star", int(compiled_stat.get("star", 1)))), 1, 3)
	var sk := str(item.get("spell_kind", "modifier"))
	var sk_def: Dictionary = SPELL_KIND_INFO.get(sk, {"name": "术式", "color": "9cc4ff"})
	var badges: Array = [
		{"text": "【%s】" % str(sk_def.get("name", "术式")), "color": str(sk_def.get("color", "9cc4ff"))},
		{"text": Kit.rarity_name(rarity), "color": Kit.rarity_color(rarity).to_html(false)},
	]
	var lines := item_effect_lines(item, star)
	var c_lines: Array[String] = []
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
				ex_parts.append("持续%d/秒" % int(round(float(compiled_stat.get("dot_dps", 0.0)))))
			c_lines.append("【当前槽位实战面板（%s）】" % trig)
			c_lines.append(" · ".join(stat_parts))
			if not ex_parts.is_empty():
				c_lines.append("附带：" + " · ".join(ex_parts))
		elif ckind == "summon":
			stat_parts.append("单击伤害 %d" % int(round(float(compiled_stat.get("damage", 0.0)))))
			stat_parts.append("造物生命 %d" % int(round(float(compiled_stat.get("hp", 50.0)))))
			stat_parts.append("每批+%d · 上限%d · 间隔%.2fs" % [
				int(compiled_stat.get("spawn_batch", 1)),
				int(compiled_stat.get("max_cap", 6)),
				float(compiled_stat.get("attack_interval", 1.1)),
			])
			c_lines.append("【当前槽位实战面板（%s）】" % trig)
			c_lines.append(" · ".join(stat_parts))
			var s_ex: Array[String] = []
			if str(compiled_stat.get("override_attack_name", "")) != "":
				s_ex.append("改写普攻→" + str(compiled_stat.get("override_attack_name", "")))
			if bool(compiled_stat.get("umbilical_tether", false)):
				s_ex.append("血脉脐带 %d/秒" % int(round(float(compiled_stat.get("tether_dps", 24.0)))))
			if int(compiled_stat.get("multicast", 0)) > 0:
				s_ex.append("多重+%d" % int(compiled_stat.get("multicast", 0)))
			if not s_ex.is_empty():
				c_lines.append("附带：" + " · ".join(s_ex))
	if not step_info.is_empty():
		var tags_live: Array[String] = []
		if float(step_info.get("amp", 1.0)) > 1.01:
			tags_live.append("受左侧增幅 ×%.2f" % float(step_info.get("amp", 1.0)))
		if int(step_info.get("split_in", 0)) > 0:
			tags_live.append("获前置散射 +%d" % int(step_info.get("split_in", 0)))
		if bool(step_info.get("echoed", false)) or bool(step_info.get("repeated", false)):
			tags_live.append("已复读回响")
		if not tags_live.is_empty():
			c_lines.append("实时连携：" + " · ".join(tags_live))
	if not mod_labels.is_empty():
		c_lines.append("生效修饰：" + " · ".join(mod_labels))
	if not linked_ids.is_empty():
		var slot_nums: PackedStringArray = []
		for lid in linked_ids:
			slot_nums.append("#%d" % (int(lid) + 1))
		c_lines.append("关联槽位：" + ", ".join(slot_nums))
	return {
		"title": str(item.get("name", "")),
		"rarity": rarity,
		"star": star,
		"badges": badges,
		"meta_line": "",
		"effect_lines": lines,
		"compiled_lines": c_lines,
		"flavor": str(item.get("flavor", "")),
		"hint": extra_hint,
	}


static func build_passive_payload(item: Dictionary, _db: Content = null) -> Dictionary:
	if item.is_empty():
		return {}
	var rarity := str(item.get("rarity", "white"))
	return {
		"title": str(item.get("name", "")),
		"rarity": rarity,
		"star": 1,
		"badges": [
			{"text": "【遗物】", "color": "d475ff"},
			{"text": Kit.rarity_name(rarity), "color": Kit.rarity_color(rarity).to_html(false)},
		],
		"meta_line": "",
		"effect_lines": item_effect_lines(item, 1),
		"compiled_lines": [],
		"flavor": str(item.get("flavor", "")),
		"hint": "",
	}


static func build_weapon_payload(weapon: Dictionary, _db: Content = null, bonus_forge_lvl := 0, bonus_slots := 0, extra_hint := "") -> Dictionary:
	if weapon.is_empty():
		return {}
	var rarity := str(weapon.get("rarity", "white"))
	var atype := str(weapon.get("apparatus_type", "revolver"))
	var ainfo: Dictionary = APPARATUS_INFO.get(atype, {"name": atype, "color": "f2d08b"})
	var base_slots := int(weapon.get("link_slots", 4))
	var w_locked := bool(weapon.get("slot_locked", false))
	var eff_slots := clampi(base_slots + (0 if w_locked else bonus_slots), 4, 10)
	var badges: Array = [
		{"text": "【%s】" % str(ainfo.get("name", atype)), "color": str(ainfo.get("color", "f2d08b"))},
		{"text": "【%d槽位】" % eff_slots, "color": "e6c98a"},
	]
	if w_locked:
		badges.append({"text": "【限槽】", "color": "ff7875"})
	badges.append({"text": Kit.rarity_name(rarity), "color": Kit.rarity_color(rarity).to_html(false)})

	var eff_interval := float(weapon.get("attack_interval", 0.9)) * pow(0.92, float(maxi(bonus_forge_lvl, 0)))
	var eff_crit := float(weapon.get("crit_chance", 0.0)) + float(maxi(bonus_forge_lvl, 0)) * 0.04
	var meta_parts: Array[String] = [
		"间隔 %s" % Kit.seconds(eff_interval),
		"暴击 %s (%.2f×)" % [Kit.percent(eff_crit), float(weapon.get("crit_multiplier", 2.0))],
		"畸变 +%s%%/发" % ("%.1f" % float(weapon.get("aberration_per_cast", 4.0))),
	]
	if bonus_forge_lvl > 0:
		meta_parts.append("机括 Lv.%d" % bonus_forge_lvl)
	return {
		"title": str(weapon.get("name", "")),
		"rarity": rarity,
		"star": 1,
		"badges": badges,
		"meta_line": " · ".join(meta_parts),
		"effect_lines": weapon_lines(weapon),
		"compiled_lines": [],
		"flavor": str(weapon.get("flavor", "")),
		"hint": extra_hint,
	}


static func bind_link_tooltip(ctrl: Control, item: Dictionary, db: Content = null, step_info: Dictionary = {}, compiled_stat: Dictionary = {}, star_override := 0, extra_hint := "", mod_labels: PackedStringArray = PackedStringArray(), linked_ids: Array = []) -> void:
	if ctrl == null:
		return
	if item.is_empty():
		ctrl.remove_meta("_rich_tip")
		ctrl.tooltip_text = "空连携槽\n从下方背包左键拖入一件术式，或跨载匣拖拽换位；右键可卸回背包。"
		return
	var payload := build_link_payload(item, db, step_info, compiled_stat, star_override, extra_hint, mod_labels, linked_ids)
	ctrl.set_meta("_rich_tip", payload)
	ctrl.tooltip_text = _payload_to_plain_text(payload)


static func bind_passive_tooltip(ctrl: Control, item: Dictionary, db: Content = null) -> void:
	if ctrl == null:
		return
	if item.is_empty():
		ctrl.remove_meta("_rich_tip")
		ctrl.tooltip_text = "遗物栏\n拾取遗物后永久生效，无数量上限且不可卸除。"
		return
	var payload := build_passive_payload(item, db)
	ctrl.set_meta("_rich_tip", payload)
	ctrl.tooltip_text = _payload_to_plain_text(payload)


static func bind_weapon_tooltip(ctrl: Control, weapon: Dictionary, db: Content = null, bonus_forge_lvl := 0, bonus_slots := 0, extra_hint := "") -> void:
	if ctrl == null:
		return
	if weapon.is_empty():
		ctrl.remove_meta("_rich_tip")
		ctrl.tooltip_text = "未装备武器载匣"
		return
	var payload := build_weapon_payload(weapon, db, bonus_forge_lvl, bonus_slots, extra_hint)
	ctrl.set_meta("_rich_tip", payload)
	ctrl.tooltip_text = _payload_to_plain_text(payload)


static func link_tooltip(item: Dictionary, db: Content = null, step_info: Dictionary = {}, compiled_stat: Dictionary = {}, star_override := 0) -> String:
	if item.is_empty():
		return "空连携槽\n从下方背包左键拖入一件术式，或跨载匣拖拽换位；右键可卸回背包。"
	return _payload_to_plain_text(build_link_payload(item, db, step_info, compiled_stat, star_override))


static func passive_tooltip(item: Dictionary, db: Content = null) -> String:
	if item.is_empty():
		return "遗物栏\n拾取遗物后永久生效，无数量上限且不可卸除。"
	return _payload_to_plain_text(build_passive_payload(item, db))


static func weapon_tooltip(weapon: Dictionary, db: Content = null, bonus_forge_lvl := 0, bonus_slots := 0) -> String:
	if weapon.is_empty():
		return "未装备武器载匣"
	return _payload_to_plain_text(build_weapon_payload(weapon, db, bonus_forge_lvl, bonus_slots))


static func category_badge(kind: String, item: Dictionary) -> Control:
	if kind == "weapon":
		var atype := str(item.get("apparatus_type", ""))
		var ad: Dictionary = APPARATUS_INFO.get(atype, {})
		var aname := str(ad.get("name", "载匣"))
		var col := Color(str(ad.get("color", "ffd369")))
		return Kit.badge("【%s】" % aname, col)
	if kind == "link":
		var sk := str(item.get("spell_kind", "modifier"))
		var sd: Dictionary = SPELL_KIND_INFO.get(sk, {"name": "术式", "color": "9cc4ff"})
		return Kit.badge("【%s】" % str(sd.get("name", "术式")), Color(str(sd.get("color", "9cc4ff"))))
	if kind == "passive":
		return Kit.badge("【遗物】", Color("d475ff"))
	return Kit.badge("【补给】", Color("68cc7d"))
