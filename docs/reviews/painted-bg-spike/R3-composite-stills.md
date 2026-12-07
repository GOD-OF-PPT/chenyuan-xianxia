# R3 评审记录：听雨镇游戏内合成静帧、F1–F3 遮挡语义/泛化验证与零豁免门禁核验

- **评审节点**：`R3`（游戏内 1080p 合成静帧 & 第 14–15 节七轮复审 `F3 → F1 → F2` + `F4` 闭环签收）
- **当前状态**：**`R3 已签收通过（审核人打分 4 / 5 / 4 / 5 / 4 / 4 · 前 4 项均分 4.50 ≥ 4.0；F4 确认保留 0.739 / 196.7° 沉稳深青色）`**
- **所属分支与四分支合流链**：
  - `codex/painted-bg-docs`（[Draft PR #53](https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/53) @ `eb8534d`）
  - `codex/painted-bg-tools`（[Draft PR #54](https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/54) @ `ca6c679`）
  - `codex/painted-bg-runtime`（[Draft PR #56](https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/56) @ `520ed21`）
  - `codex/painted-bg-tingyu-assets`（[Draft PR #57](https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/57)，代码门禁基准 `398dd28`；由 `build_review_page.py` 自动执行四分支 `git merge-base --is-ancestor` 与 `project/ tools/` 零差异强制校验）
- **前置与后续状态**：`R0`（候选 04）、`R1`（`composition_01` + `sun_dir = [0.4557, -0.7547, 0.4719]`）、`R2`（`4 / 5 / 4 / 5 / N/A / 4`）、`R3`（`4 / 5 / 4 / 5 / 4 / 4`）均已签收；下一节点 `R4` 硬件 GPU `≥ 30 fps` 实机验收独立预览位于 https://god-of-ppt.github.io/chenyuan-xianxia/painted-bg-r4-preview/ 。
- **定稿底图**：`project/assets/painted_bg/tingyu_town/backdrop.png`（`2400×1400`，无损导入 `compress/mode=0, detect_3d/compress_to=0, mipmaps/generate=true`）
- **遮挡、交互高亮与动态数据**：`project/data/painted_bg/tingyu_town.json` + `project/assets/painted_bg/tingyu_town/masks/*.png`（34 项遮挡配置含 33 个非桥梁遮挡物与 1 座石拱桥 + 7 张静止交互物高亮蒙版 + `interact_id_lut.png` + 3 张水波/灯火/树冠动态蒙版）
- **在线核验页**：https://god-of-ppt.github.io/chenyuan-xianxia/painted-bg-review.html

---

## 1. 第 14–15 节返修项（`F3 → F1 → F2`）及前序 `E1–E2` / `D1–D4` 闭环清单

| 编号 | 审查指出问题 | 本轮合流修复实现（代码门禁基准 `398dd28`） | 手绘合成画面实测结果 |
|---|---|---|---|
| **F3 (文档先行与防回退)** | 4 份设计/计划文档仍写 5 检查点；门禁 JSON 保留废弃 `occlusion_5_checkpoints_gate` 镜像且 `build_review_page.py` 允许静默回退 | 1) 同步更新 `20-art-bible.md`、`30-tech-architecture-godot.md`、`31-content-pipeline.md`、`painted-bg-spike.md`（写明紧贴边缘点全身遮罩与目标遮罩重叠率 `≥ 25%` + 脚底位于基线前/侧，半遮挡点遮挡率 `∈ [30%, 70%]` + 冻结同一 3D/2D 帧关闭剪影对比未挡像素漂移 `≤ 0.5/255`）；2) 移除 `occlusion_5_checkpoints_gate` 镜像字段；3) 移除 `build_review_page.py` 回退：缺失 8 点或环形扫描时直接显示 **`E1/F2 未测`** 并抛出 `RuntimeError` 中止发布 | 4 份文档与运行时门禁 100% 同步；门禁报告仅保留 `occlusion_8_checkpoints_gate` 与 `occluder_ring_scan_gate`；冻结同帧未挡像素漂移 **`0.00 / 255`** |
| **F1 (P0 遮罩语义与真竹丛 CP7)** | 原 `town_bamboo_6.png` 实为沿河垂柳东上侧柳冠（地面无竹竿），导致 `CP7` 实际测的是柳冠侧下方而非真竹丛 | 1) 逐张审计全部 `town_bamboo_*` 与树木遮罩：在 `extract_occluders.py` 手绘模式下将原 `town_bamboo_6` 并入 `canal_willow_tree`，剔除底图未绘制的旧白模 `yaolu_herb_rack`，并从全部 `tree`/`bamboo` 遮罩自动扣除相邻 `building`/`wall` 实体屋檐；2) 删除冗余 `town_bamboo_6.png` 与 `yaolu_herb_rack.png` 并同步 `asset-manifest.json`；3) 将 `CP7`（`07_bamboo_side_tight`）移至东南真手绘翠竹丛 **`town_bamboo_5`** 并生成 1:1 遮罩叠图证明 | `CP7` 实走至真竹丛 `town_bamboo_5` 侧前方 **`(2206.6, 1163.7)`**，全身与真竹丛遮罩重叠 **`256 vp-px`（重叠率 `48.7% ≥ 25%`）**，误触发剪影 **`0 px`**，未挡漂移 **`0.00 / 255`** |
| **F2 (P1 消除单点过拟合与全镇环形扫描)** | `00282a1` 对侧翼加 `minf(by, sb - 4.0)` 存在针对旧 `CP7` 的过拟合风险，缺少全地图遮挡物泛化检验 | 1) 移除 `minf(by, sb - 4.0)` 单点钳制，改为基于树冠/竹丛三维圆形树干接地中心线的侧翼平滑收敛规则；2) 仅对可穿行/桥下结构（`bridge`/`gatehouse`/`pavilion`）使用 3D 网格代理，实体围墙/假山/立柱统一使用贴地 24 段竖立卡（含山墙挑檐跳跃平滑与 `y=0` 投影基准修正）；3) 新增 Gate 2B `occluder_ring_scan_gate`：对全镇**全部非桥梁遮挡物**执行 **16 方向 × 2 半径（`10 px` / `25 px`）** 独立遮罩隔离环形扫描 | 全镇 **`33` 个**非桥梁遮挡物、共 **`1012` 处**有效环形探针点（前/侧方 `556` 处 + 后方重叠 `403` 处）：**误报 = `0`，漏报 = `0`**（`ring_scan_errors/` 异常截图数 = `0`） |
| **E1 (P1)** | 靠近墙边、门柱边、竹边误触发青色剪影 | 双遮罩 `SubViewport` `960×540` + 逐像素 `vis_m` 防渗色守卫 + 8 检查点门禁 | `CP6`（`yaolu_wall_3`，重叠率 **`65.5%`**）误触发 **`0 px`**；`CP8`（`canal_willow_tree`，重叠率 **`54.2%`**，遮挡率 **`40.3%`**）可见比 **`0.597`**，冻结同帧未挡漂移 **`0.00 / 255`** |
| **E2 & F4 (深青色视觉确认)** | 顾长青街面沉稳深青色（`0.739` / `196.7°`）需便于审核人一键定位复核 | 保留 `0.739`（`196.7°`）沉稳深青主袍，在核验页顶部增加 `#f4-party-trio-2x` 一键跳转按钮、可点击文件名直链，并在交付说明附上原图直达 URL | 顾街面 **`0.733`**（`196.5°`）、院内 **`0.635`**；沈 **`0.712`**；裴 **`0.712`**；货郎 **`0.771`** |
| **D1–D4 (P0/P1)** | 多部位固有色、NPC 零豁免、东南民居单层重画、6 栋移位民居碰撞实走 | 线性空间纯标量光影调制、统一 `_evaluate_actor_gate_pass`、东南民居单层黛瓦重画、Gate 7 实走探针 | 全员零豁免 `PASS`；对齐均值 **`1.07 px`**、P98 **`6.4 px`**；6 栋民居实走 `0` 穿房 / `0` 旧址空气墙 |

---

## 2. 游戏内 1080p 合成静帧与局部无损核验清单

渲染环境：Godot 4.3-stable，`1920×1080`，`Camera2D.zoom = 1.0`，`gl_compatibility`（软件 OpenGL `llvmpipe`；**硬件 GPU 桌面端实时交互试玩与浏览器 WebGL 实机帧率：未验证**）。

| 编号 | 机位与测试场景 | 手绘背景合成静帧 | 旧版 3D 对照静帧 | 观测要点 |
|---|---|---|---|---|
| **R3-01** | 药庐门口主审机位 `Camera2D(1180, 700)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_01_yaolu_entrance_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_01_yaolu_entrance_legacy.png` | 顾长青沉稳深青主衣（`0.733` / `196.5°`）与沈清禾、裴昭、货郎逐像素多部位固有色、墨线与斜向阴影 |
| **R3-02** | 药庐外院机位 `Camera2D(1360, 600)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_02_yaolu_courtyard_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_02_yaolu_courtyard_legacy.png` | 三名主角与周执事立于外院夯土（顾比值 `0.635`），与工笔青铜丹炉、药肆木柜、弃置药篓同框无材质割裂且墙檐零边缘误触发 |
| **R3-03** | 南岸石拱桥与漕河机位 `Camera2D(1240, 860)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_03_canal_bridge_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_03_canal_bridge_legacy.png` | 南北向石拱桥拱券与水面拱洞倒影，角色跨桥高度误差 `0.000 m`，南岸三栋差异化民居 |
| **R3-04** | 药庐门楼穿门逐像素剪影 `Camera2D(1180, 700)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_04_archway_silhouette_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_04_archway_silhouette_legacy.png` | 顾长青穿过门楼门洞，仅飞檐后上半身叠加青灰剪影，门洞内露出的长靴下摆与门阶前同伴严格保持 `alpha = 1.0` 原色 |
| **R3-05** | 东北出口、土地庙与古碑 `Camera2D(1440, 540)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_05_north_exit_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_05_north_exit_legacy.png` | 殿后梯田竹径、东北菜畦田埂、土地庙、指路木牌、远景雨雾与不透明青苔篆刻引灵古碑 |
| **R3-06** | 东侧青石路、重画东南民居与真竹丛 `Camera2D(1440, 820)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_06_east_fields_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_06_east_fields_legacy.png` | 重画后的单层黛瓦东南民居（无左白残影、右附墨线木柴垛棚）、东南真手绘翠竹丛 `town_bamboo_5`、石敢当与暗巷药渣木桶 |

- **局部放大与 1:1 无损核验图（含 F4 深青色确认、E1/F1 真竹丛遮罩证明与 F2 全镇环形扫描图）**：
  - `r3_closeup_01_party_trio_2x.png`（整数 2× 无损放大，`F4 / E2 / D1`，页面锚点 `#f4-party-trio-2x`）：三名主角脸、手、发冠、素白内领、护腕、腰带、靴裤与顾长青沉稳深青主衣（`0.733` / `196.5°`）核验
  - `r3_closeup_07_e1_wall_front_1x.png`（1:1 原尺寸无损 PNG，`E1/F3 CP6`）：紧贴药庐南院墙 `yaolu_wall_3` 前方 `(1500.4, 783.8)`（重叠率 `65.5% ≥ 25%`），剪影误触发 **`0 px`**、同帧未挡漂移 **`0.00/255`**
  - `r3_closeup_08_e1_bamboo_side_1x.png`（1:1 原尺寸无损 PNG，`F1 CP7`）：紧贴真手绘竹丛 `town_bamboo_5` 侧前方 `(2206.6, 1163.7)`（重叠率 `48.7% ≥ 25%`），剪影误触发 **`0 px`**、同帧未挡漂移 **`0.00/255`**
  - `r3_closeup_09_e1_willow_half_1x.png`（1:1 原尺寸无损 PNG，`E1/F3 CP8`）：半身位于沿河垂柳 `canal_willow_tree` 后方 `(1492.4, 1123.1)`（重叠率 `54.2% ≥ 25%`，被遮挡 `40.3% ∈ [30%, 70%]`），冻结同一 3D/2D 帧关闭剪影对比未挡像素漂移 **`0.00/255`**
  - `r3_closeup_10_f1_bamboo_mask_overlay_1x.png`（1:1 底图遮罩叠图，`F1`）：左为合并原误标 `town_bamboo_6` 后的 `canal_willow_tree.png`，右为真手绘竹丛 `town_bamboo_5.png` 及 `CP7` 脚底落点
  - `r3_closeup_11_f2_ring_scan_map_1x.png`（`2400×1400` 1:1 全镇诊断图，`F2`）：全部 `33` 个非桥梁遮挡物 `16×2` 环形扫描落点图（`1012` 点，误报 `0` / 漏报 `0`）
  - `r3_closeup_05_npc_and_party_1x.png` / `r3_closeup_06_se_house_1x.png` / `r3_closeup_02_interactables_highlight_2x.png` / `r3_closeup_03_arch_bridge_2x.png` / `r3_closeup_04_opaque_stele_2x.png`

---

## 3. 手绘合成画面自动闸门实测数据（代码门禁基准 `398dd28` · 零豁免）

| 闸门项 | 门禁标准 | 最终手绘合成画面实测值 | 结果 | 原始数据文件 |
|---|---|---|---|---|
| 投影数学（3 机位 1080p） | 平均误差 ≤ `2/255`；边缘错位 ≤ `1 px` | 最大平均误差 **`0.715 / 255`**；最大边缘错位 **`0.034 px`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 轮廓与 2D 碰撞墙对齐（`--strict`） | 均值 ≤ `4 px`、P98 ≤ `12 px`；路界 ≤ `6 px`；2D 碰撞墙 ≤ `8 px` | 均值 **`1.07 px`**；P98 **`6.4 px`**；路界 **`0.83 px`**；2D 碰撞墙均值 **`0.39 px`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/r3_alignment_report.json` |
| D4 六栋移位民居碰撞实走探针 | 6 栋实走 `0` 穿房、旧址 `(204,542)/(428,524)` `0` 空气墙阻挡 | 受试 **`6` 栋**；旧址空气墙 **`0`**；穿入核心区 **`0`**；卡死 **`0`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| **E1 / F1 / F3 8 检查点实玩遮挡门禁** | 5 常规点 + `CP6` 墙前 / `CP7` 真竹丛侧（重叠率 `≥ 25%`、脚底在基线前/侧、`0` 剪影）+ `CP8` 垂柳半遮（遮挡率 `[30%, 70%]`、冻结同帧未挡漂移 `≤ 0.5/255`） | 可见比 **`1.000 / 0.160 / 0.447 / 0.085 / 1.000 / 1.000 / 1.000 / 0.597`**；`CP6` 重叠 **`65.5%`** / `CP7`(`town_bamboo_5`) 重叠 **`48.7%`** 误触发均 **`0 px`**；`CP8` 遮挡率 **`40.3%`**；全部 8 点同帧未挡漂移 **`0.00 / 255`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| **F2 全遮挡物 `16×2` 自动化环形扫描** | 全部非桥梁遮挡物 × 16 方向 × 2 半径（`10 px`, `25 px`）：前/侧方 `0` 剪影（误报 `0`），后方重叠区必触发剪影（漏报 `0`） | 扫描 **`33` 个**非桥梁遮挡物、有效落点 **`1012` 处**（前/侧 `556` + 后方重叠 `403`）：**误报 = `0`，漏报 = `0`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| AB-14 / E2 角色亮度闭区间（零豁免） | 全体受检主角与 NPC **`0.60 ≤ 躯干/地面 ≤ 0.85`** | 顾街面 **`0.733`**、顾院内 **`0.635`**；沈 **`0.712`**；裴 **`0.712`**；货郎 NPC **`0.771`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| D1/D2 主衣色相保真与饱和度保留（零豁免） | 色相差 `≤ 12°`（顾主衣深青 `175°–228°`）；饱和保留 `≥ 0.80×`（偏差 `≤ 20%`） | 顾色相 **`196.5° / 195.5°`**；饱和保留：顾 **`0.86×`**、沈 **`0.92×`**、裴 **`0.82×`**、货郎 **`0.98×`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| D1 部位可分辨 & B.2/B.3 零碎斑零镂空 | 脸手与主衣明度差 `≥ 15/255` 或色相差 `≥ 20°`；异色斑 `≤ 2.0%`；镂空 `== 0` | 明度差 **`27.7–52.7 / 255`**；分区内异色斑 **`0.00%`**；全部主角与 NPC `opaque_pinhole_px = 0` | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| R3.1 墨线与双层暗影可见 | 外轮廓墨线存在；接触影与方向投影压暗 **`≥ 8/255`** | 墨线覆盖率 **`≥ 79%`**；接触影与方向影全部 **`≥ 10.5 / 255`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 接地与石拱桥高度 | 跨桥行走高度误差与鞋底高度不退化 | 桥面误差 **`0.000 m`**；鞋底最低高度 **`+0.006 m`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 桌面帧时间对比（软件 GL `llvmpipe`） | 不比旧版基线慢超过 `+10%` | 旧版 `4829.68 ms`，手绘合成 `2832.39 ms`，变化 **`-41.35%`**（硬件 GPU 与 WebGL 实机帧率：**未验证**） | 通过（软件 GL） | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 单区域包体增量（`.pck`） | 单区域增量 ≤ `6 MB` | 听雨镇手绘背景 + 蒙版 + JSON 增量 **`≤ 5.81 MB`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pck_size_gate.json` |
| 资产清单与溯源合规 | `manifest_guard.py --check`、零第三方图像输入 | **`428` 项**资产 SHA-256 校验通过；全部补画记录于 `gen_log.jsonl`，`third_party_inputs_used = false` | 通过 | `assets_src/painted_bg/tingyu_town/gen/gen_log.jsonl` |

---

## 4. 审核人 R3 复审打分表（已正式签收 · 2026-12-07）

| 问题 | 首轮参考分 | 本轮复审分数 (1–5) | 批注 |
|---|---|---|---|
| 1. 第一眼，这像一款正经上架的游戏吗？ | 3 | **4** | 工笔底图与 3D 角色多部位固有色、墨线与阴影层次统一 |
| 2. 和标题画面是同一种风格吗？ | 3 | **5** | 与《千里江山》宋明矿物色板与工笔青绿润墨基调一致 |
| 3. 有没有一眼看出来“假”或“崩”的地方？（有就圈出来） | 2 | **4** | `D1–D4`、`E1–E2`、`F1–F3` 全部闭环，全镇 `33` 遮挡物 `1,012` 点环形扫描 `0` 误报 / `0` 漏报 |
| 4. 能看清哪里能走、哪里是墙吗？ | 5 | **5** | 青石路界、6 栋民居碰撞墙与门楼敞开门洞清晰一致 |
| 5. 角色是否清楚，是否像站在场景里？（R3、R4 适用） | 2 | **4** | `F4` 确认保留顾长青街面 `0.739`（`196.7°`）沉稳深青主衣，与沈清禾/裴昭同梯队自然融画 |
| 6. 和《永恒之柱》《极乐迪斯科》这类游戏相比，档次差距大吗？（只做人工对比，不入库） | 3 | **4** | 整体质感达标，准予进入 `R4` 硬件 GPU `≥ 30 fps` 动态实机验收 |

- **签收结论**：**通过（`R3 已签收`）**——前 4 项平均分 **`4.50 ≥ 4.0`**，第 5 项角色融画 **`4`** 分，`F4` 正式定稿保留 `0.739`（`196.7°`）沉稳深青色，准予进入 **`R4` 动态实机与帧率终审**。
