extends SceneTree
func _initialize() -> void:
 call_deferred("run")
func run() -> void:
 var args: PackedStringArray=OS.get_cmdline_user_args()
 var viewport: SubViewport=SubViewport.new()
 viewport.size=Vector2i(1024,768)
 viewport.own_world_3d=true
 viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
 root.add_child(viewport)
 var stage: Node3D=Node3D.new()
 viewport.add_child(stage)
 var document: GLTFDocument=GLTFDocument.new()
 var state: GLTFState=GLTFState.new()
 var code: Error=document.append_from_file(args[0],state)
 if code!=OK:
  print("IMPORT_ERROR ",code)
  quit(1)
  return
 var model: Node3D=document.generate_scene(state)
 stage.add_child(model)
 var env: WorldEnvironment=WorldEnvironment.new()
 env.environment=Environment.new()
 env.environment.background_mode=Environment.BG_COLOR
 env.environment.background_color=Color(.13,.15,.17)
 env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
 env.environment.ambient_light_color=Color(.92,.96,1)
 env.environment.ambient_light_energy=.85
 env.environment.tonemap_mode=Environment.TONE_MAPPER_FILMIC
 stage.add_child(env)
 for angle: Vector3 in [Vector3(-40,-30,0),Vector3(-20,140,0),Vector3(65,10,0)]:
  var light: DirectionalLight3D=DirectionalLight3D.new()
  light.rotation_degrees=angle
  light.light_energy=.8
  stage.add_child(light)
 var bounds: AABB
 var first: bool=true
 for n: Node in model.find_children("*","MeshInstance3D",true,false):
  var mesh: MeshInstance3D=n as MeshInstance3D
  var box: AABB=mesh.global_transform*mesh.get_aabb()
  bounds=box if first else bounds.merge(box)
  first=false
 assert(not first)
 var center: Vector3=bounds.get_center()
 var span: float=bounds.size.length()
 print("IMPORTED ",args[0]," BOUNDS ",bounds)
 var camera: Camera3D=Camera3D.new()
 camera.projection=Camera3D.PROJECTION_ORTHOGONAL
 camera.size=span*1.15
 stage.add_child(camera)
 var views: Array[Dictionary]=[
  {"name":"front","direction":Vector3(0,.06,1)},
  {"name":"right","direction":Vector3(1,.06,0)},
  {"name":"back","direction":Vector3(0,.06,-1)},
  {"name":"left","direction":Vector3(-1,.06,0)},
  {"name":"isometric","direction":Vector3(1.3,1.2,1.8)},
  {"name":"top","direction":Vector3(0,1,.001)},
  {"name":"bottom","direction":Vector3(0,-1,.001)},
  {"name":"low_support","direction":Vector3(-1,.015,1.5)}
 ]
 for index: int in range(views.size()):
  var direction: Vector3=views[index].direction
  camera.position=center+direction.normalized()*span*3
  camera.look_at(center,Vector3.FORWARD if absf(direction.normalized().y)>.99 else Vector3.UP)
  for frame: int in range(5):
   await process_frame
  await RenderingServer.frame_post_draw
  viewport.get_texture().get_image().save_png(args[1]+"/qa_"+str(index)+"_"+str(views[index].name)+".png")
 quit()
