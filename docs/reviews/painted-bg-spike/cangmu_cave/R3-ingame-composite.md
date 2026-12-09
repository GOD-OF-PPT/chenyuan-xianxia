# R3 评审记录：苍木灵枢古窟（`cangmu_cave`）游戏内 1080p 合成静帧与全量技术门禁

- **评审节点**：`R3`（遮罩提取与运行态入库 + 游戏内 1080p 实机合成 A/B 静帧 + 6 项运行时技术门禁 + `H2` 同批次清单校验）
- **当前状态**：**`已由审核人确认签收 R3（Signed Off 2026-12-08 — 批准进入苍木灵枢古窟 R4 动态试玩预览与 Go/No-Go 验收）`**
- **所属工作分支**：`codex/painted-bg-cangmu-cave`（[Draft PR #59](https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/59) · 代码门禁基准 SHA `505f790`）
- **前置节点**：`R0`（听雨镇全章锁定）、`R1`（`2026-12-08` 选定 `composition_04`，锁定 `sun_dir = [0.4557, -0.7547, 0.4719]` + 3 座青铜火盆局部暖光）、`R2`（`2026-12-08` 签收 `backdrop_graded_r2.png`，SHA-256 `13995492…`）
- **入库运行态资产**：
  - 底图：`project/assets/painted_bg/cangmu_cave/backdrop.png`（`2400×1400`，无损导入 `compress/mode=0, detect_3d/compress_to=0, mipmaps/generate=true`，`5.27 MB`）
  - 遮罩与配置：`project/data/painted_bg/cangmu_cave.json`（`12 KB`）+ `project/assets/painted_bg/cangmu_cave/masks/*.png`（19 项遮挡体蒙版：5 处实心盘根古木 `cave_root`、8 处石笋 `rockery`、3 座兽首青铜火盆 `prop`、八卦首领祭坛 `WolfKingStoneAltar3D` 均采用实心 `"mesh"` 代理，零镂空树叶面片；2 座不透明青莲引灵古碑 `stele_cave_mid` / `stele_wolf_altar` 采用 `"card"` 离线预计算遮挡 + 逐像素高亮蒙版 `interact_id_lut.png`；3 项叠加层含南窟灵泉水波、3 座青铜火盆暖光闪烁、地底无树冠摆动 `0 px`）
  - **单区运行态体积**：**`5.5 MB ≤ 6.0 MB`**（含 `.import` 索引）；`tools/manifest_guard.py` 校验 **486 / 486** 项 100% 通过。
- **在线独立审核页**：https://god-of-ppt.github.io/chenyuan-xianxia/cangmu-cave-review.html（`gh-pages @ 254a52a`，与听雨镇/青岚山道审核页及根路径正式 Web 版物理隔离）

---

## 1. 游戏内 1080p 实机合成静帧与 2× 局部无损核验清单（`505f790` H2 清单 14/14 强校验）

渲染环境：Godot 4.3-stable，`1920×1080`，`Camera2D.zoom = 1.0`，`gl_compatibility`（软件 OpenGL `llvmpipe`，隔离 `XDG_*` 目录；**硬件 GPU 桌面端实时交互试玩与浏览器 WebGL 实机帧率：尚未验证，留待 R4**）。

| 编号 | 机位与场景内容 | 手绘背景合成静帧 | 旧版 3D 同机位对照 | 核验要点 |
|---|---|---|---|---|
| **R3-01** | 西入口、双青铜火盆、活体毒棘墙与回环石门 `Camera2D(960, 860)` | `assets_src/painted_bg/cangmu_cave/qa/r3_stills/r3_01_west_entry_braziers_vine_painted.png` | `assets_src/painted_bg/cangmu_cave/qa/r3_stills/r3_01_west_entry_braziers_vine_legacy.png` | 活体 3D `barrier_vine` `(640, 1085)` 与 `shortcut_gate` `(490, 885)` 保持 3D 实时可见（焚毁/开启后零底图残影）；提亮枯藤材质后棕褐枝刺与暗红毒苞层次清楚；远角雾隐狼王锁定 15,000 面 `LOD0` |
| **R3-02** | 北侧潜行石室、巡逻守窟木傀与活体拾取物 `Camera2D(1040, 540)` | `assets_src/painted_bg/cangmu_cave/qa/r3_stills/r3_02_north_stealth_golem_painted.png` | `assets_src/painted_bg/cangmu_cave/qa/r3_stills/r3_02_north_stealth_golem_legacy.png` | 巡逻守窟木傀 `wood_golem` `(980, 430)` 与三主角自然进画；一次性拾取物 `herb_cave_stealth` `(835, 235)` 与 `chest_poxue_pendant` `(1125, 235)` 保留活体 3D 实时可见 |
| **R3-03** | 中枢云纹石阶、引灵古碑暖金高亮与南窟灵泉遗骸 `Camera2D(1220, 820)` | `assets_src/painted_bg/cangmu_cave/qa/r3_stills/r3_03_mid_stairs_stele_pool_painted.png` | `assets_src/painted_bg/cangmu_cave/qa/r3_stills/r3_03_mid_stairs_stele_pool_legacy.png` | 中枢石阶 `CaveMidStoneStairs` 归属地面代理（裴昭立于 `(1078, 912)` 高程 `0.2649 m` 误差 `0.000 m`，`occ = 0 px`）；`stele_cave_mid` 逐像素暖金描边紧贴碑廓（旧 3D 发光石碑隐藏）；南窟翠碧灵泉叠加微纹与活体 3D `ancient_remains` `(1310, 1165)` |
| **R3-04** | 雾隐狼王八卦古祭坛 `G2` 对峙与祭坛门前古碑高亮 `Camera2D(1440, 560)` | `assets_src/painted_bg/cangmu_cave/qa/r3_stills/r3_04_wolf_king_bagua_altar_painted.png` | `assets_src/painted_bg/cangmu_cave/qa/r3_stills/r3_04_wolf_king_bagua_altar_legacy.png` | `WolfKingStoneAltar3D` 启用 `G2` 八卦台坪片元丢弃（`min_world_y = 0.28 m`），三主角与 15,000 面高清雾隐狼王对峙零误剪影（`occ = 0 px`）；`AB-14` 比值顾 **`0.734`** / 沈 **`0.899`** / 裴 **`0.654`**，`T4-W1-01` 均亮度 **`0.318`** / 霓虹 **`0.0318%`** |
| **R3-05** | 八卦祭坛断柱、门前古碑与千年盘根古木遮挡专项 `Camera2D(1440, 560)` | `assets_src/painted_bg/cangmu_cave/qa/r3_stills/r3_05_root_pillar_occlusion_painted.png` | `assets_src/painted_bg/cangmu_cave/qa/r3_stills/r3_05_root_pillar_occlusion_legacy.png` | 顾长青立于南侧残柱后 `(1905, 668)` `occ=461 px / pin=0`、沈清禾立于门前古碑后 `(1654, 480)` `occ=420 px / pin=0`、裴昭立于盘根古木后 `(1435, 445)` 均呈现平滑青灰剪影且露出部分保持 `alpha = 1.0` |

- **4 张整数 2× 无损局部放大核验图（均受 `r3_capture_manifest.json` 校验）**：
  - `r3_closeup_01_wolf_king_bagua_2x.png`：八卦祭坛 `G2` 零误剪影、雾隐狼王 `LOD0` 高清毛发与三主角墨线/方向投影/接触影细节；
  - `r3_closeup_02_steles_highlight_2x.png`：中枢青莲古碑逐像素暖金描边与中枢石阶零腿部裁剪；
  - `r3_closeup_03_braziers_vine_gate_2x.png`：西入口兽首青铜火盆与提亮后的活体 3D 腐瘴毒棘墙；
  - `r3_closeup_04_root_pillar_silhouette_2x.png`：八卦祭坛南侧残柱与祭坛门前古碑后方 `0 px` 碎洞平滑剪影。

---

## 2. 全量 6 项运行时技术门禁实测表（构建 SHA `505f790` · `all_gates_pass = true`）

| 门禁编号 | 检查项与规格阈值 | 实测数值 | 结果 | 原始证据 |
|---|---|---|---|---|
| **Gate 1** | 投影数学（含双石阶与八卦祭坛三机位 1080p vs `whitebox/color.png`：`mean_err ≤ 2.5/255`，`edge_shift ≤ 1.0 px`） | `cam1_west_entry`: `0.589 / 0.053 px`；`cam2_north_mid`: `0.679 / 0.049 px`；`cam3_wolf_altar`: `0.718 / 0.052 px`；最差 **`0.718/255`、`0.053 px`** | **PASS** | `qa/r3_runtime_gates.json` |
| **Gate 2** | 9 检查点遮挡 / 实心盘根 / `G2` 八卦祭坛台基与双石阶 / 双青莲古碑前后分界 | ① 西入口 `(460, 1085)` `occ=0`；② 盘根古木0后 `(242, 910)` `occ=368, pin=1`；③ 中枢石阶 `(1078, 912)` `occ=0`；④ 中枢古碑后 `(1290, 745)` `occ=767, pin=0`；⑤ 中枢古碑前 `(1290, 795)` `occ=0`；⑥ 祭坛石阶 `(1485, 612)` `occ=0`；⑦ 八卦祭坛中心 G2 `(1980, 545)` `occ=0`；⑧ 祭坛断柱后 `(1905, 668)` `occ=461, pin=0`；⑨ 祭坛古碑后 `(1654, 480)` `occ=420, pin=0` | **PASS (9/9)** | `qa/r3_runtime_gates.json` |
| **Gate 3** | `AB-14` 角色进画可读性（躯干/地面亮度比 `≥ 0.60`、局部探针 `∈ [0.70, 1.30]`）+ `T4-W1-01`（`mean_luma > 0.08`, `neon < 0.2%`） | 顾长青 **`0.734`**（`[1.156, 1.160, 1.162]`）、沈清禾 **`0.899`**（`[1.174, 1.195, 1.205]`）、裴昭 **`0.654`**（`[1.153, 1.178, 1.184]`）；全屏均亮度 **`0.318`**、霓虹 **`0.0318%`** | **PASS (4/4)** | `qa/r3_runtime_gates.json` |
| **Gate 4** | 5 处跨入口/北室/双石阶/八卦祭坛接地误差（`∈ [-0.008, +0.025] m`）+ 240 帧待机锁足漂移（`≤ 2.0 mm`） | 西入口 `0.000 m`、北室 `0.000 m`、中枢石阶 `0.2649 m (err 0.000)`、祭坛石阶 `0.3087 m (err 0.000)`、八卦祭坛 `0.000 m`；240 帧最大漂移 **`0.000 mm`** | **PASS** | `qa/r3_runtime_gates.json` |
| **Gate 5** | 5 项活体 3D 交互物保真 + 2 座旧 3D 石碑隐藏 + `F9` 双模式对称热切 | `barrier_vine` / `shortcut_gate` / `herb_cave_stealth` / `chest_poxue_pendant` / `ancient_remains` 5/5 可见 `true`；`SteleCaveMid3D` & `SteleWolfAltar3D` 手绘态隐藏 `true`；`F9` 对称切换还原 `true` | **PASS** | `qa/r3_runtime_gates.json` |
| **Gate 6** | 1080p 渲染帧耗时对比（手绘相对旧版 `≤ +10%`） | 软件 GL (`llvmpipe`) 实测：手绘 `2394.82 ms` vs 旧版 `2705.16 ms`（**`-11.47%`**，快约 11.5%；**硬件 GPU 与 WebGL 实机帧率待 R4 实测，未虚报**） | **PASS** | `qa/r3_runtime_gates.json` |
| **附加回归** | 全三区 `check_alignment.py --strict`、资产清单守卫、单区体积预算 | 听雨镇 `0.97 px / P98 6.0 px`；青岚山道 `1.15 px / P98 9.0 px`；苍木古窟 `0.38 px / P98 2.0 px, walk_dev 0.44 px`；`manifest_guard.py` **486/486**；体积 **`5.5 MB ≤ 6.0 MB`** | **PASS** | 终端实测记录 |
| **E2E 回归** | `tools/run_all_checks.py --tier 1,3`（隔离沙盒，正式存档零改动） | **Tier 1 `91 / 91 PASS (100%)`**、**Tier 3 `21 / 21 PASS (100%)`**，总计 **`112 / 112 PASS`**（含 `T1-F13-04` 古窟盘根石阶、`T3-W1-05` 雾隐狼王双阶段首领战、`T3-W4-01` 三区无缝盒庭遍历、`T3-W4-05` 古窟瘴池净池与切区重载 `<1.5s`）；正式存档 SHA-256 & `mtime_ns` 未改动（注：Tier 2 与 Tier 4 视觉全集未在本轮复跑，留待 R4 全量回归） | **PASS**（已跑项） | 终端实测记录 |

---

## 3. 审核人 R3 打分与签收区（待审核人填写）

| 问题 | 分数 1–5 | 审核人批注 / 返修意见 |
|---|---|---|
| 第一眼，这像一款正经上架的游戏吗？ | 待填 | |
| 和标题画面 / 听雨镇 / 青岚山道是同一种风格吗？ | 待填 | |
| 有没有一眼看出来“假”或“崩”的地方？（有就圈出来） | 待填 | |
| 能看清哪里能走、哪里是悬壁/断柱/石阶/八卦祭坛吗？ | 待填 | |
| 角色与雾隐狼王首领是否清楚，是否像站在场景里？（R3 必审） | 待填 | |
| 和《永恒之柱》《极乐迪斯科》这类游戏相比，档次差距大吗？（只做人工对比，不入库） | 待填 | |

### 审核人拍板结论（`2026-12-08` 签字确认）

- [x] **同意签收 R3**（`2026-12-08` 审核人明确回复「同意签收」）：准予进入苍木灵枢古窟 **R4**（全三区手绘背景物理存档隔离 Web 动态试玩预览、1080p 连续实走录像、全量 Tier 4 视觉回归与全章 Go/No-Go 验收）。
- [ ] **退回返修**：无。
