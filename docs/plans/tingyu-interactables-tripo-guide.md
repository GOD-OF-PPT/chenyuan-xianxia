# 《尘缘问道》听雨镇小型交互物 Tripo H3.5 手动生成操作指导书


## 1. Tripo Studio 全局统一参数

| 参数项 | 设置值 |
|---|---|
| **模型版本** | `Tripo H3.5`（或当前最新 `v2.5 / H3.5 Preview`） |
| **Ultra Geometry** | `ON`（母盘面数上限 `60,000 – 80,000` tris） |
| **Texture & Delight** | `4K PBR` + **`Delight = ON`（去烘焙光影必开）** |
| **Auto-Rig / Animation** | `OFF / None`（静态交互器物） |
| **导出格式** | 原始未修改 `.glb`（保留 Tripo 默认 `AIGC` 元数据头） |

**全局反向提示词（Global Negative Prompt）**：
```text
anime, chibi, cartoon, stylized low-poly, collage, multiple views, turnaround sheet, split screen, text, watermark, signature, display pedestal, museum stand, circular turntable base, floating parts, extra terrain floor slab, harsh cast shadows, neon fluorescent colors, glowing sci-fi cyan or purple, glossy plastic surface, human figures, hands, blurry texture
```

---

## 2. 五件交互物复制即用 Prompt 与尺寸表

| # | 资产 ID | 游戏内交互点 | 目标尺寸 (宽×高×深) | 运行时面数预算 |
|---|---|---|---|---|
| 01 | `prop_peddler_stall` | 散修小地摊 `(852, 908)` | `2.30m × 0.78m × 1.55m` | `LOD0 ≤ 3800 / LOD1 ≤ 1300` |
| 02 | `prop_yaolu_counter` | 药庐外院药肆 `(1090, 594)` | `2.25m × 1.32m × 0.88m` | `LOD0 ≤ 3400 / LOD1 ≤ 1200` |
| 03 | `prop_discarded_pill_basket` | 丹炉旁弃置药篓 `(1636, 588)` | `0.85m × 0.56m × 0.75m` | `LOD0 ≤ 2400 / LOD1 ≤ 850` |
| 04 | `prop_spirit_herb_node` | 青木灵叶丛 `(1525, 995)` | `0.76m × 0.52m × 0.76m` | `LOD0 ≤ 2200 / LOD1 ≤ 800` |
| 05 | `prop_corrupt_sludge_barrel` | 暗巷腐毒药渣桶 `(1618, 1088)` | `0.88m × 0.58m × 0.78m` | `LOD0 ≤ 2400 / LOD1 ≤ 850` |

### 01 · 散修小地摊（`prop_peddler_stall`）
```text
Single isolated 3D game interactive prop, 35-degree isometric 3/4 front view of an ancient Chinese Song-dynasty wandering cultivator's roadside curio mat stall on a plain neutral middle-grey studio background. A rectangular hand-woven reed and bamboo ground mat (2.3m wide by 1.5m deep, lying flat) with a folded muted crimson cloth mat on the left holding an old dark-wood low sword rack with a rusted archaic bronze broken sword fragment and a pale celadon jade bi-disc; in the middle and right, three tied bamboo-slip scroll bundles, a Song celadon glazed bottle vase, a small weathered bronze hand-bell, and a short wooden corner pole hanging a warm oiled-paper lantern at the back-right corner. Compact unified single mesh, weathered natural wood, reed, celadon, and antique bronze 4K PBR textures, soft even studio lighting, no people, no extra street floor slab, no display pedestal.
```

### 02 · 药庐外院药肆木柜（`prop_yaolu_counter`）
```text
Single isolated 3D game interactive prop, 35-degree isometric 3/4 front view of an ancient Chinese Song-Ming traditional herbalist apothecary wooden shop counter on a plain neutral middle-grey studio background. Sturdy dark aged elm-wood counter cabinet (2.25m wide, 1.3m tall, 0.88m deep) featuring neat rows of small square carved herb drawer fronts with aged brass ring pulls, a thick worn timber tabletop holding two lidded celadon stoneware medicine jars on the left, a small traditional brass balance scale with folded kraft herb packets in the center, and a heavy antique bronze mortar and pestle on the right. Flat closed bottom resting cleanly at ground level, authentic weathered wood grain, celadon glaze, and antique brass 4K PBR textures, soft even studio lighting, no characters, no extra floor slab or display stand.
```

### 03 · 丹炉旁弃置废丹竹篓（`prop_discarded_pill_basket`）
```text
Single isolated 3D game interactive prop, 35-degree isometric 3/4 front view of a slightly tilted hand-woven bamboo herb basket beside a small stoneware pill jar for an ancient Chinese alchemy courtyard, on a plain neutral middle-grey studio background. Compact cluster (0.85m wide, 0.56m tall): a weathered split-bamboo round basket half-tipped on its side containing dried medicinal roots, withered leaves, and several dull dark-brown scorched failed alchemy pills resting on a small coarse linen cloth tuck at the rim, paired closely with a corked brown stoneware medicine pot touching the basket base so it forms one contiguous grounded object. Natural matte bamboo weave, unglazed pottery, and dried herbs 4K PBR textures, soft studio lighting, no smoke, no glowing neon, no separate floating pieces, no display pedestal.
```

### 04 · 青木灵叶丛（`prop_spirit_herb_node`）
```text
Single isolated 3D game interactive prop, 35-degree isometric 3/4 front view of a Song-Ming Chinese painting inspired five-leaf celadon spirit herb cluster growing from a compact mossy bluestone rock base, on a plain neutral middle-grey studio background. Compact grounded botanical prop (0.76m wide, 0.52m tall): five thick, graceful jade-malachite green medicinal leaves with subtle pale-gold veins and a small central unopened herb bud emerging from a low weathered grey-green mossy garden rock (rock forms the closed flat bottom). Restrained traditional mineral malachite green and slate stone colors (strictly NO neon cyan or sci-fi glow), thick manifold leaf geometry suitable for 3D game mesh, 4K PBR texture, soft even studio lighting, no extra grass turf slab or circular stand.
```

### 05 · 暗巷倾倒的腐毒药渣桶（`prop_corrupt_sludge_barrel`）
```text
Single isolated 3D game interactive prop, 35-degree isometric 3/4 front view of an overturned weathered wooden medicine dregs bucket and cracked stoneware pot with dark purple-brown herbal residue, on a plain neutral middle-grey studio background. Compact grounded prop (0.88m wide, 0.58m tall): an old iron-hooped dark pine wooden bucket tipped onto its side with congealed dark ochre-plum toxic medicinal dregs and a stained dark coarse cloth bundle tucked beside a chipped ceramic medicine jar, all connected as one solid contiguous piece with a flat bottom footprint. Muted realistic Song-dynasty dark wood, rusted iron hoop, coarse pottery, and dried dark dregs (strictly NO bright neon purple/green slime), 4K PBR textures, soft even studio lighting, no smoke, no extra floor slab or pedestal.
```

---

## 3. 下载归档路径约定

生成完成后，请放入 `assets_src/tripo-batch-tingyu-interactables/<编号>-<资产ID>/<资产ID>_source.glb`（或直接上传至对话工作区 `/home/antigravity/upload/`），并附参考图与生成日期即可。
