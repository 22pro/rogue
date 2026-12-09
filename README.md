# 深廊调查

像素风克苏鲁策略肉鸽自走棋（Godot 4.7.2）。调查员携带主武器深入诡异的深廊旅店，战前以「魔法工艺 / Noita」式**从左到右有序连携链**装配武器（4–10 个槽位，含禁忌限槽特化武器），进入战斗后自动结算；结合 **16 大流派**、**6 阶品质（白→红）**、**16 种仪式标签合成**、**3 层 × 10 间长走廊 + 五种房型**与**第 4 幕 3 尊终局外神**，在 20–30 分钟单局节奏中完成调查或带回「残屑」进行局外成长。

中文界面使用文泉驿微米黑（`assets/fonts/wqy-microhei.ttc`，Apache-2.0）。

## 内容规模总览

- **16 大构筑流派**：速射（`rapid`）、散射（`salvo`）、暴击（`crit`）、斩杀（`execute`）、爆发（`burst`）、腐化（`dot`）、引爆（`detonate`）、控制（`control`）、护甲（`armor`）、反伤（`thorns`）、破甲（`shred`）、回响（`chain_echo`）、仪式（`ritual`）、血祭（`blood`）、贪婪（`greed`）、侵蚀（`corrupt`），高阶武器掉落会根据当前构筑智能加权。
- **32 把武器（4–10 槽）**：覆盖 6 阶稀有度与 16 大流派，其中包含 4 把 `slot_locked`「禁忌限槽」特化武器（锁定 4–5 槽但提供全局倍增或必定暴击等强力效果）以及 7–10 槽长链武器。
- **90 件连携秘物 & 75 件被动遗物**：白（常物）/ 绿（异物）/ 蓝（秘物）/ 紫（深渊）/ 橙（传说）/ 红（不可名状）6 阶道具池，支持增幅下一格、复读上一格、首末格条件、侵蚀叠层爆发、血契耗血、斩杀增伤与击杀赏金等机制。
- **16 种仪式标签合成**：`flash` / `salt` / `pipe` / `damp` / `vessel` / `silver` / `mirror` / `blood` / `ink` / `void` 标签凑齐即激活额外反应。
- **41 名敌人（20 种独立像素外形 + 16 个同形异形体 + 3 尊外神）**：全员携带主动/被动机制（零白板怪），并随机刷出带自愈、骨刺反伤、窃取护甲、相位减伤、分裂狂怒或侵蚀剥甲的异形体（击杀额外掉落残屑与旧铜币）。
- **周边系统**：旧屋三区（仓库/祭坛/永久购置，祭坛高阶不双出最高传说）、首次进入的新手教程序章「第零夜 · 潮廊初醒」、四页签克苏鲁异物图鉴、纯代码程序化复古音效与静音开关。

## 用 Godot 打开与本地游玩

1. 安装 **Godot 4.7.2**（标准版 / Console 版均可）。
2. 启动 Godot 管理器，选择「导入」，指向本目录 `project.godot`。
3. 导入完成后点击运行（F5），默认窗口分辨率 `1280×720`。

## 自动化验证与真机截图命令

在 Windows PowerShell 中执行（按你的 Godot 安装路径调整可执行文件位置）：

```powershell
# 1. 无头数据校验、战斗链路、UI 构建与音效/图鉴/序章冒烟测试
E:\Godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe --headless --path "E:\Godot\projects\deep-corridor" -s res://scripts/smoke_test.gd

# 2. 30 局第 1 层 + 20 局全 3 层/外神数值与耗时节奏压测
E:\Godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe --headless --path "E:\Godot\projects\deep-corridor" -s res://scripts/sim_pacing_test.gd

# 3. 真机窗口渲染截图（输出保存至 Godot user:// 目录）
E:\Godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe --path "E:\Godot\projects\deep-corridor" -- --shot prep10
```

可用 `-- --shot <mode>` 模式：`house`、`tutorial`、`codex`、`prep`、`prep10`、`battle`、`reward_weapon`。
