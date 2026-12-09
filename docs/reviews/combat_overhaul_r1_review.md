# R1 人物动作与技能审查报告（PR #61 · `3cbfc49`）

> 审查日期：2026-12-09 · 状态：已提交，待 R1.1 修订闸门复核

审查对象：[R1 预览](https://god-of-ppt.github.io/chenyuan-xianxia/combat-overhaul-r1-preview/)、[评审台](https://god-of-ppt.github.io/chenyuan-xianxia/combat-overhaul-r1-preview/combat-motion-review.html)的 6 张关键帧和 4 段视频（1× / 0.5×），以及 `codex/combat-action-anims` 分支源码：`anim_clip_timing.json`、`skills.json`、`build_ch01_combat_anims.gd`、`tripo_character_rig_3d.gd`、`tripo_quadruped_rig_3d.gd`、`rtwp_combat_controller.gd`、`probe_combat_feel_and_vfx.gd`。

> [!NOTE]
> 本次审查**没有**在本地跑 Godot，也**没有**交互试玩 WebGL 包。结论来自两部分：一是源码静态比对和数值推算，二是对已发布评审视频逐帧取样（0.5× 视频每帧约等于 16.7ms 实际时间）。下文的“视觉接触帧”是按烘焙器关键帧表推算出来的，修复前建议用审查台实测复核。

---

## 结论

**不建议按现状签收 R1，建议先做一轮 R1.1 修订。** O2 的受击闪白已接通，O3 的挂点、高程、偏航和 `Space` 凝时冻结方向也对，这些可以保留。但 R1 的核心目标“命中帧同步”和“全员动作差异化”在数据层和表现层都还没成立：

1. 绝大多数技能和敌人攻击**结算早于动作的视觉接触帧**，早 40–200ms。重招、大招、敌方攻击最明显。
2. 同一动作的时序数据有**三套来源，而且互相矛盾**；运行时的播放速率又是硬编码，时序表等于没生效。
3. 评审素材和探针**不足以证明动作质量**：画面拍不清角色，几项门禁是自己和自己比。

---

## P0 · 阻断项（R1.1 必须解决）

### P0-1 命中帧系统性偏早，数据三源互相矛盾

同一个动作有三处时序数据，而且彼此不一致：
- `skills.json` 里的 `hit_delay_sec`：技能实际用的是这一份；
- `anim_clip_timing.json` 里的 `hit_delay_sec` 和 `hit_u`；
- 烘焙器关键帧里实际的接触关键帧，即剑尖到位、掌推到位的那一帧。

运行时 `_sample_clean_animation` 对非连招剪辑**统一用 1.15 倍速**（`attack*` / `skill_*`），其余一律 1.05 倍速（[tripo_character_rig_3d.gd L1527](https://github.com/GOD-OF-PPT/chenyuan-xianxia/blob/3cbfc49/project/src/presentation/world3d/actors/tripo_character_rig_3d.gd#L1527)）。按这个实际倍速推算出的视觉接触时刻如下：

| 角色 · 剪辑 | 接触关键帧 u | 视觉接触 (s) | 实际结算 (s) / 来源 | 偏差 |
| :-- | :-: | :-: | :-- | :-: |
| 顾 · `sword_thrust`（青冥剑气） | 0.30 | 0.203 | 0.14 / skills | **−63ms** |
| 顾 · `sword_heavy_cleave`（断岳重斩 / 裂金破罡） | 0.39 | 0.319 | 0.20 / 0.18 | **−119 / −139ms** |
| 顾 · `sword_sweep_wide`（流火飞剑 / 焚脉横扫） | 0.28 | 0.209 | 0.16 / 0.17 | −49 / −39ms |
| 顾 · `sword_ult_box`（断玉混元引） | 0.36 | 0.351 | 0.22 | **−131ms**，视频实测约 −200ms，见下图 |
| 顾 · `sword_cast_release`（吟唱完结） | 0.26 | 0.163 | 0.00 | **−163ms** |
| 沈 · `needle_flick_2`（枯荣毒针） | 0.34 | 0.201 | 0.12 | −81ms |
| 沈 · `lotus_cast_release`（全部治疗） | 0.28 | 0.181 | 0.00 | **−181ms**（治疗数字先于推掌弹出） |
| 裴 · `pei_whirl`（3 个火系技） | 0.30 | 0.230 | 0.15–0.17 | −60 ~ −80ms |
| 裴 · `pei_flurry`（三连刺） | 0.22 / 0.46 / 0.70 | 0.18 / 0.37 / 0.56 | 0.15，只结算**一次** | 后两刺打空 |
| 裴 · `pei_starfall_ult` | 0.40 | 0.376 | 0.22 | **−156ms** |
| 劫修 · `rogue_slash_1` | 0.34 | 0.231 | 0.16（humanoid_default） | −71ms（正好落在蓄力顶点） |
| 木傀 · `golem_heavy_swipe` | 0.42 | 0.358 | 0.16 / 0.18 | **−198ms**（刚开始抡臂就扣血） |
| 狼王 · 普攻（程序化） | strike 峰值约 0.44 | 约 0.25 | 0.16 | 约 −90ms |

此外，`anim_clip_timing.json` 自己的 `hit_u` 和接触帧也对不上：cleave 0.32 对 0.39，ult 0.30 对 0.36，裴 ult 0.32 对 0.40。`skill_ult` 按 `hit_u` 推出 0.30s，表内 `hit_delay_sec` 却写 0.24。`humanoid_default` 的 0.16–0.20s 是给旧的通用 `slash` 切段标定的，敌人换成专属剪辑后就失效了。

**视频佐证（断玉混元引，0.5× 逐帧）**：+50ms 伤害数字已弹出，+250ms 才出现剑雨落地的爆点。

> 取样素材：[dummy_combo_05x.mp4](https://god-of-ppt.github.io/chenyuan-xianxia/combat-overhaul-r1-preview/review-media/dummy_combo_05x.mp4)（审查者本地逐帧拼图未入库，按 AGENTS.md 不提交未登记的大图）。

**修复建议**
- **单一真源**：烘焙器把每个剪辑的 `contact_u`（多段攻击用 `contact_events: [u…]`）写进剪辑元数据，或回写进 `anim_clip_timing.json`。`hit_delay_sec` 一律用 `contact_u × clip_len ÷ play_rate` **派生**。`skills.json` 删掉 `hit_delay_sec`，只保留 `anim_state`；确需特例时用 `hit_offset_override` 并配 lint。
- 多段技（三连刺）拆成 N 个 pending hit，伤害按 30/30/40 分配，hitstop 只给最后一段。
- **先改 CB-11 文档**：现行“重招 0.18–0.24s”的窗口本身短于重招剪辑的物理接触帧（0.32–0.38s），文档逼着实现提前结算。建议改为：玩家轻招 0.12–0.20s，重招 0.28–0.40s，大招 0.35–0.50s；敌方普通攻击 ≥ 0.35s，精英重击 ≥ 0.55s，Boss 招式在读条后再加 0.25–0.35s 的最终前摇。

### P0-2 播放速率硬编码，时序表形同虚设

- 表里每个剪辑的 `play_rate`（1.08 / 1.10 / 1.12 …）只有顾的三连招会读到，其余剪辑一律 1.15 或 1.05。`cast_release` 表里是 1.10，实际按 1.05 播。
- `pei_zhao` 在表里只登记了 `attack_1/2 · skill_flurry · skill_ult`，但他的技能用到了 `skill_thrust / skill_sweep / skill_cleave / cast_release`。这几项会回落到 `humanoid_default`，拿到不属于自己剪辑的 `visual_duration` 和 `cancel_sec`：比如 `pei_whirl` 实长 0.765s，却被锁 0.94s，末尾白白定格约 0.18s，手感发黏。
- 敌方读条释放的时长写死在控制器里（[rtwp_combat_controller.gd L1944](https://github.com/GOD-OF-PPT/chenyuan-xianxia/blob/3cbfc49/project/src/presentation/world/rtwp_combat_controller.gd#L1944) 的 `0.72 / 0.48`），也不走时序表。

**建议**：运行时、控制器、审查台三处都只从 `AnimClipTiming` 读 `play_rate / visual_duration / cancel_sec`；新增 lint 检查“`skills.json` 里每个 `(角色, anim_state)` 都必须在该角色分区登记”，禁止回落到 `humanoid_default`。

### P0-3 足锁元数据与关键帧矛盾

- 烘焙器给所有剪辑的 `meta_left/right_foot_lock` **每一帧都写 1.0**（[build_ch01_combat_anims.gd L637-638](https://github.com/GOD-OF-PPT/chenyuan-xianxia/blob/3cbfc49/tools/build_ch01_combat_anims.gd#L637-L638)），但突刺、重劈、横扫、劫修突袭、`dash_burst` 的脚部关键帧明明有迈步（例如突刺右脚前移 0.32m）。运行时会读这两条轨（[rig L1559-1564](https://github.com/GOD-OF-PPT/chenyuan-xianxia/blob/3cbfc49/project/src/presentation/world3d/actors/tripo_character_rig_3d.gd#L1559-L1564)），可能把迈出的脚钉在原地，或者出现滑步。
- `_pin_foot_flat` 的 `heel_lift_rad` 参数始终传 0.0：弓步、突刺的后脚无法踮起转脚，膝盖只能硬挺。脚的朝向只跟随胯部偏航的 25%，胯部扭 ±38° 时膝盖扭转明显。

**建议**：脚在移动区间内写 0，落地后再写 1；后脚弓步加 15–25° 脚跟抬起；支撑脚的偏航跟随系数提到 0.5–0.6，并允许以前脚掌为轴转动。

### P0-4 评审证据不足以签收“动作质量”

- **画面拍不到动作**：木桩场景的战斗被挤在画面顶边，角色只有约 40px 高；Boss 战里三名队员挤在一起，被 2D 地面圈和扇形预警覆盖，呈半透明“幽灵”状。评审台里写“沈清禾双掌捧莲”的关键帧中，基本看不到沈清禾本人。素材是 720p，不是 PR 描述里的 1080p。
- **探针有自证循环**：
  - G-C3 狼口误差拿 `get_vfx_origin_world("mouth")` 去比 `weapon_tip_marker`，而前者本身就是从后者算出来的，结果恒为 0px。计划书写的判据是“mouth 高于 chest”，但实测 mouth 在屏幕上的 y=588，**比 chest 的 572 还低 16px**，按文档判据其实不通过。
  - 刀光高程拿去比的也是实现自己用的 `bridge_h + 1.02` 公式。
  - G-C5 只看剪辑**名字**是否不同，抽样 7 个，不看动作本身是否不同。
  - G-C4 只测了左键第 1 段，技能一个都没测。
- **门禁阈值三处不一致**：G-C2 的峰值在计划书里是 ≥0.45，评审页是 ≥0.65；G-C3 高程在计划书、探针、评审页分别是 0.05m、0.15m、0.08m。包体大小 PR 写 101.19 MiB，评审页写 101.52 MiB。

**建议**：把 `gu_character_showcase` 扩展成全员动作审查台：隐藏 HUD 和 2D 特效，1080p，0.25× 慢放，游戏视角加侧视两个机位，叠加 `contact_u` 竖线标记，每个剪辑单独一段。门禁补充见第五节。

---

## P1 · 动作打磨（R1.1 内完成）

### 1. 打击发飘的根因是插值曲线

`_eval_v3 / _eval_f` 对**每一段**关键帧都套 smoothstep（[L490-514](https://github.com/GOD-OF-PPT/chenyuan-xianxia/blob/3cbfc49/tools/build_ch01_combat_anims.gd#L490-L514)），每个关键帧处速度都归零。结果是剑尖到接触帧时正在**减速到 0**，打击感先天发软。另外烘焙是 30fps，出招段只有 0.08–0.12s，即 3–4 个采样点。

- 给关键帧加上缓动类型：蓄力段 ease-out，出招段 ease-in（三次方或指数）以最高速冲到接触帧；接触后过冲 5–10%，再用 2–3 帧回稳。
- 出招窗口局部用 60fps 加密关键帧（Godot 支持非均匀关键帧），其余段保持 30fps，包体增量可控（当前余量 1.48 MiB）。

### 2. 原地扭身

`pei_whirl`、`pei_flurry`、沈的全部剪辑、劫修两段斩、木傀横扫、剑匣大招，都是双脚静止、胯胸大幅扭转。“回旋斩”实际只有 ±38° 的扭身，并没有真的转一圈。建议加入重心转移步：横扫类加转步，回旋斩做 270–360° 的根骨转身，或者把名字改掉。

### 3. 职业差异只差在名字上

| 对比 | 关键帧差异 |
| :-- | :-- |
| 顾 `sword_thrust` 对 裴 `pei_thrust` | 胯部、手腕关键帧差 ≤ 0.02m 或 2°，几乎是复制品 |
| 顾 `sword_sweep_wide` 对 裴 `pei_whirl` | 偏航 ±36° 对 ±38°，结构相同 |
| 顾 `heavy_cleave` / 裴 `starfall_ult` / 裴 `assist_slam` | 三个都是“高举再竖劈” |

两人都用剑，建议按人设拉开风格：
- **顾长青**（剑匣客，无灵根少年）：重心低、走圆劲，左手始终捏剑诀。大招应加一个“反手拍匣、开匣”的预备动作，让剑匣出现在画面里。
- **裴照**（青云首座，骄傲剑痴）：直线爆发，大步突进，轻招时左手**负在身后**而不是握拳（体现骄傲），只有大招才双手握剑。
- **沈清禾**：`lotus_cast_release` 的胯、胸偏航都是 0，左右完全对称，显得僵硬，建议加 ±6° 的呼吸摆动和前倾。

### 4. 受击与霸体

- 所有人形受击共用一个 0.34s 后仰，2.3m 的木傀也一样。建议分轻受击、重受击，按攻击方向区分前后左右；精英和 Boss 只做上半身叠加式抖动（≤ 0.2s，冷却 0.6s），**前摇期间不能被受击打断**（霸体），否则预警会被吃掉。
- 木傀的整体节奏应降到 0.8–0.9 倍速，体现体重。

### 5. 战斗待机

- `shen/herb_idle_combat` 已经烘焙，但解析函数里**没有任何地方引用**，是死剪辑。
- Boss 视频开头三名队员都直立待机，不朝向 Boss。建议战斗中统一切到战斗待机（握兵器、面向当前目标）。

> 取样素材：[boss_combat_05x.mp4](https://god-of-ppt.github.io/chenyuan-xianxia/combat-overhaul-r1-preview/review-media/boss_combat_05x.mp4) 开头约 0–1s。

### 6. 四足（狼王）

- `wolf_pounce` 本质是**跑步循环乘 1.1 倍速**再叠一点脊柱动作：蹲伏阶段四条腿还在跑；后腿完全没有驱动；起跳高度只有髋高的 16%。
- 扑咬读条的 2.3s 里，狼王走的是 `cast_loop`，而它和 `wolf_roar` **共用同一个分支**（[L466](https://github.com/GOD-OF-PPT/chenyuan-xianxia/blob/3cbfc49/project/src/presentation/world3d/actors/tripo_quadruped_rig_3d.gd#L466)）。也就是说，**震吼（需要散开或净化）和扑咬（需要侧闪）的前摇姿态一模一样**，玩家没法从肢体语言分辨。
- **建议**：拆出 `pounce_windup`（压低身体、后腿蓄力、头部瞄准目标、尾巴绷直）和 `roar_windup`（抬头、扩胸、前身微微立起）；起跳时后腿蹬伸、前腿前探，蹲伏期间冻结跑步循环。

---

## P1 · 技能与动作的映射

现状：顾 12 个技能只用了 6 种动作，沈 11 个技能里有 7 个共用 `lotus_cast_release`，裴的 3 个火系技共用 `pei_whirl`。具体错配如下：

| 问题 | 现状 | 建议 |
| :-- | :-- | :-- |
| 裴的嘲讽和自身增益在砸地 | `skill_cleave` 和 `cast_release` 都映射到 `pei_assist_slam`（Q 协战用的天降竖劈），结果破空剑意、燎原剑阵、青云剑威（嘲讽）、烈火护身（自身增益）全是砸地 | 新增 `pei_challenge_point`（剑指挑衅）、`pei_mantle_ignite`（负手燃甲），破空剑意改成上挑 |
| 远程技能用了近战动作 | 顾的流火飞剑射程 390px，却用 `sword_sweep_wide` 近身横扫 | 横扫加向前外放的“剑气脱手”变体 |
| 打断技“先封后刺” | 打断瞬发（<50ms，玩法上正确），但突刺要到约 0.2s 才到位，封印特效先出 | 做 0.25s 的“点穴快刺”专用剪辑（接触 ≤ 0.05s），或者从 u≈0.22 起播跳过蓄力 |
| 读条技先出特效后出手 | 读条结束时 `delay=0`，释放特效比释放动作早 0.16–0.19s | 读条最后 0.16s 提前切到释放剪辑，玩法结算仍在读条结束那一刻 |
| 嘲讽在第 0 帧结算 | 控制器 L2549-2573 在播动作的同时立刻生效并出特效 | 嘲讽也走 pending hit，对齐落剑帧 |
| 沈的治疗只有一个动作 | 单体、群体、场地型共用一个推掌 | 单体：拈针指向队友；群体：双掌捧莲（保留现有）；场地：半跪洒药 |

**最少新增剪辑（按优先级）**：
1. 打断快刺 ×3（顾、沈、裴各一）
2. 狼王 `pounce_windup` 和 `roar_windup`
3. 裴的挑衅和燃甲
4. 顾的剑气外放和守势（镇岳剑势、剑罡护脉）
5. 沈的场地洒药

> 落地：R1.1 定稿为新增 12 个、返修 5 项，见 [`character-skill-overhaul.md`](../plans/character-skill-overhaul.md) §四（增量 `< 0.3 MiB`）。

---

## P2 · 表现层（大多并入 PR-3 / PR-4）

> 取样素材：[kf_03_boss_hit_recoil.png](https://god-of-ppt.github.io/chenyuan-xianxia/combat-overhaul-r1-preview/review-media/kf_03_boss_hit_recoil.png)。

- **受击闪白过曝**：峰值 1.0 时狼王整只变纯白，造型全丢（kf_03，视频 f30 / f160）。建议峰值 0.45–0.6，持续 60–90ms，以边缘光为主，颜色用墨青或元素色，和 AB-16 一并定稿。
- **信息遮挡**：血条压住角色头部；伤害数字（`[暴]-80 (×3合)`）挡住躯干约 0.4s；木桩铭牌和状态计时有重复叠字（“演武木人桩”×2，“6.0s”×2）。注意通知中枢的统一约束。
- **2D 特效盖住角色**：流火飞剑、断玉混元引的特效高达角色身高的 2–3 倍，招式姿势完全看不到（O6，PR-3）。建议出招前 0.15s 先让角色轮廓清楚露出来，特效在接触帧再铺开。
- **木桩没有受击反馈**：加一个弹簧摇晃（约 0.3s），成本低，打击确认感会明显提升。
- **站位**：Boss 战三名队员间距不到一个身位，医修站在 Boss 扇形内；顾长青多次走进木桩围栏里面穿模。这部分属于 AI 和寻路，但直接影响动作的可读性。

---

## 五、建议新增或修订的门禁

| 门禁 | 内容 | 通过线 |
| :-- | :-- | :-- |
| **G-C4+** | 遍历 `skills.json` 和敌方攻击，计算 \|结算时刻 − 派生接触时刻\| | 轻招 ≤ 17ms，重招 ≤ 33ms |
| **G-C5+**（覆盖） | 每个 `(角色, anim_state)` 都能解析到该角色自己的剪辑 | 0 回落到 `humanoid_default` 或通用 `slash` |
| **G-C5+**（差异） | 跨角色同类剪辑的手腕、剑尖轨迹差异 | 平均差 ≥ 0.12m，或姿态空间距离达到阈值 |
| **G-C10** | 足锁一致性：锁定为 1 时脚的世界位移 | ≤ 5mm；锁定为 0 时允许移动 |
| **G-C11** | Boss 预警可辨：不同危险招式前摇姿态的骨骼姿态距离 | ≥ 阈值（震吼和扑咬必须可区分） |
| 统一阈值 | 计划书、探针、评审页三处阈值从同一份 JSON 读取 | 消除漂移 |
| 去自证 | G-C3 改为与**独立的骨骼位置**比较，并检查 mouth 在 chest 上方，判据回到计划书 | — |

---

## 六、落地文档与修订顺序（符合 AGENTS.md 文档先行原则）

| 审查项 | 落地文档 |
| :-- | :-- |
| P0-1 时序窗口、单一真源、多段技、读条前置、技能↔动作映射、霸体 | [`10-combat-system.md`](../design/10-combat-system.md) **CB-12**（修订 CB-11 ①） |
| P0-3 足锁 / P1 曲线、职业风格、受击分级、闪白规格、出招可读性、战斗待机 | [`20-art-bible.md`](../design/20-art-bible.md) **AB-17** |
| P0-2 硬编码倍速 / P0-4 探针自证、阈值漂移、审查台 | [`30-tech-architecture-godot.md`](../design/30-tech-architecture-godot.md) **TA-12**（§9） |
| 剪辑清单、门禁 G-C4+/C5+/C10/C11、阶段 R1.1 | [`character-skill-overhaul.md`](../plans/character-skill-overhaul.md) v1.1 §三、§四 |

```mermaid
flowchart LR
  A["1. 文档: CB-12 / AB-17 / TA-12 评审闸门"] --> B["2. 烘焙器: contact_u 回写<br/>缓动/过冲/60fps 出招窗<br/>足锁与踮脚"]
  B --> C["3. 运行时: 读表 play_rate<br/>派生 hit_delay / 多段命中<br/>读条前置释放"]
  C --> D["4. 新增 12 剪辑 + 返修 5 项<br/>狼王前摇分化"]
  D --> E["5. 探针 G-C4+/C5+/C10/C11<br/>全员审查台 1080p"]
  E --> F["R1.1 签收 → PR-3"]
```

第 1 步评审通过后，第 2、3 步可并行。P2 大部分内容按原计划并入 PR-3 / PR-4，不阻断 R1.1。

> 验证状态：本报告为**静态审查**，未本地运行 Godot、未交互试玩 WebGL；表中“视觉接触”均为推算值，须在 R1.1 审查台实测复核后方可作为签收依据。
