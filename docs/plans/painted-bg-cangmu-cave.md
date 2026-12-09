# 《尘缘问道》手绘背景加 3D 角色推广实施规格 · 第三区：`cangmu_cave`（苍木灵枢古窟）

- **前置基线**：`main @ e635ba5`（第一区听雨镇 `tingyu_town` 与第二区青岚山道 `qinglan_pass` 均已完成 `R1–R4` 全节点审核并获 **`Go`** 裁决合入 `main`；全章 `R0` 宋明青绿工笔风格基准与本区 Gate 3 自有主参考 [`master_b_cangmu_rtwp.png`](../reviews/gate3_masters/master_b_cangmu_rtwp.png) 均已就绪，本区跳过 `R0`，直接按 **`R1 → R2 → R3 → R4`** 逐级停机待审）。
- **关联主规格**：[`painted-bg-spike.md`](painted-bg-spike.md)、[`painted-bg-qinglan-pass.md`](painted-bg-qinglan-pass.md)、[`../design/30-tech-architecture-godot.md`](../design/30-tech-architecture-godot.md) 第 7 节、[`../design/31-content-pipeline.md`](../design/31-content-pipeline.md) 第 7 节、[`../design/20-art-bible.md`](../design/20-art-bible.md) `AB-15`。
- **范围与预算硬约束（`AGENTS.md`）**：
  - 仅作用于 `cangmu_cave`（`ZONE_BOUNDS = Rect2(0, 0, 2400, 1400)`），不新增任何玩法系统、货币或常驻 UI 入口（保持 13/8 系统预算不变）；
  - 单区域运行时手绘资产增量（`project/assets/painted_bg/cangmu_cave/` + `project/data/painted_bg/cangmu_cave.json`）**`≤ 6.0 MB`**；三区双模式 `F9` 共存期 Web `.pck + .wasm < 85 + 6 × 3 = 103 MiB`；
  - 全部输入仅限项目自有资产（白模 `color_padded_16x9.png` + `docs/reviews/gate3_masters/master_b_cangmu_rtwp.png` + `assets_src/painted_bg/style_refs/r0_selected_style_target.png`），零第三方游戏截图输入；所有生成记录全量写入 `assets_src/painted_bg/cangmu_cave/gen/gen_log.jsonl`。

---

## 1. 地底古窟空间结构、光影氛围与 `Master B` 对齐契约

与室外阴雨山镇（听雨镇）及峡谷山道（青岚山道）不同，`cangmu_cave` 为第一章终章地下溶洞秘境（三段回环五行禁制 + 雾隐狼王首领战），核心视觉与技术约束如下：

1. **四段斜切洞室与回环拓扑（严禁封死通道）**：
   - **西入口与主咽喉廊道**：`(60, 1085) → (855, 1075)`（含五行禁制 ① `barrier_vine` 毒棘墙 `(640, 1085)`，未焚前阻断主路）；
   - **回环捷径内廊**：`(490, 1075) ↔ (490, 725) ↔ (1275, 725)`（含机关断龙石门 `shortcut_gate` `(490, 885)`）；
   - **北侧敛息潜行石室**：`(740..1230, 184..695)`（巡逻守窟木傀 `wood_golem` `(980, 430)`，北壁 `herb_cave_stealth` `(835, 235)` 与 `chest_poxue_pendant` `(1125, 235)`）；
   - **南侧灵泉/瘴池支窟**：`(855..1412, 1068..1252)`（含 `CaveSpiritPool3D` `(1120, 1155)` 与坐化古修遗骸 `ancient_remains` `(1310, 1165)`）；
   - **中枢石阶与东侧八卦首领祭坛**：经 `CaveMidStoneStairs` `(1078, 912)` → 中枢引灵石碑 `stele_cave_mid` `(1290, 725)` → `CaveAltarStoneStairs` `(1485, 612)` → 战前石碑 `stele_wolf_altar` `(1650, 505)` → 八角朱砂八卦首领古祭坛 `WolfKingStoneAltar3D` `(2025, 545)`。
2. **地下溶洞氛围与 `T4-W1-01` 亮度/霓虹硬指标**：
   - 画面整体沿用宋明青绿工笔线稿 + 矿物颜料，但色温与明度严格收敛至地下洞窟基调（对齐 [`master_b_cangmu_rtwp.png`](../reviews/gate3_masters/master_b_cangmu_rtwp.png)：青灰斧劈皴玄岩洞壁、苔藓斑驳石板地坪、深褐苍劲盘根古木、暗朱砂磨蚀八卦铭文、暖琥珀青铜兽首火盆炭火）；
   - 严禁过曝白昼光或荧光紫/青霓虹像素（满足 `T4-W1-01` `mean_luma > 0.08` 且高饱和霓虹像素 `< 0.2%`，同时保障三主角、雾隐狼王及战斗红色预警圈极高可读性）；
   - 洞窟主天光方向默认延续全章一致的左上斜射 `sun_dir = [0.4557, -0.7547, 0.4719]`（R1 审核时由审核人确认是否保持统一主光向 + 局部暖火盆/冷石碑补光）。

---

## 2. 场景物体分层、深度代理（`G2` / `H1`）与活体/状态切换交互边界

| 类别 | 对应节点 / 实体 | 手绘模式处理策略 | 依据与说明 |
|---|---|---|---|
| **地面与可走云纹石阶（`ground` / `stairs`）** | `TerrainBluestoneChunk_*`、`CaveMidStoneStairs` `(1078, 912)`、`CaveAltarStoneStairs` `(1485, 612)` | 挂载投影着色材质（`is_occluder = false`），保留 `sample_ground_height` 3D 石阶高度同步 | 角色上下两处云纹青石阶零腿脚误剪影、高度平滑衔接 |
| **南窟灵泉/瘴池水面（`water` · 动态状态切换）** | `CaveSpiritPool3D` `(1120, 1155)`（对应 `barrier_pool`） | 保留 3D 动态水池着色器或支持 `set_cave_pool_cleansed_3d(cleansed)` 实时切色（未净紫暗腐瘴 → 净池清冽青碧灵泉） | 确保沈清禾玄水净池后手绘模式下水色变化与旧版 3D 同样清晰无残影 |
| **实心盘根古木、斧劈石笋与青铜火盆（`mesh` · `H1` 天然零碎洞）** | `CaveGnarledRoot_0..4`（5 柱盘根古木）、`CaveStalagmite_0..7`（8 簇石笋断岩）、`CaveBronzeBrazier_0..2`（3 座兽首青铜火盆） | **统一 `"proxy": "mesh"` + `use_mask = false`**（三类资产均为实体雕塑网格，零 `foliage_ink_card` 镂空叶卡，结构性杜绝 `H1` 剪影碎洞） | 完整保留立体深度遮挡与零 GPU 卡片蒙版回读开销 |
| **八卦首领古祭坛（`mesh` · `G2` 台基片元丢弃）** | `WolfKingStoneAltar3D` `(2025, 545)` | **`"proxy": "mesh"` + `use_mask = false` + `G2 min_world_y = 0.28 m`** | 祭坛可行走八角八卦石坪顶面位于 `y = 0.168 m`，丢弃 `y ≤ 0.28 m` 后首领战全坪走位 **0 px 误剪影**，同时外圈 5 根残损断柱（`y = 0.04..2.73 m`）精准遮挡柱后角色 |
| **常驻静止交互物（入画 + 遮罩高亮）** | `stele_cave_mid` `(1290, 725)`、`stele_wolf_altar` `(1650, 505)` | 绘为不透明青苔篆刻青石古碑入底图（严禁青色全息发光），由 `masks/interact_stele_cave_mid.png` / `interact_stele_wolf_altar.png` 驱动暖金矿物描边高亮，并作为竖直 `card` 遮挡体（离线预计算 `mask_bounds_px / mask_seg_bots_24`） | 延续听雨镇与青岚山道 `P0-2a` 统一规范 |
| **状态可变交互物、一次性拾取与敌群（严禁压平，保留 3D）** | `barrier_vine` 腐瘴毒棘墙 `(640, 1085)`、`shortcut_gate` 回环断龙石门 `(490, 885)`、`herb_cave_stealth` 腐骨幽花 `(835, 235)`、`chest_poxue_pendant` 破邪石匣 `(1125, 235)`、`ancient_remains` 坐化剑修遗骸 `(1310, 1165)`、巡逻/首领敌群（`wood_golem`、`rot_wolf`、`miasma_shaman`、`boss_mist_wolf_king`）、战斗预警圈与 VFX | **一律保留 3D 实时渲染，底图在对应坐标留出干净低对比石板地面** | 焚棘、开石门、采草、开匣后彻底消失/变形，保留 3D 可确保零残影 |
| **动态叠加层（`overlays`）** | `water`（南窟灵泉微波 `≤ 3 px`）、`flicker`（3 座青铜火盆炭火与两座引灵古碑微光，同步 `PointLight2D`，`0.5–2 Hz`）、`sway`（地下洞窟关闭风摆 `0 px`） | 延续 `30-tech-architecture-godot.md §7.6` | 凸显火盆炭火呼吸感，地下不出现无风草木乱晃 |

---

## 3. R1–R4 审核节点与主审机位

1. **R1 整区构图稿（本阶段交付，停机待审）**：
   - 白模五图：`assets_src/painted_bg/cangmu_cave/whitebox/`（`legacy.png`、`color.png`、`id.png` + `id_legend.json`、`depth16.png`、`edges.png`）；
   - 10 张 `2400×1400` 构图候选稿（`16:9` 左右 `44 px` 零拉伸扩边还原），经 `check_alignment.py` 校验轮廓边缘均值（`≤ 4 px`）、P98（`≤ 12 px`）、路界偏差（`≤ 6 px`）、2D 碰撞对齐及**古窟主廊道与八卦祭坛通行完整性检查**；
   - 独立在线审核页发布至 `gh-pages`：`https://god-of-ppt.github.io/chenyuan-xianxia/cangmu-cave-review.html`（严禁覆盖听雨镇或青岚山道审核页）；
   - **退出条件**：由审核人选定 1 张构图底稿并确认洞窟光影色调，方可进入 R2 6 分块（`960×840 × 6`）1:1 细化。
2. **R2 细化定稿（R1 签收后启动）**：6 分块 1:1 细化 + 多频段融合 + 地下洞窟矿物色调收敛 + 局部修补 + 两座引灵古碑入画。
3. **R3 合成静帧与全量闸门（R2 签收后启动）**：主审机位覆盖 ① 西入口火盆与毒棘墙/回环石门 `(520, 1020)`、② 北侧敛息潜行石室与巡逻木傀 `(980, 380)`、③ 南侧灵泉瘴池与中枢石阶/古碑 `(1180, 960)`、④ 东侧八卦古祭坛与雾隐狼王终局对峙 `(1880, 540)`，跑通投影数学、G2 八卦祭坛台基、石阶接地、240 帧待机锁足、AB-14 洞窟角色融合、`F9` 热切及状态切换零残影门禁。
4. **R4 动态录像、三区无缝切图与 Go 签收**：在物理存档隔离独立 Web 预览 `cangmu-cave-r4-preview/` 中实机验证从听雨镇 → 青岚山道 → 苍木古窟三区连贯遍历、焚棘、开石门、净池与雾隐狼王首领战。
