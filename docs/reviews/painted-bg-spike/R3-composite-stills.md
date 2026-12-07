# R3 审核记录：第 11–12 节三轮复审返修（D1 逐像素贴图保真/深青辨识色 + D2 零豁免门禁 + D3 东南民居重画 + D4 六民居实走碰撞）

- **当前节点状态**：**`R3 返修中（四分支已合流，待审核人打分签收）`**（在审核人按 6 题评分表给出前 4 项均分 `≥ 4.0` 前，绝不标为“R3 已签收”，亦不提前提交 R4 终审）
- **所属分支与四分支合流链**：
  - `codex/painted-bg-docs`（[Draft PR #53](https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/53) @ `4becb20`）
  - `codex/painted-bg-tools`（[Draft PR #54](https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/54) @ `b995ff9`）
  - `codex/painted-bg-runtime`（[Draft PR #56](https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/56) @ `9c4c2f7`）
  - `codex/painted-bg-tingyu-assets`（[Draft PR #57](https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/57)，代码门禁基准 `16712c8`；由 `build_review_page.py` 自动执行四分支 `git merge-base --is-ancestor` 强制校验）
- **前置状态**：`R0`（候选 04）、`R1`（`composition_01` + `sun_dir = [0.4557, -0.7547, 0.4719]`）、`R2`（`4 / 5 / 4 / 5 / N/A / 4`）已签收；`R3` 待审核人复审打分签收。
- **关于此前 R3-02 / R3-06 出现过青色半透明人形的说明（第 12.2 节）**：早期截图中个别同伴坐标擦碰到了门楼飞檐或竹丛遮挡蒙版外缘，触发了双视口被挡剪影层（半透明青灰轮廓）；将该同伴站位微调回开阔院心/青石路心后，非遮挡机位恢复 `alpha = 1.0` 完整多部位着色，仅真实穿门遮挡机位（`R3-04`）显示半透明遮挡剪影。
- **定稿底图**：`project/assets/painted_bg/tingyu_town/backdrop.png`（`2400×1400`，无损导入 `compress/mode=0, detect_3d/compress_to=0, mipmaps/generate=true`）
- **遮挡、交互高亮与动态数据**：`project/data/painted_bg/tingyu_town.json` + `project/assets/painted_bg/tingyu_town/masks/*.png`（36 张建筑/树木遮挡蒙版 + 7 张静止交互物高亮蒙版 + `interact_id_lut.png` + 3 张水波/灯火/树冠动态蒙版）
- **在线核验页**：https://god-of-ppt.github.io/chenyuan-xianxia/painted-bg-review.html

---

## 1. 第 11–12 节返修项（`D1`–`D4` 及 `§11 C3`）逐项闭环清单

| 编号 | 审查指出问题 | 本轮合流修复实现（代码门禁基准 `16712c8`） | 手绘合成画面实测结果 |
|---|---|---|---|
| **D1 (P0)** | 角色变成“单色纸人”，顾长青深青色偏移为浅蓝紫，脸手领带靴无法分辨 | 删除 `npr_wuxia_character.gdshader` 与 `procedural_actor_3d.gd` 中的整身单色覆盖（`painted_garment_tint`）及线性空间 `+0.03` 黑位乳白雾化；严格在线性↔sRGB 转换下执行 `逐像素原始 albedo_tex × 纯标量上衣暗部曝光曲线 × 纯标量顶点法线三阶色带 × 纯标量局部光`，深靴裤、墨发、暖褐皮带与素白中衣领口保持原色层次，`shadow_tint` 仅作用于暗部 `band0`（权重 `0.06 ≤ 0.30`），单次矿物饱和度收敛 `0.94×` | 顾长青恢复 **深青色主衣（街面 `196.1°`、院内 `195.4°`，色相差 `2.0°–2.3° ≤ 12°`）**；全体角色主衣色相差 **`0.0°–4.4° ≤ 12°`**；脸/手与主衣明度差 **`27.7–52.7 / 255 ≥ 15`**（色相差 **`21.9°–175.7° ≥ 20°`**）；同一布料分区内异色碎斑 **`0.00% ≤ 2.0%`** |
| **D2 (P0 / §11 C1-3)** | 饱和度闸门对 `npc_peddler` 特例豁免，文字绕过自动门禁 | 在设计文档与 `verify_painted_bg_runtime_gates.gd` 中统一将饱和度保真锚定于角色自身原始 `albedo_tex`（`garment_sat_retention ≥ 0.80`、`sat_rel_diff_vs_raw ≤ 0.20` 且 `char_primary_sat ≤ backdrop_comparable_sat × 1.20`），全体主角与 `npc_peddler` 调用**完全同一套无豁免 `_evaluate_actor_gate_pass` 谓词**，任一角色不达标直接追加 `failures` 令脚本退出码为 `1` | 饱和度保留率：顾 **`0.85×`**（院内 **`0.85×`**）、沈 **`0.92×`**、裴 **`0.82×`**、货郎 NPC **`0.98×`**（偏差 `1.5% ≤ 20%`，天然低彩 `0.034`），零豁免全数 `PASS` |
| **D3 (P1 / §11 C2)** | 东南民居（`1892, 1165`）叠层乱檐、屋顶橙色木棍、左侧白线框残影、右侧棕色无墨线块 | 以相邻南岸民居与 R0 自有风格锚点为参照，生成 `r3_patch_j_se_house.png`（`x=1620, y=840, w=640, h=480`）：重画为单层规整黛瓦硬山/悬山屋顶與暖象牙粉墙深灰褐墨线，扩大蒙版 `mask_patch_j_se_house.png` 彻底清除左侧白色幽灵线框残影（`x≈1670..1775`），将右侧无描边棕块重画为带深灰褐墨线的木棚圆木柴垛，重提 36 张遮挡蒙版并复核对齐 | `check_alignment.py --strict` 均值 **`1.07 px ≤ 4`**、P98 **`6.40 px ≤ 12`**、路界偏差 **`0.83 px ≤ 6`**；附 `1:1` 无损裁切图 `r3_closeup_06_se_house_1x.png` |
| **D4 (P1 / §11 C4-1)** | 6 栋民居移位后未同步 `qinglan_world.gd` 2D 碰撞，存在旧址幽灵空气墙与新屋穿墙风险 | 更新 `qinglan_world.gd` `_assemble_tingyu_town()`，移除 `(204, 542)` 与 `(428, 524)` 旧址圆形碰撞，按新白模 `id.png` 为全部 6 栋民居（`NW1 / WestMid / SW1 / SW2 / SW3 / SE`）、茶寮木桌与土地庙建立精确墙段碰撞；`check_alignment.py --strict` 实时解析 `qinglan_world.gd` 校验碰撞墙偏差；`verify_painted_bg_runtime_gates.gd` 新增 Gate 7 实走测试全部 6 栋民居 | 2D 碰撞墙对新白模均值偏差 **`0.39 px ≤ 8.0 px`**（最大 `12.0 px ≤ 24.0 px`）；实走受试 **`6` 栋**，旧址空气墙阻挡 **`0` 处**、新屋穿入核心区 **`0` 次**、卡死 **`0` 次** |
| **§11 C3** | 四分支合流缺少脚本自动祖先校验 | `build_review_page.py` 对 `docs / tools / runtime / assets` 四分支自动执行 `git merge-base --is-ancestor <branch> <build_sha>` 并校验门禁代码树零差异，任一缺失直接报错退出 | 四分支祖先校验自动通过并在核验页顶栏展示各分支 SHA |

---

## 2. 游戏内 1080p 合成静帧与局部无损核验清单

渲染环境：Godot 4.3-stable，`1920×1080`，`Camera2D.zoom = 1.0`，`gl_compatibility`（软件 OpenGL `llvmpipe`；**硬件 GPU 桌面端实时交互试玩与浏览器 WebGL 实机帧率：未验证**）。

| 编号 | 机位与测试场景 | 手绘背景合成静帧 | 旧版 3D 对照静帧 | 观测要点 |
|---|---|---|---|---|
| **R3-01** | 药庐门口主审机位 `Camera2D(1180, 700)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_01_yaolu_entrance_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_01_yaolu_entrance_legacy.png` | 三名主角与街面 NPC 逐像素多部位固有色（顾长青深青主衣/白领/褐带/深靴、沈清禾青绿医衫、裴昭米白劲装、货郎灰麻衣）、墨线、斜向阴影，以及右下重画单层东南民居 |
| **R3-02** | 药庐外院机位 `Camera2D(1360, 600)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_02_yaolu_courtyard_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_02_yaolu_courtyard_legacy.png` | 三名主角与周执事立于外院夯土，与工笔青铜丹炉、药肆木柜、弃置废丹药篓同框无材质割裂且无门楼遮挡误触发 |
| **R3-03** | 南岸石拱桥与漕河机位 `Camera2D(1240, 860)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_03_canal_bridge_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_03_canal_bridge_legacy.png` | 南北向石拱桥拱券与水面拱洞倒影，角色跨桥高度误差 `0.000 m`，南岸三栋差异化民居 |
| **R3-04** | 药庐门楼穿门遮挡剪影 `Camera2D(1180, 700)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_04_archway_silhouette_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_04_archway_silhouette_legacy.png` | 顾长青穿过门楼门洞（`1149, 664`），仅被挡部位叠加双视口半透明青灰剪影，门外同伴保持完整多部位固有色 |
| **R3-05** | 东北出口、土地庙与古碑 `Camera2D(1440, 540)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_05_north_exit_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_05_north_exit_legacy.png` | 殿后梯田竹径、东北菜畦田埂、土地庙、指路木牌、远景雨雾与不透明青苔篆刻引灵古碑 |
| **R3-06** | 东侧青石路、重画东南民居与暗巷 `Camera2D(1440, 820)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_06_east_fields_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_06_east_fields_legacy.png` | 三名主角沿东侧青石路通行，重画后的单层黛瓦东南民居（无左白残影、右附墨线木柴垛棚）、石敢当、灵草与暗巷药渣木桶 |

- **局部放大与 1:1 无损核验图**：
  - `r3_closeup_01_party_trio_2x.png`（整数 2× 无损放大，`D1`）：三名主角脸、手、发冠、素白内领、护腕、腰带、靴裤与主衣（裴昭米白、顾长青 `196.1°` 深青、沈清禾 `114.6°` 青绿）部位可辨核验
  - `r3_closeup_05_npc_and_party_1x.png`（1:1 原尺寸无损 PNG，`D1 / D2 / B.3`）：街面货郎 NPC（零特例豁免通过，保留青布巾帽、胡须面手、白领与灰麻布衣）与三主角非剪影不透明验证（`opaque_pinhole_px = 0`）
  - `r3_closeup_06_se_house_1x.png`（1:1 原尺寸无损 PNG，`D3`）：东南民居单层黛瓦重画、左侧白幽灵线框清除与右侧带墨线圆木柴垛棚无损核验
  - `r3_closeup_02_interactables_highlight_2x.png`（整数 2×）：丹炉（悬停）、药肆木柜（靠近）、弃置药篓（`Alt`）矿物描边泛光
  - `r3_closeup_03_arch_bridge_2x.png`（整数 2×）：南北向石拱桥拱券、水面拱洞倒影与跨桥接地
  - `r3_closeup_04_opaque_stele_2x.png`（整数 2×）：不透明青苔篆刻引灵古碑（零青光全息）

---

## 3. 手绘合成画面自动闸门实测数据（代码门禁基准 `16712c8` · 零豁免）

| 闸门项 | 门禁标准 | 最终手绘合成画面实测值 | 结果 | 原始数据文件 |
|---|---|---|---|---|
| 投影数学（3 机位 1080p） | 平均误差 ≤ `2/255`；边缘错位 ≤ `1 px` | 最大平均误差 **`0.715 / 255`**；最大边缘错位 **`0.034 px`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 轮廓与 2D 碰撞墙对齐（`--strict`） | 均值 ≤ `4 px`、P98 ≤ `12 px`；路界 ≤ `6 px`；2D 碰撞墙 ≤ `8 px` | 均值 **`1.07 px`**；P98 **`6.40 px`**；路界 **`0.83 px`**；2D 碰撞墙均值 **`0.39 px`**（最大 `12.0 px`） | 通过 | `assets_src/painted_bg/tingyu_town/qa/r3_alignment_report.json` |
| D4 六栋移位民居碰撞实走探针 | 6 栋实走 `0` 穿房、旧址 `(204,542)/(428,524)` `0` 空气墙阻挡 | 受试 **`6` 栋**；旧址空气墙 **`0`**；穿入核心区 **`0`**；卡死 **`0`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 5 检查点实玩遮挡与剪影 | 门楼前/穿门洞/院内檐下/古樟后/院墙前可见比与剪影正确 | 可见比 **`1.000 / 0.163 / 0.458 / 0.077 / 1.000`**；被挡点剪影像素 `149 / 78 / 180` | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| AB-14 角色亮度闭区间（零豁免） | 全体受检主角与 NPC **`0.60 ≤ 躯干/地面 ≤ 0.85`** | 顾街面 **`0.839`**、顾院内 **`0.719`**；沈 **`0.712`**；裴 **`0.712`**；货郎 NPC **`0.771`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| D1/D2 主衣色相保真与饱和度保留（零豁免） | 色相差 `≤ 12°`（顾主衣深青 `175°–228°`）；饱和保留 `≥ 0.80×`（偏差 `≤ 20%`） | 色相差 **`0.0°–4.4°`**（顾 **`196.1° / 195.4°`**）；饱和保留：顾 **`0.85×`**、沈 **`0.92×`**、裴 **`0.82×`**、货郎 **`0.98×`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| D1 部位可分辨（脸/手 vs 主衣，零豁免） | 1:1 渲染图脸手与主衣明度差 `≥ 15/255` 或色相差 `≥ 20°` | 明度差 **`27.7–52.7 / 255`**；色相差 **`21.9°–175.7°`**（皮肤采样 `105–184 px`） | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| D1/B.2 单衣服分区连续性 & B.3 零镂空 | 同一均匀布料分区内异色斑 `≤ 2.0%`；躯干内部镂空 `== 0` | 分区内异色斑 **`0.00%`**；全部主角与 NPC `opaque_pinhole_px = 0` | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| R3.1 墨线与双层暗影可见 | 外轮廓墨线存在；接触影与方向投影压暗 **`≥ 8/255`** | 墨线覆盖率 **`79.6%–93.3%`**；接触影 **`35.7–46.4 / 255`**；方向影 **`9.7–20.9 / 255`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 接地与石拱桥高度 | 跨桥行走高度误差与鞋底高度不退化 | 桥面误差 **`0.000 m`**；鞋底最低高度 **`+0.006 m`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 桌面帧时间对比（软件 GL `llvmpipe`） | 不比旧版基线慢超过 `+10%` | 旧版 `2500.05 ms`，手绘合成 `1382.36 ms`，变化 **`-44.71%`**（硬件 GPU 与 WebGL 实机帧率：**未验证**） | 通过（软件 GL） | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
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
