# R2 六分块 1:1 细化提示词模板（`prompts_v2.0_r2_tiles` · 青岚山道 `qinglan_pass`）

- **关联规格**：`docs/plans/painted-bg-qinglan-pass.md` §3、`docs/plans/painted-bg-spike.md` §3.1–3.3
- **R1 审核人拍板底稿（`2026-12-08`）**：`assets_src/painted_bg/qinglan_pass/gen/composition_07.png`（SHA-256 `376237c16a8b1bbb…`）
- **锁定主光方向 `sun_dir`**：`[0.4557, -0.7547, 0.4719]`（左上 45° 暖天光，阴影投向右下，与听雨镇全章统一）
- **六分块零拉伸切片规格**：
  - 6 张核心分块覆盖 `2400×1400` 全图（每块 `960×840`，水平重叠 `240 px / 25.0%`，垂直重叠 `280 px / 33.3%`）：
    - `tile_r0_c0` `(0, 0, 960, 840)`：西北古樟、救幼兽空地、西侧竹海、西段青石道与西北山坡
    - `tile_r0_c1` `(720, 0, 960, 840)`：北侧采药空地与浅溪踏石、两处 LoS 掩体巨石、西/东双木栈桥
    - `tile_r0_c2` `(1440, 0, 960, 840)`：破败山神庙残殿与庭院、前庭引灵石碑 `(1655, 605)`、东出口道与东北竹海
    - `tile_r1_c0` `(0, 560, 960, 840)`：西入口青石主道、南侧竹海、西桥头石灯笼与西南蕨苔坡
    - `tile_r1_c1` `(720, 560, 960, 840)`：双悬木栈桥全貌、临渊观景支路、崖畔双巨石与三叠飞瀑
    - `tile_r1_c2` `(1440, 560, 960, 840)`：破庙前坪下沿、东南斧劈皴绝壁深渊、三叠飞瀑潭雾与隔渊孤峰古修秘匣 `(1776, 1088)`
  - 为匹配生成模型 `4:3` 纵横比且杜绝任何几何拉伸，每个 `960×840` 分块向左右各延伸 `80 px` 真实邻接像素（边界处边缘复制）构成精确 `1120×840`（`4:3`）条件图输入；生成后缩回 `1120×840` 并精确裁取中心 `[80:1040, 0:840]` 还原原生 `960×840`。

## R2 五项细化硬指标（执行定案）

1. **原生 1:1 工笔锐度升级**：将 `composition_07` 的构图、色调与坡面密度无损提升至 1:1 像素级细节（破庙黛青小青瓦与破洞椽木、石阶裂纹、柏木栈桥木纹铁钉、斧劈皴层岩、竹节墨线与苔藓蕨类）。
2. **北侧山溪可走浅滩化（`tile_r0_c0` / `tile_r0_c1`）**：保留 `composition_07` 从西北蜿蜒至东桥下的山间清溪美感，将经过北侧可走草坡（`x ≈ 720–1250`）的一段刻画为浅水苔石浅滩并点缀平缓踏脚石，确保古樟下救幼兽空地 `(560, 495)` 与雷击木赤阳火芝采药点 `(880, 470)` 保持干燥整洁苔地，与实机步行通行逻辑完全自洽。
3. **常驻静止交互物与隔渊伏笔入画**：
   - `tile_r0_c2`：在破庙前庭青石道北侧 `(1655, 605)` 处（相对该块像素约 `(215, 605)`）绘制一座**不透明、青苔斑驳、古朴石座篆刻的青石引灵古碑**（严禁荧光青光或全息发亮，后续由运行时遮罩高亮驱动交互）；
   - `tile_r1_c2`：在东南深渊对岸孤峰苔台 `(1776, 1088)`（相对该块像素约 `(336, 528)`）刻画一座古朴青铜石匣（隔渊相望，呼应金丹御剑伏笔）。
4. **严格保持 1:1 几何对齐与洁净战区**：所有屋顶翘角、桥面、崖石轮廓严格贴合白模 `color.png`；西/东双栈桥桥面完全畅通无阻；战区与交互空地不堆杂物；青石主道明度克制（`~115–132 / 255`），保证后续 3D 角色与红色八卦战斗预警圈高度醒目。
5. **全区统一零光晕、零静态雨丝、零人物动物文字**：严格保持 `sun_dir = [0.4557, -0.7547, 0.4719]` 左上 45° 柔和暖天光与右下冷灰投射阴影，确保六块拼接无缝统调。

## 英文执行母版（图1 `composition_07` 局部 `4:3` 切片 + 图2 白模 `color.png` 同区 `4:3` 切片 + 图3 R0 风格样块 `r0_selected_style_patch_clean.png`）

```text
Upscale and hand-paint this exact 35-degree orthographic isometric game-map tile (Image 1: approved R1 composition tile of Qinglan Mountain Pass) to crisp native 1:1 commercial isometric RPG pixel-level fidelity in Chinese Song-Ming Gongbi Qinglv & damp post-rain ink-wash style. Use Image 2 (exact 3D whitebox geometry of the same tile) to lock 100% pixel-accurate alignment of every roof eave, column, stone step, timber bridge deck/railing, cliff rock, bamboo cluster, tree trunk, stone lantern, and chasm rim. Use Image 3 ONLY for fine Song-Ming Gongbi brushwork texture, mossy dark clay roof tiles, damp stonework, and restrained mineral pigment patina.
CRITICAL RULES:
- Match the EXACT layout, overall colors, luminance, and mossy hillside density of Image 1 so this tile stitches invisibly with its neighbors across the 2400x1400 map.
- Do NOT shift, resize, add, or remove any buildings, bridges, cliffs, trees, or roads from Image 1 & Image 2.
- Strict 35-degree orthographic projection, zero perspective convergence; all vertical walls/columns/lanterns strictly vertical.
- Soft warm upper-left sky light casting gentle lower-right shadows (sun_dir = [0.4557, -0.7547, 0.4719]). Calm mid-low luminance damp blue-grey flagstones so 3D characters read sharply.
- Strictly NO static rain streaks, NO glare haze, NO people, NO characters, NO animals/wolves, NO text/calligraphy, NO red stamps, NO borders, NO UI.
```
