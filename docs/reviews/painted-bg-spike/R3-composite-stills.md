# R3 审核记录：游戏内 1080p 合成静帧与全量自动闸门（`PR-D`）

- **所属分支**：`codex/painted-bg-tingyu-assets`（基底：`codex/painted-bg-runtime` / PR #56，合并 PR #55 听雨镇 5 项 Tripo 源资产并派生运行时 `.glb`）
- **定稿底图**：`project/assets/painted_bg/tingyu_town/backdrop.png`（`2400×1400`，无损导入 `compress/mode=0, detect_3d/compress_to=0, mipmaps/generate=true`）
- **遮挡与动态数据**：`project/data/painted_bg/tingyu_town.json` + `project/assets/painted_bg/tingyu_town/masks/*.png`（32 张遮挡蒙版 + 3 张水波/灯火/树冠动态蒙版）
- **在线核验页**：https://god-of-ppt.github.io/chenyuan-xianxia/painted-bg-review.html

---

## 1. 游戏内 1080p 合成静帧清单（手绘背景合成 vs 旧版 3D 同机位）

渲染环境：Godot 4.3-stable，`1920×1080`，`Camera2D.zoom = 1.0`，`gl_compatibility`（软件 OpenGL `llvmpipe`；硬件 GPU 桌面端与 WebGL 实机表现：**未验证**）。

| 编号 | 机位与测试场景 | 手绘背景合成静帧 | 旧版 3D 对照静帧 | 观测要点 |
|---|---|---|---|---|
| R3-01 | 药庐门口主审机位 `Camera2D(1180, 700)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_01_yaolu_entrance_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_01_yaolu_entrance_legacy.png` | 顾长青、沈清禾、裴昭立于药庐门前石街；茶寮内 2 名 NPC、炼丹棚下周执事、地摊（`prop_peddler_stall`）、药渣桶（`prop_corrupt_sludge_barrel`）、丹炉与石碑同屏可见 |
| R3-02 | 药庐外院机位 `Camera2D(1360, 600)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_02_yaolu_courtyard_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_02_yaolu_courtyard_legacy.png` | 顾长青立于院内丹炉旁，同伴立于院门外；院墙 `mesh` 代理遮挡层次与局部采光探针（`±30%`）生效 |
| R3-03 | 南岸石拱桥与漕河机位 `Camera2D(1240, 860)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_03_canal_bridge_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_03_canal_bridge_legacy.png` | 顾长青立于石拱桥面（`sample_ground_height` 高度贴合，双足无入地、无误触发剪影），两侧乌篷船与漕河水面同框 |
| R3-04 | 药庐门楼穿门遮挡剪影 `Camera2D(1180, 700)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_04_archway_silhouette_painted.png` | — | 顾长青穿过门楼（`1149, 664`），上半身被门楼飞檐遮挡时显示青灰剪影，门洞内下半身正常可见 |

---

## 2. 自动闸门实测数据（附原始报告文件）

| 闸门项 | 标准 | 实测值 | 结果 | 原始数据文件 |
|---|---|---|---|---|
| 投影数学（3 机位 1080p） | 平均误差 ≤ `2/255`；边缘错位 ≤ `1 px` | 最大平均误差 `1.048/255`；最大边缘错位 `0.032 px` | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 轮廓对齐（`check_alignment.py --strict`） | 关键遮挡物均值 ≤ `4 px`、P98 ≤ `12 px`；可行走边界 ≤ `6 px` | 均值 `0.70 px`；P98 `4.00 px`；可行走边界偏差 `0.57 px` | 通过 | `assets_src/painted_bg/tingyu_town/qa/r2_alignment_report.json` |
| 5 检查点实玩遮挡与剪影 | 门楼前/穿门洞/院内檐下/古樟后/院墙前可见比例与剪影符合预期 | 可见比依次为 `1.000 / 0.163 / 0.458 / 0.077 / 1.000`；被挡点剪影像素 `149 / 78 / 180` | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 角色可读性（AB-14）与就地取光 | 角色躯干亮度 ≥ 地面 × `0.60`；取光调制在 `[0.70, 1.30]` | 街面 `0.638`（`84.5 / 132.5`）、院内 `0.697`（`82.7 / 118.6`）、R2 采样 `0.604`；取光范围 `[0.70, 1.24]` | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 接地闸门 | 石拱桥行走高度同步误差与鞋底高度不退化 | 桥面误差 `0.000 m`；鞋底最低高度 `+0.006 m` | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 桌面帧时间对比（软件 GL `llvmpipe`） | 不比基线慢超过 `+10%` | 旧版均值 `1968.00 ms`，手绘合成均值 `1006.09 ms`，变化 **`-48.88%`**（硬件 GPU 与 Web 端：**未验证**） | 通过（软件 GL） | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 单区域包体增量（`.pck` 导出对比） | 单区域增量 ≤ `6 MB` | 听雨镇手绘背景+35 蒙版+JSON 单区域增量 **`5.252 MiB`（`5.507 MB`）**；另合并 PR #55 5 项 Tripo 运行时 `.glb` 增量 `0.929 MiB`（`0.974 MB`） | 通过 | `assets_src/painted_bg/tingyu_town/qa/pck_size_gate.json` |
| 5 项 Tripo 交互物预算与源包校验 | LOD0/LOD1 面数与尺寸达标；源包 0 错误 | 5 项运行时 `.glb` 全部在面数上限内（合计 `1.877 MB`）；源包 162 文件 `0` 错误 | 通过 | `assets_src/painted_bg/tingyu_town/qa/tingyu_interactables_runtime_report.json` |
| 资产清单与全套回归 | `manifest_guard.py --check`、`run_all_checks.py` | `426` 项资产 SHA-256 校验通过；全套回归通过；输入无第三方图像 | 通过 | `assets_src/painted_bg/tingyu_town/gen/gen_log.jsonl` |

---

## 3. 审核人打分表（R3 待填）

| 问题 | 分数 1–5 |
|---|---|
| 第一眼，这像一款正经上架的游戏吗？ | 待审核人填写 |
| 和标题画面是同一种风格吗？ | 待审核人填写 |
| 有没有一眼看出来“假”或“崩”的地方？（有就圈出来） | 待审核人填写 |
| 能看清哪里能走、哪里是墙吗？ | 待审核人填写 |
| 角色是否清楚，是否像站在场景里？（R3、R4） | 待审核人填写 |
| 和《永恒之柱》《极乐迪斯科》这类游戏相比，档次差距大吗？（只做人工对比，不入库） | 待审核人填写 |

- **审核结论**：待审核人确认（通过后进入 R4 动态序列录制与最终 Go / No-Go 评估）
