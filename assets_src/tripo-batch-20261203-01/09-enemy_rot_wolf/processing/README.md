# Rot-Claw Demon Wolf master animation recipe

Source: Tripo Studio H3.5 Preview Ultra, 80000 triangle cap, 4K PBR plus Delight,
Other automatic quadruped rig. Actual geometry: 73590 triangles, three embedded
4096-square PBR maps, and **43 real skin bones**. Every original bone, weight,
mesh primitive, UV, texture and original AIGC field is retained. No empty bones
were added to match another creature. Original prompts and task IDs are in ../prompts.json and ../provenance.json.

Raw SHA-256: `917e2b010604852a50c0610aa0eb1ddc513a3771851a3eb5243da9a89d74e41c`.
Accepted candidate SHA-256: `96a7bb0ccfc62545312d8cf95129023ccfe7f90bfa0877f8bb64cefa42f2fcf2`.

The actual front ankle has sibling claw bone branches, not only the final named
Limb joint. The first local draft omitted these from sole sampling and global
mesh QA detected claw penetration. It is retained under rejected_v1. The final
author samples all descendants of each ankle and the independent contact check
uses all descendants of the complete named limb chain. The final global mesh
check remains separate, so unnamed claw branches cannot silently pass a partial
main-leg-only contact check. The extended recipe records the actual structure in
recipe_with_structure.json.

Animation provenance:

- idle (4s): locally authored breathing/head/tail and individual planted-paw IK.
- walk (0.866667s): one stride extracted from the Studio 2.583333s multi-stride
  source by limb-rotation autocorrelation (0.39096 degree RMS match); loop cleanup
  and individual complete-claw IK correction.
- run (0.8s): locally authored spatial stance/swing trajectories, analytic limb
  IK, paw roll, torso motion and aerial intervals. This is not a retimed walk.
  The real limb lengths and posture determine stride limits for this creature.

Run processing/reproduce.py with Python 3, NumPy, SciPy and Pillow to rebuild in
a temporary directory and verify the byte-identical final SHA. The 121-frame
whole-mesh QA per clip reports valid normalized weights, no unweighted vertices,
zero cyclic endpoint RMS and lowest global vertex at least 2.9mm above flat
ground. The independent 241-frame complete-claw review in contact_review_v2 has
two contact transitions per foot and 13.33% aerial frames in run; walk has no
aerial frames. Godot 4.6.1 Compatibility on Intel Mac rendered actual front/back
24-phase playback for all three clips plus 48-phase pure-side walk/run from both
sides. Continuous GIFs and contact sheets are in working_ik. The live mesh, long
front claws, back spines and tail were visually checked for large tears.

The flat ground/grid exists only in the QA renderer. This is a 4K master asset;
gameplay/controller integration, runtime terrain IK, secondary-motion physics,
runtime LODs and shipping texture-budget conversion are separate work.
