extends SceneTree
var stage: Node3D
var camera: Camera3D
var viewport: SubViewport
var asset_path: String
var output_dir: String
func _initialize() -> void:
 call_deferred("run")
func run() -> void:
 var args: PackedStringArray = OS.get_cmdline_user_args()
 asset_path = args[0]
 output_dir = args[1]
 viewport = SubViewport.new()
 viewport.size = Vector2i(1024, 768)
 viewport.own_world_3d = true
 viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
 root.add_child(viewport)
 stage = Node3D.new()
 viewport.add_child(stage)
 var doc: GLTFDocument = GLTFDocument.new()
 var state: GLTFState = GLTFState.new()
 var err: Error = doc.append_from_file(asset_path, state)
 print("LOAD ", err)
 if err != OK:
  quit(1)
  return
 var model: Node3D = doc.generate_scene(state)
 stage.add_child(model)
 var env: WorldEnvironment = WorldEnvironment.new()
 env.environment = Environment.new()
 env.environment.background_mode = Environment.BG_COLOR
 env.environment.background_color = Color(0.13, 0.15, 0.17)
 env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
 env.environment.ambient_light_color = Color(0.86,0.9,1)
 env.environment.ambient_light_energy = 0.7
 env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
 stage.add_child(env)
 var light: DirectionalLight3D = DirectionalLight3D.new()
 light.rotation_degrees = Vector3(-35,-30,0)
 light.light_energy = 1.3
 stage.add_child(light)
 var fill: DirectionalLight3D = DirectionalLight3D.new()
 fill.rotation_degrees = Vector3(-20,140,0)
 fill.light_energy = 0.6
 stage.add_child(fill)
 camera = Camera3D.new()
 camera.projection = Camera3D.PROJECTION_ORTHOGONAL
 camera.size = 2.2
 stage.add_child(camera)
 var meshes: Array[Node] = model.find_children("*", "MeshInstance3D", true, false)
 var bounds: AABB
 var first: bool = true
 for node: Node in meshes:
  var mesh: MeshInstance3D = node as MeshInstance3D
  var aabb: AABB = mesh.global_transform * mesh.get_aabb()
  bounds = aabb if first else bounds.merge(aabb)
  first = false
 print("BOUNDS ",bounds)
 var center: Vector3 = bounds.get_center()
 var h: float = bounds.size.y
 var span: float = maxf(bounds.size.x, bounds.size.z)
 var fitted_height: float = maxf(h, span / (float(viewport.size.x) / float(viewport.size.y)))
 camera.size = fitted_height * 1.2
 var players: Array[Node] = model.find_children("*", "AnimationPlayer", true, false)
 for p: Node in players:
  print("ANIMATIONS ", (p as AnimationPlayer).get_animation_list())
 var player: AnimationPlayer = players[0] as AnimationPlayer if not players.is_empty() else null
 var skeletons: Array[Node] = model.find_children("*", "Skeleton3D", true, false)
 var sk: Skeleton3D = skeletons[0] as Skeleton3D
 var head_bone: int = -1
 var hip_bone: int = -1
 for i: int in range(sk.get_bone_count()):
  if sk.get_bone_name(i).ends_with("Head_0"):
   head_bone = i
  if sk.get_bone_name(i).ends_with("Spine_0"):
   hip_bone = i
 var forward: Vector3 = sk.global_transform * sk.get_bone_global_pose(head_bone).origin - sk.global_transform * sk.get_bone_global_pose(hip_bone).origin
 forward.y = 0.0
 forward = forward.normalized()
 var side: Vector3 = forward.cross(Vector3.UP).normalized()
 print("SIDE_FORWARD ", forward)
 var ground: MeshInstance3D = MeshInstance3D.new()
 var plane: PlaneMesh = PlaneMesh.new()
 plane.size = Vector2(4.0, 4.0)
 ground.mesh = plane
 var ground_material: StandardMaterial3D = StandardMaterial3D.new()
 ground_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
 ground_material.albedo_color = Color(0.10, 0.12, 0.14)
 ground.material_override = ground_material
 stage.add_child(ground)
 var grid: MeshInstance3D = MeshInstance3D.new()
 var lines: ImmediateMesh = ImmediateMesh.new()
 var line_material: StandardMaterial3D = StandardMaterial3D.new()
 line_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
 line_material.albedo_color = Color(0.28, 0.33, 0.37)
 lines.surface_begin(Mesh.PRIMITIVE_LINES, line_material)
 for i: int in range(-20, 21):
  var q: float = float(i) * 0.1
  lines.surface_add_vertex(Vector3(-2.0, 0.0005, q))
  lines.surface_add_vertex(Vector3(2.0, 0.0005, q))
  lines.surface_add_vertex(Vector3(q, 0.0005, -2.0))
  lines.surface_add_vertex(Vector3(q, 0.0005, 2.0))
 lines.surface_end()
 grid.mesh = lines
 stage.add_child(grid)
 for clip: StringName in ["walk", "run"]:
  var length: float = player.get_animation(clip).length
  for direction: int in [1, -1]:
   for step: int in range(48):
    player.play(clip)
    player.seek(length * float(step) / 48.0, true)
    player.pause()
    camera.position = center + side * float(direction) * fitted_height * 3.0 + Vector3(0, h * 0.01, 0)
    camera.look_at(center)
    for frame: int in range(4):
     await process_frame
    await RenderingServer.frame_post_draw
    viewport.get_texture().get_image().save_png(output_dir+"/side_"+str(clip)+"_"+str(direction)+"_"+str(step)+".png")
 quit()
