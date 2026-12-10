# 《尘缘问道》第一章全量优化目标与分阶段执行实施计划（M0 → M5）

- **文档版本**：v1.0（2026-12-10 编制）
- **基线分支**：`codex/combat-vfx-3d-ink`（PR #65，`33e9bf2`，`VERSION = 0.9.2-slice`）
- **实施分支**：`codex/ch01-full-overhaul-and-gongbi`（基于 PR #65 叠代，不改写 `main` 与 PR #65 历史）
- **关联设计契约**：[`10-combat-system.md`](../design/10-combat-system.md)（`CB-11..CB-13`）、[`20-art-bible.md`](../design/20-art-bible.md)（`AB-14..AB-18`）、[`21-ui-ux-spec.md`](../design/21-ui-ux-spec.md)（`UX-07..UX-08`）、[`30-tech-architecture-godot.md`](../design/30-tech-architecture-godot.md)（`TA-11..TA-13`）、[`character-skill-overhaul.md`](character-skill-overhaul.md)
- **铁律约束**：严格遵守 [`AGENTS.md`](../../AGENTS.md)——文档先行、全作 13 系统（第一章核心 8 项）硬上限、零新增货币/独立养成线/常驻 HUD 入口、统一 `NotifyHub` 与 `InputRouter`、玩家主动原则与存档安全、只读 `assets_src/` 4K 母盘并全量更新 `docs/asset-manifest.json`、Web 三区总包 `< 103.00 MiB`。

---

## 一、过往 PR（#50 → #65）核心修复经验提炼

| 历史教训来源 | 暴露的典型问题 | 本次第一章全量实施执行的硬性对策 |
| :--- | :--- | :--- |
| **PR #60 / #62（文档先行）** | 未先锁门禁阈值导致计划书、探针、评审页口径漂移（G-C2 / G-C3） | 先落 M0 文档（`CB-13 / AB-18 / UX-08 / TA-13`）再改业务代码，全部阈值单一来源 |
| **PR #61 → #63（R1 审查）** | 硬编码播放速率、多处时序矛盾、技能/剪辑状态名脱节、探针自证 | 全面清除硬编码状态名（`WeaponTrailRibbon3D`）、硬编码面板键名（`StatLedger`）、硬编码顾长青身高坐标（`npr_wuxia_outline`、`battle_actor` 血条） |
| **PR #64（二式手臂反折）** | 离线烘焙门禁通过但运行时 60Hz 后置插值仍诱发折臂 | 所有关键机制（含实时骨骼、技能成长、凝时队列、存档恢复、团灭不软锁）均配套自动化运行时回归断言 |
| **PR #65（3D 水墨特效）** | 仅看数据绿灯会漏掉残影中期过早消散等真实画面瑕疵 | 每一阶段完工均强制执行 1080p OpenGL3 实拍截帧与局部放大目视审图，发现瑕疵即返修复检 |
| **PR #53–#59（手绘背景与 Tripo 资产）** | 资产重新走 Blender 减面易破坏 `48/48` 水密流形、M2 门禁与 `AIGC` 元数据 | PR-4 (`O7`) 离线风格化脚本只读 `assets_src/` 4K 原母盘，原地仅重打包运行时 GLB 图像 `bufferView`，网格/蒙皮/动画/元数据字节级零改动 |
| **W1–W4 全量 E2E 经验** | 修改既有契约（如石碑休整完成剑匣、同境界品阶更新）易误伤旧用例 | 动手前先全库检索 `project/tests/` 既有断言，保留合法切片契约（如 `T1-F12-04`、`T2-F08-04`）的同时根除真正漏洞 |

---

## 二、四维源码审计核心问题清单与分阶段里程碑（M0 → M5）

```mermaid
flowchart LR
  M0["M0: 文档先行<br/>CB-13 / AB-18 / UX-08 / TA-13"] --> M1["M1: 技能释放闭环<br/>成长/队列/施法条/3D拖尾与VFX"]
  M1 --> M2["M2: 人物动作精修<br/>焚锋斩/定向受击/四足与NPC/协战池化"]
  M2 --> M3["M3: PR-4 工笔风格化<br/>13+7贴图/宣纸柔边/铁线描/兵刃进画"]
  M3 --> M4["M4: 战斗AI与手感<br/>围栏防穿/小队站位/血条飘字/音效"]
  M4 --> M5["M5: 附属功能闭环<br/>存读档入口/防软锁/重绑键/道匣体验"]
  M5 --> G["全量门禁 + 1080p审图 + E2E验收"]
```

### M0 · 文档先行与契约锁定
- 建立本计划文档并同步修订 `10-combat-system.md`（`CB-13`）、`20-art-bible.md`（`AB-16 ③` 补正与 `AB-18`）、`21-ui-ux-spec.md`（`UX-08`）、`30-tech-architecture-godot.md`（`TA-13`）。

### M1 · 技能释放全量修复与手感闭环
1. **养成缩放修复**：修复左键三连击与 Q/E 协战读取不存在的 `sheet["power"]` / `synergy_damage_mult`，改读 `StatLedger` 真值（`phys_power` / `spell_power` / `heal_power` / `synergy_dmg_mult` 与裴照完整暴击/破罡/仇恨倍率）；校准左键三连破罡倍率并与自动普攻计时互斥，杜绝 0 蓝 1.8s 融化 Boss 护罡。
2. **操控与队列健壮性**：WASD/右键走位与 `Shift` 瞬身立即清空超射程 `queued_skill_id`；`Space` 凝时下按 `Q`/`E` 保留协战意图、禁止丹药（`5/6`）与灵宠技能（`Ctrl+1/2`）穿透暂停结算、解除 `uses_gcd == false` 技能的 GCD 阻塞并校验入队可用性；主目标在命中延迟或读条期间死亡时，AoE/大招于目标最后坐标（`fallback_pos`）完整结算伤害、特效与全队增益。
3. **职业机制与施法反馈补齐**：补全沈清禾 `sk_shen_herb_field` 6s 全队 HoT 与 `sk_shen_leech_briar` 60% 直伤吸血；修复顾长青 `spec_b` 下 `E` 协战错目标失效；主动走位/瞬身打断己方读条退还已扣 MP/气机并清理起手状态；在技能栏正上方补齐宋明乌木宣纸**玩家施法条**（仅读条时显现）；敌方 `post_cast_telegraph` 期间保留顶栏与头顶危招进度提示。
4. **3D 武器拖尾、精准 VFX 与 HUD 清晰度**：`QinglanStage3D` `is_swing` 全面对齐 R1.1 SSOT 武器技能状态并为 Q 协战裴照接入 `WeaponTrailRibbon3D`；修复 `sk_pei_flame_mantle`、`sk_gu_ward_guard`、`stunt_jingqing_jade`、`sk_pei_qingyun_challenge`、沈清禾 E 协战误刷刀光、`sk_pei_flash_flurry` 三倍叠效、打断 3D 碎印；灵宠技能走 `PendingHitTimeline`、补齐灵宠普攻/增益 3D 特效与无目标防空耗 CD；大招 `hitstop` 移至接触帧、`qi_ribbon` 遵守 AB-17 ⑤ 接触前 `0.15s` 不遮躯干；HUD 技能格接入耗蓝/气机不足置灰、真实可引爆连携金框、完整数值 Tooltip 与 `InputRouter` 动态键位标签；`dash_to_melee` 接入障碍碰撞防穿墙；胜负清 `_pending_hits`。

### M2 · 人物动作、受击体系与全角色表现精修
1. **新增独立剪辑与重受击分化**：离线烘焙器新增裴照单体重劈 `pei/pei_blaze_slash`（替换 `sk_pei_blaze_slash` 共用的 `pei_whirl`），为劫修/毒巫/木傀新增差异化重受击剪辑 `hit_heavy`，同步更新 `anim_clip_timing.json` 与 `skills.json`，100% 通过 `lint_combat_anims.py` 60Hz 解剖力学与足锁门禁。
2. **根除 2D/3D 双重位移与残留 2D 光环**：`battle_actor.gd` 在 `use_3d_stage == true` 时对全部敌怪统一抑制 2D `_visual_root_offset` 前冲滑步，并停用旧 2D 扁平 `0.44` 八卦/护盾贴片（改由 3D 状态边缘光 + 3D 护盾呈现）。
3. **全员定向受击、破罡反应与待机朝向**：敌方 4 条施法链路透传 `attacker_pos`；人形背后受击改前倾缓冲；四足修复 `absf(fwd_s)` 吞方向符号、叠加抖动移至 crossfade 之后、支持同状态非循环平滑过渡、强化灵龟动作并加入四足 `idle_combat` 警惕微伏；Boss/精英处于 6s `stagger_timer > 0` 破罡易伤期仍响应受击抖动；修复主控普攻等待期、敌怪与灵宠冷却期持续面向目标；修复停步前倾瞬切、`walk↔run` 相位跳变、`slash` 误循环与 `dash` 接地钳制；演武木桩停手短保留持剑态并将弹簧调优为约 `0.3s` 干脆回弹收敛；镇内 NPC 接入对话转向、注视与微幅交谈动态。
4. **Q/E 协战 3D 角色对象池化**：`QinglanStage3D` 预热 2 槽协战角色池（`_assist_actor_pool`），彻底消除运行时现场实例化完整 Tripo GLB。

### M3 · PR-4 (`O7`) 角色工笔贴图风格化、铁线描轮廓与兵刃进画统一
1. **离线工笔风格化脚本** `tools/stylize_ch01_character_textures.py`：只读 `assets_src/` 4K 原母盘，对全部 **13 角色/敌怪/灵宠 + 7 件手持兵刃与背饰 = 20 个运行时 GLB** 执行保边工笔平滑、折褶 AO 墨晕分染与 `r0_style_04` 宋明矿物色域对齐，原地仅替换 GLB 图像 `bufferView`（字节级保留网格、蒙皮、动画、`asset.generator="Tripo"` 与 `AIGC` 等扩展元数据，同步压缩 `gu_changqing.glb` 4K JPEG 至高质工笔 WebP 留出充裕 Web 包体余量），同步更新 `docs/asset-manifest.json`。
2. **工笔着色器与铁线描升级**：
   - `npr_wuxia_character.gdshader`：加入宣纸纤维柔边色带过渡、接入 `painted_ambient_color` / `painted_target_sat` 与双向 `painted_skill_light`（`±18%`）、用 `is_humanoid_mask` 保护四足怪与木傀；
   - `npr_wuxia_outline.gdshader`：升级为视向/折角粗细变化**铁线描**（外轮廓 `1.20–1.45px`、内折收细 `0.85–1.00px`），并用 `is_humanoid_face_mask` 彻底根除狼王/妖狼/灵宠/木傀胸腿描边被顾长青脸部坐标误挖洞 bug；
   - `npr_tripo_world_prop.gdshader` + `npr_wuxia_eyeball.gdshader` + `procedural_actor_3d.gd`：手持兵刃与背饰、顾长青眼球、木桩全面接入 `painted_light_active` 宋明色带光照与受击色偏，补齐其余 6 名战斗角色/灵宠的 `painted_exposure_gain` 标定以严守 `AB-14` `[0.60, 0.85]` 明度比。

### M4 · 战斗系统体验、AI 站位、碰撞围栏、可读性与音频精修
1. **演武木桩围栏零穿模**：对齐 `tingyu_town` 木桩围栏碰撞与遮挡基线，升级 `_resolve_move_collision` 为 3 轮迭代解算 + `≤12px` 分步扫掠（覆及左键前冲、`Shift` 瞬身与 `dash_to_melee`）。
2. **AB-17 ⑤ 血条与飘字彻底清晰**：消除 `_combat_num_anchor` 与 `_on_combat_floater` 反相抵消，伤害数字稳定外抛于角色躯干两侧并向上展开、补渲染 `prefix_label`；`battle_actor.gd` 改读 3D 实测站立高度计算头顶血条基准（根治木傀穿头 `-16px`、顾/裴净空 `< 0.12m`、施法堆叠偏低 `3px` 与 `wolf_pup` 死分支），同屏血条增加成对防重叠偏移与状态文字描边；顶部 Boss 血条面板补齐**五行母印（含倒计时）与破功封脉/异常徽章**。
3. **小队 AI、协战模式与判定平衡**：新增小队间防扎堆推离与近战扇角分配、沈清禾远程安全距与主动横向躲避 Boss 红圈/扇形、修复沈清禾 `spec_b` AI 与打断；修复协战模式下框选误抓隐身队友、F2/F3 切人导致沈清禾挥剑、单人顾长青永久红框 OT、非协战主控死亡自动接管、Boss 3D `scale_mult = 1.55` 被忽略；补齐阵法相克防御端 `damage_taken_mult`、Boss 震吼距离与预警一致、敌方近战命中帧距离复检（可靠走位/早闪躲避）、拉脱脱战不计胜场/不刷剑匣且完整重置状态、`hitstop` 与零震屏解耦、Boss 南侧入场不跳过开场对话、`wood_fire` 溅射隔离木桩。
4. **音频手感与 `AudioDirector` 精修**：消除切区/胜负误播 `sfx_pause_exit`；补全敌方/灵宠普攻、受击/倒地、Boss P2 变阶、协战入画、剑匣大招嗡鸣与武器区分音效，将瞬身/敛息符从翻书声切为风行/灵符战斗音效；修复语音最老声道抢占与即时闪避压低（ducking）。

### M5 · 附属功能全量闭环与第一章零软锁体验
1. **存档安全与核心入口闭环**：`Esc` 设置与引灵石碑内接入「云笈道卷（存 / 读档）」入口（零新增常驻 HUD）；`NotificationOverlay` 提至 `z_index = 100` 且危机弹窗接管 `MODE_MODAL_MENU` 与 `Esc`；修复标题页继续/读档忽略 `saved_player_pos` 与切区传送门自动存档落点陷阱；修复战败卷轴点读档后取消导致的 0 HP 尸体永久卡死 + 团灭停止 Boss BGM；`SaveManager` 强化原子备份替换、主文件缺失但 `.bak` 可用时支持恢复、持久化滚动槽游标、叙事期禁存、缺省键合并及审查台启用 `sandbox_mode = true`。
2. **主支线与叙事防软锁**：修复破庙妖狼（`enc_temple_wolves`）与竹林劫修（`enc_rogue_ambush`）团灭导致主线/药庐内鬼支线永久软锁；修复夜话重温无限刷好感/丹药；修复章末结算弹窗被 `NarrativeStage._close_stage()` 抢回 `MODE_WORLD_COMBAT`；修复 `advance_member_realm` 阻止剧情降级与重复加潜能点（保留同阶品阶更新以兼容 E2E）；修复 `NarrativeStage` `Ctrl` 绕过 400ms 锁、全量启用 JSON `skippable_on_retry` 与链式父信号。
3. **键位重绑、弹窗聚焦与全模块 UX 精修**：修复 `InputRouter` 重绑拦截顺序（`rebinding_active` 放行 `Esc`/`Space`/快捷键、保留系统键、交换两键持久化不丢、对话确认跟随重绑、开放全常用键重绑并实时同步 HUD/提示键标）；修复 `M` 键开关舆图与 `Esc` 优先关破境确认框；炼丹中途退出退还药材、批炼横幅显示真实数量；珍品售卖/覆写存档/洗髓重置增加二次确认；阵法卡补全仇恨/治疗/移速倍率且换位跟随主控；装备对比补全移速/攻速/射程/套装、行囊 Tab 3 支持选角对比与校验 `allowed_characters`、Tab 1 支持卸下装备、丹药满血防误吞与快捷槽 `5/6` 防重绑；道匣内接入同伴 AI 预设与战外灵宠姿态切换；修正舆图终章红圈并显示支线线索圈；修复地摊悬停清鉴宝、开储物袋补配方提示、停用已耗尽交互物 `[F]` 提示、非玩法场景暂停计时、回标题清 P3 队列、设置滑块节流存盘与接入色盲双编码开关、战败卷轴滚动容器与正确统计蓝字特技使用。

---

## 三、全量验收门禁

1. **静态与合规**：`lint_combat_anims.py` 0 错误（含新增 `pei_blaze_slash` 与 60Hz 实时骨架）；`unittest` 全部通过（含新增全量回归单测）；`sync_version.py --check` 通过；`manifest_guard.py --check` 100% SHA-256 匹配；Web 三区包体核算 `< 103.00 MiB`。
2. **官方 OpenGL3 探针与 M2/手绘门禁**：`probe_combat_feel_and_vfx.gd`（`PROBE_PHASE=all`）10/10 全绿；`verify_m2_gu_quantitative_gate.gd` 0 失败；`verify_painted_bg_runtime_gates.gd` 3 区全绿；三区角色躯干/地面明度比稳居 `AB-14` `[0.60, 0.85]`。
3. **全量 E2E 回归**：W1–W4 全套无头 + 视觉 E2E 零回归失败，并补充覆盖 M1–M5 新增 P0/P1 修复项的专项自动化验证。
4. **1080p OpenGL3 真机实拍审图**：工笔风格化与铁线描特写、全技能拖尾/玩家施法条/Boss 母印顶栏/飘字净空、`Esc` 云笈道卷与道匣界面全部 1080p 截帧目视验收通过。
