# R3 审核记录：R3.1 角色进画修复 + R3.2 底图局部补画 + 6 机位 1080p 合成静帧复审（`PR-D`）

- **所属分支**：`codex/painted-bg-tingyu-assets`（[Draft PR #57](https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/57)，基底：`codex/painted-bg-runtime` / [Draft PR #56](https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/56)）
- **前置状态**：`R0`（候选 04）、`R1`（`composition_01` + `sun_dir = [0.4557, -0.7547, 0.4719]`）、`R2`（`4 / 5 / 4 / 5 / N/A / 4`）已签收通过；`R3 首轮` 参考分 `3 / 3 / 2 / 5 / 2 / 3`（前 4 项均值 `3.25 < 4.0`，未签收）。本轮按第 9 节审查方案完成 **R3.1（纯代码，零额度）+ R3.2（局部补画，不动对齐）+ 6 机位与 2× 放大重拍**，提交复审打分。
- **定稿底图**：`project/assets/painted_bg/tingyu_town/backdrop.png`（`2400×1400`，无损导入 `compress/mode=0, detect_3d/compress_to=0, mipmaps/generate=true`）
- **遮挡、交互高亮与动态数据**：`project/data/painted_bg/tingyu_town.json` + `project/assets/painted_bg/tingyu_town/masks/*.png`（36 张建筑/树木/高耸器物遮挡蒙版 + 7 张静止交互物高亮蒙版 + `interact_id_lut.png` + 3 张水波/灯火/树冠动态蒙版）
- **在线核验页**：https://god-of-ppt.github.io/chenyuan-xianxia/painted-bg-review.html

---

## 1. 第 9 节审查问题逐项闭环清单

| 优先级与编号 | 审查问题 | 本轮修复实现 | 验证指标 / 文件 |
|---|---|---|---|
| **P0-1.1** | 角色无描边，外轮廓融不进工笔底图 | `npr_wuxia_outline.gdshader` 在绘制模式下输出屏幕宽度约 `1.35 px` 的反向外壳深灰褐墨线（`#2C2623`，`alpha ≈ 0.82`，非纯黑） | 三名主角外轮廓墨线像素 `208–262 px`，覆盖率 `89.3%–97.7%` |
| **P0-1.2 & P0-1.3** | 角色 PBR 过渡与高饱和度脱离宋明矿物底图；深浅色角色未闭区间受控 | `npr_wuxia_character.gdshader` 改为 2–3 阶工笔色带（暗部向 `painted_shadow_tint` 青灰偏移，抑制面部暖橙过曝），输出端执行同参 `apply_song_ming_lut(warmth=1.0, sat_scale=0.88)` 并对齐周边底图饱和度 | 街面与院内躯干/地面明度比 `0.660–0.847 ∈ [0.60, 0.85]`；饱和度相对偏差 `3.3%–8.3% ≤ 20%` |
| **P0-1.4** | 兼容渲染器地面阴影接收极淡，角色像贴纸悬空 | `painted_projection.gdshader` 恢复纯 `unshaded`（帧时间同步提升 `-40.18%`），角色挂载沿世界 `sun_dir` 拉长的椭圆暗影贴花（`actor_directional_shadow_mul.gdshader`）+ 脚底接触圆斑 | 脚底接触暗影压暗 `34.3–46.4 / 255`，方向投影压暗 `9.7–20.8 / 255`（均 `≥ 8/255`） |
| **P0-2a** | 静止 3D 交互物（含半透明青光石碑、丹炉与 PR #55 5 项 `.glb`）与手绘底图画风撕裂 | PR #55 5 项 `.glb` 移出 `project/assets/` 仅留存 `assets_src/` 作重画参考；7 项静止交互物全部按工笔画法局部重画入 `backdrop.png`（引灵石碑改为不透明青苔篆刻石碑，零青色全息光；同步关闭绘制模式下 2D 青色八卦圈）；悬停/靠近/`Alt` 经 `interact_lut_tex` 渲染温润矿物描边泛光 | 见 `R3-01 / R3-02 / R3-05 / R3-06` 与 `r3_closeup_02`、`r3_closeup_04` |
| **P1-1** | 6 栋民居同模复制、白天家家亮橘灯 | 重建 6 栋错落江南民居白模并局部补画（二层楼阁、马头墙、歇山大宅、苇棚窄屋、柴房等），加画晾衣竿、竹篱、水缸、柴垛、晒匾、盆栽；民居白天零点灯（仅药庐与茶寮保留暖灯） | 见 `R3-01 / R3-03 / R3-06` |
| **P1-2 & P1-3** | 外圈约 35–40% 空草地；雨后青石街过干、缺远景雾 | 东北与东侧补画菜畦、稻田田埂、竹篱小径、路边土地庙 `(1980, 315)`、青岚山口木路牌 `(2165, 475)`、石敢当与边界雨雾；`stitch_and_grade.py --wet-street-and-mist` 叠加湿石板屋檐/灯影微反光 | 见 `R3-05 / R3-06` 与全镇 `2400×1400` 底图 |
| **P1-4 & P2** | 石拱桥画成平石板；左边缘叠半截牌坊 | 保持南北向桥宽与高度图不变（误差 `0.000 m`），补画拱券侧面与水面拱洞倒影；移除西端贴边半截牌坊并清理街沿 | 见 `R3-03` 与 `r3_closeup_03` |

---

## 2. 游戏内 1080p 合成静帧清单（6 组同机位对比 + 4 张 2× 局部放大）

渲染环境：Godot 4.3-stable，`1920×1080`，`Camera2D.zoom = 1.0`，`gl_compatibility`（软件 OpenGL `llvmpipe`；**硬件 GPU 桌面端与浏览器 WebGL 实机表现：未验证**）。

| 编号 | 机位与测试场景 | 手绘背景合成静帧 | 旧版 3D 对照静帧 | 观测要点 |
|---|---|---|---|---|
| **R3-01** | 药庐门口主审机位 `Camera2D(1180, 700)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_01_yaolu_entrance_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_01_yaolu_entrance_legacy.png` | 三名主角与街面 NPC 墨线描边、色带、宋明 LUT 与斜向投影；西侧与南岸差异化民居（无白天亮灯）、工笔散修地摊、湿石板微反光 |
| **R3-02** | 药庐外院机位 `Camera2D(1360, 600)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_02_yaolu_courtyard_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_02_yaolu_courtyard_legacy.png` | 院内工笔三足青铜丹炉（炉口炭火暖光）、药肆木柜、弃置废丹药篓全部入画，与 3D 角色同框无材质割裂 |
| **R3-03** | 南岸石拱桥与漕河机位 `Camera2D(1240, 860)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_03_canal_bridge_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_03_canal_bridge_legacy.png` | 南北向石拱桥拱券与水面半圆桥洞倒影清晰可见，角色跨桥鞋底贴合（`0.000 m`），两岸三栋差异化民居生活陈设 |
| **R3-04** | 药庐门楼穿门遮挡剪影 `Camera2D(1180, 700)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_04_archway_silhouette_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_04_archway_silhouette_legacy.png` | 顾长青穿过门楼门洞（`1149, 664`），被飞檐遮挡部位实时叠加双视口半透明青灰剪影 |
| **R3-05** | 东北出口、土地庙与古碑 `Camera2D(1440, 540)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_05_north_exit_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_05_north_exit_legacy.png` | 东北菜畦、稻田田埂、竹篱小径、土地庙、指路木路牌、远山雨雾，以及不透明青苔篆刻引灵古碑（无青色全息光） |
| **R3-06** | 东侧田埂、东南民居与暗巷 `Camera2D(1440, 820)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_06_east_fields_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_06_east_fields_legacy.png` | 东侧菜畦田埂、石敢当、歇山顶东南民居（白天熄灯）、青木灵叶丛与暗巷倾倒药渣木桶 |

- **2× 局部放大核验图**：
  - `r3_closeup_01_party_trio_2x.png`：三名主角与街面 NPC 的 1.35px 深灰褐墨线、3 阶色带、LUT 饱和度匹配与斜向椭圆阴影
  - `r3_closeup_02_interactables_highlight_2x.png`：院内丹炉（悬停高亮）、药肆木柜（靠近高亮）与弃置药篓（`Alt` 高亮）的 `interact_lut_tex` 矿物描边泛光
  - `r3_closeup_03_arch_bridge_2x.png`：石拱桥拱券、桥洞阴影、水面拱影与跨桥角色接地放大
  - `r3_closeup_04_opaque_stele_2x.png`：不透明青苔篆刻引灵古碑与角色并排放大（零青光全息/零 2D 青色八卦盘）

---

## 3. 自动闸门实测数据（附原始报告文件）

| 闸门项 | 标准 | 实测值 | 结果 | 原始数据文件 |
|---|---|---|---|---|
| 投影数学（3 机位 1080p） | 平均误差 ≤ `2/255`；边缘错位 ≤ `1 px` | 最大平均误差 **`0.791 / 255`**；最大边缘错位 **`0.038 px`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 轮廓对齐（`check_alignment.py --strict`） | 关键遮挡物均值 ≤ `4 px`、P98 ≤ `12 px`；可行走边界 ≤ `6 px` | 均值 **`0.86 px`**；P98 **`5.00 px`**；可行走边界偏差 **`0.68 px`**；门洞敞开 `true` | 通过 | `assets_src/painted_bg/tingyu_town/qa/r3_alignment_report.json` |
| 5 检查点实玩遮挡与剪影 | 门楼前/穿门洞/院内檐下/古樟后/院墙前可见比例与剪影符合预期 | 可见比依次为 **`1.000 / 0.163 / 0.458 / 0.077 / 1.000`**；被挡点剪影像素 `149 / 78 / 180` | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| R3.1 角色亮度闭区间（AB-14） | 三名主角与院内满足 **`0.60 ≤ 躯干/地面 ≤ 0.85`** | 顾长青街面 **`0.757`**、院内 **`0.660`**；裴昭 **`0.830`**；沈清禾 **`0.847`**；取光范围 `[0.70, 1.30]` | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| R3.1 角色饱和度匹配 | 与周边底图同类色相对偏差 **`≤ ±20%`** | 顾长青 **`6.3%`**（院内 **`8.3%`**）、裴昭 **`3.3%`**、沈清禾 **`4.4%`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| R3.1 墨线与双层暗影可见 | 外轮廓墨线存在；接触影与方向投影压暗 **`≥ 8/255`** | 墨线覆盖率 **`89.3%–97.7%`**；接触影 **`34.3–46.4 / 255`**；方向投影 **`9.7–20.8 / 255`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 接地闸门 | 石拱桥行走高度同步误差与鞋底高度不退化 | 桥面误差 **`0.000 m`**；鞋底最低高度 **`+0.006 m`** | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 桌面帧时间对比（软件 GL `llvmpipe`） | 不比基线慢超过 `+10%` | 旧版均值 `2469.40 ms`，手绘合成均值 `1477.21 ms`，变化 **`-40.18%`**（硬件 GPU 与 Web 端：**未验证**） | 通过（软件 GL） | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 单区域包体增量（`.pck` 导出对比） | 单区域增量 ≤ `6 MB` | 听雨镇手绘背景 + 蒙版 + JSON 单区域增量 **`5.538 MiB`（`5.807 MB`）**（PR #55 5 项运行时 `.glb` 已按 P0-2a 移除） | 通过 | `assets_src/painted_bg/tingyu_town/qa/pck_size_gate.json` |
| 资产清单与溯源合规 | `manifest_guard.py --check`、零第三方图像输入 | `430` 项资产 SHA-256 校验通过；R3.2 补画全部记录于 `gen_log.jsonl`，`third_party_inputs_used = false` | 通过 | `assets_src/painted_bg/tingyu_town/gen/gen_log.jsonl` |

---

## 4. 审核人 R3 复审打分表（待审核人填写签收）

| 问题 | 首轮参考分 | 本轮复审分数 (1–5) | 批注 |
|---|---|---|---|
| 1. 第一眼，这像一款正经上架的游戏吗？ | 3 | 待填 | |
| 2. 和标题画面是同一种风格吗？ | 3 | 待填 | |
| 3. 有没有一眼看出来“假”或“崩”的地方？（有就圈出来） | 2 | 待填 | |
| 4. 能看清哪里能走、哪里是墙吗？ | 5 | 待填 | |
| 5. 角色是否清楚，是否像站在场景里？（R3、R4 适用） | 2 | 待填 | |
| 6. 和《永恒之柱》《极乐迪斯科》这类游戏相比，档次差距大吗？（只做人工对比，不入库） | 3 | 待填 | |
