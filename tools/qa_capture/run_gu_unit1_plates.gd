extends SceneTree
## QA-only plate runner (not shipped game code).
## Verified usage (from repo root):
##   XDG_DATA_HOME=/abs/isolated_xdg godot --headless --path project --import
##   GU_QA_OUT=/abs/out/dir XDG_DATA_HOME=/abs/isolated_xdg xvfb-run -a -s "-screen 0 1920x1080x24" \
##     godot --path project --rendering-driver opengl3 -s "$(pwd)/tools/qa_capture/run_gu_unit1_plates.gd"
## Then compose: python3 tools/qa_capture/compose_gu_unit1_master_1to1.py --in-dir <out> --out <out>/gu_unit1_master_ab_1to1.png

const WORKER_DIR: String = "res://../tools/qa_capture"


func _init() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	var out_dir: String = OS.get_environment("GU_QA_OUT")
	if out_dir.is_empty():
		out_dir = OS.get_user_data_dir() + "/qa_gu_unit1"
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	root.content_scale_size = Vector2i(1920, 1080)
	await process_frame

	var base: String = ProjectSettings.globalize_path("res://").path_join("../tools/qa_capture").simplify_path()
	var studio_w: RefCounted = load(base + "/capture_gu_unit1_worker.gd").new()
	await studio_w.run_capture(self, out_dir)

	var gate3_w: RefCounted = load(base + "/capture_gate3_worker.gd").new()
	await gate3_w.run_capture(self, out_dir)

	print("ALL_GU_UNIT1_PLATES_DONE -> ", out_dir)
	quit(0)
