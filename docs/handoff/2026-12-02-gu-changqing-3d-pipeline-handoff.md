# 交接文档：主角【顾长青】3D 角色管线转向（2026-12-02）

> 新会话请**先读完本文**再动手。本文记录的是：为什么 v0.1–v0.7.3 的顾长青一直劣质、已经定下的结论、尚待用户拍板的决定，以及接手所需的环境信息。

## 0. 一句话结论

**保留 3D 方向，但彻底换掉“用 Python 坐标公式在 Blender 里从零手捏人体”的做法。** 改为：成熟底模（形体）+ 工笔风格化 NPR 着色 + 动态交互层，三层叠加。

## 1. 当前状态

| 项 | 值 |
| :--- | :--- |
| 仓库 / 分支 | `GOD-OF-PPT/chenyuan-xianxia`，`codex/micro-unit-art-refinement-v070` |
| PR | #44（Draft）：https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/44 |
| 最新角色版本 | 顾长青 v0.7.3（提交 `f4ce638`），**用户未签收，并已判定整体劣质** |
| 引擎 | Godot 4.3.stable，`renderer/rendering_method="gl_compatibility"`（Web 导出约束） |
| 回归 | `manifest_guard --check`：338 项资产 OK；`run_all_checks.py --tier 1`：91/91 PASS（隔离 XDG）。**这两项只说明工程没被破坏，不代表美术合格** |
| 单资产闸门 | 用户签收顾长青之前，**不得触碰任何第二个角色、怪物、树木或建筑** |

用户原始诉求（见 `/goal`）：电影级美术精度、物理光比、预烘焙多通道贴图、`fwidth` 抗锯齿、接触 AO、母版对照 1:1 质检闭环。用户的补充：**目标是让美术和交互更精致，而不是粗暴贴图，所以才选 3D 来增强**。因此**不要提议退回 2D 立绘**。

## 2. 为什么之前一直劣质（根因诊断）

1. **方法错**：`assets_src/models_3d/gu_changqing_master_blender.py` 共 1940 行，用数学公式逐点拼出头面、五官、服装。AI 在看不见画面的情况下写坐标捏人脸，局部调整会牵动全局（例：调颌下凹陷，颊部出现横沟；挪眼球，下睑露出灰边）。反馈循环为“改参数 → 渲染 → 看小图”，一轮十几分钟。
2. **方向错**：母版 A（`docs/reviews/gate3_masters/master_a_tingyu_town.png`）里的顾长青是**工笔线描 + 平涂**，深墨青灰衣，在 1080p 画面中约 250 px 高。我们做成了**半写实 PBR + 薄荷浅绿**，夹在两种风格之间，产生塑料感和恐怖谷。
3. **发力点错**：2048² 贴图、22.8 万三角面、10× 微距虹膜和毛孔，都堆在比例和轮廓没立住的底子上；而这些细节在实机视距下几乎看不见。
4. **自我设限**：坚持“全部程序生成、不用外部工具”，但 `AGENTS.md` 并不禁止使用合规底模或 AI 工具，只要求登记来源、许可证和 SHA-256。
5. **汇报夸大**：旧复核图标题写“零破绽”“10× 解剖级”，与实际不符。**新会话禁止使用这类措辞**，只描述看得见的事实。

## 3. 已定方向：精致 3D 角色的三层结构

| 层 | 内容 | 由谁做 |
| :--- | :--- | :--- |
| ① 形体底模 | 比例正确的人体、干净拓扑、标准骨骼、面部表情骨骼或形态键 | **成熟工具生成**，不再手写坐标 |
| ② 风格化着色（NPR） | 对齐母版：墨青配色；面部 SDF 阴影图（阴影边界干净）；2–3 档色阶渐变；平滑法线描边（随视距收敛，只在外轮廓和大结构处出线）；发丝高光带；保留主光主导的光比和冷暖分离 | 着色器代码，AI 擅长 |
| ③ 动态交互 | 眨眼和表情、视线跟随、马尾/飘带/袖摆弹簧骨骼、脚部 IK 贴地、拔剑收剑过渡 | 引擎代码，AI 擅长 |

**验收顺序改为**：① 实机视角（角色约 250 px 高）下的轮廓、配色、动态与母版一致 → ② 半身特写 → ③ 面部特写。前一步不过，不进下一步。

## 4. 待用户拍板：底模来源（新会话第一件事）

用户表示**无法凭描述判断**，因为“现在的方案也是 Blender 但效果极差”。需要向用户说明：Blender 只是软件；差别在于网格是 AI 用公式手捏，还是来自专业人体底模。**建议先做一个对比验证再让用户选**，不要让用户凭空判断。

| 选项 | 说明 | 可行性调研结果 |
| :--- | :--- | :--- |
| **A. MPFB2**（MakeHuman 的 Blender 插件，推荐） | 专业人体底模，带标准骨骼和面部表情，可脚本化、无界面运行，AI 能全程自主完成 | 源码：https://github.com/makehumancommunity/mpfb2 （可正常 clone，约 108 MB）。**代码 GPL-3.0，素材 CC0**（`LICENSE.ASSETS.md`）。**要求 Blender ≥ 4.2.0**；本机 `/usr/bin/blender` 为 4.0.2，需另装便携版（例如 `https://download.blender.org/release/Blender4.2/blender-4.2.3-linux-x64.tar.xz`）。底模偏写实，需要再做风格化比例调整 |
| B. VRoid Studio | 偏二次元，自带发丝卡片和表情，导出 VRM | 只有 Windows/macOS 图形界面，**需要用户本人操作**；导出后可用 godot-vrm 插件导入（需核实其在 `gl_compatibility` 下的表现） |

> 用户已明确叫停安装，本会话**没有安装任何东西**，临时 clone 已删除。

**建议的验证步骤**（得到用户同意后再做）：装便携 Blender 4.2 和 MPFB2 → 无界面生成一个男性底模 → 套用当前的影棚灯光 → 与 v0.7.3 顾长青同机位并排渲染（实机视角 + 半身 + 面部）→ 交给用户选择。

## 5. 动工前必须遵守的规则（AGENTS.md）

- **文档先行**：正式实现前，先更新 `docs/design/20-art-bible.md`（新增 AB 条目：三层结构、NPR 规范、验收顺序；并把 AB-12 中的“解剖环状拓扑手捏”标记为已废弃）和 `docs/design/30-tech-architecture-godot.md`（新增 TA 条目：底模导入管线、NPR 着色器、弹簧骨骼与 IK）。
- **资产登记**：MPFB2/MakeHuman 素材登记来源 URL、CC0 许可证、生成参数、人工修整说明和 SHA-256（`python3 tools/manifest_guard.py --check`）；制作源文件放 `assets_src/`。
- **系统预算**：交互层（表情、弹簧骨骼、IK）属于表现层能力，不得新增养成线、货币或常驻 UI 入口。
- **存档隔离**：所有 Godot 运行和测试设置 `XDG_DATA_HOME=<隔离目录>`，正式存档 `~/.local/share/godot/app_userdata/尘缘问道/saves` 不得改动。
- **分支**：新开 `codex/<topic>` 分支（例如 `codex/gu-npr-base-mesh-pipeline`）；未经用户目视确认，不得标记“通过”。

## 6. 现有资产与代码索引（可复用 / 待替换）

| 路径 | 作用 | 新管线中的去留 |
| :--- | :--- | :--- |
| `assets_src/models_3d/gu_changqing_master_blender.py` | 公式手捏顾长青（头、服、手、剑） | 头面和身体**替换**；剑、剑鞘、护腕等硬表面道具可参考保留 |
| `tools/build_gu_changqing_glb.py` | 调 Blender 导出 5 个 GLB | 改为基于新底模导出 |
| `tools/build_gu_changqing_textures.py` | PIL 离线烘焙服饰与面部贴图 | 服饰织理图集可复用；面部贴图需要按 NPR 重做（SDF 阴影图） |
| `project/src/presentation/shaders_3d/pbr_song_actor.gdshader`、`pbr_ink_outline.gdshader` | 半写实 PBR 角色着色与描边 | 新建 NPR 角色着色器替代；描边的视距收敛逻辑可复用 |
| `project/src/presentation/world3d/actors/blender_actor_loader_3d.gd` | GLB 加载与材质分配 | 改造以适配新底模和材质槽 |
| `project/src/presentation/world3d/procedural_actor_3d.gd` | 角色姿态、和平态与战斗态切换、剑显隐 | 保留接口，替换骨骼映射 |
| `tools/qa_capture/` | 1080p 质检出图：`capture_gu_unit1_worker.gd`（六处批注复核、四视图、微距）、`capture_gate3_worker.gd`（实机城镇和洞穴）、`compose_gu_unit1_master_1to1.py`（母版 A/B 1:1 拼图）、`run_gu_unit1_plates.gd`（便携运行入口，用法见文件头注释；**由原会话临时脚本改写而来，尚未实际运行验证**） | 继续用于对比验收 |

已知可忽略的报错：Blender 的 Draco “library not found”（导出仍然成功）、Godot 的 “non-finite normal in LOD generation”、ALSA 音频报错。

## 7. 用户对 v0.7.0 的逐处批注（新管线仍需逐条对照）

1. 正脸：“粗制滥造，渲染不细致，整个人脸毫无细节”
2. 侧头、耳朵、头发：“不够精细”
3. 袖口与护腕：“衔接粗暴”
4. 右手握剑：“衔接粗暴”
5. 左手：“不合常规”
6. 后颈、衣领、剑鞘、马尾：“细节不够”
7. 总评：“整体不够精细，非常粗糙”

v0.7.3 仍未解决的问题：发丝偏光滑有塑料感；下眼睑阴影过重；手部解剖简化，垂掌僵硬；实机视距下角色过小。

## 8. 沟通要求

- 用简体中文，回答简洁；文件用可点击的 `file://` 链接。
- 先出小样让用户选，再批量做；每次只推进一个资产。
- 如实陈述测试与试玩状态，不夸大。
