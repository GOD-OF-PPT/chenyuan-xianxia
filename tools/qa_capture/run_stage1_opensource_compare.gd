extends SceneTree
## Entry script for Stage 1 Open-Source Realistic Wuxia QA capture (not formal game code).
## Run with XDG_DATA_HOME isolated, STAGE1_OS_OUT, OS_SHEATHED_GLB, OS_DRAWN_GLB set.

func _init() -> void:
	call_deferred("_go")


func _go() -> void:
	await process_frame
	var script_dir: String = (get_script() as Script).resource_path.get_base_dir()
	var w_script: GDScript = load(script_dir.path_join("capture_stage1_opensource_compare.gd")) as GDScript
	var worker: RefCounted = w_script.new()
	var code: int = await worker.call("run_capture", self)
	quit(code)
