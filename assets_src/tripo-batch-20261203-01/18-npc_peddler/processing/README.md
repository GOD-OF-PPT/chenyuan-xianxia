# Reproduce peddler final

Python3.11 + NumPy/SciPy/Pillow, no network. Original raw SHA-256 `5bdc231479cfc5c313ff7617f54e6f8290b0cffa5b46a37576dc6efa62eebc2c`.

```sh
python3 processing/smooth_peddler_hem_weights.py npc_peddler_rigged_raw.glb npc_peddler_weight_adjusted.glb
python3 processing/prepare_biped.py npc_peddler_weight_adjusted.glb npc_peddler.glb idle,walk 0.01309
```

First step changes only posterior knee/hem weights with a smooth mask and24 graph iterations; coincident UV-seam vertices get identical weights (1e-6m tolerance). Second closes cyclic seams, anchors hips XZ and raises hip Y0.01309m at original scale. Mesh/indices/materials/skeleton/scale unchanged. Both archived scripts were rerun to reproduce final SHA-256 `e668dda25fea8596fa223ab507628dd849fa7600fff4ca076d89a7d4039172f4` byte-for-byte.

The first smoothing experiment is preserved as v1_rejected because disconnected UV vertices developed visible fine cracks. It is not the accepted output. `candidate-qa/weight_comparison_v2.jpg` shows the accepted seam-aware result.
