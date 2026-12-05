# 听雨镇手绘背景母版与拼接审核留痕（`final_src/review_notes.md`）

- **R0 选定风格基准**：`r0_style_04_jiangnan_rainwash.png`（工笔青绿润墨·江南雨后墙苔版）
- **R1 选定整镇构图**：`gen/composition_01.png`（SHA-256: `6074196b42a4a9cb…`）
- **R1 锁定光向**：`sun_dir = [0.4557, -0.7547, 0.4719]`
- **R2 首轮审核反馈（2026-12-05）**：得分 `4 / 5 / 4 / 5 / N/A / 4`，要求修正 ① 最左侧房屋重叠；② 南水渠水面优化。
- **R2 v2 最终入选分块清单（`1120×840` 原生 `4:3`，模型原生输出 `1200×896`）**：
  - `tile_r0_c0_v07.png`（解除西北双宅、镇西牌坊与竹丛重叠，封闭粉墙木门民居）
  - `tile_r0_c1_v01.png`
  - `tile_r0_c2_v02.png`
  - `tile_r1_c0_v03.png`（解除西南三栋临水民居屋檐粘连，重绘宋明苍碧水韵、灯影与工笔水纹）
  - `tile_r1_c1_v03.png`（统一石拱桥两侧苍碧水面与纤细水纹）
  - `tile_r1_c2_v04.png`（消除东侧乌篷船旁多边形黑影块，补充柔和竹影灯影与工笔水纹）
  - `tile_yaolu_hero_v01.png`（主审机位 `(1180, 700)` 中心整幅保护分块）
- **拼接与调色工具**：`tools/painted_bg/stitch_and_grade.py`（`id.png` 物体连通域整块保真 + 6 层拉普拉斯多频段融合 + 水渠全宽色相统调 + `apply_song_ming_lut(warmth=1.0, sat_scale=0.88)`）
- **对齐实测结果（`r2_alignment_report.json`）**：`overall_pass = true`，遮挡物边缘均值 `0.70 px`、P98 `4.00 px`，可行走边界偏差 `0.57 px`，门洞敞开 `true`，主街青石明度 `128.6 / 255`。
