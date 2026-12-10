# 《尘缘问道》第一章人物表现、动作库与 3D 水墨技能特效调整专项计划

- **文档版本**：v1.0（2026-12-09 拍板定稿）
- **修订**：v1.1（2026-12-09 R1 审查后增补 **R1.1 修订闸门**，依据 [`combat_overhaul_r1_review.md`](../reviews/combat_overhaul_r1_review.md)；新增契约 `CB-12` / `AB-17` / `TA-12`）
- **基线提交**：`main @ 21b0376`（`VERSION = 0.9.2-slice`，三区手绘背景 `VS-03 / VS-04 / VS-05` 均已合入并发布）
- **前置设计契约**：[`10-combat-system.md`](../design/10-combat-system.md)（`CB-11`）、[`20-art-bible.md`](../design/20-art-bible.md)（`AB-16`）、[`30-tech-architecture-godot.md`](../design/30-tech-architecture-godot.md)（`TA-11`）
- **铁律约束**：严格遵守 [`AGENTS.md`](../../AGENTS.md)——零新增系统线、零新增货币或常驻 UI/热键入口；只读 `assets_src/` 4K 原母盘，全量资产保留 `AIGC` 元数据与 `docs/asset-manifest.json` SHA-256 溯源；Web 三区总包 `< 103.00 MiB`。

---

## 一、现状七大核心问题（源码核查实锤）

| 编号 | 问题定位 | 源码证据 | 目标解决 PR |
| :--- | :--- | :--- | :--- |
| **O1** | 地面阵纹/预警压在 3D 人物身上且透视扁平比错配（`0.44` vs `0.5736`） | `qinglan_world.gd:175-192`（`_ground_vfx` 挂在 `_stage_3d` 之后）；`combat_vfx_overlay.gd:9` | **PR-3** |
| **O2** | 3D 角色受击闪白链路断线（每帧写死 `0.0`） | `qinglan_world.gd:1075-1083`（`sync_actor_state_3d(..., 0.0, ...)`） | **PR-2** |
| **R1.1** | `codex/combat-action-anims`（在 PR-2 上续提交，文档先行于 `codex/combat-r1-1-timing-docs`） | 解决 R1 审查 P0/P1：命中帧单一真源（`contact_u` 回写、派生 `hit_delay_sec`、删除 `skills.json` 冗余字段）、运行时读表倍速、足锁/踮脚修正、逐段缓动+过冲+60fps 出招窗、多段技逐段结算、读条释放前置、打断快刺；按 §四新增 12 个剪辑并返修 5 个；狼王扑咬/震吼前摇分化；全员动作审查台 | **审阅闸门 R1.1**：§三 G-C2..G-C5、G-C4+/G-C5+/G-C10/G-C11 全绿（阈值统一读取 `combat_gate_thresholds.json`）+ 全员逐剪辑 1080p 审查台 + 镜头跟随的实机对局视频 + `verify_m2_gu_quantitative_gate` 0 失败 + 负责人 R1.1 签收；签收后再启动 PR-3 |
| **O3** | 3D 挂点未取真实 `BoneAttachment3D`、高程写死 `0/1.02m`、刀光偏航漏除 `SIN_PITCH` 差 15° | `qinglan_stage_3d.gd:1489-1656` | **PR-2** |
| **O4** | 第 0 帧瞬发结算伤害/特效/`hitstop`，挥剑刚起手即定格发飘 | `rtwp_combat_controller.gd:812-868, 2421-2518`（未消费 `anim_clip_timing.json` 的 `hit_u`） | **PR-2** |
| **O5** | 除顾长青外全员仅单段通用 `slash` 硬切（医修挥剑、木傀播普通砍），四足 `hit` 静态定格 | 全 13 个 GLB 动画盘点 + `tripo_quadruped_rig_3d.gd:419-468` | **PR-2** |
| **O6** | 3D/2D 特效双轨重影、无视深度遮挡、`dash_to_melee` 克隆旧 2D 精灵、`Shift` 现实例化完整 GLB 卡顿、协战金环塑料感 | `rtwp_combat_controller.gd:2414, 2582-2748` + `qinglan_stage_3d.gd:1554-1643` | **PR-3** |
| **O7** | Tripo 写实 PBR 贴图与宋明工笔手绘底图存在细节颗粒与笔触温差，角色缺乏技能交互补光与铁线描粗细变化 | `npr_wuxia_character.gdshader` / `npr_wuxia_outline.gdshader` + 运行时 GLB 贴图 | **PR-4** |

---

## 二、四阶段分支计划与分级审核闸门（R1 → R3）

| 阶段 | 分支 / PR | 核心交付内容 | 退出闸门与产物 |
| :--- | :--- | :--- | :--- |
| **PR-1** | `codex/combat-motion-docs` | 更新 `CB-11 / AB-16 / TA-11` 与本专项计划；新建 `tools/qa_capture/probe_combat_feel_and_vfx.gd` 并运行未改动基线采样 | `docs/reviews/combat_overhaul_baseline.json`（实录改造前失败基线）+ 文档评审通过 |
| **PR-2** | `codex/combat-action-anims` | 修复 O2/O3（3D 受击闪白、真实骨骼挂点、高程与 `GroundMetric.yaw_from_2d`）；扩展离线动作烘焙器 `tools/build_ch01_combat_anims.gd` 产出顾/沈/裴/劫修/毒巫/木傀专属 `.res` 动作库 + 四足狼王/灵宠升级；实装 `PendingHitTimeline` 对齐 `hit_u` 命中帧 | **审阅闸门 R1**：演武木桩 + 苍木古窟狼王慢放对照页 + 物理隔离 Web 预览 (`combat-overhaul-r1-preview/`) + `probe_3d_naturalness` & `verify_m2_gu_quantitative_gate` 0 失败 + 负责人 R1 签收 |
| **PR-3** | `codex/combat-vfx-3d-ink` | 解决 O1/O6：地面阵纹/预警/水波迁移至 `QinglanStage3D.GroundDecalRoot3D`（`vfx_ground_decal_3d.gdshader`）；新建 `vfx_mineral_3d.gdshader`、`vfx_ink_afterimage_3d.gdshader` 与 `WeaponTrailRibbon3D` 真实剑尖拖尾；全五行 3D 水墨法阵与 Q/E 进画协战重制；2D/3D 去重与 `painted_skill_light` 技能照亮角色 | **审阅闸门 R2**：全五行技能/连携/Q,E/R,G/狼王危招实战对照页 + 物理隔离 Web 预览 (`combat-overhaul-r2-preview/`) + `probe_combat_feel_and_vfx` 全绿 + 负责人 R2 签收 |
| **PR-4** | `codex/character-gongbi-stylize` | 解决 O7：编写 `tools/stylize_ch01_character_textures.py`（只读 `assets_src/` 4K 原母盘），对全 13 名角色与 5 件兵刃/背饰做保边工笔平滑、AO 墨晕分染与 `r0_style_04` 色域统一并重打包运行时 GLB（保留 `AIGC` 与 `48/48` 水密流形）；升级 `npr_wuxia_character` 纸纹柔边/状态边缘光与 `npr_wuxia_outline` 铁线描粗细变化 | **终审闸门 R3（Go / No-Go）**：全三区改造前后 1080p 对比 + 完整 `216/216`（含 Tier 2 91/91）+ 三区 6/6 手绘门禁 + Web `< 103.00 MiB` + 物理隔离 Web 预览 (`combat-overhaul-r3-preview/`)，获 `Go` 签收后按序合入 `main` |

---

## 三、统一量化门禁指标（`probe_combat_feel_and_vfx.gd`）

| 门禁编号 | 检查项 | 硬性通过线 |
| :--- | :--- | :--- |
| **G-C1** | 地面阵纹不压人 | 角色立于 Boss 红圈/八卦阵中心时，角色鞋底与躯干采样像素被 2D 地面叠加污染 `== 0`；贴地 3D 网格与地表高度误差 `≤ 0.05 m` |
| **G-C2** | 3D 受击闪白连通 | 敌我角色受击后首帧 3D `character_mat.get_shader_parameter("hit_flash") >= 0.45`，并在 `0.16s` 内平滑归零；`reduced_motion = true` 时恒为 `0.0` |
| **G-C3** | 真实 3D 挂点、高程与偏航对齐 | 石拱桥（`+1.65m`）/ 祭坛（`+0.28m`）出招 3D 特效基座高程误差 `≤ 0.05 m`；刀光偏航误差 `≤ 2.0°`；雾隐狼王 `mouth` 投影高于胸部 `chest` 挂点（位于狼首非膝盖） |
| **G-C4** | `hit_u` 命中帧同步与凝时定格 | 轻/重招 `hitstop` 触发位于 `[hit_u - 0.06, hit_u + 0.06]`；`Q` 打断保持 `< 50ms` 瞬发；`Space` 凝时期间 `PendingHitTimeline`、剑尖拖尾、3D 阵纹与骨骼 `0.000` 漂移 |
| **G-C5** | 全员动作差异化与四足动态受击 | 沈清禾/裴照/劫修/毒巫/木傀加载各自专属动作剪辑（非通用 `slash` 切段）；四足 `hit` 稳态骨骼动度 `≥ 8.0°`（根除静态定格）；`gu_changqing` 维持 `verify_m2_gu_quantitative_gate` 0 失败 |
| **G-C6** | 残影性能、宋明色域与 `AB-14` 保持 | `Shift` 连闪 5 次不触发新增 GLB 实例（池化复用）；战斗高光峰值帧霓虹像素 `< 0.2%`；三区角色躯干/地面明度比稳居 `[0.60, 0.85]`、色相偏差 `≤ 12°`、饱和度保留 `≥ 80%` |
| **G-C4+** | 全技能/敌方攻击命中帧对齐（CB-12） | 遍历 `skills.json` 与敌方攻击：`\|实际结算 − 派生接触时刻\|` 轻招 `≤ 17ms`、重招/大招 `≤ 33ms`；派生值落入 CB-12 ② 窗口；`Q`/`Shift`/`E` 仍 `< 50ms` |
| **G-C5+** | 动作映射覆盖与跨角色差异（CB-12 ⑥ / AB-17 ③） | 每个 `(角色, anim_state)` 解析到本角色剪辑，`0` 回落；跨角色同类剪辑剑尖/手腕轨迹平均差 `≥ 0.12m`（按身高归一） |
| **G-C10** | 足锁一致（AB-17 ②） | 锁定为 `1` 期间脚世界位移 `≤ 5mm`；脚部关键帧位移 `> 5mm` 区间锁定值为 `0` |
| **G-C11** | Boss 前摇可辨（CB-12 ⑦） | 雾隐狼王扑咬/震吼前摇稳态骨骼姿态距离 `≥` 阈值文件登记值 |

> **阈值统一（TA-12 ③）**：自 R1.1 起，上表全部阈值以 `tools/qa_capture/combat_gate_thresholds.json` 为唯一来源；计划书、探针与评审页不得各自写数。G-C3 改为与独立骨骼来源比较（去自证），判据恢复为“狼口投影位于胸口挂点上方、位于狼首”。

---

## 四、R1.1 剪辑增补与技能↔动作映射（CB-12 ⑥ / AB-17 ③）

### 4.1 新增剪辑（12 项）

| # | 剪辑 ID | 角色 | 用途（技能） | 要点 |
| :-: | :-- | :-- | :-- | :-- |
| 1 | `wuxia/sword_seal_snap` | 顾长青 | 剑指封喉（`sk_gu_throat_seal`，打断） | `0.25s`，接触帧 `≤ 0.05s`，剑尖点穴直刺 |
| 2 | `shen/needle_seal_snap` | 沈清禾 | 银针截脉（`sk_shen_needle_seal`，打断） | `0.25s`，接触帧 `≤ 0.05s`，单指弹针 |
| 3 | `pei/pei_seal_snap` | 裴照 | 惊鸿剑指（`sk_pei_sword_interrupt`，打断） | `0.25s`，接触帧 `≤ 0.05s`，剑脊横拍 |
| 4 | `wuxia/sword_qi_release` | 顾长青 | 流火飞剑（`sk_gu_flame_sword`，远程） | 横扫收势接剑气脱手外放，前送 `≥ 0.5m` |
| 5 | `wuxia/sword_guard_stance` | 顾长青 | 镇岳剑势、剑罡护脉（自身增益） | 沉胯立剑于身前，左手剑诀抵剑脊 |
| 6 | `shen/needle_heal_point` | 沈清禾 | 青木回春（`sk_shen_rejuvenate`，单体治疗） | 拈针指向目标队友，面向队友 |
| 7 | `shen/herb_field_kneel` | 沈清禾 | 药灵百草阵（`sk_shen_herb_field`） | 半跪洒药，双脚锁定、膝着地不穿模 |
| 8 | `pei/pei_challenge_point` | 裴照 | 青云剑威（嘲讽） | 负手、剑指敌首，昂首 |
| 9 | `pei/pei_mantle_ignite` | 裴照 | 烈火护身（自身增益） | 负手振袖，剑身横胸燃起 |
| 10 | `pei/pei_sky_pierce` | 裴照 | 破空剑意（读条释放） | 由下而上挑刺，重心上送 |
| 11 | 狼王 `wolf_pounce_windup` | 雾隐狼王 | 裂爪扑咬读条 | 压身、后腿蓄力、头部瞄准目标、尾巴绷直；读条期间冻结跑步循环 |
| 12 | 狼王 `wolf_roar_windup` | 雾隐狼王 | 腐木咆哮读条 | 抬头扩胸、前身微立；与 #11 稳态姿态须满足 G-C11 |

### 4.2 返修剪辑（5 项）

| 剪辑 | 返修内容 |
| :-- | :-- |
| `wuxia/sword_ult_box` | 增加“反手拍匣开匣”预备动作，接触帧对齐剑雨落地 |
| `pei/pei_thrust`、`pei/pei_whirl` | 按裴照风格签名重做（左手负后、大步突进）；回旋斩改为 `270–360°` 根骨转身；与顾长青同类剪辑满足 G-C5+ 差异线 |
| `pei/pei_flurry` | 声明 `contact_events: [0.22, 0.46, 0.70]`，逐段结算 |
| 狼王 `wolf_pounce`（释放段） | 后腿蹬伸、前腿前探、起跳高度 `≥ 0.35 ×` 髋高，蹲伏期不再叠加跑步循环 |
| 全部带迈步的剪辑 | 足锁轨按 AB-17 ② 重写，弓步后脚加踮脚 |

另：接入已烘焙但未被引用的 `shen/herb_idle_combat` 作为沈清禾战斗待机；守窟木傀全部剪辑 `play_rate` 调整为 `0.80–0.90`。

### 4.3 技能↔动作映射（R1.1 目标态）

| 角色 | 技能 → `anim_state` / 剪辑 |
| :-- | :-- |
| 顾长青 | 青冥剑气→`skill_thrust`；流火飞剑→**`sword_qi_release`**；寒泉引剑→`cast_release`；苍岚旋刃→`cast_loop`+`cast_release`（释放前置）；断岳重斩、裂金破罡→`skill_cleave`；焚脉横扫→`skill_sweep`；镇岳剑势、剑罡护脉→**`sword_guard_stance`**；剑指封喉→**`sword_seal_snap`**；镇岳喝令（嘲讽）→`skill_cleave`（走 PendingHit 对齐落剑）；断玉混元引→`skill_ult`（返修） |
| 沈清禾 | 青木回春→**`needle_heal_point`**；悬壶甘霖、玄泉润脉→`cast_loop`+`lotus_cast_release`；青藤缠缚、玄水寒露→`needle_flick_1`；枯荣毒针→`needle_flick_2`；蚀骨荆棘→`cast_loop`+`lotus_cast_release`；银针截脉→**`needle_seal_snap`**；青莲护心、枯木逢春→`lotus_cast_release`；药灵百草阵→**`herb_field_kneel`** |
| 裴照 | 惊鸿一剑→`pei_thrust`（返修）；流光追影→`pei_flurry`（三段）；烈阳剑芒、赤焰回风→`pei_whirl`（返修）；焚锋斩→`pei_whirl`（R2 候补独立剪辑）；破空剑意→`pei_cast_loop`+**`pei_sky_pierce`**；燎原剑阵→`pei_cast_loop`+`pei_assist_slam`；惊鸿剑指→**`pei_seal_snap`**；青云剑威→**`pei_challenge_point`**；烈火护身→**`pei_mantle_ignite`**；天剑坠星→`pei_starfall_ult` |
| 敌方 | 夺命冷锋→`rogue_ambush_charge`/`strike`；腐瘴毒咒→`shaman_cast_loop`/`bolt_release`；苍木裂地砸→`golem_slam_charge`/`impact`（`0.80–0.90×`）；裂爪扑咬→**`wolf_pounce_windup`**+`wolf_pounce`（返修）；腐木咆哮→**`wolf_roar_windup`**+`wolf_roar` |

> 包体估算：按现有约 `15 KB/剪辑`、出招窗局部 60fps 计，R1.1 动作库增量 `< 0.3 MiB`，Web 总包仍须 `< 103.00 MiB`（当前 `101.52 MiB`）。本次增补不涉及新增美术/音频资产文件，无需登记资产清单；若后续引入外部动作源，须按 AGENTS.md 完整登记来源、许可证与 SHA-256。
