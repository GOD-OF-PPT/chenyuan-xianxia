# R3 审核记录：游戏内 1080p 合成静帧与全量自动闸门（`PR-D`）

- **所属分支**：`codex/painted-bg-tingyu-assets`（[Draft PR #57](https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/57)，基底：`codex/painted-bg-runtime` / PR #56，合并 PR #55 听雨镇 5 项 Tripo 源资产并派生运行时 `.glb`）
- **定稿底图**：`project/assets/painted_bg/tingyu_town/backdrop.png`（`2400×1400`，无损导入 `compress/mode=0, detect_3d/compress_to=0, mipmaps/generate=true`）
- **遮挡与动态数据**：`project/data/painted_bg/tingyu_town.json` + `project/assets/painted_bg/tingyu_town/masks/*.png`（32 张遮挡蒙版 + 3 张水波/灯火/树冠动态蒙版）
- **在线核验页**：https://god-of-ppt.github.io/chenyuan-xianxia/painted-bg-review.html

---

## 1. 游戏内 1080p 合成静帧清单（手绘背景合成 vs 旧版 3D 同机位）

渲染环境：Godot 4.3-stable，`1920×1080`，`Camera2D.zoom = 1.0`，`gl_compatibility`（软件 OpenGL `llvmpipe`；硬件 GPU 桌面端与 WebGL 实机表现：**未验证**）。

| 编号 | 机位与测试场景 | 手绘背景合成静帧 | 旧版 3D 对照静帧 | 观测要点 |
|---|---|---|---|---|
| R3-01 | 药庐门口主审机位 `Camera2D(1180, 700)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_01_yaolu_entrance_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_01_yaolu_entrance_legacy.png` | 顾长青、沈清禾、裴昭立于药庐门前石街并投下斜向投影；茶寮内 2 名 NPC、炼丹棚下周执事、地摊（`prop_peddler_stall`）、药渣桶（`prop_corrupt_sludge_barrel`）、丹炉与石碑同屏可见 |
| R3-02 | 药庐外院机位 `Camera2D(1360, 600)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_02_yaolu_courtyard_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_02_yaolu_courtyard_legacy.png` | 顾长青立于院内丹炉旁，同伴立于院门外；院墙 `mesh` 代理遮挡层次、角色斜向投影与局部采光探针（`±30%`）生效 |
| R3-03 | 南岸石拱桥与漕河机位 `Camera2D(1240, 860)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_03_canal_bridge_painted.png` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_03_canal_bridge_legacy.png` | 顾长青立于石拱桥面（`sample_ground_height` 高度贴合，双足无入地、无误触发剪影，桥面接收角色投影），两侧乌篷船与漕河水面同框 |
| R3-04 | 药庐门楼穿门遮挡剪影 `Camera2D(1180, 700)` | `assets_src/painted_bg/tingyu_town/qa/r3_stills/r3_04_archway_silhouette_painted.png` | — | 顾长青穿过门楼（`1149, 664`），上半身被门楼飞檐遮挡时显示青灰剪影，门洞内下半身正常可见 |

---

## 2. 自动闸门实测数据（附原始报告文件）

| 闸门项 | 标准 | 实测值 | 结果 | 原始数据文件 |
|---|---|---|---|---|
| 投影数学（3 机位 1080p） | 平均误差 ≤ `2/255`；边缘错位 ≤ `1 px` | 最大平均误差 `1.048/255`；最大边缘错位 `0.032 px` | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 轮廓对齐（`check_alignment.py --strict`） | 关键遮挡物均值 ≤ `4 px`、P98 ≤ `12 px`；可行走边界 ≤ `6 px` | 均值 `0.70 px`；P98 `4.00 px`；可行走边界偏差 `0.57 px` | 通过 | `assets_src/painted_bg/tingyu_town/qa/r2_alignment_report.json` |
| 5 检查点实玩遮挡与剪影 | 门楼前/穿门洞/院内檐下/古樟后/院墙前可见比例与剪影符合预期 | 可见比依次为 `1.000 / 0.163 / 0.458 / 0.077 / 1.000`；被挡点剪影像素 `149 / 78 / 180` | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 角色可读性（AB-14）与就地取光 | 角色躯干亮度 ≥ 地面 × `0.60`；取光调制在 `[0.70, 1.30]` | 街面 `0.883`（`116.8 / 132.2`）、院内 `0.988`（`118.7 / 120.1`）、R2 采样 `0.844`（`108.3 / 128.3`）；取光范围 `[0.70, 1.24]` | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 接地闸门 | 石拱桥行走高度同步误差与鞋底高度不退化 | 桥面误差 `0.000 m`；鞋底最低高度 `+0.006 m` | 通过 | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 桌面帧时间对比（软件 GL `llvmpipe`） | 不比基线慢超过 `+10%` | 旧版均值 `2212.20 ms`，手绘合成（含角色方向投影）均值 `1354.15 ms`，变化 **`-38.79%`**（硬件 GPU 与 Web 端：**未验证**） | 通过（软件 GL） | `assets_src/painted_bg/tingyu_town/qa/pr_d_runtime_gates.json` |
| 单区域包体增量（`.pck` 导出对比） | 单区域增量 ≤ `6 MB` | 听雨镇手绘背景+35 蒙版+JSON 单区域增量 **`5.252 MiB`（`5.507 MB`）**；另合并 PR #55 5 项 Tripo 运行时 `.glb` 增量 `0.929 MiB`（`0.974 MB`） | 通过 | `assets_src/painted_bg/tingyu_town/qa/pck_size_gate.json` |
| 5 项 Tripo 交互物预算与源包校验 | LOD0/LOD1 面数与尺寸达标；源包 0 错误 | 5 项运行时 `.glb` 全部在面数上限内（合计 `1.877 MB`）；源包 162 文件 `0` 错误 | 通过 | `assets_src/painted_bg/tingyu_town/qa/tingyu_interactables_runtime_report.json` |
| 资产清单与全套回归 | `manifest_guard.py --check`、`run_all_checks.py` | `426` 项资产 SHA-256 校验通过；`216/216` E2E 全套回归通过；输入无第三方图像 | 通过 | `assets_src/painted_bg/tingyu_town/gen/gen_log.jsonl` |

---

## 3. 审核人结论与问题闭环记录（R3 已确认推进）

- **审核人意见**：“R3 合成静帧审核通过，继续录制 R4 动态序列并生成最终 Go / No-Go 报告；所有角色都有透明化的趋向，感觉没有使用 Tripo 生成的模型。”
- **根因定位与同步修正（已在录制 R4 前合入并重出 R3 静帧）**：
  1. **单面薄壳背面剔除镂空**：`npr_wuxia_character.gdshader` 原为 `render_mode cull_back`，导致 Tripo 3.0 生成的单面斗笠、广袖与下摆背面三角形被硬件剔除透底；现改为 `render_mode cull_disabled` 并按 `FRONT_FACING` 翻转背面法线。
  2. **`alpha_mul < 0.99` 误触发筛网丢像素**：部分环境 NPC（`modulate.a = 0.96`）误触发 Bayer 棋盘丢弃出现黑点；现将筛网阈值下调至 `alpha_mul < 0.92`。
  3. **天光泛白冲淡 4K ORM 体积与边缘发虚**：收敛 `painted_light_active` 下的泛白半球补光，恢复 `mix(0.46, 1.0, v_ao)` 4K ORM 衣褶/腰封/皂靴腔体遮蔽，关闭外缘泛白 `view_rim` 改为外缘 1–2 px 工笔墨线压暗，并对深色衣袍单独做反照率明度补偿以同时满足 AB-14（躯干/地面比 `0.844–0.988 ≥ 0.60`）。
  4. **地面接收真实 3D 角色方向投影**：`painted_projection.gdshader` 改为 `ambient_light_disabled` 并在 `light()` 中仅对 3D 角色/交互器物阴影区按 `shadow_tint` 衰减（非阴影区保持 `1.0` 原色，投影数学误差维持 `1.048/255` 不变），消除角色脚底悬空感。
