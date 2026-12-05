# Rogue cultivator master processing receipt

Raw rig SHA-256: 0a937bb7435387963cd57a8caba12f5864fe96bfd35828504b6838d6368c876b
Final GLB SHA-256: f09caf7d67bb79df56975c3688592c7775f8aaeaf59c7bd6c3bec6b9ec48d952

Source: Tripo Studio H3.5 Ultra, 100000 triangle cap, 4K PBR + Delight,
Mixamo human rig. Reference prompts are in ../prompts.json; task identifiers and processing details are in ../provenance.json.
The final file retains all original mesh, skin weights, skeleton, maps and AIGC metadata.

Local changes: canonical idle/walk/run/slash selection; Hips XZ anchored to bind pose;
idle/walk/run endpoints smoothly closed over the last min(0.20s, quarter clip);
per-clip constant Hips Y offsets {'idle': 0.014, 'slash': 0.0198, 'walk': 0.015, 'run': 0.0237} to keep sampled soles above flat ground.
These offsets preserve each clip's vertical motion/flight; they do not implement terrain IK.

Reproduce from this directory with Python 3 plus NumPy, SciPy and Pillow:

`python reproduce.py`

Godot 4.6.1 Compatibility on Intel Mac imported all four clips. Numerical QA sampled
31 poses per clip, found zero invalid/unweighted vertices and closed endpoints,
and positive minimum ground clearance. Actual front/back action poses, full separated
five-finger hand closeups, mask/hat and garment views were inspected. Evidence is in
qa_final.json and qa_*.png/jpg. Source/raw/final are separately retained.

Master asset only: no controller integration, cloth simulation, secondary-motion physics,
runtime LOD or runtime texture-budget conversion is claimed.
