# 顾长青 3D 角色资产入库 · 2026-12-03

最终模型：[`project/assets/models/characters/gu_changqing.glb`](../../project/assets/models/characters/gu_changqing.glb)。SHA-256：`ab0574830fe8e1651f2197ea1d36baaf38f9fd099106f07a23a0c67942641c56`。

本次是已确认的 3D 母模入库，尚未接入游戏角色控制器，不替换现有游戏角色或镜头。

## 资产内容

| 项目 | 结果 |
|---|---|
| 生成模型 | Tripo Studio H3.5 Preview，超清几何，10 万面上限 |
| 实际几何 | 94,416 三角面，56,464 顶点 |
| 尺寸 | 站立高度 1.78 米 |
| 骨骼 | 65 根 Mixamo 命名骨骼，含手指 |
| 材质 | 基色、法线、金属/粗糙度，三张 4096×4096 贴图内嵌 GLB |
| 动作 | `idle` 15.333 秒、`walk` 2.333 秒、`run` 1.25 秒、`slash` 6.583 秒 |
| 来源 | [原始素材与处理方法](../../assets_src/characters/gu_changqing/tripo-20261203/README.md) |

在 Godot 的高级导入设置中，将 `idle`、`walk`、`run` 设置为线性循环，`slash` 作为单次动作；水平移动由后续游戏控制器驱动。GLB 本身不通用保存引擎的循环播放开关。

## 已完成的修整与验证

- 使用掌心朝前、五指展开的参考图重建，改善旧版手指粘连；重新制作前襟与侧开衩。
- 统一模型尺寸，移除跑步的水平起始偏移，平滑末尾 0.20 秒闭合循环。
- 平滑移除中央背部/马尾被误分配的双臂权重，保留头颈权重，调整 9,576 个顶点。
- 在髋部关键帧修正平地脚底轻微下穿，保留跑步腾空阶段。
- 已在本机 Godot 4.6.1、Intel Iris Plus、OpenGL Compatibility 中直接导入和渲染。项目声明版本为 Godot 4.3，本轮未用 4.3 编辑器复测。
- 已检查四面、双手近景、四段动作共 16 个可见关键姿态；另逐段采样 31 帧，共 124 帧：无非法骨骼索引、未加权顶点、非数值或整体飞点。权重和误差小于 0.000001。
- 跑步循环首尾顶点 RMS 为 0，行走/待机约 0.1 毫米；124 个采样姿态的最低脚底均不低于平地，最低约 0.74 毫米。

数值详情：[qa_final.json](gu-changqing-3d-20261203/qa_final.json)。

## 视觉证据

![四面图](gu-changqing-3d-20261203/qa_turnaround.jpg)

![手部改善](gu-changqing-3d-20261203/qa_hands_comparison.jpg)

[四段动作关键帧](gu-changqing-3d-20261203/qa_locomotion.jpg) · [行走预览](gu-changqing-3d-20261203/preview_walk.gif) · [跑步预览](gu-changqing-3d-20261203/preview_run.gif)。

## 验证边界

基础模型与骨骼动作检查不等于完整游戏集成或影视特写验收。皮肤、指甲、发丝仍是 AI 生成的简化游戏细节；衣摆和长发为基础线性蒙皮，没有独立物理模拟、二级摆动骨或面部表情骨骼。极端动作仍可能局部压缩或穿插。

挥砍为通用无武器动作，未验证持剑挂点、命中判定、动作混合、斜坡/台阶 IK 和目标游戏控制器。局部短边拉伸比仍可较高，不能仅凭数值检查退出成功认定所有视觉效果完美。

## 本次入库检查

- 最终文件与已验证导出逐字节一致，原始生成/绑定模型、参考图、提示词与权利依据完整保留。
- 扩展台账检查覆盖 `.glb`，验证未登记、文件篡改和源文件缺失会被拒绝。
- `python3 tools/manifest_guard.py --check`：与主分支整合后 309 项资产通过；`python3 -m unittest discover -s tests -p test_manifest_guard.py -v`：4 项通过。
- 对项目内 GLB 进行 Godot 4.6.1 无头导入：65 根骨骼和四段动画均通过断言。
- 从归档的原始绑定导出依次执行 `adjust.py`、`fix_back_weights.py`、`fix_ground.py`，结果与入库模型 SHA-256 完全一致。
- 已整合主分支 `bf04449`，保留其 308 项原有资产与 CP-02 原生程序化 3D 管线。全量 `tools/run_all_checks.py` 在此 Mac 上因硬编码 `/home/antigravity` 临时目录报 `OSError: Operation not supported`，未能启动；未将此项标为通过。
- [杠精审查] 通过：本次提交仅涉及角色资产与必要溯源/校验，不包含工作区既有 UI 修复和自动导入变更，不宣称已完成角色控制器接线或场景替换。
