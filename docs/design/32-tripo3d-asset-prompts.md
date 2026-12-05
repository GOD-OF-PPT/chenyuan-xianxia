# 32 · 《尘缘问道》第一章 Tripo3D 高精度 3D 资产顺序生成提示词手册

- **文档版本**：v1.0（基于 2026-12-03 主角【顾长青】`00f3628` Tripo H3.5 成功投产参数固化）
- **适用范围**：第一章《青岚烟雨》（`ch01_qinglan`）除顾长青身体母模外的全部队友、首领、妖兽、灵宠、城镇 NPC、独立神兵法宝及核心地标建筑（共 4 大批次 24 项）
- **前置规范**：[`20-art-bible.md`](20-art-bible.md)（AB-10、AB-13） · [`30-tech-architecture-godot.md`](30-tech-architecture-godot.md)（TA-08） · [`31-content-pipeline.md`](31-content-pipeline.md)

---

## 0. 全局高精度生成铁律（务必每单照此勾选，保证一次过稿）

为复刻顾长青 `gu_changqing.glb`（`H3.5 Preview` · `94,416` 面 · `4K PBR` · 65 骨零粘连）的精度，所有资产在 **Tripo Studio 网页端（`studio.tripo3d.ai`）** 统一遵循以下两步法：

1. **第一步：先生成/精修单张正交参考底图（推荐 `GPT Image 2`）**
   - 画面中**只能有单个完整对象**（严禁一图多视角拼贴、严禁文字水印、严禁脚底圆盘底座）。
   - **所有双足人形角色必检三件事**：① 双臂斜向下 **45° 张开**远离躯干；② **双掌掌心正对镜头，五指伸直微张且指缝间留出清晰空气间隙**（严禁握拳、并指或侧面刀手）；③ 长袍/襦裙必须做成**前开襟 + 两侧高开衩**，清晰露出两条独立分开的腿与靴子，长发/马尾收在脑后不搭肩臂，**身上不带任何刀剑背篓**（器物单独生成挂载）。
   - **所有四足妖兽/灵宠必检两件事**：四条腿稳健分立留出清晰间隙，尾巴抬起或后伸且不贴靠后腿。
2. **第二步：3D 网格与绑骨导出参数**
   - **网格模型（Mesh Model）**：`H3.5 Preview`
   - **几何精度（Geometry）**：开启 **Ultra Geometry（超清几何）**，角色/建筑面数上限设 **`100,000`**（独立刀剑小器物设 **`50,000`**）
   - **贴图设置（Texture）**：开启 **`4K PBR`** + 开启 **`Delight`（去环境光烘焙）**
   - **绑骨与动作（Auto-Rig & Animate）**：
     - **人形 / 双足木傀**：选 **Mixamo Biped（65 骨）**，附带 `idle`、`walk`、`run`、`slash` 导出 `.glb`；
     - **四足妖兽 / 灵宠**：选 **Quadruped（四足兽骨）**，附带 `idle`、`walk`、`run` 导出 `.glb`；
     - **武器 / 法宝 / 建筑器物**：**不绑骨**，直接导出静态 `.glb`。
   - **溯源留档（遵守 `AGENTS.md`）**：每生成一个资产，顺手保留 `reference_front.png`、未绑骨 `*_source.glb` 与绑骨后 `.glb`，便于一键登记 `assets_src/` 与 `docs/asset-manifest.json`。

### 通用负面提示词（Negative Prompt，所有条目通用）
```text
anime, chibi, cartoon, stylized low-poly, collage, multiple views, turnaround sheet, split screen, text, watermark, signature, pedestal, stand, circular base, platform, floor slab, harsh cast shadows, neon fluorescent colors, glossy plastic skin, merged fingers, webbed fingers, mittens, fists, extra limbs, cropped feet, blurry texture
```

---

## 第一批（P0 · 最优先）：顾长青配套佩剑古宝 & 两位入队伙伴

> **生成目的**：第 `01–03` 项直接供给主角【顾长青】阶段 3 挂载背负剑鞘、右手执剑与本命剑匣；第 `04–07` 项配齐第一章三人主角小队（顾长青 + 沈清禾 + 裴照）。

### `#01` 顾长青佩剑 ·【青锋古剑】（独立武器，静态不绑骨）
- **建议文件名**：`wpn_gu_qingfeng_sword.glb`（目标目录：`project/assets/models/weapons/`）
- **参数**：`H3.5 Preview` · Ultra · `50,000` 面 · `4K PBR` + `Delight` · **不绑骨**
- **高精度英文提示词**：
```text
Single isolated 3D game weapon asset, orthographic front view of an ancient Chinese Song-Ming Wuxia straight double-edged Jian longsword standing vertically, full sword completely visible from pommel to sharp tip on a plain neutral middle-grey studio background. Forged dark Damascus-like cold steel lozenge-cross-section blade with subtle celadon-silver sheen and central fuller ridge, antique matte cast-bronze cloud-pattern crossguard and pommel cap, hilt wrapped in weathered dark charcoal cord over ray-skin. Crisp symmetrical hard-surface craftsmanship, realistic 4K PBR metal and cord micro-texture, soft even delight-friendly studio lighting, no scabbard, no hands, no stand, no aura effects, no text.
```

### `#02` 顾长青剑鞘 ·【乌木错铜古剑鞘】（独立背负器物，静态不绑骨）
- **建议文件名**：`wpn_gu_scabbard.glb`（目标目录：`project/assets/models/weapons/`）
- **参数**：`H3.5 Preview` · Ultra · `50,000` 面 · `4K PBR` + `Delight` · **不绑骨**
- **高精度英文提示词**：
```text
Single isolated 3D game prop asset, orthographic front view of an empty ancient Chinese Wuxia Jian sword scabbard standing vertically on a plain neutral middle-grey studio background. Octagonal dark matte lacquered ebony wood body, reinforced with weathered antique bronze throat locket, middle suspension band with two small side rings, and carved cloud-motif bronze chape at the bottom tip, subtle inlaid celadon jade medallion near the upper mount. Crisp symmetrical straight geometry matching a straight Jian blade, realistic 4K PBR wood grain and aged bronze patina, soft even studio lighting, no sword hilt inside, no straps floating loose, no stand.
```

### `#03` 顾长青本命古宝 ·【断玉剑匣】（独立背负法宝，静态不绑骨）
- **建议文件名**：`prop_gu_broken_jade_box.glb`（目标目录：`project/assets/models/props/`）
- **参数**：`H3.5 Preview` · Ultra · `60,000` 面 · `4K PBR` + `Delight` · **不绑骨**
- **高精度英文提示词**：
```text
Single isolated 3D game artifact asset, 3/4 front orthographic view of an ancient Chinese Xianxia rectangular wooden sword casket (Jianxia) standing upright on a plain neutral middle-grey studio background. Crafted from weathered dark aged-ebony wood with mortise-and-tenon antique bronze corner brackets and mechanical sliding clasps, the front panel inlaid with a fractured heirloom celadon-green jade tablet etched with faint ancient seal-script engravings. Authentic Song-Ming antiquarian craftsmanship, realistic 4K PBR dark wood, tarnished bronze, and translucent nephrite jade texture, soft even studio illumination, no straps, no glowing particles, no pedestal.
```

### `#04` 入队女主医修 ·【沈清禾】（65 骨人形 Biped 绑骨）
- **建议文件名**：`shen_qinghe.glb`（目标目录：`project/assets/models/characters/`）
- **参数**：`H3.5 Preview` · Ultra · `100,000` 面 · `4K PBR` + `Delight` · **Mixamo Biped 绑骨（`idle / walk / run / slash`）**
- **高精度英文提示词（内置五指分离与开衩分腿防粘连约束）**：
```text
Create ONE clean orthographic FRONT VIEW of a single 19-year-old Chinese Xianxia female herbalist healer character (Shen Qinghe), full body entirely visible from head to toe on a plain neutral middle-grey studio background, realistic PBR materials. Gentle resilient East Asian young woman face, clear warm eyes, natural arched eyebrows, raven-black hair neatly half-up in a Song-Ming bun secured with a carved celadon jade hairpin and wooden comb, remaining hair hanging cleanly down the upper back separate from shoulders and arms. Wearing a Song-Ming apothecary outfit in muted sage-celadon (#527368) and warm unbleached ramie-white (#DFD8C8) cross-collar knee-length tunic with narrow tailored cuffs wrapped in linen wrist-guards, a woven herbalist waist sash with small cloth medicine pouches flat against the waist; the tunic has wide open FRONT and SIDE splits clearly exposing dark slate-grey tapered trousers and ankle-high embroidered dark cloth boots so both legs are individually separated for rigging. Pose optimized for 3D auto-rigging: symmetrical 45-degree A-pose, both straight arms extended diagonally down and out clear of the torso, wrists rotated so BOTH PALMS FACE THE CAMERA, each hand showing five anatomically distinct straight gently-splayed fingers with clear air gaps between every finger and thumb. Soft even studio lighting, no basket, no needles, no weapon, no pedestal base, no collage.
```

### `#05` 沈清禾配套背篓 ·【青囊采药背篓】（独立背负道具，静态不绑骨）
- **建议文件名**：`prop_shen_herb_basket.glb`（目标目录：`project/assets/models/props/`）
- **参数**：`H3.5 Preview` · Ultra · `60,000` 面 · `4K PBR` + `Delight` · **不绑骨**
- **高精度英文提示词**：
```text
Single isolated 3D game prop, 3/4 front view of a traditional Chinese Song-Ming bamboo herbalist apothecary back-basket on a plain neutral middle-grey studio background. Finely woven weathered green-brown split bamboo frame with a small rolled straw rain-cover, filled neatly at the top with bundled medicinal green herbs, white snow-lotus buds, a small tied celadon ceramic medicine gourd on the side, and a rolled linen acupuncture needle scroll tucked into the side pocket. Crisp 4K PBR woven bamboo and botanical texture, soft even studio lighting, no loose shoulder straps hanging out, no ground base.
```

### `#06` 入队男二剑修 ·【裴照】（65 骨人形 Biped 绑骨）
- **建议文件名**：`pei_zhao.glb`（目标目录：`project/assets/models/characters/`）
- **参数**：`H3.5 Preview` · Ultra · `100,000` 面 · `4K PBR` + `Delight` · **Mixamo Biped 绑骨（`idle / walk / run / slash`）**
- **高精度英文提示词（内置五指分离与开衩分腿防粘连约束）**：
```text
Create ONE clean orthographic FRONT VIEW of a single 20-year-old noble Chinese Xianxia male sword prodigy (Pei Zhao of Qingyun Sect), full body entirely visible from head to toe on a plain neutral middle-grey studio background, realistic PBR materials. Tall lean athletic build, sharp proud handsome East Asian face, heroic upward sword-eyebrows, bright spirited eyes, jet-black hair tied high into a crisp topknot wearing a refined gilt-bronze cloud-motif hair crown, sleek ponytail hanging cleanly down the upper back clear of shoulders. Wearing an aristocratic Song-Ming martial swordsman tunic in warm alabaster-white (#E6E1D6) and slate-blue (#2E4B63) trim embroidered with subtle muted antique-gold (#C69B4B) cloud-scroll borders, structured shoulder seams, wide dark leather belt with gilt-bronze buckle, fitted white-and-bronze leather forearm bracers; knee-length tunic with clearly open FRONT and SIDE splits revealing dark charcoal martial trousers and tall black leather boots with subtle bronze toe-trim so both legs stand clearly apart for rigging. Pose optimized for 3D auto-rigging: symmetrical 45-degree A-pose, both straight arms extended diagonally down and out clear of the torso, wrists rotated so BOTH PALMS FACE THE CAMERA, each hand having five anatomically distinct straight gently-splayed fingers with generous air gaps from base to fingertip. Soft even studio lighting, no sword, no weapon, no cape, no pedestal base, no collage.
```

### `#07` 裴照配套佩剑 ·【青云寒霜阔剑】（独立武器，静态不绑骨）
- **建议文件名**：`wpn_pei_frost_blade.glb`（目标目录：`project/assets/models/weapons/`）
- **参数**：`H3.5 Preview` · Ultra · `50,000` 面 · `4K PBR` + `Delight` · **不绑骨**
- **高精度英文提示词**：
```text
Single isolated 3D game weapon asset, orthographic front view of a noble Chinese Xianxia sect broad-bladed straight Jian sword standing vertically on a plain neutral middle-grey studio background. Polished pale frost-steel double-edged blade with subtle engraved cloud fuller, ornate gilt-bronze and carved white-jade cloud-wing crossguard, white-cord-wrapped grip with antique gold pommel and a short compact cinnabar-red silk cord knot at the pommel. Symmetrical crisp hard-surface geometry, realistic 4K PBR metal, jade, and silk cord texture, soft even studio illumination, no hands, no stand, no glowing particles.
```

---

## 第二批（P1 · 战斗全阵容）：第一章首领、四类怪物与双契约灵宠

### `#08` 第一章守关首领 ·【雾隐狼王】（四足 Quadruped 绑骨）
- **建议文件名**：`boss_mist_wolf_king.glb`（目标目录：`project/assets/models/enemies/`）
- **参数**：`H3.5 Preview` · Ultra · `100,000` 面 · `4K PBR` + `Delight` · **Quadruped 四足兽绑骨（`idle / walk / run`）**
- **高精度英文提示词**：
```text
Single full-body 3D game boss creature, clean 3/4 front-left studio view of a colossal ancient Chinese Xianxia dire wolf boss (Mist Wolf King, corrupted forest guardian) standing symmetrically on all four legs on a plain neutral middle-grey studio background. Massive muscular lupine anatomy covered in dense weathered silver-ash and dark slate-grey fur, gnarled mossy ancient wood bark armor plates and twisted stag-like wooden spirit-antler branches growing organically from its shoulders and upper back, subtle dark miasma-violet (#5A3352) veins along the wooden plates, fierce amber-jade eyes, bared fangs, heavy razor-clawed paws. Pose optimized for quadruped auto-rigging: neutral level standing posture, all four legs straight and clearly separated with visible air space between left and right legs, thick bushy tail extended backward clear of the hind legs. Realistic 4K PBR fur clumps, bark, moss, and bone detail, soft even studio lighting, no ground base, no smoke effects, no collage.
```

### `#09` 普通/召唤妖兽 ·【腐爪妖狼】（四足 Quadruped 绑骨，兼 `0.76×` 腐木幼狼）
- **建议文件名**：`enemy_rot_wolf.glb`（目标目录：`project/assets/models/enemies/`）
- **参数**：`H3.5 Preview` · Ultra · `80,000` 面 · `4K PBR` + `Delight` · **Quadruped 四足兽绑骨（`idle / walk / run`）**
- **高精度英文提示词**：
```text
Single full-body 3D game monster, clean 3/4 front-left studio view of a lean ferocious Chinese Xianxia corrupted timber wolf (Rot-Claw Demon Wolf) standing symmetrically on all four legs on a plain neutral middle-grey studio background. Gaunt sinewy wolf body with matted dark charcoal-grey and moss-green fur, jagged splintered deadwood thorns protruding along its spine, oversized gnarled dark wood-hardened front claws stained with muted purple-green swamp miasma, snarling muzzle. Pose optimized for quadruped auto-rigging: balanced standing pose, all four paws planted cleanly apart with clear separation between legs, tail angled back clear of hind legs. Realistic 4K PBR coarse fur and rotting bark texture, soft even studio lighting, no pedestal base, no collage.
```

### `#10` 精英人形敌 ·【黑衣劫修 / 蓑衣刀客】（65 骨人形 Biped 绑骨）
- **建议文件名**：`enemy_rogue_cultivator.glb`（目标目录：`project/assets/models/enemies/`）
- **参数**：`H3.5 Preview` · Ultra · `100,000` 面 · `4K PBR` + `Delight` · **Mixamo Biped 绑骨（`idle / walk / run / slash`）**
- **高精度英文提示词**：
```text
Create ONE clean orthographic FRONT VIEW of a single 30-year-old Chinese Wuxia outlaw bandit cultivator (Rogue Saber Cultivator), full body entirely visible from head to toe on a plain neutral middle-grey studio background, realistic PBR materials. Wearing a wide woven bamboo conical rain hat (Douli) tilted slightly so fierce scarred eyes remain visible, dark cloth lower-face mask, compact weathered palm-fiber rain shoulder-collar (Suoyi) trimmed short above the shoulders so upper arms are completely unobstructed, ragged charcoal-black (#26292B) cross-collar martial jacket with iron-studded leather belt and dark iron forearm guards; knee-length hem with wide open FRONT and SIDE splits exposing dark cloth leg-wraps and muddy straw-and-leather combat boots. Pose optimized for 3D auto-rigging: symmetrical 45-degree A-pose, both straight arms extended diagonally down and out clear of the torso and rain collar, wrists rotated so BOTH PALMS FACE THE CAMERA, five distinct straight gently-splayed fingers with clear air gaps on each hand, legs slightly apart. Soft even studio lighting, no saber, no weapon, no base, no collage.
```

### `#11` 劫修配套武器 ·【寒铁环首劫刀】（独立武器，静态不绑骨）
- **建议文件名**：`wpn_rogue_saber.glb`（目标目录：`project/assets/models/weapons/`）
- **参数**：`H3.5 Preview` · Ultra · `45,000` 面 · `4K PBR` + `Delight` · **不绑骨**
- **高精度英文提示词**：
```text
Single isolated 3D game weapon asset, orthographic front view of a rugged Chinese Wuxia ring-pommel heavy single-edged saber (Huanshou Dao) standing vertically on a plain neutral middle-grey studio background. Thick battle-worn dark forged iron blade with chipped fuller and honed steel cutting edge, heavy iron disc guard, handle wrapped in worn brown hemp cord ending in an iron ring pommel. Realistic 4K PBR forged iron and cord texture, soft even studio lighting, no hands, no stand.
```

### `#12` 远程法系敌 ·【瘴林毒巫】（65 骨人形 Biped 绑骨）
- **建议文件名**：`enemy_miasma_shaman.glb`（目标目录：`project/assets/models/enemies/`）
- **参数**：`H3.5 Preview` · Ultra · `100,000` 面 · `4K PBR` + `Delight` · **Mixamo Biped 绑骨（`idle / walk / run / slash`）**
- **高精度英文提示词**：
```text
Create ONE clean orthographic FRONT VIEW of a single gaunt Chinese Xianxia swamp-miasma shaman cultist, full body entirely visible from head to toe on a plain neutral middle-grey studio background, realistic PBR materials. Lean wiry build, wearing a carved weathered wood-and-bone half-mask crown over unkempt grey-black hair tied behind the neck, layered tattered ritual tunic in muted dark mulberry-purple (#5A3352) and moss-stained hemp linen adorned with dried wooden talisman tags and cord belt, bark-wrapped bracers; tunic has wide open FRONT and SIDE splits clearly separating both legs wrapped in dark linen shin-bindings and rough hide sandals. Pose optimized for 3D auto-rigging: upright symmetrical 45-degree A-pose, both straight arms extended diagonally down and out clear of the torso with no hanging sleeves blocking the armpits, wrists rotated so BOTH PALMS FACE THE CAMERA, five distinct straight gently-splayed fingers with clear air gaps on each hand. Soft even studio lighting, no staff, no weapon, no base, no collage.
```

### `#13` 毒巫配套武器 ·【盘藤腐骨巫杖】（独立武器，静态不绑骨）
- **建议文件名**：`wpn_shaman_staff.glb`（目标目录：`project/assets/models/weapons/`）
- **参数**：`H3.5 Preview` · Ultra · `50,000` 面 · `4K PBR` + `Delight` · **不绑骨**
- **高精度英文提示词**：
```text
Single isolated 3D game weapon asset, orthographic front view of a gnarled ancient Chinese Xianxia shamanic wood staff standing vertically on a plain neutral middle-grey studio background. Twisted dark bog-wood shaft bound with hemp cord, topped with interwoven deadwood roots cradling a rough-cut dull celadon-purple miasma crystal and small carved bone chimes. Crisp 4K PBR aged wood, bone, and mineral crystal texture, soft even studio lighting, no hands, no stand, no smoke.
```

### `#14` 重装精英敌 ·【守窟木傀】（65 骨双足构装体 Biped 绑骨）
- **建议文件名**：`enemy_wood_golem.glb`（目标目录：`project/assets/models/enemies/`）
- **参数**：`H3.5 Preview` · Ultra · `100,000` 面 · `4K PBR` + `Delight` · **Mixamo Biped 绑骨（`idle / walk / run / slash`）**
- **高精度英文提示词**：
```text
Create ONE clean orthographic FRONT VIEW of a single towering ancient Chinese Xianxia guardian wood-and-stone golem construct, full bipedal humanoid body entirely visible from head to toe on a plain neutral middle-grey studio background, realistic PBR materials. Broad powerful humanoid proportions constructed from interlocking petrified ancient camphor-tree trunks, twisted vine tendons, and moss-covered carved bluestone armor slabs, an engraved archaic bronze seal ring embedded in the center of the chest housing a muted celadon jade core, carved stone mask head with glowing celadon slit eyes. Pose optimized for bipedal auto-rigging: symmetrical 45-degree A-pose, clear neck, shoulder, elbow, hip, and knee joints, both heavy wooden arms extended diagonally down and out at 45 degrees clear of the torso, BOTH PALMS FACING THE CAMERA with five distinct articulated wooden fingers separated by clear air gaps, two sturdy pillar-like legs standing clearly apart. Soft even studio lighting, no weapon, no pedestal base, no collage.
```

### `#15` 火系契约灵宠 ·【青岚火狐】（四足 Quadruped 绑骨）
- **建议文件名**：`pet_fire_fox.glb`（目标目录：`project/assets/models/pets/`）
- **参数**：`H3.5 Preview` · Ultra · `80,000` 面 · `4K PBR` + `Delight` · **Quadruped 四足兽绑骨（`idle / walk / run`）**
- **高精度英文提示词**：
```text
Single full-body 3D game spirit pet, clean 3/4 front-left studio view of an agile Chinese Xianxia young spirit fire-fox (Qinglan Fire Fox) standing symmetrically on all four paws on a plain neutral middle-grey studio background. Graceful compact vulpine proportions, rich warm cinnabar-russet (#B84332) and ochre-gold (#D6A85A) soft fur with cream-white chest fur and dark tipped ears, a delicate antique-gold flame birthmark on its forehead, intelligent dark amber eyes, one large fluffy crimson-tipped tail held gracefully upward and backward completely clear of the hind legs. All four legs straight and clearly separated for quadruped auto-rigging. Realistic 4K PBR natural fur texture (not plastic, not cartoon), soft even studio lighting, no fire particles, no base, no collage.
```

### `#16` 水系契约灵宠 ·【玄甲灵龟】（四足 Quadruped 绑骨）
- **建议文件名**：`pet_spirit_turtle.glb`（目标目录：`project/assets/models/pets/`）
- **参数**：`H3.5 Preview` · Ultra · `80,000` 面 · `4K PBR` + `Delight` · **Quadruped 四足兽绑骨（`idle / walk / run`）**
- **高精度英文提示词**：
```text
Single full-body 3D game spirit pet, clean 3/4 front-left studio view of an ancient Chinese Xianxia mystic armored tortoise (Xuanjia Spirit Turtle) standing high on all four sturdy legs on a plain neutral middle-grey studio background. Domed heavy carapace crafted like dark slate-celadon stone and weathered bronze plates engraved with recessed Lo-Shu Bagua trigrams and water-wave patterns, wise ancient reptile head with short barbels, thick scaly dark-slate legs lifting the plastron well off the ground with clear separation between all four feet and a short tail clear at the back for quadruped rigging. Realistic 4K PBR stone-shell, bronze patina, and reptile scale texture, soft even studio lighting, no water splashes, no pedestal base.
```

---

## 第三批（P2 · 城镇烟火）：听雨镇三名常驻交互 NPC

### `#17` 城镇 NPC ·【听雨镇老樵夫】（65 骨人形 Biped 绑骨，兼染瘴樵夫）
- **建议文件名**：`npc_elder.glb`（目标目录：`project/assets/models/characters/`）
- **参数**：`H3.5 Preview` · Ultra · `90,000` 面 · `4K PBR` + `Delight` · **Mixamo Biped 绑骨（`idle / walk`）**
- **高精度英文提示词**：
```text
Create ONE clean orthographic FRONT VIEW of a single 60-year-old Chinese Song-Dynasty Jiangnan village woodcutter elder, full body entirely visible from head to toe on a plain neutral middle-grey studio background, realistic PBR materials. Lean weathered frame, kindly wrinkled East Asian face, salt-and-pepper grey beard and hair wrapped in a humble grey cotton headcloth. Wearing a patched coarse brown-hemp cross-collar short work tunic tied at the waist with a braided hemp rope, rolled sleeves with cloth wrist-wraps, knee-length open hem clearly exposing dark grey rolled trousers, hemp shin-wraps, and woven straw sandals. Symmetrical 45-degree A-pose for auto-rigging: arms straight and out at 45 degrees clear of torso, wrists rotated so BOTH PALMS FACE THE CAMERA, five distinct straight gently-splayed fingers with clear air gaps on each hand, legs slightly apart. Soft even studio lighting, no axe, no firewood bundle, no base, no collage.
```

### `#18` 城镇 NPC ·【游方摆摊散修】（65 骨人形 Biped 绑骨）
- **建议文件名**：`npc_peddler.glb`（目标目录：`project/assets/models/characters/`）
- **参数**：`H3.5 Preview` · Ultra · `90,000` 面 · `4K PBR` + `Delight` · **Mixamo Biped 绑骨（`idle / walk`）**
- **高精度英文提示词**：
```text
Create ONE clean orthographic FRONT VIEW of a single 36-year-old Chinese Xianxia wandering Taoist peddler cultivator, full body entirely visible from head to toe on a plain neutral middle-grey studio background, realistic PBR materials. Shrewd expressive East Asian face with a thin neat mustache, black hair tucked under a slate-blue Song-style Taoist cloth cap (Xiaoyao Jin). Wearing a road-worn slate-grey and faded celadon patchwork Taoist cross-collar tunic with fitted cuffs, leather waist belt hung tightly with a flat brass feng-shui compass disc and a string of antique copper coins flat against the hip; knee-length tunic with wide open FRONT and SIDE splits clearly exposing dark trousers and weathered cloth-and-leather travel boots. Symmetrical 45-degree A-pose for auto-rigging: straight arms out at 45 degrees clear of body, BOTH PALMS FACING THE CAMERA, five distinct straight gently-splayed fingers with clear air gaps, legs apart. Soft even studio lighting, no backpack, no handheld items, no base.
```

### `#19` 城镇 NPC ·【药庐周执事】（65 骨人形 Biped 绑骨）
- **建议文件名**：`npc_steward_zhou.glb`（目标目录：`project/assets/models/characters/`）
- **参数**：`H3.5 Preview` · Ultra · `90,000` 面 · `4K PBR` + `Delight` · **Mixamo Biped 绑骨（`idle / walk`）**
- **高精度英文提示词**：
```text
Create ONE clean orthographic FRONT VIEW of a single 45-year-old Chinese Song-Ming medical hall senior steward (Steward Zhou), full body entirely visible from head to toe on a plain neutral middle-grey studio background, realistic PBR materials. Dignified scholarly East Asian face with a neat three-strand dark goatee, wearing a structured black gauze scholar square cap (Fangjin). Dressed in a tailored deep ink-slate (#26383F) Song-Ming cross-collar scholar-steward robe (Zhiduo) with crisp off-white inner collar, tailored narrower sleeves, silk cord belt with a flat embroidered ledger pouch; the robe has high open FRONT and SIDE slits clearly separating dark charcoal trousers and black thick-soled cloth boots for clean leg rigging. Symmetrical 45-degree A-pose: straight arms extended diagonally down at 45 degrees clear of torso, BOTH PALMS FACING THE CAMERA, five distinct straight gently-splayed fingers with clear air gaps, legs apart. Soft even studio lighting, no abacus in hand, no base.
```

---

## 第四批（P3 · 三大箱庭核心地标与交互器物）：10 万面超清静态场景资产

> **生成目的**：替换听雨镇、青岚山道、苍木古窟中玩家高频近距离交互的石碑、丹炉与标志性宋明建筑，静态导出 `.glb`（**无需绑骨**，统一要求底部闭合平齐、不含大块多余地面托盘）。

### `#20` 全章核心地标 ·【引灵石碑】（静态超清器物）
- **建议文件名**：`prop_spirit_stele.glb`（目标目录：`project/assets/models/world/`）
- **参数**：`H3.5 Preview` · Ultra · `80,000` 面 · `4K PBR` + `Delight` · **不绑骨**
- **高精度英文提示词**：
```text
Single isolated 3D game environment landmark asset, 35-degree isometric 3/4 front view of an ancient Chinese Xianxia Song-Ming carved bluestone Spirit-Guiding Stele (2.8 meters tall) on a plain neutral middle-grey studio background. Weathered damp dark bluestone tablet crowned with intertwined carved stone hornless dragons (Chilong), central tablet face deeply chiselled with ancient seal-script talismanic grooves inlaid with softly luminous celadon-green jade mineral veins, resting securely on a carved stone lotus-petal Sumeru pedestal with subtle damp green moss in crevices and a flat watertight bottom edge. Realistic 4K PBR carved stone, moss, and jade texture, soft even studio lighting, no surrounding grass terrain slab, no floating particles.
```

### `#21` 药庐控火交互 ·【济世青铜丹炉】（静态超清器物）
- **建议文件名**：`prop_alchemy_cauldron.glb`（目标目录：`project/assets/models/world/`）
- **参数**：`H3.5 Preview` · Ultra · `80,000` 面 · `4K PBR` + `Delight` · **不绑骨**
- **高精度英文提示词**：
```text
Single isolated 3D game interactive prop, 35-degree isometric 3/4 front view of an ornate ancient Chinese Taoist three-legged bronze alchemy pill cauldron (Ding furnace, 1.8 meters tall) on a plain neutral middle-grey studio background. Heavy cast dark antique bronze belly embossed with archaic cloud-and-dragon relief patterns and verdigris patina in recessed grooves, two upright curved handles, three sturdy beast-mask cabriole legs resting on a compact octagonal bluestone hearth ring, topped with a pierced cloud-lattice conical bronze lid and a small arched fire-viewing vent on the lower front belly showing warm ember-red interior glow. Crisp symmetrical craftsmanship, 4K PBR bronze and stone texture, soft even studio lighting, no smoke plumes, no extra floor.
```

### `#22` 听雨镇核心主建筑 ·【济世药庐三开间正堂】（静态超清古建）
- **建议文件名**：`arch_yaolu_main_hall.glb`（目标目录：`project/assets/models/world/`）
- **参数**：`H3.5 Preview` · Ultra · `100,000` 面 · `4K PBR` + `Delight` · **不绑骨**
- **高精度英文提示词**：
```text
Single isolated 3D game building asset, 35-degree isometric 3/4 front view of a traditional Chinese Song-Ming Jiangnan medical hall main building (three-bay timber-and-masonry hall) completely visible on a plain neutral middle-grey studio background. Authentic whitewashed lime plaster side walls with damp rain-aged patina at the base, dark grey clay barrel-tiled gable-and-hip roof with graceful upturned eaves corners, dark lacquered timber columns on carved bluestone plinths, intricate wooden lattice doors and windows, a dark wood horizontal plaque above the central entrance, bundled drying medicinal herbs hanging neatly under the front eaves, resting on a low three-step bluestone foundation platform with a clean flat rectangular footprint. Realistic 4K PBR tile, timber, whitewash, and bluestone texture, soft even delight lighting, no trees attached, no street pavement outside the foundation.
```

### `#23` 听雨镇水巷组合 ·【江南单孔青石拱桥】（静态超清古建）
- **建议文件名**：`arch_stone_arch_bridge.glb`（目标目录：`project/assets/models/world/`）
- **参数**：`H3.5 Preview` · Ultra · `90,000` 面 · `4K PBR` + `Delight` · **不绑骨**
- **高精度英文提示词**：
```text
Single isolated 3D game architectural asset, 35-degree isometric 3/4 view of a classic Chinese Song-Dynasty Jiangnan single-arch bluestone canal bridge completely visible on a plain neutral middle-grey studio background. Weathered interlocking grey bluestone blocks with damp moss along mortar joints, gentle stepped stone deck flanked by low carved stone balustrades with lotus-bud posts, semicircular stone arch ring with carved beast-head waterspout keystone at the crown, clean flat stone abutments at both ends. Realistic 4K PBR wet bluestone and moss texture, soft even studio lighting, no water plane attached, no surrounding riverbank terrain.
```

### `#24` 山道与古窟核心地标 ·【青岚山神破庙残殿】（静态超清古建）
- **建议文件名**：`arch_qinglan_ruined_temple.glb`（目标目录：`project/assets/models/world/`）
- **参数**：`H3.5 Preview` · Ultra · `100,000` 面 · `4K PBR` + `Delight` · **不绑骨**
- **高精度英文提示词**：
```text
Single isolated 3D game architectural asset, 35-degree isometric 3/4 front view of an abandoned ancient Chinese mountain shrine ruined hall (Qinglan Ruined Temple) completely visible on a plain neutral middle-grey studio background. Song-Ming timber-frame temple hall with weathered dark grey clay roof tiles partially weathered with moss, peeling faded dark-ochre timber columns, cracked lattice doors slightly ajar, moss-covered bluestone courtyard steps and broken stone incense brazier integrated on the front stone terrace, resting on a clean flat stone foundation base. Somber atmospheric Wuxia realism, 4K PBR aged wood, mossy stone, and tile texture, soft even studio lighting, no surrounding forest floor or trees.
```
