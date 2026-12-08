# 31 · 《尘缘问道》内容生产与质检管线规范（Content Pipeline）

- **文档版本**：v1.0（基于 2026-11-25 访谈拍板编制）
- **状态**：已定稿
- **前置依赖**：[`20-art-bible.md`](20-art-bible.md) · [`22-audio-direction.md`](22-audio-direction.md) · [`30-tech-architecture-godot.md`](30-tech-architecture-godot.md)
- **下游文档**：`40-vertical-slice-plan.md`

---

## 1. 设计目标

在“AI 代理写代码/配表 + AI 初稿人工精修美术 + 负责人把关审美”的敏捷制作模式下，建立一套**Git Diff 完全透明、编译期自动抓虫、100% 版权可追溯**的工业级单机生产管线，彻底杜绝手填二进制面板配错数值或未校色生图混入工程。

---

## 2. 配表、剧本与关卡的四条标准流水线

### 2.1 游戏数值与物品配表管线（Human-Readable JSON）

- **唯一真源（Single Source of Truth）**：所有技能、专精节点、奇门阵法、装备、丹方、怪物、灵宠与兽诀统一存放在 `project/data/*.json`（按模块拆分，格式化缩进 2 空格，Git PR 一眼看清每一行数值改动）。
- **Schema 强校验**：每张 JSON 表配套一份 JSON Schema 定义，由 `tools/validate_data.py` 在提交与 CI 时自动检查：
  - 必填字段、枚举合法性（如五行仅限 `metal/wood/water/fire/earth/none`）；
  - **跨表引用零断链**：丹方引用的灵草 ID、首领掉落的妖核 ID、技能挂载的图标与音效路径必须 100% 存在；
  - **预算越界拦截**：单件装备绿字总权重不得超出 `11` 号文档对应品阶预算上限。

### 2.2 叙事剧本与本地化管线

- 对话与支线事件采用结构化 `project/data/dialogues/chXX_*.json` 编写，内置状态条件语法（如 `"require_bond": {"shen_qinghe": 2}`）与结果动作（如 `"grant_clue": "clue_yaolu_spy"`）。
- 运行 `tools/extract_locales.py` 一键同步生成/更新 `project/locales/zh_CN.csv`，自动检测孤儿翻译键与超长溢出文本（单屏对话栏不超过 2 行 × 34 汉字，保持古典精炼呼吸感）。

### 2.3 美术与音频资产入库质检管线（`manifest_guard`）

承接 `20-art-bible.md` 五步铁律，任何放入 `project/assets/` 的 `.webp / .png / .ogg / .wav` 文件必须通过 `tools/manifest_guard.py --check`：

1. **原始工程留档**：对应的未合并图层稿、AI 垫图与修整前后对比稿存放于仓库 `assets_src/`（打包发行时自动排除 `assets_src/`，不占玩家硬盘）；
2. **台账强制字段**：`docs/asset-manifest.json` 必须完整记录每项资产的 `path`、`category`、`dimensions`、`sha256`、`creation_method`（工具版本 + 核心风格提示词 + 人工修整工序说明）与 `license`；
3. **规格自动门禁**：自动校验立绘透明通道无残损、UI 切片九宫格边距合法、不存在任何标记为 `Unrecorded` 的黑户文件。

### 2.4 区域箱庭关卡“白盒 → 精修”三步法

严禁还没验证拉怪动线就直接画精美大图返工！每张区域地图与奇门迷宫严格分三步交付：

1. **阶段 A · 逻辑坐标与灰盒验证（Greybox）**：在 `2400×1400` 逻辑空间确立 35° 正交三维双射、障碍半径、巡逻怪（110）路径、五行禁制门与回环石门，验证拉怪与动线节奏；
2. **阶段 B · 原生 Godot 3D API 立体建造与蒙皮校准**：通过 `SurfaceTool`、`ArrayMesh`、`MultiMeshInstance3D` 与 `Skeleton3D` 参数化生成反宇飞檐古建、倒角青石板、分节翠竹与三渲二骨骼角色，校准屋檐 `55%` 遮挡半透与脚底 `Y=0` 接地精度；
3. **阶段 C · 立体光影与音景封版**：挂载 `DirectionalLight3D` 实时阴影、`OmniLight3D` 丹炉/石碑冷暖点光、`CPUParticles3D` 斜风雨竹与双轨无缝音乐触发区。

---

## 3. 验收标准

- 克隆仓库后仅需一行命令 `python3 tools/run_all_checks.py`（串联配表校验、经济防套利、Manifest 溯源、Godot 无头单测与战斗仿真矩阵），全绿退出码 `0` 方可合入 `main`。

---

## 4. 决策记录

| 编号 | 议题 | 拍板结论 |
|---|---|---|
| CP-01 | 配表格式与自动化门禁 | 采用 Git 友好的纯文本 JSON 源配表 + 编译期静态外键/预算/防套利/字号/Manifest 全自动校验脚本 |
| CP-02 | 原生 Godot 3D API 程序化内容管线（v0.5.0） | 场景三维建筑、山石水体、植被、骨骼角色与立体刀光统一使用纯强类型 GDScript 调用 Godot 4.3 原生 3D API 确定性生成，Git Diff 100% 文本可读且零二进制贴图膨胀；保留立绘/UI/音频经 `manifest_guard.py` 强校验 |
| CP-03 | 手绘背景加 3D 角色离线出图、对齐检查与蒙版提取管线（Painted Backdrop Spike） | 建立 `tools/painted_bg/` 六步可复现工具链（白模五图渲染 → Gemini 构图/分块出图与 `gen_log.jsonl` 全量留痕 → 多频段融合 + 宋明矿物 LUT → 轮廓/碰撞对齐门禁 → GrabCut 遮挡蒙版与基线提取 → 静态对照审核页），强制执行“仅限自有参考图、环境变量提供密钥、R0–R4 逐级停机待审、单区 `.pck` 增量 `≤ 6 MB`”纪律 |

## 5. 3D 角色母模入库补充（2026-12-03）

- 用户确认的顾长青 Tripo 母模保存于 `project/assets/models/characters/gu_changqing.glb`，供后续角色制作或单独预览。此次仅完成资产入库，不改变现有角色控制器、场景镜头或战斗逻辑；后续运行时替换或序列帧烘焙另行核对美术与运行时规格。
- `.glb` 纳入 `manifest_guard` 的 SHA-256、源文件与许可登记检查。几何、骨骼和动画质量由单独的导入/采样记录证明，台账检查不替代这些验证。
- 原始生成模型、原始绑定导出、参考图、完整提示词、任务编号、处理脚本和权利依据保留在 `assets_src/characters/gu_changqing/tripo-20261203/`；预览与验证证据见 `docs/reviews/gu-changqing-3d-20261203.md`。

## 6. 第一章 3D 动作素材入库与感知自然度门禁（v0.9.2）

1. **必备动作片段清单与溯源**：
   - 主角与同伴：`idle / walk / run`、起步/急停/180°转身、三连击（预备-命中-收势）、`dash`、前后受击、倒地与起身、死亡、施法循环与释放、拔剑与收剑。
   - 人形敌人：`idle / walk / run`、攻击 ×2、受击、死亡、瘴巫施法。
   - 城镇 NPC：`idle` 变体、`walk`、交谈手势；四足异兽/灵宠：`idle / walk / run`、扑咬、前扑、受击、死亡、狼王咆哮。
   - 凡引入动捕或手调外部动作文件，必须在 `assets_src/` 保留源重定向工程与授权协议并在 `docs/asset-manifest.json` 登记来源、许可证与 SHA-256。
2. **时序与零打滑地速表（`project/data/anim_clip_timing.json`）**：
   - 每个移动片段必须通过 `tools/qa_capture/probe_3d_naturalness.gd` 实测并登记零打滑地速（`ground_speed_mps`）；攻击片段登记 `{clip, play_rate <= 1.3, hit_u, cancel_u, recovery_blend}`，供实机与展台共享。
3. **感知自然度硬门禁（`tools/qa_capture/probe_3d_naturalness.gd`）**：
   - 接地误差统一收紧至 `[-0.005, +0.02] m`；石拱桥/木栈桥跨桥鞋底高度差 `≤ 0.01 m`；8 方向支撑相打滑 `≤ 0.10 m/s` 且 `≤ 3%`；斜向朝向偏差 `≤ 3°`；攻击完播率 `≥ 90%`（或明确收势混合接管）；3D 前冲根节点位移误差 `±20%`；角色躯干亮度/脚下地面亮度 `≥ 0.60`；全入口版本号一致。

## 7. 手绘背景离线出图与质检管线（Painted Backdrop Spike · CP-03）

对应实施规格 [`../plans/painted-bg-spike.md`](../plans/painted-bg-spike.md) 与第二区推广规格 [`../plans/painted-bg-qinglan-pass.md`](../plans/painted-bg-qinglan-pass.md)，离线工具统一放置于 `tools/painted_bg/`（按 `--zone` 支持 `tingyu_town`、`qinglan_pass` 等全章箱庭区域，审核页按区域独立输出如 `painted-bg-review.html` / `qinglan-pass-review.html`），源资产归档于 `assets_src/painted_bg/`，运行时资产与配表分别落入 `project/assets/painted_bg/<zone_id>/` 与 `project/data/painted_bg/<zone_id>.json`：

1. **六件套离线工具职责**：
   - `render_whitebox.gd`（Godot，`xvfb` + `--rendering-driver opengl3` + 隔离 `XDG_*` 目录）：按区域 ID 导出 `2400×1400` 的五张基准图——① 白模颜色图（按材质类别平涂 + 左上太阳光，相邻民居须按屋顶/层数/披檐差异化且白天仅药庐与茶寮点灯，含演武空地压实地坪与矮木栏）；② 物体 ID 图及 `id_legend.json`；③ 16 位深度图；④ 边缘图（ID 与法线不连续处）；⑤ 旧版 3D 画面对照图。**角色、NPC、灵宠、3D 练功木桩与静止交互物一律隐藏并在原位补齐干净地面**。
   - `gen_backdrop.py` / 局部补画脚本：读取白模颜色图、项目自有风格参考图（仅限 `assets_src/painted_bg/style_refs/` 或已登记自有资产，自动拦截任何外部未登记输入）与版本化提示词模板 `prompts_v*.md`，支持整幅构图、重叠分块与**局部重绘补丁（inpaint）**，逐次追加记录 `gen_log.jsonl`（模型名、UTC 时间戳、提示词版本、输入文件 SHA-256、输出文件 SHA-256）。
   - `stitch_and_grade.py`：对分块细化稿与局部重绘补丁（含静止交互物入画、民居差异化及西北民居屋顶/西侧山墙间距修整、演武空地压实地坪与矮木栏、东/北菜畦田埂与土地庙/石敢当、可见拱券石拱桥）执行多频段融合，叠加主街湿青石低透明度倒影与远景/边缘雨雾收边，套用 `tools/build_step2_assets.py::apply_song_ming_lut`（`sat_scale = 0.88`）统一宋明矿物色温，直出原生 `2400×1400` 定稿（禁止二次缩放）。
   - `check_alignment.py`：对比定稿、白模边缘图、ID 图与更新后的全镇 2D 碰撞墙数据，统计关键遮挡物（屋檐、院墙、木栏、门楼、树冠）轮廓边缘距离（门禁：平均 `≤ 4 px`，P98 `≤ 12 px`）、可行走边界偏差（门禁：`≤ 6 px`）与 2D 碰撞墙对新白模偏差（门禁：`≤ 8 px`），输出 JSON 报告与叠加诊断图。若同一分块重试 5 次以上仍不达标，立即停机报告审核人（未经审核人书面批准不得擅自启用本地 ControlNet 备选方案）。
   - `extract_occluders.py`：以物体 ID 区域与白模 `depth16.png` 三维表面几何初始化（**`H1`：`tree` 与 `bamboo` 强制导出为 `"proxy": "card"` 停用旧 3D 镂空叶卡，实心结构保留 `"proxy": "mesh"`**；定稿模式下自动合并被绘制并入父树冠的白模子植被，从竹木蒙版中扣除相邻建筑屋顶，**并自动扣除所有可走台阶、门槛与地面台基，确保竖立卡片基线严格落于台阶顶端/柱脚与实体墙面一线，符合 G2 规则**），并用 OpenCV GrabCut（BSD 许可，零外部权重）贴合手绘边缘，导出每件遮挡物与静止交互物的高亮/遮挡蒙版 PNG 及地图像素空间基线折线 `baseline_px`。
   - `build_r3_closeups.py` & `build_review_page.py`：先由 `build_r3_closeups.py` 从当前批次新生成的主审静帧、8 检查点与环扫图确定性裁切生成全部局部对比图并输出 `r3_capture_manifest.json`；再由 `build_review_page.py` 汇总生成 `painted-bg-review.html`（含顶部快速跳转导航、新旧对比滑块、候选网格、对齐叠加图、R3 6 机位并排静帧、前后对比板、全量门禁表与打分表），自动执行 `git merge-base --is-ancestor` 校验四分支合流、执行 **`H2` `r3_capture_manifest.json` 批次 SHA-256 校验（严禁任何未重采旧图改名 `_<sha7>` 冒充新构建，发现不匹配即报错中止）** 并要求完整 `occlusion_8_checkpoints_gate`、`g2_yaolu_main_hall_steps_gate`、`occluder_ring_scan_gate.reference_mode == "legacy_3d_ab"`、`idle_grounding_stability_gate` 与 `training_ground_dummy_gate`，未获审核人本人签收前严禁标注“已签收”，随 `gh-pages` 预览发布。
2. **人工审核节点与入库合规**：
   - 全流程严格执行 **R0（风格目标 3–5 张）→ R1（整镇构图稿 10–20 张与 `sun_dir` 确认）→ R2（分块融合定稿与局部重绘）→ R3（四分支合流后游戏内 6 机位合成静帧与画风融合门禁）→ R4（R3 签收后硬件 GPU 桌面与 Web 端 `≥ 30 fps` 实时实机录屏）** 五道人工闸门，每一节点交付审核包后必须停下等待审核人结论并写入 `docs/reviews/painted-bg-spike/R*.md`。
   - PR #55 的 Tripo 交互物 `.glb` 仅保留在 `assets_src/` 作为局部重画结构参考，不进入运行时；听雨镇演武空地 3D 练功木桩保持实时三维渲染于 `LAYER_MAIN_3D`（不压入底图且不计入 `LAYER_ACTOR_MASK` 玩家单身门禁视口），新增受击声效（如 `sfx_wood_dummy_hit.ogg`）须由 `assets_src/audio/*.wav` 源程序化合成并随 `backdrop.png`、蒙版 PNG 一并在 `docs/asset-manifest.json` 登记生成脚本/模型、提示词版本、修整说明、许可证与 SHA-256，维持单区域手绘包体增量 `≤ 6 MB`。


