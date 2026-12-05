# R0 · 风格目标审核记录（Painted Backdrop Spike · 听雨镇药庐门口）

- **审核节点**：`R0 风格目标` + `PR-A 设计文档评审`
- **基线提交**：`codex/3d-anim-state-and-timing` @ `2613cc52`（PR #52）
- **当前分支**：`codex/painted-bg-docs`（Draft PR-A，未修改任何正式运行时代码或配表）
- **主审机位**：听雨镇（`tingyu_town`）药庐门口，`Camera2D` 中心 `(1180, 700)`，`zoom = 1.0`，视口 `1920×1080`
- **当前状态**：**待审核人评审（Awaiting Reviewer Decision）**

---

## 1. 交付范围与合规自查（事实记录）

1. **文档更新（PR-A 范围）**：
   - [`docs/plans/painted-bg-spike.md`](../../plans/painted-bg-spike.md)：实施规格入库；
   - [`docs/design/20-art-bible.md`](../../design/20-art-bible.md)：新增第 `5.4` 节与决策记录 `AB-15`（可读性五法则、自有参考图约束、R0–R4 人工审核节点）；
   - [`docs/design/31-content-pipeline.md`](../../design/31-content-pipeline.md)：新增第 `7` 节与决策记录 `CP-03`（`tools/painted_bg/` 六件套离线管线与 `≤ 6 MB` 包体增量预算）；
   - [`docs/design/30-tech-architecture-godot.md`](../../design/30-tech-architecture-godot.md)：新增第 `7` 节“绘制背景合成契约”与决策记录 `TA-10`（投影着色、两类深度代理、被遮挡剪影、光照与就地取光、动态叠加、调试态 `KEY_F9` 对比开关及八项自动闸门）；
   - [`docs/design/40-vertical-slice-plan.md`](../../design/40-vertical-slice-plan.md)：新增单区验证里程碑与决策记录 `VS-03`。
2. **输入合规核验**：
   - 仅使用两张项目自有图像作为生成输入：① 药庐门口白模渲染图 `yaolu_gate_whitebox_1080p.png`（已隐藏全部角色、NPC、灵宠及丹炉/灵碑交互物，原位露出干净地面）；② 项目标题画 `assets_src/painted_bg/style_refs/title_qianli_jiangshan.png`（复制自 `project/assets/cg/title_qianli_jiangshan.png`）。
   - **未使用任何第三方游戏截图或外部未登记图片作为生成输入**。
   - 生成日志与 SHA-256 已记录于 [`r0_gen_log.jsonl`](../../../assets_src/painted_bg/tingyu_town/r0_candidates/r0_gen_log.jsonl)，提示词版本已记录于 [`prompts_r0_v0.2.md`](../../../assets_src/painted_bg/tingyu_town/r0_candidates/prompts_r0_v0.2.md)。

---

## 2. R0 五张风格方向候选清单与客观问题记录

> 说明：单次整屏 `16:9` 模型直出原生分辨率为 `1376×768`，为便于与 `1920×1080` 旧版/白模逐像素滑块比对已统一重采样至 `1920×1080`（因此在 1:1 放大查看时存在约 `1.4×` 放大软化；正式 R2 阶段将按 `~900×800` 地图像素分块直出以保持 `≥ 1:1` 原生细节密度）。以下逐项列出各候选的客观特征与观察到的瑕疵，供审核人选型与圈改：

| 候选编号 | 文件路径 | 风格强弱定位 | 观察到的事实特征与已知问题清单 |
|---|---|---|---|
| **候选 01** | [`r0_style_01_gongbi_linework.png`](../../../assets_src/painted_bg/tingyu_town/r0_candidates/r0_style_01_gongbi_linework.png) | **偏工笔界画线描**（铁线描建筑细部 + 淡彩宣纸底） | ① 建筑屋瓦、檐口、木格门窗、院墙压顶与石桥栏杆线描清晰，门楼门洞保持敞开通行；② 未增删树木或建筑；③ **已知问题**：主街路面为低对比宣纸留白渐变，青石板缝与主街南北路缘石边界较弱，需在 R1/R2 加强路缘可读性 |
| **候选 02** | [`r0_style_02_qinglv_slate.png`](../../../assets_src/painted_bg/tingyu_town/r0_candidates/r0_style_02_qinglv_slate.png) | **偏青绿矿物设色 · 青石路缘版**（千里江山石青/石绿/赭石 + 明确石板街界） | ① 屋面黛蓝石青、树冠石绿、粉墙毛石勒脚与青石板主街路缘边界明确，可行走街道与草坡分界清晰；② **已知问题（穿帮项）**：药庐木构门楼（`YaoluTimberGatehouse`）原本敞开的门洞被画上了闭合木门扇，正式 R1/R2 提示词与对齐门禁须强制保持门洞敞开可通行 |
| **候选 03** | [`r0_style_03_qinglv_xuan.png`](../../../assets_src/painted_bg/tingyu_town/r0_candidates/r0_style_03_qinglv_xuan.png) | **偏青绿矿物设色 · 宣纸留白街面版**（石青石绿重彩建筑植被 + 宣纸色街面） | ① 药庐内院与茶寮台基保留青石板分缝，门楼门洞保持敞开，整体色调接近 `title_qianli_jiangshan.png` 泛黄绢本底色；② **已知问题**：院外主街与南侧草坡之间缺少硬质路缘石分界，右侧边缘草坡轮廓较白模略有外扩 |
| **候选 04** | [`r0_style_04_jiangnan_rainwash.png`](../../../assets_src/painted_bg/tingyu_town/r0_candidates/r0_style_04_jiangnan_rainwash.png) | **工笔青绿润墨 · 江南雨后墙苔版**（粉墙水渍苔痕 + 雨雾暖灯） | ① 粉墙根部水渍青苔、潮湿石板局部反光与灯笼暖光明显，门楼门洞敞开；② **已知问题**：画面静态烘焙了斜向雨丝与左上角暖黄光晕（正式 R1/R2 静态底图须禁止画入雨丝，交由现有 `CPUParticles3D` 动态雨粒子渲染，避免镜头移动时静态雨丝穿帮） |
| **候选 05** | [`r0_style_05_xieyi_inkwash.png`](../../../assets_src/painted_bg/tingyu_town/r0_candidates/r0_style_05_xieyi_inkwash.png) | **偏写意水墨淡赭**（墨韵皴擦屋面树石 + 大面积低对比留白） | ① 水墨笔触感强，门楼门洞敞开，建筑与树木位置无增删；② **已知问题**：与标题画《千里江山》青绿矿物重彩相比石青/石绿饱和度偏低，且主街路缘为水墨晕染软边界而非明确石阶路缘 |

### 对照基准图与溯源校验值（SHA-256）

| 角色 | 文件路径 | 分辨率 | SHA-256 |
|---|---|---|---|
| 旧版 3D 对照图（去角色/交互物） | `assets_src/painted_bg/tingyu_town/r0_candidates/yaolu_gate_legacy_1080p.png` | `1920×1080` | `55f4427abbb79d5958a1c6cb4249d2dc407e9400cc45764c8bd4e4a52e9c4084` |
| 药庐门口白模输入图 | `assets_src/painted_bg/tingyu_town/r0_candidates/yaolu_gate_whitebox_1080p.png` | `1920×1080` | `ef2349e37451dbdc0c3643ed0120762f911bca80d45ce21fc9d8eb0bdfca073f` |
| 自有风格参考图（标题画） | `assets_src/painted_bg/style_refs/title_qianli_jiangshan.png` | `2752×1536` | `58b963edbb7c23316cd0ed34cd432dd3229f44052a862fa282fbff15c594efd2` |
| 候选 01（工笔界画线描） | `assets_src/painted_bg/tingyu_town/r0_candidates/r0_style_01_gongbi_linework.png` | `1920×1080` | `f3e6e3d44c719152bad5d141c5c534faa366ea1a3274832a4b3c48a96adb71be` |
| 候选 02（青绿设色·青石路缘） | `assets_src/painted_bg/tingyu_town/r0_candidates/r0_style_02_qinglv_slate.png` | `1920×1080` | `4531fd59b52b04a3af46b328452c3eb1a28a2e02071927d5c4419cd73c84ece0` |
| 候选 03（青绿设色·宣纸街面） | `assets_src/painted_bg/tingyu_town/r0_candidates/r0_style_03_qinglv_xuan.png` | `1920×1080` | `2124d8c7bfc7f5bb1100e57b0ed477a4e7de1d98e29c23267f5aa4a1d1b0d10b` |
| 候选 04（工笔润墨·雨后墙苔） | `assets_src/painted_bg/tingyu_town/r0_candidates/r0_style_04_jiangnan_rainwash.png` | `1920×1080` | `d0064a874652dfe7804be60f036b8bbf4a3b8ac6a39a4e2c517f6cfd587ea785` |
| 候选 05（写意水墨淡赭） | `assets_src/painted_bg/tingyu_town/r0_candidates/r0_style_05_xieyi_inkwash.png` | `1920×1080` | `c572c7e94710f8b09d71f104ce66cfe495722895e1246a371d4e8cf7d081a13d` |

---

## 3. 自动闸门状态（PR-A 阶段如实标注）

| 闸门项 | 当前阶段状态 | 说明 |
|---|---|---|
| `tools/manifest_guard.py --check` | **通过** | `project/assets/` 未新增未登记文件，373 项既有资产 100% 校验通过 |
| `tools/run_all_checks.py --tier 1,2` | **通过（182/182）** | PR-A 未改动 `project/` 代码，Tier 1（91/91）与 Tier 2（91/91）校验通过，正式存档未变动 |
| 投影数学误差（`≤ 2/255`，边缘 `≤ 1 px`） | **未验证** | 待 PR-C 实装 `painted_projection.gdshader` 后运行 |
| 轮廓与可行走边界对齐（`check_alignment.py`） | **未验证** | 待 PR-B / R2 产出 `2400×1400` 定稿与全镇边缘图后运行 |
| 5 检查点实玩遮挡与剪影探针 | **未验证** | 待 PR-C 实装深度代理与双视口剪影后运行 |
| 角色可读性（AB-14 躯干亮度 `≥ 地面 × 0.60`） | **未验证** | 待 PR-C / R3 游戏内合成角色后实测 |
| 接地高度误差不退化 | **未验证** | 待 PR-C 接入地面代理后实测 |
| 帧时间对比（劣化 `≤ 10%`）与 `.pck` 增量（`≤ 6 MB`） | **未验证** | 待 PR-C / PR-D 导出构建后实测 |

---

## 4. 审核人打分与裁决表（待审核人填写确认）

| 问题 | 分数 1–5（待填） | 审核人批注 / 圈改意见 |
|---|---|---|
| 第一眼，这像一款正经上架的游戏吗？ | | |
| 和标题画面是同一种风格吗？ | | |
| 有没有一眼看出来“假”或“崩”的地方？（有就圈出来） | | |
| 能看清哪里能走、哪里是墙吗？ | | |
| 角色是否清楚，是否像站在场景里？（R3、R4 适用） | N/A（R0 不含角色） | |
| 和《永恒之柱》《极乐迪斯科》这类游戏相比，档次差距大吗？（只做人工对比，不入库） | | |

### 待审核人拍板事项（解锁 PR-B / PR-C 前必选）

- [ ] **1. PR-A 设计文档评审**：是否批准 `painted-bg-spike.md`、`AB-15`、`CP-03`、`TA-10`、`VS-03` 进入 PR-B（离线工具链）与 PR-C（运行时合成）实施？
- [ ] **2. R0 风格基准选定**：从 `候选 01` – `候选 05` 中选定 **1 张**作为后续全部构图与分块细化的风格参考图（或指定混合/重出要求，例如“采用候选 02 的青绿设色与青石板路缘，但修正药庐门楼门洞敞开并压低路面石缝对比”）：
  - **选定候选编号**：`__________`
- [ ] **3. 非 Tripo 小型交互物策略确认（规格 2.7）**：听雨镇除保留 3D 的 Tripo 丹炉与灵碑外，其余代码生成的交互物（货郎地摊、药肆木柜、弃置药篓、灵草丛、暗巷药渣桶）在验证期是按规格优先用 Tripo 生成 3D 交互物，还是先保留现有 3D 程序化网格 / 画入背景配蒙版高亮？
