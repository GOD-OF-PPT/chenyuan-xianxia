# prop_yaolu_counter source QA receipt

SHA-256: 32ff29e64a090bf673fe8eb18f550590e74295e6ea263f9b9b2e3f75aa6409ee

Original Tripo Studio static master, H3.5 Preview, Ultra geometry, 80000 triangle
cap, 4K PBR, Delight enabled. No rig or animations were requested or generated.
The exact reference prompt, image/model task IDs, UI screenshots, original
download filename and all SHA-256 values are recorded in ../provenance.json and ../prompts.json.
Original WEBP reference bytes and decoded PNG are retained; no resizing is used.

The source GLB is byte-identical to the uniquely named Studio download. No mesh,
scale, orientation, textures or metadata were changed. The original provider
asset metadata is {"version":"2.0","generator":"Tripo"}; this static export has
no AIGC/ProduceID field. That absence is recorded honestly; no vendor metadata
has been fabricated or injected. Source/task identity is retained in the
separate receipt and UI evidence.

QA: Godot 4.6.1 Compatibility on Intel Mac imported the actual GLB and rendered
eight views: front/right/back/left/isometric/top/bottom/low support. Source
indices, all accessors, transforms and embedded image buffers are validated;
all geometry is finite and the mesh is below its face cap. Three 4096-square
base-color/metallic-roughness/normal maps are embedded. Skins and animations are
absent. Positional welding at1e-6 gives zero boundary and nonmanifold edges;
bottom-view inspection complements this numerical observation. These samples
do not claim every possible contact or runtime collision is verified.

Re-run structural QA with Python3, NumPy and Pillow:

  python processing/verify_source.py

It checks the frozen SHA before and after writing qa_reproduced.json. The source
is never rewritten. Render again using the isolated processing/project.godot
with Godot, render_eight.gd and an absolute source/output directory; keep new
QA output separate from the archived original evidence.

Target dimensions and LOD0/LOD1 budgets are downstream integration contracts.
The source keeps the provider's normalized native scale; no target scaling,
LOD, collision or gameplay hookup has been implemented or claimed here.

Visual review: broad aged elm cabinet with regular square drawer fronts and
brass ring pulls, enclosed side/back/bottom faces. Exactly two lidded celadon
jars rest on the tabletop's left. The central balance has a base, upright,
crossbeam, suspended supports and two pans; folded herb packets are adjacent.
The bronze mortar and its pestle sit on the right. All accessories rest on the
table and the counter has a closed flat bottom, with no added display plinth,
people or writing. The observed back has decorative drawer-like relief; no
functional openable drawers or scale physics are claimed.
