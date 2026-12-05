# Corrupt medicine dregs bucket: connected second master

Final original Studio source SHA-256:
`14ccaa3cc6280b8c39fd6d3ac70afcff5a0141276d3a9694d3561ea81136a457`.

The canonical source is byte-identical to the new, uniquely named Studio download
`tingyu_A_prop_corrupt_sludge_barrel_attempt02_source.glb`.
It has 59544 triangles, 35146 vertices, three embedded4096-square PBR maps and no
skin or animation. No source geometry, texture, scale, orientation or metadata was
edited locally. The actual vendor metadata is retained and recorded in the receipt;
absent AIGC/ProduceID fields have not been fabricated.

The first Studio raw81a5... had three disconnected residue pieces and was rejected.
Its original source, reference, scripts, QA, model ID, hash and70-credit record are
fully preserved under rejected_attempt01. A second original copy is also retained
as prop_corrupt_sludge_barrel_attempt01_source.glb. It was never welded, trimmed,
deleted or used as the final master.

The reference was edited for free using GPT Image2.5 to connect every residue lobe
with visible thick organic congealed herbal residue, while keeping the tipped wood
bucket, cracked ceramic jar, stained cloth bundle, muted colors and composition.
No display platform or terrain patch was added as a bridge. The provider's edited
reference is a native1024×1024 WEBP; its original bytes and decoded PNG are retained,
without resizing. Exact original and editing prompts are separate in ../prompts.json and ../provenance.json.

- Original image task: d6a96e10-b8e8-4c01-b77b-389774f2b16d, free0.
- Accepted edited image task:43534e4e-c96a-4661-81a3-061da1ee36f0, free0.
- Rejected mesh task:bcba2034-c520-4a18-8aa9-11cd1500749e,70credits.
- Final mesh task:2b44ca6a-5619-49d1-9795-178ce7811e3d,70credits.

Both meshes used H3.5 Preview Ultra,60000 triangle cap,4K PBR and Delight. This
asset's actual model cost is140credits; the rework did not erase the first charge.

Final QA is bound to14cc... only. At a positional-weld tolerance of1e-6, all59544
triangles form **one connected component**, with zero boundary/nonmanifold edges.
All geometry, indices, accessor ranges, transforms and embedded image buffers pass.
Godot4.6.1 Compatibility on Intel Mac rendered eight real views: front/right/back/
left/isometric/top/bottom/low support. The bucket, cracked jar, cloth bundle and all
residue are connected and grounded; the bucket mouth remains visible, back and
underside are closed, the residue perimeter is organic and irregular, and no loose
fragment, human, smoke, neon color or separate display floor is present. First-
attempt images and QA are retained in rejected_attempt01; attempt02_qa holds the
new original rendered evidence. Root QA copies refer to the final same-byte master.

Run `python processing/verify_source.py` with Python3,NumPy,Pillow and SciPy. It
checks the final hash, reruns structure and connectivity, enforces one connected
component and zero boundary/nonmanifold edges, writes separate QA reports, then
checks the unchanged source hash again. Visual renderers and project.godot are
archived here for isolated reproduction into a separate output directory.

The source keeps its native normalized scale. Target dimensions0.88×0.58×0.78m
and runtime LOD budgets2400/850 are downstream handoff contracts; runtime scaling,
decimation, collision, physics and gameplay integration are not claimed here.
