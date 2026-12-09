# 《尘缘问道》手绘背景加 3D 角色推广实施规格 · 第二区：`qinglan_pass`（风雨青岚山道 & 破庙庭院）

- **前置基线**：`main @ 6c77505f`（听雨镇 `tingyu_town` 单区验证已完成 `R0–R4` 全节点审核并于 `2026-12-08` 获 **`Go`** 裁决；全章 `R0` 宋明青绿工笔风格基准已锁定为 `assets_src/painted_bg/style_refs/r0_selected_style_target.png` + `assets_src/painted_bg/style_refs/title_qianli_jiangshan.png`，本区跳过 `R0`，直接按 **`R1 → R2 → R3 → R4`** 逐级停机待审）。
- **关联主规格**：[`painted-bg-spike.md`](painted-bg-spike.md)、[`../design/30-tech-architecture-godot.md`](../design/30-tech-architecture-godot.md) 第 7 节、[`../design/31-content-pipeline.md`](../design/31-content-pipeline.md) 第 7 节、[`../design/20-art-bible.md`](../design/20-art-bible.md) `AB-15`。
- **范围与预算硬约束（`AGENTS.md`）**：
  - 仅作用于 `qinglan_pass`（`ZONE_BOUNDS = Rect2(0, 0, 2400, 1400)`），不新增任何玩法系统、货币或常驻 UI 入口（保持 13/8 系统预算不变）；
  - 单区域运行时手绘资产增量（`project/assets/painted_bg/qinglan_pass/` + `project/data/painted_bg/qinglan_pass.json`）**`≤ 6.0 MB`**；双模式 `F9` 共存期 Web `.pck + .wasm < 85 + 6 × 2 = 97 MiB`；
  - 全部输入仅限项目自有资产，零第三方游戏截图输入；所有生成记录全量写入 `assets_src/painted_bg/qinglan_pass/gen/gen_log.jsonl`。

---

## 1. 地形高差与 `G3` 投影契约（本区核心技术验证项）

与地表平坦的听雨镇（起伏 `±0.055 m`）不同，`qinglan_pass` 首次在实景中引入深谷悬崖与跨壑栈桥高差：

1. **三段青石山道与观景支路（`y ≈ 0.00 m` ± `0.055 m`）**：
   - 西段上山青石道 `(40, 980) → (905, 820)`，经西悬木栈桥 `PassPlankBridgeWest` `(992, 790, y=+0.02 m)` 跨过西山涧；
   - 中段山腰青石道 `(1080, 760) → (1315, 680)` 与东南临渊观景支路 `(1315, 740) → (1385, 905)`，经东悬木栈桥 `PassPlankBridgeEast` `(1402, 652, y=+0.02 m)` 跨过东山涧；
   - 东段破庙前坪与古窟出口道 `(1490, 624) → (2220, 635)`。
2. **东南云海断崖深渊与三叠飞瀑（`h = -5.8 m`）**：
   - `_terrain_chasm_rect_2d = Rect2(1320, 965, 1080, 440)` 沿崖边向东南急坠至 **`y = -5.8 m`**；
   - 深涧水面 `PassRavineWater3D` 位于 `y = -3.2 m`；三叠飞瀑 `QinglanRavineWaterfall3D` 自 `(1425, 962, y=-0.05 m)` 垂直飞泻 `3.25 m` 汇入深潭；
   - 隔渊孤峰 `PassVistaSwordPeak` 矗立于 `(1785, 1145, y=-2.4 m)`，峰顶远景古修秘匣 `PassDistantPeakChest3D` 位于 `(1776, 1088, y=+0.35 m)`（物理不可步行到达，呼应金丹御剑伏笔）。
3. **`G3` 地面基线换算落实**：
   - 所有卡片代理（`card`）与高差地形锚点严格遵循 `30-tech-architecture-godot.md §7.1` 公式：`y_ground_map = y_painted_px + h * COS_PITCH / METERS_PER_PX`（约 `y_painted_px + 50.79 * h` px/m），即等效 `pos_2d_to_3d(Vector2(x, y_ground_map), h)`；
   - `extract_occluders.py` 与运行时 `PaintedBackdrop3D` 在本区 R2/R3 接入阶段验证 `PassPlankBridgeWest/East` 桥面可行走高度同步（误差 `≤ 0.01 m`）、深壑水面投影零拉扯以及破庙正殿基座 `G2` 可走台阶/门槛零误剪影。

---

## 2. 场景物体分层、深度代理与交互边界

| 类别 | 对应节点 / 实体 | 手绘模式处理策略 | 依据与说明 |
|---|---|---|---|
| **地面代理（`ground`）** | `TerrainBluestoneChunk_*`、`PassRavineWater3D` | 复用地形与深壑网格挂载投影着色材质 | 保留 `-5.8 m` 深壑三维地形起伏与 `sample_ground_height` |
| **树木与翠竹海（`tree` / `bamboo` · `H1`）** | `PassBeastCamphorTree3D` `(520, 430)` + `PassBambooSea_0..11`（共 13 处植被） | **统一 `"proxy": "card"` 纯净手绘遮罩卡片**（停用 `foliage_ink_card` 碎叶贴图），中心线接地基线 | 延续 `H1` 铁律，彻底消除竹海与古樟后方角色剪影碎洞 |
| **实心建筑、悬木栈桥、山石与院墙（`mesh`）** | `RuinedMountainTemple3D` `(1890, 475)`、`PassPlankBridgeWest/East`、`PassLoSCliffRock1/2`、`PassChasmCliff1/2`、`PassVistaSwordPeak`、破庙矮院墙 `qinglan_pass_wall_0`、`PassTempleSwordMound3D`、`PassTrailLanternWest/East`、`QinglanRavineWaterfall3D` | **统一 `"proxy": "mesh"`**；破庙残殿启用 `G2` 低矮踏步/台基片元丢弃（`min_world_y = 0.92 m`，对齐 Tripo #24 `arch_qinglan_ruined_temple` 顶阶平台高度 `0.912 m`）；实心岩壁/院墙/栈桥设 `use_mask = false` 防孔洞 | 保留 `PassLoSCliffRock1/2` 魔兽式卡视野（LoS Pulling）立体掩体与破庙飞檐深度遮挡 |
| **常驻静止交互物（入画 + 遮罩高亮）** | `stele_temple_courtyard`（破庙前庭引灵石碑 `(1655, 605)`） | 绘为不透明青苔篆刻青石古碑入底图（严禁青色全息发光），由 `masks/interact_stele_temple_courtyard.png` 承担悬停/靠近/`Alt` 矿物描边高亮 | 延续听雨镇 `P0-2a` 规范 |
| **活体交互、一次性采集物与敌群（保留 3D）** | `injured_beast` 受瘴幼兽 `(560, 495)`、`herb_pass_1` 雷击木赤阳火芝 `(880, 470)`、`enc_pass_pack_1/2` 腐爪妖狼与瘴林毒巫、战斗预警圈/特效、天气雨雾粒子 | **一律保留 3D 实时渲染，严禁压平进底图**；底图在对应坐标留出干净低对比地面 | `herb_pass_1` 采摘后消失，受瘴幼兽契宠后消失，保留 3D 可确保状态切换零残影 |
| **动态叠加层（`overlays`）** | `water`（深涧水潭与飞瀑反光，位移 `≤ 3 px`）、`flicker`（桥头风灯/破庙暖灯与 4 盏 `PointLight2D` 同步，`0.5–2 Hz`）、`sway`（高处竹梢与古樟树冠，位移 `≤ 2 px`，不覆路面） | 延续 `30-tech-architecture-godot.md §7.6` | 让山道飞瀑、风灯与竹海“活”起来，同时保持路面与战斗预警清晰 |

---

## 3. R1–R4 审核节点与主审机位

1. **R1 整区构图稿（本阶段交付，停机待审）**：
   - 白模渲染：`assets_src/painted_bg/qinglan_pass/whitebox/` 五图（`legacy.png`、`color.png`、`id.png` + `id_legend.json`、`depth16.png`、`edges.png`）；
   - 10 张 `2400×1400` 构图候选稿（`16:9` 左右 `54 px` 零拉伸扩边还原），使用 `check_alignment.py` 评估轮廓边缘均值（`≤ 4 px`）、P98（`≤ 12 px`）、路界偏差（`≤ 6 px`）、2D 碰撞对齐及**东西两座悬木栈桥通行完整性检查**；
   - 独立在线审核页发布至 `gh-pages`：`https://god-of-ppt.github.io/chenyuan-xianxia/qinglan-pass-review.html`（不覆盖听雨镇的 `painted-bg-review.html`）；
   - **退出条件**：由审核人选定 1 张构图底稿并锁定 `sun_dir`（默认与全章一致 `[0.4557, -0.7547, 0.4719]`，阴影投向右下），方可进入 R2 6 分块（`960×840 × 6`）1:1 细化。
2. **R2 细化定稿（R1 签收后启动）**：6 分块 1:1 细化 + 多频段融合 + 宋明矿物 LUT（`sat_scale = 0.88`）+ 局部修补 + 破庙引灵石碑与远景石匣入画。
3. **R3 合成静帧与全量闸门（R2 签收后启动）**：主审机位覆盖 ① 西段竹海与古樟救幼兽 `(560, 560)`、② 西栈桥与 LoS 掩体巨石战区 `(980, 780)`、③ 东栈桥、三叠飞瀑与临渊观景台 `(1420, 760)`、④ 破庙前庭、引灵古碑与残殿飞檐 `(1820, 560)`，跑通投影数学、G1/H1 环形扫描、G2 破庙台阶、AB-14 角色进画融合、跨双栈桥接地与 240 帧待机锁足稳定门禁。
4. **R4 动态试玩与 Go 签收**：在物理存档隔离 Web 预览中实机验证走桥、卡巨石视野打怪（验证预警圈可读）、救幼兽、进破庙与 `F9` 双模式切换。
