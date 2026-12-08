# R3 评审记录：听雨镇游戏内合成静帧、F1–F3 / G1–G3 遮挡语义验证与零豁免门禁核验

- **评审节点**：`R3`（游戏内 1080p 合成静帧 & 第 14–16 节多轮复审 `F3 → F1 → F2` + `G1–G3` 技术复核）
- **当前状态**：**`R3 审核人已签收（2026-12-07 审核人打分 4 / 5 / 4 / 5 / 4 / 4 · 前 4 项均分 4.50 ≥ 4.0；F4 审核人确认保留沉稳深青色）· 代码门禁 47cbad5 G1–G3 技术复核通过 · 待 R4 硬件 GPU 实机验收`**
- **所属分支与四分支合流链**：
  - `codex/painted-bg-docs`（[Draft PR #53](https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/53) @ `8f88264`）
  - `codex/painted-bg-tools`（[Draft PR #54](https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/54) @ `55a7fb7`）
  - `codex/painted-bg-runtime`（[Draft PR #56](https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/56) @ `f1ccd16`）
  - `codex/painted-bg-tingyu-assets`（[Draft PR #57](https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/57)，代码门禁基准 `47cbad5`；由 `build_review_page.py` 自动执行四分支 `git merge-base --is-ancestor` 与 `project/ tools/` 零差异强制校验）
- **前置与后续状态**：`R0`（候选 04）、`R1`（`composition_01` + `sun_dir = [0.4557, -0.7547, 0.4719]`）、`R2`（`4 / 5 / 4 / 5 / N/A / 4`）、`R3`（审核人于 `2026-12-07` 签收 `4 / 5 / 4 / 5 / 4 / 4`）均已通过；下一节点 `R4` 硬件 GPU `≥ 30 fps` 实机验收独立预览位于 https://god-of-ppt.github.io/chenyuan-xianxia/painted-bg-r4-preview/ 。
- **定稿底图**：`project/assets/painted_bg/tingyu_town/backdrop.png`（`2400×1400`，无损导入 `compress/mode=0, detect_3d/compress_to=0, mipmaps/generate=true`）
- **遮挡、交互高亮与动态数据**：`project/data/painted_bg/tingyu_town.json` + `project/assets/painted_bg/tingyu_town/masks/*.png`（34 项遮挡配置含 33 个非桥梁遮挡物与 1 座石拱桥 + 7 张静止交互物高亮蒙版 + `interact_id_lut.png` + 3 张水波/灯火/树冠动态蒙版）
- **在线核验页**：https://god-of-ppt.github.io/chenyuan-xianxia/painted-bg-review.html

---

## 1. 第 14–16 节返修项（`F3 → F1 → F2` + `G1–G3`）及前序 `E1–E2` / `D1–D4` 闭环清单

| 编号 | 审查指出问题 | 本轮合流修复实现（代码门禁基准 `47cbad5`） | 手绘合成画面实测结果 |
|---|---|---|---|
| **G1 (独立 3D 基准环形扫描)** | 前序仅在自检代理内闭环扫描且未按 2D 碰撞过滤墙内样本，无法检测网格代理高度或 3D 对齐误差 | 1) 对已对齐有 `zone_env_root` 节点的结构与植被全部改用掩膜+高程门控 `"proxy": "mesh"`（`wall`/`rockery`/`bridge` 设 `use_mask = false`），纯绘静止交互物用贴地 `"proxy": "card"`（修正 `interactable` `minf(by, sb - 6.5)`、`YaoluShop` `-36°` 与 `Stele` 框防路纹渗色）；2) `verify_painted_bg_runtime_gates.gd` 改为对 `33` 个非桥梁遮挡物先经 2D 碰撞与水域过滤（跳过 `313` 处墙内点），在全部 `743` 处可走点位跑 `F9` 关手绘（独立旧版 3D `roof_alpha=1.0`）vs 开手绘对照（`8 px` 误差带） | `reference_mode = "legacy_3d_ab"`；扫描 **`33` 个**遮挡物、**`743` 处**可走点位（其中 `543` 处有遮挡 A/B 样本）：**`mean_occluded_iou = 0.996`**（全样本 `0.997`），**`mismatch_count = 0`**（误报 `0` / 漏报 `0`） |
| **G2 (药庐正堂可走台阶剔除)** | 药庐正堂三层石阶属可走地面而非竖立遮挡物，旧网格代理将石阶误判为墙体导致上阶触发青色剪影 | 1) `extract_occluders.py` 在提蒙版阶段扣除可走台阶与低矮台基；2) `painted_projection.gdshader` 与剪影黑代理材质新增 `min_world_y` 高程门控，在 `YaoluMainHall3D` 丢弃 `v_world_pos.y <= 0.58 m`（双阶民居/土地祠/路标/亭阁 `<= 0.46 m`，并入树冠 `TownBamboo_6` 段落 `<= 1.65 m`）；3) 新增 `g2_yaolu_main_hall_steps_gate` 实走台阶 `(1260, 578)` 与 `(1300, 572)` 断言 | `(1260, 578)` 误触发 **`0 px`**（修前 `627 vp-px`），`(1300, 572)` 误触发 **`0 px`**（修前 `741 vp-px`），**`max_occluded_px = 0`**，冻结同帧漂移 **`0.00 / 255`**，进檐后方仍正常剪影 |
| **G3 (高差地形基线架构契约)** | 原投影公式仅隐含 `y=0` 平坦地形假设，直接扩至 `-5.8 m` 深壑/高台的青岚山道与苍木古窟会出错 | 1) 在 `30-tech-architecture-godot.md §7.1` 显式写入高差基线换算契约 `y_ground_map = y_painted_px + h * COS_PITCH / METERS_PER_PX` 及卡片锚点高度接入规则；2) `extract_occluders.py` 读取 `z_px` 通道 92 分位 `baseline_px` | 架构文档与提取脚本同步落盘；听雨镇起伏仅 `±0.055 m` 不影响现有精度，扩展至第 2/3 区的前置公式锁闭 |
| **F3 (文档先行与防回退)** | 4 份设计/计划文档仍写 5 检查点；旧版存在 `occlusion_5_checkpoints_gate` 镜像且需同步双模式 Web 包体预算口径 | 1) 移除 `occlusion_5_checkpoints_gate` 镜像与 `build_review_page.py` 回退（缺失 `E1/G1/G2` 即抛 `RuntimeError` 中止）；2) 文档先行更新 `30-tech-architecture-godot.md`、`painted-bg-spike.md` 与 `checks_w4_world_exports_scope.py`（无手绘区严格 `< 85 MiB`，双模式 `F9` 共存期按 `+6 MiB`/启用区核算且单区 `<= 6.0 MB`） | 门禁报告仅含 `occlusion_8_checkpoints_gate`、`g2_yaolu_main_hall_steps_gate` 与 `legacy_3d_ab` 环形扫描；`Tier 1–3` **`203/203 PASS`**，`Tier 4` **`13/13 PASS`** |
| **F1 (遮罩语义与真竹丛 CP7)** | 原 `town_bamboo_6.png` 实为垂柳东冠导致 `CP7` 语义错位 | `town_bamboo_6` 并入 `canal_willow_tree`，自动扣除相邻建筑/墙体屋檐，`CP7` 移至东南真手绘翠竹丛 **`town_bamboo_5`** 并生成 1:1 遮罩叠图证明 | `CP7`（`town_bamboo_5`）重叠 **`30.7% ≥ 25%`**，误触发 **`0 px`**，未挡漂移 **`0.00 / 255`** |
| **E1 / E2 / F4 / D1–D4** | 墙竹边缘剪影、顾长青融画明度、多部位固有色、NPC 零豁免、6 栋移位民居实走碰撞 | 双遮罩 `960×540` + `vis_m` 防渗色；保留 `F4` 审核定稿深青主袍并加入 `#f4-party-trio-2x` 直达；统一 `_evaluate_actor_gate_pass`；东南民居单层重画 | `CP6` 重叠 **`66.5%`** 误触发 **`0 px`**；`CP8` 遮挡 **`58.0%`**（可见比 `0.420`）漂移 **`0.00/255`**；顾街面 **`0.726`**（`195.6°`）、院内 **`0.629`**（`195.2°`）；沈 **`0.712`**、裴 **`0.712`**、货郎 **`0.771`**；6 栋民居 `0` 穿房 / `0` 空气墙 |

---

## 2. 游戏内 1080p 合成静帧与局部无损核验清单

渲染环境：Godot 4.3-stable，`1920×1080`，`Camera2D.zoom = 1.0`，`gl_compatibility`（软件 OpenGL `llvmpipe`；**硬件 GPU 桌面端实时交互试玩与浏览器 WebGL 实机帧率：未验证**）。

| 编号 | 机位与测试场景 | 手绘背景合成静帧 | 旧版 3D 对照静帧 | 观测要点 |
|---|---|---|---|---|
| **R3-01** | 药庐门口主审机位 `Camera2D(1180, 700)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_01_yaolu_entrance_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_01_yaolu_entrance_legacy.png` | `F4` 保留深青主衣方向（`47cbad5` 实测顾街面 `0.726 / 195.6°`，沈 `0.712`、裴 `0.712`、货郎 `0.771`）与逐像素多部位固有色、墨线、斜向阴影 |
| **R3-02** | 药庐外院、丹炉与正堂石阶 G2 机位 `Camera2D(1360, 600)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_02_yaolu_courtyard_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_02_yaolu_courtyard_legacy.png` | 三名主角与周执事立于外院夯土（顾比值 `0.629`），正堂三层石阶 `G2` 零误触发，与青铜丹炉、贴地 `-36°` 药肆木柜、药篓无割裂 |
| **R3-03** | 南岸石拱桥与漕河机位 `Camera2D(1240, 860)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_03_canal_bridge_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_03_canal_bridge_legacy.png` | 南北向石拱桥拱券与水面拱洞倒影，角色跨桥高度误差 `0.000 m`，南岸三栋差异化民居 |
| **R3-04** | 药庐门楼穿门逐像素剪影 `Camera2D(1180, 700)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_04_archway_silhouette_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_04_archway_silhouette_legacy.png` | 顾长青穿过门楼门洞，仅飞檐后上半身叠加青灰剪影，门洞内露出的长靴下摆与门阶前同伴严格保持 `alpha = 1.0` 原色 |
| **R3-05** | 东北出口、土地庙与古碑 `Camera2D(1440, 540)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_05_north_exit_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_05_north_exit_legacy.png` | 殿后梯田竹径、东北菜畦田埂、土地庙、指路木牌、远景雨雾与缩框去渗色的不透明青苔篆刻引灵古碑 |
| **R3-06** | 东侧青石路、重画东南民居与真竹丛 `Camera2D(1440, 820)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_06_east_fields_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_06_east_fields_legacy.png` | 重画后的单层黛瓦东南民居（无左白残影、右附墨线木柴垛棚）、东南真手绘翠竹丛 `town_bamboo_5`、石敢当与暗巷药渣木桶 |

- **局部放大与 1:1 无损核验图（含 `F4`、`E1/F1`、`G1` 独立 A/B 与 `G2` 正堂石阶对比图）**：
  - `r3_closeup_01_party_trio_2x.png`（整数 2× 无损放大，`F4 / E2 / D1`，页面锚点 `#f4-party-trio-2x`）：三名主角脸、手、发冠、素白内领、护腕、腰带、靴裤与顾长青沉稳深青主衣（`F4` 确认保留深青色；`47cbad5` 实测 `0.726 / 195.6°`）核验
  - `r3_closeup_07_e1_wall_front_1x.png`（1:1 原尺寸无损 PNG，`E1/F3 CP6`）：紧贴药庐南院墙 `yaolu_wall_3` 前方 `(1500.4, 783.8)`（重叠率 `66.5% ≥ 25%`），剪影误触发 **`0 px`**、同帧未挡漂移 **`0.00/255`**
  - `r3_closeup_08_e1_bamboo_side_1x.png`（1:1 原尺寸无损 PNG，`F1 CP7`）：紧贴真手绘竹丛 `town_bamboo_5` 侧前方 `(2206.6, 1163.7)`（重叠率 `30.7% ≥ 25%`），剪影误触发 **`0 px`**、同帧未挡漂移 **`0.00/255`**
  - `r3_closeup_09_e1_willow_half_1x.png`（1:1 原尺寸无损 PNG，`E1/F3 CP8`）：半身位于沿河垂柳 `canal_willow_tree` 后方（重叠率 `76.7% ≥ 25%`，被遮挡 `58.0% ∈ [30%, 70%]`，可见比 `0.420`），冻结同一 3D/2D 帧关闭剪影对比未挡像素漂移 **`0.00/255`**
  - `r3_closeup_10_f1_bamboo_mask_overlay_1x.png`（1:1 底图遮罩叠图，`F1`）：左为合并原误标 `town_bamboo_6` 后的 `canal_willow_tree.png`，右为真手绘竹丛 `town_bamboo_5.png` 及 `CP7` 脚底落点
  - `r3_closeup_11_f2_ring_scan_map_1x.png`（`2400×1400` 1:1 全镇诊断图，`G1`）：全部 `33` 个非桥梁遮挡物 `16×2` 独立 3D `F9` A/B 环形扫描图（跳过 `313` 墙内点，实测 `743` 可走点位，`mean_occluded_iou = 0.996`，不一致点 `0`）
  - `r3_closeup_12_g2_hall_steps_1x.png`（`996×784` 1:1 实机 2×2 前后对比图，`G2`）：药庐正堂三层可走台阶 `(1260, 578)` 与 `(1300, 572)` 修前误触发 `627 / 741 vp-px` 青色剪影 vs `47cbad5` 修后 `0 / 0 px` 无损对比
  - `r3_closeup_05_npc_and_party_1x.png` / `r3_closeup_06_se_house_1x.png` / `r3_closeup_02_interactables_highlight_2x.png` / `r3_closeup_03_arch_bridge_2x.png` / `r3_closeup_04_opaque_stele_2x.png`

---

## 3. 手绘合成画面自动闸门实测数据（代码门禁基准 `47cbad5` · 零豁免）

| 闸门项 | 门禁标准 | 最终手绘合成画面实测值 | 结果 | 原始数据文件 |
|---|---|---|---|---|
| 投影数学（3 机位 1080p） | 平均误差 ≤ `2/255`；边缘错位 ≤ `1 px` | 最大平均误差 **`0.715 / 255`**；最大边缘错位 **`0.034 px`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 轮廓与 2D 碰撞墙对齐（`--strict`） | 均值 ≤ `4 px`、P98 ≤ `12 px`；路界 ≤ `6 px`；2D 碰撞墙 ≤ `8 px` | 均值 **`1.07 px`**；P98 **`6.4 px`**；路界 **`0.83 px`**；2D 碰撞墙均值 **`0.38 px`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/r3_alignment_report.json` |
| D4 六栋移位民居碰撞实走探针 | 6 栋实走 `0` 穿房、旧址 `(204,542)/(428,524)` `0` 空气墙阻挡 | 受试 **`6` 栋**；旧址空气墙 **`0`**；穿入核心区 **`0`**；卡死 **`0`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| **E1 / F1 / F3 8 检查点实玩遮挡门禁** | 5 常规点 + `CP6` 墙前 / `CP7` 真竹丛侧（重叠率 `≥ 25%`、脚底在基线前/侧、`0` 剪影）+ `CP8` 垂柳半遮（遮挡率 `[30%, 70%]`、冻结同帧未挡漂移 `≤ 0.5/255`） | 可见比 **`1.000 / 0.160 / 0.529 / 0.143 / 1.000 / 1.000 / 1.000 / 0.420`**；`CP6` 重叠 **`66.5%`** / `CP7`(`town_bamboo_5`) 重叠 **`30.7%`** 误触发均 **`0 px`**；`CP8` 遮挡率 **`58.0%`**；全部 8 点同帧未挡漂移 **`0.00 / 255`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| **G2 药庐正堂三层石阶实走门禁** | `(1260, 578)` 与 `(1300, 572)` 2D 可行走、剪影 `== 0 px`、同帧漂移 `≤ 0.5/255` | `(1260, 578)` 与 `(1300, 572)` 误触发均 **`0 px`**（`max_occluded_px = 0`），同帧漂移 **`0.00 / 255`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| **G1 独立 3D 基准 `16×2` 自动化环形扫描** | 全非桥遮挡物 `16×2` 环形过滤 2D 墙内点后跑 `F9` 旧版 3D vs 手绘 A/B：`IoU ≥ 0.80`（8 px 带）且 **`mismatch_count == 0`** | 扫描 **`33` 个**遮挡物，跳过 `313` 墙内点，实测 **`743` 处**可走点（有遮挡 A/B **`543` 处**）：**`mean_occluded_iou = 0.996`**（全样本 `0.997`），**`mismatch_count = 0`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| AB-14 / E2 角色亮度闭区间（零豁免） | 全体受检主角与 NPC **`0.60 ≤ 躯干/地面 ≤ 0.85`** | 顾街面 **`0.726`**、顾院内 **`0.629`**；沈 **`0.712`**；裴 **`0.712`**；货郎 NPC **`0.771`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| D1/D2 主衣色相保真与饱和度保留（零豁免） | 色相差 `≤ 12°`（顾主衣深青 `175°–228°`）；饱和保留 `≥ 0.80×`（偏差 `≤ 20%`） | 顾色相 **`195.6° / 195.2°`**；饱和保留：顾 **`0.85×`**、沈 **`0.92×`**、裴 **`0.82×`**、货郎 **`0.98×`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| D1 部位可分辨 & B.2/B.3 零碎斑零镂空 | 脸手与主衣明度差 `≥ 15/255` 或色相差 `≥ 20°`；异色斑 `≤ 2.0%`；镂空 `== 0` | 明度差 **`27.7–52.7 / 255`**；分区内异色斑 **`0.00%`**；全部主角与 NPC `opaque_pinhole_px = 0` | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| R3.1 墨线与双层暗影可见 | 外轮廓墨线存在；接触影与方向投影压暗 **`≥ 8/255`** | 墨线覆盖率 **`≥ 79.6%`**；接触影 `26.0–33.8` / 方向影 `9.7–20.7`（全部 **`≥ 9.7 / 255`**） | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 接地与石拱桥高度 | 跨桥行走高度误差与鞋底高度不退化 | 桥面误差 **`0.000 m`**；鞋底最低高度 **`+0.006 m`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 桌面帧时间对比（软件 GL `llvmpipe`） | 不比旧版基线慢超过 `+10%` | 旧版 `2352.23 ms`，手绘合成 `2207.67 ms`，变化 **`-6.15%`**（硬件 GPU 与 WebGL 实机帧率：**未验证**） | 通过（软件 GL） | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 单区域包体增量与双模式 Web 包体门禁 | 单区域增量 `≤ 6.0 MB`；双模式 Web 总包 `< 85 + 6×1 = 91 MiB` | 单区 `.pck` 增量 **`5,806,343 B` (`5.537 MiB / 5.806 MB <= 6.0 MB`)**；运行时负载 `5,845,390 B`；Web `.pck + .wasm = 90.17 MiB < 91 MiB` | 通过 | `assets_src/painted_bg/tingyu_town/qa/pck_size_gate.json` |
| 资产清单与 E2E 全量门禁 | `manifest_guard.py --check`、`run_all_checks.py`（Tier 1–4）与零第三方图像 | **`428` 项**资产 SHA-256 校验通过；Tier 1–3 **`203/203 PASS`**、Tier 4 **`13/13 PASS`**；`third_party_inputs_used = false` | 通过 | `assets_src/painted_bg/tingyu_town/gen/gen_log.jsonl` |

---

## 4. 审核人 R3 复审打分表

> [!NOTE]
> **打分与签收归属说明**：本表第 3 列 **`本轮复审分数 (1–5)`**（`4 / 5 / 4 / 5 / 4 / 4`）、**`F4` 保留顾长青沉稳深青色确认** 及 **`R3 通过` 签收结论**，均系 **审核人本人于 `2026-12-07` 基于 `R3` 审核包独立打分与签收**；第 4 列 **`实施技术复核附注（非评审人原话）`** 仅记录代码门禁 `47cbad5` 在合流修复与 G1–G3 技术复核后对应的客观实测数据，不代表评审人逐字评语。

| 问题 | 首轮参考分 | 本轮复审分数 (1–5) | 实施技术复核附注（非评审人原话） |
|---|---|---|---|
| 1. 第一眼，这像一款正经上架的游戏吗？ | 3 | **4** | 工笔底图与 3D 角色多部位固有色、墨线与阴影层次在 `47cbad5` 复核下保持一致 |
| 2. 和标题画面是同一种风格吗？ | 3 | **5** | 与《千里江山》宋明矿物色板与工笔青绿润墨基调一致 |
| 3. 有没有一眼看出来“假”或“崩”的地方？（有就圈出来） | 2 | **4** | `47cbad5` 技术复核通过：`G1` 独立旧版 3D `F9` A/B 基准 `33` 遮挡物 `743` 可走环形点 `mean_occluded_iou = 0.996`（`mismatch_count = 0`）、`G2` 药庐正堂三层台阶 `(1260,578)/(1300,572)` `0 px` 误遮挡、`E1/F1` 8 检查点及 `6` 民居实走碰撞均通过；**注：静帧核验与 G1/G2 自动化环形扫描不替代 `R4` 硬件 GPU 实机动态走位与 `≥ 30 fps` 实时帧率验收** |
| 4. 能看清哪里能走、哪里是墙吗？ | 5 | **5** | 青石路界（`0.83 px`）、6 栋民居 2D 碰撞墙（`0.38 px`）与门楼敞开门洞一致 |
| 5. 角色是否清楚，是否像站在场景里？（R3、R4 适用） | 2 | **4** | 保留审核人 `F4` 签收的顾长青沉稳深青主衣方向（原确认 `0.739 / 196.7°`；`47cbad5` 实测街面 `0.726 / 195.6°`、院内 `0.629`），与沈 `0.712` / 裴 `0.712` / 货郎 `0.771` 零豁免通过 |
| 6. 和《永恒之柱》《极乐迪斯科》这类游戏相比，档次差距大吗？（只做人工对比，不入库） | 3 | **4** | 静态合成质感已由审核人签收通过，准予并正进入 `R4` 硬件 GPU `≥ 30 fps` 动态实机与帧率终审 |

- **签收结论（审核人 · 2026-12-07）**：**通过（`R3 已签收`）**——审核人打分前 4 项平均分 **`4.50 ≥ 4.0`**，第 5 项角色融画 **`4`** 分，`F4` 审核定稿保留沉稳深青色；经 `47cbad5` 补齐 `G1–G3` 技术复核后，仍需完成 **`R4` 硬件 GPU 实时动态实机与 `≥ 30 fps` 终审**方可做最终 `Go / No-Go` 拍板。
