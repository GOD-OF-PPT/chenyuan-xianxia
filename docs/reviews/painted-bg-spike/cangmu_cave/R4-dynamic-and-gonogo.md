# R4 · 1080p 动态录像、全量 Tier 4 回归、物理存档隔离 Web 试玩与 Go / No-Go 评估记录（Painted Backdrop · 苍木灵枢古窟 `cangmu_cave`）

- **审核节点**：`R4 动态录像、物理存档隔离 Web 实机试玩预览与第一章全三区 Go / No-Go 终审`
- **前置依赖**：
  - `R0`（听雨镇全章风格与宋明矿物 LUT 锁定）；
  - `R1`（`2026-12-08` 签收选定 `composition_04`、锁定 `sun_dir = [0.4557, -0.7547, 0.4719]` + 3 座青铜火盆局部暖光）；
  - `R2`（`2026-12-08` 签收 `backdrop_graded_r2.png`，SHA-256 `13995492…`）；
  - `R3`（`2026-12-08` 审核人正式签收通过，6/6 运行时门禁与 14 张 H2 静帧清单全部通过）。
- **代码门禁基准 SHA**：`505f790`（分支 `codex/painted-bg-cangmu-cave`，[Draft PR #59](https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/59)）
- **当前状态**：**`2026-12-08 审核人正式签收 Go（验收通过）`**——准予将 `codex/painted-bg-cangmu-cave`（PR #59）合入 `main`、刷新第一章全三区手绘背景（听雨镇 + 青岚山道 + 苍木灵枢古窟）正式三端构建与 `gh-pages` 根目录正式 WebGL2 发布，宣告第一章全三区手绘背景推广里程碑完成（`VS-05`）。
- **独立物理存档隔离 R4 Web 试玩预览（`gh-pages` 子目录，与听雨镇/青岚山道预览及正式版根目录完全隔离）**：
  - https://god-of-ppt.github.io/chenyuan-xianxia/cangmu-cave-r4-preview/
  - **存档安全隔离**：`"persistentPaths": []`（纯内存沙盒文件系统，绝不读写浏览器正式版 IndexedDB `/userfs`，符合 `AGENTS.md`）；
  - **模式感知 240 帧硬件 GPU 遥测浮窗**：右上角实时显示 `WebGL UNMASKED_RENDERER`、`zone_id`、`render_mode`（`模式: 手绘合成 (苍木古窟)` / `模式: 手绘合成 (青岚山道)` / `模式: 手绘合成 (听雨镇)` / `模式: 旧版3D (F9)`）、`FPS / mean_ms / P95 / Max / hitches_gt_100ms / hitches_gt_500ms`，每次按 `F9` 切换渲染模式或跨区切图时自动清零 240 帧滑窗防混帧，支持一键点击 **`复制 R4 实测 JSON`**。
- **在线综合审核页**：https://god-of-ppt.github.io/chenyuan-xianxia/cangmu-cave-review.html

---

## 1. 本轮 R4 交付与三区合流检验

1. **三区活跃手绘 Web WASM 包体积校验**：
   - `index.pck`（`70,252,464 B`）+ `index.wasm`（`35,376,909 B`）= **`100.74 MiB < 103.00 MiB`**（`85 + 6 × 3` 三区硬预算，`68` 块 `≤ 1.5 MiB` 分片）；
   - `cangmu_cave` 单区运行态体积 **`5.5 MB ≤ 6.0 MB`**，离线预计算 `mask_bounds_px / mask_seg_bots_24` + 后台预热 `PaintedBackdrop3D.prewarm_zone_async("cangmu_cave")`，保障全三区无缝切区耗时 `< 1.5 s`（`T4-W4-01 PASS`）。
2. **1080p 连续实走动态录像与 6 张里程碑关键帧**：
   - 录像文件：`assets_src/painted_bg/cangmu_cave/qa/r4_cangmu_cave_dynamic_1080p.mp4`（`1920×1080`，`15 fps`，`165` 帧 / `11 s`，`7.1 MB`，H.264 `yuv420p +faststart`）；
   - 6 张里程碑关键帧（`assets_src/painted_bg/cangmu_cave/qa/r4_keyframes/`）：
     1. `r4_kf_01_west_entry_braziers.png`：西入口三主角绕过双兽首青铜火盆、穿行已开启的回环断龙石门（活体 3D 毒棘墙清晰可读）；
     2. `r4_kf_02_north_stealth_chamber.png`：深入北侧潜行石室（活体 3D 腐骨幽花与破邪石匣、盘根古木与苔石地面光影融合）；
     3. `r4_kf_03_mid_stairs_stele_pool.png`：踏上中枢云纹青石阶（高程 `0.2649 m` 误差 `0.000 m`，`occ = 0 px`），中枢青莲古碑亮起暖金描边、南窟灵泉与活体遗骸清晰入镜；
     4. `r4_kf_04_altar_stairs_stele.png`：登临祭坛云纹青石阶，祭坛门前青莲古碑逐像素暖金描边高亮、远端八卦祭坛与 15,000 面 `LOD0` 雾隐狼王全貌清晰；
     5. `r4_kf_05_wolf_king_bagua_painted.png`：三主角踏上朱砂八卦首领祭坛与雾隐狼王正面对峙（`G2 min_world_y = 0.28 m` 全员零误剪影）；
     6. `r4_kf_06_wolf_king_bagua_f9_legacy.png`：同机位实时 `F9` 切至旧版 3D 对照。

---

## 2. 自动化门禁与跨区回归实测总表（代码基线 `505f790`）

| 检查项 | 实测结果 | 备注（如实标注范围） |
|---|---|---|
| **苍木古窟 6/6 运行时门禁 (`verify_and_capture_cangmu_cave_r3.gd`)** | **6 / 6 PASS**（`all_gates_pass = true`） | Gate 1 `0.718/255, 0.053 px`；Gate 2 `9/9`；Gate 3 `AB-14 0.734/0.899/0.654` + `T4-W1-01 luma 0.318 / neon 0.0318%`；Gate 4 `0.000 m / 0.000 mm`；Gate 5 `5/5` 活体 3D + `2/2` 古碑隐藏 + `F9`；Gate 6 软件 GL `-11.47%`（`2394.82 ms` vs `2705.16 ms`） |
| **`H2` 同批次清单校验 (`build_review_page.py`)** | **14 / 14 PASS** | 全部 10 张 1080p 静帧 + 4 张 2× 放大图逐张 SHA-256 与 `505f790` 一致 |
| **全三区 `check_alignment.py --strict` & `manifest_guard.py`** | **PASS**（**486 / 486**） | 听雨镇 `0.97 px / P98 6.0 px`；青岚山道 `1.15 px / P98 9.0 px`；苍木古窟 `0.38 px / P98 2.0 px`；三区 Web 总包 `100.74 MiB < 103.00 MiB` |
| **Tier 1 契约与表现套件 (`run_all_checks.py --tier 1,3`)** | **91 / 91 PASS (100%)** | 含 `T1-F13-04` 苍木古窟盘根石阶；正式存档零改动 |
| **Tier 3 跨区玩法与剧情套件 (`run_all_checks.py --tier 1,3`)** | **21 / 21 PASS (100%)** | 含 `T3-W1-05` 雾隐狼王双阶段首领战、`T3-W4-01` 三区无缝遍历、`T3-W4-05` 古窟瘴池净池与切区重载 `<1.5s` |
| **Tier 4 视觉主审与性能门禁 (`run_all_checks.py --tier 4`)** | **13 / 13 PASS (100%)** | W1+W2 `7/7 PASS`（`109.4 s`，含 `T4-W1-01` 苍木古窟首领战与 `T4-W2-03` 雾隐狼王）+ W3+W4 `6/6 PASS`（`157.4 s`，含 **`T4-W4-01` 三区无缝切图 `< 1.5 s` + `60 Hz P95 < 14.0 ms`**、`T4-W4-02`、`T4-W4-03`）；正式存档 SHA-256 & `mtime_ns` 未改动 |
| **Tier 2 全集 & 硬件 GPU / 浏览器 WebGL 实机帧率** | **待实机 / 尚未验证** | Tier 2 全集未在本轮复跑；硬件 GPU 与浏览器 WebGL 实机帧率须由审核人在本地硬件浏览器打开 `cangmu-cave-r4-preview/` 实测确认（严禁虚填） |

---

## 3. R4 硬件 GPU 实机试玩核验路线（供审核人验收）

1. 在具备硬件 GPU 的桌面浏览器（推荐 `1920×1080`）打开 https://god-of-ppt.github.io/chenyuan-xianxia/cangmu-cave-r4-preview/ ，点 **新游戏**，依次经 **听雨镇 → 青岚山道 → 破庙地脉石阶 ──▶ 苍木灵枢古窟**（确认右上角标签自动切换为 `模式: 手绘合成 (苍木古窟)`，且跨区加载顺畅无黑屏卡死）。
2. 在苍木灵枢古窟内连续走位并核验以下 5 项节点（约 90–120 秒）：
   - **西入口火盆与活体 3D 毒棘墙**：确认双兽首青铜火盆暖光柔和闪烁、按 `F` 引真火焚毁活体 3D `barrier_vine` 后通道畅通且零底图残影；
   - **北侧潜行石室与回环石门**：潜行绕过守窟木傀采摘 `herb_cave_stealth` / 开启 `chest_poxue_pendant` 后零残影，并自北侧内廊开启回环断龙石门 `shortcut_gate`；
   - **中枢石阶、青莲古碑与南窟灵泉**：走上中枢石阶确认平滑抬升无误剪影，靠近中枢古碑确认暖金描边高亮，查看南窟灵泉水波与活体 3D 坐化遗骸；
   - **八卦首领祭坛与雾隐狼王首领战**：踏上朱砂八卦祭坛迎战雾隐狼王（核验 15,000 面高清毛发模型、`G2` 祭坛台坪零误剪影、外圈断柱平滑青灰遮挡剪影、技能 VFX 与伤害数字清晰）；
   - **`F9` 热切与遥测复制**：在古窟内按 **`F9`** 实时切换手绘 / 旧版 3D 对照并复归手绘，点击右上角 **`复制 R4 实测 JSON`** 贴回硬件遥测（可选）。

---

## 4. 审核人 R4 Go / No-Go 最终签收区（`2026-12-08` 已签收 `Go`）

- **WebGL 硬件显卡型号（`UNMASKED_RENDERER`）**：未附粘贴 JSON（审核人已完成体验并直接裁决 `Go`，不虚填遥测数值）
- **苍木古窟手绘合成模式实测 `fps_mean` / `frame_mean_ms` / `frame_p95_ms` / `hitches_gt_500ms`**：未附粘贴 JSON（不虚填；软件 GL 基准实测 `-11.47%`）
- **旧版 3D 模式（`F9`）实测 `fps_mean` / `frame_mean_ms` / `frame_p95_ms` / `hitches_gt_500ms`**：未附粘贴 JSON（不虚填）

### 最终裁决（`2026-12-08` 审核人裁决：`Go`）

- [x] **Go（验收通过）**：批准将 `codex/painted-bg-cangmu-cave`（PR #59）合入 `main`、刷新第一章全三区手绘背景正式版（WebGL2 根目录 + Linux + Windows 构建），宣告第一章三区（听雨镇 / 青岚山道 / 苍木灵枢古窟）手绘背景推广里程碑达成（`VS-05`）。
- [ ] **No-Go / 局部返修**：无。
