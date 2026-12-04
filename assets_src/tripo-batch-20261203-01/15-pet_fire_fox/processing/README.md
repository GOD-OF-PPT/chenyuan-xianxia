# Fire Fox accepted master recipe

Owner A adopted B's isolated, frozen candidate after independent review.
Accepted SHA-256: `3983e48a06dc9a98193f54f18459ca9e25805ab52575e736c4e0356eb986da6e`.
The master has 70718 triangles, 76213 vertices, **39 actual skin bones**, and
three embedded 4096-square PBR maps. Source: Tripo Studio H3.5 Preview Ultra,
80000 triangle cap, 4K PBR and Delight, Other automatic quadruped rig.

The untouched original Studio raw has 40 bones and SHA-256
`9eae4eda940775be0c3a3e147b4a404677f9b9bfaba123c95bd563e291dabf96`.
Seven incorrectly static neutral-bone vertices, in three coincident UV position
groups, receive matching normalized healthy neighboring weights. The now unused
unanimated neutral joint is removed and all references remapped. The corrected
39-bone intermediate is separately preserved with SHA-256
`a451819623c2ae49a1e94fbf660a6056fd598aa958cf01d5b4d80c0d62ddef39`.
A independently confirmed that POSITION, NORMAL, UV, indices, all embedded map
bytes, original AIGC and all remaining named bones' local TRS are unchanged.
Only these seven active weight vertices changed: 11262,11263,42487,42488,42489,
66172,66173. No empty bones were added.

The real rear chains differ. Left: bone23 hip → Limb0 knee → Limb1 hock → Limb2
toe. Right: Limb0 hip → Limb1 knee → Limb2 hock. A virtual right toe is computed
from the actual low sole vertices and retained ankle frame; it is a solver target,
not an extra skeleton joint. The anatomical knee plane/downward constraint and
complete ankle-descendant skin samples prevent the former above-back knee fold.
Eight sole-correction passes retain precise contacts. The recipe records the
actual chains and virtual target offsets in `../fox_candidate.animation_recipe.json`.

- idle, 4s: locally authored bind-pose breathing, head/tail motion and planted paws.
- walk, 0.866667s: Studio single-stride phase extracted from its 2.583333s source;
  secondary/body drift conditioned, actual foot XZ trajectories rebased at bind
  feet with 65% excursion, foot orientation and individual contacts corrected.
- run, 0.66s: independently authored spatial stance/swing trajectories, paired
  footfalls, torso flexion, limited paw roll and aerial intervals. Not a retimed walk.

Run `python processing/reproduce.py` from any working directory with Python 3,
NumPy, SciPy and Pillow installed. It reproduces original raw40 → corrected39 →
accepted39 in a temporary directory, checks all three SHA values, and writes a
reproduction receipt. Source and master are not overwritten. The original helper
package is fully retained under `../local_qa_B`; its historical replay script is
`../local_qa_B/processing/reproduce_assist15.py`.

A independently sampled 121 whole-mesh poses per clip: normalized valid weights,
zero unweighted vertices, no invalid data, zero endpoint RMS, positive minimum
vertex height (run minimum 1.96mm). B's independent 241-frame paw review shows
walk has 2–3 supports with no aerial phase; run has 18.75% aerial frames and each
paw has two contact transitions. Six front/back GIFs and four 48-phase ground-side
slow GIFs, tail tests, raw frames, rejected drafts and exact manifest hashes are
in local_qa_B. Actual Godot 4.6.1 Compatibility playback was inspected from both
sides and front/back. The large tail silhouette remains stable.

A local left-armpit fur edge stretches from 0.466mm to a maximum of 19.3mm. A's
18cm and B's 12cm closeups from multiple directions show continuous covered fur
and crease surfaces, without a black hole, detached piece or new isolated long
spike. This measured local deformation is retained explicitly; near-rigid behavior
of every edge is not claimed. Independent original-integrity, numerical and
closeup evidence is in `../local_qa_A`; B's full matching evidence is in local_qa_B.

The source, raw40, corrected39 and rejected A draft remain distinct. The QA ground
is not embedded in the GLB. This is a 4K master; runtime controller/collision,
terrain IK, secondary-motion physics, LOD and shipping texture budgets are separate.
