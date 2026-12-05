# 《尘缘问道》听雨镇小型交互物 Tripo H3.5 手动生成操作指导书

- **关联规格**：[`painted-bg-spike.md`](painted-bg-spike.md) 第 2.7 节 · [`R0-style-target.md`](../reviews/painted-bg-spike/R0-style-target.md) 审核人拍板项 #3
- **适用范围**：听雨镇（`tingyu_town`）除已入库的 Tripo #21【济世青铜丹炉】与 Tripo #20【引灵石碑】之外的 **5 件代码生成交互物**。
- **协作分工**：
  1. **审核人手动操作**：按本文档提示词与参数在 **Tripo Studio** 生成并下载 4K 原始 `.glb` 与参考图，放入指定 `assets_src/` 子目录；
  2. **实施 AI 自动后处理**：收到母盘 `.glb` 后，复用 `tools/blender_ch01_tripo_worker.py` 执行真实米制尺寸标定、`Y=0` 踏地、`+Z` 朝向对齐、生成 `LOD0/LOD1`、保留 `Tripo/AIGC` 元数据头、写入 `.glb.import` 分通道压缩侧车并同步登记 `docs/asset-manifest.json`。

---

## 1. Tripo Studio 全局统一参数设置

5 件资产全部属于**静态场景交互器物（无骨骼、无动画）**，请统一按以下参数操作（与第一章第 20/21 号资产管线完全一致）：

| 参数项 | 推荐设置值 | 说明 |
|---|---|---|
| **生成流程** | 先生成 1 张 35° 斜俯视单物体灰底参考图（如 GPT Image / Tripo 内置文生图），再走 **Image-to-3D**（或直接用下方 Prompt 走 Text-to-3D） | 先看 2D 参考图可避免多物体散碎、带多余地板或透视变形 |
| **模型版本** | **Tripo H3.5（或当前最新 v2.5 / H3.5 Preview）** | 与全章 25 项既有 Tripo 资产保持一致 |
| **Ultra Geometry（高精度几何）** | **开启（ON）** | 保证竹篾、木纹抽屉、瓷瓶口沿与灵草叶片轮廓干净 |
| **Face Limit（母盘面数上限）** | `60,000 – 80,000` triangles | 母盘保留高模细节；入库时离线脚本会自动减面至运行时 `LOD0 (2,200–3,800)` / `LOD1 (800–1,400)` |
| **Texture（贴图）** | **4K PBR**，且开启 **Delight（去烘焙光影 = ON）** | 必须开启 Delight，使游戏内左上太阳光与点光源能自然照亮器物 |
| **Auto-Rig / Animation** | **关闭（None / OFF）** | 静态交互物无需绑定骨骼 |
| **导出格式** | **`.glb`（保留 Tripo 默认内嵌贴图与 AIGC 头，勿用外部软件另存覆盖原文件）** | 遵守 `AB-13` / `TA-08` 原始母盘溯源要求 |

### 全局通用反向提示词（Global Negative Prompt，生成参考图时粘贴）

```text
anime, chibi, cartoon, stylized low-poly, collage, multiple views, turnaround sheet, split screen, text, watermark, signature, display pedestal, museum stand, circular turntable base, floating parts, extra terrain floor slab, harsh cast shadows, neon fluorescent colors, glowing sci-fi cyan or purple, glossy plastic surface, human figures, hands, blurry texture
```

> **重要提示**：严禁把圆形展示底座（turntable pedestal）或大块多余草地/石板地面一起生成进模型；只保留器物自身的合理结构底座（如地摊本身的芦席、灵草根部紧贴的一小块苔石）。

---

## 2. 五件听雨镇交互物逐项生成清单与复制即用 Prompt

### 资产 01 · 散修小地摊（`prop_peddler_stall`）

- **游戏内位置与交互**：`tingyu_town` `Vector2(852, 908)`，文案 `散修小地摊 [F 掌眼淘旧物]`（顾长青在此靠断玉剑匣感应捡漏残铁）
- **目标真实物理尺寸（宽 X × 高 Y × 深 Z）**：`2.30 m × 0.78 m × 1.55 m`（整体低矮平铺，最高点为侧角矮木杆风灯，不挡后方游方散修 NPC）
- **项目内可对照旧 2D 精灵（仅对照体量，不必作输入）**：`project/assets/world/prop_peddler_stall.png`
- **复制即用英文 Prompt（推荐）**：
  ```text
  Single isolated 3D game interactive prop, 35-degree isometric 3/4 front view of an ancient Chinese Song-dynasty wandering cultivator's roadside curio mat stall on a plain neutral middle-grey studio background. A rectangular hand-woven reed and bamboo ground mat (2.3m wide by 1.5m deep, lying flat) with a folded muted crimson cloth铺垫 on the left holding an old dark-wood low sword rack with a rusted archaic bronze broken sword fragment and a pale celadon jade bi-disc; in the middle and right, three tied bamboo-slip scroll bundles, a Song celadonglazed bottle vase, a small weathered bronze hand-bell, and a short wooden corner pole hanging a warm oiled-paper lantern at the back-right corner. Compact unified single mesh, weathered natural wood, reed, celadon, and antique bronze 4K PBR textures, soft even studio lighting, no people, no extra street floor slab, no display pedestal.
  ```
- **中文对照描述（若使用中文界面）**：
  ```text
  单个孤立的3D游戏交互道具，35度斜俯视3/4正视角，纯中性灰棚拍背景。宋代江湖游方散修的芦席小地摊：一张平整铺开的编织芦苇竹篾地席（宽约2.3米、深约1.5米），左侧铺一块暗朱砂旧布，上置矮木剑架与一截古旧青铜残剑、一枚青白玉璧；中部与右侧整齐摆放三卷捆扎竹简、一只宋代影青瓷梅瓶、一只旧铜铃，右后角立一根矮木杆挑着一盏古朴油纸小风灯。所有物件紧贴芦席连成一体无悬空碎块，写实古旧木竹青瓷青铜4K PBR材质，均匀柔光去高光阴影，无人物，无多余街道石板底座，无展示圆盘。
  ```
- **运行时预算目标**：`LOD0 ≤ 3,800 tris` / `LOD1 ≤ 1,300 tris`，贴图 `512×512`

---

### 资产 02 · 药庐外院药肆木柜（`prop_yaolu_counter`）

- **游戏内位置与交互**：`tingyu_town` `Vector2(1090, 594)`，文案 `药庐外院药肆 [F 购草寄售]`
- **目标真实物理尺寸（宽 X × 高 Y × 深 Z）**：`2.25 m × 1.32 m × 0.88 m`（正面朝向东南院心 `+Z`）
- **项目内可对照旧 2D 精灵**：`project/assets/world/prop_yaolu_counter.png`
- **复制即用英文 Prompt（推荐）**：
  ```text
  Single isolated 3D game interactive prop, 35-degree isometric 3/4 front view of an ancient Chinese Song-Ming traditional herbalist apothecary wooden shop counter on a plain neutral middle-grey studio background. Sturdy dark aged elm-wood counter cabinet (2.25m wide, 1.3m tall, 0.88m deep) featuring neat rows of small square carved herb drawer fronts with aged brass ring pulls, a thick worn timber tabletop holding two lidded celadon stoneware medicine jars on the left, a small traditional brass balance scale with folded kraft herb packets in the center, and a heavy antique bronze mortar and pestle on the right. Flat closed bottom resting cleanly at ground level, authentic weathered wood grain, celadon glaze, and antique brass 4K PBR textures, soft even studio lighting, no characters, no extra floor slab or display stand.
  ```
- **中文对照描述**：
  ```text
  单个孤立的3D游戏交互道具，35度斜俯视3/4正视角，纯中性灰棚拍背景。宋明古风药庐外院的木制售药柜台（宽约2.25米、高约1.3米、深约0.88米）：深色老榆木柜身，正面带有规整的百眼小药斗抽屉格与旧黄铜拉环，厚实木案台面上左侧放两只带盖青瓷药罐，中间放一架传统小铜戥秤与两包麻纸捆扎草药包，右侧放一只古旧黄铜捣药臼与药杵。柜底平整闭合贴地，写实老木纹、青瓷与旧铜4K PBR材质，均匀柔光，无人物，无多余地面或展示底座。
  ```
- **运行时预算目标**：`LOD0 ≤ 3,400 tris` / `LOD1 ≤ 1,200 tris`，贴图 `512×512`

---

### 资产 03 · 丹炉旁弃置废丹竹篓（`prop_discarded_pill_basket`）

- **游戏内位置与交互**：`tingyu_town` `Vector2(1636, 588)`，文案 `丹炉旁弃置药篓 [F 翻检废丹]`（顾长青拾取焦黑废丹放入剑匣提纯）
- **目标真实物理尺寸（宽 X × 高 Y × 深 Z）**：`0.85 m × 0.56 m × 0.75 m`
- **项目内可对照旧 2D 精灵**：`project/assets/world/prop_discarded_pill_basket.png`
- **复制即用英文 Prompt（推荐）**：
  ```text
  Single isolated 3D game interactive prop, 35-degree isometric 3/4 front view of a Slightly tilted hand-woven bamboo herb basket beside a small stoneware pill jar for an ancient Chinese alchemy courtyard, on a plain neutral middle-grey studio background. Compact cluster (0.85m wide, 0.56m tall): a weathered split-bamboo round basket half-tipped on its side containing dried medicinal roots, withered leaves, and several dull dark-brown scorched failed alchemy pills resting on a small coarse linen cloth tuck at the rim, paired closely with a corked brown stoneware medicine pot touching the basket base so it forms one contiguous grounded object. Natural matte bamboo weave, unglazed pottery, and dried herbs 4K PBR textures, soft studio lighting, no smoke, no glowing neon, no separate floating pieces, no display pedestal.
  ```
- **中文对照描述**：
  ```text
  单个孤立的3D游戏交互道具，35度斜俯视3/4正视角，纯中性灰棚拍背景。药庐丹炉旁半倾倒的竹编弃置废丹药篓组合（宽约0.85米、高约0.56米）：一只古旧篾编圆竹篓微倾侧卧，篓内与篓口粗麻布上盛着干枯药根与几颗暗褐焦黑的炼废丹丸，竹篓紧挨着一只塞着木塞的粗陶药罐，两者底部相连成单一稳固整体、无分离悬空碎件。自然亚光竹篾、粗陶与干草药4K PBR材质，均匀柔光，无烟雾，无荧光，无多余地面底座。
  ```
- **运行时预算目标**：`LOD0 ≤ 2,400 tris` / `LOD1 ≤ 850 tris`，贴图 `512×512`

---

### 资产 04 · 青木灵叶丛（`prop_spirit_herb_node`）

- **游戏内位置与交互**：`tingyu_town` `Vector2(1525, 995)`，文案 `青木灵叶丛 [F 采摘]`（听雨镇可采集灵草节点，亦可复用于山道/古窟青木灵草）
- **目标真实物理尺寸（宽 X × 高 Y × 深 Z）**：`0.76 m × 0.52 m × 0.76 m`
- **项目内可对照旧 2D 精灵**：`project/assets/world/prop_spirit_herb_node.png`
- **复制即用英文 Prompt（推荐）**：
  ```text
  Single isolated 3D game interactive prop, 35-degree isometric 3/4 front view of a Song-Ming Chinese painting inspired five-leaf celadon spirit herb cluster growing from a compact mossy bluestone rock base, on a plain neutral middle-grey studio background. Compact grounded botanical prop (0.76m wide, 0.52m tall): five thick, graceful jade-malachite green medicinal leaves with subtle pale-gold veins and a small central unopened herb bud emerging from a low weathered grey-green mossy garden rock (rock forms the closed flat bottom). Restrained traditional mineral malachite green and slate stone colors (strictly NO neon cyan or sci-fi glow), thick manifold leaf geometry suitable for 3D game mesh, 4K PBR texture, soft even studio lighting, no extra grass turf slab or circular stand.
  ```
- **中文对照描述**：
  ```text
  单个孤立的3D游戏交互道具，35度斜俯视3/4正视角，纯中性灰棚拍背景。宋明青绿工笔审美的“青木灵叶丛”灵草采集点（宽约0.76米、高约0.52米）：底部是一块低矮紧凑、平整封底的苍苔青石底座，石缝中生出一株厚实饱满的五瓣石绿灵草叶片（叶片具一定厚度避免纸片破面，叶脉带克制的淡赭金纹理，中心簇拥一枚含苞青玉花苞）。严格采用低饱和传统石绿与苍石配色（严禁荧光青蓝或科幻发光），4K PBR材质，均匀柔光，无多余草坪方块或圆形底座。
  ```
- **运行时预算目标**：`LOD0 ≤ 2,200 tris` / `LOD1 ≤ 800 tris`，贴图 `512×512`

---

### 资产 05 · 暗巷倾倒的腐毒药渣桶（`prop_corrupt_sludge_barrel`）

- **游戏内位置与交互**：`tingyu_town` `Vector2(1618, 1088)`，文案 `暗巷倾倒的腐毒药渣桶 [F 查验异状]`（东南竹篱暗巷触发初阵热身战斗的线索交互物）
- **目标真实物理尺寸（宽 X × 高 Y × 深 Z）**：`0.88 m × 0.58 m × 0.78 m`
- **复制即用英文 Prompt（推荐）**：
  ```text
  Single isolated 3D game interactive prop, 35-degree isometric 3/4 front view of an overturned weathered wooden medicine dregs bucket and cracked stoneware pot with dark purple-brown herbal residue, on a plain neutral middle-grey studio background. Compact grounded prop (0.88m wide, 0.58m tall): an old iron-hooped dark pine wooden bucket tipped onto its side with congealed dark ochre-plum toxic medicinal dregs and a stained dark coarse cloth bundle tucked beside a chipped ceramic medicine jar, all connected as one solid contiguous piece with a flat bottom footprint. Muted realistic Song-dynasty dark wood, rusted iron hoop, coarse pottery, and dried dark dregs (strictly NO bright neon purple/green slime), 4K PBR textures, soft even studio lighting, no smoke, no extra floor slab or pedestal.
  ```
- **中文对照描述**：
  ```text
  单个孤立的3D游戏交互道具，35度斜俯视3/4正视角，纯中性灰棚拍背景。宋代药庐后巷倾倒的腐毒药渣旧木桶（宽约0.88米、高约0.58米）：一只箍着锈铁圈的深色旧木桶侧翻在地，桶口凝结着暗紫褐色的干涸毒药渣，紧贴着一只缺口粗陶药瓮与一团染渍黑麻布包，所有部件连成单一紧凑整体、底部平整稳固。克制低饱和的老木头、铁箍、粗陶与暗紫赭药渣配色（严禁鲜艳荧光紫/荧光绿史莱姆质感），4K PBR材质，均匀柔光，无烟雾，无多余地面或圆盘底座。
  ```
- **运行时预算目标**：`LOD0 ≤ 2,400 tris` / `LOD1 ≤ 850 tris`，贴图 `512×512`

---

## 3. 生成后文件存放与合规交接清单（遵守 `AGENTS.md`）

为保证 `tools/manifest_guard.py --check` 与 `TA-05 / TA-08` 100% 合规通过，请将下载的原始文件按如下目录结构放入仓库 `assets_src/`（或上传到对话工作区 `/home/antigravity/upload/` 由实施 AI 归档）：

```text
assets_src/tripo-batch-tingyu-interactables/
├── 01-prop_peddler_stall/
│   ├── prop_peddler_stall_source.glb   # Tripo 网页直接下载的未修改 4K 原始 GLB
│   ├── reference_front.png             # 若使用了 Image-to-3D，保留该输入参考图
│   └── notes.txt                       # 记录生成日期、Tripo 模型版本、Task ID（可选）与所用 Prompt
├── 02-prop_yaolu_counter/
│   ├── prop_yaolu_counter_source.glb
│   ├── reference_front.png
│   └── notes.txt
├── 03-prop_discarded_pill_basket/
│   ├── prop_discarded_pill_basket_source.glb
│   ├── reference_front.png
│   └── notes.txt
├── 04-prop_spirit_herb_node/
│   ├── prop_spirit_herb_node_source.glb
│   ├── reference_front.png
│   └── notes.txt
└── 05-prop_corrupt_sludge_barrel/
    ├── prop_corrupt_sludge_barrel_source.glb
    ├── reference_front.png
    └── notes.txt
```

### 人工验收三秒自检（下载前在 Tripo 预览窗扫一眼）

1. **无多余底座**：模型底下没有多出一块圆形展示台或大块方形地面；
2. **单连通不悬空**：没有悬在半空中的碎叶片或孤立碎块；
3. **无荧光塑料色**：颜色沉稳偏古旧木石青瓷，无刺眼荧光蓝紫。

提交原始 `.glb` 后，实施 AI 将自动完成尺寸对齐、`LOD0/LOD1` 烘焙、`project/assets/models/world/*.glb` 导出、`QinglanStage3D::spawn_interactable_prop_3d` 挂接以及 `docs/asset-manifest.json` SHA-256 登记。
