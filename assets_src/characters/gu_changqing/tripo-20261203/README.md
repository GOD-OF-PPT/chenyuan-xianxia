# 顾长青 3D 母模来源

最终资产：`project/assets/models/characters/gu_changqing.glb`。

- `gu_changqing_source.glb`：Tripo H3.5 原始生成模型。
- `gu_changqing_rigged_raw.glb`：Mixamo 绑定和四段原地动画的原始导出。
- `reference_front.png`：实际用于 V2 建模的五指展开参考图。
- `prompts.json`：用户原始提示词与最终参考图编辑提示词。
- `provenance.json`：来源编号、参数、人工修整记录、文件哈希。
- `LICENSE.md`：平台权利依据及官方条款链接。
- `processing/`：本地调整与数值检查脚本（Python 3，依赖 numpy、scipy、Pillow）。

从仓库根目录复现最终模型，先安装上述离线处理依赖，再执行：

```sh
src=assets_src/characters/gu_changqing/tripo-20261203
python3 "$src/processing/adjust.py" "$src/gu_changqing_rigged_raw.glb" /tmp/gu-changqing-adjusted.glb
python3 "$src/processing/fix_back_weights.py" /tmp/gu-changqing-adjusted.glb /tmp/gu-changqing-back-fixed.glb
python3 "$src/processing/fix_ground.py" /tmp/gu-changqing-back-fixed.glb /tmp/gu-changqing-final.glb
python3 "$src/processing/audit_detail.py" /tmp/gu-changqing-final.glb /tmp/gu-changqing-qa.json
```

生成资产使用 Tripo Studio 网页操作，不依赖 CLI/API 密钥。原始文件可用于回滚；保留 GLB 中的 AI 生成标识。
