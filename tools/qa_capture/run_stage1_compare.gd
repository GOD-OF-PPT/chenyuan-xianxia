extends SceneTree
## QA-only Stage 1 base-mesh comparison runner (not shipped game code).
## Verified usage (from repo root):
##   STAGE1_OUT=/abs/out/dir MPFB2_GLB=/abs/mpfb2.glb XDG_DATA_HOME=/abs/isolated_xdg \
##     xvfb-run -a -s "-screen 0 1280x720x24" \
##     godot --path project --rendering-driver opengl3 -s "$(pwd)/tools/qa_capture/run_stage1_compare.gd"


func _init() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	await process_frame
	var base: String = ProjectSettings.globalize_path("res://").path_join("../tools/qa_capture").simplify_path()
	var worker: RefCounted = load(base + "/capture_stage1_basemesh_compare.gd").new()
	var code: int = await worker.run_capture(self)
	quit(code)
