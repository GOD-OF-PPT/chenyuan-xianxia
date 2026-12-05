# Reproduce NPC elder final GLB

Input: `../npc_elder_rigged_raw.glb`

Input SHA-256: `d647d3d6d19c0c8c74bb1e10bf53cf2dbb55a725335597724a53158b0146f3a6`

Dependencies: Python 3.11, NumPy, SciPy, Pillow. The sibling `audit.py` provides GLB parsing/accessor helpers. No network or Tripo API is used.

Run from this asset directory:

```sh
python3 processing/prepare_biped.py npc_elder_rigged_raw.glb npc_elder.glb idle,walk 0.0091
```

Parameters: requested clips idle,walk; flat-ground hip Y offset +0.0091m at the original generated scale. Script fixes hips XZ to bind position and closes cyclic rotation/translation residuals over the last min(0.20s, quarter clip). Mesh, textures, weights, skeleton, scale are unchanged.

The archived script was executed with these parameters and reproduced final SHA-256 `2eab2ef17f07106887ca66f621fe94e86c32c7ef5dddbcf9565b143df7357fd7` byte-for-byte.
