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
│       ├── world3d/         # 100% 原生 Godot 3D API 程序化古建/山水/骨骼角色与刀光舞台
│       ├── shaders_3d/      # gl_compatibility 三渲二水墨空间着色器（cel + cull_front 墨线）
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
  - 按下 `Space` 开启【战术凝时】：`combat_scale = 0.0`（战场实体移动、三维 `Skeleton3D` 动作、三维刀光网格、GCD、读条吟唱 100% 精准定格），但 **UI 层、摄像机微移、技能与协战预排指令仍以满帧率丝滑响应**！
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
5. **非正式模式硬隔离**：无头仿真器、开发调试沙盒运行在独立内存实例 `sandbox://`，物理禁用写入 `user://saves/`。

### 3.3 全文本本地化抽取规范

- 严禁在 `.gd` 脚本或 `.tscn` 按钮属性中硬编码裸中文业务文案；全部通过 `tr("UI_BTN_ENTER_CONTINUE")` 或数据表 `text_key` 索引 `locales/zh_CN.csv`，确保日后导出繁体中文与英文版零代码重构。

---

## 4. 性能预算与自动化测试门禁

- **性能硬指标（1920×1080 标准独显/主流核显 PC）**：纯代码 3D 三渲二箱庭探索与首领战稳定 **`60 FPS`（逻辑帧 P95 < 14.0ms）**；区域切换加载耗时 `< 1.5s`；Web 试玩切片首包压缩体积控制在 `< 85 MB`（纯代码 `ArrayMesh` + `MultiMeshInstance3D` 零贴图膨胀）。
- **四层自动化 CI 门禁（每次 PR 必跑 `tools/run_all_checks.py --all`）**：
  1. `Tier 1 & 2`：验证三桶属性账本、五行破罡连携、纯代码 3D 角色/古建拓扑契约与存档损坏恢复；
  2. `Tier 3`：跨系统集成流（三维光影、五行破禁、剑匣提纯与败北复盘）；
  3. `Tier 4`：Xvfb OpenGL3 `1920×1080` 实机三维渲染采样、字号下限与全章通关性能门禁。

---

## 5. 决策记录（2026-11-25 访谈确认）

| 编号 | 议题 | 拍板结论 |
|---|---|---|
| TA-01 | 引擎语言与分层架构 | Godot 4.3+ 纯强类型 GDScript + `core_rules / game_state / presentation` 三层物理隔离，兼顾毫秒级无头仿真与 PC/Web 双端无痛导出 |
| TA-02 | 存档安全架构 | 纯数据版本化 JSON 信封（SHA-256 校验 + `.tmp` 原子写入 + `.bak` 备份 + 损坏零覆盖保护 + 20 手动槽/3 自动槽） |
| TA-03 | 原生 Godot 3D API 渲染底座升级（v0.5.0） | 在严守 `core_rules` 零引擎节点引用与 `gl_compatibility` WebGL2/Linux/Windows 三端兼容前提下，`presentation` 层全面采用 Godot 4.3 原生 3D API 实时构建三维角色、古建园林与立体刀光 |
| TA-04 | `world3d/` 十单元细粒度精工解耦架构（v0.6.0） | 废除单文件粗放建模，将第一章全量 3D 美术初拆为 10 个带静态 `ArrayMesh` 缓存的原子模块 |
| TA-05 | 资产溯源扩展至 3D 模型（v0.7.0） | `tools/manifest_guard.py` 扩展校验 `.glb` 三维资产：所有程序化精雕 `.glb` 必须在 `assets_src/models_3d/` 保留完整可重放 Python 建模与烘焙源脚本，并在 `docs/asset-manifest.json` 登记许可证与 SHA-256 |
| TA-06 | Blender 4.0 工业拓扑细分烘焙 + Godot 4.3 异质物理受光着色管线（v0.7.0） | 淘汰原始圆管放样与折线带拼接，采用 **`assets_src/models_3d/` Blender 4.0 无头 Python 建模器（块面解剖环状拓扑 + `Catmull-Clark Subsurf` 曲面细分 + `Solidify` 真实截面壁厚 + `Bevel` 棱角倒角 + `Shrinkwrap` 表面吸附零穿模 + `BVH Ray-Cast AO` 接缝接触暗影与二面角曲率磨损烘焙）** 生成带 14 骨骼权重的 `.glb` 网格，配合 Godot 4.3 `pbr_song_actor.gdshader` 逐材质区分丝麻、牛皮、乌木、青玉、寒铁错金与肤质的粗糙度、金属度、次表面透射与边缘磨损高光，并落地柔和接地接触阴影（Contact Shadow Disc） |
| TA-07 | `MSAA_4X` 物理光影、2048² 织理与面部切线法线、双态握剑手切换与自适应抗锯齿管线 | ① `QinglanStage3D` 采用 `Viewport.MSAA_4X`、`TONE_MAPPER_FILMIC`、低环境光 + 冷青天空补光 + 暖色地面反弹辅光与云竹斑驳投影；② `tools/build_gu_changqing_textures.py` 离线构建 `2048×2048` 四分区服饰法线/AO/粗糙度图集与 `1024×1024` 面部骨相肤质、矢量剑眉毛流、唇纹折痕切线法线及放射虹膜贴图（`tex_gu_face_iris_albedo.png`、`tex_gu_face_norm_rough.png`），全量登记 `docs/asset-manifest.json`；③ `pbr_song_actor.gdshader` 对服饰与头面均启用余切标架（Cotangent TBN）切线法线扰动、`fwidth()` 盒式滤波与 Kaplanyan Specular AA，并将反向壳体描边改为随镜头视距自适应缩放（微距特写自动收敛至亚毫米，内层交叠网格描边归零以根除穿插黑痕）；④ `assets_src/models_3d/gu_changqing_master_blender.py` 采用真实镂空杏仁眼眶环状拓扑、同轴抽褶束袖入护腕结构、绕颈高立交领、仅背部四段 Y 形负剑挂带（`Gu_SwordHarness_*` + 背心铜环，正面无胸前绶带）、深嵌眼球（ez 0.0626 / r 0.0124，phi 裁切防止下睑穿出）与八字美人尖心形发际及解剖级三节指骨掌弓拓扑，独立导出身体（`chr_gu_changqing.glb`）、和平自然垂掌右手（`prop_gu_hand_r_peaceful.glb`）、负背古剑鞘（`prop_gu_back_scabbard.glb`）、在鞘剑柄（`prop_gu_sword_hilt_sheathed.glb`）与含五指紧扣剑柄闭环的出鞘青锋（`prop_gu_qingfeng_unsheathed.glb`），由 `ProceduralActor3D` 在和平态与战斗态间原子切换右手姿态与背鞘剑柄显隐 |

