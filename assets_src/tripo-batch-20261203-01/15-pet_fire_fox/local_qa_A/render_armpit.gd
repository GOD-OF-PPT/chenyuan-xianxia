extends SceneTree
func _initialize() -> void:
 call_deferred("run")
func run() -> void:
 var args: PackedStringArray = OS.get_cmdline_user_args()
 var folder: String = args[0]
 var poses: Array = JSON.parse_string(FileAccess.get_file_as_string(folder+"/closeup_poses.json"))
 var viewport: SubViewport = SubViewport.new()
 viewport.size=Vector2i(768,768)
 viewport.own_world_3d=true
 viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
 root.add_child(viewport)
 var stage: Node3D=Node3D.new()
 viewport.add_child(stage)
 var document: GLTFDocument=GLTFDocument.new()
 var state: GLTFState=GLTFState.new()
 if document.append_from_file(folder+"/fox_candidate.glb",state)!=OK:
  quit(1)
  return
 var model: Node3D=document.generate_scene(state)
 stage.add_child(model)
 var environment: WorldEnvironment=WorldEnvironment.new()
 environment.environment=Environment.new()
 environment.environment.background_mode=Environment.BG_COLOR
 environment.environment.background_color=Color(.10,.12,.14)
 environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
 environment.environment.ambient_light_color=Color.WHITE
 environment.environment.ambient_light_energy=.85
 stage.add_child(environment)
 for angle: Vector3 in [Vector3(-30,-35,0),Vector3(-15,140,0)]:
  var light: DirectionalLight3D=DirectionalLight3D.new()
  light.rotation_degrees=angle
  light.light_energy=1.0
  stage.add_child(light)
 var camera: Camera3D=Camera3D.new()
 camera.projection=Camera3D.PROJECTION_ORTHOGONAL
 camera.size=.18
 stage.add_child(camera)
 var player: AnimationPlayer=model.find_children("*","AnimationPlayer",true,false)[0] as AnimationPlayer
 var material: StandardMaterial3D=StandardMaterial3D.new()
 material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
 material.albedo_color=Color(1,.05,.05)
 for pose: Dictionary in poses:
  player.stop()
  if not str(pose.clip).is_empty():
   player.play(str(pose.clip))
   player.seek(float(pose.time),true)
   player.pause()
  var point: Array=pose.center
  var center: Vector3=Vector3(point[0],point[1],point[2])
  var markers: Node3D=Node3D.new()
  stage.add_child(markers)
  for values: Array in pose.edge_points:
   var marker: MeshInstance3D=MeshInstance3D.new()
   var sphere: SphereMesh=SphereMesh.new()
   sphere.radius=.001
   sphere.height=.002
   marker.mesh=sphere
   marker.material_override=material
   marker.position=Vector3(values[0],values[1],values[2])
   markers.add_child(marker)
  var views: Array[Vector3]=[Vector3(-1,.1,1),Vector3(-1,0,-.2),Vector3(-.8,-.7,.6)]
  for index: int in range(views.size()):
   camera.position=center+views[index].normalized()*.6
   camera.look_at(center)
   for marked: bool in [false,true]:
    markers.visible=marked
    for frame: int in range(4):
     await process_frame
    await RenderingServer.frame_post_draw
    viewport.get_texture().get_image().save_png(folder+"/closeup_"+str(pose.name)+"_"+str(index)+("_marked" if marked else "")+".png")
  markers.queue_free()
 quit()
