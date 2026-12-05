# 听雨镇五项静态交互物母盘

已验收5/5项。每项目录含原始*_source.glb、参考图、实际提示词/任务/日期、许可、SHA及数值/八视图。运行`python3 verify_archive.py`验证来源文件完整性（标准库）；运行`python3 qa_tools/check_sources.py`复核GLB引用、面数、4K/PBR和静态属性（NumPy、Pillow）。

source字节未修改，保留原始Tripo元数据。若上游静态导出原无AIGC/ProduceID，按事实记缺失，不注入或伪造。delivery-manifest.json记录目标宽高深与LOD0/LOD1预算，供接入开发者制作运行时派生件。原始母盘不代表尺寸、LOD或游戏接线已经实施。
