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
 for clip: StringName in player.get_animation_list() if player != null else []:
  var length: float = player.get_animation(clip).length
  for step: int in range(24):
   player.play(clip)
   player.seek(length * float(step) / 24.0, true)
   player.pause()
   camera.position = center + Vector3(fitted_height*1.5, h*0.02, fitted_height*2.5)
   camera.look_at(center)
   for frame: int in range(4):
    await process_frame
   await RenderingServer.frame_post_draw
   viewport.get_texture().get_image().save_png(output_dir+"/qa_"+str(clip)+"_"+str(step)+".png")
   camera.position = center + Vector3(-fitted_height*1.5, h*0.02, -fitted_height*2.5)
   camera.look_at(center)
   for frame: int in range(4):
    await process_frame
   await RenderingServer.frame_post_draw
   viewport.get_texture().get_image().save_png(output_dir+"/qa_back_"+str(clip)+"_"+str(step)+".png")
 if player != null:
  player.stop()
 var skeletons: Array[Node] = model.find_children("*", "Skeleton3D", true, false)
 var skeleton: Skeleton3D = skeletons[0] as Skeleton3D if not skeletons.is_empty() else null
 if skeleton != null:
  skeleton.reset_bone_poses()
 for view: int in range(4):
  var angle: float = float(view) * PI / 2.0
  camera.position = center + Vector3(sin(angle)*fitted_height*2.0, h*0.04, cos(angle)*fitted_height*2.0)
  camera.look_at(center)
  for frame: int in range(4):
   await process_frame
  await RenderingServer.frame_post_draw
  viewport.get_texture().get_image().save_png(output_dir+"/qa_rest_"+str(view)+".png")
 quit()
