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
 var skels: Array[Node] = model.find_children("*", "Skeleton3D", true, false)
 var sk: Skeleton3D = skels[0] as Skeleton3D
 var head_id: int = -1
 var spine_id: int = -1
 for n: int in range(sk.get_bone_count()):
  if sk.get_bone_name(n).ends_with("Head_0"):
   head_id = n
  if sk.get_bone_name(n).ends_with("Spine_0"):
   spine_id = n
 var forward: Vector3 = (sk.global_transform * sk.get_bone_global_rest(head_id)).origin - (sk.global_transform * sk.get_bone_global_rest(spine_id)).origin
 forward.y = 0
 forward = forward.normalized()
 var side: Vector3 = forward.cross(Vector3.UP).normalized()
 var floor_mesh: MeshInstance3D = MeshInstance3D.new()
 var plane: PlaneMesh = PlaneMesh.new()
 plane.size = Vector2(span*3, span*3)
 floor_mesh.mesh = plane
 floor_mesh.position.y = -0.001
 var floor_mat: StandardMaterial3D = StandardMaterial3D.new()
 floor_mat.albedo_color = Color(0.2,0.22,0.24)
 floor_mat.roughness = 1
 floor_mesh.material_override = floor_mat
 stage.add_child(floor_mesh)
 var grid: MeshInstance3D = MeshInstance3D.new()
 var lines: ImmediateMesh = ImmediateMesh.new()
 var grid_mat: StandardMaterial3D = StandardMaterial3D.new()
 grid_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
 grid_mat.albedo_color = Color(0.45,0.48,0.5)
 lines.surface_begin(Mesh.PRIMITIVE_LINES, grid_mat)
 for i: int in range(-12,13):
  var v: float = float(i)*span/8
  lines.surface_add_vertex(Vector3(v,0.001,-span*1.5))
  lines.surface_add_vertex(Vector3(v,0.001,span*1.5))
  lines.surface_add_vertex(Vector3(-span*1.5,0.001,v))
  lines.surface_add_vertex(Vector3(span*1.5,0.001,v))
 lines.surface_end()
 grid.mesh = lines
 stage.add_child(grid)
 for clip: StringName in player.get_animation_list():
  if str(clip) not in ["walk", "run"]:
   continue
  var length: float = player.get_animation(clip).length
  for step: int in range(24):
   player.play(clip)
   player.seek(length * float(step) / 24.0, true)
   player.pause()
   camera.position = center + side * fitted_height*2.5 + Vector3(0,h*0.02,0)
   camera.look_at(center)
   for frame: int in range(4):
    await process_frame
   await RenderingServer.frame_post_draw
   viewport.get_texture().get_image().save_png(output_dir+"/side_"+str(clip)+"_"+str(step)+".png")
 quit()
