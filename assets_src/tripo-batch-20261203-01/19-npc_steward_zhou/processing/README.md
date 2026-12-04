# Reproduce Steward Zhou final

Python3.11, NumPy/SciPy/Pillow; no network. Originalraw SHA-256 `2ed918faa4e22950525cb0a0e35259f5b1519ff76060accf05703880afb8dd11`.

```sh
python3 processing/remove_lower_robe_arm_weights.py npc_steward_zhou_rigged_raw.glb npc_steward_zhou_weight_adjusted.glb
python3 processing/prepare_biped.py npc_steward_zhou_weight_adjusted.glb npc_steward_zhou.glb idle,walk 0.01335
```

Step1 removes erroneous arm/shoulder/hand influence only on lower robe in soft mask y<0.48,abs(x)<0.22 at originalscale; redistributes to existing non-arm influences. Step2 closes loops, fixes hipsXZ and adds0.01335m hipsY. Mesh/materials/skeleton/scale unchanged. Expected finalSHA-256 `68cb740013339548a2e9544c34c3ae982e43264d9b11656b3d1b76ea47e11015`.
