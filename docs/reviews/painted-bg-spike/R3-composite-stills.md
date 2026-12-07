# R3 审核记录：第 11–13 节复审返修（E1 遮挡边缘零误触发与逐像素剪影 + E2 顾长青沉稳深青色 + D1–D4 全量闭环）

- **当前节点状态**：**`R3 返修中（四分支已合流，待审核人打分签收）`**（在审核人按 6 题评分表给出前 4 项均分 `≥ 4.0` 前，绝不标为“R3 已签收”，亦不提前提交 R4 终审）
- **所属分支与四分支合流链**：
  - `codex/painted-bg-docs`（[Draft PR #53](https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/53) @ `eb4b749`）
  - `codex/painted-bg-tools`（[Draft PR #54](https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/54) @ `ffde158`）
  - `codex/painted-bg-runtime`（[Draft PR #56](https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/56) @ `25bdd9e`）
  - `codex/painted-bg-tingyu-assets`（[Draft PR #57](https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/57)，代码门禁基准 `787b00a`；由 `build_review_page.py` 自动执行四分支 `git merge-base --is-ancestor` 与 `project/ tools/` 零差异强制校验）
- **前置状态**：`R0`（候选 04）、`R1`（`composition_01` + `sun_dir = [0.4557, -0.7547, 0.4719]`）、`R2`（`4 / 5 / 4 / 5 / N/A / 4`）已签收；`R3` 待审核人复审打分签收。
- **定稿底图**：`project/assets/painted_bg/tingyu_town/backdrop.png`（`2400×1400`，无损导入 `compress/mode=0, detect_3d/compress_to=0, mipmaps/generate=true`）
- **遮挡、交互高亮与动态数据**：`project/data/painted_bg/tingyu_town.json` + `project/assets/painted_bg/tingyu_town/masks/*.png`（36 张建筑/树木遮挡蒙版 + 7 张静止交互物高亮蒙版 + `interact_id_lut.png` + 3 张水波/灯火/树冠动态蒙版）
- **在线核验页**：https://god-of-ppt.github.io/chenyuan-xianxia/painted-bg-review.html

---

## 1. 第 13 节返修项（`E1`–`E2`）与前序 `D1`–`D4` 逐项闭环清单

| 编号 | 审查指出问题 | 本轮合流修复实现（代码门禁基准 `787b00a`） | 手绘合成画面实测结果 |
|---|---|---|---|
| **E1 (P1 必改)** | 玩家在实机行走靠近墙边、门柱边、树边、竹边即误触发青色半透明剪影（此前仅靠移开角色站位掩盖） | 1) 全量非桥梁 `"mesh"` 3D 代理绑定各自 `masks/<id>.png`（含主画面投影与 `SilBlackMesh_*`）；2) 药庐院墙（`yaolu_wall_0..4`）由外挑压顶 3D 方盒改为贴合手绘墙根的 24 段竖立卡，实体建筑/院墙底线内缩 `-5.5 px` 排序裕量并下延底裙覆盖手绘墙脚；3) 树冠与竹丛建立抛物线侧翼底线收敛，消除高悬侧枝对侧旁行人的误遮挡；4) 双遮罩 `SubViewport` 升级至 `1/2` 分辨率（`960×540`）并同步主骨骼网格，2D 合成 `stage_silhouette_composite_2d.gdshader` 增加逐像素 `1.0 - smoothstep(0.20, 0.46, vis_m)` 防渗色守卫；5) 实玩遮挡门禁由 5 点扩充至 **8 检查点** | **8/8 检查点全通过**：`06_wall_front_tight`（紧贴院墙 `(1500.4, 783.8)`，重叠 `455 vp-px`）剪影 **`0 px`**；`07_bamboo_side_tight`（紧贴竹丛侧 `(1560.6, 1040.6)`，重叠 `152 vp-px`）剪影 **`0 px`**；`08_willow_half_behind`（垂柳后半身遮挡 `(1491.3, 1122.2)`）可见比 **`0.588`**、被挡剪影 `224 vp-px`（差值 `37.65/255`），**未遮挡部位像素漂移 `0.00 / 255`**（严格逐像素剪影，绝不整身变青） |
| **E2 (视觉偏好闭环)** | 顾长青街面主衣亮度比 `0.839` 偏近上限 `0.85`，略显发亮，审核人选择压回 `~0.70–0.74` 沉稳深青色 | 在 `procedural_actor_3d.gd` 中将顾长青手绘模式上衣暗部曝光增益由 `2.60` 收敛至 `2.26`，同时在 `painted_backdrop_3d.gd` `sample_local_light_mult` 增加 `±2` 格开阔地面邻域防暗屋顶污染保护，确保街面沉稳深青色与浅色院内夯土同时居中达标 | 顾长青街面躯干/地面比由 `0.839` 降至 **`0.739`**（深青色 `196.7°`，与沈清禾 **`0.712`**、裴昭 **`0.712`** 视觉层次一致）；院内夯土比值 **`0.639 ≥ 0.62`**（深青 `195.9°`），饱和保留 **`0.85×`** |
| **D1 (P0)** | 角色变成“单色纸人”，脸手领带靴无法分辨 | 严格在线性↔sRGB 转换下执行 `逐像素原始 albedo_tex × 纯标量曝光 × 纯标量顶点法线三阶色带 × 纯标量局部光`，同步修正眼球 `npr_wuxia_eyeball.gdshader` 手绘模式，保留脸/手/发冠/白领/褐带/深靴完整层次 | 全体角色主衣色相差 **`0.0°–4.4° ≤ 12°`**；脸/手与主衣明度差 **`27.7–52.7 / 255 ≥ 15`**（色相差 **`21.9°–175.0° ≥ 20°`**）；分区内异色碎斑 **`0.00% ≤ 2.0%`** |
| **D2 (P0)** | 饱和度闸门对 `npc_peddler` 特例豁免 | 全体主角与 `npc_peddler` 调用**完全同一套无豁免 `_evaluate_actor_gate_pass` 谓词**（`sat_retention ≥ 0.80`、`sat_rel_diff_vs_raw ≤ 0.20`） | 饱和度保留率：顾 **`0.85×`**、沈 **`0.92×`**、裴 **`0.82×`**、货郎 NPC **`0.98×`**（偏差 `1.5% ≤ 20%`），零豁免全数 `PASS` |
| **D3 (P1)** | 东南民居（`1892, 1165`）叠层乱檐、左白残影、右无墨线棕块 | 重画为单层黛瓦坡顶、清除左侧白色线框残影、右侧重画为带深灰褐墨线的木柴垛棚并重提 36 张遮挡蒙版 | `check_alignment.py --strict` 均值 **`1.07 px ≤ 4`**、P98 **`6.40 px ≤ 12`**、路界偏差 **`0.83 px ≤ 6`** |
| **D4 (P1)** | 6 栋移位民居 2D 碰撞同步与实走验证 | 更新 `qinglan_world.gd` 墙段碰撞并执行 Gate 7 实走探针 | 2D 碰撞墙偏差 **`0.39 px ≤ 8.0 px`**；实走 **`6` 栋**民居，`0` 旧址空气墙、`0` 穿房、`0` 卡死 |

---

## 2. 游戏内 1080p 合成静帧与局部无损核验清单

渲染环境：Godot 4.3-stable，`1920×1080`，`Camera2D.zoom = 1.0`，`gl_compatibility`（软件 OpenGL `llvmpipe`；**硬件 GPU 桌面端实时交互试玩与浏览器 WebGL 实机帧率：未验证**）。

| 编号 | 机位与测试场景 | 手绘背景合成静帧 | 旧版 3D 对照静帧 | 观测要点 |
|---|---|---|---|---|
| **R3-01** | 药庐门口主审机位 `Camera2D(1180, 700)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_01_yaolu_entrance_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_01_yaolu_entrance_legacy.png` | 顾长青沉稳深青主衣（`0.739` / `196.7°`）与沈清禾（`0.712`）、裴昭（`0.712`）、货郎（`0.771`）逐像素多部位固有色、墨线与斜向阴影 |
| **R3-02** | 药庐外院机位 `Camera2D(1360, 600)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_02_yaolu_courtyard_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_02_yaolu_courtyard_legacy.png` | 三名主角与周执事立于外院夯土（顾比值 `0.639`），与工笔青铜丹炉、药肆木柜、弃置药篓同框无材质割裂且墙檐零边缘误触发 |
| **R3-03** | 南岸石拱桥与漕河机位 `Camera2D(1240, 860)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_03_canal_bridge_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_03_canal_bridge_legacy.png` | 南北向石拱桥拱券与水面拱洞倒影，角色跨桥高度误差 `0.000 m`，南岸三栋差异化民居 |
| **R3-04** | 药庐门楼穿门逐像素剪影 `Camera2D(1180, 700)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_04_archway_silhouette_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_04_archway_silhouette_legacy.png` | 顾长青穿过门楼门洞（`1149, 664`），仅飞檐后上半身叠加青灰剪影，门洞内露出的长靴下摆与门阶前同伴严格保持 `alpha = 1.0` 原色 |
| **R3-05** | 东北出口、土地庙与古碑 `Camera2D(1440, 540)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_05_north_exit_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_05_north_exit_legacy.png` | 殿后梯田竹径、东北菜畦田埂、土地庙、指路木牌、远景雨雾与不透明青苔篆刻引灵古碑 |
| **R3-06** | 东侧青石路、重画东南民居与暗巷 `Camera2D(1440, 820)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_06_east_fields_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_06_east_fields_legacy.png` | 三名主角沿东侧青石路通行，重画后的单层黛瓦东南民居（无左白残影、右附墨线木柴垛棚）、石敢当、灵草与暗巷药渣木桶 |

- **局部放大与 1:1 无损核验图（含 E1 三项边缘遮挡实走证明）**：
  - `r3_closeup_01_party_trio_2x.png`（整数 2× 无损放大，`E2 & D1`）：三名主角脸、手、发冠、素白内领、护腕、腰带、靴裤与沉稳深青主衣（顾 `0.739` / `196.7°`、沈 `0.712` / `114.6°`、裴 `0.712`）核验
  - `r3_closeup_07_e1_wall_front_1x.png`（1:1 原尺寸无损 PNG，`E1 CP6`）：紧贴药庐南院墙前方 `(1500.4, 783.8)`（屏幕重叠 `455 vp-px`），剪影误触发 **`0 px`**、像素漂移 **`0.00/255`**
  - `r3_closeup_08_e1_bamboo_side_1x.png`（1:1 原尺寸无损 PNG，`E1 CP7`）：紧贴竹丛侧边 `(1560.6, 1040.6)`（屏幕重叠 `152 vp-px`），剪影误触发 **`0 px`**、像素漂移 **`0.00/255`**
  - `r3_closeup_09_e1_willow_half_1x.png`（1:1 原尺寸无损 PNG，`E1 CP8`）：半身位于沿河垂柳后方 `(1491.3, 1122.2)`，仅柳叶遮挡部位呈半透明青灰剪影（`224 vp-px`，差值 `37.65/255`），柳叶外露出的右臂下摆与长靴（可见比 `0.588`）保持不透明原色（漂移 **`0.00/255`**）
  - `r3_closeup_05_npc_and_party_1x.png`（1:1 原尺寸无损 PNG，`D1 / D2 / B.3`）：街面货郎 NPC 零豁免达标与主角团零镂空验证
  - `r3_closeup_06_se_house_1x.png`（1:1 原尺寸无损 PNG，`D3`）：东南民居单层黛瓦重画、左白残影清除与右侧墨线圆木柴垛棚核验
  - `r3_closeup_02_interactables_highlight_2x.png` / `r3_closeup_03_arch_bridge_2x.png` / `r3_closeup_04_opaque_stele_2x.png`（整数 2×）：静止交互物矿物高亮、石拱桥拱券倒影与不透明青苔引灵古碑

---

## 3. 手绘合成画面自动闸门实测数据（代码门禁基准 `787b00a` · 零豁免）

| 闸门项 | 门禁标准 | 最终手绘合成画面实测值 | 结果 | 原始数据文件 |
|---|---|---|---|---|
| 投影数学（3 机位 1080p） | 平均误差 ≤ `2/255`；边缘错位 ≤ `1 px` | 最大平均误差 **`0.715 / 255`**；最大边缘错位 **`0.034 px`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 轮廓与 2D 碰撞墙对齐（`--strict`） | 均值 ≤ `4 px`、P98 ≤ `12 px`；路界 ≤ `6 px`；2D 碰撞墙 ≤ `8 px` | 均值 **`1.07 px`**；P98 **`6.40 px`**；路界 **`0.83 px`**；2D 碰撞墙均值 **`0.39 px`**（最大 `12.0 px`） | 通过 | `assets_src/painted_bg/tingyu_town/qa/r3_alignment_report.json` |
| D4 六栋移位民居碰撞实走探针 | 6 栋实走 `0` 穿房、旧址 `(204,542)/(428,524)` `0` 空气墙阻挡 | 受试 **`6` 栋**；旧址空气墙 **`0`**；穿入核心区 **`0`**；卡死 **`0`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| **E1 8 检查点实玩遮挡与边缘零误触发** | 5 常规点 + 紧贴墙前(`CP6`)/紧贴竹侧(`CP7`) `0` 剪影 + 垂柳半遮(`CP8`)未挡区漂移 `≤ 0.5/255` | 可见比 **`1.000 / 0.160 / 0.447 / 0.089 / 1.000 / 1.000 / 1.000 / 0.588`**；`CP6`/`CP7` 误触发 **`0 px / 0 px`**；全部 8 点未挡区漂移 **`0.00 / 255`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| AB-14 / E2 角色亮度闭区间（零豁免） | 全体受检主角与 NPC **`0.60 ≤ 躯干/地面 ≤ 0.85`**（顾街面沉稳深青 `~0.70–0.75`） | 顾街面 **`0.739`**、顾院内 **`0.639`**；沈 **`0.712`**；裴 **`0.712`**；货郎 NPC **`0.771`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| D1/D2 主衣色相保真与饱和度保留（零豁免） | 色相差 `≤ 12°`（顾主衣深青 `175°–228°`）；饱和保留 `≥ 0.80×`（偏差 `≤ 20%`） | 色相差 **`0.0°–4.4°`**（顾 **`196.7° / 195.9°`**）；饱和保留：顾 **`0.85×`**、沈 **`0.92×`**、裴 **`0.82×`**、货郎 **`0.98×`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| D1 部位可分辨（脸/手 vs 主衣，零豁免） | 1:1 渲染图脸手与主衣明度差 `≥ 15/255` 或色相差 `≥ 20°` | 明度差 **`27.7–52.7 / 255`**；色相差 **`21.9°–175.0°`**（皮肤采样 `105–184 px`） | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| D1/B.2 单衣服分区连续性 & B.3 零镂空 | 同一均匀布料分区内异色斑 `≤ 2.0%`；躯干内部镂空 `== 0` | 分区内异色斑 **`0.00%`**；全部主角与 NPC `opaque_pinhole_px = 0` | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| R3.1 墨线与双层暗影可见 | 外轮廓墨线存在；接触影与方向投影压暗 **`≥ 8/255`** | 墨线覆盖率 **`79.6%–93.9%`**；接触影 **`26.0–34.2 / 255`**；方向影 **`10.5–20.6 / 255`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 接地与石拱桥高度 | 跨桥行走高度误差与鞋底高度不退化 | 桥面误差 **`0.000 m`**；鞋底最低高度 **`+0.006 m`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 桌面帧时间对比（软件 GL `llvmpipe`） | 不比旧版基线慢超过 `+10%` | 旧版 `2407.98 ms`，手绘合成 `1413.52 ms`，变化 **`-41.30%`**（硬件 GPU 与 WebGL 实机帧率：**未验证**） | 通过（软件 GL） | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 单区域包体增量（`.pck`） | 单区域增量 ≤ `6 MB` | 听雨镇手绘背景 + 蒙版 + JSON 增量 **`5.537 MiB`（`5.806 MB`）** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pck_size_gate.json` |
| 资产清单与溯源合规 | `manifest_guard.py --check`、零第三方图像输入 | `430` 项资产 SHA-256 校验通过；全部补画记录于 `gen_log.jsonl`，`third_party_inputs_used = false` | 通过 | `assets_src/painted_bg/tingyu_town/gen/gen_log.jsonl` |

---

## 4. 审核人 R3 复审打分表（待审核人填写拍板）

| 问题 | 首轮参考分 | 本轮复审分数 (1–5) | 批注 |
|---|---|---|---|
| 1. 第一眼，这像一款正经上架的游戏吗？ | 3 | 待填 | |
| 2. 和标题画面是同一种风格吗？ | 3 | 待填 | |
| 3. 有没有一眼看出来“假”或“崩”的地方？（有就圈出来） | 2 | 待填 | |
| 4. 能看清哪里能走、哪里是墙吗？ | 5 | 待填 | |
| 5. 角色是否清楚，是否像站在场景里？（R3、R4 适用） | 2 | 待填 | |
| 6. 和《永恒之柱》《极乐迪斯科》这类游戏相比，档次差距大吗？（只做人工对比，不入库） | 3 | 待填 | |
