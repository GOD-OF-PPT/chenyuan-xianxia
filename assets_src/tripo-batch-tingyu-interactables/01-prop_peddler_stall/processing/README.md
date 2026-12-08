# prop_peddler_stall source QA receipt

SHA-256: d65144c00e8b341294a162b774fb4b8d8644b5ea2803f1746e4813a018d52c88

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

Visual review: the complete reed mat has a closed bottom, the muted crimson
cloth supports the low dark sword rack and jade bi-disc, the bronze blade is
visibly broken, exactly three tied bamboo-slip bundles sit on the mat, and the
celadon vase and bronze bell are grounded. The paper lantern hangs visibly from
the corner pole. Back/side/top views preserve those shapes; no separate street
floor, pedestal, human figure or floating lantern is present. Both free reference
variations are retained; task59ce3473 is the accepted image used for this mesh.
