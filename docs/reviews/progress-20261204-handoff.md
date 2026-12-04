# 《尘缘问道》跨会话交接进度文档（2026-12-04）

- **目标仓库**：`GOD-OF-PPT/chenyuan-xianxia`（`https://github.com/GOD-OF-PPT/chenyuan-xianxia`）
- **开发分支**：`codex/integrate-ch01-24-tripo-assets`（已跟踪 `origin/codex/integrate-ch01-24-tripo-assets`）
- **关联 PR**：[PR #48](https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/48)（承接 [PR #47](https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/47) `6108c993f96038eb0c12e356e599e5b5051c3d78` 与 [PR #46](https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/46)）
- **当前线上预览（M1 基线部署 `origin/gh-pages` @ `61b4c297`）**：
  - 24 项 3D 资产验收页：`https://god-of-ppt.github.io/chenyuan-xianxia/ch01-tripo24-review.html`
  - 顾长青交互展台：`https://god-of-ppt.github.io/chenyuan-xianxia/?viewer=gu`（待下一会话完成 M2 终检与重导出后同步刷新至最新 `__BUILD_TAG__`）

---

## 一、新会话一键续跑提示词（直接复制给新会话即可）

```text
/goal 请读取仓库内交接文档 `docs/reviews/progress-20261204-handoff.md`，在当前分支 `codex/integrate-ch01-24-tripo-assets`（PR #48）上继续完成 Milestone M2（顾长青 v0.9.0/acaba3d1 专项返修 → v0.9.1）剩余的量化闸门验证、同机位前后对照/慢放逐帧录像与关节曲线采集、三端导出、216 项四层 E2E 回归、逐项“复现结果—修复方法—验证证据—未完成项”正式报告落盘，以及 `origin/gh-pages` 版本一致部署与 PR #48 更新。严格遵守 `AGENTS.md` 纪律。
```

---

## 二、总体里程碑状态总览

| 里程碑 | 范围概述 | 当前状态 | 验证状态（诚实记录） |
| :--- | :--- | :--- | :--- |
| **Milestone M1** | 第一章 24 项 Tripo 3D 资产 Godot 正式接入（12 静态 + 12 骨骼 / 38 动作、水密 LOD0+LOD1、碰撞/屋顶切隐/武器挂点、`<85 MiB` WebGL2） | **100% 已完成并推送**（提交 `1986fa5` → `56a625f` → `51a4f37`） | **已通过真实验证**：`verify_archive.py` 24/24、`manifest_guard.py` 100% SHA-256、WebGL2 `82.46 MiB`、四层 E2E `216/216 PASS`（于 `51a4f37`），已部署 `gh-pages`（`61b4c297`） |
| **Milestone M2** | 顾长青（`?viewer=gu`）针对 `v0.9.0 / acaba3d1` 造型、运动学/握持、`u=0.78` 拔收剑、平地/倒地接触、鞘发穿插、衣摆内衬、`alpha=0` 残留、HUD 三角面与运行包版本一致性返修 | **复现数据、设计文档、灰模重塑、重绑定、动作重烘焙、10 项 Shader、运行时控制器及 QA 闸门脚本已全部落盘提交** | **代码/资产编译导入与台账门禁已通过**（`godot --headless --path project --import` 0 错误、`manifest_guard.py` 373 项通过、`T1-F15-06`/`T2-F15-05`/`T2-F16-03`/`T2-F16-05` 通过）；**M2 量化门禁实跑、视频/曲线板合成、重导出、全量 216 项 E2E 与 `gh-pages` 刷新待下一会话执行** |

---

## 三、Milestone M1 已完成交付摘要（提交 `51a4f37`）

1. **4K 母盘只读归档**：`assets_src/tripo-batch-20261203-01/` 24 项 4K PBR+Delight 母盘、参考图、提示词、许可依据与 QA 原封未改，`python3 assets_src/tripo-batch-20261203-01/qa/verify_archive.py` 校验 `24/24 passed`。
2. **24 项运行时目标映射与水密 LOD**：全部映射至 `project/assets/models/{weapons,props,characters,enemies,pets,world}/`（静态 12 项、骨骼 12 项；人形 65 骨，狼王 41 / 腐狼 43 / 火狐 39 / 玄甲龟 33 骨）；48 个 `LOD0+LOD1` 网格 `nm=0, deg=0`，24 个 `LOD1` `bnd=0`，四足/人形 `LOD1` 手爪保留 `182–863 >= 80` 面，`Top200Area% <= 44.68% < 55%`。
3. **运行包预算与回归**：WebGL2 `index.pck + index.wasm = 82.46 MiB < 85.00 MiB`（56 个 `<= 1.5 MiB` 分片），在 `51a4f37` 完成 `216/216` E2E 全绿验证。

---

## 四、Milestone M2（顾长青返修）已完成内容明细

### 1. 基线问题逐项复现与锁定正交机位归档（已提交至 `docs/reviews/gu_rehab_20261204/`）

针对审查报告指出的 `v0.9.0`（构建 `acaba3d1`）及本分支 M2 返修前基线（`51a4f37`）已完成精确量化复现，并将锁定机位参数、复现 JSON 与修复前灰模正交底片全部入库保存，新会话无需回退历史提交重拍基线：

- **锁定正交机位规范**：`docs/reviews/gu_rehab_20261204/baseline/unified_ortho_camera_specs.json`（全身正交 `ortho_scale=1.92m` `0°/-90°/180°`、面部近景正交 `ortho_scale=0.26m` `0°/-35°/-90°`、眼睑微距正交 `ortho_scale_w=0.125m`）。
- **修复前运动学/接触基线 JSON**：`docs/reviews/gu_rehab_20261204/baseline/baseline_gu_kinematics_and_grip_summary.json`
  - 复现确认：三连剑 `t=0.1167s` 前臂—手掌夹角 `158.58°`（明显反折）；`t=0.2500→0.2667s` 单帧手掌翻转 `118.95°`；拔收剑跨越 `u=0.78` 时剑柄位移跳变 `129.77 mm`（实时步进峰值 `130.62 mm`）；三连剑鞋底最低 `-16.55 mm`、跑步 `-6.58 mm`、独立调用 `down` 状态最低 `-222.26 mm`；背鞘与马尾穿插深度 `18.78 mm`；`alpha=0` 残留 `12.5%` 抖动像素与阴影；展台 HUD 对新版武器少计 `6,886–21,530` 三角面。
- **修复前后网格/比例/折面/眼睑量化 JSON 与灰模底片**：
  - 修复前：`docs/reviews/gu_rehab_20261204/baseline/baseline_gu_mesh_proportions_facets_eyelids.json` 及同目录 9 张锁定正交灰模底片（`clay_fullbody_*`、`clay_face_closeup_*`、`clay_eyelid_macro_*`）。
  - 修复后（绑定前/绑定后核查）：`docs/reviews/gu_rehab_20261204/after_gu_mesh_proportions_facets_eyelids.json` 与四联对照图 `docs/reviews/gu_rehab_20261204/plate_04_before_prebind_after_idle_comparison.png`。

### 2. 文档先行与资产台账更新（已提交）

- `docs/design/20-art-bible.md`（`AB-13 v0.9.1`）：增补成年剑修绑定前灰模正交比例（肩宽/头高、锁骨斜率、胸—腰封—胯三段比）、鼻翼/口角/下颌去棱面平滑法线、3D 眼睑零缝隙闭合及双层共轴衣摆内衬规范。
- `docs/design/30-tech-architecture-godot.md`（`TA-08 v0.9.1`）：增补 `25%/55%/20%` 肩—前臂—腕扭转分配、真实剑柄三角面 15 指节接触、`u=0.78` $C^2$ 抽剑退出补偿、动态蒙皮包络接地钳制、`alpha <= 0.001` 零残留裁切、实载资源统计及版本锁定发布约定。
- `docs/asset-manifest.json` & `assets_src/characters/gu_changqing/tripo-20261203/{provenance.json, README.md}`：已同步最新 `gu_changqing.glb` SHA-256（`1c5f2d93ef4fe463103bfa2b7c223473c3d1a55eb9e21d381819ab8befb821b4`），`python3 tools/manifest_guard.py --check` 校验 373 项全部通过。

### 3. 基础造型重塑、重绑定与武学动作重烘焙（已提交）

- **离线造型/拓扑/重绑定管线**：`assets_src/characters/gu_changqing/tripo-20261203/processing/upgrade_gu_v3_blender.py` → 生成 `project/assets/models/characters/gu_changqing.glb`
  - **绑定前灰模比例校正**：展宽肩峰并抬平锁骨斜率，上胸前庭增厚 `+12.5 mm`，拉长上身胸腔段并收窄腰封高度（`~70 mm`），协调胸腔—腰封—腰胯三段比例（头顶总高 `1.7635 m`，发髻顶 `1.780 m`）。
  - **面部去棱面与平滑法线**：移除自定义拆分法线（面部 `split_normal_verts = 0`、`flat_shaded_polys = 0`），对下颌缘稀疏大三角执行自适应细分与保体积 Taubin 光顺，保留鼻翼/唇峰解剖结构。
  - **3D 眼睑零缝隙全闭**：校准上下睑弧面与眼球包络，`LOD0`（`95,420` 面）、`LOD1`（`31,488` 面）、`LOD2`（`18,128` 面）全闭（`1.0`）直视射线暴露眼球面积均为 `0.00 mm²`。
  - **双层共轴衣摆内衬**：为下摆生成 `2,170` 个共享骨骼权重且法线内翻的内衬顶点，消除背面黑面与单面折痕穿帮。
- **武学动作重烘焙与握持校准**：`tools/build_gu_martial_anims.gd` → 生成 `project/src/presentation/world3d/actors/gu_wuxia_anims.res`（SHA-256: `b6a640c67b83894aff800d0e5b708bbcfdeb5d5e5ff821b065aa1b082d83fd0e`）与 `project/src/presentation/world3d/actors/gu_rig_calibration.gd`
  - 重算肩—肘—前臂—腕轴向与 `25%/55%/20%` 旋前/旋后分配，限制腕部锥角 `<= 62°`，消除三连剑 `t=0.1167s` 反折与 `t=0.2500→0.2667s` 手掌急翻。
  - 基于真实 `w_qingfeng_sword_t1` 剑柄三角网格表面法线重做右手 15 个指节表面接触包络（`[-0.2 mm, +1.0 mm]`）。
  - 全动作 120Hz 烘焙期对 `LOD0/1/2` 鞋底最低点施加接地抬升裕量（`>= +1.8 mm`）。

### 4. 运行时控制器、10 项 Shader、HUD 统计与自动化门禁脚本（已提交）

- **运行时角色与世界控制**：
  - `project/src/presentation/world3d/actors/tripo_character_rig_3d.gd`：实现 `u=0.78` 抽收剑退出阶段五次多项式 $C^2$ 世界位姿连续补偿、IK 后全骨架快照跨状态切换（消除动作切换翻转）、独立 `down` 半跪力竭姿态 + 动态蒙皮网格最低点接地钳制（正式控制器 `procedural_actor_3d.gd` 同步核对零重复抬升）、3D 背鞘胶囊体对马尾骨骼链侧向偏转防穿插、`ground_offset_y` 任意赋值（含 `0.1 → 0.0`）无条件重算根高度，以及每帧末尾同步刷新 `BoneAttachment3D`。
  - `project/src/presentation/ui/gu_character_showcase.gd`、`tripo_quadruped_rig_3d.gd`、`tripo_world_asset_loader_3d.gd`、`qinglan_stage_3d.gd`、`qinglan_world.gd`：修正展台 HUD 动态统计全部已挂载武器/剑鞘/角色网格实例的真实渲染三角面数，并从实际加载的 `Mesh`/`Texture2D` 资源精确统计运行时显存/包体预算与构建号。
- **Shader 透明裁切与衣摆法线保护**（`project/src/presentation/shaders_3d/` 下全部 10 个 `.gdshader`）：
  - 在 `cel_ink_actor`、`cel_ink_arch`、`foliage_ink_card`、`ink_outline_hull`、`npr_tripo_world_prop`、`npr_wuxia_character`、`npr_wuxia_eyeball`、`npr_wuxia_outline`、`pbr_ink_outline`、`pbr_song_actor` 中统一增加 `alpha <= 0.001` 主通道与阴影通道双 `discard`（根除 `alpha=0` 时的 Bayer 抖动残留像素与残留投影），并保护衣摆双面法线与内衬描边剔除。
- **M2 量化门禁、录像图板与发布脚本（位于 `tools/qa_capture/`）**：
  - `verify_m2_gu_quantitative_gate.gd`：覆盖待机、行走、跑步、三式连击、正反与中途打断拔收剑、受击、倒地、施法、暂停恢复、`30/60/120 Hz`、`LOD0/1/2`、`ground_offset_y` 复位、`alpha=0`、26 项 HUD 三角面误差与实载资源预算的自动化硬门禁脚本。
  - `capture_gu_v3_audit_suite.gd` & `compose_gu_v3_audit_plates.py`：生成同机位灰模/贴图前后对照大图、9 动作正侧背三视图矩阵、运动学连续性曲线板与慢放/逐帧动态 WebP/GIF（默认自动读取 `docs/reviews/gu_rehab_20261204/baseline`）。
  - `render_and_audit_after_gu.py`、`build_gu_rehab_markdown_report.py`、`stage_gh_pages_release.py`：Blender 灰模复核脚本、逐项 Markdown 验收报告生成脚本与版本锁定的 `gh-pages` 分片打包脚本。

---

## 五、下一会话待执行收尾清单（按序执行）

> **重要提醒（`AGENTS.md` 硬性约束）**：
> 1. 严禁盲目执行 `git add -A` 或 `git add .`（`T2-F16-01` 严禁 `.agents/*`、`PROJECT.md`、`TEST_READY.md`、`builds/*`、`saves/*.json` 入库）。
> 2. 所有 Godot 命令行调用必须通过 `XDG_DATA_HOME` 指向临时隔离目录，严禁污染正式存档目录。
> 3. 以下步骤在未实跑通过前**不得**标记为已通过。

### Step 1：新会话环境检查与隔离导入
若新会话在新 VM 启动，先检查 `godot`（4.3）、`blender`、`xvfb-run`、`ffmpeg`、`cwebp`/`img2webp` 是否在 `PATH`（若缺则按仓库既有脚本或 `env-setup` 技能安装），随后执行隔离导入：
```bash
mkdir -p "$HOME/.cache/chenyuan_qa/xdg_data" "$HOME/.cache/chenyuan_qa/xdg_cfg" "$HOME/.cache/chenyuan_qa/xdg_cache"
XDG_DATA_HOME="$HOME/.cache/chenyuan_qa/xdg_data" \
XDG_CONFIG_HOME="$HOME/.cache/chenyuan_qa/xdg_cfg" \
XDG_CACHE_HOME="$HOME/.cache/chenyuan_qa/xdg_cache" \
godot --headless --path project --import
```

### Step 2：运行 M2 全状态量化硬门禁（`verify_m2_gu_quantitative_gate.gd`）
```bash
mkdir -p "$HOME/.cache/chenyuan_qa/gu_v3_published"
GU_PUB_DIR="$HOME/.cache/chenyuan_qa/gu_v3_published" \
XDG_DATA_HOME="$HOME/.cache/chenyuan_qa/xdg_data" \
XDG_CONFIG_HOME="$HOME/.cache/chenyuan_qa/xdg_cfg" \
XDG_CACHE_HOME="$HOME/.cache/chenyuan_qa/xdg_cache" \
godot --headless --path project -s res://../tools/qa_capture/verify_m2_gu_quantitative_gate.gd
```
- 检查输出的 `$HOME/.cache/chenyuan_qa/gu_v3_published/m2_quantitative_verification.json` 是否 `overall_pass == true`；若有任一子项超阈值，先定位修复并重跑至 100% 通过。

### Step 3：采集统一镜头对照图板、慢放/逐帧录像、关节曲线与正式游戏实机画面
```bash
mkdir -p "$HOME/.cache/chenyuan_qa/gu_v3_audit_suite" "$HOME/.cache/chenyuan_qa/ch01_tripo24_qa" "$HOME/.cache/chenyuan_qa/ch01_tripo24_published"

GU_AUDIT_OUT="$HOME/.cache/chenyuan_qa/gu_v3_audit_suite" \
XDG_DATA_HOME="$HOME/.cache/chenyuan_qa/xdg_data" \
xvfb-run -a -s "-screen 0 1920x1080x24" \
godot --path project --rendering-driver opengl3 -s res://../tools/qa_capture/capture_gu_v3_audit_suite.gd

GU_AUDIT_OUT="$HOME/.cache/chenyuan_qa/gu_v3_audit_suite" \
GU_PUB_DIR="$HOME/.cache/chenyuan_qa/gu_v3_published" \
python3 tools/qa_capture/compose_gu_v3_audit_plates.py

TRIPO24_AUDIT_OUT="$HOME/.cache/chenyuan_qa/ch01_tripo24_qa" \
XDG_DATA_HOME="$HOME/.cache/chenyuan_qa/xdg_data" \
xvfb-run -a -s "-screen 0 1920x1080x24" \
godot --path project --rendering-driver opengl3 -s res://../tools/qa_capture/capture_ch01_tripo24_suite.gd

TRIPO24_AUDIT_OUT="$HOME/.cache/chenyuan_qa/ch01_tripo24_qa" \
TRIPO24_PUB_DIR="$HOME/.cache/chenyuan_qa/ch01_tripo24_published" \
python3 tools/qa_capture/compose_ch01_tripo24_plates.py
```
- 逐张使用 `view_file` 人工核验灰模正侧背与脸部近景、眼睑微距、三连剑/拔收剑慢放逐帧、鞋底实际高度与剑柄指节接触及正式游戏实机画面。

### Step 4：冻结代码、重导出三端构建并运行 216 项四层 E2E 全量回归
```bash
bash tools/export_builds.sh
python3 tools/manifest_guard.py --check
python3 tools/run_all_checks.py
```
- 确认 `builds/web/index.pck + builds/web/index.wasm < 85.00 MiB` 且 `216/216 PASS`（正式存档零改动）。

### Step 5：生成正式返修验收报告、推送分支并同步部署版本一致的 `origin/gh-pages`
1. 使用 `tools/qa_capture/build_gu_rehab_markdown_report.py` 生成逐项“复现结果—修复方法—验证证据—未完成项”报告 `docs/reviews/gu-changqing-v0.9.0-remediation-report.md`（回填最终提交号与资源 SHA-256）。
2. 显式暂存 `assets_src/ docs/ project/ tools/`（复核 `T2-F16-01` / `T2-F16-05`），提交并推送到 `origin/codex/integrate-ch01-24-tripo-assets`。
3. 使用 `tools/qa_capture/stage_gh_pages_release.py` 将最新 `builds/web` 分片、`window.__BUILD_TAG__ == <FINAL_SHORT_SHA>`、`gu-review.html`（及 `gu-review-assets/*`）与 `ch01-tripo24-review.html`（及 `ch01-tripo24-review-assets/*`）同步发布至 `origin/gh-pages`，核验线上页面与运行包版本完全一致并更新 PR #48 说明。
