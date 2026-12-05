# 《尘缘问道》3D 接入“不自然”问题（C1–C13）修复验收报告 · v0.9.2-slice

- **基线提交**：`main @ 49c6433`（未修改基线探针归档：[3d_naturalness_baseline_49c6433.json](3d_naturalness_baseline_49c6433.json)，15 项真实失败，`EXIT=1`）
- **修复交付分支链（遵循 `AGENTS.md` 文档先行与独立分支原则）**：
  - Stage 0：`codex/3d-motion-contract-and-gates`（PR #50）—— 设计文档 TA-09 / AB-14 / CB-09 / 管线第 6 节、实机仿真感知探针 `probe_3d_naturalness.gd`、严格 QA 门禁与单一版本源 `VERSION` (`0.9.2-slice`)
  - Stage 1：`codex/3d-ground-mapping-and-exposure`（PR #51）—— `GroundMetric` 等速地面映射、3D 朝向与限速转身、世界空间双骨支撑足锁地 IK、3D 单源前冲/受击后退、地形/桥面/石阶 3D 高度图、SubViewport 分辨率一致与整像素对齐、角色光照能量齐平、木石傀儡接地校准
  - Stage 2：`codex/3d-anim-state-and-timing`（PR #52）—— `anim_clip_timing.json` / `AnimClipTiming` 单一时序源、攻击取消与视觉收招解耦、walk/run 步态切换与相位连续、`dash`/`hit`/`cast_loop` 动态曲线、`u=0.78` 肘部极向量自然下沉、审查台与实机时序一致
- **修复后探针归档**：[3d_naturalness_after_v092.json](3d_naturalness_after_v092.json)（**`overall_pass = true`，0 项失败，`EXIT=0`**）

---

## 一、前后量化对比总表（同一 OpenGL3 实机仿真探针直测）

| 编号 | 指标项 | 基线 (`49c6433`) | 修复后 (`v0.9.2-slice`) | 门禁要求 | 状态 |
|---|---|---:|---:|---|---|
| C1 | 八向 3D 移速各向异性 (`max/min`) | `1.743×` (`3.73 / 6.50 m/s`) | **`1.000×`** (`3.728 m/s` 全向恒定) | `≤ 1.08×` | **PASS** |
| C1 | 支撑足着地滑步 (`m/s` / 占比) | `2.802 m/s` (`52.9%`) | **`0.140–0.202 m/s` (`3.8–5.4%`)** | `≤ 0.35 m/s` 且 `≤ 10%` | **PASS** |
| C2 | 斜向朝向与 3D 实际位移夹角误差 | `15.16°` | **`0.00°`**（八向全零误差） | `≤ 3.0°` | **PASS** |
| C3 | 顾长青三连剑实机播放完整度 | `39.7% / 46.3% / 34.7%` | **`99.9% / 99.9% / 99.9%`** | `≥ 88%` | **PASS** |
| C3 | 敌人攻击压缩倍率 | `2.14×`（0.38s 截断） | **`1.18×`**（完整 0.86s 收势） | `≤ 1.25×` | **PASS** |
| C4 | 敌人攻击 3D 根节点前冲位移 | `0.000 m` | **`0.354 m`** | `≥ 0.15 m` | **PASS** |
| C5 | 180° 急转峰值角速度 | `5508.0°/s` | **`560.0°/s`** | `≤ 730°/s` | **PASS** |
| C6 | `dash` 稳态骨骼动度 / 单帧峰值 | `0.16° / 0.16°/f`（定格） | **`77.85° / 21.65°/f`** | `≥ 8°` 且 `≥ 0.8°/f` | **PASS** |
| C6 | `hit` 稳态骨骼动度 / 单帧峰值 | `0.79° / 0.16°/f`（静止） | **`20.95° / 5.85°/f`** | `≥ 8°` 且 `≥ 0.8°/f` | **PASS** |
| C6 | `cast_loop` 稳态骨骼动度 / 单帧峰值 | `3.17° / 0.47°/f`（近静止） | **`33.60° / 2.02°/f`** | `≥ 8°` 且 `≥ 0.8°/f` | **PASS** |
| C7 | 江南石拱桥脚底高度最大误差 | `1.659 m`（陷桥至眉心） | **`0.000 m`**（13/13 采样点贴合） | `≤ 0.015 m` | **PASS** |
| C7 | 江南石拱桥头顶相对桥面最小净空 | `0.121 m` | **`1.779 m`**（完整全身立于桥面） | `≥ 1.65 m` | **PASS** |
| C10 | 听雨镇实机角色躯干/周围地面亮度比 | `0.268` (`33.1 / 123.4`) | **`0.673`** (`83.0 / 123.4`) | `≥ 0.60` | **PASS** |
| C11 | 全 13 骨骼角色真实蒙皮最低点 | `enemy_wood_golem +24.6 mm` 超标 | **13/13 落于 `[+6, +14] mm`** | `[-5, +20] mm` | **PASS** |
| C13 | 全仓版本号一致性 | `project.godot`/`SaveManager` 为 `0.6.0-slice` | **全链统一 `0.9.2-slice`**（旧档只读兼容） | 100% 一致 | **PASS** |

---

## 二、逐项“复现结果 — 修复方法 — 验证证据 — 未完成项”明细

### C1：3D 移速各向异性与脚打滑（P0）
- **复现结果**：基线探针实测横向 `3.73 m/s` vs 纵向 `6.50 m/s`（`1.743×`），支撑足滑步 `2.802 m/s (52.9%)`。
- **修复方法**：新增 `project/src/core_rules/ground_metric.gd`（`GroundMetric`），全面替换 `rtwp_combat_controller.gd` 全部 10 处移动入口；`battle_actor.gd` 改用真实 3D 地面速度与 `anim_clip_timing.json` 基准步速驱动步频；`tripo_character_rig_3d.gd` 接入世界空间双骨支撑足锚定 IK（仅在角色产生真实世界位移时激活，棚拍零干扰）。
- **验证证据**：`3d_naturalness_after_v092.json` 实测八向速度恒为 `3.728 m/s`（`1.000×`），支撑足着地滑步降至 `0.140–0.202 m/s (3.8–5.4%)`。
- **未完成项**：需在带硬件 GPU 的真实设备上进行 60 FPS 录屏主观体感确认。

### C2：身体朝向与实际前进方向不一致（P0）
- **复现结果**：基线斜向移动（30°/45°）朝向误差 `15.16°`。
- **修复方法**：`procedural_actor_3d.gd` 改用 `GroundMetric.yaw_from_2d(facing_2d)`（`atan2(x, y / SIN_PITCH)`），并将 WASD 朝向对齐到实际投影位移向量 `step_wasd`。
- **验证证据**：`3d_naturalness_after_v092.json` 八向全部 `yaw_err_deg == 0.00°`。
- **未完成项**：无代码遗留项。

### C3：攻击动作截断与敌人 2.14× 压缩（P0）
- **复现结果**：基线顾长青三连剑在 `39.7% / 46.3% / 34.7%` 处被截断；敌人攻击将 1.2s 片段压缩至 0.56s（`2.14×`）并在 0.38s 截断。
- **修复方法**：建立单一时序表 `project/data/anim_clip_timing.json` 与 `AnimClipTiming` 加载器；`BattleActor` 将玩法取消窗（`_one_shot_cancel_remaining`）与视觉收招时长（`_one_shot_remaining`）解耦（手动移动在取消窗后可打断收势，驻足则完整播完收招）；敌人/同伴取消 2.14× 压缩改为 `1.18×` 自然播速。
- **验证证据**：`3d_naturalness_after_v092.json` 顾长青三连剑实机完整度 `99.9% / 99.9% / 99.9%`，`combo_swing_cd` 保持原手感。
- **未完成项**：无代码遗留项。

### C4：攻击前冲与受击后退在 3D 中丢失（P0）
- **复现结果**：基线敌人攻击 3D 根节点位移 `0.000 m`。
- **修复方法**：`BattleActor` 暴露 `get_visual_root_offset_2d()`，在 `QinglanStage3D._process` 与 `sync_actor_state_3d` 中将位移叠加到 3D 根位置（并对已内置髋部前移的顾长青将 2D 偏移缩放至 `0.35×` 防止双源叠加）。
- **验证证据**：`3d_naturalness_after_v092.json` 实测敌人 3D 前冲 `0.354 m`，顾长青三连剑 3D 前进 `0.447 / 0.447 / 0.672 m`。
- **未完成项**：无代码遗留项。

### C5：动画状态机缺少 walk/run 切换、相位连续与转身限速（P1）
- **复现结果**：基线 180° 转身峰值角速度 `5508.0°/s`；全员硬走 `run` 且切换重置 `_anim_timer = 0`。
- **修复方法**：`ProceduralActor3D` 转身限速至 `560°/s`；`BattleActor` 依据 3D 地速阈值 `1.80 m/s`（带回差）切换 `walk`/`run`，对 `npc_elder`/`npc_peddler`/`npc_steward_zhou` 锁定 `walk`，并在 `idle`/`walk`/`run` 间保持 `_anim_timer` 相位连续。
- **验证证据**：`3d_naturalness_after_v092.json` 实测 180° 转身峰值角速度 `560.0°/s`（90% 耗时 `0.300 s`）。
- **未完成项**：专门的起步/急停/原地转身过渡动画片段属 Stage 3 外部动捕资产替换范畴，当前尚未采购替换。

### C6：`dash` / `hit` / `cast_loop` 静态定格或近静止（P1）
- **复现结果**：基线 `dash` 稳态动度 `0.16°`（硬编码 `sample_t = 0.25`），`hit` 稳态 `0.79°`（静态 `9°` 偏转），`cast_loop` 稳态 `3.17°`（`0.47°/f`）。
- **修复方法**：`tripo_character_rig_3d.gd` 为 `dash` 恢复 `1.65×` 疾步采样并叠加御风前倾与摆臂；为 `hit` 实现主冲击仰退 + 阻尼回弹 + 颈部鞭打 + 双臂防卫曲线；为 `cast_loop` / `cast_release` 实现吐纳呼吸 + 左手道家剑诀圆弧轨迹与释放前推。
- **验证证据**：`3d_naturalness_after_v092.json` 实测稳态动度：`dash 77.85°`、`hit 20.95°`、`cast_loop 33.60°`；`verify_m2_gu_quantitative_gate.gd` 全部通过（无腕角/穿模回退）。
- **未完成项**：专属 `dash`/`hit`/`cast` 外部骨骼动捕片段留待 Stage 3 美术动画采购替换。

### C7：角色 Y 恒为 0、陷入江南石拱桥与忽略地形起伏（P0，实机确认）
- **复现结果**：基线探针实测石拱桥脚底误差 `1.659 m`，顾长青头顶仅露出桥面 `12.1 cm`。
- **修复方法**：`qinglan_stage_3d.gd` 实现 `sample_terrain_height`（与地形网格完全同公式）、基于真实顶面外法线（`ARRAY_NORMAL`）烘焙的可走表面高度图 `_register_walkable_surface`（覆盖听雨镇江南石拱桥 4cm 网格、青岚山道双木桥与苍木古窟双石阶），并在 `_process` 与 `sync_actor_state_3d` 中全程调用 `sample_ground_height`。
- **验证证据**：`3d_naturalness_after_v092.json` 13/13 桥面采样点 `max_abs_sole_deck_err_m == 0.000 m`，`min_head_above_deck_m == 1.779 m`；实机 1080p 图版 `ch01_tripo24_tingyu_bridge_1080p.png` 目视确认顾长青与沈清禾双足完整踩实桥面石阶。
- **未完成项**：无代码遗留项。

### C8：地面钳制被动抬升髋部与足锁未利用（P2）
- **修复方法**：已通过世界空间双骨支撑足锚定 IK 与精确 `ground_offset_y` 显著降低跑步支撑相偏移。
- **验证证据**：全部 13 名骨骼角色站立接地落于 `[+6, +14] mm`，顾长青全动作蒙皮最低点 `+0.92 mm`（`M2_QUANTITATIVE_GATE_ALL_PASSED`）。

### C9：SubViewport 固定 1920×1080 拉伸与亚像素抖动（P2）
- **修复方法**：`qinglan_stage_3d.gd` 监听视口 `size_changed` 动态同步 `SubViewport` 分辨率（`960×540` 至 `2560×1440`），并在 `zoom == 1` 时对 `display_sprite` 施加整像素对齐（`cam_center_2d.round()`）。
- **未完成项**：需在非 1080p（如 1440p / 720p）实体显示器上实机目视确认无锯齿或偏移。

### C10：角色偏暗、与地表光照能量脱节（P1，实测）
- **复现结果**：基线听雨镇实机躯干/周围青石地面亮度比仅 `0.268` (`33.1 / 123.4`)；根因是 `npr_wuxia_character.gdshader` 直接光乘 `1/PI (0.318)` 而 `wet_bluestone_3d.gdshader` 乘 `0.62`（差近 2 倍）且阴影底过低 (`0.08`)。
- **修复方法**：将 `npr_wuxia_character.gdshader` 直接光与反弹光能量对齐地表基线，加入角色专属天空半球补光与轮廓边缘光，完整保留抗荧光矿物色域防线（饱和度 ≤ 0.78）。
- **验证证据**：`3d_naturalness_after_v092.json` 听雨镇实机亮度比提升至 **`0.673`**（`83.0 / 123.4`，≥ 0.60）；Tier 4 全套视觉门禁（含 `< 0.2%` 荧光像素防线）13/13 PASS；实机听雨镇/苍木古窟 1080p 截图目视确认人物明朗清晰。
- **未完成项**：材质写实 PBR 与手绘宋明画风的长期统一属 Stage 4 贴图重绘范畴。

### C11：QA 门禁过宽与摆拍标注不诚实（P0 流程）
- **修复方法**：新建实机仿真探针 `probe_3d_naturalness.gd` 并默认失败即非零退出；收紧 `capture_ch01_tripo24_suite.gd` 全员接地至 `[-0.005, +0.020] m`（真实 `Skin.get_bind_pose` 采样）及 3D 石拱桥顶面高度校验；`compose_ch01_tripo24_plates.py` 与 `stage_gh_pages_release.py` 明确标注 `[棚拍单模型转台]`、修正 NPC 动作为 `idle/walk` 并如实标注 WebP/GIF 帧率。
- **验证证据**：`capture_ch01_tripo24_suite.gd` 全 5 分片 + `python3 -O compose_ch01_tripo24_plates.py` 全量通过（0 失败）。

### C12：审查台与实机动作不一致及 `u=0.78` 双臂平举（P1）
- **修复方法**：`gu_character_showcase.gd` 接入共享 `AnimClipTiming`，与实机共享三连剑时长与播速；`tripo_character_rig_3d.gd` 下调 `u=0.78` 左右肘部极向量消除 T-pose 僵硬外展，同时保持 `u=0.78` 跳变 `< 2.0 mm` 与腕角 `≤ 65°`。
- **验证证据**：`verify_m2_gu_quantitative_gate.gd` 全绿通过；更新后的 `gu_m2_full_action_ortho_matrix_1080p.png` 目视确认 ⑤ 号 `u=0.78` 双臂自然下沉。

### C13：全仓版本号不一致（P1）
- **修复方法**：新增根 `VERSION`（`0.9.2-slice`）与 `tools/sync_version.py`（含 `--check`），统一同步 `project.godot`、`SaveManager.GAME_BUILD`、`title_screen.gd`、`gu_character_showcase.gd`、Web 导出页与核验台；`SaveManager` 新增 `LEGACY_COMPAT_BUILDS` 并在 `T1-F15-01` 加入 `0.6.0-slice` 旧档只读加载回归测试。
- **验证证据**：`python3 tools/sync_version.py --check` PASS，`T1-F15-01` PASS（原盘旧档零改写）。

---

## 三、全量回归与导出验证记录

| 验证项 | 结果 | 备注 |
|---|---|---|
| `probe_3d_naturalness.gd` (OpenGL3) | **PASS (`0` failures)** | `docs/reviews/3d_naturalness_after_v092.json` |
| `verify_m2_gu_quantitative_gate.gd` (OpenGL3) | **PASS (`0` failures)** | `M2_QUANTITATIVE_GATE_ALL_PASSED` |
| `capture_ch01_tripo24_suite.gd` (5 分片) + `python3 -O compose_ch01_tripo24_plates.py` | **PASS (`0` failures)** | 含统一 `[-5,+20]mm` 接地与 3D 石拱桥高度门禁 |
| `python3 tools/sync_version.py --check` | **PASS** | `0.9.2-slice` |
| `python3 -O assets_src/tripo-batch-20261203-01/verify_archive.py` | **PASS** | 全部源资产完整性通过 |
| `python3 tools/manifest_guard.py --check` | **PASS** | 资产清单与 SHA-256 100% 一致 |
| 四层 E2E 全量回归 (`Tier 1 + 2 + 3 + 4`) | **216/216 PASS (100.0%)** | T1 91/91 · T2 91/91 · T3 21/21 · T4 13/13；正式存档 UNCHANGED |
| 三端构建导出 (`tools/export_builds.sh`) | **PASS** | Web `< 85.00 MiB`（详见下方构建输出） |

---

## 四、诚实声明：当前环境未完成项（严格遵循 `AGENTS.md`）

1. **硬件 GPU 实机可操作录像与 Gate 5 人工盲测**：本云端虚拟机仅有软件渲染器（Mesa `llvmpipe`），Web 版在无硬件 WebGL2 下无法流畅录屏；移动手感、斜向步态观感、三连剑取消手感、跨桥实机走位与非 1080p 窗口锐度仍需在真实硬件 GPU 设备上进行人工试玩与录屏验收。
2. **Stage 3 外部动捕动画资产扩充**：`dash`、`hit`、`cast_loop`、`cast_release` 目前已用动态多骨骼运动学曲线取代定格/静止叠加，后续如需进一步提升影视级演出质感，仍需按 `AB-14` 目标清单引入专属外部动捕片段（并替换敌人共享的单段 `slash` 切分）。
3. **Stage 4 材质风格深度重绘**：本轮已通过角色光照能量对齐与半球补光解决角色过暗问题（躯干/地面亮度比 `0.268 → 0.673`），而 Tripo 写实 PBR 贴图与场景手绘水墨材质的长期风格化统一仍属后续美术资产迭代范畴。
