# 30 · 《尘缘问道》Godot 4 技术架构规范（Technical Architecture）

- **文档版本**：v1.0（基于 2026-11-25 访谈技术拍板编制）
- **状态**：已定稿
- **前置依赖**：[`00-gdd.md`](00-gdd.md) · [`10-combat-system.md`](10-combat-system.md) · [`11-progression-and-math.md`](11-progression-and-math.md) · [`21-ui-ux-spec.md`](21-ui-ux-spec.md)
- **下游文档**：[`31-content-pipeline.md`](31-content-pipeline.md) · `40-vertical-slice-plan.md`

---

## 1. 设计目标

1. **三层严格解耦，根除“35,000 行意大利面条单文件”历史包袱**：全工程使用 **Godot 4.3+ 强类型 GDScript（开启 `untyped_declaration = error` 静态检查）**，物理隔离 **`core_rules`（纯数学战斗与经济规则） → `game_state`（运行时与存档状态） → `presentation`（2D 场景与 UI 表现）**，既支持毫秒级命令行无头战斗仿真（闸门 2），又 100% 无缝导出 Steam PC（Windows/Linux/macOS）与早期试玩 Web（WASM）。
2. **坚如磐石的 40–60 小时单机存档安全体系**：完整吸收原型 M7b 沉淀的容错经验，建立版本化 JSON 信封、`.tmp` 原子落盘、`.bak` 自动滚动备份与读档损坏零覆盖保护。

---

## 2. 工程目录与三层物理隔离规范

Godot 工程根目录位于仓库 `project/`，严格执行单向依赖（`presentation` → `game_state` → `core_rules`，**严禁反向引用**）：

```
project/
├── data/                    # 只读 JSON 配表源（技能、阵法、装备、丹方、怪物、对话）
├── locales/                 # 本地化 CSV / PO 翻译表（zh_CN 基准，预留 zh_TW / en）
├── src/
│   ├── core_rules/          # 【第一层：纯逻辑规则层（继承 RefCounted，0 Node2D/UI 引用！）】
│   │   ├── stat_ledger.gd   # 45/35/20 三桶属性账本与四绿字递减公式
│   │   ├── rtwp_sim_step.gd # GCD、吟唱打断、杀意仇恨表、五行破罡与相生母印结算核
│   │   ├── formation_rules.gd # 奇门五阵光环与阵阵相克纯函数
│   │   └── economy_rules.gd # 灵石买卖、炼丹提纯与炼器回炉公式
│   ├── game_state/          # 【第二层：状态与服务层（Autoload 单例严格限 5 个以内）】
│   │   ├── campaign_state.gd# 当前队伍、行囊、剑匣槽、声望、手札与因果签状态树
│   │   ├── save_manager.gd  # 版本化 JSON 信封读写、原子替换与迁移链
│   │   ├── input_router.gd  # 唯一 PC 键鼠映射路由与状态互斥锁（战斗/对话/凝时）
│   │   └── notify_hub.gd    # 唯一通知中枢四级仲裁队列
│   └── presentation/        # 【第三层：表现与场景层（Node3D / SubViewport / Control）】
│       ├── world3d/         # Godot 3D 箱庭舞台、Tripo H3.5 标准骨骼角色装配器与武器挂点驱动（兼容过渡期程序化构件）
│       ├── shaders_3d/      # gl_compatibility 宋明武侠风格化角色着色器（去面影 + 矿物色阶 + 视距自适应描边）
│       ├── world/           # 青岚三区域逻辑箱庭调度、交互碰撞与主控剑修动作协战控制器
│       ├── actors/          # 逻辑实体桥接与极简动态姓名板
│       ├── ui/              # 去框化极简古风 HUD、《万象道匣》二级面板、立绘演剧台
│       └── audio/           # 双轨同 BPM 动态混音器与空格凝时低通滤波器
└── tests/                   # 命令行无头单测 + Xvfb OpenGL3 1080p 实机视觉门禁（216 项）
```

---

## 3. 核心架构机制

### 3.1 无缝动作协战逻辑帧与【战术凝时】时钟解耦

- 战斗核 `rtwp_sim_step.gd` 驱动一套独立的**战术逻辑时钟 `combat_delta`**（与引擎 UI 帧率 `process_delta` 分离）：
  - 常态实时战斗：`combat_delta = physics_delta`（固定 60 Hz 确定性步进）；
  - 按下 `Space` 开启【战术凝时】：`combat_scale = 0.0`（战场实体移动、三维 `Skeleton3D` / `AnimationPlayer` 动作、次级摆动、三维刀光网格、GCD、读条吟唱 100% 精准定格），但 **UI 层、摄像机微移、技能与协战预排指令仍以满帧率丝滑响应**！
- **场景纪元守卫（`scene_epoch`）**：每次跨区域切换、读档或退回引灵石碑时递增全局 `scene_epoch: int`；任何异步延迟回调触发前必校验 `epoch == current_epoch`，从根源杜绝跨场景残留飘字或野指针报错。

### 3.2 版本化 JSON 信封存档与 9 条安全铁律

存档目录位于 `user://saves/`（对齐 Steam Auto-Cloud 路径规范），严禁使用存在代码注入风险与重构脆弱性的二进制 `.res/.tres` 存档：

1. **信封结构（Envelope Schema）**：
   ```json
   {
     "magic": "CHENYUAN_XIANXIA_SAVE",
     "schema_version": 1,
     "game_build": "0.5.0-slice",
     "saved_at_utc": "2026-12-01T08:00:00Z",
     "chapter_id": "ch01_qinglan",
     "summary": { "realm": "炼气二层", "location": "苍木古窟·石碑", "playtime_sec": 4820 },
     "checksum_sha256": "...",
     "payload": { ... }
   }
   ```
2. **原子写入与双备份（防断电/崩溃坏档）**：保存时先写入 `slot_01.json.tmp` 并刷盘校验，再将原 `slot_01.json` 轮转为 `slot_01.json.bak`，最后原子重命名 `.tmp` → `.json`。
3. **损坏零覆盖铁律**：若文件被外部篡改或损坏导致 JSON 解析/校验失败，**严禁静默新建空档覆盖原文件**！立即弹出 P0 警报框提供【尝试加载自动 `.bak` 备份】【打开存档文件夹保留原文件】选项。
4. **纯单向版本迁移链**：每次结构升级编写纯函数 `migrate_v1_to_v2(dict)`，确保早期存档跨版本平滑续玩且绝不回溯削弱玩家已获装备。
5. **非正式模式硬隔离**：无头仿真器、开发调试沙盒与独立角色展示查看器运行在隔离数据目录与内存实例 `sandbox://`，物理禁用写入正式 `user://saves/`。

### 3.3 全文本本地化抽取规范

- 严禁在 `.gd` 脚本或 `.tscn` 按钮属性中硬编码裸中文业务文案；全部通过 `tr("UI_BTN_ENTER_CONTINUE")` 或数据表 `text_key` 索引 `locales/zh_CN.csv`，确保日后导出繁体中文与英文版零代码重构。

---

## 4. 性能预算与自动化测试门禁

- **性能硬指标（1920×1080 标准独显/主流核显 PC）**：3D 箱庭探索与首领战稳定 **`60 FPS`（逻辑帧 P95 < 14.0ms）**；区域切换加载耗时 `< 1.5s`；Web 试玩切片首包总体积严格控制在 `< 85 MiB`（`assets_src/` 归档 4K 母盘，运行时 `.glb.import` 执行贴图降采样、VRAM 压缩与按需减面 LOD，单分片 `≤ 1.5 MiB`）。
- **四层自动化 CI 门禁（每次 PR 必跑 `tools/run_all_checks.py --all`）**：
  1. `Tier 1 & 2`：验证三桶属性账本、五行破罡连携、3D 角色骨骼/资产台账契约与存档损坏恢复；
  2. `Tier 3`：跨系统集成流（三维光影、五行破禁、剑匣提纯与败北复盘）；
  3. `Tier 4`：Xvfb OpenGL3 `1920×1080` 实机三维渲染采样、字号下限与全章通关性能门禁。

---

## 5. 决策记录（2026-11-25 访谈确认及后续迭代）

| 编号 | 议题 | 拍板结论 |
|---|---|---|
| TA-01 | 引擎语言与分层架构 | Godot 4.3+ 纯强类型 GDScript + `core_rules / game_state / presentation` 三层物理隔离，兼顾毫秒级无头仿真与 PC/Web 双端无痛导出 |
| TA-02 | 存档安全架构 | 纯数据版本化 JSON 信封（SHA-256 校验 + `.tmp` 原子写入 + `.bak` 备份 + 损坏零覆盖保护 + 20 手动槽/3 自动槽） |
| TA-03 | 原生 Godot 3D API 渲染底座升级（v0.5.0） | 在严守 `core_rules` 零引擎节点引用与 `gl_compatibility` WebGL2/Linux/Windows 三端兼容前提下，`presentation` 层全面采用 Godot 4.3 原生 3D API 承载三维角色、古建园林与立体刀光 |
| TA-04 | `world3d/` 十单元细粒度精工解耦架构（v0.6.0） | 将第一章 3D 场景与表现层按职责拆分为独立模块（过渡期内未替换实体仍可回退读取静态 `ArrayMesh` 缓存） |
| TA-05 | 资产溯源扩展至 3D 模型（v0.7.0） | `tools/manifest_guard.py` 扩展校验 `.glb` 三维资产：所有入库 `.glb` 必须在 `assets_src/` 保留完整原始生成件、提示词与修整脚本，并在 `docs/asset-manifest.json` 登记商用权利依据与 SHA-256 |
| TA-06 | 【角色手捏部分已由 TA-08 取代】Blender 离线烘焙与接地阴影底座（v0.7.0） | 保留接地接触阴影（Contact Shadow Disc）与异质材质粗糙度分级思想；原“用 Blender Python 代码手工放样生成 14 骨人体网格”的管线正式废止 |
| TA-07 | 【`gu_changqing_master_blender.py` 已作废】`MSAA_4X` 光影与自适应抗锯齿基础 | 保留 `QinglanStage3D` 的 `Viewport.MSAA_4X`、`TONE_MAPPER_FILMIC`、余切标架法线抗锯齿（`fwidth` / Specular AA）与视距自适应描边算法；作废 `gu_changqing_master_blender.py` 代码捏脸与分拆手掌方案，改由 TA-08 承接 |
| TA-08 | Tripo H3.5 GLB 角色精修导入、姿态过滤解耦、接触帧交接与视距 LOD 架构（v0.8.2 定稿） | ① **`.glb.import` 入库契约与三级视距 LOD**：所有入库 `.glb` 同步提交 `.glb.import`，锁定 `gltf/embedded_image_handling=3` 并经 `tripo_glb_post_import.gd` 将内嵌 4K 贴图封装为 `≤2048×2048` `PortableCompressedTexture2D`（零外部解包污染），同时保留面部 6 组 glTF 形态键（BlendShapes）与兼容 `gl_compatibility`/WebGL2（该驱动不上传网格 BlendShape 缓冲）的纯平移 `Eyelid_Upper/Lower_L/R`、`Brow_L/R`、`MouthCorner_L/R` 骨骼及马尾/衣摆辅助骨（共 87 骨），配置保护五官手部与衣袍完整剪影的 `LOD0 (94,422 tris) / LOD1 (31,159 tris) / LOD2 (17,940 tris)` 按镜头距离平滑切换，实测记录帧耗时、Draw Call、活动三角面与贴图显存；② **跨动作过渡与正常播放解耦 + 接触帧单剑交接 + 胶囊体碰撞辅助骨**：`TripoCharacterRig3D` 严格分离跨动作混合与正常播放——**仅在状态切换窗口（`0.16s`）对切换瞬间的姿态快照做平滑混合，正常播放期间 100% 保留作者原始关键帧曲线与双脚接地锁定（零常驻指数 `slerp` 滤波迟滞）**；拔剑与收剑通过双骨手部 IK 对齐背鞘剑柄，严格在手柄接触帧（`u = 0.34`）切换唯一可见武器节点的父挂点并保持世界变换连续（含行走打断、战斗打断与快速重切规则）；马尾与开衩衣摆辅助骨链由受 `combat_delta` 驱动的弹簧阻尼加躯干/大腿/剑鞘简化胶囊体碰撞约束求解（`Space` 凝时 100% 冻结）；③ **物理能量守恒着色与几何表情分工**：`npr_wuxia_character.gdshader` 与 `npr_wuxia_eyeball.gdshader` 严格执行 `LIGHT_COLOR / PI` 与 `orm_tex.r` 环境光遮蔽，闭眼/微眯/眉口神态由真实上下眼睑/眉口骨骼（及形态键）与 `Eye_L / Eye_R` 眼球骨骼驱动，彻底移除片元涂抹假闭眼与顶点正弦拉扯；④ **同机位正交审查台与 60 FPS 调试核验**：`GuCharacterShowcase` 的 `① 实机正交 35°` 严格启用 `PROJECTION_ORTHOGONAL`（对齐 `QinglanStage3D` 35° 俯角与实机像素高度）及中性灰棚/听雨镇/苍木古窟三套光效，内置 `0.25x / 0.5x / 1.0x` 慢放、双向单帧步进、平滑过滤开关与足底接触点/重心投影/剑尖轨迹/帧号/LOD 实时调试层（与正式存档物理隔离） |


