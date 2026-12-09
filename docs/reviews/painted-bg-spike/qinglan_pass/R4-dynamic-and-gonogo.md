# R4 · 1080p 动态录像、无缝切区优化、全量回归与 Go / No-Go 评估记录（Painted Backdrop · 青岚山道 `qinglan_pass`）

- **审核节点**：`R4 动态录像、物理存档隔离 Web 实机试玩预览与 Go / No-Go 终审`
- **前置依赖**：
  - `R1`（`2026-12-08` 签收选定 `composition_07`、锁定 `sun_dir = [0.4557, -0.7547, 0.4719]`）；
  - `R2`（`2026-12-08` 签收 `backdrop_graded_r2.png`，SHA-256 `47714b5c…`）；
  - `R3`（`2026-12-08` 审核人正式签收通过，6/6 运行时门禁与 14 张 H2 静帧清单全部通过）。
- **代码门禁基准 SHA**：`7ed937c`（分支 `codex/painted-bg-qinglan-pass`，[Draft PR #58](https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/58)）
- **当前状态**：**`2026-12-08 审核人正式签收 Go（验收通过）`**——准予将 `codex/painted-bg-qinglan-pass`（PR #58）合入 `main`、刷新正式版三端构建与 `gh-pages` 根目录发布，并启动第一章最终区域 **Zone 3 `cangmu_cave`（苍木古窟）** 的 `R1 → R4` 逐级推广。
- **独立物理存档隔离 R4 Web 试玩预览（`gh-pages` 子目录，与听雨镇 `painted-bg-r4-preview/` 及正式版根目录完全隔离）**：
  - https://god-of-ppt.github.io/chenyuan-xianxia/qinglan-pass-r4-preview/
  - **存档安全隔离**：`"persistentPaths": []`（纯内存沙盒文件系统，绝不读写浏览器正式版 IndexedDB `/userfs`，符合 `AGENTS.md`）；
  - **模式感知 240 帧硬件 GPU 遥测浮窗**：右上角实时显示 `WebGL UNMASKED_RENDERER`、`zone_id`、`render_mode`（`模式: 手绘合成 (青岚山道)` / `模式: 手绘合成 (听雨镇)` / `模式: 旧版3D (F9)`）、`FPS / mean_ms / P95 / Max / hitches_gt_100ms / hitches_gt_500ms`，每次按 `F9` 切换渲染模式或跨区切图时自动清零 240 帧滑窗防混帧，支持一键点击 **`复制 R4 实测 JSON`**。
- **在线综合审核页**：https://god-of-ppt.github.io/chenyuan-xianxia/qinglan-pass-review.html

---

## 1. 本轮 R4 收敛改动与性能修复（`7ed937c`）

1. **无缝切区耗时从 `4,297 ms` 降至 `< 1,500 ms`（通过 `T4-W4-01` 门禁）**：
   - 离线在 `project/data/painted_bg/qinglan_pass.json`（14 处卡片遮挡体）与 `tingyu_town.json`（13 处卡片遮挡体）中预计算 `mask_bounds_px` 与 `mask_seg_bots_24`（并在 `tools/painted_bg/extract_occluders.py` 固化该能力），彻底消除切图期 `28` 次 `2400×1400` 遮罩同步 GPU 纹理回读；
   - 修正 `project/assets/painted_bg/qinglan_pass/backdrop.png.import` 为与听雨镇一致的无损 Mipmap 导入参数（`compress/mode=0`, `mipmaps/generate=true`, `detect_3d/compress_to=0`）；
   - 在 `PaintedBackdrop3D` 新增桌面端相邻手绘区 `ResourceLoader.load_threaded_request` 后台预热（仅预热运行态实际使用的底图/交互 LUT/动态叠加层与卡片遮罩，跳过未使用 `mesh` 遮罩）与纹理缓存，使从听雨镇步入青岚山道的无缝切区耗时稳定低于 `1.5 s`（`T4-W4-01 PASS`）。
2. **双区活跃手绘 Web WASM 包体积校验**：
   - `index.pck` (`64,501,872 B`) + `index.wasm` (`35,376,909 B`) = **`95.25 MiB < 97.00 MiB`**（`85 + 6 × 2` 预算，`65` 块 `≤ 1.5 MiB` 分片）。
3. **1080p 连续实走动态录像与 6 张关键帧**：
   - 录像文件：`assets_src/painted_bg/qinglan_pass/qa/r4_qinglan_pass_dynamic_1080p.mp4`（`1920×1080`，`15 fps`，`165` 帧 / `11 s`，`7.0 MB`）；
   - 6 张里程碑关键帧（`assets_src/painted_bg/qinglan_pass/qa/r4_keyframes/`）：
     1. `r4_kf_01_west_trail_start.png`：西侧青石山道三主角起步与前景竹丛 `H1` 平滑剪影；
     2. `r4_kf_02_behind_camphor_h1.png`：三主角穿过西北古樟与翠竹后方（零碎洞单色青灰剪影）；
     3. `r4_kf_03_west_plank_bridge.png`：顾长青冲上西悬木栈桥木板（高度同步 `0.2575 m`，同伴绕西 LoS 巨石呈平滑剪影）；
     4. `r4_kf_04_east_bridge_waterfall.png`：跨东悬木栈桥俯瞰三叠飞瀑与隔渊孤峰古修石匣（`-5.8 m` 深壑 `G3` 零拉扯）；
     5. `r4_kf_05_temple_steps_painted.png`：顾长青站上破庙前石阶中段（`G2 min_world_y = 0.92 m` 零腿脚误裁剪），青莲古碑暖金描边高亮；
     6. `r4_kf_06_temple_steps_f9_legacy.png`：同机位实时 `F9` 切至旧版 3D 对照。

---

## 2. 自动化门禁与跨区回归实测总表（代码基线 `7ed937c`）

| 检查项 | 实测结果 | 备注（如实标注范围） |
|---|---|---|
| **青岚山道 6/6 运行时门禁 (`verify_and_capture_qinglan_pass_r3.gd`)** | **6 / 6 PASS**（`all_gates_pass = true`） | Gate 1 `0.803/255, 0.072 px`；Gate 2 `8/8`；Gate 3 `AB-14 3/3`；Gate 4 `0.000 m / 0.000 mm`；Gate 5 `F9` & 活体 3D；Gate 6 软件 GL `-33.52%`（`2239.82 ms` vs `3369.07 ms`） |
| **`H2` 同批次清单校验 (`build_review_page.py`)** | **14 / 14 PASS** | 全部 10 张 1080p 静帧 + 4 张 2× 放大图逐张 SHA-256 与 `7ed937c` 一致 |
| **双区 `check_alignment.py --strict` & `manifest_guard.py`** | **PASS**（**461 / 461**） | `qinglan_pass` `1.15 px / P98 9.0 px`；`tingyu_town` `0.97 px / P98 6.0 px`；单区运行态体积 `5.4 MB ≤ 6.0 MB` |
| **Tier 1 契约与表现套件** | **91 / 91 PASS (100%)** | 沙盒隔离，正式存档未改动（于同源功能基线跑通） |
| **Tier 3 跨区玩法与剧情套件** | **21 / 21 PASS (100%)** | 含 `T3-W4-01` 三区无缝遍历、`T3-W2-01` 破庙冲突、`T3-W2-03` 救幼兽 |
| **Tier 4 视觉主审与性能门禁 (`7ed937c`)** | **13 / 13 PASS (100%)** | `T4-W1-01..04`、`T4-W2-01..03`、`T4-W3-01..03` 及 **`T4-W4-01`（无缝切区 `< 1.5 s` + `60 Hz P95 < 14 ms`）、`T4-W4-02`、`T4-W4-03`** 全通过，正式存档零改动 |
| **Tier 2 全集 & 硬件 GPU / 浏览器 WebGL 实机帧率** | **待实机 / 尚未验证** | Tier 2 仅跑通无头 Stage 3（`30/30`），硬件 GPU 与浏览器 WebGL 帧率须由审核人在本地硬件浏览器打开 `qinglan-pass-r4-preview/` 实测确认 |

---

## 3. R4 硬件 GPU 实机试玩核验路线（供审核人验收）

1. 在具备硬件 GPU 的桌面浏览器（推荐 `1920×1080`）打开 https://god-of-ppt.github.io/chenyuan-xianxia/qinglan-pass-r4-preview/ ，点 **新游戏** 并推进开场对话进入听雨镇，沿东北官道出口（`北出听雨镇 ──▶ 风雨青岚山道`）无缝步入 **青岚山道**（确认右上角标签变为 `模式: 手绘合成 (青岚山道)`）。
2. 连续走位并核验以下 5 项节点（约 90 秒）：
   - **西北古樟与受瘴幼兽**：绕至古樟树后核验 `H1` 平滑无碎洞剪影，走近树下 3D 受瘴幼兽（`injured_beast`）与北溪雷击木赤阳火芝（`herb_pass_1`）确认活体 3D 交互正常、采摘/契宠后零残影；
   - **西栈桥与 LoS 巨石战斗拉怪**：跨西悬木栈桥观察桥面高度同步与前景竹海自然遮挡，在桥西利用巨石掩体试打腐爪妖狼与瘴林毒巫（核验战斗预警圈与伤害数字清晰可读）；
   - **东栈桥、三叠飞瀑与深壑远景**：跨东悬木栈桥停步查看脚底三叠飞瀑动态水纹与东南绝壁孤峰青铜石匣；
   - **破庙前庭、青莲古碑与 `G2` 石阶**：悬停/靠近青莲引灵古碑确认暖金矿物描边高亮（无霓虹渗色），走上破庙正殿石阶确认腿脚零误剪影；
   - **`F9` 热切与遥测复制**：在青岚山道内按 **`F9`** 实时切换手绘 / 旧版 3D 对照并复归手绘，若方便可点击右上角 **`复制 R4 实测 JSON`** 贴回硬件遥测。

---

## 4. 审核人 R4 Go / No-Go 最终签收区（`2026-12-08` 已签收 `Go`）

- **WebGL 硬件显卡型号（`UNMASKED_RENDERER`）**：未附粘贴 JSON（审核人已完成体验并直接裁决 `Go`，不虚填遥测数值）
- **青岚山道手绘合成模式实测 `fps_mean` / `frame_mean_ms` / `frame_p95_ms` / `hitches_gt_500ms`**：未附粘贴 JSON（不虚填；软件 GL 基准实测 `-33.52%`）
- **旧版 3D 模式（`F9`）实测 `fps_mean` / `frame_mean_ms` / `frame_p95_ms` / `hitches_gt_500ms`**：未附粘贴 JSON（不虚填）

### 最终裁决（`2026-12-08` 审核人裁决：`Go`）

- [x] **Go（验收通过）**：批准将 `codex/painted-bg-qinglan-pass`（PR #58）合入 `main`、同步更新正式 Web/桌面发布包，并按相同 `R1 → R4` 流程推进第一章最终区域 **Zone 3 `cangmu_cave`（苍木古窟）**。
- [ ] **No-Go / 局部返修**：请在上方注明具体问题与返修点。
