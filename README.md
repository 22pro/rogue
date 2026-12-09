# 深廊调查

像素风克苏鲁策略肉鸽的第一版灰盒。调查员带着一把主武器，战前把连携按从左到右挂上，确认后战斗自动结算。赢了先选一件连携，再选一件被动，然后进下一关。只做第一层前 5 关，第 5 关是精英。没有理智，也没有污染；V1 不做邻接网格。

暂定名「深廊调查」。数值与词表对照 `ENGINE_LOCK.md`（2026-12-08），结算顺序与已锁基础数值不可改。

## 用 Godot 打开

1. 安装 Godot 4.7（本仓库按 4.7.2 写过）。不要用 Godot 3。
2. 打开 Godot，选「导入」，指向本目录的 `project.godot`。
3. 等字体和图片导入完，按 F5 或点播放。窗口是 1280×720。

中文界面用仓库里的文泉驿微米黑（`assets/fonts/`，Apache-2.0）。

## 这一版怎么玩

从房子醒来：

- **仓库**：三把初级武器里选一把（旧左轮、折叠刀、手电棍），开局默认旧左轮（`weapon_revolver_old`）。布置、战斗和战后奖励使用战斗房底图 `room_battle_01`，房子和结算使用走廊占位底图 `corridor_960x540`。
- **诡异祭坛**：消耗 1 残屑，随机抽 1 个普通连携和 1 个普通被动。可以再花 1 残屑刷新。
- **购置**：3 残屑买一次「生命上限 +10」或「伤害 +1」，各只能买一次。
- **出发**：进入第 1 关。

每一关：

1. **布置**。连携最多装 4 件，从左到右；被动最多装 6 件；持有上限各 8 件，没装上的不生效。仅战前可改链路。
2. **确认布置**。之后自动结算，不能操作。
3. **结算中**。看双方生命、护甲和文字记录，可点击跳过。
4. 赢了显示「残屑 +N」，然后 **连携三选一**，再 **被动三选一**，各强制 **选取** 1 件。
5. **下一关**。打完第 5 关精英会看到「这一层走完了」，倒下或超时则是「调查中断」，回到房子。

## 残屑与三选一规则

- **残屑规则（锁字段 `meta_scrap`）**：
  - 开局初始 **2** 残屑。
  - 第 1–4 关（普通关）胜利各 **+1** 残屑。
  - 第 5 关（精英关）胜利 **+3** 残屑。
  - 战败或 60 秒超时 **+0** 残屑。
  - 回到房子时**残屑保留**，可用于诡异祭坛（抽 1 次 1 残屑，刷新 1 残屑）与购置（各 3 残屑）；局内拿到的连携和被动不带出走廊。
- **三选一规则**：
  - 战后固定依次进入「连携三选一」与「被动三选一」，每次强制选取 1 件。
  - **同屏三张不重复**：单次三选一展示的三张牌 `id` 互不相同。
  - **跨场可重复**：不同关卡之间允许再次抽到同一 `id`（可持有重复件）。

关卡：

| 关 | 房间 | 敌人 | 胜利残屑 | 精灵图 |
| --- | --- | --- | --- | --- |
| 1 | 发霉客房 | 发霉客房杂兵 | +1 | `enemy_basic_01` |
| 2 | 没灯的甬道 | 甬道杂兵 | +1 | `enemy_basic_02` |
| 3 | 潮气储藏间 | 储藏间异形 | +1 | `enemy_basic_01` |
| 4 | 礼拜堂侧廊 | 侧廊异变 | +1 | `enemy_basic_02` |
| 5 | 走廊尽头 | 戴白手套的侍者（精英） | +3 | `elite_white_glove_waiter_bright` |

旧的 `elite_white_glove_waiter.png` 留在目录里，运行时不用它。

## 结算（不要改顺序）

每次开火：

1. 按主武器新建一份射击。
2. 连携从左到右收上来，**先把加法全部做完，再把乘法连乘**。
3. 然后才套被动，被动也是先加后乘。
4. 连射最多 3 发，每一发单独掷暴击，暴击伤害 ×2。暴击率最高 0.75。
5. 伤害先扣护甲，再扣生命。
6. 攻击间隔最低 0.35 秒。
7. 同一时刻玩家先动。
8. 满 60 秒还没分出胜负，算玩家失败。

三条合成（仅此三条）：

- 闪光 + 盐：命中让对方的下次行动推迟 0.2 秒。手电棍自带闪光。
- 铜管 + 受潮雷管：持续伤害再延长 1 秒。
- 瓶 + 盐：这一击伤害 +2，算在加法里。

## 资源与图标清单

### 已接图标清单（27 件都有图 + 角色/敌人/底图）

15 张已绑定图标路径均已锁定，不得修改：

| 类别 | `id` | 中文名 | 文件路径 |
| --- | --- | --- | --- |
| 武器 | `weapon_revolver_old` | 旧左轮 | `assets/icons/weapon_old_revolver.png` |
| 武器 | `weapon_folding_knife` | 折叠刀 | `assets/icons/weapon_folding_knife.png` |
| 武器 | `weapon_flashlight_baton` | 手电棍 | `assets/icons/weapon_flashlight_baton.png` |
| 连携 | `link_brass_mag` | 黄铜弹匣 | `assets/icons/link_brass_magazine.png` |
| 连携 | `link_black_tape` | 黑胶布卷 | `assets/icons/link_black_tape_roll.png` |
| 连携 | `link_copper_pipe` | 一截铜管 | `assets/icons/link_copper_pipe.png` |
| 连携 | `link_damp_detonator` | 受潮雷管 | `assets/icons/link_damp_detonator.png` |
| 连携 | `link_cracked_lens` | 裂口镜片 | `assets/icons/link_cracked_lens.png` |
| 连携 | `link_salt_packet` | 粗盐纸包 | `assets/icons/link_coarse_salt_packet.png` |
| 被动 | `pas_stopped_watch` | 停走的怀表 | `assets/icons/passive_stopped_pocket_watch.png` |
| 被动 | `pas_missing_notes` | 缺页笔记 | `assets/icons/passive_torn_notebook.png` |
| 被动 | `pas_silver_ring` | 磨光银戒 | `assets/icons/passive_polished_silver_ring.png` |
| 被动 | `pas_damp_matches` | 受潮火柴 | `assets/icons/passive_damp_matches.png` |
| 被动 | `pas_faded_photo` | 褪色合影 | `assets/icons/passive_faded_group_photo.png` |
| 被动 | `pas_one_earpiece` | 单边听筒 | `assets/icons/passive_one_sided_earpiece.png` |

后来补接的 12 件（路径同样按现有文件，不要改名）：

| 类别 | `id` | 中文名 | 文件路径 |
| --- | --- | --- | --- |
| 连携 | `link_chapel_clasp` | 教堂铜扣 | `assets/icons/link_church_copper_button.png`（兼容 `church_copper_button.png`） |
| 连携 | `link_formula_scrap` | 公式纸条 | `assets/icons/link_formula_scrap.png` |
| 连携 | `link_empty_vial` | 空药瓶 | `assets/icons/link_empty_vial.png` |
| 连携 | `link_fishhooks` | 鱼钩串 | `assets/icons/link_fishhooks.png` |
| 连携 | `link_silver_spoon` | 银质小勺 | `assets/icons/link_silver_spoon.png` |
| 连携 | `link_burnt_page` | 残页 | `assets/icons/link_burnt_page.png` |
| 被动 | `pas_library_card` | 过期借书证 | `assets/icons/passive_expired_library_card.png` |
| 被动 | `pas_cracked_glasses` | 裂开眼镜 | `assets/icons/passive_cracked_glasses.png` |
| 被动 | `pas_dry_ink` | 干墨水瓶 | `assets/icons/passive_dry_ink_bottle.png` |
| 被动 | `pas_molar` | 一枚臼齿 | `assets/icons/passive_molar.png` |
| 被动 | `pas_cold_amulet` | 冷护身符 | `assets/icons/passive_cold_amulet.png` |
| 被动 | `pas_salt_crystal` | 盐结晶瓶 | `assets/icons/passive_salt_crystal_vial.png` |

其余已接美术资源：`assets/sprites/investigator_idle.png`、`assets/sprites/enemy_basic_01.png`、`assets/sprites/enemy_basic_02.png`、`assets/sprites/elite_white_glove_waiter_bright.png`、`assets/backgrounds/room_battle_01.png`、`assets/backgrounds/corridor_960x540.png`。

补充接线就绪：**教堂铜扣（`link_chapel_clasp`，稀有）**已在 `data/links.json`、`scripts/content.gd` 与 `scripts/ui/ui_kit.gd` 完成接线，支持 `assets/icons/link_church_copper_button.png`（优先）和 `assets/icons/church_copper_button.png`（兼容）。当前 `assets/icons/` 已检测到该两张交付文件，运行时按约定优先加载 `link_church_copper_button.png`；若后续删图/缺图仍自动回退统一带框色块，不会崩溃。

**连携色块已齐**；过期借书证也已用 `passive_expired_library_card.png` 接线。缺图时仍回退色块。

### 色块图标接入

连携与被动色块图标已全部接入（含 `pas_salt_crystal` → `passive_salt_crystal_vial.png`）。缺图兜底仍保留：有 `icon` 字段时优先真图，否则显示统一带框色块。

#### 教堂铜扣（`link_chapel_clasp`）一键接入 / 替换方式

出图专员交付或更新 32×32 透明底 PNG 时，直接放入或覆盖至 `assets/icons/`，**无需改任何代码或 JSON**：
- 首选文件名：`assets/icons/link_church_copper_button.png`
- 兼容文件名：`assets/icons/church_copper_button.png`
- 放入或覆盖后直接打开 Godot 或跑冒烟测试，`Content` 与 `ui_kit.gd` 会按上述优先级自动加载（支持 `.import` 资源及未导入裸 PNG 缓冲加载）；即使只保留其中任意一个文件名或暂时删图，也不会报错或崩溃。

## 数据在哪

| 文件 | 内容 |
| --- | --- |
| `data/weapons.json` | 三把初级武器 |
| `data/links.json` | 12 件连携（含 `link_chapel_clasp` 图标接线配置） |
| `data/passives.json` | 12 件被动 |
| `data/enemies.json` | 5 个敌人 |
| `data/rooms.json` | 5 关、残屑、用哪张图 |
| `data/fusions.json` | 3 条合成 |
| `data/balance.json` | 上限、权重、祭坛和购置 |

品质权重按口径表：第 1 关 80/20/0，第 2 关 70/28/2，第 3 关 60/32/8，第 4 关 50/35/15，第 5 关 40/40/20（普通 / 稀有 / 史诗）。过期借书证会从普通里挪 5 点给稀有。

## 这一版没做

- 邻接网格、二选一岔路、休息、商店、第二层、外神。
- 理智和污染。
- 正式平衡。手感若偏了，优先改敌人生命，不要改上面的结算顺序。

## 如何冒烟

### 1. 无头冒烟测试（推荐，改完数据/脚本必跑）

装好 Godot 4.7 之后，在项目根目录执行：

```bash
godot --headless --path . -s res://scripts/smoke_test.gd
```

通过时最后一行打印 `SMOKE PASS`，退出码为 `0`。它会自动校验：
- JSON 完整性、5 关配置、权重表、默认武器与残屑数值（开局 2、普关 +1、精英 +3）；
- 武器、连携、被动的图标与底图加载，`link_chapel_clasp` 候选图标路径解析与色块控件生成；
- 先加后乘、护甲、同刻顺序、60 秒超时、3 条合成；
- 三选一同屏不重复与跨场可重复、五关完整流程。

### 2. Godot 4.7 编辑器手工冒烟

1. 启动项目进入「深廊调查」（房子），核对开局「残屑 2」、仓库 3 把武器、诡异祭坛（1 残屑抽卡 / 刷新）和购置（3 残屑）。
2. 点「出发」进入第 1 关「布置」：核对链路 4 槽位、左移/右移/卸下禁用与选中边框、连携与被动缺图色块统一显示，点击「确认布置」。
3. 进入「结算中」自动战斗（可「跳过」），胜利后依次核对「残屑 +1」「连携三选一」「被动三选一」「下一关」。
4. 接入教堂铜扣 PNG（`assets/icons/link_church_copper_button.png` 或 `church_copper_button.png`）后，重新打开编辑器确认导入无报错，再跑一次 `smoke_test.gd` 确认 `SMOKE PASS`。

## 导出包

云端已用 Godot 4.7.2 导出：

- Windows：`build/windows/shenlang.exe`
- macOS：`build/macos/shenlang.zip`（里面是 `深廊调查.app`）

macOS 预设需要打开 `textures/vram_compression/import_etc2_astc`，已经写进 `project.godot`。
