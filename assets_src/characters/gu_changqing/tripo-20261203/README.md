# 顾长青 3D 母模来源

最终资产：`project/assets/models/characters/gu_changqing.glb`。

- `gu_changqing_source.glb`：Tripo H3.5 原始生成模型。
- `gu_changqing_rigged_raw.glb`：Mixamo 绑定和四段原地动画的原始导出。
- `reference_front.png`：实际用于 V2 建模的五指展开参考图。
- `prompts.json`：用户原始提示词与最终参考图编辑提示词。
- `provenance.json`：来源编号、参数、人工修整记录、文件哈希。
- `LICENSE.md`：平台权利依据及官方条款链接。
- `processing/`：本地调整与数值检查脚本（Python 3，依赖 numpy、scipy、Pillow）。

从仓库根目录确定性复现最终模型与剑招动画（依赖 Python 3 + numpy + Pillow、Blender 4.2.3 LTS 与 Godot 4.3）：

```sh
src=assets_src/characters/gu_changqing/tripo-20261203
out="${CHENYUAN_SCRATCH_DIR:-$HOME/.cache/chenyuan_scratch}"
mkdir -p "$out"
CHENYUAN_SCRATCH_DIR="$out" python3 -B "$src/processing/upgrade_gu_v3_blender.py"
godot --headless --audio-driver Dummy --path project --import
godot --headless --audio-driver Dummy --path project -s tools/build_gu_martial_anims.gd
python3 -B tools/manifest_guard.py --check
```

生成资产使用 Tripo Studio 网页操作，不依赖 CLI/API 密钥。原始文件可用于回滚；离线导出与后处理完整保留 GLB 中的 `Tripo` 与 `AIGC` 元数据标识。
