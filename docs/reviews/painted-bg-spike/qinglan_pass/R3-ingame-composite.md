# R3 评审记录：青岚山道（`qinglan_pass`）游戏内 1080p 合成静帧与全量技术门禁

- **评审节点**：`R3`（遮罩提取与运行态入库 + 游戏内 1080p 实机合成 A/B 静帧 + 6 项运行时技术门禁 + `H2` 同批次清单校验）
- **当前状态**：**`已由审核人确认签收 R3（Signed Off 2026-12-08 — 批准进入青岚山道 R4 动态试玩预览与 Go/No-Go 验收）`**
- **所属工作分支**：`codex/painted-bg-qinglan-pass`（[Draft PR #58](https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/58) · 代码门禁基准 SHA `9f77a86`）
- **前置节点**：`R0`（听雨镇全章锁定）、`R1`（`2026-12-08` 选定 `composition_07`，锁定 `sun_dir = [0.4557, -0.7547, 0.4719]`）、`R2`（`2026-12-08` 签收 `backdrop_graded_r2.png`，SHA-256 `47714b5c…`）
- **入库运行态资产**：
  - 底图：`project/assets/painted_bg/qinglan_pass/backdrop.png`（`2400×1400`，无损导入 `compress/mode=0, detect_3d/compress_to=0, mipmaps/generate=true`，`4.9 MB`）
  - 遮罩与配置：`project/data/painted_bg/qinglan_pass.json`（`12 KB`）+ `project/assets/painted_bg/qinglan_pass/masks/*.png`（25 项遮挡体蒙版：13 处树/竹为 `H1` 纯净 `"card"`，12 项破庙/栈桥/崖石/院墙/灯笼为 `"mesh"`；1 项破庙青莲引灵古碑逐像素高亮蒙版 `interact_stele_temple_courtyard.png` + `interact_id_lut.png`；3 项动态水波/风灯/树梢叠加层）
  - **单区运行态体积**：**`5.4 MB ≤ 6.0 MB`**（含 `.import` 索引）；`tools/manifest_guard.py` 校验 **461 / 461** 项 100% 通过。
- **在线独立审核页**：https://god-of-ppt.github.io/chenyuan-xianxia/qinglan-pass-review.html（与听雨镇 `painted-bg-review.html`、`painted-bg-r4-preview/` 及根路径正式 Web 版物理隔离）

---

## 1. 游戏内 1080p 实机合成静帧与 2× 局部无损核验清单（`9f77a86` H2 清单 14/14 强校验）

渲染环境：Godot 4.3-stable，`1920×1080`，`Camera2D.zoom = 1.0`，`gl_compatibility`（软件 OpenGL `llvmpipe`，隔离 `XDG_*` 目录；**硬件 GPU 桌面端实时交互试玩与浏览器 WebGL 实机帧率：尚未验证，留待 R4**）。

| 编号 | 机位与场景内容 | 手绘背景合成静帧 | 旧版 3D 同机位对照 | 核验要点 |
|---|---|---|---|---|
| **R3-01** | 西北古樟救幼兽与林间空地 `Camera2D(960, 540)` | `assets_src/painted_bg/qinglan_pass/qa/r3_stills/r3_01_nw_camphor_rescue_painted.png` | `assets_src/painted_bg/qinglan_pass/qa/r3_stills/r3_01_nw_camphor_rescue_legacy.png` | 活体 3D 交互物 `injured_beast` `(560, 495)` 与 `herb_pass_1` `(880, 470)` 保持 3D 实时可见（采摘/契宠后零残影）；北侧浅溪踏脚石与西山道通行清晰 |
| **R3-02** | 西悬木栈桥、LoS 掩体巨石与明雷敌群 `Camera2D(980, 760)` | `assets_src/painted_bg/qinglan_pass/qa/r3_stills/r3_02_west_bridge_los_combat_painted.png` | `assets_src/painted_bg/qinglan_pass/qa/r3_stills/r3_02_west_bridge_los_combat_legacy.png` | 西栈桥开阔段 `(925, 812)` 零误剪影、桥面接地 `0.2575 m`（误差 `0.000 m`）；前景竹海自然遮挡桥东角色且无碎洞；桥西活体 3D 妖狼与瘴林毒巫轮廓清楚 |
| **R3-03** | 东悬木栈桥、三叠飞瀑与隔渊孤峰秘匣 `Camera2D(1420, 780)` | `assets_src/painted_bg/qinglan_pass/qa/r3_stills/r3_03_east_bridge_waterfall_vista_painted.png` | `assets_src/painted_bg/qinglan_pass/qa/r3_stills/r3_03_east_bridge_waterfall_vista_legacy.png` | `G3` `-5.8 m` 深壑断崖零拉扯投影（`err = 0.801/255`，`edge = 0.061 px`）；三叠飞瀑动态水纹叠加层；东栈桥上顾长青与双狼精准贴合桥面；沈清禾立于东岸干燥草坡；对岸孤峰石匣清晰可辨 |
| **R3-04** | 破庙前庭、青莲古碑高亮与 G2 石阶 `Camera2D(1440, 560)` | `assets_src/painted_bg/qinglan_pass/qa/r3_stills/r3_04_temple_courtyard_stele_painted.png` | `assets_src/painted_bg/qinglan_pass/qa/r3_stills/r3_04_temple_courtyard_stele_legacy.png` | 破庙 `RuinedMountainTemple3D` 启用 `G2` 阶梯/高台片元丢弃（`min_world_y = 0.92 m`），裴昭立于石阶中段 `(1890, 582)` `0 px` 误剪影；不透明青莲古碑逐像素暖金描边紧贴碑廓（旧 3D 石碑自动隐藏）；三主角 `AB-14` 比值 `0.626 / 0.670 / 0.819` |
| **R3-05** | H1 植被纯净 `card` 剪影与 LoS 巨石专项 `Camera2D(960, 540)` | `assets_src/painted_bg/qinglan_pass/qa/r3_stills/r3_05_h1_camphor_silhouette_painted.png` | `assets_src/painted_bg/qinglan_pass/qa/r3_stills/r3_05_h1_camphor_silhouette_legacy.png` | 全区 13 处树竹（1 古樟 + 12 翠竹）统一采用 `H1` 纯净手绘遮罩卡片：古樟后 `(520, 385)` 遮挡 `626 px / 碎洞 1 px`、翠竹后 `(885, 575)` 遮挡 `681 px / 碎洞 0 px`、LoS 巨石后 `(690, 682)` 遮挡 `775 px / 碎洞 0 px` |

- **4 张整数 2× 无损局部放大核验图（均受 `r3_capture_manifest.json` 校验）**：
  - `r3_closeup_01_temple_party_stele_2x.png`：破庙前庭三主角、青莲古碑暖金描边高亮与 G2 石阶零腿部裁剪；
  - `r3_closeup_02_h1_camphor_silhouette_2x.png`：西北古樟后方顾长青平滑青灰剪影（露出左臂保持 `alpha = 1.0` 原色）；
  - `r3_closeup_03_h1_bamboo_silhouette_2x.png`：溪畔翠竹丛后方沈清禾 `0 px` 碎洞单色剪影；
  - `r3_closeup_04_bridge_waterfall_2x.png`：东悬木栈桥、双妖狼、石灯笼与东岸草坡接地细节。

---

## 2. 全量 6 项运行时技术门禁实测表（构建 SHA `9f77a86` · `all_gates_pass = true`）

| 门禁编号 | 检查项与规格阈值 | 实测数值 | 结果 | 原始证据 |
|---|---|---|---|---|
| **Gate 1** | 投影数学（含 `-5.8 m` 深壑 `G3` 三机位 1080p vs `whitebox/color.png`：`mean_err ≤ 2.5/255`，`edge_shift ≤ 1.0 px`） | `cam1_west_trail`: `0.783 / 0.050 px`；`cam2_bridges_chasm`: `0.801 / 0.061 px`；`cam3_temple_chasm`: `0.751 / 0.062 px`；最差 **`0.801/255`、`0.062 px`** | **PASS** | `qa/r3_runtime_gates.json` |
| **Gate 2** | 8 检查点遮挡 / `H1` 树竹无碎洞 / `G2` 破庙石阶 / 青莲古碑前后分界 | ① 西栈桥 `(925, 812)` `occ=0`；② 东栈桥 `(1402, 652)` `occ=0`；③ 古樟后 `(520, 385)` `occ=626, pin=1`；④ 翠竹后 `(885, 575)` `occ=681, pin=0`；⑤ LoS 巨石后 `(690, 682)` `occ=775, pin=0`；⑥ 破庙石阶 G2 `(1890, 582)` `occ=0`；⑦ 古碑后 `(1695, 588)` `occ=548`；⑧ 古碑前 `(1695, 628)` `occ=0` | **PASS (8/8)** | `qa/r3_runtime_gates.json` |
| **Gate 3** | `AB-14` 角色进画可读性（躯干/地面亮度比 `≥ 0.60`）与脚底探针光照系数 `∈ [0.70, 1.30]` | 顾长青 **`0.626`**（`[0.999, 0.988, 1.018]`）、沈清禾 **`0.670`**（`[0.986, 0.978, 1.029]`）、裴昭 **`0.819`**（`[1.210, 1.171, 1.214]`） | **PASS (3/3)** | `qa/r3_runtime_gates.json` |
| **Gate 4** | 5 处跨双栈桥/山道/前庭接地误差（`∈ [-0.008, +0.025] m`）+ 240 帧待机锁足漂移（`≤ 2.0 mm`） | 西山道 `0.000 m`、北溪林地 `-0.0086 m (err 0.000)`、西栈桥 `0.2575 m (err 0.000)`、东栈桥 `0.2575 m (err 0.000)`、破庙前庭 `0.000 m`；240 帧最大漂移 **`0.000 mm`** | **PASS** | `qa/r3_runtime_gates.json` |
| **Gate 5** | 活体 3D 交互物保真 + 旧 3D 石碑隐藏 + `F9` 双模式对称热切 | `injured_beast` 活体 3D 可见 `true`、`herb_pass_1` 活体 3D 可见 `true`、`SteleTempleCourtyard3D` 手绘态隐藏 `true`、`F9` 切回旧版 3D 重显且切回手绘态复隐 `true` | **PASS** | `qa/r3_runtime_gates.json` |
| **Gate 6** | 1080p 渲染帧耗时对比（手绘相对旧版 `≤ +10%`） | 软件 GL (`llvmpipe`) 实测：手绘 `3313.21 ms` vs 旧版 `4830.57 ms`（**`-31.41%`**，快约 31.4%；**硬件 GPU 与 WebGL 实机帧率待 R4 实测，未虚报**） | **PASS** | `qa/r3_runtime_gates.json` |
| **附加回归** | 双区 `check_alignment.py --strict`、资产清单守卫、单区体积预算 | `qinglan_pass` `mean=1.15 px, P98=9.0 px, walk_dev=1.54 px`；`tingyu_town` `mean=0.97 px, P98=6.0 px, walk_dev=0.77 px`；`manifest_guard.py` **461/461**；体积 **`5.4 MB ≤ 6.0 MB`** | **PASS** | 终端实测记录 |
| **E2E 回归** | `tools/run_all_checks.py`（隔离沙盒，正式存档零改动） | **Tier 1 `91 / 91 PASS (100%)`**、**Tier 3 `21 / 21 PASS (100%)`**（含 `T3-W4-01` 三区无缝遍历、`T3-W2-01` 破庙冲突、`T3-W2-03` 救幼兽、`T1-F13-03` 青岚栈桥竹海）；正式存档 SHA-256 & mtime_ns 未改动（注：Tier 2 视觉全集与 Tier 4 视觉全集未在本轮复跑，留待 R4 全量回归） | **PASS**（已跑项） | 终端实测记录 |

---

## 3. 审核人 R3 打分与签收区（待审核人填写）

| 问题 | 分数 1–5 | 审核人批注 / 返修意见 |
|---|---|---|
| 第一眼，这像一款正经上架的游戏吗？ | 待填 | |
| 和标题画面 / 听雨镇是同一种风格吗？ | 待填 | |
| 有没有一眼看出来“假”或“崩”的地方？（有就圈出来） | 待填 | |
| 能看清哪里能走、哪里是悬崖/墙/栈桥吗？ | 待填 | |
| 角色是否清楚，是否像站在场景里？（R3 必审） | 待填 | |
| 和《永恒之柱》《极乐迪斯科》这类游戏相比，档次差距大吗？（只做人工对比，不入库） | 待填 | |

### 审核人拍板结论（`2026-12-08` 签字确认）

- [x] **同意签收 R3**（`2026-12-08` 审核人确认“同意签收”），进入青岚山道 R4（物理存档隔离 Web 动态试玩预览与 Go/No-Go 实机验收）。
- [ ] **退回返修**（请在上方表格注明需调整的机位或细节）。
