#!/usr/bin/env python3
"""Generate human-readable Markdown catalogs in docs/ directly from data/*.json."""

from __future__ import annotations

import json
import re
from pathlib import Path
from typing import Any


ROOT = Path(__file__).resolve().parent.parent
DATA_DIR = ROOT / "data"
DOCS_DIR = ROOT / "docs"

RARITY_ORDER = ["white", "green", "blue", "purple", "orange", "red"]
RARITY_LABELS = {
    "white": "白·常物",
    "green": "绿·异物",
    "blue": "蓝·秘物",
    "purple": "紫·诡器",
    "orange": "橙·禁忌",
    "red": "红·不可名状",
}

APPARATUS_ORDER = [
    "revolver",
    "gramophone",
    "specimen_box",
]
APPARATUS_LABELS = {
    "revolver": "左轮转轮（Revolver）",
    "gramophone": "铜管留声机（Gramophone）",
    "specimen_box": "活体标本箱（Specimen Box）",
}

SPELL_KIND_ORDER = ["projectile", "summon", "modifier", "trigger"]
SPELL_KIND_LABELS = {
    "projectile": "投射类（Projectile）",
    "summon": "召唤类（Summon）",
    "modifier": "修饰类（Modifier）",
    "trigger": "触发类（Trigger）",
}

STYLE_LABELS = {
    "bullet": "弹丸",
    "orb": "法球",
    "laser": "射线激光",
    "lance": "穿刺枪矛",
    "heavy": "重炮弹",
    "blade": "飞刃",
    "sigil": "符印弹",
    "nova": "爆环",
    "black_hole": "黑洞",
    "ground_spike": "地底突刺",
    "kamikaze": "自爆冲锋",
    "melee_bite": "近战噬咬",
    "laser_eye": "凝视射线",
}

TRIGGER_LABELS = {
    "trigger_on_hit": "命中触发右侧",
    "trigger_on_end": "消散触发右侧",
    "trigger_on_timer": "定时脉动触发右侧",
    "trigger_on_crit": "暴击触发右侧",
    "trigger_on_kill": "击杀触发右侧",
    "trigger_on_dash": "翻滚触发右侧",
    "trigger_on_hurt": "受击触发右侧",
    "trigger_fanatic_echo": "暴击/击杀复读左侧整链",
    "trigger_auto_light_pulse": "敌入光区自动释放右侧并续光",
}


def load_json(name: str) -> dict[str, Any]:
    path = DATA_DIR / name
    return json.loads(path.read_text(encoding="utf-8"))


def read_project_version() -> str:
    godot_path = ROOT / "project.godot"
    if not godot_path.exists():
        return "0.2.0"
    text = godot_path.read_text(encoding="utf-8", errors="ignore")
    m = re.search(r'config/version="([^"]+)"', text)
    return m.group(1) if m else "0.2.0"


def md_cell(val: Any) -> str:
    s = "" if val is None else str(val)
    s = s.replace("\r\n", "\n").replace("\r", "\n").replace("\n", "<br>")
    return s.replace("|", "\\|").strip()


def rarity_rank(r: str) -> int:
    try:
        return RARITY_ORDER.index(r)
    except ValueError:
        return 99


def rarity_label(r: str) -> str:
    return RARITY_LABELS.get(r, r or "-")


def fmt_num(val: Any) -> str:
    if isinstance(val, bool):
        return "是" if val else "否"
    if isinstance(val, int):
        return str(val)
    if isinstance(val, float):
        if abs(val - round(val)) < 1e-6:
            return str(int(round(val)))
        return f"{val:.2f}".rstrip("0").rstrip(".")
    return str(val)


def format_effects_summary(effects: list[dict[str, Any]]) -> str:
    if not effects:
        return "-"
    parts: list[str] = []
    for ef in effects:
        t = str(ef.get("type", ""))
        keys = [f"{k}={fmt_num(v)}" for k, v in ef.items() if k != "type"]
        parts.append(f"`{t}`({', '.join(keys)})" if keys else f"`{t}`")
    return "；".join(parts)


def format_action_spec(item: dict[str, Any]) -> str:
    sk = str(item.get("spell_kind", ""))
    sp = item.get("action_spec", {}) or {}
    if not sp:
        return "-"
    parts: list[str] = []
    handled: set[str] = {"color", "name", "summon_id"}

    style = str(sp.get("style", ""))
    if style:
        parts.append(f"形态:{STYLE_LABELS.get(style, style)}")
    handled.add("style")

    satk = str(sp.get("summon_attack", sp.get("attack_style", "")))
    if satk:
        parts.append(f"造物攻击:{STYLE_LABELS.get(satk, satk)}")
    handled.update({"summon_attack", "attack_style"})

    ai_role = str(sp.get("ai_role", ""))
    if ai_role:
        parts.append(f"AI定位:{ai_role}")
    handled.add("ai_role")

    trig = str(sp.get("trigger_kind", ""))
    if trig:
        parts.append(f"触发:{TRIGGER_LABELS.get(trig, trig)}")
    handled.add("trigger_kind")

    if sk in ("projectile", "summon"):
        dmg = float(sp.get("damage", 0))
        if dmg > 0:
            parts.append(
                f"伤:{fmt_num(dmg)} (2★:{fmt_num(round(dmg * 1.65, 1))} / 3★:{fmt_num(round(dmg * 2.60, 1))})"
            )
        handled.add("damage")
    else:
        if "damage" in sp and float(sp["damage"] or 0) > 0:
            parts.append(f"附伤:{fmt_num(sp['damage'])}")
        handled.add("damage")
        if "dmg_mul" in sp and float(sp["dmg_mul"]) != 1.0:
            parts.append(f"伤×{fmt_num(sp['dmg_mul'])}")
        handled.add("dmg_mul")
    if "dmg_mul" not in handled:
        if "dmg_mul" in sp and float(sp["dmg_mul"]) != 1.0:
            parts.append(f"伤×{fmt_num(sp['dmg_mul'])}")
        handled.add("dmg_mul")

    key_labels = [
        ("speed", "速"),
        ("range", "射程"),
        ("radius", "半径"),
        ("aoe", "爆径"),
        ("extra_aoe", "附加爆径"),
        ("hp", "造物血"),
        ("armor", "护甲"),
        ("max_cap", "上限"),
        ("attack_interval", "攻间"),
        ("life", "存续"),
        ("duration", "持续秒"),
        ("spawn_batch", "单次孵"),
        ("multicast", "并发+"),
        ("burst_repeat", "连发"),
        ("spread_deg", "散角°"),
        ("spread_mul", "散角×"),
        ("interval_mul", "冷却×"),
        ("speed_mul", "弹速×"),
        ("range_mul", "射程×"),
        ("size_mul", "体型×"),
        ("aoe_mul", "爆径×"),
        ("pierce", "穿透+"),
        ("pierce_dmg_mul", "穿透伤×"),
        ("bounce", "弹射+"),
        ("bounce_dmg_mul", "弹射伤×"),
        ("homing", "追踪"),
        ("split_on_hit", "命中裂"),
        ("split_on_end", "终末裂"),
        ("split_next", "下格裂变+"),
        ("amplify_next", "增幅下格×"),
        ("charge_next", "蓄能下格"),
        ("chain_lightning", "连雷"),
        ("dot_dps", "持续DPS"),
        ("burn_dps", "灼烧"),
        ("poison_dps", "毒雾DPS"),
        ("poison_pool", "毒池"),
        ("lifesteal", "吸血"),
        ("hp_cost", "耗血"),
        ("shred", "破甲"),
        ("slow", "减速"),
        ("exposed_slow", "曝露减速"),
        ("freeze_dur", "冻结秒"),
        ("knockback", "击退"),
        ("corrupt", "腐化"),
        ("execute_ratio", "处决阈"),
        ("coins_on_kill", "击杀掉币"),
        ("crit_chance", "暴击"),
        ("crit_bonus", "暴击+"),
        ("crit_mult_add", "暴伤+"),
        ("crit_mult_bonus", "暴伤+"),
        ("aberration_mul", "畸变×"),
        ("aberration_scale", "畸变增伤系数"),
        ("vent_aberration", "泄畸变"),
        ("vent_on_kill", "击杀泄畸变"),
        ("vs_exposed_mul", "对曝露伤×"),
        ("pull_radius", "牵引径"),
        ("pull_strength", "牵引力"),
        ("light_radius", "照明径"),
        ("anchor_range", "锚定径"),
        ("timer_sec", "脉动秒"),
        ("every_n", "每N发"),
        ("every", "每N发"),
        ("kill_burst", "斩裂"),
        ("slot_mana_refund", "返畸变"),
        ("origin_hijack", "原点劫持"),
        ("host_dmg_ratio", "宿体倍率"),
        ("sky_drop_mul", "天罚倍率"),
        ("discharge_step", "倾泻步长%"),
        ("discharge_max_extra", "倾泻上限波"),
        ("discharge_light_radius", "倾泻光径"),
        ("overload_step", "超载步长%"),
        ("overload_size_per_step", "超载增体"),
        ("frenzy_stack_dmg", "狂暴层伤+"),
        ("frenzy_max_stacks", "狂暴叠层上限"),
        ("frenzy_stack_aoe", "狂暴层爆径"),
        ("mirror_dmg_ratio", "镜像倍率"),
        ("mirror_trail_dur", "镜迹时长"),
        ("pulse_interval", "脉灯间隔"),
        ("pulse_dmg_ratio", "脉动伤率"),
        ("refresh_light_sec", "续光秒"),
        ("override_dmg_ratio", "改写伤率"),
        ("converge_mul", "聚合乘区"),
        ("converge_max_absorb", "聚合上限"),
        ("converge_speed_cap", "聚合速限"),
        ("orbit_radius", "公转半径"),
        ("orbit_duration", "公转时长"),
        ("orbit_mode", "公转模式"),
        ("echo_dmg_mul", "回响伤×"),
        ("echo_aberration_mul", "回响畸变×"),
        ("echo_cd", "回响冷却"),
        ("tether_dps", "脐带DPS"),
        ("scale_left_dmg_pct", "左侧每格伤+"),
    ]
    for k, label in key_labels:
        handled.add(k)
        if k in sp and sp[k] not in (None, "", 0, 0.0, False):
            entry = f"{label}:{fmt_num(sp[k])}"
            if entry not in parts:
                parts.append(entry)

    bool_flags = [
        ("orbit", "公转"),
        ("boomerang", "回旋"),
        ("black_hole", "黑洞"),
        ("glow", "发光"),
        ("is_laser", "射线"),
        ("ring_360", "360°环射"),
        ("teleport_strike", "瞬移打击"),
        ("back_shot", "背射"),
        ("bridge_mirror", "桥接折镜"),
        ("flying", "飞行单位"),
        ("mimic_adj", "拟态邻格"),
        ("echo_prev", "复读上格"),
        ("umbilical_tether", "血脉脐带"),
        ("override_summon_attack", "改写造物普攻"),
        ("broad_scope", "跨修饰触发"),
        ("ignore_walls", "穿墙"),
        ("sanity_discharge", "理智倾泻"),
        ("aberration_overload", "畸变超载"),
        ("blood_frenzy_aura", "以血养狂"),
        ("rear_mirror", "背向镜像"),
        ("gravity_converge", "引力聚合"),
        ("tether_resplit", "穿脐带再裂"),
        ("last_slot_only", "仅末槽生效"),
    ]
    for k, label in bool_flags:
        handled.add(k)
        if bool(sp.get(k, False)):
            parts.append(label)

    # 兜底遍历任何新增但未显式映射的键，避免静默遗漏
    for k, val in sp.items():
        if k in handled or val in (None, "", 0, 0.0, False):
            continue
        if isinstance(val, bool):
            parts.append(k)
        else:
            parts.append(f"{k}:{fmt_num(val)}")

    return " · ".join(parts) if parts else "-"


def format_enemy_scripts(scripts: list[dict[str, Any]]) -> str:
    if not scripts:
        return "-"
    parts: list[str] = []
    for sc in scripts:
        act = str(sc.get("action", ""))
        args = [f"{k}={fmt_num(v)}" for k, v in sc.items() if k != "action"]
        parts.append(f"`{act}`({', '.join(args)})" if args else f"`{act}`")
    return "；".join(parts)


def _join_lines(raw_lines: Any, fallback_text: Any) -> str:
    if isinstance(raw_lines, list) and raw_lines:
        return "<br>".join(md_cell(x) for x in raw_lines if str(x).strip())
    return md_cell(fallback_text)


def _build_weapons_sections(
    weapons: list[dict[str, Any]],
    links_by_id: dict[str, str],
    heading_prefix: str = "##",
) -> list[str]:
    lines: list[str] = []
    for app in APPARATUS_ORDER:
        sub = [w for w in weapons if w.get("apparatus_type") == app]
        sub.sort(key=lambda x: (rarity_rank(str(x.get("rarity", ""))), int(x.get("link_slots", 0)), str(x.get("id", ""))))
        lines.append(f"{heading_prefix} {APPARATUS_LABELS[app]}（{len(sub)} 把）")
        lines.append("")
        lines.append("| ID | 名称 | 品质 | 槽位 | 间隔 | 暴击 / 暴伤 | 弹+ / 召+ | 畸变/发 | 开局自带 | 分行特效词条 | 故事文案 |")
        lines.append("| :--- | :--- | :--- | :---: | :---: | :---: | :---: | :---: | :--- | :--- | :--- |")
        for w in sub:
            slots = f"{w.get('link_slots', 4)}槽"
            if bool(w.get("slot_locked", False)):
                slots += " [限槽]"
            crit = f"{fmt_num(round(float(w.get('crit_chance', 0)) * 100, 1))}% / {fmt_num(w.get('crit_multiplier', 2.0))}×"
            extra = f"+{w.get('extra_projectiles', 0)} / +{w.get('extra_summons', 0)}"
            starters = [links_by_id.get(sid, sid) for sid in (w.get("starter_spells", []) or [])]
            starter_txt = "、".join(starters) if starters else "-"
            trait = _join_lines(w.get("trait_lines"), w.get("trait_text", ""))
            row = [
                f"`{w.get('id', '')}`",
                md_cell(w.get("name", "")),
                rarity_label(str(w.get("rarity", ""))),
                slots,
                f"{fmt_num(w.get('attack_interval', 1.0))}s",
                crit,
                extra,
                fmt_num(w.get("aberration_per_cast", 0)),
                md_cell(starter_txt),
                trait,
                md_cell(w.get("flavor", "")),
            ]
            lines.append("| " + " | ".join(row) + " |")
        lines.append("")
    return lines


def _build_links_sections(links: list[dict[str, Any]], heading_prefix: str = "##") -> list[str]:
    lines: list[str] = []
    for sk in SPELL_KIND_ORDER:
        sub = [x for x in links if x.get("spell_kind") == sk]
        sub.sort(key=lambda x: (rarity_rank(str(x.get("rarity", ""))), str(x.get("id", ""))))
        lines.append(f"{heading_prefix} {SPELL_KIND_LABELS[sk]}（{len(sub)} 个）")
        lines.append("")
        lines.append("| ID | 名称 | 品质 | 实际生效参数（含 2★/3★ 伤害参考） | 分行特效文案 | 故事文案 |")
        lines.append("| :--- | :--- | :--- | :--- | :--- | :--- |")
        for x in sub:
            txt = _join_lines(x.get("effect_lines"), x.get("effect_text", "") or x.get("action_text", ""))
            row = [
                f"`{x.get('id', '')}`",
                md_cell(x.get("name", "")),
                rarity_label(str(x.get("rarity", ""))),
                md_cell(format_action_spec(x)),
                txt,
                md_cell(x.get("flavor", "")),
            ]
            lines.append("| " + " | ".join(row) + " |")
        lines.append("")
    return lines


def _build_passives_sections(passives: list[dict[str, Any]], heading_prefix: str = "##") -> list[str]:
    lines: list[str] = []
    for r in RARITY_ORDER:
        sub = [p for p in passives if p.get("rarity") == r]
        if not sub:
            continue
        sub.sort(key=lambda x: str(x.get("id", "")))
        lines.append(f"{heading_prefix} {rarity_label(r)}（{len(sub)} 件）")
        lines.append("")
        lines.append("| ID | 名称 | 流派倾向 | 底层词条（effects） | 分行特效文案 | 故事文案 |")
        lines.append("| :--- | :--- | :--- | :--- | :--- | :--- |")
        for p in sub:
            archs = "、".join(p.get("archetypes", []) or []) or "-"
            desc = _join_lines(p.get("effect_lines"), p.get("effect_text", "") or p.get("action_text", ""))
            row = [
                f"`{p.get('id', '')}`",
                md_cell(p.get("name", "")),
                md_cell(archs),
                md_cell(format_effects_summary(p.get("effects", []) or [])),
                desc,
                md_cell(p.get("flavor", "")),
            ]
            lines.append("| " + " | ".join(row) + " |")
        lines.append("")
    return lines


def write_weapons_doc(weapons: list[dict[str, Any]], links_by_id: dict[str, str], version: str) -> None:
    lines = [
        f"# 武器载匣台账（v{version}）",
        "",
        "> 由 `tools/generate_catalog.py` 从 `data/weapons.json` 自动生成。v0.2.0 起所有载匣 `base_damage = 0`，伤害完全来源于所装配术式；禁忌限槽（`slot_locked`）仅存在于橙/红特殊载匣。",
        "",
        f"总计：**{len(weapons)} 把**",
        "",
        *_build_weapons_sections(weapons, links_by_id, "##"),
    ]
    (DOCS_DIR / "武器载匣台账.md").write_text("\n".join(lines), encoding="utf-8")


def write_links_doc(links: list[dict[str, Any]], version: str) -> None:
    lines = [
        f"# 槽内术式台账（v{version}）",
        "",
        "> 由 `tools/generate_catalog.py` 从 `data/links.json` 自动生成。展示 `action_spec` 实际编译生效参数与局内提示文案；**随身同名同星×3自动升星 & 血肉熔炉定向献祭**对投射/召唤伤害倍率为 `1★(1.00×) → 2★+(1.65×) → 3★++(2.60×)`。",
        "",
        f"总计：**{len(links)} 个**",
        "",
        *_build_links_sections(links, "##"),
    ]
    (DOCS_DIR / "槽内术式台账.md").write_text("\n".join(lines), encoding="utf-8")


def write_passives_doc(passives: list[dict[str, Any]], version: str) -> None:
    lines = [
        f"# 常驻遗物台账（v{version}）",
        "",
        "> 由 `tools/generate_catalog.py` 从 `data/passives.json` 自动生成。v0.2.0 起遗物拾取即永久生效，无数量上限限制，不可卸除。",
        "",
        f"总计：**{len(passives)} 件**",
        "",
        *_build_passives_sections(passives, "##"),
    ]
    (DOCS_DIR / "常驻遗物台账.md").write_text("\n".join(lines), encoding="utf-8")


def write_combined_catalog_doc(
    weapons: list[dict[str, Any]],
    links: list[dict[str, Any]],
    passives: list[dict[str, Any]],
    links_by_id: dict[str, str],
    version: str,
) -> None:
    lines = [
        f"# 深廊调查 · 全量武器 / 术式 / 遗物台账（v{version}）",
        "",
        f"> 由 `tools/generate_catalog.py` 从 `data/*.json` 自动生成的单文件合集：共 **{len(weapons)} 把武器载匣 + {len(links)} 个槽内术式 + {len(passives)} 件常驻遗物**（合计 **{len(weapons) + len(links) + len(passives)} 项**）。可直接在纯文本编辑器中查阅或加批注发回修改。",
        "",
        "## 目录导航",
        "",
        f"- [一、武器载匣（{len(weapons)}把）](#一武器载匣{len(weapons)}把)",
        f"- [二、槽内术式（{len(links)}个）](#二槽内术式{len(links)}个)",
        f"- [三、常驻遗物（{len(passives)}件）](#三常驻遗物{len(passives)}件)",
        "",
        f"## 一、武器载匣（{len(weapons)}把）",
        "",
        "> 所有载匣 `base_damage = 0`，伤害完全来自所装配术式；`[限槽]` 仅出现在橙/红特殊禁忌载匣。",
        "",
        *_build_weapons_sections(weapons, links_by_id, "###"),
        f"## 二、槽内术式（{len(links)}个）",
        "",
        "> 投射/召唤升星伤害倍率为 `1★(1.00×) → 2★+(1.65×) → 3★++(2.60×)`；参数列展示 `action_spec` 实际编译生效字段。",
        "",
        *_build_links_sections(links, "###"),
        f"## 三、常驻遗物（{len(passives)}件）",
        "",
        "> 拾取即永久激活，无数量上限限制，不可卸除。",
        "",
        *_build_passives_sections(passives, "###"),
    ]
    (DOCS_DIR / "深廊调查-全量武器术式遗物台账.md").write_text("\n".join(lines), encoding="utf-8")


def write_enemies_fusions_doc(
    enemies: list[dict[str, Any]],
    fusions: list[dict[str, Any]],
    links_by_id: dict[str, str],
    version: str,
) -> None:
    def enemy_bucket(e: dict[str, Any]) -> str:
        eid = str(e.get("id", ""))
        tags = e.get("tags", []) or []
        if "outer_god" in tags or eid.startswith("outer_god_"):
            return "outer_god"
        if "boss" in tags or eid.startswith("boss_"):
            return "boss"
        if bool(e.get("is_aberration", False)) or "aberration" in tags or eid.startswith("ab_"):
            return "aberration"
        if "elite" in tags or eid.startswith("elite_"):
            return "elite"
        return "normal"

    buckets = [
        ("normal", "普通走廊怪物"),
        ("elite", "精英守卫"),
        ("aberration", "同形异形体（高畸变异化 / 特殊掉落）"),
        ("boss", "各层层末 Boss"),
        ("outer_god", "终局外神（第 4 幕）"),
    ]
    lines = [
        f"# 敌人与仪式台账（v{version}）",
        "",
        f"> 由 `tools/generate_catalog.py` 从 `data/enemies.json` 与 `data/fusions.json` 自动生成。当前共收录 **{len(enemies)} 名敌人**、**{len(fusions)} 种仪式标签共鸣**。",
        "",
    ]
    for bkey, btitle in buckets:
        sub = [e for e in enemies if enemy_bucket(e) == bkey]
        lines.append(f"## {btitle}（{len(sub)} 名）")
        lines.append("")
        lines.append("| ID | 名称 | 层数 | 动作血量 | 护甲 | 移速 | 接触 / 弹伤 | AI 模式 | 机制与脚本说明 |")
        lines.append("| :--- | :--- | :---: | :---: | :---: | :---: | :---: | :--- | :--- |")
        for e in sub:
            fl = str(e.get("floor", "-"))
            ai_p = str(e.get("ai_pattern", ""))
            sec_p = str(e.get("secondary_pattern", ""))
            ai_txt = f"{ai_p} / {sec_p}" if sec_p else (ai_p or "-")
            dmg_txt = f"{fmt_num(e.get('contact_damage', 0))} / {fmt_num(e.get('bullet_damage', 0))}"
            mech = str(e.get("special_text", ""))
            sc_txt = format_enemy_scripts(e.get("scripts", []) or [])
            if sc_txt != "-":
                mech = f"{mech}<br>脚本：{sc_txt}"
            row = [
                f"`{e.get('id', '')}`",
                md_cell(e.get("name", "")),
                fl,
                fmt_num(e.get("action_hp", e.get("hp", 0))),
                fmt_num(e.get("armor", 0)),
                fmt_num(e.get("move_speed", 0)),
                dmg_txt,
                md_cell(ai_txt),
                md_cell(mech),
            ]
            lines.append("| " + " | ".join(row) + " |")
        lines.append("")

    lines.append(f"## 仪式标签共鸣（{len(fusions)} 种）")
    lines.append("")
    lines.append("| ID | 共鸣名称 | 所需标签 | 底层效果 | 说明 |")
    lines.append("| :--- | :--- | :--- | :--- | :--- |")
    for f in fusions:
        tags = " + ".join(f"`{t}`" for t in (f.get("all_tags", []) or []))
        ef = f.get("effect", {}) or {}
        ef_txt = f"`{ef.get('type', '')}` ({', '.join(f'{k}={fmt_num(v)}' for k, v in ef.items() if k != 'type')})"
        row = [
            f"`{f.get('id', '')}`",
            md_cell(f.get("name", "")),
            tags,
            md_cell(ef_txt),
            md_cell(f.get("note", "")),
        ]
        lines.append("| " + " | ".join(row) + " |")
    lines.append("")
    (DOCS_DIR / "敌人与仪式台账.md").write_text("\n".join(lines), encoding="utf-8")


def write_docs_readme(
    weapons: list[dict[str, Any]],
    links: list[dict[str, Any]],
    passives: list[dict[str, Any]],
    enemies: list[dict[str, Any]],
    fusions: list[dict[str, Any]],
    balance: dict[str, Any],
    version: str,
) -> None:
    shop = balance.get("shop_prices", {})
    forge = balance.get("forge_reforge_prices", {})
    forge_max = balance.get("forge_max_reforges", 7)
    forge_sac_max = balance.get("forge_max_sacrifices", 2)
    lines = [
        f"# 深廊调查 · 游戏内容台账总览（v{version}）",
        "",
        "本目录由 `tools/generate_catalog.py` 直接从 `data/*.json` 自动生成，用来给你和我共同核对、讨论与调优道具数值和文案。",
        "",
        "## 收录统计",
        "",
        f"- 👉 **单文件完整合集（推荐直接查看/批注）**：[深廊调查-全量武器术式遗物台账.md](./深廊调查-全量武器术式遗物台账.md)（共 {len(weapons) + len(links) + len(passives)} 项）",
        "",
        "| 类别 | 数量 | 台账文件 | 数据源文件 |",
        "| :--- | :---: | :--- | :--- |",
        f"| 全量道具/术式/武器合集 | {len(weapons) + len(links) + len(passives)} | [深廊调查-全量武器术式遗物台账.md](./深廊调查-全量武器术式遗物台账.md) | `data/weapons.json` + `links.json` + `passives.json` |",
        f"| 武器载匣 | {len(weapons)} | [武器载匣台账.md](./武器载匣台账.md) | `data/weapons.json` |",
        f"| 槽内术式 | {len(links)} | [槽内术式台账.md](./槽内术式台账.md) | `data/links.json` |",
        f"| 常驻遗物 | {len(passives)} | [常驻遗物台账.md](./常驻遗物台账.md) | `data/passives.json` |",
        f"| 敌人 / Boss / 外神 | {len(enemies)} | [敌人与仪式台账.md](./敌人与仪式台账.md) | `data/enemies.json` |",
        f"| 仪式标签共鸣（v0.3 Phase 1 已移除） | {len(fusions)} | [敌人与仪式台账.md](./敌人与仪式台账.md) | `data/fusions.json` |",
        "",
        "## 6 阶品质与经济速查",
        "",
        "| 品质 | 中文名 | 商店基准价（术式/遗物） | 商店载匣价（×1.4） | 血肉熔炉重铸价（固定） |",
        "| :--- | :--- | :---: | :---: | :---: |",
    ]
    w_mul = float(shop.get("weapon_mul", 1.4))
    for r in RARITY_ORDER:
        p_base = int(shop.get(r, 0))
        p_wep = int(round(p_base * w_mul))
        p_fg = int(forge.get(r, 0))
        lines.append(f"| `{r}` | {RARITY_LABELS[r]} | {p_base} 币 | {p_wep} 币 | {p_fg} 币 |")
    lines += [
        "",
        f"- **升星与血肉熔炉上限**：任意途径集齐同名同星 ×3 自动随身升星；血肉熔炉提供定向献祭升星（每间最多 `{forge_sac_max}` 次）与固定铜币同阶重铸（每间最多 `{forge_max}` 次）。投射/召唤伤害倍率：`1★ 1.00× → 2★+ 1.65× → 3★++ 2.60×`。",
        f"- **商店刷新与补给**：刷新基础 `{shop.get('refresh_base', 20)}` 币（每次递增 `{shop.get('refresh_step', 12)}` 币）；战地补给 `{shop.get('potion', 28)}` 币。",
        "",
        "## 待修复 / 后续版本规划备注",
        "",
        "- **奇遇清除畸变类词条待替换（v0.3.2 已知留待下版）**：当前局内畸变值按房间重置、不跨房持久化，且同层不允许连续两间非战斗房，因此 [墙缝里的交易手 (`evt_wall_crack_hand`) 选项 B](../../data/events.json)「立即清除 20% 当前累积畸变值」与 [倒悬的铜钟 (`evt_inverted_bell`) 选项 A](../../data/events.json)「立即肃清全部畸变值」在常规流程中仅清理对局外尚未积攒的进战队列偏移（无跨房残留时等价空操作）。已登记留待下版本设计更契合单房制的新替代效果（如降低本层畸变增速或直接赐予护甲/主动泄压次数）。",
        "",
        "## 怎么配合使用这份台账",
        "",
        "1. **用普通文本编辑器 / Typora / VS Code / GitHub 网页直接查看或批注**：`.md` 就是纯文本表格，你可以直接在里面标修改意见（比如“某条伤害太高”、“某道具文案看不懂”）。",
        "2. **把改过的 `.md` 发给我或告诉我文件名/道具 ID**：我能直接看懂表格，按你的修改意见同步回 `data/*.json`，然后重跑测试。",
        "3. **从 JSON 反向刷新台账**：每次修改完 `data/*.json`，在项目根目录执行：",
        "   ```bash",
        "   python tools/generate_catalog.py",
        "   ```",
        "   即可无损同步最新数值到 `docs/`。",
        "",
    ]
    (DOCS_DIR / "README.md").write_text("\n".join(lines), encoding="utf-8")


def main() -> None:
    DOCS_DIR.mkdir(parents=True, exist_ok=True)
    version = read_project_version()
    weapons = load_json("weapons.json").get("items", [])
    links = load_json("links.json").get("items", [])
    passives = load_json("passives.json").get("items", [])
    enemies = load_json("enemies.json").get("items", [])
    fusions = load_json("fusions.json").get("items", [])
    balance = load_json("balance.json")

    links_by_id = {str(x.get("id", "")): str(x.get("name", "")) for x in links}

    write_docs_readme(weapons, links, passives, enemies, fusions, balance, version)
    write_weapons_doc(weapons, links_by_id, version)
    write_links_doc(links, version)
    write_passives_doc(passives, version)
    write_combined_catalog_doc(weapons, links, passives, links_by_id, version)
    write_enemies_fusions_doc(enemies, fusions, links_by_id, version)

    print(
        f"CATALOG GENERATED v{version}: weapons={len(weapons)}, links={len(links)}, "
        f"passives={len(passives)}, enemies={len(enemies)}, fusions={len(fusions)}"
    )


if __name__ == "__main__":
    main()
