# Mist Wolf King accepted animation recipe

Source: Tripo Studio H3.5 Preview Ultra mesh, 100,000 triangle cap, 4K PBR,
Delight, automatic Other quadruped rig. Full reference prompts, task identifiers,
failed provider attempts, source/raw hashes and paid credit history remain in
`../prompts.json` and `../provenance.json`. The mesh has 94,032 triangles and the skin has 41 bones.

Raw rig SHA-256: `1352b600728eca97da1aa8e9bcadddc74f37795712dcffc5863b21ad0707565c`.
Accepted GLB SHA-256: `4a1b6213e65d2480f33d3b9d02a64071e4c763b8adc532191037921dbe4162ec`.

All mesh primitives, skin weights, skeleton, UVs, embedded textures and original
AIGC metadata are retained. Locally authored animation tracks are disclosed:

- `idle`, 4 seconds: bind-pose breathing, head/tail motion and individual paw IK.
- `walk`, 0.866667 seconds: one actual stride extracted from the Studio 2.583333
  second multi-stride walk using limb rotation autocorrelation (0.367321 degree
  RMS match). Secondary nonlimb drift is loop conditioned and paws grounded.
- `run`, 0.8 seconds: independently authored spatial stance/swing trajectories,
  analytic two-link leg IK, paw roll, body flexion and explicit aerial intervals.
  Four footfall phases are 0, 0.12, 0.50, 0.62 with 0.28 stance duty; this is not
  a speed-scaled walk. Both idle and run start from the retained bind pose.

Python 3 with NumPy, SciPy and Pillow is sufficient to reproduce the exact GLB:
`python reproduce.py`. It builds in a temporary directory and compares the
accepted SHA without overwriting the master or source evidence.

`../qa_final.json` samples 121 frames per clip. `../working_ik/` contains the
accepted frozen candidate, 241-frame independent paw contact measurements,
contact plots, real Godot 4.6.1 Compatibility playback frames from both sides and
front/back, and slow-motion GIFs. Run contact fractions are 35.4–36.3% per foot
with two contact transitions each and 13.33% aerial frames. Walk always has
2–3 supporting paws. Numerical checks and visual playback complement each other;
they do not establish every possible runtime intersection or ground surface.

The rejected first animation draft and its evidence remain in `../rejected_v1/`.
Neither rejected draft nor QA ground/grid geometry belongs in the delivered GLB.
The renderers add flat ground only to the QA scene. This is a 4K master asset;
terrain adaptation, runtime secondary-motion/cloth physics, engine gameplay
integration, LODs and shipping texture-budget conversion are separate work.
