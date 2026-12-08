# R3 评审记录：听雨镇游戏内合成静帧、H1/H2 修复、西北屋顶重构、演武空地木桩与待机锁足接地核验

- **评审节点**：`R3`（游戏内 1080p 合成静帧 & 第 14–16 节多轮复审 + `H1/H2`、西北民居、演武空地 3 木桩、待机锁足接地合流验证）
- **当前状态**：**`R3 审核人已签收（2026-12-07 审核人打分 4 / 5 / 4 / 5 / 4 / 4 · 前 4 项均分 4.50 ≥ 4.0；F4 审核人确认保留沉稳深青色）· 代码门禁 f004d6e（H1/H2 · 西北民居 · 演武空地木桩 · 待机锁足接地）全绿通过 · R4 已于 2026-12-08 获审核人实机验收通过（Go 裁决）`**
- **所属分支与四分支合流链**：
  - `codex/painted-bg-docs`（[Draft PR #53](https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/53) @ `ddfeff6`）
  - `codex/painted-bg-tools`（[Draft PR #54](https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/54) @ `4e1a507`）
  - `codex/painted-bg-runtime`（[Draft PR #56](https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/56) @ `9862712`）
  - `codex/painted-bg-tingyu-assets`（[Draft PR #57](https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/57)，代码门禁基准 `f004d6e`；由 `build_review_page.py` 自动执行四分支 `git merge-base --is-ancestor` 与 `project/ tools/` 零差异强制校验）
- **前置与后续状态**：`R0`（候选 04）、`R1`（`composition_01` + `sun_dir = [0.4557, -0.7547, 0.4719]`）、`R2`（`4 / 5 / 4 / 5 / N/A / 4`）、`R3`（审核人于 `2026-12-07` 签收 `4 / 5 / 4 / 5 / 4 / 4`）及 `R4`（审核人于 `2026-12-08` 对 [`painted-bg-r4-preview/`](https://god-of-ppt.github.io/chenyuan-xianxia/painted-bg-r4-preview/) 实机验收通过并拍板 **`Go`**）均已完成；详见 [`R4-dynamic-and-gonogo.md`](R4-dynamic-and-gonogo.md)。
- **定稿底图**：`project/assets/painted_bg/tingyu_town/backdrop.png`（`2400×1400`，无损导入 `compress/mode=0, detect_3d/compress_to=0, mipmaps/generate=true`）
- **遮挡、交互高亮与动态数据**：`project/data/painted_bg/tingyu_town.json` + `project/assets/painted_bg/tingyu_town/masks/*.png`（35 项遮挡配置含 34 个非桥梁遮挡物与 1 座石拱桥；10 项树/竹全部为纯净 `"card"` 遮罩，24 项实体结构为 `"mesh"` + 高程丢弃，7 张静止交互物高亮蒙版 + `interact_id_lut.png` + 3 张水波/灯火/树冠动态蒙版）
- **在线核验页**：https://god-of-ppt.github.io/chenyuan-xianxia/painted-bg-review.html

---

## 1. 本轮 `f004d6e` 四项合流修复及前序闭环清单

| 编号 | 问题 / 需求 | 本轮合流修复实现（代码门禁基准 `f004d6e`） | 实测结果 |
|---|---|---|---|
| **H1 (植被代理回归纯净 `card`)** | 3 棵树与 7 丛竹子复用旧 3D `foliage_ink_card` 镂空贴图后，角色在树冠/竹丛后出现碎洞噪点 | `extract_occluders.py` 与运行时强制将全部 10 项 `tree/bamboo` 设为纯净手绘遮罩 `"proxy": "card"`（保留实体建筑/院墙/门楼/亭阁/土地祠/路标 `"mesh"` 及 `G2` 高程丢弃）；同步更新 `render_whitebox.gd` 剥离底图与精确命名 `YaoluWall_0..4`、`TrainingGroundFence3D` | `CP8` 沿河垂柳遮挡 **`48.6%`**（`278 vp-px`，重叠 `48.8%`）与 `CP7` 真竹丛 `town_bamboo_5`（重叠 `50.7%`，`0 px` 误触发）**植被镂空均为 `0 px`**；`G1` 10 项植被 `botany_card_mean_iou = 1.000`、`botany_max_pinhole_pct = 0.0%` |
| **H2 (SHA 强绑定核验防旧图冒充)** | 审核页静帧/放大图与清单可能引用旧 commit 截图 | `capture_painted_bg_r3_r4.gd` 与 `build_r3_closeups.py` 输出带 `build_sha = f004d6e` 的 `r3_capture_manifest.json`（含全 28 项图片尺寸与 SHA-256），`build_review_page.py` 强制校验 4 分支祖先关系、`CODE_GATE_SHA..FINAL_SHA` `project/ tools/` 零改动及全清单 SHA-256 一致性 | 28 项 R3 静帧与 16 张局部无损核验图全部由 `f004d6e` 新生成并通过 `build_review_page.py` 强校验（无任何旧图豁免或跳过开关） |
| **西北民居重构 & 局部重绘 (`Patch K`)** | `FolkHouse_NW1` 拼凑屋顶杂乱、`FolkHouse_WestMid` 与茶寮间距偏窄、西北场地上原混用木牌 | `FolkHouse_NW1` `(438, 388)` 改为单层连续 `xie_shan` 黛瓦加环绕腰檐；`FolkHouse_WestMid` 西移至 `(262, 692)` 并改左侧木棚（与茶寮留出 `> 40 px` 清晰空隙）；西北练武场改建为`演武空地`配围栏及 3 木桩位；仅重绘左上 Patch K（区域外 `max_diff = 0`） | `--strict` 对齐均值 **`1.01 px`**、P98 **`6.59 px`**、路界 **`0.78 px`**、2D 碰撞墙 **`0.57 px`**；`FolkHouse_NW1` 均值 `0.32 px`、`WestMid` `0.42 px`、`TrainingGroundFence` `0.32 px`；6 栋民居实走 **`0` 穿房 / `0` 空气墙 / `0` 卡死** |
| **西北演武空地 3 具 3D 练习木桩** | 原先仅静态摆设或缺乏非战斗态打桩体验与特效/音效 | 在 `(656, 184)` / `(720, 166)` / `(784, 184)` 实装 3 具活跃 3D 练习木桩（独立 `TrainingGroundDummyGate`；`in_combat == false` 非战斗态），命中触发 3D 木屑火花、`max 22.0°` 弹簧倾角回弹与专属音效 `sfx_wood_dummy_hit.ogg`，极速回正、`3.5s` 或归零自动复原并由唯一 `NotifyHub` 节流提示，离场回满元气且与正式存档物理隔离 | `training_ground_dummy_gate`：`dummy_count = 3`、`entered/exited = true`、`in_combat_during_practice = false`、`hits_verified = 19`、`vfx_spawned = 19`、`max_dummy_tilt_deg = 22.0°`、`auto_refill_slips = ["演武木桩复原"]`、`all_dummies_full_after_idle = true`、`attunement_exit_restored = true`、`zero_save_pollution = true`、`occluder_mask_overlap_px = 0`；`T2-F12-06` 通过 |
| **待机静止浮空与脚滑修复** | 待机状态下角色脚底轻微漂移/悬空感 | 新增 2-bone 待机双脚 IK 锁位 + Armature 缩放保真 `Hips` 纵向锚定 + 缓存待机鞋底抬升偏移（稳定留出约 `2.2 mm` 贴地间隙）与 `idle_grounding_stability_gate` 240 帧 60Hz 探针 | `idle_grounding_stability_gate`：4 名角色（顾/沈/裴/货郎）连续 240 帧 `@ 60Hz` 全数 **`xz_drift = 0.00 mm`**（≤3mm）、**`y_fluct = 0.00 mm`**（≤3mm）、**`sole = 2.20..2.20 mm`**（∈[0,6]mm） |
| **G1 / G2 / G3 & F4 保留深青主衣** | 独立 3D F9 A/B 环形扫描、正堂石阶误剪影与多角色零豁免进画融合 | 保留 `G2` 药庐正堂石阶 `v_world_pos.y <= 0.58 m` 剔除、双阶民居/土地祠/路标/亭阁 `<= 0.46 m` 与 `G3` 高差换算公式；保留 `F4` 审核定稿沉稳深青色 | `G1` 扫描 **`34` 个**遮挡物、**`755` 处**可走点（`419` 有遮挡样本）：**`mean_occluded_iou = 0.995`**（全样本 `0.997`）、**`mismatch = 0`**；`G2` `(1260,578)/(1300,572)` 均 **`0 px`**；顾街面 **`0.726 / 195.5°`**、院内 **`0.629 / 195.4°`**、沈 **`0.710`**、裴 **`0.712`**、货郎 **`0.769`** |

---

## 2. 游戏内 1080p 合成静帧与局部无损核验清单（均已由 `f004d6e` H2 清单强校验）

渲染环境：Godot 4.3-stable，`1920×1080`，`Camera2D.zoom = 1.0`，`gl_compatibility`（软件 OpenGL `llvmpipe`；**硬件 GPU 桌面端实时交互试玩与浏览器 WebGL 实机帧率：未验证**）。

| 编号 | 机位与测试场景 | 手绘背景合成静帧 | 旧版 3D 对照静帧 | 观测要点 |
|---|---|---|---|---|
| **R3-01** | 药庐门口主审机位 `Camera2D(1180, 700)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_01_yaolu_entrance_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_01_yaolu_entrance_legacy.png` | `F4` 沉稳深青主衣（`f004d6e` 顾街面 `0.726 / 195.5°`，沈 `0.710`、裴 `0.712`、货郎 `0.769`）、逐像素多部位固有色、墨线、双层暗影与 `2.20 mm` 待机锁足贴地 |
| **R3-02** | 药庐外院、丹炉与正堂石阶 G2 机位 `Camera2D(1360, 600)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_02_yaolu_courtyard_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_02_yaolu_courtyard_legacy.png` | 顾长青外院夯土比值 `0.629`（`195.4°`），正堂三层石阶 `G2` `0 px` 误触发，青铜丹炉、贴地 `-36.0°` 药肆木柜、弃置药篓自然融画 |
| **R3-03** | 南岸石拱桥与漕河机位 `Camera2D(1240, 860)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_03_canal_bridge_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_03_canal_bridge_legacy.png` | 南北向石拱桥拱券与水面半圆拱洞倒影，角色跨桥高度最大误差 `0.000 m`，鞋底高度 `+0.002 m` |
| **R3-04** | 药庐门楼穿门逐像素剪影 `Camera2D(1180, 700)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_04_archway_silhouette_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_04_archway_silhouette_legacy.png` | 顾长青穿过门楼门洞（可见比 `0.160`，被挡 `594 vp-px`），仅飞檐后上半身呈青灰剪影，未挡下摆长靴保持 `alpha = 1.0` 原色（`0.00/255` 零漂移） |
| **R3-05** | 东北出口、土地庙与古碑 `Camera2D(1440, 540)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_05_north_exit_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_05_north_exit_legacy.png` | 殿后梯田竹径、东北菜畦田埂、土地庙、指路木牌、远景雨雾与去渗色不透明青苔篆刻引灵古碑 |
| **R3-06** | 东侧青石路、东南民居与真竹丛 `Camera2D(1440, 820)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_06_east_fields_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_06_east_fields_legacy.png` | 东南单层黛瓦民居、H1 修复后纯净 `card` 东南竹丛 `town_bamboo_5`（重叠 `50.7%`，`0 px` 误触发，`0` 碎洞）与石敢当、药渣木桶 |

- **局部放大与 1:1 无损核验图（全 16 项均已纳入 `r3_capture_manifest.json` 受 `f004d6e` H2 校验）**：
  - `r3_closeup_01_party_trio_2x.png`（2× 无损放大，锚点 `#f4-party-trio-2x`）：顾长青（`0.726 / 195.5°`）、沈清禾（`0.710 / 108.1°`）、裴昭（`0.712 / 39.4°`）多部位固有色与 `0 px` 镂空核验
  - `r3_closeup_13_h1_botany_silhouette_ab_1x.png`（1:1 原尺寸无损对比，`H1`）：3 树 7 竹旧碎叶镂空（修前）vs 纯净手绘遮罩 `card`（`f004d6e` 修后，10 项植被 `botany_card_mean_iou = 1.000`、`pinhole = 0`）
  - `r3_closeup_14_nw_roofs_before_after_1x.png`（1:1 原尺寸无损对比）：西北 `FolkHouse_NW1` `(438, 388)` 连续 `xie_shan`+腰檐 & `FolkHouse_WestMid` `(262, 692)` 左棚+与茶寮 `>40px` 间距前后对照
  - `r3_closeup_15_training_ground_dummies_1x.png`（1:1 原尺寸无损核验）：西北「演武空地」3 具活跃 3D 练习木桩受击倾角、3D 木屑火花与非战斗态验证
  - `r3_closeup_16_idle_grounding_stability_1x.png`（1:1 原尺寸无损核验）：240 帧 `@ 60Hz` 待机双脚 IK 锁位 + Armature 缩放保真 `Hips` 约束实测 `0.00 mm` 漂移与 `+2.20 mm` 稳定鞋底间隙
  - `r3_closeup_07_e1_wall_front_1x.png`（`CP6 yaolu_wall_3` 重叠 `66.5%`，`0 px`）、`r3_closeup_08_e1_bamboo_side_1x.png`（`CP7 town_bamboo_5` 重叠 `50.7%`，`0 px`）、`r3_closeup_09_e1_willow_half_1x.png`（`CP8 canal_willow_tree` 遮挡 `48.6%` / `278 vp-px`，`0` 碎洞，漂移 `0.00/255`）
  - `r3_closeup_10_f1_bamboo_mask_overlay_1x.png`、`r3_closeup_11_f2_ring_scan_map_1x.png`（`34` 遮挡物 `755` 可走点 `IoU 0.995`、`mismatch = 0`）、`r3_closeup_12_g2_hall_steps_1x.png`、`r3_closeup_05_npc_and_party_1x.png`（货郎 `0.769`）、`r3_closeup_06_se_house_1x.png`、`r3_closeup_02..04`

---

## 3. 手绘合成画面自动闸门实测数据（代码门禁基准 `f004d6e` · 零豁免）

| 闸门项 | 门禁标准 | 最终手绘合成画面实测值 | 结果 | 原始数据文件 |
|---|---|---|---|---|
| 投影数学（3 机位 1080p） | 平均误差 ≤ `2/255`；边缘错位 ≤ `1 px` | 最大平均误差 **`0.705 / 255`**；最大边缘错位 **`0.034 px`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 轮廓与 2D 碰撞墙对齐（`--strict`） | 均值 ≤ `4 px`、P98 ≤ `12 px`；路界 ≤ `6 px`；2D 碰撞墙 ≤ `8 px` | 均值 **`1.01 px`**；P98 **`6.59 px`**；路界 **`0.78 px`**；2D 碰撞墙均值 **`0.57 px`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/r3_alignment_report.json` |
| 6 栋民居实走碰撞探针 | 6 栋实走 `0` 穿房、`0` 空气墙阻挡、`0` 卡死 | 受试 **`6` 栋**（含重构 `NW1`/`WestMid`）；空气墙 **`0`**；穿房 **`0`**；卡死 **`0`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| **H1 / E1 / F1 / F3 8 检查点实玩遮挡** | `CP6`/`CP7` 重叠 `≥ 25%` 且 `0` 剪影；`CP8` 垂柳遮挡 `[30%, 70%]`、`0` 碎洞且同帧漂移 `≤ 0.5/255` | 可见比 **`1.000 / 0.160 / 0.529 / 0.049 / 1.000 / 1.000 / 1.000 / 0.514`**；`CP6` 重叠 **`66.5%`** / `CP7`(`town_bamboo_5`) 重叠 **`50.7%`** 误触发均 **`0 px`**；`CP8` 遮挡率 **`48.6%`**（`278 vp-px`）；8 点植被碎洞均 **`0 px`**、同帧未挡漂移 **`0.00 / 255`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| **G2 药庐正堂三层石阶实走门禁** | `(1260, 578)` 与 `(1300, 572)` 可行走、剪影 `== 0 px`、同帧漂移 `≤ 0.5/255` | `(1260, 578)` 与 `(1300, 572)` 误触发均 **`0 px`**（`max_occluded_px = 0`），同帧漂移 **`0.00 / 255`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| **G1 独立 3D 基准 `16×2` 环形扫描** | 全非桥遮挡物 `16×2` 过滤墙内点后跑 `F9` A/B：`IoU ≥ 0.80`（`8 px` 带）且 `mismatch_count == 0` | 扫描 **`34` 个**遮挡物（`10` 项 card 植被 + `24` 项实体网格），跳过 `333` 墙内点，实测 **`755` 处**可走点（`419` 有遮挡 A/B 样本）：**`mean_occluded_iou = 0.995`**（全样本 `0.997`，植被 `1.000`），**`mismatch_count = 0`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| **西北演武空地 3 木桩功能与安全** | `3` 具可打 3D 木桩、`in_combat == false`、木屑特效/倾角回弹/音效、`3.5s` 满血气泡、离场回气、`0` 正式存档污染 | `dummy_count = 3`、`in_combat_during_practice = false`、`hits_verified = 19`、`vfx_spawned = 19`、`max_dummy_tilt_deg = 22.0°`、`auto_refill_slips = ["演武木桩复原"]`、`all_dummies_full_after_idle = true`、`attunement_exit_restored = true`、`zero_save_pollution = true` | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| **待机静止锁足与鞋底稳定性** | 4 角色连续 240 帧 `@ 60Hz`：`XZ ≤ 3 mm`、`Y ≤ 3 mm`、`sole ∈ [0, 6] mm` | 全员 **`worst_xz_drift_mm = 0.00`、`worst_y_fluct_mm = 0.00`、`sole_min_y_range_mm = 2.20..2.20`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| AB-14 / E2 角色亮度闭区间（零豁免） | 全体受检主角与 NPC **`0.60 ≤ 躯干/地面 ≤ 0.85`** | 顾街面 **`0.726`**、顾院内 **`0.629`**；沈 **`0.710`**；裴 **`0.712`**；货郎 NPC **`0.769`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| D1/D2 主衣色相保真与墨线双影 | 色相差 `≤ 12°`；饱和保留 `≥ 0.80×`；异色斑 `≤ 2%`；镂空 `== 0`；墨线+压暗 `≥ 8/255` | 顾色相 **`195.5° / 195.4°`**（偏差 `2.1°`）；异色斑 **`0.00%`**；全员 `opaque_pinhole_px = 0`；墨线 **`≥ 80.0%`**、接触影 `24.9–33.8` / 方向影 `9.7–18.8` | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 接地与石拱桥高度 | 跨桥行走高度误差与鞋底高度不退化 | 桥面误差 **`0.000 m`**；鞋底最低高度 **`+0.002 m`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 桌面帧时间对比（软件 GL `llvmpipe`） | 不比旧版基线慢超过 `+10%` | 旧版 `2263.70 ms`，手绘合成 `1625.26 ms`，变化 **`-28.2%`**（硬件 GPU 与 WebGL 实机帧率：**未验证**） | 通过（软件 GL） | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 单区域包体增量与双模式 Web 包体 | 单区增量 `≤ 6.0 MB`；双模式 Web 总包 `< 91 MiB` | 单区 `.pck` 增量 **`5,780,816 B` (`5.513 MiB / 5.781 MB <= 6.0 MB`)**；运行时目录 `5,963,894 B`；Web `.pck + .wasm = 90.09 MiB < 91 MiB` | 通过 | `assets_src/painted_bg/tingyu_town/qa/pck_size_gate.json` |
| 资产清单与 E2E 全量门禁 | `manifest_guard.py --check`、`run_all_checks.py`（Tier 1–4）与零第三方图像 | **`430` 项**资产 SHA-256 校验通过；Tier 1 (`91/91`) + Tier 2 (`92/92`) + Tier 3 (`21/21`) = **`204/204 PASS`**，Tier 4 **`13/13 PASS`**；`third_party_inputs_used = false` | 通过 | `assets_src/painted_bg/tingyu_town/gen/gen_log.jsonl` |

---

## 4. 审核人 R3 复审打分表

> [!NOTE]
> **打分与签收归属说明**：本表第 3 列 **`本轮复审分数 (1–5)`**（`4 / 5 / 4 / 5 / 4 / 4`）、**`F4` 保留顾长青沉稳深青色确认** 及 **`R3 通过` 签收结论**，均系 **审核人本人于 `2026-12-07` 基于 `R3` 审核包独立打分与签收**；第 4 列 **`实施技术复核附注（非评审人原话）`** 仅记录代码门禁 `f004d6e` 在合流 4 项修复与技术复核后对应的客观实测数据，不代表评审人逐字评语。

| 问题 | 首轮参考分 | 本轮复审分数 (1–5) | 实施技术复核附注（非评审人原话） |
|---|---|---|---|
| 1. 第一眼，这像一款正经上架的游戏吗？ | 3 | **4** | `f004d6e` 复核下西北两户民居屋顶/间距顺理成章、待机双脚 240 帧稳稳落石板、H1 植被剪影零碎洞 |
| 2. 和标题画面是同一种风格吗？ | 3 | **5** | 西北 Patch K 与演武空地保持与《千里江山》宋明矿物色板及工笔青绿润墨基调一致 |
| 3. 有没有一眼看出来“假”或“崩”的地方？（有就圈出来） | 2 | **4** | `f004d6e` 技术复核通过：H1 植被退回纯净 `card` 零镂空（`CP8` `0 px`）、H2 强校验 28 张最新截图、西北民居/茶寮留足 `>40px` 空隙、`G1` 34 遮挡物 `755` 点 `IoU 0.995`（`mismatch=0`）、`G2` 正堂石阶 `0 px`、待机 `0.00mm` 漂移；**注：静帧核验与软件 GL 探针不替代 `R4` 硬件 GPU 实机动态走位、打桩与 `≥ 30 fps` 实时帧率验收** |
| 4. 能看清哪里能走、哪里是墙吗？ | 5 | **5** | 青石路界（`0.78 px`）、6 栋民居 2D 碰撞墙（`0.57 px`）、演武空地木栏与门楼敞开门洞清晰一致 |
| 5. 角色是否清楚，是否像站在场景里？（R3、R4 适用） | 2 | **4** | 保留 `F4` 沉稳深青主衣方向（街面 `0.726 / 195.5°`、院内 `0.629`），叠加 2-bone 待机锁足与 `2.20 mm` 鞋底贴地、沈 `0.710` / 裴 `0.712` / 货郎 `0.769` 零豁免通过 |
| 6. 和《永恒之柱》《极乐迪斯科》这类游戏相比，档次差距大吗？（只做人工对比，不入库） | 3 | **4** | 静态合成质感已由审核人签收通过，演武木桩与接地修复已合流至 `f004d6e`，正进入 `R4` 硬件 GPU `≥ 30 fps` 动态实机与帧率终审 |

- **签收结论（审核人 · 2026-12-07 R3 / 2026-12-08 R4）**：**通过（`R3 已签收` · `R4 验收通过` · 最终裁决：`Go`）**——审核人 R3 打分前 4 项平均分 **`4.50 ≥ 4.0`**，第 5 项角色融画 **`4`** 分，`F4` 审核定稿保留沉稳深青色；经 `f004d6e` 补齐 `H1/H2`、西北民居、演武空地 3 木桩与待机锁足接地验证后，审核人已于 `2026-12-08` 完成 R4 实机预览核验并拍板 **`Go`**（详见 [`R4-dynamic-and-gonogo.md`](R4-dynamic-and-gonogo.md)）。

