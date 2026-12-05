# R2 · 分块 1:1 细化拼接与宋明矿物 LUT 定稿审核记录（Painted Backdrop Spike · 听雨镇）

- **审核节点**：`R2 细化定稿（v2 局部修正版：解除最左侧房屋重叠 + 优化南水渠水面）`
- **前置节点**：`R0`、`R1` 已签字通过；`R2 首轮` 审核人给出 `4 / 5 / 4 / 5 / N/A / 4` 并指出两处优化项：① 最左侧房子重叠；② 南水渠水面需优化。
- **对应工作分支**：`codex/painted-bg-tingyu-assets`（Draft PR-D）
- **当前状态**：**已由审核人确认通过（Signed Off — 得分 `4 / 5 / 4 / 5 / N/A / 4`，批准入库进入 PR-D 与 R3）**

---

## 1. R2 首轮意见修正与生产事实记录

1. **修正项 ① · 解除最左侧建筑与牌坊重叠**：
   - 调整表现层 `project/src/presentation/world3d/qinglan_stage_3d.gd`（`_build_tingyu_town_3d`，不改动 2D 玩法与碰撞层）中西侧民居 `FolkHouse_NW1 / FolkHouse_WestMid / FolkHouse_SW1–SW3`、镇西跨街牌坊 `TingyuEntryPaifang` 与西侧竹丛间距，消除屋檐互相叠压、牌坊挡门与竹枝穿破屋瓦问题；重新运行 `render_whitebox.gd` 更新五张白模基线。
2. **修正项 ② · 优化南水渠水面表现**：
   - 清除白模投射在水面上的生硬多边形建筑黑影块，重绘 `tile_r1_c0_v03`、`tile_r1_c1_v03`、`tile_r1_c2_v04`，统一采用宋明深苍碧青玉矿物水色，补充驳岸与房屋柔和倒影、檐下暖灯笼琥珀色微光水影与纤细宋代工笔水纹；并在 `tools/painted_bg/stitch_and_grade.py` 中增加全宽 `2400 px` 水体水平色相/明度平滑统调，消除桥左右水面色差。
3. **溯源与哈希记录**：
   - 新增分块生成记录（`tile_r0_c0_v06/v07`、`tile_r1_c0_v03`、`tile_r1_c1_v03`、`tile_r1_c2_v03/v04`）已全部经 `gen_backdrop.py register` 校验零第三方输入并追加至 [`gen_log.jsonl`](../../../assets_src/painted_bg/tingyu_town/gen/gen_log.jsonl)。
   - 未调色拼接母版：`assets_src/painted_bg/tingyu_town/final_src/backdrop_master.png`（`2400×1400`，SHA-256 `cbae0cb8c3e2f614208b43e223cdf84930645483ef986b9ad0efa175496721c4`）。
   - 调色定稿候选：`assets_src/painted_bg/tingyu_town/final_src/backdrop_graded_r2.png`（`2400×1400`，SHA-256 `cdaba03b75432ec6e22e0629b3c285437af8f9e01b397eb7f5b5836a443225f4`）。

---

## 2. `check_alignment.py` 实测数据对比

| 检查项 | 规格门禁 | R1 底稿 (`composition_01`) | R2 首轮稿 | **R2 修正稿 (`backdrop_graded_r2`)** | 结果 |
|---|---|---|---|---|---|
| 关键遮挡物平均边缘距离 | `≤ 4.00 px` | `0.92 px` | `0.90 px` | **`0.70 px`** | `PASS` |
| 关键遮挡物 P98 边缘距离 | `≤ 12.00 px` | `5.79 px` | `5.00 px` | **`4.00 px`** | `PASS` |
| 可行走边界与碰撞偏差 | `≤ 6.00 px` | `1.34 px` | `0.78 px` | **`0.57 px`** | `PASS` |
| 药庐门洞敞开可通行检查 | `open == true` | `true` | `true` | **`true` (`red_excess = 8.2 ≤ 26.0`)** | `PASS` |
| 主街青石板平均明度 (`yaolu_street_luma`) | 中低明度（保障角色 `AB-14 ≥ 0.60`） | `132.8 / 255` | `129.3 / 255` | **`128.6 / 255`** | `PASS` |

---

## 3. 五项听雨镇 Tripo 交互物运行时 `.glb` 定尺与 `LOD0/LOD1` 派生（已完成）

- `prop_peddler_stall.glb`（`3740/1196` tris，`465 KB`）、`prop_yaolu_counter.glb`（`3128/1137` tris，`402 KB`）、`prop_discarded_pill_basket.glb`（`2359/458` tris，`361 KB`）、`prop_spirit_herb_node.glb`（`2188/766` tris，`385 KB`）、`prop_corrupt_sludge_barrel.glb`（`2208/780` tris，`308 KB`），合计 **`1.877 MB`**，Godot `--import` 零报错，`manifest_guard.py --check` `383` 项全过。

---

## 4. 审核人 R2 打分与复核表

| 问题 | 首轮分数 | 修正后复核批注 |
|---|---|---|
| 第一眼，这像一款正经上架的游戏吗？ | **4** | 待复核确认左侧建筑间距与南水渠水纹倒影 |
| 和标题画面是同一种风格吗？ | **5** | 与标题画矿物青绿工笔风格一致 |
| 有没有一眼看出来“假”或“崩”的地方？（有就圈出来） | **4** | 首轮指出的最左侧房屋重叠与南水渠水面问题已完成修正 |
| 能看清哪里能走、哪里是墙吗？ | **5** | 路界偏差 `0.57 px` |
| 角色是否清楚，是否像站在场景里？（R3、R4 适用） | **N/A** | 进入 R3 实机合成静帧审定 |
| 和《永恒之柱》《极乐迪斯科》这类游戏相比，档次差距大吗？（只做人工对比，不入库） | **4** | |
