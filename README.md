# 深廊调查（Deep Corridor · v0.3.2）

克苏鲁 1920s 怪谈风格俯视角动作肉鸽构筑游戏（**Godot 4.7.2 · 清晰 2D 暗黑描边矢量风**）。玩家选择调查员出身并携带可切换的 **秘仪载匣（最多同时携带 5 把，按 1–5 / Q 实时快切）** 深入深廊旅店，以《魔法工艺 / Noita》式**从左到右有序传导链 + 正向乘算增幅 + 修饰变体编程**搭配投射、召唤、触发与修饰术式；结合 **黑雾遮罩挖洞照明与暗处减伤规则**、**5 档畸变值风险收益与 100% 肉身狂战**、**血肉熔炉升星 / 重铸**、**3 层 × 10 间走廊与七种房型（含高风险深廊奇遇）**及**第 4 幕 3 尊终局外神**，打造高自由度可重玩的肉鸽构筑体验。

中文界面使用文泉驿微米黑（`assets/fonts/wqy-microhei.ttc`，Apache-2.0）。

## 内容台账与数值查阅

所有道具与敌人的名称、品质、参数、文案均已整理为可直接文本阅读与批注的 Markdown 台账（由 `data/*.json` 自动生成）：

- **[台账总览与使用说明](docs/README.md)**
- **[武器载匣台账](docs/武器载匣台账.md)**（34 把：左轮 / 提灯 / 留声机 / 标本箱 / 棱镜盒，零基础攻击力底盘设计，含开局 2 把橙/红禁忌限槽）
- **[槽内术式台账](docs/槽内术式台账.md)**（73 个：投射 / 召唤 / 修饰 / 触发四大类，含 1★→2★+→3★++ 升星动态倍率与正向乘算）
- **[常驻遗物台账](docs/常驻遗物台账.md)**（52 件：拾取永久生效，无数量上限）
- **[敌人与仪式台账](docs/敌人与仪式台账.md)**（41 名公版克味敌人与外神 · 18 套清晰 2D 矢量轮廓模型）
- **调查员出身 & 深廊奇遇**：3 项初始出身特性（`data/origins.json`）+ 6 项高风险深廊奇遇事件（`data/events.json`）

每次修改 `data/*.json` 后，在项目根目录运行以下命令即可同步刷新 `docs/` 下的全部台账：

```bash
python tools/generate_catalog.py
```

## 核心玩法与版本亮点（v0.3.2）

- **清晰 2D 矢量描边与黑雾挖洞照明**：Linear + 4× MSAA 清晰渲染，GLSL 黑雾减法遮罩在光区内彻底透明并仅留 `#fff4d6` 暖白虚线边界；友方青蓝气泡毒池与敌方 `0.4s` 预警紫红毒圈彻底分离。
- **3 项调查员出身 + 6 个高风险奇遇房**：印斯茅斯退伍警探（擦弹+5% / 翻滚CD-10%）、密大民俗学者（光区+1.5s / 半径+15%）、阿卡姆逃院患者（高畸变召唤免除减寿惩罚）；走廊深度 3/5/8 概率遭遇可触发伏击战或高代价收益的奇遇事件。

- **5 大载匣底盘 · 34 把武器（4–10 槽）**：武器仅提供槽位、攻速、暴击、附加弹道/召唤与底盘特效，不设面板基础攻击力；除开局初始武器自带 1 枚低阶术式外，局内新获载匣默认空槽供自由拼装。
- **73 个魔法工艺向术式 · 全属性正向乘算**：修饰术式专注机制变体与触发器；槽位/全术式增幅采用「全属性正向乘算」公式，只放大正面收益与正面冷却缩减，绝不放大负面代价；支持战中/战后按 `Tab` 或直接在左侧随身载匣栏跨武器拖拽槽位。
- **四层着色悬浮窗**：顶部名称与星级 + 类型/槽位胶囊标签 + 绿/红/金青分行特效词条（支持 2★/3★ 实时读数）+ 底部暗灰调查员记录故事文案。
- **血肉熔炉（`"forge"`）**：支持同名同星术式「3 合 1 免费升星」（`1★ → 2★+ (1.88×) → 3★++ (3.35×)`），以及固定铜币消费的「同阶同星重铸」（每间上限 10 次）。
- **41 名敌人（普通/精英/同形异形体/层末 Boss/3 尊终局外神）**：结合手电光锥破暗、6 阶稀有度（白→红）、1280×720 单页异界商店、铜币刷新三选一与自由试射靶场（5 档靶子 + 1★/2★/3★ 军械库）。

## 用 Godot 打开与本地游玩

1. 安装 **Godot 4.7.2**（标准版 / Console 版均可）。
2. 启动 Godot 管理器，选择「导入」，指向本目录 `project.godot`。
3. 导入完成后点击运行（F5），默认窗口分辨率 `1280×720`。

## 自动化验证与真机截图命令

在 Windows PowerShell 中执行（按本机 Godot 安装路径调整可执行文件位置）：

```powershell
# 1. 启动与无头数据/战斗/UI 冒烟测试
E:\Godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe --headless --path "E:\Godot\projects\deep-corridor" --quit-after 3
E:\Godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe --headless --path "E:\Godot\projects\deep-corridor" --script scripts/smoke_test.gd

# 2. 全流程端到端、数值平衡与法术升星基准压测
E:\Godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe --headless --path "E:\Godot\projects\deep-corridor" --script scripts/action_balance_test.gd
E:\Godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe --headless --path "E:\Godot\projects\deep-corridor" --script scripts/playtest_e2e.gd
E:\Godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe --headless --path "E:\Godot\projects\deep-corridor" --script scripts/spell_benchmark_test.gd

# 3. 实机 GUI 键鼠自动试玩 / 指定界面截图（输出至 Godot user://）
E:\Godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe --path "E:\Godot\projects\deep-corridor" -- --autoplay --autoplay-weapon=weapon_revolver_old --autoplay-tag=v020 --autoplay-target-floor=2
E:\Godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe --path "E:\Godot\projects\deep-corridor" -- --shot shop
```

可用 `-- --shot <mode>` 模式：`house`、`tutorial`、`codex`、`prep`、`battle`、`arena_tab`、`reward_weapon`、`reward_altar`、`route`、`shop`、`forge`、`sandbox`。
