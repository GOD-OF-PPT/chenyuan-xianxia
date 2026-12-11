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

- **性能硬指标（1920×1080 标准独显/主流核显 PC）**：3D 箱庭探索与首领战稳定 **`60 FPS`（逻辑帧 P95 < 14.0ms）**；区域切换加载耗时 `< 1.5s`；Web 试玩切片首包总体积严格控制在 `< 85 MiB`（单渲染模式基线；TA-10 双模式 `F9` 同包对比验证期每启用 `1` 个无损手绘背景区域允许叠加 `≤ 6.0 MB / 6.0 MiB` 单区增量，即单区双模式总包 `< 91 MiB`，无启用手绘区时严格保持 `< 85 MiB`；`assets_src/` 归档 4K 母盘，运行时 `.glb.import` 执行贴图降采样、VRAM 压缩与按需减面 LOD，单分片 `≤ 1.5 MiB`）。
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
| TA-08 | 第一章 25 项 Tripo H3.5 资产全量接入、生物力学关节限位/逐指握持烘焙、分级贴图/LOD 实测预算与双生骨骼舞台架构（v0.9.1 定稿） | ① **母盘与运行时双轨映射、分级无损法线/ORM 贴图、全 Mipmaps 及 `< 85 MiB` Web 总包硬预算**：`assets_src/tripo-batch-20261203-01/` 与 `assets_src/characters/gu_changqing/` 完整保存未改动 4K 母盘（不打入 `.pck`）；离线确定性管线 `upgrade_gu_v3_blender.py` 与 `tools/build_ch01_tripo_runtime_glbs.py`（隔离临时目录、`--sync-manifest` 显式 opt-in、记录 Blender 版本与面数预算检查）生成焊合流形 `LOD0 / LOD1 (/ LOD2)` 运行时 `.glb`（保留 `Tripo` 与 `AIGC` 标识，第一阶段嵌入 WebP/PNG 纹理，按真实包围盒比例缩放焊接阈值并保护静态小饰件），配合 `.glb.import` 与 `tripo_glb_post_import.gd`（`PortableCompressedTexture2D` 分通道编码：Albedo 采用 `COMPRESSION_MODE_LOSSY`、法线贴图开启 `normal_map=true` 与 `LOSSLESS` 规避 4:2:0 色度子采样损伤、ORM 采用 `LOSSLESS` 保护粗糙度/金属度通道，且**全量 25 项 3D 资产统一生成 Mipmaps** 消除 `17m` 俯视闪烁；在保留表面格式标志与 LOD 的前提下剥离未使用的 BlendShapes，杜绝引擎导入报错并保障 OpenGL3/WebGL2 一致性），确保 `builds/web/index.pck + index.wasm < 85 MiB`（单模式基线；TA-10 双模式 `F9` 验证期按每启用手绘区域 `+6.0 MiB` 单区增量核算上限）、单分片 `≤ 1.5 MiB`，并从运行时实际加载网格/纹理资源实时统计三角面与显存预算；② **离线生物力学剑招烘焙器 `tools/build_gu_martial_anims.gd`**：直接加载 `wpn_gu_qingfeng_sword.glb` 三维剑柄网格与角色右手蒙皮顶点求解虎口掌心及 15 指节真实表面接触（导出至 `gu_rig_calibration.gd`），以正交标架四元数球面插值（`Quaternion.slerp`）替代笛卡尔线性插值消除奇异翻转，按上臂 `25%`（`±32°`）+ 前臂旋前旋后 `55%`（`[-75°, +80°]`）+ 腕部 `20%`（`±15°`）分配轴向扭转并施加腕关节屈伸 `±55°` / 桡尺偏 `[-25°, +35°]` 硬限位（全程前臂—手掌夹角 `≤62°`、`60Hz` 单步手掌角变 `≤20°`），统一持剑奔跑前向低携姿态，并以脚掌前球为支点抬跟且逐帧钳制蒙皮靴底 `min_y ≥ +1.8mm`；③ **通用人形驱动 `TripoCharacterRig3D`、四足驱动 `TripoQuadrupedRig3D` 与实机视距分级 LOD**：`TripoCharacterRig3D` 全量微表情改由面部骨骼驱动（移除无效 `_set_morph` 死代码），锁定眼睑纯平移闭合契约（`blink=1.0` 时上睑 `(0, -7.0, +1.0) mm`、下睑 `(0, +3.0, +1.0) mm`），在 `u=0.34` 交接与 `u ∈ [0.78, 1.00]` 五次多项式 $C^2$ 退鞘补偿上实现正反与中途打断全程连续；非顾角色使用各自兵刃包围盒动态标定的 `weapon_tip_marker` 与独立握持偏移（裴照配备背负玄铁剑鞘）；`TripoQuadrupedRig3D` 自动识别骨骼父子层级，在 `Head_*`/`Spine_*` 叠加层期间对下挂四肢根骨做反向姿态补偿与接地约束，并支持 `combat_delta == 0` 下的初始状态切换（保证获救火狐 `down` 姿态可见而不破坏凝时冻结）；`QinglanStage3D` 按正交镜头焦距中心距离与视口尺寸动态切换地标古建（`TripoWorldAssetLoader3D`）、非顾人形与四足兽 `LOD0/LOD1` 及顾长青 `LOD0/1/2`，同步维护 `body_mesh_inst` 指向当前可见 LOD（确保冲刺残影渲染于可见网格且隐藏脚底接触阴影圆盘），加载失败明确 `push_warning` 并移除已废止的 `BlenderActorLoader3D` 运行时回退路径；全空间着色器与描边/眼球/接地圆盘在 `alpha <= 0.001` 时强制 `discard` 与关闭投影；④ **三维地标碰撞对齐、顺序三端构建与严格非零退出 QA 门禁**：`QinglanWorld` 为药庐主殿与青岚破庙配置匹配 3D 实测投影与旋转角的多圆 2D 碰撞轮廓；`world_modals.gd` 移除测试魔数并统一经 `InputRouter` 读取控火/手印键位；`tools/export_builds.sh` 采用顺序隔离导出并内置 `< 85.00 MiB` Web 包体硬门禁；`capture_ch01_tripo24_suite.gd` 与 `compose_ch01_tripo24_plates.py` 全面采用显式异常/非零退出码（禁用 `assert` 门禁与硬编码 `bridge_walk_ok = True`），记录全部 24 项运行时 GLB SHA-256、面数预算、流形/开放边拓扑、头/手爪面数、`+Z` 朝向、`Y=0` 踏地与 `slash` 非循环校验 |
| TA-09 | 3D 表现层运动契约、地面高度烘焙、动作时序解耦、角色曝光底线、真实验证闸门与单一版本号来源（v0.9.2 定稿） | 解决“3D 只是逐帧跟随 2D 精灵位移/时长/状态的一层皮”导致的不自然问题，不新增任何游戏系统、货币或常驻 UI 入口：① 逻辑位移按 `GroundMetric`（地面米制等速映射，纵向乘 `SIN_PITCH`）换算至屏幕像素，消除各向 1.74× 速度畸变与打滑；② 角色朝向严格由 3D 地面位移方向 `atan2(dx, dy / SIN_PITCH)` 推导，转身施加角速度上限（`≤ 720°/s`）与上身领先扭转；③ 位移来源唯一化——前冲/受击击退/震动偏移传入 3D 根节点，禁止与动画内嵌髋部 XZ 位移双重叠加；④ `QinglanStage3D::sample_ground_height(p2)` 复用地形起伏公式并在加载时直接从石拱桥/木栈桥/石阶实际三角网格烘焙顶面高度图，确保跨桥鞋底误差 `≤ 1 cm`；⑤ 新增 `project/data/anim_clip_timing.json` 解耦玩法控制权交还窗口（`cancel_u`）与视觉收势完播（`recovery_blend`，倍速 `≤ 1.3×`），游戏实机与 `gu_character_showcase.gd` 共用同一时序表，并启用 `walk`/`run` 速度混合、相位延续、动态 `dash`/`hit`/`cast` 骨骼曲线及 `meta_*_foot_lock` 支撑足锁定；⑥ SubViewport 监听窗口分辨率变化防拉伸、角色着色器补足独立补光与明度底线（`躯干亮度 / 地面亮度 ≥ 0.60`）；⑦ 收紧接地 QA 闸门至统一 `[-0.005, +0.02] m`、`bridge_walk_ok` 实测 3D 桥面高度差、新增实玩模拟探针 `tools/qa_capture/probe_3d_naturalness.gd` 并强制区分摆拍图与实玩录屏；⑧ 统一 `VERSION` 单一来源写入 `project.godot`、`SaveManager.GAME_BUILD`（保留对 `0.6.0-slice` 等旧档的只读兼容迁移）、标题页、审查台与 `gh-pages` 全部入口 |
| TA-10 | 手绘背景加 3D 角色合成契约与单区验证门禁（Painted Backdrop Spike） | 在不改动 2D 玩法碰撞/寻路/交互/镜头及现有 `SubViewport → Stage3DDisplaySprite` 管线的前提下，于 `tingyu_town` 单区验证“2400×1400 地图像素空间绘制背景 + 3D 深度代理 + Tripo 角色/交互物”架构：新增 `painted_projection.gdshader` 世界坐标直算 UV 投影、地面/卡片/网格深度代理、双低分辨率 `SubViewport` 被遮挡角色剪影、按 zone 光向与脚下绘制图 `±30%` 就地取光匹配、受控 UV 动态叠加（水/灯火/树冠）及仅调试构建生效的 `KEY_F9` 新旧画面对比开关，经 R0–R4 审核与八项技术自动闸门后由审核人做 Go / No-Go 决策 |

---

## 6. 3D 表现层运动契约（TA-09 强制规范）

1. **逻辑坐标到 3D 地面度量（GroundMetric）**：
   - `QinglanStage3D` 正交俯角 `PITCH_DEG = 35°`（`SIN_PITCH = 0.573576436`，`METERS_PER_PX = 1/62`），`pos_2d_to_3d(p2, h) = (p2.x * METERS_PER_PX, h, p2.y * METERS_PER_PX / SIN_PITCH)`。
   - 玩法移动与探索步进统一按地面米制计算：输入单位方向 `(gx, gz)` 对应的屏幕 2D 位移为 `(gx * speed_px * dt, gz * speed_px * SIN_PITCH * dt)`；追踪目标点 `delta_2d` 时先投影至地面向量 `(delta_2d.x, delta_2d.y / SIN_PITCH)` 归一化后再投影回屏幕，保证 360° 任意方向 3D 实际地速一致（`v_world = speed_px * METERS_PER_PX`），消除 1.74× 纵向冲刺感。
   - 移动动画播放速率按实测零打滑地速驱动：`anim_rate = v_world_mps / clip_ground_speed`（仅在 `walk/run` 切换区间允许平滑混合，禁止使用过时的 `1.46` 经验系数或 `[0.58, 1.34]` 硬截断）。
2. **朝向与转身角速度**：
   - 目标偏航角严格按 3D 地面前进向量计算：`_target_yaw = atan2(facing_2d.x, facing_2d.y / SIN_PITCH)`，斜向移动偏差 `≤ 3°`。
   - 转身禁用无上限瞬时指数贴合，改用角速度上限 `≤ 720°/s`（默认 `600–640°/s`）并叠加转身微倾与大角度转身上身领先/下身跟随扭转。
3. **位移唯一来源**：
   - `BattleActor` 的瞬态视觉偏移 `_visual_root_offset`（攻击前冲、受击后退、受击震颤）统一透传至 `QinglanStage3D` 并写入 `a3.position = pos_2d_to_3d(n2d.position + visual_offset_2d, ground_y)`。
   - 严禁同一动作同时叠加“动画内嵌髋部 XZ 前移”与“逻辑层/2D 前冲偏移”：对自带髋部前移的武学片段须消除重复 2D 前冲，或将髋部 XZ 提取为单一根节点位移。
4. **地形与桥梁高度贴合**：
   - `QinglanStage3D.sample_ground_height(p2)` 统一计算连续地形起伏（与 `_build_organic_terrain_mesh` 同源），并在加载石拱桥（`arch_stone_arch_bridge`）、青岚木栈桥（`PassPlankBridge*`）与古窟青石阶（`Cave*StoneStairs`）时，直接从其实际三维网格朝上面片（`n.y > 0.35`）烘焙二维顶面高度栅格；角色每帧落位取 `max(terrain_y, walkable_surface_y)`，跨桥鞋底误差 `≤ 1 cm`。
5. **动画状态集与时序解耦（`project/data/anim_clip_timing.json`）**：
   - 标准状态集合：`idle / walk / run / attack_1 / attack_2 / attack_3 / recovery / dash / hit / cast_loop / cast_release / down`。
   - 低速（`v_world_mps < 1.8 m/s`）启用 `walk` 片段，仅拥有 `idle/walk` 片段的城镇 NPC 禁止进入 `run` 状态；`idle ↔ walk ↔ run` 切换保持脚步相位延续，禁止每帧切态清零 `_anim_timer`。
   - **静止待机（`idle`）双足锁地与防漂移契约**：角色进入静止 `idle` 后启用角色/世界空间双足双骨（2-bone）地面锁脚 IK、脚掌/脚尖纯平旋转锁定及髋部（`Hips`）水平偏移抑制与双向接地钳制（目标鞋底高度 `≈ 2.2 mm`，严格约束于 `[0.0, 6.0] mm`，仅保留上胸与衣摆/发丝微弱呼吸感而不驱使双靴上下浮动或水平滑移）；连续采样 `≥ 4.0 s / ≥ 120 帧` 静止 `idle` 时，左右脚底水平总位移漂移须 `≤ 3.0 mm`、垂直离地起伏须 `≤ 3.0 mm`、最低鞋底高度保持于 `[0.0, 6.0] mm`。
   - `project/data/anim_clip_timing.json` 统一登记 `{clip, play_rate, hit_u, cancel_u, recovery_blend, ground_speed_mps}`（`play_rate ≤ 1.30`）：玩法在 `cancel_u` 后交还输入控制权，表现层继续播完收势或在上半身播完收势的同时混入下半身移动；`gu_character_showcase.gd` 与实机共用同一时序配置。
   - `dash`、`hit`、`cast_loop`、`cast_release` 严禁静态定格，须具备连续骨骼运动曲线与方向性回弹；启用 `meta_left_foot_lock` / `meta_right_foot_lock` 支撑足锁定降低整体抬髋抖动。
6. **画质一致性、角色曝光与版本号统一**：
   - `QinglanSubViewport3D` 跟随窗口分辨率变化并对齐显示精灵整像素；角色材质与舞台补光保障实机角色躯干平均亮度 `≥ 脚下地面平均亮度 × 0.60`。
   - 全仓库以根目录 `VERSION` 为唯一版本号来源，由发布与构建工具同步至 `project/project.godot`、`SaveManager.GAME_BUILD`、`title_screen.gd`、`gu_character_showcase.gd`、`postprocess_web_export.py` 与 `stage_gh_pages_release.py`；`SaveManager._migrate_envelope()` 永久向下兼容 `0.6.0-slice` / `0.9.0-slice` / `0.9.1-slice` 既有存档信封。

---

## 7. 绘制背景合成契约（TA-10 · Painted Backdrop Spike）

对应实施规格 [`../plans/painted-bg-spike.md`](../plans/painted-bg-spike.md)（听雨镇 `tingyu_town` 已于 `2026-12-08` 完成 `R0–R4` 并获 `Go` 裁决合入 `main`）及第二区推广规格 [`../plans/painted-bg-qinglan-pass.md`](../plans/painted-bg-qinglan-pass.md)（`qinglan_pass` 青岚山道，遵循 `ZONE_BOUNDS = Rect2(0, 0, 2400, 1400)` 与 `G3` 高差换算契约），保持 2D 玩法层与 `QinglanSubViewport3D → Stage3DDisplaySprite` 渲染链路不变，运行时代码组织于 `project/src/presentation/world3d/painted/`：

### 7.1 投影着色契约（`project/src/presentation/shaders_3d/painted_projection.gdshader`）

- 渲染模式：`render_mode unshaded, cull_disabled`，正常写入深度缓冲（`depth_draw_opaque`），代理几何统一关闭投射阴影（`cast_shadow = SHADOW_CASTING_SETTING_OFF`）。
- 像素空间双射：固定 35° 正交俯视镜头（`zoom == 1.0`，只平移不旋转）下，片元世界坐标 `w` 与地图像素坐标严格满足 `QinglanStage3D.pos_3d_to_2d` 同源映射，无需相机矩阵且与镜头平移无关：
  - `map_px = vec2(w.x, w.z * SIN_PITCH - w.y * COS_PITCH) / METERS_PER_PX`（其中 `METERS_PER_PX = 1.0 / 62.0`，`SIN_PITCH = 0.573576436`，`COS_PITCH = 0.819152044`）；
  - **高差地形基线换算契约（G3，扩至青岚山道与苍木古窟前必行）**：若绘制点位于 `y_3d = h ≠ 0` 的起伏地面或高台上，绘制图上的像素纵坐标 `y_painted_px` 对应的 `y = 0` 参考地面坐标须先消去高差偏移：`y_ground_map = y_painted_px + h * COS_PITCH / METERS_PER_PX`（约 `y_painted_px + 50.79 * h` px/m），等效 `pos_2d_to_3d(Vector2(x, y_painted_px + h * COS_PITCH / METERS_PER_PX), h)`（即卡片锚点按 `h` 接入三维地表高度，再按 `(y_ground_map - mask_top_py)` 生成上方卡片）。验证期 `tingyu_town` 地表基本平坦（起伏 `±0.055 m < 3 px`），无需改写听雨镇地表逻辑，但不得将未换算 `y_painted_px` 的公式直接推广至含 `-5.8 m` 深壑/高台阶的 `qinglan_pass` 与 `cangmu_cave`。
  - `uv = (map_px - bg_origin_px) / bg_size_px`，直接采样 `2400×1400` 区域绘制图 `backdrop_tex`；
  - 若绑定物体遮罩贴图 `mask_tex`（共用同一套 `uv`），当遮罩值低于阈值时执行 `discard`。

### 7.2 深度代理分类与登记

所有代理几何统一挂载投影着色材质，屏幕上显示绘制图像素，几何体仅负责写入深度以遮挡后方 3D 角色与交互物。各遮挡物在 `project/data/painted_bg/<zone_id>.json` 的 `occluders` 数组中按物体声明 `"proxy": "card" | "mesh"`：

1. **地面代理（Ground Proxy）**：覆盖地面、台阶、演武空地压实地坪与桥面，直接复用现有地形网格及 TA-09 的 `sample_ground_height` 高度图，替换为投影材质。
2. **遮挡代理 · 卡片（`"proxy": "card"` · `H1` 树木/竹丛与静止平面物体）**：用于 **全部树木（`tree`）与竹丛（`bamboo`）**、无对应白模三维节点的纯底图重绘静止交互物（`painted_interactable`）及平面补全物体。**停止对树木/竹丛复用旧版 3D `foliage_ink_card` 树叶镂空贴图（`foliage_tex`）**：`tree` / `bamboo` 一律回退为“树干/竹根接地中心线 + 实体手绘蒙版（已合并邻接枝冠并扣除相邻建筑屋顶）”的纯净竖直卡片代理（`alpha_cutoff = 0.50`），彻底根除人物在垂柳（`08_willow_half_behind`）与古樟（`04_behind_camphor`）树后剪影破碎孔洞与锯齿碎斑，并释放双视口下高过绘交叉面片网格。**可走上去的台阶、门槛与地面延伸台基（`台阶、台基`）属于地面而非竖立遮挡物，必须在离线提蒙版阶段从遮挡蒙版中扣除**（例如药庐正堂三层石阶、民居门前踏步、土地祠低矮台基、水埠石阶），卡片基线回退至台阶顶端 / 柱脚与实体墙面一线。同时，离线在 `<zone_id>.json` 中为每个卡片遮挡体预计算 `mask_bounds_px` 与 `mask_seg_bots_24`（消除切图期 `2400×1400` 遮罩 GPU 同步回读），桌面端在进入当前区域后通过 `ResourceLoader.load_threaded_request` 后台预热相邻手绘区底图与蒙版，保障无缝切区耗时稳定低于 `1.5 s`。
3. **遮挡代理 · 实心三维网格代理（`"proxy": "mesh"`，仅用于实心建筑/墙体/山石/洞窟古木石笋）**：对已完成对齐验收的实心结构（悬挑屋檐/披檐民居、药庐正堂、青岚破庙残殿、门楼、亭阁、石拱桥/悬木栈桥、院墙含演武空地矮木栏 `training_ground_fence`、土地祠、园林山石与路标，以及苍木古窟盘根古木 `CaveGnarledRoot_*`、石笋断岩 `CaveStalagmite_*`、兽首青铜火盆 `CaveBronzeBrazier_*` 与八卦首领祭坛 `WolfKingStoneAltar3D`），保留 `"proxy": "mesh"`：主投影与剪影黑代理材质同步执行 **`G2` 可走台阶/台基剔除**（药庐正堂三层石阶/前廊台基片元丢弃 `v_world_pos.y <= 0.58 m`，青岚破庙 Tripo #24 `RuinedMountainTemple3D` 阶梯/高台台基片元丢弃 `v_world_pos.y <= 0.92 m`，苍木古窟 `WolfKingStoneAltar3D` 可走八角八卦石坪片元丢弃 `v_world_pos.y <= 0.28 m` 以保留外圈 5 根残柱深度遮挡，双阶民居/土地祠/路标/亭阁丢弃 `v_world_pos.y <= 0.46 m`）与 **`cel_ink_arch` 接触裙边丢弃**（`COLOR.a < 0.09`）；苍木古窟两处可走云纹青石阶（`CaveMidStoneStairs`、`CaveAltarStoneStairs`）归为地面代理（`is_occluder = false`）；实心院墙/矮栏（`wall`）、园林山石/石笋（`rockery`）、桥体（`bridge`）与洞窟实心古木/火盆/祭坛设 `use_mask = false`（防止 `whitebox/id.png` 中前方物体在实心墙石上留下孔洞），其余建筑/亭阁/门楼网格代理同步挂载经台阶扣除与 GrabCut 贴合的绘制蒙版 `mask_tex`。

### 7.3 绘制模式场景开关、静止交互物遮罩高亮与调试对比键

- **隐藏项**：绘制模式启用时，隐藏代码生成的民居、院墙/木栏、牌坊、草亭、树木（含竹丛）、山石、Tripo 建筑可见材质网格（转为网格代理或隐藏），以及**已画入底图的常驻静止交互物 3D 网格**（各区引灵石碑、听雨镇济世丹炉/散修地摊/药肆木柜/弃置药篓/腐毒药渣桶/青木灵叶丛；PR #55 的 Tripo `.glb` 仅留存 `assets_src/` 供局部重画参考，不进入 `project/assets/` 运行时）。
- **保留与遮罩高亮项**：保留 Tripo 3D 角色、活体交互单位（如青岚受瘴幼兽）、状态可变/一次性交互机关与采集物（青岚赤阳火芝、苍木古窟腐瘴毒棘墙 `barrier_vine`、回环断龙石门 `shortcut_gate`、腐骨幽花 `herb_cave_stealth`、破邪石匣 `chest_poxue_pendant`、坐化遗骸 `ancient_remains` 及支持玄水净池变色的南窟水池 `CaveSpiritPool3D`）、**听雨镇演武空地 3 具 3D 动态练功木桩（`training_wooden_dummy`，挂载在 `actors_root_3d` / `LAYER_MAIN_3D`，保留完整 3D 受击变形回弹、反向外壳描边、接触阴影圆盘与方向投影，严禁压平进底图且不计入 `LAYER_ACTOR_MASK` 玩家单身遮挡掩码）**、战斗 3D 特效、天气粒子及从 2D 同步的点光源。常驻静止交互物的交互反馈由区域 JSON `interactables` 数组登记的专属遮罩（`masks/interact_<id>.png`）驱动：当鼠标悬停、玩家进入交互半径或按下 `Alt` 键时，在 `painted_projection.gdshader` 中沿对应遮罩边缘渲染温润矿物描边泛光，交互文字提示统一走 HUD 与 `NotifyHub`。
- **关闭屋顶淡出**：绘制模式下关闭 `roof_occluders` 透明度淡出逻辑（投影材质下屋顶后方仍是同一张绘制图），统一改由 7.5 节的被遮挡剪影承担位置提示。
- **缺省回退与调试开关**：若目标区域无绘制配置或资产缺失（如 R1/R2 期间的 `cangmu_cave`），自动回退至现有 3D 场景并输出开发期错误日志（不弹玩家通知）。在 [`input_router.gd`](../../project/src/game_state/input_router.gd) 中登记仅在 `OS.is_debug_build()` 下生效的新旧画面切换键 `KEY_F9`（已核对与 `F1–F4` 选人、战斗技能键及叙事确认键无冲突），切换反馈统一经 `NotifyHub` 输出调试提示。

### 7.4 角色描边、色带、LUT 色彩统一、就地取光与正片叠底投影（R3.1 / R3.2）

- **反向外壳深灰褐墨线**：`npr_wuxia_outline.gdshader` 在绘制模式下输出屏幕宽度约 `1.0–1.5 px` 的反向外壳描边（`cull_front, blend_mix`），墨色取手绘底图深灰褐线条色（非纯黑），`alpha ≈ 0.80`。
- **逐像素底色 × 顶点法线标量色带 × 单次矿物色彩校准（严禁单色纸人或迷彩碎斑）**：`npr_wuxia_character.gdshader` 先将线性 `albedo_tex` 精确还原为逐像素 sRGB 底色（完整保留脸、手、发、白领、衣袍、腰带与靴履各自颜色，严禁用单一角色纯色覆盖底色贴图），乘以纯标量曝光与光滑顶点法线 `N·L` 标量三阶色带及局部取光（顾长青街面主衣明度比收敛至 `~0.70–0.75` 沉稳深青色阶）；ORM 遮蔽影响度 `≤ 0.30` 且不进入色带阈值；`shadow_tint` 仅在 `N·L` 暗部色带以 `≤ 30%` 权重混入；单次执行矿物饱和度收敛（`sat_scale ≈ 0.90`，严禁双重套用 LUT 或黑位雾化抬升）后再转回线性空间输出；存活可见角色（含常驻环境 NPC、眼球与武器挂件）在非剪影状态下强制 `alpha = 1.0` 不透明。
- **就地取光（P1）与首领全屏 `LOD0` 保持**：实时采样角色脚下附近绘制图的平滑亮度与色相，将角色环境光在 `±30%` 范围内调制，使角色进出檐下阴影与亮街时明暗自然过渡；章节唯一大型首领（`boss_mist_wolf_king`）在 1080p 可见视野内（正交侧距 `< 26.0 m`）强制锁定 15,000 面 `LOD0`，防止处于画面边缘时切至减面低模。
- **正片叠底椭圆投影 + 接触圆斑**：`painted_projection.gdshader` 保持纯 `unshaded`，不启用兼容渲染器阴影接收层；每个 3D 角色挂载**沿世界 `sun_dir` 拉长的 `blend_mul` 正片叠底椭圆投影贴花**（不透明度 `0.35–0.50`，随角色转向保持世界光向恒定）以及不透明度 `0.40–0.55` 的脚底接触暗影圆片。

### 7.5 被遮挡剪影（`gl_compatibility` 双视口逐像素与基线前后序方案）

- **严格基线前后顺序与逐像素生效（E1）**：仅当角色地面基线位于遮挡物地面基线**后方**时，被屋檐、树冠或墙体绘制蒙版实际覆盖的像素才显示为半透明单色剪影；当角色站在遮挡物前方、台阶顶部或侧边（即便屏幕投影紧贴或擦碰墙面、竹丛蒙版边缘）时，剪影像素必须为 `0`；半身被挡时，严禁整身变色，未遮挡像素必须保持正常不透明固有色（`alpha = 1.0`）。
- 鉴于 Godot 4.3 `gl_compatibility` 渲染器不提供自定义模板缓冲通道，采用与主镜头同步且共享当前可见角色网格（`body_mesh_inst`）的两个 `1/2` 分辨率辅助 `SubViewport`：
  1. 视口 A 仅渲染角色，生成“全身蒙版”；
  2. 视口 B 渲染经绘制蒙版裁剪的深度代理（黑色）与角色（白色）并开启深度测试，生成“可见蒙版”；
  3. 在 2D 合成着色器中以“全身蒙版 − 可见蒙版”并施加可见区防渗门限（`vis_m` 门控），逐像素提取真实被遮挡区域叠加半透明单色剪影。
- **同一帧无损基准定义**：核验未遮挡可见部分像素漂移时，基准“原画面”严格定义为**冻结全部 3D `SubViewport`（`UPDATE_DISABLED`）与世界节点 `_process`（`PROCESS_MODE_DISABLED`）的同一渲染帧下，仅关闭 2D 剪影合成层（`silhouette_enabled = false`）重绘出的画面**，在角色可见蒙版内逐像素比较平均误差须 `≤ 0.5/255`。

### 7.6 动态叠加层（Overlays）

- **水渠（`water`）**：在水面蒙版区域内对绘制图执行 UV 扰动与高光闪烁，最大位移 `≤ 3 px`，不得露出边缘接缝。
- **灯笼与炉火（`flicker`）**：在发光蒙版区域（白天阴雨仅药庐与茶寮点灯）叠加 `0.5–2 Hz` 低频亮度呼吸，并同步驱动对应 `OmniLight3D` / `PointLight2D` 能量，禁止高频频闪。
- **树冠与竹叶（`sway`）**：仅在远离角色脚下地面的上部树冠蒙版内施加按树错相的缓慢 UV 摆动，最大位移 `≤ 2 px`（严禁覆盖角色脚下地表与演武空地地面）。
- **雨丝与落叶**：直接沿用现有 `CPUParticles3D` 天气粒子。

### 7.7 技术与画风融合自动闸门（PR 必附手绘合成画面实测原始数据）

1. **投影数学**：以白模颜色图作为临时绘制图投影至代理几何，在 `1920×1080` 下取 3 个机位与白模直出画面逐像素比对，平均误差 `≤ 2/255`，边缘错位 `≤ 1 px`。
2. **轮廓与 2D 碰撞对齐及 6 民居实走验证**：白模建筑移位后必须同步更新 2D 碰撞墙、重渲白模五图并重提蒙版，`tools/painted_bg/check_alignment.py --strict` 实测关键遮挡物平均边缘距离 `≤ 4 px`、P98 `≤ 12 px`、可行走边界偏差 `≤ 6 px`、2D 碰撞墙对新白模偏差 `≤ 8 px`；同时由实玩探针驱动顾长青绕行 6 栋民居外墙（含修复后的 `FolkHouse_NW1` 与 `FolkHouse_WestMid`）并试探碰撞，验证零穿入新屋轮廓、零被旧址空气墙阻挡。
3. **8 检查点（含归位 `CP7`）、正堂台阶（G2）与分类环形扫描（G1 / H1）**：
   - **8 检查点 + 正堂三层台阶门禁（`occlusion_8_checkpoints_gate` & `g2_yaolu_main_hall_steps_gate`）**：驱动顾长青实走测试 ① 门楼前、② 穿门洞、③ 院内檐下、④ 古樟后、⑤ 院墙前、⑥ **紧贴院墙前方**、⑦ **紧贴真实竹丛 `town_bamboo_5` 侧边（归位至 `(2206, 1164)` 一带真实竹丛旁）**、⑧ **半身位于垂柳后方**，以及 **`G2` 药庐正堂前石阶 `(1260, 578)` 与 `(1300, 572)`**。其中 ⑥、⑦ 须先断言重叠 `≥ 25%` 且脚底在基线前/侧，剪影 `== 0`；`(1260, 578)` 与 `(1300, 572)` 须断言 2D 可行走且剪影 `== 0`、同帧漂移 `≤ 0.5/255`；④、⑧ 须确认树冠剪影无内生镂空碎洞；⑧ 须断言被挡比例 `[30%, 70%]` 且同帧未挡漂移 `≤ 0.5/255`。
   - **G1 / H1 分类 16×2 环形扫描门禁（`occluder_ring_scan_gate`，`"reference_mode": "legacy_3d_ab"`）**：围绕扣除台阶后的轮廓执行 `16 方向 × 2 半径（10 px, 25 px）` 自动环形扫描；**所有候选点必须先通过 2D 碰撞与可走水域检测，严禁传送到墙体内**。
     - **实心结构/建筑/院墙/门楼/亭阁/山石/路标/交互物（`"proxy": "mesh"` 或 `"painted_interactable"`）**：同点位跑 `F9` 旧版 3D（`roof_alpha = 1.0` 且排除地面踏步表层）vs 开启手绘，附 `8 px` 对齐误差带，单点被挡像素 `IoU ≥ 0.80` 或差异 `≤ 40 px` @1080p，不一致点数 `== 0`。
     - **树木与竹丛卡片代理（`category in {"tree", "bamboo"}`, `"proxy": "card"` · `H1` 规则）**：因旧版 3D 使用 `foliage_ink_card` 碎片镂空叶卡而手绘模式已恢复纯净实心手绘树冠蒙版（禁止拿碎片孔洞当正答惩罚实心剪影），其可走环扫样本强制通过双项独立基准校验：① 角色脚底位于树根/竹根接地中心线前侧时（`py >= baseline_y - 1.0`），手绘遮挡须与同点位实体架构旧 3D 遮挡一致（零伪触发）；② 角色位于中心线后方时（`py < baseline_y - 2.0`），以 `full_im` 角色像素直接投影至 `masks/<tree_or_bamboo>.png`（并叠合其余激活前置遮挡与实体 3D 建筑遮挡）的独立 2D 蒙版投影真值对比实测 `PaintedMaskVisVP`，须满足 `IoU ≥ 0.85`（或 `8 px` 误差带差异 `≤ 40 px @1080p`）且重叠核心区内部孔洞率 `≤ 2%`，`mismatch_count == 0`。
4. **角色进画融合、分区辨识色、部位可分辨与 `idle` 双足锁地（必须实测，零豁免）**：
   - 亮度区间（AB-14）：全体受检角色（顾长青、沈清禾、裴昭、货郎 NPC）躯干平均亮度 ÷ 周边地面平均亮度均满足 **`0.60 ≤ 比值 ≤ 0.85`**（顾长青街面收敛至 **`~0.70–0.75`** 沉稳深青色阶）；
   - 材质分区辨识色与饱和度保持：以角色各自原始 `albedo_tex` 材质分区为基准，有色分区色相偏差 **`≤ 12°`**（顾长青主衣保持深青色），饱和度保留率 **`≥ 0.80`**（与原始底色相对偏差 **`≤ ±20%`**，且不超过周边底图受光彩绘饱和度的 `+20%`），单个衣服分区内部异色碎斑 **`≤ 2%`**，非剪影状态 **`0 px`** 镂空噪点；
   - 部位可分辨：1:1 截图中脸或手皮肤分区与主衣服分区明度差 **`≥ 15/255`** 或色相差 **`≥ 20°`**；
   - 墨线与阴影可见：角色外轮廓检出深灰褐描边像素，脚下/`sun_dir` 投影区与未遮蔽地面明度差 **`≥ 8/255`**；阶段 1 鞋底接地高度误差不退化；
   - **`idle` 静止双足锁地稳定性门禁（`idle_grounding_stability_gate`）**：对顾长青、沈清禾、裴昭与货郎 NPC 各连续采样 `240 帧（4.0 s @ 60 Hz）` 静止 `idle`，断言双脚脚踝/靴底触地点水平最大漂移 `≤ 3.0 mm`、垂直离地起伏 `≤ 3.0 mm`、最低鞋底高度 `∈ [0.0, 6.0] mm`。
5. **听雨镇演武空地与 3D 练功木桩门禁（`training_ground_dummy_gate`）**：
   - 实走验证可无空气墙阻挡步入西北演武空地并受矮栏碰撞阻挡；`Tab`/左键选中木桩、打出普攻连招与至少 1 个单体技 + 1 个范围技命中多木桩，核验木桩受击闪白、受击方向三维弹性倾倒回弹、`sfx_wood_dummy_hit` 音效、3D 木屑/剑气特效、`NotifyHub` 飘字及 0 血/脱战自动回满轻量提示全部触发，且全程 `in_combat == false`、灵石/经验/背包/任务/`cleared_encounters`/剑匣进度与正式存档 `100%` 零变化。
6. **性能、包体、四分支合流 SHA 与 `H2` 批次核验门禁**：同机位帧时间较基线 `2613cc52` 劣化不超过 `10%`（软件 GL 仅作自动回归，硬件 GPU 桌面与 WebGL `≥ 30 fps` 实测于 R4 单独验证，未测标“待审核人实机验证”）；单区域导出 `.pck` 体积增量 `≤ 6 MB`（双模式 `F9` 同包期 `index.pck + index.wasm < 85 + 6×启用区数 MiB`）；`build_review_page.py` 自动执行 `git merge-base --is-ancestor` 校验四分支合流、执行 **`H2` `r3_capture_manifest.json` 同批次 SHA-256 校验（严禁任何未重采旧图改名 `_<sha7>` 冒充新构建，不一致即报错中止）** 并检查完整门禁字段；`tools/run_all_checks.py`、`tools/manifest_guard.py --check` 与现有 E2E 全部通过。

---

## 8. 统一 3D 战斗特效、真实骨骼挂点投影与动作打击感契约（TA-11 · 2026-12-09）

对应实施计划 [`../plans/character-skill-overhaul.md`](../plans/character-skill-overhaul.md)，与 `CB-11`、`AB-16` 及 `TA-10` 深度代理体系无缝衔接：

1. **严格 3D 渲染层级与遮罩隔离（`LAYER_MAIN_3D = 1`）**：
   - `QinglanStage3D` 新增 `GroundDecalRoot3D` 承载所有贴地战斗阵纹（八卦施法阵、青囊莲华阵、火莲焦痕、五行地面印记、Boss 朱砂圆环/扇形预警及右键青玉水波）：统一落位于 `y = sample_ground_height(p2) + 0.035 m`，使用 `vfx_ground_decal_3d.gdshader`（`depth_draw_never`、`depth_test` 开启、`render_priority = -2`、`layers = LAYER_MAIN_3D`），确保 3D 角色鞋底与身体永远站立于地面阵纹之上，且建筑/古樟/石柱深度代理可自然遮蔽其后方地面阵纹，同时绝不污染双半分辨率剪影视口（`LAYER_SIL_PROXY_BLACK = 4`、`LAYER_SIL_ACTOR_WHITE = 8`）。
   - `CombatVfxOverlay`（`_ground_vfx`）保留全部公开数据字段（`active_telegraphs / _ground_arrays / _move_ripples / move_previews`）与 UNSHADED 材质以保持 100% E2E 契约兼容；在 `use_3d_stage == true` 且非无头渲染时，`_ground_vfx._draw()` 仅绘制 2D 战术凝时 `move_previews` 虚线与文字标牌，跳过会压住 3D 角色的 2D 地面贴图绘制。
2. **真实 3D 骨骼挂点反投与空间对齐**：
   - `QinglanStage3D.get_actor_socket_2d(actor_2d, slot)` 必须优先读取 `ProceduralActor3D` 实挂于 `BoneAttachment3D` 下的 `weapon_tip_marker`、`chest_vfx_marker` 与头部挂点世界坐标，经与相机完全同源的 `pos_3d_to_2d(w3)` 换算回逻辑 2D 坐标（根除巨兽与高台挂点错位）。
   - 全部 3D 刀光、飞剑、五行法浪、协战与瞬身残影必须以 `sample_ground_height(pos_2d)` 为基准高度，并以 `GroundMetric.yaw_from_2d(dir_2d)` 计算 3D 偏航角（偏航误差 `≤ 2.0°`）。
3. **3D 实时受击闪白、技能动态补光与池化水墨残影**：
   - `QinglanWorld._sync_all_world_actors_into_3d()` 必须每帧向 `sync_actor_state_3d()` 传入 `actor.get_hit_flash_ratio()`（根除写死 `0.0` 断线）；`npr_wuxia_character.gdshader` 在手绘模式下接收 `hit_flash`、`painted_skill_light`（由 `QinglanStage3D` 短时效技能光脉冲衰减调制，限幅 `±18%`）与 `status_aura_tint / status_aura_w`。
   - `spawn_dash_afterimage_3d()` 严禁在运行时现场 `instantiate()` 完整 GLB 骨架，改为从预分配的轻量低模/静态快照网格池复用并挂载 `vfx_ink_afterimage_3d.gdshader`，消除 `Shift` 瞬身帧尖刺；`dash_to_melee` 同步切至 3D 水墨残影，彻底废弃旧 2D 精灵图残影拷贝。
   - `spawn_companion_assist_3d()` 必须同步区域 `painted_zone_lighting` 与 `sample_ground_height(impact_2d)`，播放角色专属离线烘焙协战动画（`pei_assist_slam` / `assist_lotus_drop`）。
4. **2D/3D 去重与 `WeaponTrailRibbon3D` 剑尖拖尾**：
   - `use_3d_stage == true` 时，近战弧光、飞剑、五行立体法浪、岩柱、剑匣阵与护盾均由 `QinglanStage3D` 唯一主责绘制，并辅以按 `combat_delta` 采样 `sword_grip_world / sword_tip_world` 实时生成的 `WeaponTrailRibbon3D`；`_sky_vfx` 仅保留轻量 2D 墨点/花瓣/火星 `GPUParticles2D`、打断古篆交叉标与 `Space` 凝时 `queued_skill_lines`，彻底消灭双轨贴片重影。
5. **确定性 `PendingHitTimeline` 与专项门禁**：
   - `RtwpCombatController` 内置 `PendingHitTimeline` 仅由 `combat_delta` 驱动（`Space` 凝时与 `hitstop` 期间 100% 冻结）；同步配套 [`probe_combat_feel_and_vfx.gd`](../../tools/qa_capture/probe_combat_feel_and_vfx.gd) 对地面层级不压人、3D 受击闪白、高程/挂点/偏航精度、`hit_u` 顿帧时机、连闪无尖刺、霓虹 `< 0.2%` 与 `AB-14` 明度比实施自动化非零退出门禁。

## 9. 动作时序单一真源、全员动作审查台与去自证门禁（TA-12 · R1.1 · 2026-12-09）

承接 CB-12 / AB-17，针对 R1 审查（[`combat_overhaul_r1_review.md`](../reviews/combat_overhaul_r1_review.md)）指出的工程问题，作如下强制规范：

1. **时序单一真源**：
   - 离线烘焙器 `tools/build_ch01_combat_anims.gd` 的每个剪辑配置必须声明 `contact_u`（多段为 `contact_events`）与逐段 `ease` 类型，并在烘焙完成后回写 `project/data/anim_clip_timing.json` 中该角色分区的 `clip / clip_len / play_rate / contact_u(contact_events) / cancel_sec / visual_duration`；`hit_delay_sec` 与 `hit_u` 字段删除，由 `AnimClipTiming` 运行时派生。
   - `TripoCharacterRig3D._sample_clean_animation()`、`RtwpCombatController`（含敌方读条释放时长）与审查台 `GuCharacterShowcase` 只从 `AnimClipTiming` 读取 `play_rate / visual_duration / cancel_sec`，禁止硬编码倍速（现 `1.15 / 1.05`）或固定时长（现 `0.72 / 0.48`）。
   - `AnimClipTiming.get_role_action_timing()` 对缺失的 `(角色, anim_state)` 不得静默回落到 `humanoid_default`：开发构建 `push_error`，CI 由数据 lint 拦截。
2. **数据 lint（CI 必跑，非零退出）**：
   - `skills.json` 与敌方攻击表中每个 `(角色, anim_state)` 均在 `anim_clip_timing.json` 对应分区登记，且对应剪辑存在于该角色动作库；
   - 派生 `hit_delay_sec` 落入 CB-12 ② 的窗口；
   - 剪辑足锁轨与脚部关键帧一致（脚部关键帧位移 `> 5mm` 的区间锁定值必须为 `0`）；
   - 人形与四足全身骨骼解剖物理约束（阈值统一登记于 `combat_gate_thresholds.json` 的 `anatomy_limits`）：
     1. **手腕与五指（覆盖全部人形烘焙剪辑）**：左右手腕总弯折 `≤30°` / 屈伸 `≤28°` / 尺桡偏 `≤22°` / 轴扭 `≤18°`；五指（含拇指）单指节弯折 `≤65°` 且严禁向手背反折（`≤15°`），持械右手保持向掌心圆弧卷握（`≥35°`）；
     2. **1-DOF 肘/膝铰链平面、上臂轴扭与防反折限幅（离线烘焙 + 运行时 60Hz 双轨门禁）**：双骨 IK 必须旋转上臂（`Arm` 轴扭 `≤84°`）与大腿（`UpLeg` 轴扭 `≤50°`）对齐单自由度铰链屈曲轴，杜绝肘/膝侧向折断、反向过伸或锐角鸡翅折臂（屈曲 `≥15°` 时铰链平面偏差 `elbow_hinge_err_max_deg ≤ 12°`、`knee_hinge_err_max_deg ≤ 12°`，战斗肘屈曲 `[7°, 118°]`，膝屈曲 `≤142°`）；躯干局部坐标系下（由双肩连线导出前向 `+Z`），屈肘 `≥40°` 时严禁前臂向肩后反折（`forearm_back_fold_max ≤ 0.28`，背手低垂态如裴照 `relaxed_back` 除外）；过顶劈砸与双袖挥击手腕走前向/外展舒展圆弧，严禁贴胸直插或高举锐角诱发螳螂肘；`TripoCharacterRig3D` 姿态后置限速须在骨骼局部空间对 `RightArm/RightForeArm/RightHand` 插值并按 `Hips` 旋转帧差补偿转身角速度（杜绝 360° 旋斩将右臂拉扯至背后），非循环剪辑时钟回卷时自动触发平滑过渡；`inspect_anim_libs.gd` 与 `lint_combat_anims.py` 同步对全员 6 名人形角色执行实时 `TripoCharacterRig3D.step_rig()` 60Hz 门禁校验；
     3. **躯干椭圆柱净空、颈腰扭转与突刺剑指仰角**：躯干防穿采用解剖椭圆柱截面（适配自然屈肘贴腰背手）；肘/腕对躯干轴线保持最小净空，锁定脚脚底仰角 `≤8°`、脚趾倾角 `≤12°`、骨盆与支撑脚偏航差 `≤54°`、头颈相对上胸偏航 `≤48°` / 俯仰 `≤34°`；正前方直刺/剑指招式在 `contact_u` 接触帧剑身水平仰角 `≤24°`（严禁直刺剑尖朝天）；
     4. **四足异兽接地与四爪支撑**：`TripoQuadrupedRig3D` 对非腾空段实施爪端接地保持与动态蒙皮底包钳制（地面态 `min_y ≥ +4 mm`，蓄力/咆哮/受击/倒地态严禁前肢入地或四爪悬空）；
   - 动作库中不存在未被任何状态引用的死剪辑。
3. **门禁阈值统一来源**：G-C1..G-C11 全部阈值集中登记于单一 JSON（建议 `tools/qa_capture/combat_gate_thresholds.json`），计划书、探针与评审页三处只读取该文件，消除现有 G-C2（`0.45` vs `0.65`）、G-C3（`0.05 / 0.15 / 0.08 m`）等漂移。
4. **去自证门禁**：
   - G-C3 狼口挂点须与**独立来源**（头骨 `Head_2` 骨骼世界坐标沿颌向偏移）比较，并校验屏幕投影中狼口位于胸口挂点上方，不得与生成挂点所用的同一 `weapon_tip_marker` 自比；刀光高程须与实际剑尖 `sword_tip_world` 比较，而非实现所用的 `bridge_h + 1.02` 公式。
   - G-C4+：遍历全部技能与敌方攻击，校验 `|实际结算时刻 − 派生接触时刻|` 轻招 `≤ 17ms`、重招/大招 `≤ 33ms`；校验 `Q / Shift / E` 仍 `< 50ms`。
   - G-C5+：覆盖（0 回落）+ 差异（跨角色同类剪辑剑尖/手腕轨迹平均差 `≥ 0.12m`，按 `hs` 身高归一）。
   - G-C10 足锁一致：锁定为 `1` 期间脚的世界位移 `≤ 5mm`。
   - G-C11 Boss 前摇可辨：不同危险招式前摇稳态骨骼姿态距离 `≥ 阈值`（以阈值文件登记）。
5. **全员动作审查台**：扩展 `GuCharacterShowcase` 为全员（顾/沈/裴/劫修/毒巫/木傀/狼王/灵宠）逐剪辑审查台：隐藏 HUD 与 2D 特效、`1920×1080`、游戏视角 + 侧视双机位、`0.25×` 慢放、叠加 `contact_u` 竖线与足锁状态条；评审页每个剪辑单独一段，与实机对局视频（镜头跟随战斗中心）并列呈现。审查台为非正式模式，沿用 `persistentPaths: []` 物理隔离，不读写正式存档。

## 10. 第一章全量稳定性、资产无损风格化与核心架构加固契约（TA-13 · 2026-12-10）

承接 [`ch01-full-optimization-plan.md`](../plans/ch01-full-optimization-plan.md)，针对技能、动作、工笔材质、战斗与附属系统全量审计结果定立以下工程强制规范：

1. **全技能 3D 武器拖尾与协战对象池化**：
   - `QinglanStage3D` 的武器拖尾激活判定必须覆盖 `anim_clip_timing.json` 登记的全部近战/持械技能 `anim_state`（杜绝残留旧状态名），并由预热的 2 槽协战角色对象池（`_assist_actor_pool`）复用裴照/沈清禾 3D 骨架与拖尾，彻底消除 Q/E 协战运行时实例化完整 GLB 的帧尖刺。
2. **离线 GLB 图像块无损原地风格化（PR-4 · O7）**：
   - `tools/stylize_ch01_character_textures.py` 严格只读 `assets_src/` 4K 原母盘，原地仅重写运行时 GLB 的嵌入图像 `bufferView` 与纹理 MIME 类型，保持网格/蒙皮/动画/accessor 与 `asset.generator="Tripo"`、`AIGC`、`local_alignment`、`runtime_pipeline` 等元数据字节级不变，确保 48/48 水密流形、`verify_m2_gu_quantitative_gate` 零回归、资产清单 `100%` SHA-256 同步及 Web 三区总包 `< 103.00 MiB`。
3. **迭代扫掠碰撞与单源坐标**：
   - `_resolve_move_collision()` 升级为多轮迭代解算与 `≤ 12px` 分步扫掠，覆盖普通走位、LMB 前冲、`Shift` 瞬身与 `dash_to_melee`，根除薄围栏隧穿与卡死；头顶血条统一读取 3D 实际站立高度投影，飘字偏移唯一归口于 `NotificationOverlay` 避免双源反相抵消。
4. **原子存档安全、模式栈防穿透与重绑键隔离**：
   - `SaveManager` 写盘先完整落盘 `.tmp` 并备份原文件至 `.bak` 后执行安全替换，主槽缺失但 `.bak` 完整时允许直接从 `.bak` 恢复，滚动自动槽游标随设置持久化；切区自动存档严格晚于 `load_zone` 落位执行，标题页继续/读档尊重 `saved_player_pos`；`GuCharacterShowcase` 入口强制置 `CampaignState.sandbox_mode = true`。
   - `InputRouter` 增设 `rebinding_active` 捕获态以放行 `Esc`/`Space`/全局热键至重绑 UI，保留系统功能键，导入键位采用“清表后批量写入”消除两键互换丢配置，并放行 `M` 键在 `MODE_MODAL_MENU` 开关舆图；`NarrativeStage` 先执行 `_close_stage()` 再派发会打开模态窗的终结动作（如章末结算卷轴），`DefeatRecapScroll` 在读档取消后自动复现，杜绝 0 HP 尸体态或键位穿透软锁。
   - 主线破庙妖狼（`enc_temple_wolves`）与支线竹林劫修（`enc_rogue_ambush`）触发门控改为检查战果标志而非前置对话标志，保证团灭重整后可稳定再战不软锁。

## 11. 3D 角色近景舞台复用、装备外观联动与 Web 包体治理契约（TA-14 · 2026-12-10）

承接 `AB-19`、`CB-14` 与 `UX-09`，明确路线 A 3D 表现力升级的工程实现约束：

1. **统一可复用透视影棚组件（`StudioCharacterStage3D`）**：
   - 封装独立 `own_world_3d = true` 的 `SubViewport`、`FOV=28°` 透视 `Camera3D`、宋明三点影棚布光与 `TripoCharacterRig3D` 实例管理；支持 `transparent_bg = true` 透明叠加暖宣道匣底页、标题画卷与墨卷 Cut-in 视窗。
   - 空闲或不可见时自动将 `render_target_update_mode` 切换为 `SubViewport.UPDATE_DISABLED`（可见时 `UPDATE_ALWAYS`），杜绝隐藏 SubViewport 占用 CPU/GPU 帧时间，确保大世界 `T4-W1-01` P95 仍 `< 14.0ms`。
2. **装备 3D 外观同步接口**：
   - `TripoCharacterRig3D` 提供 `apply_equipment_visuals(eq_map: Dictionary)`，统一依据当前装备字典（兵器品阶/蓝字特技、宝器挂饰与道袍配色润饰）同步驱动手持兵器灵纹/金属光泽与腰间护身灵玉微粒，供大世界 `QinglanStage3D`、道匣 `DaoCasketPanel` 与标题 `TitleScreen` 共用，单一真源零分叉。
3. **主角 GLB 无损 LOD 升格与 Web 冗余剔除**：
   - `tools/optimize_hero_glb_lod.py` 基于只读 `assets_src/` 归档契约，在纯二进制 glTF 层将 `gu_changqing.glb` 内已通过 `verify_m2_gu_quantitative_gate` 校验的 `GuBody_LOD1_Mesh`（`31,488 tris` + 完整 6 组面部形态键与骨骼蒙皮）升格为 `GuBody_LOD0_Mesh`，`GuBody_LOD2_Mesh`（`18,128 tris`）升格为 `GuBody_LOD1_Mesh` 并由 `GuBody_LOD2` 零增量共享引用，同步保留全部 `asset.generator="Tripo"`、`AIGC` 与校准扩展并刷新 `docs/asset-manifest.json` SHA-256。
   - `project/export_presets.cfg` 的 `[preset.0]`（Web）`exclude_filter` 增补剔除已退役旧 2D `assets/sprites/*` 与 `assets/rigs/*`（保留磁盘源文件供桌面/测试套件完整运行），使 Web 总包体 `index.pck + index.wasm` 回落至 `~78–86 MiB`（远低于 `103.00 MiB` 上限）。

## 12. 全量品质洗底工程契约：GLB 法线平滑、0 帧差相机、手绘 3D 特效卡与网格寻路（TA-15 · 2026-12-10）

承接 `AB-20`、`CB-15` 与 `UX-10`，确立 M1–M4 工程级架构防回归底线：

1. **离线无损 GLB 顶点法线平滑管线（`tools/smooth_glb_normals.py`）**：
   - 保持原始网格拓扑、UV、蒙皮权重与 Tripo/AIGC 元数据 100% 不变，对 `v/t > 1.2` 的分裂面顶点按空间位置容差 `1e-5 m` 与折角阈值 `62°` 聚合并面积加权平滑法线，消除全部非主角角色/敌怪/灵宠的折纸硬边三角面并同步 `docs/asset-manifest.json` SHA-256。
2. **影棚单主光 + 进画着色器统一接口**：
   - `StudioCharacterStage3D` 改用单主光投射阴影 + 受控着色器补光（彻底消除 `light()` 三倍叠加 `hemi_fill/view_rim` 死白），并每帧同步 `has_gaze_target = true` 朝向影棚相机；`npr_wuxia_character.gdshader` / `npr_wuxia_outline.gdshader` 改用相对 `standing_height_m` 归一化比率替代顾长青 1.78m 硬编码米数框，并用 `AnimClipTiming.canonical_role_id()` 统一辨识非人模型。
3. **3D 手绘特效贴图管线 + 池化 3D 粒子 + 地面米制圆统一**：
   - `CombatVfxBuilder3D` 与 `QinglanStage3D` 将既有手绘特效 PNG 绑定至 3D 曲面卡与贴地阵（支持 UV 扫光、Alpha 溶蚀与受控核心 `blend_add` 微辉光），配套对象池 3D 粒子与 3D 菲涅尔护盾罩；`RtwpCombatController` 统一基于 `GroundMetric` 3D 地面米制距离执行预警圈/AoE 命中判定与弹道飞行延时结算。
4. **0 帧差相机同步、LUT 拾取与轻量 A\* 绕障**：
   - `QinglanWorld` 先更新平滑相机并显式调用 `_stage_3d.sync_camera_2d()`，将全部脚下选中圈/水波迁入 `GroundDecalRoot3D`；手绘模式拾取优先采样 `interact_id_lut.png` 并对齐 `painted_bg/*.json` 交互坐标；2400×1400 场景使用 `32px` 轻量网格 A\*（`75×44`）驱动右键/远距自动交互绕障，配卡死保护与二级面板滚动位置保持。



