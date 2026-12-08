# 《尘缘问道》项目进度与下一阶段交接文档（v0.9.1 · 2026-12-04 收官版）

- **目标仓库**：`GOD-OF-PPT/chenyuan-xianxia`（`https://github.com/GOD-OF-PPT/chenyuan-xianxia`）
- **当前主干基线**：`origin/main` @ `49c6433`（PR #45 / #46 / #47 / #48 已按分层顺序全部零冲突合入 `main`）
- **当前线上版本锁死预览（`origin/gh-pages` @ `855d3a06`，`window.__BUILD_TAG__ == "caa2b36a"`）**：
  - 第一章 WebGL2 完整试玩入口：`https://god-of-ppt.github.io/chenyuan-xianxia/?b=caa2b36a`
  - 实时 WebGL2 顾长青 & 26 项 3D 资产交互审查台：`https://god-of-ppt.github.io/chenyuan-xianxia/?viewer=gu&b=caa2b36a`
  - 顾长青 M2 量化对照与 60 FPS 动态回放页：`https://god-of-ppt.github.io/chenyuan-xianxia/gu-review.html?b=caa2b36a`
  - 第一章 24 项 3D 资产实机核验页：`https://god-of-ppt.github.io/chenyuan-xianxia/ch01-tripo24-review.html?b=caa2b36a`
- **正式验收报告**：`docs/reviews/gu-changqing-v0.9.0-remediation-report.md`

---

## 一、总体里程碑状态总览（截至 `main @ 49c6433`）

| 里程碑 / 闸门 | 范围概述 | 当前状态 | 真实核验证据 |
| :--- | :--- | :--- | :--- |
| **S0 – S4（第一章垂直切片基础工程）** | 三层架构、RTwP 战斗/凝时/五行破罡/奇门阵、3 连箱庭、炼丹/剑匣/叙事/音效、原子存档与 216 项四层 E2E | **已完成并合入 `main`** | `216/216 PASS`（含 4 张 Gate 3 样片与存档容错验证） |
| **Milestone M1（第一章 24 项 Tripo 3D 资产接入）** | 24 项 4K 母盘归档（PR #47 `eeac47a`，清理 21 MB 重复石桥母盘）+ 12 静态 / 12 骨骼运行时水密 LOD0+LOD1、碰撞/屋顶切隐/挂点/四足防带腿 | **已完成并合入 `main`**（PR #45 `6ace8e2` → PR #47 `eeac47a` → PR #48 `49c6433`） | **48/48 网格真水密且正有向体积**（`bnd=0, nm=0, deg=0, signed_vol>0`）；24/24 面数预算 `≤ 1.15×`（最大 `LOD0=1.130× / LOD1=1.111×`）；`verify_archive.py`（`python3 -O`）24/24、682 文件 0 错；`manifest_guard.py --check` 373/373 100% 通过 |
| **Milestone M2（顾长青 `v0.9.0 → v0.9.1` 专项返修 & PR #48 审查闭环）** | 灰模肩宽/锁骨/面部重塑、3D 眼睑零缝隙、15 指节握柄、拔纳剑 `u=0.34/0.78` $C^2$ 连续、全动作腕角与接地、马尾防穿插、双层衣摆、全量 Mipmap + 无损法线/ORM、实机 LOD 切换、QA 非零退出加固与 `gh-pages` 分片加载器修复 | **已完成并合入 `main`**（冻结构建 `caa2b36a`、正式报告 `6333500`、Web 加载器修复 `5f3b2b3`、`gh-pages` `855d3a06`） | `verify_m2_gu_quantitative_gate.gd` **0 失败通过**（肩宽/头高 `2.096×`、锁骨 `3.90°`、闭眼缝隙 `0.00 mm²`、`u=0.34/0.78` 跳变 `0.001 mm`、最大腕角 `≤ 60.94°`、最低点 `+0.62 mm`、马尾相交 `0`、`alpha=0` 差 `0 px`）；13 张 1080p 图版 + 5 组 60 FPS 动图人工目视复核通过；三端导出 Web 包体 **`84.52 MiB`**（含 js+html **`84.85 MiB < 85.00 MiB`**）；全量 **`216/216 PASS`**（`F15/F16` 分层复跑 `25/25 PASS`），正式存档零改动 |
| **Gate 5（外部真人盲测验收 · V1–V5 生死线）** | 邀请 5–8 名未参与开发的外部仙侠/RPG 玩家在 1920×1080 PC 键鼠下零口头指导独立通关第一章（`40-vertical-slice-plan.md` 第四节） | **尚未执行（下一阶段唯一硬阻断闸门）** | **未测不标已过**：在 V1–V5 全部达标前，严禁启动第二章（青云境）开发 |

---

## 二、已合入 PR 历史与交付清单

| PR | 分支 | 状态 | 合入提交 | 交付内容 |
| :--- | :--- | :--- | :--- | :--- |
| **#45** | `codex/gu-npr-base-mesh-pipeline` → `main` | **MERGED** | `6ace8e2` | 主角顾长青 Tripo H3.5 基础管线、着色器与提示词手册（含已合入的 PR #46 顾长青母盘 `a9753d2`） |
| **#46** | `codex/gu-changqing-3d-asset` → `main` | **MERGED** | `a9753d2` | 顾长青 4K 绑定母盘（随 PR #45 自动合入 `main`） |
| **#47** | `codex/tripo-24-assets-20261203` → `main` | **MERGED** | `eeac47a` | 纯 24 项 4K 母盘与溯源层（`715` 文件 / `0` 删除，清理 21 MB 重复石桥母盘、加固 `verify_archive.py`） |
| **#48** | `codex/integrate-ch01-24-tripo-assets` → `main` | **MERGED** | `49c6433` | 纯运行时接入 + 顾长青 M2 v0.9.1 + PR #48 审查闭环 + `chunk_manifest.json` 兼容性修复（`343` 文件，0 个原始 4K 母盘） |

- **历史遗留待清理**：旧草稿 [PR #44](https://github.com/GOD-OF-PPT/chenyuan-xianxia/pull/44)（`codex/micro-unit-art-refinement-v070`，v0.7.3 废弃方案）仍为 `OPEN`，其内容已被 PR #45/#48 完整替代，建议关闭以保持 PR 列表整洁。

---

## 三、下一阶段行动路线（严格按优先级执行）

### 优先级 P0（当前最高优先 · 解锁第二章的唯一硬闸门）：执行 Gate 5 外部真人盲测

依据 `docs/design/40-vertical-slice-plan.md` 第四节与 `AGENTS.md`，**严禁在 Gate 5 通过前启动第二章开发**：
1. **负责人先做线上实机冒烟签收**：
   - 打开 `https://god-of-ppt.github.io/chenyuan-xianxia/?viewer=gu&b=caa2b36a`（确认 `chunk_manifest.json` 修复后正常加载，抽查顾长青全动作与 26 项资产）及 `https://god-of-ppt.github.io/chenyuan-xianxia/?b=caa2b36a` 实玩一遍听雨镇 → 青岚山道 → 苍木古窟狼王战。
   - 如需离线原生包，可直接在 `main @ 49c6433` 运行 `bash tools/export_builds.sh` 生成 Windows/Linux/Web 三端测试包（或发布 GitHub Release 附带 Windows 压缩包供测试者下载，避免浏览器差异）。
2. **招募 5–8 名外部目标玩家开展零指导盲测**（1920×1080 PC 键鼠，目标净时长 75–120 分钟），记录并回收以下 5 项硬门槛：
   - **V1（完走与节奏）**：`≥ 80%` 在 75–135 分钟内通关，无卡死/迷路弃坑；
   - **V2（RTwP 斗法掌握）**：`≥ 80%` 主动使用 `Space` 凝时、`Tab+Q` 打断、五行破罡/相生连携、悬停加血或灵宠护主；
   - **V3（修真探索惊喜）**：`≥ 75%` 自主触发地摊捡漏 / 剑匣提纯 / 竹林劫修或山道契宠，理解无叹号《问道手札》；
   - **V4（叙事与人设记忆）**：`≥ 80%` 记住顾长青求仙执念、剑匣藏拙危机与章末灵髓抉择动因；
   - **V5（去塑料感审美分）**：5 分制盲评均值 `≥ 4.2 / 5.0`，且 `0` 例集中吐槽“页游拼贴塑料感”。
3. **落盘盲测报告与定向返修**：将反馈汇总至 `docs/reviews/gate5-blind-playtest-report.md`；凡未达标项必须先回改设计文档再定向修复，并找 3 名新玩家复测通过。

### 优先级 P1（工程基础设施加固 · 可在盲测筹备/回收间隙推进）

1. **接入 GitHub Actions CI 工作流（独立 `codex/ci-quality-gates` PR）**：
   - 补齐 PR #48 审查报告指出的“PR 无自动化 CI 检查”缺口：对每个 PR 自动运行 `python3 -O assets_src/tripo-batch-20261203-01/verify_archive.py`、`python3 tools/manifest_guard.py --check`、`python3 tools/run_all_checks.py --audit-quotas`、`python3 -O tools/qa_capture/compose_ch01_tripo24_plates.py` 拓扑/预算纯 Python 检查，以及无头 Godot 4.3 `verify_m2_gu_quantitative_gate.gd` + Tier 1/2 回归。
2. **打通一键发布 Release & `gh-pages` 自动化脚本**：
   - 将 `tools/export_builds.sh` + `stage_gh_pages_release.py`（已含 Node 分片自检与 `build_meta.json`）固化为可复现发版流程，确保每次发版前自动拦截 `chunk_manifest.json` 破坏、`< 85.00 MiB` 超限或链接缺失。
3. **关闭已过时的旧草稿 PR #44**，并按需规划 `1.28 GB` 原始母盘（`assets_src/tripo-batch-20261203-01/`）的长期存储方案（因超 GitHub 免费账号 `1 GB` LFS 配额，建议在确认 LFS 数据包扩容或外部对象存储后再迁移）。

### 优先级 P2（仅在 Gate 5 V1–V5 全部达标后解锁）

- 启动**第二章（青云境）设计先行与内容扩量**：严格遵守 `AGENTS.md` 13 项系统预算上限（仅在核心 8 项基础上按规划逐步解锁扩展 5 项），所有新机制先更新 `docs/design/` 并通过评审闸门后再进入工程开发与 Tripo 资产生产。

---

## 四、新会话一键续跑提示词（按需选用）

### 方案 A：补齐 GitHub Actions CI 与发布自检（P1）
```text
/goal 请阅读 `docs/reviews/progress-20261204-handoff.md` 与 `AGENTS.md`，从最新 `main` 切出独立分支 `codex/ci-quality-gates`，为仓库新增 GitHub Actions CI 工作流（自动执行 `verify_archive.py` (`python3 -O`)、`manifest_guard.py --check`、`run_all_checks.py --audit-quotas`、24 项 GLB 拓扑/预算/正体积审计及 Godot 4.3 无头量化与 Tier 1/2 回归），本地验证全部脚本通过后提交推送并创建 PR。
```

### 方案 B：回收 Gate 5 盲测反馈并做定向返修（P0）
```text
/goal 请阅读 `docs/reviews/progress-20261204-handoff.md`、`docs/design/40-vertical-slice-plan.md` 与本次外部真人盲测反馈，从最新 `main` 切出 `codex/gate5-playtest-fixes` 分支：先更新受影响的 `docs/design/` 文档，再按 V1–V5 指标逐项定位修复，跑通三端导出与 216 项 E2E 回归，落盘 `docs/reviews/gate5-blind-playtest-report.md` 并同步刷新 `origin/gh-pages`。
```
