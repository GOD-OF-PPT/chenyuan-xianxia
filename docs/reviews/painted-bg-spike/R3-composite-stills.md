# R3 审核记录：第 10 节二轮复审返修（R3.1 布料单色相/非剪影不透明 + R3.2 局部补画 + 四分支合流 `739c474`）

- **当前节点状态**：**`R3 返修中（四分支已合流，待审核人打分签收）`**（在审核人按 6 题评分表给出前 4 项均分 `≥ 4.0` 前，绝不标为“R3 已签收”，亦不提前提交 R4 终审）
- **所属分支与合流提交**：`codex/painted-bg-tingyu-assets` @ `739c474`（[Draft PR #57](https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/57)，已完整合流 `docs` [PR #53](https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/53) `c82be44` → `tools` [PR #54](https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/54) `3e21610` → `runtime` [PR #56](https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/56) `b425e8f`）
- **前置状态**：`R0`（候选 04）、`R1`（`composition_01` + `sun_dir = [0.4557, -0.7547, 0.4719]`）、`R2`（`4 / 5 / 4 / 5 / N/A / 4`）已签收；`R3 首轮` 参考分 `3 / 3 / 2 / 5 / 2 / 3`（未签收）。本轮按第 9–10 节确定性整改规范完成四分支合流、布料迷彩斑块根治、非剪影角色强制不透明与局部补画接缝精修，重新采集带 `_739c474` 溯源后缀的 6 机位 + 5 张放大图提交复审。
- **定稿底图**：`project/assets/painted_bg/tingyu_town/backdrop.png`（`2400×1400`，无损导入 `compress/mode=0, detect_3d/compress_to=0, mipmaps/generate=true`）
- **遮挡、交互高亮与动态数据**：`project/data/painted_bg/tingyu_town.json` + `project/assets/painted_bg/tingyu_town/masks/*.png`（36 张建筑/树木遮挡蒙版 + 7 张静止交互物高亮蒙版 + `interact_id_lut.png` + 3 张水波/灯火/树冠动态蒙版）
- **在线核验页**：https://god-of-ppt.github.io/chenyuan-xianxia/painted-bg-review.html

---

## 1. 第 9–10 节审查问题逐项闭环清单

| 编号 | 审查指出问题 | 本轮合流修复实现（`739c474`） | 手绘合成画面实测结果 |
|---|---|---|---|
| **B.2 (P0)** | 角色布料色带量化与低饱和放大产生“青绿/橙黄迷彩斑块” | `npr_wuxia_character.gdshader` 在绘制模式下禁用高频 `normal_tex`，色带仅对**平滑顶点法线 `N·L`** 做三阶量化后再乘回 `ALBEDO`；ORM `ao` 压暗权重封顶 `0.22 ≤ 0.30` 且移出阶梯阈值（消除 GLES3 `varying v_ao` 未定义行为）；`shadow_tint` 仅作用于 `N·L` 暗部阶梯（`band0`）；移除逐像素低彩分裂与色相放大，严守 `sat_ratio ≤ 1.0` | 主角与货郎 NPC 躯干布料色相标准差 **`0.0°–1.6° ≤ 18.0°`**，异色迷彩斑块占比 **`0.00% ≤ 2.0%`**；货郎灰麻布衣保持天然低彩（`0.064`） |
| **B.3 (P0)** | 非遮挡角色与氛围 NPC (`modulate.a = 0.96`) 触发 Bayer 抖动黑点镂空 | `procedural_actor_3d.gd` 在绘制模式下对存活可见角色（`al_c > 0.85`）强制写入 `alpha_mul = 1.0`，同步下调角色、眼球、随身挂件着色器抖动丢弃阈值至 `0.85–0.90`；半透明状态仅由双视口遮挡剪影层承担 | 全部主角与 `0.96` 透明度 NPC 躯干内部镂空噪点实测 **`0 px`**（附 `1:1` 无损 PNG 证明图 `r3_closeup_05_npc_and_party_1x.png`） |
| **P0-1.1 / 1.3 / 1.4** | 墨线、明度闭区间、宋明 LUT 饱和度对齐与斜向投影 | 反向外壳输出 `1.35 px` 深灰褐墨线（`#2C2623`）；输出端执行同参 `apply_song_ming_lut(warmth=1.0, sat_scale=0.88)`；挂载沿 `sun_dir` 拉长的椭圆暗影贴花 + 脚底接触影 | 躯干/地面比 **`0.667–0.810 ∈ [0.60, 0.85]`**；主色饱和度偏差 **`1.9%–15.1% ≤ 20%`**；墨线覆盖率 **`92.4%–97.7%`**；接触影 **`31.6–46.4/255`**，方向影 **`9.7–20.8/255`** |
| **P0-2a** | 静止 3D 交互物（含半透明青光石碑与 PR #55 5 项 `.glb`）画风撕裂 | PR #55 5 项运行时 `.glb` 移出 `project/assets/`；7 项静止交互物全部以工笔画法局部重画入 `backdrop.png`（引灵石碑改为不透明青苔篆刻石碑，关闭绘制模式 2D 青色八卦圈）；悬停/靠近/`Alt` 经 `interact_lut_tex` 渲染矿物描边泛光 | 见 `R3-01 / R3-02 / R3-05 / R3-06` 及 `r3_closeup_02`、`r3_closeup_04` |
| **P1-1..P1-4 & P2** | 6 民居同模亮灯、外圈空草地、石拱桥无拱券、左缘叠牌坊、茶寮前坪涂抹感 | 四分支合流于新白模后完成局部补画（含 `patch-g` 茶寮工笔碎石前坪、`patch-h` 药庐殿后梯田竹径、`patch-i` 西端青石街沿无缝延续、北引桥白雾光晕收敛），叠加湿石板微反光与远景雨雾 | `check_alignment.py --strict` 均值 **`0.91 px`**、P98 **`5.39 px`**、路界偏差 **`0.72 px`**；桥面高度误差 **`0.000 m`** |
| **§10.2 / §10.3.5** | 核验页图片缺少合流提交 SHA 溯源与手绘合成面门禁表 | `build_review_page.py` 为全部导出图片追加 `_739c474` 文件名后缀并在页眉与卡片展示合流 SHA，同时从 `pr_d_runtime_gates.json` 直出最终手绘合成画面门禁数值表 | 核验页全部资源均以 `_739c474.png` 命名并与页面卡片 SHA 一致 |

---

## 2. 游戏内 1080p 合成静帧与放大核验清单（合流构建 `739c474`）

渲染环境：Godot 4.3-stable，`1920×1080`，`Camera2D.zoom = 1.0`，`gl_compatibility`（软件 OpenGL `llvmpipe`；**硬件 GPU 桌面端实时交互试玩与浏览器 WebGL 实机帧率：未验证**）。

| 编号 | 机位与测试场景 | 手绘背景合成静帧 | 旧版 3D 对照静帧 | 观测要点 |
|---|---|---|---|---|
| **R3-01** | 药庐门口主审机位 `Camera2D(1180, 700)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_01_yaolu_entrance_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_01_yaolu_entrance_legacy.png` | 三名主角与街面 NPC 单色相工笔色带（零迷彩斑块）、零抖动镂空、深灰褐墨线、斜向椭圆投影，以及茶寮工笔前坪、差异化民居与散修地摊 |
| **R3-02** | 药庐外院机位 `Camera2D(1360, 600)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_02_yaolu_courtyard_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_02_yaolu_courtyard_legacy.png` | 三名主角立于外院开阔夯土，与工笔青铜丹炉、药肆木柜、弃置废丹药篓同框无材质割裂且无门楼飞檐误挡 |
| **R3-03** | 南岸石拱桥与漕河机位 `Camera2D(1240, 860)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_03_canal_bridge_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_03_canal_bridge_legacy.png` | 南北向石拱桥拱券与水面拱洞倒影、北引桥清晰石缝，角色跨桥高度误差 `0.000 m`，南岸三栋差异化民居 |
| **R3-04** | 药庐门楼穿门遮挡剪影 `Camera2D(1180, 700)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_04_archway_silhouette_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_04_archway_silhouette_legacy.png` | 顾长青穿过门楼门洞（`1149, 664`），仅被挡部位叠加双视口半透明青灰剪影 |
| **R3-05** | 东北出口、土地庙与古碑 `Camera2D(1440, 540)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_05_north_exit_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_05_north_exit_legacy.png` | 殿后梯田竹径、东北菜畦田埂、土地庙、指路木牌、远景雨雾与不透明青苔篆刻引灵古碑 |
| **R3-06** | 东侧青石路、东南民居与暗巷 `Camera2D(1440, 820)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_06_east_fields_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_06_east_fields_legacy.png` | 三名主角沿东侧青石路无遮挡通行，东侧田埂、石敢当、东南民居（白天熄灯）、青木灵叶丛与暗巷药渣木桶 |

- **局部放大与 1:1 无损核验图**：
  - `r3_closeup_01_party_trio_2x.png`（整数 2× 无损放大）：三名主角与 NPC 单色相三阶色带、墨线与斜向阴影（零迷彩碎斑）
  - `r3_closeup_05_npc_and_party_1x.png`（1:1 原尺寸无损 PNG）：街面货郎 NPC（天然低彩麻衣）与主角团非剪影不透明验证（`opaque_pinhole_px = 0`）
  - `r3_closeup_02_interactables_highlight_2x.png`（整数 2×）：丹炉（悬停）、药肆木柜（靠近）、弃置药篓（`Alt`）矿物描边泛光
  - `r3_closeup_03_arch_bridge_2x.png`（整数 2×）：南北向石拱桥拱券、水面拱洞倒影与跨桥接地
  - `r3_closeup_04_opaque_stele_2x.png`（整数 2×）：不透明青苔篆刻引灵古碑（零青光全息）

---

## 3. 手绘合成画面自动闸门实测数据（合流构建 `739c474`）

| 闸门项 | 门禁标准 | 最终手绘合成画面实测值 | 结果 | 原始数据文件 |
|---|---|---|---|---|
| 投影数学（3 机位 1080p） | 平均误差 ≤ `2/255`；边缘错位 ≤ `1 px` | 最大平均误差 **`0.795 / 255`**；最大边缘错位 **`0.038 px`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 轮廓对齐（`check_alignment.py --strict`） | 关键遮挡物均值 ≤ `4 px`、P98 ≤ `12 px`；可行走路界 ≤ `6 px` | 均值 **`0.91 px`**；P98 **`5.39 px`**；可行走路界偏差 **`0.72 px`**；门洞敞开 `true` | 通过 | `assets_src/painted_bg/tingyu_town/qa/r3_alignment_report.json` |
| 5 检查点实玩遮挡与剪影 | 门楼前/穿门洞/院内檐下/古樟后/院墙前可见比与剪影正确 | 可见比 **`1.000 / 0.163 / 0.458 / 0.077 / 1.000`**；被挡点剪影像素 `149 / 78 / 180` | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| R3.1 角色亮度闭区间（AB-14） | 三名主角与院内 **`0.60 ≤ 躯干/地面 ≤ 0.85`** | 顾街面 **`0.765`**、顾院内 **`0.667`**；裴 **`0.802`**；沈 **`0.810`**；货郎 NPC **`0.800`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| R3.1 角色饱和度匹配 | 主色与周边底图同类色相对偏差 **`≤ ±20%`** | 顾 **`15.1%`**（院内 **`5.4%`**）、裴 **`4.6%`**、沈 **`1.9%`**；货郎灰麻布衣保持低彩 `0.064` | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| B.2 布料单色相一致性 | 1:1 躯干布料色相标准差 `≤ 18.0°`、迷彩异色斑 `≤ 2.0%` | 色相标准差 **`0.0°–1.6°`**；迷彩异色斑占比 **`0.00%`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| B.3 非剪影角色不透明性 | 非遮挡存活角色（含 `0.96` 透明度 NPC）躯干内部镂空像素 `== 0` | 全部受检主角与 NPC `opaque_pinhole_px = 0` | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| R3.1 墨线与双层暗影可见 | 外轮廓墨线存在；接触影与方向投影压暗 **`≥ 8/255`** | 墨线覆盖率 **`92.4%–97.7%`**；接触影 **`31.6–46.4 / 255`**；方向影 **`9.7–20.8 / 255`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 接地与石拱桥高度 | 跨桥行走高度误差与鞋底高度不退化 | 桥面误差 **`0.000 m`**；鞋底最低高度 **`+0.006 m`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 桌面帧时间对比（软件 GL `llvmpipe`） | 不比旧版基线慢超过 `+10%` | 旧版 `2077.25 ms`，手绘合成 `1172.49 ms`，变化 **`-43.56%`**（硬件 GPU 与 WebGL 实机帧率：**未验证**） | 通过（软件 GL） | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 单区域包体增量（`.pck`） | 单区域增量 ≤ `6 MB` | 听雨镇手绘背景 + 蒙版 + JSON 增量 **`5.344 MiB`（`5.603 MB`）** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pck_size_gate.json` |
| 资产清单与溯源合规 | `manifest_guard.py --check`、零第三方图像输入 | `430` 项资产 SHA-256 校验通过；全部补画记录于 `gen_log.jsonl`，`third_party_inputs_used = false` | 通过 | `assets_src/painted_bg/tingyu_town/gen/gen_log.jsonl` |

---

## 4. 审核人 R3 二轮复审打分表（待审核人填写拍板）

| 问题 | 首轮参考分 | 二轮复审分数 (1–5) | 批注 |
|---|---|---|---|
| 1. 第一眼，这像一款正经上架的游戏吗？ | 3 | 待填 | |
| 2. 和标题画面是同一种风格吗？ | 3 | 待填 | |
| 3. 有没有一眼看出来“假”或“崩”的地方？（有就圈出来） | 2 | 待填 | |
| 4. 能看清哪里能走、哪里是墙吗？ | 5 | 待填 | |
| 5. 角色是否清楚，是否像站在场景里？（R3、R4 适用） | 2 | 待填 | |
| 6. 和《永恒之柱》《极乐迪斯科》这类游戏相比，档次差距大吗？（只做人工对比，不入库） | 3 | 待填 | |
