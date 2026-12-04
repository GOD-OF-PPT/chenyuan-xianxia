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
| TA-08 | 第一章 25 项 Tripo H3.5 资产全量接入、生物力学关节限位/逐指握持烘焙、分级贴图/LOD 实测预算与双生骨骼舞台架构（v0.9.1 定稿） | ① **母盘与运行时双轨映射、分级无损法线/ORM 贴图、全 Mipmaps 及 `< 85 MiB` Web 总包硬预算**：`assets_src/tripo-batch-20261203-01/` 与 `assets_src/characters/gu_changqing/` 完整保存未改动 4K 母盘（不打入 `.pck`）；离线确定性管线 `upgrade_gu_v3_blender.py` 与 `tools/build_ch01_tripo_runtime_glbs.py`（隔离临时目录、`--sync-manifest` 显式 opt-in、记录 Blender 版本与面数预算检查）生成焊合流形 `LOD0 / LOD1 (/ LOD2)` 运行时 `.glb`（保留 `Tripo` 与 `AIGC` 标识，第一阶段嵌入 WebP/PNG 纹理，按真实包围盒比例缩放焊接阈值并保护静态小饰件），配合 `.glb.import` 与 `tripo_glb_post_import.gd`（`PortableCompressedTexture2D` 分通道编码：Albedo 采用 `COMPRESSION_MODE_LOSSY`、法线贴图开启 `normal_map=true` 与 `LOSSLESS` 规避 4:2:0 色度子采样损伤、ORM 采用 `LOSSLESS` 保护粗糙度/金属度通道，且**全量 25 项 3D 资产统一生成 Mipmaps** 消除 `17m` 俯视闪烁；在保留表面格式标志与 LOD 的前提下剥离未使用的 BlendShapes，杜绝引擎导入报错并保障 OpenGL3/WebGL2 一致性），确保 `builds/web/index.pck + index.wasm < 85 MiB`、单分片 `≤ 1.5 MiB`，并从运行时实际加载网格/纹理资源实时统计三角面与显存预算；② **离线生物力学剑招烘焙器 `tools/build_gu_martial_anims.gd`**：直接加载 `wpn_gu_qingfeng_sword.glb` 三维剑柄网格与角色右手蒙皮顶点求解虎口掌心及 15 指节真实表面接触（导出至 `gu_rig_calibration.gd`），以正交标架四元数球面插值（`Quaternion.slerp`）替代笛卡尔线性插值消除奇异翻转，按上臂 `25%`（`±32°`）+ 前臂旋前旋后 `55%`（`[-75°, +80°]`）+ 腕部 `20%`（`±15°`）分配轴向扭转并施加腕关节屈伸 `±55°` / 桡尺偏 `[-25°, +35°]` 硬限位（全程前臂—手掌夹角 `≤62°`、`60Hz` 单步手掌角变 `≤20°`），统一持剑奔跑前向低携姿态，并以脚掌前球为支点抬跟且逐帧钳制蒙皮靴底 `min_y ≥ +1.8mm`；③ **通用人形驱动 `TripoCharacterRig3D`、四足驱动 `TripoQuadrupedRig3D` 与实机视距分级 LOD**：`TripoCharacterRig3D` 全量微表情改由面部骨骼驱动（移除无效 `_set_morph` 死代码），锁定眼睑纯平移闭合契约（`blink=1.0` 时上睑 `(0, -7.0, +1.0) mm`、下睑 `(0, +3.0, +1.0) mm`），在 `u=0.34` 交接与 `u ∈ [0.78, 1.00]` 五次多项式 $C^2$ 退鞘补偿上实现正反与中途打断全程连续；非顾角色使用各自兵刃包围盒动态标定的 `weapon_tip_marker` 与独立握持偏移（裴照配备背负玄铁剑鞘）；`TripoQuadrupedRig3D` 自动识别骨骼父子层级，在 `Head_*`/`Spine_*` 叠加层期间对下挂四肢根骨做反向姿态补偿与接地约束，并支持 `combat_delta == 0` 下的初始状态切换（保证获救火狐 `down` 姿态可见而不破坏凝时冻结）；`QinglanStage3D` 按正交镜头焦距中心距离与视口尺寸动态切换地标古建（`TripoWorldAssetLoader3D`）、非顾人形与四足兽 `LOD0/LOD1` 及顾长青 `LOD0/1/2`，同步维护 `body_mesh_inst` 指向当前可见 LOD（确保冲刺残影渲染于可见网格且隐藏脚底接触阴影圆盘），加载失败明确 `push_warning` 并移除已废止的 `BlenderActorLoader3D` 运行时回退路径；全空间着色器与描边/眼球/接地圆盘在 `alpha <= 0.001` 时强制 `discard` 与关闭投影；④ **三维地标碰撞对齐、顺序三端构建与严格非零退出 QA 门禁**：`QinglanWorld` 为药庐主殿与青岚破庙配置匹配 3D 实测投影与旋转角的多圆 2D 碰撞轮廓；`world_modals.gd` 移除测试魔数并统一经 `InputRouter` 读取控火/手印键位；`tools/export_builds.sh` 采用顺序隔离导出并内置 `< 85.00 MiB` Web 包体硬门禁；`capture_ch01_tripo24_suite.gd` 与 `compose_ch01_tripo24_plates.py` 全面采用显式异常/非零退出码（禁用 `assert` 门禁与硬编码 `bridge_walk_ok = True`），记录全部 24 项运行时 GLB SHA-256、面数预算、流形/开放边拓扑、头/手爪面数、`+Z` 朝向、`Y=0` 踏地与 `slash` 非循环校验 |



