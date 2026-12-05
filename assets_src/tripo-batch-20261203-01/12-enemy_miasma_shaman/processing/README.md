# Miasma Shaman master processing receipt

Source: Tripo Studio H3.5 Preview Ultra, 100000 triangle cap, 4K PBR plus Delight,
Mixamo human rig. The actual file has 94710 triangles, 65 bones and three embedded
4096-square PBR maps. Reference prompts and task identifiers are in ../prompts.json and ../provenance.json.
The original source mesh and original rigged export are preserved separately.

Local changes keep the four Studio clips idle/walk/run/slash, anchor Hips XZ to
bind position, smoothly close idle/walk/run endpoints over their final 0.20s or
quarter clip, and add a constant per-clip Hips Y offset to retain flat-ground
clearance. Vertical bounce/flight motion is retained. Offsets are recorded in
processing/ground_offsets.json. Geometry, UVs, maps, weights, skeleton, scale and
original AIGC information are retained. Slash remains its original one-shot.

Python 3 + NumPy, SciPy and Pillow: run processing/reproduce.py. It rebuilds in
an isolated temporary directory and checks byte-identical SHA without modifying
any master or evidence. Godot 4.6.1 Compatibility on Intel Mac imports all four
clips. qa_final.json samples 31 poses per clip; all weights/indices are valid,
no vertices are unweighted, all sampled lowest vertices are above 3.5mm, and
cyclic endpoint RMS is zero. Actual front/back poses of all four actions, full
open five-finger palms, mask/crown and garment views were inspected. No major
tears or detached crown appeared. The hand closeups preserve all five fingers.

This is a 4K master asset. Runtime controller/gameplay integration, terrain IK,
cloth/secondary-motion physics, and shipping LOD/texture variants are separate.

Raw SHA-256: 41444740758381c7a93eb2332d9cbf696524aa52f8d3340ce054e0e1812b0a37
Final SHA-256: efb565862a36c2b18fc897f65eb7139e97125718598573c9a06cc03b10b49e59
