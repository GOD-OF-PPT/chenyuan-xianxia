@tool
extends EditorScenePostImport
## TA-08 Tripo H3.5 GLB 导入后处理器（EditorScenePostImport）：
## 1. 将内嵌 4K 贴图降采样至 2048x2048 并封装为 PortableCompressedTexture2D（Lossy WebP 0.92），
##    既严禁向 project/assets/ 外泄未登记 .jpg/.png（保障 T1-F15-06），又将单角色 .scn 从 41 MiB 压缩至 ~6 MiB（保障 Web < 85 MiB 预算与 WebGL2 全端兼容）；
## 2. 自动为 idle / walk / run 固化 Animation.LOOP_LINEAR，slash 保持单次播放。

const MAX_RUNTIME_TEX_DIM: int = 2048


func _post_import(scene: Node) -> Object:
	if scene == null:
		return scene
	var tex_remap: Dictionary = {}
	_process_node_recursive(scene, tex_remap)
	return scene


func _to_portable_tex(orig: Texture2D, cache: Dictionary, quality: float) -> Texture2D:
	if orig == null:
		return null
	var rid_key: int = orig.get_instance_id()
	if cache.has(rid_key):
		return cache[rid_key] as Texture2D
	var img: Image = orig.get_image()
	if img == null or img.is_empty():
		return orig
	var work: Image = img.duplicate() as Image
	if work.is_compressed():
		work.decompress()
	if work.get_width() > MAX_RUNTIME_TEX_DIM or work.get_height() > MAX_RUNTIME_TEX_DIM:
		var scale_f: float = float(MAX_RUNTIME_TEX_DIM) / float(maxi(work.get_width(), work.get_height()))
		var nw: int = maxi(4, int(round(float(work.get_width()) * scale_f)))
		var nh: int = maxi(4, int(round(float(work.get_height()) * scale_f)))
		work.resize(nw, nh, Image.INTERPOLATE_LANCZOS)
	if not work.has_mipmaps():
		work.generate_mipmaps()
	var ptex: PortableCompressedTexture2D = PortableCompressedTexture2D.new()
	ptex.create_from_image(work, PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY, false, quality)
	cache[rid_key] = ptex
	return ptex


func _process_material(mat: Material, cache: Dictionary) -> void:
	if not (mat is BaseMaterial3D):
		return
	var bm: BaseMaterial3D = mat as BaseMaterial3D
	if bm.albedo_texture != null:
		bm.albedo_texture = _to_portable_tex(bm.albedo_texture, cache, 0.91)
	if bm.normal_texture != null:
		bm.normal_texture = _to_portable_tex(bm.normal_texture, cache, 0.94)
	if bm.orm_texture != null:
		bm.orm_texture = _to_portable_tex(bm.orm_texture, cache, 0.90)
	if bm.roughness_texture != null:
		bm.roughness_texture = _to_portable_tex(bm.roughness_texture, cache, 0.90)
	if bm.metallic_texture != null and bm.metallic_texture != bm.roughness_texture:
		bm.metallic_texture = _to_portable_tex(bm.metallic_texture, cache, 0.90)


func _process_node_recursive(n: Node, cache: Dictionary) -> void:
	if n is ImporterMeshInstance3D:
		var imi: ImporterMeshInstance3D = n as ImporterMeshInstance3D
		if imi.mesh != null:
			for si: int in range(imi.mesh.get_surface_count()):
				_process_material(imi.mesh.get_surface_material(si), cache)
	elif n is MeshInstance3D:
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi.mesh != null:
			for si: int in range(mi.mesh.get_surface_count()):
				_process_material(mi.mesh.surface_get_material(si), cache)
		for si2: int in range(mi.get_surface_override_material_count()):
			_process_material(mi.get_surface_override_material(si2), cache)
	elif n is AnimationPlayer:
		var ap: AnimationPlayer = n as AnimationPlayer
		for aname: String in ap.get_animation_list():
			var anim: Animation = ap.get_animation(aname)
			if anim == null:
				continue
			var low: String = aname.to_lower()
			if low.begins_with("idle") or low.begins_with("walk") or low.begins_with("run"):
				anim.loop_mode = Animation.LOOP_LINEAR
			elif low.begins_with("slash") or low.begins_with("attack"):
				anim.loop_mode = Animation.LOOP_NONE
	for ch: Node in n.get_children():
		_process_node_recursive(ch, cache)
