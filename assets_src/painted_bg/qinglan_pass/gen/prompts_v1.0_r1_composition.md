# R1 整区构图稿提示词模板（`prompts_v1.0_r1_composition` · 青岚山道）

- **阶段**：Zone 2 `qinglan_pass` R1 整区构图稿（`2400×1400` 1:1 地图像素空间）
- **风格基准**：复用全局已锁定 R0 风格锚点【候选 04 · 工笔青绿润墨·江南雨后墙苔版】（`assets_src/painted_bg/style_refs/r0_selected_style_patch_clean.png` 与 `r0_selected_style_target.png`）+ 标题画《千里江山》（`assets_src/painted_bg/style_refs/title_qianli_jiangshan.png`）
- **几何对齐来源**：`assets_src/painted_bg/qinglan_pass/whitebox/color_padded_16x9.png`（`2508×1400`，左右各延展 `54 px` 边缘以严格匹配模型 `16:9` 纵横比，还原时精确裁回 `2400×1400`）

## 中文母版（青岚山道地形、双栈桥、破败山神庙与东南断崖飞瀑）

```text
宋明青绿山水工笔风格的游戏场景背景画，风雨初歇的山间古道"青岚山道"与山顶破败剑神庙庭院，
严格按照第一张白模参考图的布局、建筑位置、山石崖壁、双木栈桥、竹林与青石山道走向 1:1 对齐绘制，不得增删任何主建筑、栈桥或遮挡山石，不得移动可行走山道。
35度斜俯视正交视角，无透视汇聚，无灭点，所有竖直线保持竖直平行。
主光来自左上方的柔和暖色天光，向右下投射自然柔和阴影（sun_dir = [0.4557, -0.7547, 0.4719]，与白模光影方向完全一致），山间雨后湿润清透空气，可读性强。
【地形与自然感升级重点】：
1. 东南深谷断崖与三叠飞瀑（画面右下方）：彻底消除白模中的生硬直角方槽边缘，用宋明青绿山水"斧劈皴"与长披麻皴绘制自然错落的层岩绝壁、垂苔悬石、三叠白练山泉飞瀑与谷底氤氲山岚云雾，但严格锁死断崖边缘线、谷底深潭范围以及右下角远景孤峰剑岩与苍松的 1:1 坐标位置；
2. 东西两座木栈桥（画面中左与中右）：绘制历经风雨的沧桑柏木栈板、木扶手与石砌桥堍，桥面保持干净敞通可通行；桥下自然衔接细窄幽暗的山涧岩缝与浅溪苔石，令两座栈桥在结构上完全合理，不显悬浮于平草之上；
3. 东北山顶破败山神庙与庭院（画面右上方）：绘制苔痕斑驳的残旧黛青小青瓦歇山顶、风化剥落的朱褐木柱与石台阶、庭院左侧残损粉墙与庙前石阶小香炉，庙前右侧保留古剑冢/断剑残碑意象，所有屋檐轮廓与台阶边界与白模 1:1 严丝合缝；
4. 山道、崖石、竹海与古樟：蜿蜒湿润的青石山道铺设低对比手绘青石阶与碎石路缘，明度稳重克制，确保后续叠加 3D 角色、红色八卦预警圈与活体敌人/伤兽时前景最醒目；两处视线遮挡崖岩与两处崖畔巨石用石青石绿赭石矿物皴法刻画并保留崖顶苍松；12 丛青翠竹林与西北古樟画出细腻墨线枝叶与扎地树根苔藓；两座桥头石灯笼带柔和暖黄纸灯微光；
5. 外围草坡过渡：将白模中大片空白绿坡丰富为宋明工笔苔石、蕨草、落竹叶与柔和远山雾气晕染，但严格保持西北古樟右下方伤兽空地、东桥头古碑前空地及全部山道表面干净无杂物。
【R0 五条硬性禁令】：
1. 西、东两座木栈桥桥面及全部山道必须保持畅通无阻，严禁画出闭合栅栏、路障或倾倒树干挡路；
2. 静态背景底图严禁画入任何斜向雨丝、雪点或左上角镜头强光晕（动态雨雾由引擎粒子另行渲染）；
3. 伤兽救助空地、采药点空地、石碑站位与山道地面保持干净平整留白，严禁堆画杂物；
4. 色彩采用宋明矿物石青、石绿、赭石与温润旧宣纸粉墙色调，饱和度克制，与第二、三张自有参考图一致；
5. 画面中绝对不得出现任何人物、动物、野狼、灵兽、文字、碑文字迹、印章、边框或 UI。
```

## 英文执行版（多图条件输入精确控制 1:1 几何对齐）

```text
Transform the first image (exact 35-degree orthographic 3D whitebox map of Qinglan Mountain Pass, twin timber plank bridges, ruined mountain sword-shrine courtyard, bamboo groves, stratified cliffs, and southeastern chasm waterfall) into a commercial isometric RPG hand-painted 2D environment background in Chinese Song-Ming Gongbi Qinglv & damp post-rain mountain ink-wash style. Use the second image (approved R0 style target) for damp mossy weathered plaster walls, hand-painted dark clay roof tiles, moss-anchored stonework, warm paper lanterns, and olive-malachite foliage patina, and use the third image ONLY for Song-Ming mineral pigment restraint (azurite slate-blue, malachite stone-green, warm ochre; do NOT copy extra mountains, floating gates, clouds covering playable roads, or figures from the third image).
CRITICAL 1:1 GEOMETRY & ARTISTIC UPGRADE RULES:
1. Preserve 100% pixel-accurate positions, footprints, and silhouettes of the winding diagonal bluestone mountain trail, the south cliff-lookout spur, the West and East timber plank bridges, the Ruined Mountain Temple roof/steps/courtyard wall (top-right), the two LoS cliff rocks, the two chasm-rim cliffs, the distant bottom-right sword-peak spire with pines, all 12 bamboo groves, the northwest ancient camphor tree, and both trailhead stone lanterns from the first image. Do NOT add or remove any buildings, blocking trees, or boulders on walkable paths.
2. Strict 35-degree orthographic isometric projection with zero perspective convergence; all vertical walls, columns, lantern posts, and cliff drop lines remain strictly vertical.
3. ORGANIC CHASM & WATERFALL (BOTTOM-RIGHT): Replace the boxy 90-degree cutout edges of the whitebox chasm with organic Song-Ming axe-cut (fupicun) stratified rocky cliff faces, mossy ledges, a cascading three-tier white-foam mountain waterfall, and delicate valley mist in the deep abyss—while keeping the cliff rim line and bottom-right distant peak rock 1:1 aligned to the first image.
4. NATURAL BRIDGE RAVINES & PASSABLE DECKS: Paint weathered cedar planks, timber railings, and stone abutments on both West and East bridges, with subtle narrow mossy rocky stream clefts passing cleanly underneath each bridge so the bridges look architecturally grounded; BOTH bridge decks and the entire mountain trail MUST remain completely open and passable (NO closed gates, barricades, or fallen logs).
5. GROUNDING & READABILITY: Anchor every cliff base, temple step, wall base, tree root, bamboo cluster, and stone lantern seamlessly into the earth with damp contact shading, moss, ferns, fallen bamboo leaves, and weathered bluestone slab joints. Keep the walkable bluestone path calm, low-contrast damp blue-grey so 3D characters and combat indicators stand out cleanly. Enrich outer empty slopes with subtle mossy rock outcrops and soft forest-edge mist while keeping walkable clearings (including under the northwest camphor tree and east bridgehead clearing) completely uncluttered.
6. Soft warm upper-left sky light casting gentle lower-right shadows matching the first image. NO static diagonal rain streaks, NO lens glare haze, NO people, NO characters, NO animals/wolves/beasts, NO text/calligraphy, NO red stamps, NO borders, NO UI.
```

## 10 张候选微调方向（均使用同一 1:1 几何约束）

| 候选编号 | 微调侧重 | 参考图组合 |
|---|---|---|
| `composition_01` | 标准均衡版：宋明工笔青绿润墨，兼顾山道可读性、崖石斧劈皴与雨后山岚 | `color_padded_16x9` + `r0_selected_style_patch_clean` + `title_qianli_jiangshan` |
| `composition_02` | 清朗雨后版：强化石阶湿润青灰质地与栈桥下幽暗溪涧岩缝过渡 | `color_padded_16x9` + `r0_selected_style_patch_clean` + `title_qianli_jiangshan` |
| `composition_03` | 矿物石青石绿崖壁版：突出东南绝壁与四座山石的宋明青绿矿物层岩皴法 | `color_padded_16x9` + `r0_selected_style_patch_clean` + `title_qianli_jiangshan` |
| `composition_04` | 云岚飞瀑意境版：突出东南深谷三叠白练飞瀑与谷底留白山雾层次 | `color_padded_16x9` + `r0_selected_style_patch_clean` + `title_qianli_jiangshan` |
| `composition_05` | 温润旧绢宣纸统调版：暖调古绢底色与克制青灰黛瓦、苍翠竹叶和谐统调 | `color_padded_16x9` + `r0_selected_style_patch_clean` + `title_qianli_jiangshan` |
| `composition_06` | 工笔铁线描竹海与破庙版：强化破败山神庙瓦当残脊、石阶裂纹与清晰墨线竹丛 | `color_padded_16x9` + `r0_selected_style_patch_clean` + `title_qianli_jiangshan` |
| `composition_07` | 晨光冷暖明暗层次版：清晰左上 45° 暖天光受光面与冷灰青苔背阴面反差 | `color_padded_16x9` + `r0_selected_style_patch_clean` + `title_qianli_jiangshan` |
| `composition_08` | 幽深山林苔藓坡面版：丰富外围草坡蕨类、落叶、野岩与山道石缘自然衔接 | `color_padded_16x9` + `r0_selected_style_patch_clean` + `title_qianli_jiangshan` |
| `composition_09` | 沧桑木栈古道版：着重表现双柏木栈桥风化木纹、石桥堍苔痕与山涧溪水反光 | `color_padded_16x9` + `r0_selected_style_patch_clean` + `title_qianli_jiangshan` |
| `composition_10` | R0 完整风格锚定版（使用完整 `r0_selected_style_target` 强化听雨镇跨区画风一致性） | `color_padded_16x9` + `r0_selected_style_target` + `title_qianli_jiangshan` |
