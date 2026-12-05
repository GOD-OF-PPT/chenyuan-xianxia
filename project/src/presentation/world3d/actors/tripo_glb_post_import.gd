@tool
extends EditorScenePostImport
## TA-08 v0.9.1 Tripo H3.5 GLB 导入后处理器（EditorScenePostImport）：
## 1. 两阶段贴图预算闭环（Blender Stage-1 预缩放 1024/768/512 -> Godot Stage-2 PortableCompressedTexture2D：
##    Albedo 采用 1024/768/576/384 Lossy WebP，法线采用 normal_map=true + LOSSLESS（0.30× 限幅 160–320px）消除 4:2:0 色度子采样损伤，
##    ORM 采用 LOSSLESS（0.22× 限幅 128–224px）保护粗糙度/金属度通道，全量 25 项 3D 资产统一生成 Mipmaps 消除 17m 俯视闪烁，
##    保留表面格式标志与 LOD 的前提下剥离未使用 BlendShapes），保障全量 25 项 3D 资产打入后 Web 总包严格 < 85 MiB；
## 2. 自动为 idle / walk / run 固化 Animation.LOOP_LINEAR，slash / attack 保持单次播放。


func _resolve_tier_budget(src_path: String) -> Vector2:
	var low: String = src_path.to_lower()
	if low.ends_with("gu_changqing.glb"):
		return Vector2(1024.0, 0.70)
	if (
		low.contains("shen_qinghe.glb")
		or low.contains("pei_zhao.glb")
		or low.contains("boss_mist_wolf_king.glb")
		or low.contains("/arch_")
	):
		return Vector2(768.0, 0.65)
	if low.contains("/weapons/") or low.contains("/props/"):
		return Vector2(384.0, 0.62)
	return Vector2(576.0, 0.63)


func _post_import(scene: Node) -> Object:
	if scene == null:
		return scene
	var src_file: String = get_source_file()
	var tier: Vector2 = _resolve_tier_budget(src_file)
	var max_dim: int = int(tier.x)
	var base_q: float = tier.y
	var is_arch: bool = src_file.to_lower().contains("/arch_")
	var tex_remap: Dictionary = {}
	_process_node_recursive(scene, tex_remap, max_dim, base_q, is_arch)
	return scene


func _to_portable_tex(
	orig: Texture2D,
	cache: Dictionary,
	max_dim: int,
	quality: float,
	keep_mips: bool = true,
	is_normal_map: bool = false,
	lossless: bool = false
) -> Texture2D:
	if orig == null:
		return null
	var rid_key: String = "%d_%d_%d_%d_%d" % [
		orig.get_instance_id(),
		max_dim,
		1 if keep_mips else 0,
		1 if is_normal_map else 0,
		1 if lossless else 0,
	]
	if cache.has(rid_key):
		return cache[rid_key] as Texture2D
	var img: Image = orig.get_image()
	if img == null or img.is_empty():
		return orig
	var work: Image = img.duplicate() as Image
	if work.is_compressed():
		work.decompress()
	if work.get_width() > max_dim or work.get_height() > max_dim:
		var scale_f: float = float(max_dim) / float(maxi(work.get_width(), work.get_height()))
		var nw: int = maxi(4, int(round(float(work.get_width()) * scale_f)))
		var nh: int = maxi(4, int(round(float(work.get_height()) * scale_f)))
		work.resize(nw, nh, Image.INTERPOLATE_LANCZOS)
	if keep_mips:
		if not work.has_mipmaps():
			work.generate_mipmaps()
	elif work.has_mipmaps():
		work.clear_mipmaps()
	var ptex: PortableCompressedTexture2D = PortableCompressedTexture2D.new()
	var comp_mode: PortableCompressedTexture2D.CompressionMode = (
		PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS
		if lossless
		else PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY
	)
	ptex.create_from_image(work, comp_mode, is_normal_map, quality)
	cache[rid_key] = ptex
	return ptex


func _process_material(mat: Material, cache: Dictionary, max_dim: int, base_q: float, _is_arch: bool) -> void:
	if not (mat is BaseMaterial3D):
		return
	var bm: BaseMaterial3D = mat as BaseMaterial3D
	var norm_dim: int = clampi(int(round(float(max_dim) * 0.30)), 160, 320)
	var orm_dim: int = clampi(int(round(float(max_dim) * 0.22)), 128, 224)
	# Enable Mipmaps on ALL 3D assets (characters, beasts, weapons, props, landmarks) to eliminate 17m view shimmer.
	# Encode Normal maps with normal_map=true + LOSSLESS and ORM with LOSSLESS to eliminate 4:2:0 chroma subsampling damage.
	if bm.albedo_texture != null:
		bm.albedo_texture = _to_portable_tex(bm.albedo_texture, cache, max_dim, base_q, true, false, false)
	if bm.normal_texture != null:
		bm.normal_texture = _to_portable_tex(bm.normal_texture, cache, norm_dim, base_q, true, true, true)
	if bm.orm_texture != null:
		bm.orm_texture = _to_portable_tex(bm.orm_texture, cache, orm_dim, base_q, true, false, true)
	var orig_rough: Texture2D = bm.roughness_texture
	var orig_metal: Texture2D = bm.metallic_texture
	if orig_rough != null:
		bm.roughness_texture = _to_portable_tex(orig_rough, cache, orm_dim, base_q, true, false, true)
	if orig_metal != null:
		bm.metallic_texture = _to_portable_tex(orig_metal, cache, orm_dim, base_q, true, false, true)


func _strip_importer_blend_shapes(im: ImporterMesh) -> ImporterMesh:
	if im == null or im.get_blend_shape_count() == 0:
		return im
	var clean_im: ImporterMesh = ImporterMesh.new()
	clean_im.resource_name = im.resource_name
	for si: int in range(im.get_surface_count()):
		var prim: Mesh.PrimitiveType = im.get_surface_primitive_type(si)
		var arrs: Array = im.get_surface_arrays(si)
		var mat: Material = im.get_surface_material(si)
		var sname: String = im.get_surface_name(si)
		var sflags: int = im.get_surface_format(si)
		var lods: Dictionary = {}
		for li: int in range(im.get_surface_lod_count(si)):
			lods[im.get_surface_lod_size(si, li)] = im.get_surface_lod_indices(si, li)
		clean_im.add_surface(prim, arrs, [], lods, mat, sname, sflags)
	return clean_im


func _process_node_recursive(n: Node, cache: Dictionary, max_dim: int, base_q: float, is_arch: bool) -> void:
	if n is ImporterMeshInstance3D:
		var imi: ImporterMeshInstance3D = n as ImporterMeshInstance3D
		if imi.mesh != null:
			if imi.mesh.get_blend_shape_count() > 0:
				imi.mesh = _strip_importer_blend_shapes(imi.mesh)
				# Clear stale blend_shape weights on the ImporterMeshInstance3D so Godot's converter does not read out-of-bounds indices
				for prop_d: Dictionary in imi.get_property_list():
					var pname: String = str(prop_d.get("name", ""))
					if pname.begins_with("blend_shapes/"):
						imi.set(pname, null)
			for si: int in range(imi.mesh.get_surface_count()):
				_process_material(imi.mesh.get_surface_material(si), cache, max_dim, base_q, is_arch)
	elif n is MeshInstance3D:
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi.mesh != null:
			if mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).get_blend_shape_count() > 0:
				var am: ArrayMesh = mi.mesh as ArrayMesh
				var clean_am: ArrayMesh = ArrayMesh.new()
				clean_am.resource_name = am.resource_name
				for si0: int in range(am.get_surface_count()):
					var arr0: Array = am.surface_get_arrays(si0)
					var mat0: Material = am.surface_get_material(si0)
					var fmt0: int = am.surface_get_format(si0)
					clean_am.add_surface_from_arrays(am.surface_get_primitive_type(si0), arr0, [], {}, fmt0)
					clean_am.surface_set_name(si0, am.surface_get_name(si0))
					if mat0 != null:
						clean_am.surface_set_material(si0, mat0)
				mi.mesh = clean_am
			for si: int in range(mi.mesh.get_surface_count()):
				_process_material(mi.mesh.surface_get_material(si), cache, max_dim, base_q, is_arch)
		for si2: int in range(mi.get_surface_override_material_count()):
			_process_material(mi.get_surface_override_material(si2), cache, max_dim, base_q, is_arch)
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
		_process_node_recursive(ch, cache, max_dim, base_q, is_arch)
