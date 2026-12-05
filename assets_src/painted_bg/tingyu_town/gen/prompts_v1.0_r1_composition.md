# R1 整镇构图稿提示词模板（`prompts_v1.0_r1_composition`）

- **阶段**：PR-B / R1 整镇构图稿（`tingyu_town` · `2400×1400` 1:1 地图像素空间）
- **风格基准**：审核人于 R0 拍板选定的【候选 04 · 工笔青绿润墨·江南雨后墙苔版】（`assets_src/painted_bg/style_refs/r0_selected_style_target.png`）+ 标题画《千里江山》（`assets_src/painted_bg/style_refs/title_qianli_jiangshan.png`）
- **对标规格第 3.2 节基准模板与 R0 五项圈改硬约束**：

## 中文母版（规格 3.2 + R0 审核意见增补）

```text
宋明青绿山水工笔风格的游戏场景背景画，江南水乡小镇"听雨镇"与药庐外院，
严格按照第一张白模参考图的布局、建筑位置、道路走向与体块 1:1 对齐绘制，不得增删任何建筑、树木或移动道路。
35度斜俯视正交视角，无透视汇聚，无灭点，所有竖直线保持竖直平行。
主光来自左上方的柔和暖色天光，向右下投射自然柔和阴影（与白模光影方向完全一致），雨后湿润清透空气，可读性强。
【重点解决半成品拼贴感】：每一座建筑墙基、柱础、台阶、桥堍、树根与地面交界处必须画出扎实的接地接触暗部、散碎苔痕、雨后水渍与条石路缘，让建筑与树木真正“长在地面里”；可行走的青石板主街与内院地面铺设细腻低对比的手绘青石板分缝、细微湿润微反光与清晰路缘石台阶，明度对比显著低于屋面与植被，确保后续叠加 3D 角色时角色最醒目。
【R0 五条硬性禁令】：
1. 药庐木构门楼（画面中偏左院门）门洞必须保持敞开可通行，严禁画上闭合木门扇；
2. 静态背景底图严禁画入任何斜向雨丝、雪点或左上角镜头强光晕（动态雨丝由引擎粒子另行渲染）；
3. 药庐右院丹炉站位、右侧官道石碑站位及各处街道地面保持干净平整留白，严禁堆画杂物；
4. 色彩采用宋明矿物石青、石绿、赭石与温润旧宣纸粉墙色调，饱和度克制，与第二、三张自有参考图一致；
5. 画面中绝对不得出现任何人物、动物、文字、匾额字迹、印章、边框或 UI。
```

## 英文执行版（用于多图条件输入精确控制几何对齐）

```text
Transform the first image (exact 35-degree orthographic 3D whitebox map of Tingyu Town and Yaolu courtyard) into a commercial isometric RPG hand-painted 2D environment background in Chinese Song-Ming Gongbi Qinglv & damp post-rain Jiangnan ink-wash style. Use the second image (approved R0 style target) for damp mossy white plaster walls, fine hand-painted clay roof tiles, warm paper lanterns, and olive-malachite foliage patina, and use the third image ONLY for Song-Ming mineral pigment restraint (azurite slate-blue, malachite stone-green, warm ochre; do NOT copy mountains, clouds, floating gates, or figures from the third image).
CRITICAL 1:1 GEOMETRY & R0 REVIEWER RULES:
1. Preserve 100% pixel-accurate positions and silhouettes of every building roof, white courtyard wall, timber gatehouse, west archway paifang, thatched pavilions, trees, bamboo clusters, southern canal embankment, central stone arch bridge, and two moored wupeng boats from the first image. Do NOT add or remove any trees, buildings, or props.
2. Strict 35-degree orthographic isometric projection with zero perspective convergence; all vertical walls and columns remain strictly vertical.
3. YAOLU GATEHOUSE DOORWAY MUST STAY OPEN AND PASSABLE (clear stone threshold visible through the gate opening—do NOT draw closed wooden door panels).
4. NO STATIC RAIN STREAKS AND NO SUNBEAM GLARE HAZE painted on the image (ignore the diagonal rain lines and top-left yellow glare in the second image; keep the air crisp and clean).
5. ELIMINATE FLAT PASTED LOOK: anchor every wall base, stone plinth, step, tree root, and bridge abutment seamlessly into the ground with rich ambient contact shading, damp rainwater seepage, mossy crevices, and stone curbs. Paint walkable streets with calm, low-contrast weathered bluestone slab joints, subtle wet puddles, and crisp stone curb edges clearly separating walkable streets from mossy grass banks, while keeping empty courtyard/street spots completely clean of clutter.
6. Soft warm upper-left sky light casting gentle lower-right shadows matching the first image. Strictly NO people, NO characters, NO animals, NO text/calligraphy on plaques, NO red stamps, NO borders, NO UI.
```
