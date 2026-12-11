class_name TripoCharacterRig3D
extends Node3D
## 子系统 5（AB-13 / TA-08 v0.9.1）：第一章通用人形与主角【顾长青】骨骼、面部骨骼表情、单剑接触交接、全身接地剑术与视距 LOD 驱动器
## 1. 武器握持（Audit #1 & #7）：顾长青 1:1 真实米制挂载 `wpn_gu_qingfeng_sword.glb` 与 `wpn_gu_scabbard.glb`（15 指节逐指碰撞校准）；非顾持械角色采用角色专属握持偏移并按兵刃网格 AABB 动态标定刀尖挂点（裴照配背负剑鞘）；
## 2. 几何眼睑与独立眼球（Audit #2）：全三档 LOD 统一由独立面部骨骼（`Eyelid_Upper/Lower_L/R`、`Brow_L/R`、`MouthCorner_L/R`）与 `Eye_L/R` 眼球骨骼驱动微表情与视线，保障 OpenGL3/WebGL2 100% 一致；
## 3. 拔收剑接触帧单剑交接（Audit #3）：唯一可见佩剑节点，双手协调，严格在 `u_draw = 0.34` 零跳变切换父挂点并在 `u ∈ [0.78, 1.00]` 实施五次多项式 C² 连续出鞘补偿；
## 4. 全身接地三连剑与平滑解耦（Audit #4 & #5）：回放足底锁定烘焙剑招与跨状态快照混合，动态蒙皮底包钳制全 LOD 鞋底零下穿；
## 5. 辅助骨链与胶囊体防穿模（Audit #6）：弹簧阻尼驱动 `Ponytail_1..4` 与 `Hem_*_1..2`，实时对背部/剑鞘/双腿胶囊体执行多点防穿插约束（`Space` 凝时 100% 冻结）；
## 6. 实机视距分级 LOD（Audit #8）：按透视距离或正交焦点视距动态切换 `LOD0/LOD1(/LOD2)`，同步维护 `body_mesh_inst` 与挂载兵刃/背饰 LOD。

const GU_GLB_PATH: String = "res://assets/models/characters/gu_changqing.glb"
const GU_WUXIA_ANIMS_PATH: String = "res://src/presentation/world3d/actors/gu_wuxia_anims.res"
const SHEN_WUXIA_ANIMS_PATH: String = "res://src/presentation/world3d/actors/anims/shen_wuxia_anims.res"
const PEI_WUXIA_ANIMS_PATH: String = "res://src/presentation/world3d/actors/anims/pei_wuxia_anims.res"
const ENEMY_HUMANOID_ANIMS_PATH: String = "res://src/presentation/world3d/actors/anims/enemy_humanoid_anims.res"
const TRIPO_WPN_SWORD_PATH: String = "res://assets/models/weapons/wpn_gu_qingfeng_sword.glb"
const TRIPO_WPN_SCABBARD_PATH: String = "res://assets/models/weapons/wpn_gu_scabbard.glb"
const TRIPO_PROP_JADE_BOX_PATH: String = "res://assets/models/props/prop_gu_broken_jade_box.glb"
const GuRigCalibMod = preload("res://src/presentation/world3d/actors/gu_rig_calibration.gd")
const TripoWorldLoaderMod = preload("res://src/presentation/world3d/actors/tripo_world_asset_loader_3d.gd")

const HUMANOID_PROFILES: Dictionary = {
	"gu_changqing": {
		"glb": "res://assets/models/characters/gu_changqing.glb",
		"weapon": "wpn_gu_qingfeng_sword",
		"back_prop": "prop_gu_broken_jade_box",
		"is_gu": true,
		"peaceful_back_weapon": true,
		"standing_h": 1.78,
		"celadon_grade": 0.26,
		"outline_w": 0.0024,
	},
	"shen_qinghe": {
		"glb": "res://assets/models/characters/shen_qinghe.glb",
		"weapon": "",
		"back_prop": "prop_shen_herb_basket",
		"is_gu": false,
		"peaceful_back_weapon": false,
		"standing_h": 1.66,
		"celadon_grade": 0.14,
		"outline_w": 0.0024,
	},
	"pei_zhao": {
		"glb": "res://assets/models/characters/pei_zhao.glb",
		"weapon": "wpn_pei_frost_blade",
		"back_prop": "",
		"is_gu": false,
		"peaceful_back_weapon": true,
		"standing_h": 1.82,
		"celadon_grade": 0.10,
		"outline_w": 0.0025,
	},
	"enemy_rogue_cultivator": {
		"glb": "res://assets/models/enemies/enemy_rogue_cultivator.glb",
		"weapon": "wpn_rogue_saber",
		"back_prop": "",
		"is_gu": false,
		"peaceful_back_weapon": false,
		"standing_h": 1.78,
		"celadon_grade": 0.16,
		"outline_w": 0.0028,
	},
	"bamboo_rogue": {
		"glb": "res://assets/models/enemies/enemy_rogue_cultivator.glb",
		"weapon": "wpn_rogue_saber",
		"back_prop": "",
		"is_gu": false,
		"peaceful_back_weapon": false,
		"standing_h": 1.78,
		"celadon_grade": 0.16,
		"outline_w": 0.0028,
	},
	"enemy_miasma_shaman": {
		"glb": "res://assets/models/enemies/enemy_miasma_shaman.glb",
		"weapon": "wpn_shaman_staff",
		"back_prop": "",
		"is_gu": false,
		"peaceful_back_weapon": false,
		"standing_h": 1.74,
		"celadon_grade": 0.12,
		"outline_w": 0.0028,
	},
	"miasma_shaman": {
		"glb": "res://assets/models/enemies/enemy_miasma_shaman.glb",
		"weapon": "wpn_shaman_staff",
		"back_prop": "",
		"is_gu": false,
		"peaceful_back_weapon": false,
		"standing_h": 1.74,
		"celadon_grade": 0.12,
		"outline_w": 0.0028,
	},
	"enemy_wood_golem": {
		"glb": "res://assets/models/enemies/enemy_wood_golem.glb",
		"weapon": "",
		"back_prop": "",
		"is_gu": false,
		"peaceful_back_weapon": false,
		"standing_h": 2.26,
		"ground_offset_y": -0.016,
		"celadon_grade": 0.18,
		"outline_w": 0.0036,
	},
	"wood_golem": {
		"glb": "res://assets/models/enemies/enemy_wood_golem.glb",
		"weapon": "",
		"back_prop": "",
		"is_gu": false,
		"peaceful_back_weapon": false,
		"standing_h": 2.26,
		"ground_offset_y": -0.016,
		"celadon_grade": 0.18,
		"outline_w": 0.0036,
	},
	"npc_elder": {
		"glb": "res://assets/models/characters/npc_elder.glb",
		"weapon": "",
		"back_prop": "",
		"is_gu": false,
		"peaceful_back_weapon": false,
		"standing_h": 1.69,
		"celadon_grade": 0.12,
		"outline_w": 0.0024,
	},
	"npc_peddler": {
		"glb": "res://assets/models/characters/npc_peddler.glb",
		"weapon": "",
		"back_prop": "",
		"is_gu": false,
		"peaceful_back_weapon": false,
		"standing_h": 1.74,
		"celadon_grade": 0.14,
		"outline_w": 0.0024,
	},
	"npc_steward_zhou": {
		"glb": "res://assets/models/characters/npc_steward_zhou.glb",
		"weapon": "",
		"back_prop": "",
		"is_gu": false,
		"peaceful_back_weapon": false,
		"standing_h": 1.75,
		"celadon_grade": 0.16,
		"outline_w": 0.0024,
	},
	"npc_apothecary": {
		"glb": "res://assets/models/characters/npc_steward_zhou.glb",
		"weapon": "",
		"back_prop": "",
		"is_gu": false,
		"peaceful_back_weapon": false,
		"standing_h": 1.75,
		"celadon_grade": 0.16,
		"outline_w": 0.0024,
	},
}

const DRAW_CONTACT_U: float = 0.34
const DRAW_CLEAR_MOUTH_U: float = 0.78
const CROSSFADE_WINDOW_SEC: float = 0.16

static var _packed_cache: Dictionary = {}
static var _ground_hull_cache: Dictionary = {}
static var _char_sh_cached: Shader = null
static var _out_sh_cached: Shader = null
static var _eye_sh_cached: Shader = null

var actor_id: String = "gu_changqing"
var is_gu_hero: bool = true
var standing_height_m: float = 1.78
var _profile: Dictionary = {}

var glb_root: Node3D = null
var skeleton: Skeleton3D = null
var body_mesh_inst: MeshInstance3D = null
var lod_meshes: Array[MeshInstance3D] = []
var lod_tri_counts: Array[int] = []
var eyeballs_mesh_inst: MeshInstance3D = null
var anim_player: AnimationPlayer = null

var character_mat: ShaderMaterial = null
var outline_mat: ShaderMaterial = null
var eyeball_mat: ShaderMaterial = null
var extra_actor_mats: Array[ShaderMaterial] = []
var extra_outline_mats: Array[ShaderMaterial] = []

var spine_attach: BoneAttachment3D = null
var back_mount: Node3D = null
var scabbard_pivot: Node3D = null
var hand_r_attach: BoneAttachment3D = null
var hand_r_mount: Node3D = null
var hand_grip_socket: Node3D = null

var scabbard_mesh_node: Node3D = null
var dorsal_prop_node: Node3D = null
var sheathed_hilt_node: Node3D = null # Kept null (unified single sword_node prevents dual-sword bugs)
var weapon_mesh_node: Node3D = null   # Single unified weapon node
var weapon_tip_marker: Marker3D = null
var chest_vfx_marker: Marker3D = null

var _bone_idx_cache: Dictionary = {}
var _blend_shape_map_lod0: Dictionary = {}
var _blend_shape_map_lod1: Dictionary = {}
var _grip_quats: Dictionary = {}
var _rest_local_rots: Dictionary = {}
var _limb_hinge_local: Dictionary = {}
var _rest_foot_char_b: Dictionary = {}
var _anim_names: Dictionary = {"idle": "idle", "walk": "walk", "run": "run", "slash": "slash"}
var _has_wuxia_lib: bool = false
var _role_anim_lib: String = ""
var _loco_lean_rad: float = 0.0
var _turn_bank_rad: float = 0.0
var _prev_bank_yaw: float = 0.0
var _has_bank_yaw: bool = false
var _recent_action_hold_sec: float = 0.0
var is_talking_npc: bool = false

var _skel_to_char: Transform3D = Transform3D.IDENTITY
var _char_to_skel: Transform3D = Transform3D.IDENTITY
var _mesh_to_meter: float = 1.8146675
var _skel_scale: float = 1.8146675

## 外部控制开关（鉴赏台与实机通用，零 core_rules 侵入）
var has_gaze_target: bool = false
var gaze_target_world: Vector3 = Vector3.ZERO
var force_unsheathed_override: int = -1 # -1=按战斗态自动, 0=目标入鞘, 1=目标出鞘
var force_instant_pose: bool = false
var enable_pose_smoothing_filter: bool = false # Audit #5: 默认关闭常驻低通滤波，仅切换窗口混合
var expression_override: String = "auto"       # auto / neutral / blink_half / blink_closed / smile / combat_focus
var lod_override: int = -1                     # -1=按视距自动, 0=LOD0, 1=LOD1, 2=LOD2
var ground_offset_y: float = 0.0
var hit_dir_local: Vector3 = Vector3(0.0, 0.0, -1.0)
var _additive_shudder_t: float = -1.0
var _additive_shudder_dur: float = 0.18
var _additive_shudder_dir: Vector3 = Vector3(0.0, 0.0, -1.0)
var _combat_stance_active: bool = false
var hit_flash_tint: Vector3 = Vector3(0.42, 0.68, 0.70)
var _eq_weapon_accent_node: Node3D = null
var _eq_treasure_relic_node: Node3D = null
var _eq_pendant_jade_node: Node3D = null
var _eq_visual_clock: float = 0.0
var _eq_signature: String = ""


func trigger_upper_body_shudder(local_dir: Vector3 = Vector3(0.0, 0.0, -1.0), dur_sec: float = 0.18) -> void:
	_additive_shudder_t = 0.0
	_additive_shudder_dur = clampf(dur_sec, 0.10, 0.20)
	_additive_shudder_dir = local_dir.normalized() if local_dir.length_squared() > 0.001 else Vector3(0.0, 0.0, -1.0)


## 拔收剑连续可逆状态机（Audit #3：0.0=完全在鞘, 0.34=手柄接触交接帧, 0.78=剑尖出鲤口, 1.0=执剑护身）
var draw_progress_u: float = 0.0
var _last_solved_draw_u: float = -1.0
var _sword_in_hand_parent: bool = false
var _scabbard_rest_origin_m: Vector3 = Vector3(-0.105, 0.175, -0.155)
var _scabbard_rest_basis_m: Basis = Basis.IDENTITY

## 跨动作切换快照混合器（Audit #5：切换窗口外零滤波！）
var _pose_initialized: bool = false
var _last_output_rots: Array[Quaternion] = []
var _last_output_hips: Vector3 = Vector3.ZERO
var _from_snapshot_rots: Array[Quaternion] = []
var _from_snapshot_hips: Vector3 = Vector3.ZERO
var _prev_clip_id: String = ""
var _last_expr_override: String = "auto"
var _crossfade_elapsed: float = 1.0
var _crossfade_duration: float = CROSSFADE_WINDOW_SEC
var _has_prev_hand_char_q: bool = false
var _prev_hand_char_q: Quaternion = Quaternion.IDENTITY
var _prev_arm_char_q: Quaternion = Quaternion.IDENTITY
var _prev_hips_char_q: Quaternion = Quaternion.IDENTITY
var _hips_spin_accum_rad: float = 0.0
var _prev_anim_clock_xfade: float = -1.0
var _prev_clip_is_loop: bool = false

## 动态蒙皮极值底包采样缓存（覆盖 LOD0/LOD1/LOD2 足底/鞋尖/足跟/胫膝/下摆，根除跨帧率与切招下穿）
var _eyeball_tri_count: int = 0
var _hull_b0: PackedInt32Array = PackedInt32Array()
var _hull_b1: PackedInt32Array = PackedInt32Array()
var _hull_b2: PackedInt32Array = PackedInt32Array()
var _hull_b3: PackedInt32Array = PackedInt32Array()
var _hull_w0: PackedFloat32Array = PackedFloat32Array()
var _hull_w1: PackedFloat32Array = PackedFloat32Array()
var _hull_w2: PackedFloat32Array = PackedFloat32Array()
var _hull_w3: PackedFloat32Array = PackedFloat32Array()
var _hull_p0: PackedVector3Array = PackedVector3Array()
var _hull_p1: PackedVector3Array = PackedVector3Array()
var _hull_p2: PackedVector3Array = PackedVector3Array()
var _hull_p3: PackedVector3Array = PackedVector3Array()
var _hull_unique_bones: PackedInt32Array = PackedInt32Array()
var _hull_is_foot: PackedByteArray = PackedByteArray()
var _hull_foot_tags_ready: bool = false
var _idle_ref_cache: Dictionary = {} # ref_key -> Dictionary
var _active_idle_ref_key: String = ""
var _idle_lock_w: float = 0.0
var _cur_anim_state_for_clamp: String = "idle"
var _last_eff_sole_y_m: float = 0.0022

## 几何表情与眼球视线状态
var _life_clock: float = 0.0
var _blink_timer: float = 1.8
var _cur_blink_w: float = 0.0
var _cur_squint_w: float = 0.0
var _cur_brow_down_w: float = 0.0
var _cur_brow_up_w: float = 0.0
var _cur_smile_w: float = 0.0
var _cur_gaze_yaw: float = 0.0
var _cur_gaze_pitch: float = 0.0

## 马尾与四片开衩衣摆弹簧阻尼状态（Audit #6）
var _has_motion_hist: bool = false
var _prev_world_origin: Vector3 = Vector3.ZERO
var _prev_actor_yaw: float = 0.0
var _prev_hips_char: Vector3 = Vector3.ZERO
var _vel_char_smooth: Vector3 = Vector3.ZERO
var _yaw_rate_smooth: float = 0.0
var _ponytail_angles: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
var _ponytail_vels: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
var _hem_angles: Dictionary = {"Hem_Front": Vector2.ZERO, "Hem_Back": Vector2.ZERO, "Hem_SideL": Vector2.ZERO, "Hem_SideR": Vector2.ZERO}
var _hem_vels: Dictionary = {"Hem_Front": Vector2.ZERO, "Hem_Back": Vector2.ZERO, "Hem_SideL": Vector2.ZERO, "Hem_SideR": Vector2.ZERO}

## 实时审查与性能遥测只读属性（Audit #4, #5, #8）
var active_lod_level: int = 0
var active_triangle_count: int = 0
var left_foot_contact_world: Vector3 = Vector3.ZERO
var right_foot_contact_world: Vector3 = Vector3.ZERO
var left_foot_locked: bool = true
var right_foot_locked: bool = true
var pelvis_com_ground_world: Vector3 = Vector3.ZERO
var sword_tip_world: Vector3 = Vector3.ZERO
var sword_grip_world: Vector3 = Vector3.ZERO

## 运行时世界空间支撑足锚定 IK 状态（TA-09 / C1 / C8：仅在角色真实世界位移时启用，棚拍原地预览零干扰）
var _fl_prev_root_world: Vector3 = Vector3.ZERO
var _fl_has_hist: bool = false
var _fl_l_locked: bool = false
var _fl_r_locked: bool = false
var _fl_l_anchor_world: Vector3 = Vector3.ZERO
var _fl_r_anchor_world: Vector3 = Vector3.ZERO


static func is_available_for(p_sprite_id: String) -> bool:
	if not HUMANOID_PROFILES.has(p_sprite_id):
		return false
	var glb_p: String = str((HUMANOID_PROFILES[p_sprite_id] as Dictionary)["glb"])
	return ResourceLoader.exists(glb_p)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for lmi: MeshInstance3D in lod_meshes:
			if is_instance_valid(lmi) and lmi.mesh != null:
				for si: int in range(lmi.mesh.get_surface_count()):
					lmi.set_surface_override_material(si, null)
		if is_instance_valid(eyeballs_mesh_inst) and eyeballs_mesh_inst.mesh != null:
			for esi: int in range(eyeballs_mesh_inst.mesh.get_surface_count()):
				eyeballs_mesh_inst.set_surface_override_material(esi, null)
		if character_mat != null:
			character_mat.next_pass = null


func set_jade_box_visible(vis: bool) -> void:
	if dorsal_prop_node != null and is_instance_valid(dorsal_prop_node) and is_gu_hero:
		dorsal_prop_node.visible = vis
		_refresh_active_triangle_count()


func setup_gu_changqing() -> bool:
	return setup_humanoid("gu_changqing")


func setup_humanoid(p_sprite_id: String) -> bool:
	if not HUMANOID_PROFILES.has(p_sprite_id):
		return false
	actor_id = p_sprite_id
	_profile = HUMANOID_PROFILES[p_sprite_id] as Dictionary
	is_gu_hero = bool(_profile.get("is_gu", false))
	standing_height_m = float(_profile.get("standing_h", 1.76))
	var glb_path: String = str(_profile["glb"])

	var packed: PackedScene = null
	if _packed_cache.has(glb_path):
		packed = _packed_cache[glb_path] as PackedScene
	elif ResourceLoader.exists(glb_path):
		packed = load(glb_path) as PackedScene
		if packed != null:
			_packed_cache[glb_path] = packed
	if packed == null:
		return false

	glb_root = packed.instantiate() as Node3D
	if glb_root == null:
		return false
	glb_root.name = "HumanoidTripoRoot_" + p_sprite_id
	add_child(glb_root)

	_locate_rig_nodes(glb_root)
	if skeleton == null or body_mesh_inst == null:
		return false

	_cache_bone_indices()
	_cache_ground_hull_samples()
	if is_gu_hero:
		_cache_blend_shapes()
	_cache_animations()
	_apply_npr_wuxia_materials()
	_setup_bone_mounts_and_single_sword()

	ground_offset_y = float(_profile.get("ground_offset_y", 0.0))
	if glb_root != null:
		glb_root.position.y = ground_offset_y
	var has_wpn: bool = (weapon_mesh_node != null)
	var starts_sheathed: bool = bool(_profile.get("peaceful_back_weapon", false))
	draw_progress_u = 0.0 if (has_wpn and starts_sheathed) else 1.0
	if has_wpn:
		_attach_sword_to_parent(not starts_sheathed)
	force_instant_pose = true
	step_rig("idle", 0.0, 0.0, 1, 0.0, 1.0, 0.0, 0.0)
	force_instant_pose = false
	return true


func _locate_rig_nodes(root_n: Node) -> void:
	for n: Node in root_n.find_children("*", "Skeleton3D", true, false):
		skeleton = n as Skeleton3D
		break
	for n: Node in root_n.find_children("*", "AnimationPlayer", true, false):
		anim_player = n as AnimationPlayer
		break
	if anim_player != null:
		anim_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		anim_player.active = true

	var lod_map: Dictionary = {}
	_eyeball_tri_count = 0
	for n: Node in root_n.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi.mesh == null or mi.mesh.get_surface_count() == 0:
			continue
		if mi.name.begins_with("GuEyeballs"):
			eyeballs_mesh_inst = mi
			_eyeball_tri_count = TripoWorldAssetLoader3D._count_mesh_tris(mi.mesh)
		elif mi.name.contains("_LOD0"):
			lod_map[0] = mi
		elif mi.name.contains("_LOD1"):
			lod_map[1] = mi
		elif mi.name.contains("_LOD2"):
			lod_map[2] = mi
		elif not lod_map.has(0):
			lod_map[0] = mi

	lod_meshes.clear()
	lod_tri_counts.clear()
	for lv: int in [0, 1, 2]:
		if lod_map.has(lv):
			var lmi: MeshInstance3D = lod_map[lv] as MeshInstance3D
			lod_meshes.append(lmi)
			var tcnt: int = TripoWorldAssetLoader3D._count_mesh_tris(lmi.mesh)
			lod_tri_counts.append(tcnt)
	if not lod_meshes.is_empty():
		body_mesh_inst = lod_meshes[0]

	# Walk ALL parent Node3Ds up to glb_root so <Slug>_Meters scale is never missed!
	if skeleton != null:
		var acc_xf: Transform3D = Transform3D.IDENTITY
		var wn: Node = skeleton
		while wn != null and wn != self:
			if wn is Node3D:
				acc_xf = (wn as Node3D).transform * acc_xf
			if wn == glb_root:
				break
			wn = wn.get_parent()
		_skel_to_char = acc_xf
		_char_to_skel = acc_xf.affine_inverse()
		var sy: float = acc_xf.basis.get_scale().y
		if sy > 0.05:
			_skel_scale = sy
			_mesh_to_meter = sy


func _cache_ground_hull_samples() -> void:
	_hull_b0.clear()
	_hull_b1.clear()
	_hull_b2.clear()
	_hull_b3.clear()
	_hull_w0.clear()
	_hull_w1.clear()
	_hull_w2.clear()
	_hull_w3.clear()
	_hull_p0.clear()
	_hull_p1.clear()
	_hull_p2.clear()
	_hull_p3.clear()
	_hull_unique_bones.clear()
	if skeleton == null or lod_meshes.is_empty():
		return

	if _ground_hull_cache.has(actor_id):
		var c: Dictionary = _ground_hull_cache[actor_id] as Dictionary
		_hull_b0 = (c["b0"] as PackedInt32Array).duplicate()
		_hull_b1 = (c["b1"] as PackedInt32Array).duplicate()
		_hull_b2 = (c["b2"] as PackedInt32Array).duplicate()
		_hull_b3 = (c["b3"] as PackedInt32Array).duplicate()
		_hull_w0 = (c["w0"] as PackedFloat32Array).duplicate()
		_hull_w1 = (c["w1"] as PackedFloat32Array).duplicate()
		_hull_w2 = (c["w2"] as PackedFloat32Array).duplicate()
		_hull_w3 = (c["w3"] as PackedFloat32Array).duplicate()
		_hull_p0 = (c["p0"] as PackedVector3Array).duplicate()
		_hull_p1 = (c["p1"] as PackedVector3Array).duplicate()
		_hull_p2 = (c["p2"] as PackedVector3Array).duplicate()
		_hull_p3 = (c["p3"] as PackedVector3Array).duplicate()
		_hull_unique_bones = (c["ub"] as PackedInt32Array).duplicate()
		return

	skeleton.reset_bone_poses()
	var bcount: int = skeleton.get_bone_count()
	var rest_char_fk: Array[Transform3D] = []
	rest_char_fk.resize(bcount)
	for bi: int in range(bcount):
		rest_char_fk[bi] = _skel_to_char * _fk_skel_pose(bi)

	_apply_anatomical_down_pose()
	var down_char_fk: Array[Transform3D] = []
	down_char_fk.resize(bcount)
	for bi_d: int in range(bcount):
		down_char_fk[bi_d] = _skel_to_char * _fk_skel_pose(bi_d)
	skeleton.reset_bone_poses()

	var hs: float = clampf(standing_height_m / 1.78, 0.45, 1.50)
	var y_cutoff: float = 0.94 * hs
	var used_bones: Dictionary = {}

	var lower_bones: Dictionary = {}
	for lb_name: String in [
		"LeftFoot", "LeftToeBase", "RightFoot", "RightToeBase",
		"LeftLeg", "RightLeg", "Hem_Front_2", "Hem_Back_2", "Hem_SideL_2", "Hem_SideR_2",
	]:
		var lbi: int = _bidx(lb_name)
		if lbi >= 0:
			lower_bones[lbi] = true
	var dirs_ext: Array[Vector3] = [
		Vector3(0.0, -1.0, 0.0),
		Vector3(0.0, -0.5, 1.0),
		Vector3(0.0, -0.5, -1.0),
		Vector3(1.0, -0.5, 0.0),
		Vector3(-1.0, -0.5, 0.0),
		Vector3(0.7, -0.4, 0.7),
		Vector3(-0.7, -0.4, 0.7),
		Vector3(0.7, -0.4, -0.7),
		Vector3(-0.7, -0.4, -0.7),
	]

	# Scan all LODs for every humanoid (cached once per actor_id) so LOD0 soles/hems never dip below coarse LOD1
	var scan_lods: Array[MeshInstance3D] = lod_meshes
	for lmi: MeshInstance3D in scan_lods:
		if lmi == null or lmi.mesh == null or lmi.skin == null or lmi.mesh.get_surface_count() == 0:
			continue
		var sk: Skin = lmi.skin
		var bind_cnt: int = sk.get_bind_count()
		if bind_cnt <= 0:
			continue
		var bind_to_skel: PackedInt32Array = PackedInt32Array()
		bind_to_skel.resize(bind_cnt)
		var bind_poses: Array[Transform3D] = []
		bind_poses.resize(bind_cnt)
		for b_i: int in range(bind_cnt):
			var sb: int = sk.get_bind_bone(b_i)
			if sb < 0:
				sb = _bidx(sk.get_bind_name(b_i))
			bind_to_skel[b_i] = sb
			bind_poses[b_i] = sk.get_bind_pose(b_i)

		var arrs: Array = lmi.mesh.surface_get_arrays(0)
		if arrs.size() <= Mesh.ARRAY_WEIGHTS:
			continue
		var verts: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrs[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrs[Mesh.ARRAY_WEIGHTS]
		var vcnt: int = verts.size()
		if vcnt == 0 or bones.size() < vcnt * 4 or weights.size() < vcnt * 4:
			continue

		var sector_min_y: Dictionary = {}
		var sector_min_idx: Dictionary = {}
		var sector_ext_v: Dictionary = {}
		var sector_ext_idx: Dictionary = {}
		var foot_ext_val: Dictionary = {}
		var foot_ext_idx: Dictionary = {}
		var global_bot_y: Array[float] = []
		var global_bot_idx: Array[int] = []
		var down_bot_y: Array[float] = []
		var down_bot_idx: Array[int] = []

		for vi: int in range(vcnt):
			var raw_v: Vector3 = verts[vi]
			var cpos: Vector3 = Vector3.ZERO
			var dpos_y: float = 0.0
			var w_sum: float = 0.0
			var dom_sb: int = -1
			var dom_w: float = 0.0
			for k: int in range(4):
				var wk: float = weights[vi * 4 + k]
				if wk > 0.0001:
					var bk: int = bones[vi * 4 + k]
					if bk >= 0 and bk < bind_cnt:
						var sb_k: int = bind_to_skel[bk]
						if sb_k >= 0 and sb_k < bcount:
							if wk > dom_w:
								dom_w = wk
								dom_sb = sb_k
							var bp_v: Vector3 = bind_poses[bk] * raw_v
							cpos += (rest_char_fk[sb_k] * bp_v) * wk
							dpos_y += (down_char_fk[sb_k] * bp_v).y * wk
							w_sum += wk
			if w_sum <= 0.001:
				continue
			if absf(w_sum - 1.0) > 0.001:
				cpos /= w_sum
				dpos_y /= w_sum

			if dom_w >= 0.35 and lower_bones.has(dom_sb):
				for di_e: int in range(dirs_ext.size()):
					var sc_e: float = cpos.dot(dirs_ext[di_e])
					var ek_e: int = dom_sb * 16 + di_e
					if not foot_ext_val.has(ek_e) or sc_e > float(foot_ext_val[ek_e]):
						foot_ext_val[ek_e] = sc_e
						foot_ext_idx[ek_e] = vi

			if down_bot_y.size() < 20 or dpos_y < down_bot_y[down_bot_y.size() - 1]:
				var ins_d: int = down_bot_y.size()
				for gdi: int in range(down_bot_y.size()):
					if dpos_y < down_bot_y[gdi]:
						ins_d = gdi
						break
				down_bot_y.insert(ins_d, dpos_y)
				down_bot_idx.insert(ins_d, vi)
				if down_bot_y.size() > 20:
					down_bot_y.resize(20)
					down_bot_idx.resize(20)

			if cpos.y > y_cutoff:
				continue

			if global_bot_y.size() < 16 or cpos.y < global_bot_y[global_bot_y.size() - 1]:
				var ins_pos: int = global_bot_y.size()
				for gi: int in range(global_bot_y.size()):
					if cpos.y < global_bot_y[gi]:
						ins_pos = gi
						break
				global_bot_y.insert(ins_pos, cpos.y)
				global_bot_idx.insert(ins_pos, vi)
				if global_bot_y.size() > 16:
					global_bot_y.resize(16)
					global_bot_idx.resize(16)

			var side_i: int = 1 if cpos.x >= 0.0 else 0
			var y_band: int = 0 if cpos.y <= 0.16 * hs else (1 if cpos.y <= 0.42 * hs else (2 if cpos.y <= 0.68 * hs else 3))
			var cx_ref: float = 0.08 * hs if side_i == 1 else -0.08 * hs
			var ang_i: int = clampi(int(floor((atan2(cpos.z, cpos.x - cx_ref) + PI) / (TAU / 10.0))), 0, 9)
			var bkey: int = side_i * 64 + y_band * 12 + ang_i

			if not sector_min_y.has(bkey) or cpos.y < float(sector_min_y[bkey]):
				sector_min_y[bkey] = cpos.y
				sector_min_idx[bkey] = vi

			var ext_metric: float = Vector2(cpos.x - cx_ref, cpos.z).length() if y_band == 0 else (absf(cpos.z) - cpos.y * 0.28)
			if not sector_ext_v.has(bkey) or ext_metric > float(sector_ext_v[bkey]):
				sector_ext_v[bkey] = ext_metric
				sector_ext_idx[bkey] = vi

		var chosen_vi: Dictionary = {}
		for vi_m: Variant in sector_min_idx.values():
			chosen_vi[int(vi_m)] = true
		for vi_e: Variant in sector_ext_idx.values():
			chosen_vi[int(vi_e)] = true
		for vi_fe: Variant in foot_ext_idx.values():
			chosen_vi[int(vi_fe)] = true
		for vi_g: int in global_bot_idx:
			chosen_vi[vi_g] = true
		for vi_dn: int in down_bot_idx:
			chosen_vi[vi_dn] = true

		for sel_v: Variant in chosen_vi.keys():
			var svi: int = int(sel_v)
			var rv: Vector3 = verts[svi]
			var sb_arr: Array[int] = [0, 0, 0, 0]
			var w_arr: Array[float] = [0.0, 0.0, 0.0, 0.0]
			var p_arr: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
			var ws: float = 0.0
			for k2: int in range(4):
				var wk2: float = weights[svi * 4 + k2]
				var bk2: int = bones[svi * 4 + k2]
				if wk2 > 0.0001 and bk2 >= 0 and bk2 < bind_cnt:
					var sb2: int = bind_to_skel[bk2]
					if sb2 >= 0 and sb2 < bcount:
						sb_arr[k2] = sb2
						w_arr[k2] = wk2
						p_arr[k2] = bind_poses[bk2] * rv
						used_bones[sb2] = true
						ws += wk2
			if ws > 0.01:
				var inv_ws: float = 1.0 / ws
				_hull_b0.append(sb_arr[0]); _hull_b1.append(sb_arr[1]); _hull_b2.append(sb_arr[2]); _hull_b3.append(sb_arr[3])
				_hull_w0.append(w_arr[0] * inv_ws); _hull_w1.append(w_arr[1] * inv_ws); _hull_w2.append(w_arr[2] * inv_ws); _hull_w3.append(w_arr[3] * inv_ws)
				_hull_p0.append(p_arr[0]); _hull_p1.append(p_arr[1]); _hull_p2.append(p_arr[2]); _hull_p3.append(p_arr[3])

	for ub_v: Variant in used_bones.keys():
		_hull_unique_bones.append(int(ub_v))

	_ground_hull_cache[actor_id] = {
		"b0": _hull_b0.duplicate(), "b1": _hull_b1.duplicate(), "b2": _hull_b2.duplicate(), "b3": _hull_b3.duplicate(),
		"w0": _hull_w0.duplicate(), "w1": _hull_w1.duplicate(), "w2": _hull_w2.duplicate(), "w3": _hull_w3.duplicate(),
		"p0": _hull_p0.duplicate(), "p1": _hull_p1.duplicate(), "p2": _hull_p2.duplicate(), "p3": _hull_p3.duplicate(),
		"ub": _hull_unique_bones.duplicate(),
	}


func _cache_bone_indices() -> void:
	_bone_idx_cache.clear()
	_rest_local_rots.clear()
	if skeleton == null:
		return
	var bcount: int = skeleton.get_bone_count()
	_last_output_rots.resize(bcount)
	_from_snapshot_rots.resize(bcount)
	for bi: int in range(bcount):
		var rq: Quaternion = skeleton.get_bone_rest(bi).basis.get_rotation_quaternion()
		_rest_local_rots[bi] = rq
		_last_output_rots[bi] = rq
		_from_snapshot_rots[bi] = rq
		var raw_n: String = skeleton.get_bone_name(bi)
		_bone_idx_cache[raw_n] = bi
		_bone_idx_cache[raw_n.replace("_", ":")] = bi
		_bone_idx_cache[raw_n.replace(":", "_")] = bi
		if raw_n.begins_with("mixamorig_"):
			var su: String = raw_n.substr(10)
			_bone_idx_cache[su] = bi
			_bone_idx_cache["mixamorig:" + su] = bi
		elif raw_n.begins_with("mixamorig:"):
			var sc: String = raw_n.substr(10)
			_bone_idx_cache[sc] = bi
			_bone_idx_cache["mixamorig_" + sc] = bi

	if is_gu_hero:
		_grip_quats = GuRigCalibMod.compute_anatomical_hand_pose_quats(skeleton, _skel_to_char, "Right", "gu_sword")
	elif str(_profile.get("weapon", "")) != "":
		_grip_quats = GuRigCalibMod.compute_anatomical_hand_pose_quats(skeleton, _skel_to_char, "Right", "weapon_grip")
	else:
		_grip_quats = {}

	_limb_hinge_local = GuRigCalibMod.compute_limb_rest_hinge_axes(skeleton, _skel_to_char)
	_rest_foot_char_b.clear()
	for side_f: String in ["Left", "Right"]:
		var b_ft_r: int = _bidx(side_f + "Foot")
		if b_ft_r >= 0:
			_rest_foot_char_b[side_f] = (_skel_to_char * skeleton.get_bone_global_rest(b_ft_r)).basis.orthonormalized()


func _cache_blend_shapes() -> void:
	_blend_shape_map_lod0.clear()
	_blend_shape_map_lod1.clear()
	if lod_meshes.size() >= 1 and lod_meshes[0].mesh != null:
		for i: int in range(lod_meshes[0].get_blend_shape_count()):
			_blend_shape_map_lod0[lod_meshes[0].mesh.get_blend_shape_name(i)] = i
	if lod_meshes.size() >= 2 and lod_meshes[1].mesh != null:
		for i: int in range(lod_meshes[1].get_blend_shape_count()):
			_blend_shape_map_lod1[lod_meshes[1].mesh.get_blend_shape_name(i)] = i


func _bidx(bname: String) -> int:
	return int(_bone_idx_cache.get(bname, -1))


func _bname(bname: String) -> String:
	var bi: int = _bidx(bname)
	return skeleton.get_bone_name(bi) if (bi >= 0 and skeleton != null) else bname


func _cache_animations() -> void:
	_anim_names = {"idle": "", "walk": "", "run": "", "slash": ""}
	if anim_player == null:
		return
	for an: String in anim_player.get_animation_list():
		var low: String = an.to_lower()
		if low.begins_with("idle"):
			_anim_names["idle"] = an
		elif low.begins_with("walk"):
			_anim_names["walk"] = an
		elif low.begins_with("run"):
			_anim_names["run"] = an
		elif low.begins_with("slash"):
			_anim_names["slash"] = an

	if str(_anim_names["walk"]) == "" and str(_anim_names["idle"]) != "":
		_anim_names["walk"] = _anim_names["idle"]
	if str(_anim_names["run"]) == "" and str(_anim_names["walk"]) != "":
		_anim_names["run"] = _anim_names["walk"]

	_role_anim_lib = ""
	if is_gu_hero and ResourceLoader.exists(GU_WUXIA_ANIMS_PATH):
		var wlib: AnimationLibrary = load(GU_WUXIA_ANIMS_PATH) as AnimationLibrary
		if wlib != null:
			if not anim_player.has_animation_library("wuxia"):
				anim_player.add_animation_library("wuxia", wlib)
			_has_wuxia_lib = true
			_role_anim_lib = "wuxia"
	elif actor_id == "shen_qinghe" and ResourceLoader.exists(SHEN_WUXIA_ANIMS_PATH):
		var slib: AnimationLibrary = load(SHEN_WUXIA_ANIMS_PATH) as AnimationLibrary
		if slib != null:
			if not anim_player.has_animation_library("shen"):
				anim_player.add_animation_library("shen", slib)
			_role_anim_lib = "shen"
	elif actor_id == "pei_zhao" and ResourceLoader.exists(PEI_WUXIA_ANIMS_PATH):
		var plib: AnimationLibrary = load(PEI_WUXIA_ANIMS_PATH) as AnimationLibrary
		if plib != null:
			if not anim_player.has_animation_library("pei"):
				anim_player.add_animation_library("pei", plib)
			_role_anim_lib = "pei"
	elif (actor_id.contains("rogue") or actor_id.contains("shaman") or actor_id.contains("golem")) and ResourceLoader.exists(ENEMY_HUMANOID_ANIMS_PATH):
		var elib_all: AnimationLibrary = load(ENEMY_HUMANOID_ANIMS_PATH) as AnimationLibrary
		if elib_all != null:
			var pref_e: String = "rogue_" if actor_id.contains("rogue") else ("shaman_" if actor_id.contains("shaman") else "golem_")
			var flib: AnimationLibrary = AnimationLibrary.new()
			for an_e: StringName in elib_all.get_animation_list():
				if str(an_e).begins_with(pref_e):
					flib.add_animation(an_e, elib_all.get_animation(an_e))
			if not anim_player.has_animation_library("enemy"):
				anim_player.add_animation_library("enemy", flib)
			_role_anim_lib = "enemy"


func _apply_npr_wuxia_materials() -> void:
	if _char_sh_cached == null:
		_char_sh_cached = load("res://src/presentation/shaders_3d/npr_wuxia_character.gdshader") as Shader
	if _out_sh_cached == null:
		_out_sh_cached = load("res://src/presentation/shaders_3d/npr_wuxia_outline.gdshader") as Shader
	if _eye_sh_cached == null:
		_eye_sh_cached = load("res://src/presentation/shaders_3d/npr_wuxia_eyeball.gdshader") as Shader

	var use_humanoid_masks: bool = (actor_id != "enemy_wood_golem")
	outline_mat = ShaderMaterial.new()
	outline_mat.shader = _out_sh_cached
	outline_mat.set_shader_parameter("ink_color", Color(0.07, 0.09, 0.11, 1.0))
	outline_mat.set_shader_parameter("outline_width", float(_profile.get("outline_w", 0.0024)))
	outline_mat.set_shader_parameter("max_screen_px", 0.78)
	outline_mat.set_shader_parameter("mesh_to_meter", _mesh_to_meter)
	outline_mat.set_shader_parameter("is_humanoid_face_mask", use_humanoid_masks)

	character_mat = ShaderMaterial.new()
	character_mat.shader = _char_sh_cached
	character_mat.set_shader_parameter("mesh_to_meter", _mesh_to_meter)
	character_mat.set_shader_parameter("has_open_eyesocket", is_gu_hero)
	character_mat.set_shader_parameter("is_humanoid_mask", use_humanoid_masks)
	character_mat.set_shader_parameter("ink_celadon_grade", float(_profile.get("celadon_grade", 0.16)))
	character_mat.next_pass = outline_mat

	var orig_mat: Material = body_mesh_inst.get_active_material(0)
	if orig_mat == null and body_mesh_inst.mesh != null and body_mesh_inst.mesh.get_surface_count() > 0:
		orig_mat = body_mesh_inst.mesh.surface_get_material(0)
	if orig_mat is BaseMaterial3D:
		var bm: BaseMaterial3D = orig_mat as BaseMaterial3D
		if bm.albedo_texture != null:
			character_mat.set_shader_parameter("albedo_tex", bm.albedo_texture)
		if bm.normal_texture != null:
			character_mat.set_shader_parameter("has_normal_tex", true)
			character_mat.set_shader_parameter("normal_tex", bm.normal_texture)
		else:
			character_mat.set_shader_parameter("has_normal_tex", false)
		var orm_t: Texture2D = bm.orm_texture if bm.orm_texture != null else bm.roughness_texture
		if orm_t != null:
			character_mat.set_shader_parameter("has_orm_tex", true)
			character_mat.set_shader_parameter("orm_tex", orm_t)
		else:
			character_mat.set_shader_parameter("has_orm_tex", false)

	for i: int in range(lod_meshes.size()):
		var lmi: MeshInstance3D = lod_meshes[i]
		lmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for si: int in range(lmi.mesh.get_surface_count()):
			lmi.set_surface_override_material(si, character_mat)
		lmi.visible = (i == 0)

	if eyeballs_mesh_inst != null and eyeballs_mesh_inst.mesh != null:
		eyeball_mat = ShaderMaterial.new()
		eyeball_mat.shader = _eye_sh_cached
		var em_orig: Material = eyeballs_mesh_inst.get_active_material(0)
		if em_orig == null and eyeballs_mesh_inst.mesh.get_surface_count() > 0:
			em_orig = eyeballs_mesh_inst.mesh.surface_get_material(0)
		if em_orig is BaseMaterial3D:
			var ebm: BaseMaterial3D = em_orig as BaseMaterial3D
			if ebm.albedo_texture != null:
				eyeball_mat.set_shader_parameter("albedo_tex", ebm.albedo_texture)
			var eorm: Texture2D = ebm.orm_texture if ebm.orm_texture != null else ebm.roughness_texture
			if eorm != null:
				eyeball_mat.set_shader_parameter("orm_tex", eorm)
		eyeballs_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for esi: int in range(eyeballs_mesh_inst.mesh.get_surface_count()):
			eyeballs_mesh_inst.set_surface_override_material(esi, eyeball_mat)


func _spawn_static_prop_wrapper(key_or_path: String, wrap_name: String) -> TripoWorldAssetLoader3D:
	var inst: TripoWorldAssetLoader3D = TripoWorldLoaderMod.new()
	inst.name = wrap_name
	if inst.setup_static_asset(key_or_path, {"ground_ao_height": 0.0, "ground_ao_strength": 0.0, "is_actor_attachment": true}):
		return inst
	inst.free()
	return null


func _setup_bone_mounts_and_single_sword() -> void:
	var b_spine2: int = _bidx("Spine2")
	var b_rhand: int = _bidx("RightHand")
	var wpn_key: String = str(_profile.get("weapon", ""))
	var back_key: String = str(_profile.get("back_prop", ""))
	var peaceful_back: bool = bool(_profile.get("peaceful_back_weapon", false))

	# 1. Back Mount in exact 1:1 Character Meter Space (+X left, -X right, +Y up, +Z forward)
	if b_spine2 >= 0:
		spine_attach = BoneAttachment3D.new()
		spine_attach.name = "Spine2Attach"
		spine_attach.bone_name = _bname("Spine2")
		skeleton.add_child(spine_attach)

		back_mount = Node3D.new()
		back_mount.name = "BackMeterMount"
		var spine2_char_rest: Basis = (_skel_to_char * skeleton.get_bone_global_rest(b_spine2)).basis
		back_mount.transform = Transform3D(spine2_char_rest.inverse(), Vector3.ZERO)
		spine_attach.add_child(back_mount)

		chest_vfx_marker = Marker3D.new()
		chest_vfx_marker.position = Vector3(0.0, 0.04, 0.16)
		back_mount.add_child(chest_vfx_marker)

		if peaceful_back:
			var z_scab: Vector3 = Vector3(-0.36, +0.91, +0.20).normalized() if is_gu_hero else Vector3(-0.46, +0.86, +0.20).normalized()
			var x_scab_raw: Vector3 = Vector3(0.0, +0.18, -0.98)
			var y_scab: Vector3 = z_scab.cross(x_scab_raw).normalized()
			var x_scab: Vector3 = y_scab.cross(z_scab).normalized()
			_scabbard_rest_basis_m = Basis(x_scab, y_scab, z_scab).orthonormalized()
			_scabbard_rest_origin_m = Vector3(-0.158, 0.146, -0.214) if is_gu_hero else Vector3(-0.115, 0.185, -0.192)

			scabbard_pivot = Node3D.new()
			scabbard_pivot.name = "ScabbardBaldricPivot"
			scabbard_pivot.transform = Transform3D(_scabbard_rest_basis_m, _scabbard_rest_origin_m)
			back_mount.add_child(scabbard_pivot)

			if is_gu_hero:
				scabbard_mesh_node = _spawn_static_prop_wrapper("wpn_gu_scabbard", "QingfengScabbard")
				if scabbard_mesh_node != null:
					scabbard_pivot.add_child(scabbard_mesh_node)
			elif actor_id == "pei_zhao":
				# Mount frost-iron scabbard scaled to Pei Zhao's 1.15m Frost Blade so blade is properly sheathed on back
				scabbard_mesh_node = _spawn_static_prop_wrapper("wpn_gu_scabbard", "PeiFrostScabbard")
				if scabbard_mesh_node != null:
					scabbard_mesh_node.scale = Vector3(1.12, 1.15, 1.12)
					scabbard_pivot.add_child(scabbard_mesh_node)

		if back_key == "prop_shen_herb_basket":
			dorsal_prop_node = _spawn_static_prop_wrapper("prop_shen_herb_basket", "ShenHerbBasket")
			if dorsal_prop_node != null:
				dorsal_prop_node.position = Vector3(0.0, -0.03, -0.125)
				back_mount.add_child(dorsal_prop_node)
		elif back_key == "prop_gu_broken_jade_box":
			dorsal_prop_node = _spawn_static_prop_wrapper("prop_gu_broken_jade_box", "GuBrokenJadeBox")
			if dorsal_prop_node != null:
				dorsal_prop_node.position = Vector3(0.095, -0.02, -0.185)
				dorsal_prop_node.rotation_degrees = Vector3(0.0, 0.0, -14.0)
				dorsal_prop_node.visible = false
				back_mount.add_child(dorsal_prop_node)

	# 2. RightHand Mount in exact 1:1 Meter Space + Per-Character Calibrated Rigid Hilt Socket
	if b_rhand >= 0:
		hand_r_attach = BoneAttachment3D.new()
		hand_r_attach.name = "RightHandAttach"
		hand_r_attach.bone_name = _bname("RightHand")
		skeleton.add_child(hand_r_attach)

		hand_r_mount = Node3D.new()
		hand_r_mount.name = "RightHandMeterMount"
		hand_r_mount.scale = Vector3.ONE * (1.0 / maxf(0.05, _skel_scale))
		hand_r_attach.add_child(hand_r_mount)

		hand_grip_socket = Node3D.new()
		hand_grip_socket.name = "ExactHiltGripSocket"
		hand_grip_socket.transform = GuRigCalibMod.compute_anatomical_weapon_socket(skeleton, _skel_to_char, wpn_key)
		hand_r_mount.add_child(hand_grip_socket)

		if wpn_key != "":
			weapon_mesh_node = _spawn_static_prop_wrapper(wpn_key, "HandheldWeaponUnified")

		# Compute exact weapon tip Z from loaded LOD0 mesh AABB instead of hardcoding Gu's -0.805m
		var tip_z_m: float = -0.805
		if weapon_mesh_node is TripoWorldAssetLoader3D:
			var wl: TripoWorldAssetLoader3D = weapon_mesh_node as TripoWorldAssetLoader3D
			if not wl.lod_meshes.is_empty() and wl.lod_meshes[0].mesh != null:
				var aabb_w: AABB = wl.lod_meshes[0].mesh.get_aabb()
				if aabb_w.size.z > 0.1:
					tip_z_m = aabb_w.position.z
		weapon_tip_marker = Marker3D.new()
		weapon_tip_marker.name = "SwordTipMarker"
		weapon_tip_marker.position = Vector3(0.0, 0.0, tip_z_m)
		if weapon_mesh_node != null:
			weapon_mesh_node.add_child(weapon_tip_marker)
			var init_parent: Node3D = scabbard_pivot if (peaceful_back and scabbard_pivot != null) else hand_grip_socket
			init_parent.add_child(weapon_mesh_node)
			weapon_mesh_node.transform = Transform3D.IDENTITY
		else:
			hand_grip_socket.add_child(weapon_tip_marker)


func _attach_sword_to_parent(in_hand: bool) -> void:
	if weapon_mesh_node == null:
		return
	var target_parent: Node3D = hand_grip_socket if in_hand else (scabbard_pivot if scabbard_pivot != null else hand_grip_socket)
	if target_parent == null:
		return
	if weapon_mesh_node.get_parent() != target_parent:
		if weapon_mesh_node.get_parent() != null:
			weapon_mesh_node.get_parent().remove_child(weapon_mesh_node)
		target_parent.add_child(weapon_mesh_node)
	weapon_mesh_node.transform = Transform3D.IDENTITY
	weapon_mesh_node.visible = true
	_sword_in_hand_parent = (target_parent == hand_grip_socket)


func step_rig(
	anim_state: String,
	anim_clock: float,
	combat_delta: float,
	combo_idx: int,
	hit_flash_val: float,
	alpha_val: float,
	occluded_val: float,
	actor_yaw: float
) -> void:
	if skeleton == null:
		return

	if combat_delta > 0.0:
		_life_clock += combat_delta
	elif force_instant_pose:
		_life_clock = anim_clock

	# 1. Determine desired sheathed vs unsheathed target & advance reversible `draw_progress_u` (`Audit #3` / AB-17 ⑥)
	var peaceful_back: bool = bool(_profile.get("peaceful_back_weapon", false))
	var is_attack_req: bool = (
		anim_state != "idle"
		and anim_state != "walk"
		and anim_state != "run"
		and anim_state != "down"
	)
	if is_attack_req:
		_recent_action_hold_sec = 2.4
	elif combat_delta > 0.0 and _recent_action_hold_sec > 0.0:
		_recent_action_hold_sec = maxf(0.0, _recent_action_hold_sec - combat_delta)
	var combat_on: bool = false
	if is_inside_tree() and get_tree() != null and get_tree().root != null:
		var nh: Node = get_tree().root.get_node_or_null("NotifyHub")
		if nh != null:
			combat_on = bool(nh.get("combat_active"))
	_combat_stance_active = combat_on or is_attack_req or (_recent_action_hold_sec > 0.0 and not force_instant_pose) or force_unsheathed_override == 1
	if force_unsheathed_override == 0 and not is_attack_req:
		_combat_stance_active = false

	if not peaceful_back or weapon_mesh_node == null:
		draw_progress_u = 1.0 if weapon_mesh_node != null else 0.0
	else:
		var want_unsheathed: bool = _combat_stance_active
		var target_u: float = 1.0 if want_unsheathed else 0.0
		if force_instant_pose and absf(draw_progress_u - target_u) > 0.95:
			draw_progress_u = target_u
		elif combat_delta > 0.0:
			var draw_speed: float = (1.0 / 0.56) if is_attack_req else (1.0 / 0.72)
			draw_progress_u = move_toward(draw_progress_u, target_u, combat_delta * draw_speed)

	var combo_tag: int = combo_idx if anim_state.begins_with("attack") else 0
	var is_peaceful_now: bool = (peaceful_back and draw_progress_u < 0.0001) or (not peaceful_back and not _combat_stance_active)
	var primary_clip_id: String = _peek_target_clip_id(anim_state, combo_idx, is_peaceful_now)
	var draw_mode_tag: int = 1 if (not is_peaceful_now) else 0
	var xfade_state_key: String = "%s|%s|%d|%d" % [primary_clip_id if not peaceful_back else "hero", anim_state, combo_tag, draw_mode_tag]
	_cur_anim_state_for_clamp = anim_state
	_active_idle_ref_key = "%s|%d" % [primary_clip_id, draw_mode_tag]

	# Strict Tactical Pause Freeze (`combat_delta == 0.0`): 0.000mm drift while keeping ground_offset_y, LOD & alpha live!
	if _pose_initialized and not force_instant_pose and combat_delta <= 0.000001 and xfade_state_key == _prev_clip_id and is_equal_approx(draw_progress_u, _last_solved_draw_u) and expression_override == _last_expr_override and not has_gaze_target:
		var bcnt_p: int = skeleton.get_bone_count()
		for bi_p: int in range(bcnt_p):
			skeleton.set_bone_pose_rotation(bi_p, _last_output_rots[bi_p])
		var b_hp_p: int = _bidx("Hips")
		if b_hp_p >= 0:
			skeleton.set_bone_pose_position(b_hp_p, _last_output_hips)
		if glb_root != null:
			glb_root.position.y = ground_offset_y
		_sync_bone_attachments_immediate()
		_update_active_lod_and_telemetry()
		_sync_shader_uniforms(hit_flash_val, alpha_val, occluded_val)
		return

	if anim_state == "idle" or anim_state == "idle_combat":
		_ensure_idle_ref_pose(_active_idle_ref_key, is_peaceful_now, anim_state)

	# 2. Sample base skeletal animation with C1-continuous peaceful->unsheathed blend across u in [0.78, 1.00]
	skeleton.reset_bone_poses()
	var active_clip_id: String = ""
	if peaceful_back and draw_progress_u < 0.9999:
		if draw_progress_u <= DRAW_CLEAR_MOUTH_U:
			active_clip_id = _sample_clean_animation(anim_state, anim_clock, combo_idx, true)
		else:
			active_clip_id = _sample_clean_animation(anim_state, anim_clock, combo_idx, true)
			var bcnt_b: int = skeleton.get_bone_count()
			var peace_rots: Array[Quaternion] = []
			peace_rots.resize(bcnt_b)
			for bi_b: int in range(bcnt_b):
				peace_rots[bi_b] = skeleton.get_bone_pose_rotation(bi_b)
			var b_hp_b: int = _bidx("Hips")
			var peace_hips: Vector3 = skeleton.get_bone_pose_position(b_hp_b) if b_hp_b >= 0 else Vector3.ZERO
			var peace_ll: bool = left_foot_locked
			var peace_rl: bool = right_foot_locked

			skeleton.reset_bone_poses()
			active_clip_id = _sample_clean_animation(anim_state, anim_clock, combo_idx, false)
			var xu_b: float = clampf((draw_progress_u - DRAW_CLEAR_MOUTH_U) / (1.0 - DRAW_CLEAR_MOUTH_U), 0.0, 1.0)
			var s_exit_b: float = xu_b * xu_b * xu_b * (xu_b * (xu_b * 6.0 - 15.0) + 10.0)
			for bi_b2: int in range(bcnt_b):
				var u_q: Quaternion = skeleton.get_bone_pose_rotation(bi_b2)
				skeleton.set_bone_pose_rotation(bi_b2, peace_rots[bi_b2].slerp(u_q, s_exit_b).normalized())
			if b_hp_b >= 0:
				var u_hp: Vector3 = skeleton.get_bone_pose_position(b_hp_b)
				skeleton.set_bone_pose_position(b_hp_b, peace_hips.lerp(u_hp, s_exit_b))
			if s_exit_b < 0.5:
				left_foot_locked = peace_ll
				right_foot_locked = peace_rl
	else:
		active_clip_id = _sample_clean_animation(anim_state, anim_clock, combo_idx, is_peaceful_now)

	# 3. Dynamic overlays: when a dedicated role clip is active (`wuxia/`/`shen/`/`pei/`/`enemy/`), apply only restrained secondary life; otherwise keep full fallback kinematics
	var has_baked_role_clip: bool = (
		active_clip_id.begins_with("wuxia/")
		or active_clip_id.begins_with("shen/")
		or active_clip_id.begins_with("pei/")
		or active_clip_id.begins_with("enemy/")
	)
	if anim_state == "cast_loop" or anim_state == "cast_release":
		var is_rel: bool = (anim_state == "cast_release")
		var cyc_t: float = maxf(0.0, anim_clock)
		if has_baked_role_clip and (active_clip_id.contains("cast") or active_clip_id.contains("charge") or active_clip_id.contains("slam") or active_clip_id.contains("bolt") or active_clip_id.contains("ambush")):
			if not is_rel:
				var sw_b: float = sin(cyc_t * 4.4)
				var sw_c: float = cos(cyc_t * 5.2)
				_rot_bone_char_axis("Spine2", Vector3.UP, deg_to_rad(3.8 * sw_c))
				if actor_id != "pei_zhao":
					_rot_bone_char_axis("LeftArm", Vector3.RIGHT, deg_to_rad(4.0 * sw_b))
		else:
			var breath_w: float = sin(cyc_t * 4.8)
			var mudra_s: float = sin(cyc_t * 5.6)
			var mudra_c: float = cos(cyc_t * 5.6)
			if is_rel:
				var rel_u: float = clampf(cyc_t / 0.34, 0.0, 1.0)
				var thrust: float = sin(rel_u * PI)
				_rot_bone_char_axis("Spine1", Vector3.RIGHT, deg_to_rad(8.0 * thrust))
				_rot_bone_char_axis("Spine2", Vector3.RIGHT, deg_to_rad(12.0 * thrust))
				_rot_bone_char_axis("Spine2", Vector3.UP, deg_to_rad(14.0 * thrust))
				_rot_bone_char_axis("LeftArm", Vector3.RIGHT, deg_to_rad(-68.0 * (0.45 + 0.55 * thrust)))
				_rot_bone_char_axis("LeftForeArm", Vector3.UP, deg_to_rad(36.0 * (1.0 - 0.5 * thrust)))
				if weapon_mesh_node != null and actor_id.contains("shaman"):
					_rot_bone_char_axis("RightArm", Vector3.RIGHT, deg_to_rad(-52.0 * thrust))
			else:
				_rot_bone_char_axis("Spine1", Vector3.RIGHT, deg_to_rad(-5.0 + 5.5 * breath_w))
				_rot_bone_char_axis("Spine2", Vector3.RIGHT, deg_to_rad(-6.0 + 6.5 * breath_w))
				_rot_bone_char_axis("Spine2", Vector3.UP, deg_to_rad(11.0 * mudra_c))
				_rot_bone_char_axis("LeftArm", Vector3.RIGHT, deg_to_rad(-44.0 + 18.0 * mudra_s))
				_rot_bone_char_axis("LeftArm", Vector3.UP, deg_to_rad(22.0 * mudra_c))
				_rot_bone_char_axis("LeftForeArm", Vector3.UP, deg_to_rad(34.0 + 18.0 * sin(cyc_t * 5.6 + 0.9)))
				_rot_bone_char_axis("RightArm", Vector3.RIGHT, deg_to_rad(-18.0 + 12.0 * sin(cyc_t * 4.8 - 0.5)))
				if weapon_mesh_node != null and actor_id.contains("shaman"):
					_rot_bone_char_axis("RightArm", Vector3.RIGHT, deg_to_rad(-42.0 + 14.0 * mudra_s))
	elif anim_state == "hit" or anim_state == "hit_heavy":
		var ht: float = maxf(0.0, anim_clock)
		var is_hvy: bool = (anim_state == "hit_heavy")
		var hd: Vector3 = hit_dir_local.normalized() if hit_dir_local.length_squared() > 0.001 else Vector3(0.0, 0.0, -1.0)
		var dir_env: float = sin(clampf(ht / (0.36 if is_hvy else 0.26), 0.0, 1.0) * PI)
		if has_baked_role_clip and (active_clip_id.contains("hit_recoil") or active_clip_id.contains("hit_heavy")):
			# Directional front/back/left/right recoil lean + damped secondary shudder (AB-17 ④)
			# Rear blows (hd.z > 0.25) overcome baked backward pitch so torso genuinely pitches FORWARD!
			var reb: float = sin(ht * 17.0) * exp(-ht * 2.4)
			var amp_dir: float = 12.0 if is_hvy else 7.5
			if hd.z > 0.25:
				var rear_comp: float = (34.0 if is_hvy else 24.0) * clampf((hd.z - 0.15) / 0.85, 0.0, 1.0)
				_rot_bone_char_axis("Spine1", Vector3.RIGHT, deg_to_rad(rear_comp * 0.55 * dir_env))
				_rot_bone_char_axis("Spine2", Vector3.RIGHT, deg_to_rad(rear_comp * 0.45 * dir_env))
			else:
				_rot_bone_char_axis("Spine1", Vector3.RIGHT, deg_to_rad(hd.z * amp_dir * dir_env))
			_rot_bone_char_axis("Spine2", Vector3.FORWARD, deg_to_rad(-hd.x * amp_dir * dir_env))
			_rot_bone_char_axis("Spine2", Vector3.UP, deg_to_rad((6.5 * reb) - hd.x * 8.0 * dir_env))
			_rot_bone_char_axis("Neck", Vector3.RIGHT, deg_to_rad((10.0 if hd.z > 0.25 else 7.0) * sin((ht - 0.02) * 14.0) * exp(-ht * 2.0)))
		else:
			var recoil_p: float = sin(clampf(ht / 0.24, 0.0, 1.0) * PI)
			var rebound: float = sin(ht * 16.5) * exp(-ht * 2.2)
			var eff_imp: float = 0.65 * recoil_p + 0.42 * rebound + 0.25 * (1.0 - clampf(ht / 0.55, 0.0, 1.0))
			var fb_sign: float = 1.0 if hd.z > 0.25 else -1.0
			_rot_bone_char_axis("Spine1", Vector3.RIGHT, deg_to_rad(fb_sign * 18.0 * eff_imp))
			_rot_bone_char_axis("Spine2", Vector3.RIGHT, deg_to_rad(fb_sign * 14.0 * eff_imp))
			_rot_bone_char_axis("Spine2", Vector3.UP, deg_to_rad(-16.0 * eff_imp + 8.0 * rebound))
			_rot_bone_char_axis("Neck", Vector3.RIGHT, deg_to_rad(12.0 * sin((ht - 0.03) * 14.0) * exp(-ht * 1.8)))
			_rot_bone_char_axis("LeftArm", Vector3.RIGHT, deg_to_rad(-28.0 * eff_imp))
			_rot_bone_char_axis("LeftForeArm", Vector3.UP, deg_to_rad(26.0 * eff_imp))
			_rot_bone_char_axis("RightArm", Vector3.RIGHT, deg_to_rad(-14.0 * eff_imp))
	elif anim_state == "dash":
		if not (has_baked_role_clip and active_clip_id.contains("dash_burst")):
			var dt_c: float = maxf(0.0, anim_clock)
			var stride_w: float = sin(dt_c * 16.0)
			var stride_c: float = cos(dt_c * 16.0)
			_rot_bone_char_axis("Spine1", Vector3.RIGHT, deg_to_rad(18.0 + 5.0 * stride_w))
			_rot_bone_char_axis("Spine2", Vector3.RIGHT, deg_to_rad(12.0 + 4.0 * stride_c))
			_rot_bone_char_axis("Spine2", Vector3.UP, deg_to_rad(11.0 * stride_w))
			_rot_bone_char_axis("LeftArm", Vector3.RIGHT, deg_to_rad(28.0 + 14.0 * stride_w))
			_rot_bone_char_axis("LeftForeArm", Vector3.UP, deg_to_rad(18.0 + 10.0 * stride_c))
			_rot_bone_char_axis("RightArm", Vector3.RIGHT, deg_to_rad(16.0 + 10.0 * stride_c))
	elif anim_state == "down":
		_apply_anatomical_down_pose()
		left_foot_locked = true
		right_foot_locked = true

	# Subtle locomotion start/stop inertia lean + gentle turn banking (smoothly decays on idle without 2.4 deg snap!)
	if combat_delta > 0.0:
		var tgt_lean: float = deg_to_rad(2.4) if anim_state == "run" else (deg_to_rad(1.1) if anim_state == "walk" else 0.0)
		_loco_lean_rad = move_toward(_loco_lean_rad, tgt_lean, combat_delta * deg_to_rad(14.0))
		var tgt_bank: float = 0.0
		if _has_bank_yaw and (anim_state == "walk" or anim_state == "run"):
			var yaw_rate: float = wrapf(actor_yaw - _prev_bank_yaw, -PI, PI) / maxf(0.008, combat_delta)
			tgt_bank = clampf(yaw_rate * 0.025, deg_to_rad(-3.5), deg_to_rad(3.5))
		_prev_bank_yaw = actor_yaw
		_has_bank_yaw = true
		_turn_bank_rad = move_toward(_turn_bank_rad, tgt_bank, combat_delta * deg_to_rad(18.0))
	if anim_state == "walk" or anim_state == "run" or anim_state == "idle" or anim_state == "idle_combat":
		if absf(_loco_lean_rad) > 0.0005:
			_rot_bone_char_axis("Spine1", Vector3.RIGHT, _loco_lean_rad)
		if absf(_turn_bank_rad) > 0.0005:
			_rot_bone_char_axis("Spine1", Vector3.FORWARD, _turn_bank_rad)

	# Restrained speaking NPC nod/breath gesture during town dialogue or world bark
	if is_talking_npc and (anim_state == "idle" or anim_state == "idle_combat") and not force_instant_pose:
		var talk_nod: float = sin(_life_clock * 3.6) * deg_to_rad(3.2) + sin(_life_clock * 1.9) * deg_to_rad(1.6)
		_rot_bone_char_axis("Spine2", Vector3.UP, sin(_life_clock * 2.1) * deg_to_rad(2.8))
		_rot_bone_char_axis("Head", Vector3.RIGHT, talk_nod)

	# 4. Restrained head/neck orientation + true 3D Eyeball (`Eye_L`, `Eye_R`) bone gaze (`Audit #2`)
	if is_gu_hero or has_gaze_target:
		_apply_head_and_eyeball_gaze(anim_state, combat_delta)

	# 5. Unified Composite-Key Crossfade Window (`active_clip_id + "|" + anim_state`)
	var composite_key: String = (active_clip_id + "|" + anim_state) if not peaceful_back else xfade_state_key
	var clip_is_loop_now: bool = (anim_state in ["idle", "idle_combat", "walk", "run", "cast_loop", "dash", "stagger", "wolf_pounce_windup", "wolf_roar_windup", "pei_cast_loop"])
	if not clip_is_loop_now and anim_player != null and active_clip_id != "" and anim_player.has_animation(active_clip_id):
		var a_chk_lp: Animation = anim_player.get_animation(active_clip_id)
		if a_chk_lp != null and a_chk_lp.loop_mode != Animation.LOOP_NONE:
			clip_is_loop_now = true
	_apply_decoupled_crossfade(composite_key, combat_delta, anim_clock, clip_is_loop_now)
	if anim_state == "idle" or anim_state == "idle_combat":
		if force_instant_pose or not _pose_initialized or _crossfade_elapsed >= _crossfade_duration:
			_idle_lock_w = 1.0
		else:
			var xf_u: float = clampf(_crossfade_elapsed / maxf(0.001, _crossfade_duration), 0.0, 1.0)
			var xf_smooth: float = xf_u * xf_u * (3.0 - 2.0 * xf_u)
			_idle_lock_w = minf(1.0, xf_smooth)
	elif force_instant_pose or anim_state == "down":
		_idle_lock_w = 0.0
	else:
		_idle_lock_w = move_toward(_idle_lock_w, 0.0, maxf(0.016, combat_delta) * 10.0)
	if _idle_lock_w > 0.001 and _idle_ref_cache.has(_active_idle_ref_key):
		_apply_idle_hips_stabilization_and_breathing(_idle_lock_w)

	# 5b. Elite Super-Armor Additive Upper-Body Shudder applied AFTER crossfade so state switches never erase it (CB-12 ⑦ / AB-17 ④)
	if _additive_shudder_t >= 0.0 and anim_state != "down":
		if combat_delta > 0.0:
			_additive_shudder_t += combat_delta
		if _additive_shudder_t >= _additive_shudder_dur:
			_additive_shudder_t = -1.0
		else:
			var sh_u: float = clampf(_additive_shudder_t / maxf(0.05, _additive_shudder_dur), 0.0, 1.0)
			var sh_env: float = sin(sh_u * PI) * (1.0 - 0.35 * sh_u)
			var sh_osc: float = sin(_additive_shudder_t * 42.0) * (1.0 - sh_u)
			_rot_bone_char_axis("Spine2", Vector3.RIGHT, deg_to_rad(_additive_shudder_dir.z * 9.0 * sh_env))
			_rot_bone_char_axis("Spine2", Vector3.UP, deg_to_rad(7.5 * sh_osc - _additive_shudder_dir.x * 8.0 * sh_env))
			_rot_bone_char_axis("Neck", Vector3.RIGHT, deg_to_rad(-6.0 * sh_env))

	# 6. Apply Weapon Grip or Reversible C1 Draw / Sheathe Two-Hand IK + Exact Contact-Frame Sword Handover (`Audit #1 & #3`)
	var handled_wrist_in_draw: bool = false
	if peaceful_back and scabbard_pivot != null and hand_grip_socket != null and weapon_mesh_node != null:
		if _bidx("Spine2") >= 0 and _bidx("RightArm") >= 0 and _bidx("RightForeArm") >= 0 and _bidx("RightHand") >= 0 and _bidx("LeftArm") >= 0 and _bidx("LeftForeArm") >= 0 and _bidx("LeftHand") >= 0:
			handled_wrist_in_draw = _solve_draw_sheathe_ik_and_handover(combat_delta)
		else:
			var in_h: bool = (draw_progress_u >= DRAW_CONTACT_U)
			if in_h != _sword_in_hand_parent:
				_attach_sword_to_parent(in_h)
			if in_h:
				_apply_grip_quats(1.0)
	elif weapon_mesh_node != null:
		_apply_grip_quats(1.0)

	# 6b. Enforce post-crossfade anatomical RightHand limits & rate-proportional slew continuity
	if not handled_wrist_in_draw and (is_gu_hero or weapon_mesh_node != null):
		_enforce_post_pose_right_wrist_limits_and_slew(combat_delta)
		if weapon_mesh_node != null and (not peaceful_back or draw_progress_u >= DRAW_CONTACT_U):
			_apply_grip_quats(1.0)
	_last_solved_draw_u = draw_progress_u

	# 7 & 8. Gu Changqing custom secondary ponytail/hem chains (with live 3D scabbard capsule) & locked 3D facial bones
	if is_gu_hero:
		_step_secondary_bone_chains_with_colliders(anim_state, combat_delta, actor_yaw)
		_step_facial_morph_targets(anim_state, combat_delta)
	_last_expr_override = expression_override

	# 8b. World-space stance foot-lock 2-bone IK during live ground travel (TA-09 / C1 / C8)
	_apply_world_stance_foot_lock_ik(anim_state, combat_delta)

	# 9. Dynamic Skinned Hull Ground Clamp (0.0mm penetration across LOD0/1/2, crossfades, dash, down & 15..120Hz)
	_apply_dynamic_ground_hull_clamp()

	# 10. Snapshot final post-IK, post-secondary, post-ground-clamp pose for seamless crossfades & Space pause!
	_record_final_output_pose()

	# 11. Unconditional ground_offset_y sync, immediate BoneAttachment3D sync, Prop LOD & Shader Uniforms
	if glb_root != null:
		glb_root.position.y = ground_offset_y
	_sync_bone_attachments_immediate()
	_update_active_lod_and_telemetry()
	_step_equipment_visuals(combat_delta)
	_sync_shader_uniforms(hit_flash_val, alpha_val, occluded_val)


func _ensure_idle_ref_pose(ref_key: String, peaceful_flag: bool, ref_state: String = "idle") -> void:
	if _idle_ref_cache.has(ref_key) or skeleton == null:
		return
	var bcnt: int = skeleton.get_bone_count()
	var saved_rots: Array[Quaternion] = []
	saved_rots.resize(bcnt)
	for bi: int in range(bcnt):
		saved_rots[bi] = skeleton.get_bone_pose_rotation(bi)
	var b_hips: int = _bidx("Hips")
	var saved_anc: Array = []
	if b_hips >= 0:
		var ap_s: int = skeleton.get_bone_parent(b_hips)
		while ap_s >= 0:
			saved_anc.append([ap_s, skeleton.get_bone_pose_position(ap_s), skeleton.get_bone_pose_rotation(ap_s)])
			ap_s = skeleton.get_bone_parent(ap_s)
	var saved_hips: Vector3 = skeleton.get_bone_pose_position(b_hips) if b_hips >= 0 else Vector3.ZERO
	var saved_ll: bool = left_foot_locked
	var saved_rl: bool = right_foot_locked

	skeleton.reset_bone_poses()
	_sample_clean_animation(ref_state, 0.0, 1, peaceful_flag)
	var ref_d: Dictionary = {}
	var anc_poses: Array = []
	if b_hips >= 0:
		var ap_r: int = skeleton.get_bone_parent(b_hips)
		while ap_r >= 0:
			anc_poses.append([ap_r, skeleton.get_bone_pose_position(ap_r), skeleton.get_bone_pose_rotation(ap_r)])
			ap_r = skeleton.get_bone_parent(ap_r)
		anc_poses.reverse()
		ref_d["anc_poses"] = anc_poses
		ref_d["hips_c"] = _char_pos(b_hips)
		ref_d["hips_q_c"] = _char_basis_ortho(b_hips).get_rotation_quaternion()
	var solved_leg_rots: Dictionary = {}
	for side: int in range(2):
		var tag: String = "l" if side == 0 else "r"
		var b_up: int = _bidx("LeftUpLeg" if side == 0 else "RightUpLeg")
		var b_lo: int = _bidx("LeftLeg" if side == 0 else "RightLeg")
		var b_ft: int = _bidx("LeftFoot" if side == 0 else "RightFoot")
		var b_toe: int = _bidx("LeftToeBase" if side == 0 else "RightToeBase")
		if b_up >= 0 and b_lo >= 0 and b_ft >= 0:
			var p_up: Vector3 = _char_pos(b_up)
			var p_lo: Vector3 = _char_pos(b_lo)
			var p_ft: Vector3 = _char_pos(b_ft)
			var knee_v: Vector3 = p_lo - (p_up + p_ft) * 0.5
			if knee_v.length_squared() < 1e-6:
				knee_v = Vector3.BACK
			var ref_ft_b: Basis = _char_basis_ortho(b_ft)
			var ref_pole: Vector3 = knee_v.normalized()
			var ref_toe_q: Quaternion = skeleton.get_bone_pose_rotation(b_toe) if b_toe >= 0 else Quaternion.IDENTITY
			ref_d[tag + "_ft_c"] = p_ft
			ref_d[tag + "_ft_b"] = ref_ft_b
			ref_d[tag + "_pole_c"] = ref_pole
			ref_d[tag + "_toe_q"] = ref_toe_q
			_solve_two_bone_limb_ik_char(b_up, b_lo, b_ft, p_ft, ref_pole, 42.0)
			var lo_bc: Basis = _char_basis_ortho(b_lo)
			skeleton.set_bone_pose_rotation(b_ft, (lo_bc.inverse() * ref_ft_b).orthonormalized().get_rotation_quaternion())
			if b_toe >= 0:
				skeleton.set_bone_pose_rotation(b_toe, ref_toe_q)
			solved_leg_rots[b_up] = skeleton.get_bone_pose_rotation(b_up)
			solved_leg_rots[b_lo] = skeleton.get_bone_pose_rotation(b_lo)
			solved_leg_rots[b_ft] = skeleton.get_bone_pose_rotation(b_ft)
			if b_toe >= 0:
				solved_leg_rots[b_toe] = skeleton.get_bone_pose_rotation(b_toe)
	ref_d["solved_leg_rots"] = solved_leg_rots
	_idle_ref_cache[ref_key] = ref_d

	for anc_v: Variant in saved_anc:
		var aa: Array = anc_v as Array
		skeleton.set_bone_pose_position(int(aa[0]), aa[1] as Vector3)
		skeleton.set_bone_pose_rotation(int(aa[0]), aa[2] as Quaternion)
	for bi2: int in range(bcnt):
		skeleton.set_bone_pose_rotation(bi2, saved_rots[bi2])
	if b_hips >= 0:
		skeleton.set_bone_pose_position(b_hips, saved_hips)
	left_foot_locked = saved_ll
	right_foot_locked = saved_rl


func _apply_idle_hips_stabilization_and_breathing(lock_w: float) -> void:
	if skeleton == null or not _idle_ref_cache.has(_active_idle_ref_key):
		return
	var ref: Dictionary = _idle_ref_cache[_active_idle_ref_key] as Dictionary
	var anc_list: Array = ref.get("anc_poses", []) as Array
	for anc_v: Variant in anc_list:
		var aa: Array = anc_v as Array
		var abi: int = int(aa[0])
		skeleton.set_bone_pose_position(abi, skeleton.get_bone_pose_position(abi).lerp(aa[1] as Vector3, lock_w))
		skeleton.set_bone_pose_rotation(abi, skeleton.get_bone_pose_rotation(abi).slerp(aa[2] as Quaternion, lock_w).normalized())
	var b_hips: int = _bidx("Hips")
	if b_hips >= 0 and ref.has("hips_c"):
		var ref_hc: Vector3 = ref["hips_c"] as Vector3
		var cur_hc: Vector3 = _char_pos(b_hips)
		var blend_hc := Vector3(
			lerpf(cur_hc.x, ref_hc.x, lock_w),
			lerpf(cur_hc.y, ref_hc.y, lock_w),
			lerpf(cur_hc.z, ref_hc.z, lock_w)
		)
		var p_hp: int = skeleton.get_bone_parent(b_hips)
		var hp_parent_scaled_b: Basis = (_skel_to_char.basis * _fk_skel_pose(p_hp).basis) if p_hp >= 0 else _skel_to_char.basis
		var hp_parent_ortho_b: Basis = _char_basis_ortho(p_hp) if p_hp >= 0 else _skel_to_char.basis.orthonormalized()
		var cur_hp_local: Vector3 = skeleton.get_bone_pose_position(b_hips)
		skeleton.set_bone_pose_position(b_hips, cur_hp_local + hp_parent_scaled_b.inverse() * (blend_hc - cur_hc))
		if ref.has("hips_q_c"):
			var ref_hq: Quaternion = ref["hips_q_c"] as Quaternion
			var cur_hq: Quaternion = _char_basis_ortho(b_hips).get_rotation_quaternion()
			var out_hq: Quaternion = cur_hq.slerp(ref_hq, lock_w).normalized()
			skeleton.set_bone_pose_rotation(b_hips, (hp_parent_ortho_b.inverse() * Basis(out_hq)).orthonormalized().get_rotation_quaternion())
	var br1: float = deg_to_rad(0.42 * sin(_life_clock * 1.85) * lock_w)
	var br2: float = deg_to_rad(0.62 * sin(_life_clock * 1.85 - 0.35) * lock_w)
	_rot_bone_char_axis("Spine1", Vector3.RIGHT, br1)
	_rot_bone_char_axis("Spine2", Vector3.RIGHT, br2)


func _resolve_role_clip_if_exists(cand: String) -> String:
	if cand != "" and anim_player != null and anim_player.has_animation(cand):
		return cand
	return ""


func _peek_target_clip_id(state: String, combo_idx: int, peaceful_loco: bool) -> String:
	if state == "idle":
		if not peaceful_loco:
			if _has_wuxia_lib:
				return "wuxia/sword_idle"
			var idle_c: String = _resolve_role_clip_if_exists(AnimClipTiming.get_clip_id(actor_id, "idle_combat", 1))
			if idle_c != "":
				return idle_c
		return str(_anim_names.get("idle", ""))

	if state == "walk":
		if _has_wuxia_lib and not peaceful_loco:
			return "wuxia/sword_walk"
		return str(_anim_names.get("walk", _anim_names.get("idle", "")))

	if state == "run":
		if _has_wuxia_lib and not peaceful_loco:
			return "wuxia/sword_run"
		return str(_anim_names.get("run", _anim_names.get("walk", _anim_names.get("idle", ""))))

	if state == "slash":
		if _has_wuxia_lib and not peaceful_loco:
			return "wuxia/sword_slash_combo"
		var atk1_c: String = _resolve_role_clip_if_exists(AnimClipTiming.get_clip_id(actor_id, "attack_1", 1))
		if atk1_c != "":
			return atk1_c

	# SSOT lookup in AnimClipTiming (covers ALL Gu/Shen/Pei/Rogue/Shaman/Golem combat clips, 0 silent fallbacks!)
	var ssot_clip: String = _resolve_role_clip_if_exists(AnimClipTiming.get_clip_id(actor_id, state, combo_idx))
	if ssot_clip != "":
		return ssot_clip

	if state == "dash":
		if _has_wuxia_lib and not peaceful_loco:
			return "wuxia/sword_run"
		return str(_anim_names.get("run", _anim_names.get("idle", "")))

	return str(_anim_names.get("idle", ""))


func _sample_clean_animation(state: String, t: float, combo_idx: int, peaceful_loco: bool) -> String:
	if anim_player == null:
		left_foot_locked = true
		right_foot_locked = true
		return ""

	var target_anim: String = _peek_target_clip_id(state, combo_idx, peaceful_loco)
	if target_anim == "" or not anim_player.has_animation(target_anim):
		return ""
	var n_anim: Animation = anim_player.get_animation(target_anim)
	if n_anim == null or n_anim.length <= 0.001:
		return ""

	var sample_t: float = 0.0
	var is_role_baked: bool = (
		target_anim.begins_with("wuxia/")
		or target_anim.begins_with("shen/")
		or target_anim.begins_with("pei/")
		or target_anim.begins_with("enemy/")
	)
	if is_role_baked:
		var eff_state: String = "idle_combat" if (state == "idle" and (target_anim.ends_with("_idle_combat") or target_anim == "wuxia/sword_idle")) else state
		var p_rate: float = 1.0
		if AnimClipTiming.has_role_action_timing(actor_id, eff_state, combo_idx):
			p_rate = AnimClipTiming.get_play_rate(actor_id, eff_state, combo_idx)
		elif state == "dash":
			p_rate = 1.45
		var is_looping_clip: bool = (
			n_anim.loop_mode != Animation.LOOP_NONE
			or state == "walk"
			or state == "run"
			or state == "dash"
			or state == "idle"
			or state == "idle_combat"
			or state == "cast_loop"
			or state == "stagger"
		)
		if is_looping_clip:
			sample_t = fposmod(maxf(0.0, t * p_rate), n_anim.length)
		else:
			sample_t = clampf(maxf(0.0, t) * p_rate, 0.0, n_anim.length - 0.001)
	else:
		var is_native_idle: bool = (target_anim == str(_anim_names.get("idle", "")) and target_anim != "")
		if state == "dash":
			sample_t = fposmod(maxf(0.0, t * 1.45), n_anim.length)
		elif is_native_idle:
			sample_t = fposmod(maxf(0.0, t) + 3.6, n_anim.length)
		else:
			sample_t = fposmod(maxf(0.0, t), n_anim.length)

	if anim_player.current_animation != target_anim:
		anim_player.play(target_anim)
	anim_player.seek(sample_t, true)
	anim_player.advance(0.0)

	# Read authored foot-contact lock metadata tracks if present (`Audit #4` / AB-17 ②)
	var cur_a: Animation = anim_player.get_animation(target_anim)
	left_foot_locked = (state == "idle" or state == "idle_combat")
	right_foot_locked = (state == "idle" or state == "idle_combat")
	if cur_a != null:
		var tl: int = cur_a.find_track(".:meta_left_foot_lock", Animation.TYPE_VALUE)
		var tr: int = cur_a.find_track(".:meta_right_foot_lock", Animation.TYPE_VALUE)
		if tl >= 0:
			left_foot_locked = float(cur_a.value_track_interpolate(tl, sample_t)) >= 0.5
		if tr >= 0:
			right_foot_locked = float(cur_a.value_track_interpolate(tr, sample_t)) >= 0.5

	return target_anim


func _apply_anatomical_down_pose() -> void:
	var hs: float = clampf(standing_height_m / 1.78, 0.72, 1.40)
	var b_hips: int = _bidx("Hips")
	var b_lft: int = _bidx("LeftFoot")
	var rest_ank_y: float = 0.082 * hs
	if b_lft >= 0:
		rest_ank_y = clampf((_skel_to_char * skeleton.get_bone_global_rest(b_lft)).origin.y, 0.055 * hs, 0.115 * hs)
	if b_hips >= 0:
		var cur_hc: Vector3 = _char_pos(b_hips)
		var tgt_hc: Vector3 = Vector3(cur_hc.x * 0.45, 0.625 * hs, -0.020 * hs)
		var p_hp: int = skeleton.get_bone_parent(b_hips)
		var hp_parent_b: Basis = (_skel_to_char.basis * _fk_skel_pose(p_hp).basis) if p_hp >= 0 else _skel_to_char.basis
		var cur_hp_local: Vector3 = skeleton.get_bone_pose_position(b_hips)
		skeleton.set_bone_pose_position(b_hips, cur_hp_local + hp_parent_b.inverse() * (tgt_hc - cur_hc))

	# Pitch pelvis +14 deg forward (lifting rigid Hips-skinned back coat-tails clear of floor) + gentle spine/neck brace
	_rot_bone_char_axis("Hips", Vector3.RIGHT, deg_to_rad(14.0))
	_rot_bone_char_axis("Spine", Vector3.RIGHT, deg_to_rad(1.5))
	_rot_bone_char_axis("Spine1", Vector3.RIGHT, deg_to_rad(1.5))
	_rot_bone_char_axis("Spine2", Vector3.RIGHT, deg_to_rad(2.0))
	_rot_bone_char_axis("Neck", Vector3.RIGHT, deg_to_rad(4.0))

	# Left leg: planted lead boot in front at true rest ankle height (sole flat on floor, zero ankle twist)
	var b_lul: int = _bidx("LeftUpLeg")
	var b_llg: int = _bidx("LeftLeg")
	var b_ltoe: int = _bidx("LeftToeBase")
	if b_lul >= 0 and b_llg >= 0 and b_lft >= 0:
		_solve_two_bone_limb_ik_char(
			b_lul,
			b_llg,
			b_lft,
			Vector3(0.125 * hs, rest_ank_y, 0.355 * hs),
			Vector3(0.10, 0.55, 0.83).normalized(),
			42.0
		)
		if _rest_foot_char_b.has("Left"):
			var llg_b: Basis = _char_basis_ortho(b_llg)
			skeleton.set_bone_pose_rotation(b_lft, (llg_b.inverse() * (_rest_foot_char_b["Left"] as Basis)).orthonormalized().get_rotation_quaternion())
		elif b_ltoe >= 0:
			_aim_bone_to_child_char(b_lft, b_ltoe, Vector3(0.05, -0.50, 0.86).normalized())

	# Right leg: grounded kneeling knee + trailing boot pitched 48 deg so ball/toe rests on floor
	var b_rul: int = _bidx("RightUpLeg")
	var b_rlg: int = _bidx("RightLeg")
	var b_rft: int = _bidx("RightFoot")
	var b_rtoe: int = _bidx("RightToeBase")
	if b_rul >= 0 and b_rlg >= 0 and b_rft >= 0:
		_solve_two_bone_limb_ik_char(
			b_rul,
			b_rlg,
			b_rft,
			Vector3(-0.115 * hs, rest_ank_y + 0.048 * hs, -0.335 * hs),
			Vector3(-0.08, -0.76, 0.64).normalized(),
			42.0
		)
		if _rest_foot_char_b.has("Right"):
			var rft_des: Basis = (Basis(Vector3.RIGHT, deg_to_rad(48.0)) * (_rest_foot_char_b["Right"] as Basis)).orthonormalized()
			var rlg_b: Basis = _char_basis_ortho(b_rlg)
			skeleton.set_bone_pose_rotation(b_rft, (rlg_b.inverse() * rft_des).orthonormalized().get_rotation_quaternion())
		elif b_rtoe >= 0:
			_aim_bone_to_child_char(b_rft, b_rtoe, Vector3(-0.04, -0.66, -0.75).normalized())

	# Left arm: resting hand braced over lead left thigh/knee
	var b_la: int = _bidx("LeftArm")
	var b_lfa: int = _bidx("LeftForeArm")
	var b_lh: int = _bidx("LeftHand")
	if b_la >= 0 and b_lfa >= 0 and b_lh >= 0:
		_solve_two_bone_limb_ik_char(
			b_la,
			b_lfa,
			b_lh,
			Vector3(0.13 * hs, 0.46 * hs, 0.27 * hs),
			Vector3(0.72, -0.25, -0.65).normalized(),
			78.0
		)

	# Right arm: hold weapon horizontally/diagonally clear of the floor (zero -51 deg floor-stabbing!)
	var b_ra: int = _bidx("RightArm")
	var b_rfa: int = _bidx("RightForeArm")
	var b_rh: int = _bidx("RightHand")
	if b_ra >= 0 and b_rfa >= 0 and b_rh >= 0:
		var has_wpn_dn: bool = (str(_profile.get("weapon", "")) != "")
		var r_tgt: Vector3 = Vector3(-0.24 * hs, 0.56 * hs, 0.24 * hs) if has_wpn_dn else Vector3(-0.22 * hs, 0.38 * hs, 0.14 * hs)
		_solve_two_bone_limb_ik_char(
			b_ra,
			b_rfa,
			b_rh,
			r_tgt,
			Vector3(-0.68, -0.45, -0.58).normalized(),
			78.0
		)
		if actor_id.contains("shaman"):
			var u_rfa: Vector3 = (_char_pos(b_rh) - _char_pos(b_rfa)).normalized()
			if u_rfa.length_squared() > 0.25:
				_rot_bone_char_axis("RightForeArm", u_rfa, deg_to_rad(-58.0))
		elif has_wpn_dn and not is_gu_hero:
			var u_rfa2: Vector3 = (_char_pos(b_rh) - _char_pos(b_rfa)).normalized()
			if u_rfa2.length_squared() > 0.25:
				_rot_bone_char_axis("RightForeArm", u_rfa2, deg_to_rad(-34.0))
			_rot_bone_char_axis("RightHand", Vector3.RIGHT, deg_to_rad(-16.0))


func _apply_idle_dual_foot_lock_ik(lock_w: float) -> void:
	if skeleton == null or not _idle_ref_cache.has(_active_idle_ref_key):
		return
	var ref: Dictionary = _idle_ref_cache[_active_idle_ref_key] as Dictionary
	var solved_rots: Dictionary = ref.get("solved_leg_rots", {}) as Dictionary
	var sq_w: float = lock_w * lock_w
	for side: int in range(2):
		var tag: String = "l" if side == 0 else "r"
		var b_up: int = _bidx("LeftUpLeg" if side == 0 else "RightUpLeg")
		var b_lo: int = _bidx("LeftLeg" if side == 0 else "RightLeg")
		var b_ft: int = _bidx("LeftFoot" if side == 0 else "RightFoot")
		var b_toe: int = _bidx("LeftToeBase" if side == 0 else "RightToeBase")
		if b_up < 0 or b_lo < 0 or b_ft < 0:
			continue
		var ref_ft_c: Vector3 = ref.get(tag + "_ft_c", Vector3.ZERO) as Vector3
		var ref_pole_c: Vector3 = ref.get(tag + "_pole_c", Vector3.BACK) as Vector3
		var tgt_ft_c: Vector3 = _char_pos(b_ft).lerp(ref_ft_c, lock_w)
		_solve_two_bone_limb_ik_char(b_up, b_lo, b_ft, tgt_ft_c, ref_pole_c, 42.0)
		if ref.has(tag + "_ft_b"):
			var ref_ft_b: Basis = ref[tag + "_ft_b"] as Basis
			var parent_b_c: Basis = _char_basis_ortho(b_lo)
			var tgt_ft_q: Quaternion = (parent_b_c.inverse() * ref_ft_b).orthonormalized().get_rotation_quaternion()
			var cur_ft_q: Quaternion = skeleton.get_bone_pose_rotation(b_ft)
			skeleton.set_bone_pose_rotation(b_ft, cur_ft_q.slerp(tgt_ft_q, lock_w).normalized())
		if b_toe >= 0 and ref.has(tag + "_toe_q"):
			var ref_toe_q: Quaternion = ref[tag + "_toe_q"] as Quaternion
			var cur_toe_q: Quaternion = skeleton.get_bone_pose_rotation(b_toe)
			skeleton.set_bone_pose_rotation(b_toe, cur_toe_q.slerp(ref_toe_q, lock_w).normalized())
		if sq_w > 0.001 and not solved_rots.is_empty():
			for bi_leg: int in [b_up, b_lo, b_ft, b_toe]:
				if bi_leg >= 0 and solved_rots.has(bi_leg):
					var cq_l: Quaternion = skeleton.get_bone_pose_rotation(bi_leg)
					skeleton.set_bone_pose_rotation(bi_leg, cq_l.slerp(solved_rots[bi_leg] as Quaternion, sq_w).normalized())


func _apply_world_stance_foot_lock_ik(anim_state: String, combat_delta: float) -> void:
	if skeleton == null or not is_inside_tree():
		_fl_l_locked = false
		_fl_r_locked = false
		_fl_has_hist = false
		return
	if anim_state != "run" and anim_state != "walk":
		_fl_l_locked = false
		_fl_r_locked = false
		_fl_has_hist = false
		if _idle_lock_w > 0.001 and _idle_ref_cache.has(_active_idle_ref_key):
			_apply_idle_dual_foot_lock_ik(_idle_lock_w)
		return
	if force_instant_pose or combat_delta <= 0.00001:
		_fl_l_locked = false
		_fl_r_locked = false
		_fl_has_hist = false
		return
	var root_w: Vector3 = global_position
	if not _fl_has_hist:
		_fl_prev_root_world = root_w
		_fl_has_hist = true
		_fl_l_locked = false
		_fl_r_locked = false
		return
	var step_xz: float = Vector2(root_w.x - _fl_prev_root_world.x, root_w.z - _fl_prev_root_world.z).length()
	_fl_prev_root_world = root_w
	if step_xz < 0.002 or step_xz > 0.45:
		_fl_l_locked = false
		_fl_r_locked = false
		return

	var inv_root: Transform3D = global_transform.affine_inverse()
	for side: int in range(2):
		var b_up: int = _bidx("LeftUpLeg" if side == 0 else "RightUpLeg")
		var b_lo: int = _bidx("LeftLeg" if side == 0 else "RightLeg")
		var b_ft: int = _bidx("LeftFoot" if side == 0 else "RightFoot")
		var b_toe: int = _bidx("LeftToeBase" if side == 0 else "RightToeBase")
		if b_up < 0 or b_lo < 0 or b_ft < 0:
			continue
		if b_toe < 0:
			b_toe = b_ft
		var p_ft_c: Vector3 = _char_pos(b_ft)
		var p_toe_c: Vector3 = _char_pos(b_toe)
		var planted: bool = (p_toe_c.y <= 0.058)
		if planted:
			var was_locked: bool = _fl_l_locked if side == 0 else _fl_r_locked
			var anchor_w: Vector3 = _fl_l_anchor_world if side == 0 else _fl_r_anchor_world
			if not was_locked:
				anchor_w = global_transform * p_toe_c
				if side == 0:
					_fl_l_locked = true
					_fl_l_anchor_world = anchor_w
				else:
					_fl_r_locked = true
					_fl_r_anchor_world = anchor_w
			var anchor_c: Vector3 = inv_root * anchor_w
			var delta_xz: Vector2 = Vector2(anchor_c.x - p_toe_c.x, anchor_c.z - p_toe_c.z)
			if delta_xz.length() > 0.24:
				delta_xz = delta_xz.normalized() * 0.24
			var w_ik: float = clampf((0.062 - p_toe_c.y) / 0.012, 0.0, 1.0)
			var tgt_ft_c: Vector3 = p_ft_c + Vector3(delta_xz.x * w_ik, 0.0, delta_xz.y * w_ik)
			var p_up_c: Vector3 = _char_pos(b_up)
			var p_lo_c: Vector3 = _char_pos(b_lo)
			var knee_bias: Vector3 = (p_lo_c - (p_up_c + p_ft_c) * 0.5)
			var pole_c: Vector3 = (knee_bias + Vector3(0.0, 0.0, 0.35)).normalized()
			_solve_two_bone_limb_ik_char(b_up, b_lo, b_ft, tgt_ft_c, pole_c, 42.0)
		else:
			if side == 0:
				_fl_l_locked = false
			else:
				_fl_r_locked = false


func _ensure_idle_foot_hull_tags() -> void:
	if _hull_foot_tags_ready or skeleton == null or _hull_w0.is_empty():
		return
	var b_lft: int = _bidx("LeftFoot")
	var b_rft: int = _bidx("RightFoot")
	var b_ltoe: int = _bidx("LeftToeBase")
	var b_rtoe: int = _bidx("RightToeBase")
	var scnt: int = _hull_w0.size()
	_hull_is_foot.resize(scnt)
	var matched: int = 0
	for i: int in range(scnt):
		var fw: float = 0.0
		var b0: int = _hull_b0[i]
		if b0 == b_lft or b0 == b_rft or b0 == b_ltoe or b0 == b_rtoe:
			fw += _hull_w0[i]
		var b1: int = _hull_b1[i]
		if b1 == b_lft or b1 == b_rft or b1 == b_ltoe or b1 == b_rtoe:
			fw += _hull_w1[i]
		var b2: int = _hull_b2[i]
		if b2 == b_lft or b2 == b_rft or b2 == b_ltoe or b2 == b_rtoe:
			fw += _hull_w2[i]
		var b3: int = _hull_b3[i]
		if b3 == b_lft or b3 == b_rft or b3 == b_ltoe or b3 == b_rtoe:
			fw += _hull_w3[i]
		if fw >= 0.45:
			_hull_is_foot[i] = 1
			matched += 1
		else:
			_hull_is_foot[i] = 0
	if matched == 0:
		_hull_is_foot.fill(1)
	_hull_foot_tags_ready = true


func _apply_dynamic_ground_hull_clamp() -> void:
	var scnt: int = _hull_w0.size()
	if scnt == 0 or skeleton == null:
		return
	var b_hips: int = _bidx("Hips")
	if b_hips < 0:
		return
	_ensure_idle_foot_hull_tags()

	var fk_map: Dictionary = {}
	for ub: int in _hull_unique_bones:
		fk_map[ub] = _skel_to_char * _fk_skel_pose(ub)

	var min_y_char: float = 1e9
	var min_foot_y_char: float = 1e9
	for i: int in range(scnt):
		var y_acc: float = 0.0
		var w0: float = _hull_w0[i]
		if w0 > 0.0:
			y_acc += ((fk_map[_hull_b0[i]] as Transform3D) * _hull_p0[i]).y * w0
		var w1: float = _hull_w1[i]
		if w1 > 0.0:
			y_acc += ((fk_map[_hull_b1[i]] as Transform3D) * _hull_p1[i]).y * w1
		var w2: float = _hull_w2[i]
		if w2 > 0.0:
			y_acc += ((fk_map[_hull_b2[i]] as Transform3D) * _hull_p2[i]).y * w2
		var w3: float = _hull_w3[i]
		if w3 > 0.0:
			y_acc += ((fk_map[_hull_b3[i]] as Transform3D) * _hull_p3[i]).y * w3
		if y_acc < min_y_char:
			min_y_char = y_acc
		if i < _hull_is_foot.size() and _hull_is_foot[i] == 1 and y_acc < min_foot_y_char:
			min_foot_y_char = y_acc

	# +5.6mm safety clearance in motion; bidirectional ~2.2mm foot-sole clamp during stationary idle/idle_combat and ~4.0mm on down!
	const MIN_GROUND_CLEARANCE_M: float = 0.0056
	const IDLE_SOLE_TARGET_M: float = 0.0022
	const DOWN_TARGET_M: float = 0.0040
	var eff_min_y_char: float = min_y_char + ground_offset_y
	if (_cur_anim_state_for_clamp == "idle" or _cur_anim_state_for_clamp == "idle_combat") and _idle_lock_w > 0.001:
		var raw_foot_y: float = (min_foot_y_char if min_foot_y_char < 1e8 else min_y_char) + ground_offset_y
		var shift_m: float = (IDLE_SOLE_TARGET_M - raw_foot_y) * _idle_lock_w
		if _idle_lock_w >= 0.999 and _idle_ref_cache.has(_active_idle_ref_key):
			var iref: Dictionary = _idle_ref_cache[_active_idle_ref_key] as Dictionary
			if not iref.has("sole_shift_m"):
				var s0: float = IDLE_SOLE_TARGET_M - raw_foot_y
				if eff_min_y_char + s0 < 0.0006:
					s0 = 0.0006 - eff_min_y_char
				iref["sole_shift_m"] = s0
				iref["locked_sole_y_m"] = eff_min_y_char + s0
			shift_m = float(iref["sole_shift_m"])
		if eff_min_y_char + shift_m < 0.0016:
			shift_m = 0.0016 - eff_min_y_char
		if absf(shift_m) > 1e-6:
			var p_hp_i: int = skeleton.get_bone_parent(b_hips)
			var hp_parent_bi: Basis = (_skel_to_char.basis * _fk_skel_pose(p_hp_i).basis) if p_hp_i >= 0 else _skel_to_char.basis
			var cur_hp_i: Vector3 = skeleton.get_bone_pose_position(b_hips)
			skeleton.set_bone_pose_position(b_hips, cur_hp_i + hp_parent_bi.inverse() * Vector3(0.0, shift_m, 0.0))
		if _idle_lock_w >= 0.999 and _idle_ref_cache.has(_active_idle_ref_key) and (_idle_ref_cache[_active_idle_ref_key] as Dictionary).has("locked_sole_y_m"):
			_last_eff_sole_y_m = float((_idle_ref_cache[_active_idle_ref_key] as Dictionary)["locked_sole_y_m"])
		else:
			_last_eff_sole_y_m = raw_foot_y + shift_m
	elif _cur_anim_state_for_clamp == "down":
		var raw_foot_dn: float = (min_foot_y_char if min_foot_y_char < 1e8 else min_y_char) + ground_offset_y
		var shift_dn: float = DOWN_TARGET_M - raw_foot_dn
		var min_allow_dn: float = 0.0022 if is_gu_hero else -0.036
		if eff_min_y_char + shift_dn < min_allow_dn:
			shift_dn = min_allow_dn - eff_min_y_char
		if absf(shift_dn) > 1e-6:
			var p_hp_d: int = skeleton.get_bone_parent(b_hips)
			var hp_parent_bd: Basis = (_skel_to_char.basis * _fk_skel_pose(p_hp_d).basis) if p_hp_d >= 0 else _skel_to_char.basis
			var cur_hp_d: Vector3 = skeleton.get_bone_pose_position(b_hips)
			skeleton.set_bone_pose_position(b_hips, cur_hp_d + hp_parent_bd.inverse() * Vector3(0.0, shift_dn, 0.0))
		_last_eff_sole_y_m = raw_foot_dn + shift_dn
	elif eff_min_y_char < MIN_GROUND_CLEARANCE_M:
		var lift_m: float = MIN_GROUND_CLEARANCE_M - eff_min_y_char
		var p_hp: int = skeleton.get_bone_parent(b_hips)
		var hp_parent_b: Basis = (_skel_to_char.basis * _fk_skel_pose(p_hp).basis) if p_hp >= 0 else _skel_to_char.basis
		var cur_hp: Vector3 = skeleton.get_bone_pose_position(b_hips)
		skeleton.set_bone_pose_position(b_hips, cur_hp + hp_parent_b.inverse() * Vector3(0.0, lift_m, 0.0))
		_last_eff_sole_y_m = MIN_GROUND_CLEARANCE_M
	else:
		_last_eff_sole_y_m = eff_min_y_char


func sample_foot_sole_telemetry_world() -> Dictionary:
	if skeleton == null or not is_inside_tree():
		return {
			"left_foot_world": global_position,
			"right_foot_world": global_position,
			"left_toe_world": global_position,
			"right_toe_world": global_position,
			"sole_min_y_m": _last_eff_sole_y_m,
		}
	var b_lft: int = _bidx("LeftFoot")
	var b_rft: int = _bidx("RightFoot")
	var b_ltoe: int = _bidx("LeftToeBase")
	var b_rtoe: int = _bidx("RightToeBase")
	var g_off := Vector3(0.0, ground_offset_y, 0.0)
	var lf_w: Vector3 = (global_transform * (_char_pos(b_lft) + g_off)) if b_lft >= 0 else global_position
	var rf_w: Vector3 = (global_transform * (_char_pos(b_rft) + g_off)) if b_rft >= 0 else global_position
	var lt_w: Vector3 = (global_transform * (_char_pos(b_ltoe) + g_off)) if b_ltoe >= 0 else lf_w
	var rt_w: Vector3 = (global_transform * (_char_pos(b_rtoe) + g_off)) if b_rtoe >= 0 else rf_w
	return {
		"left_foot_world": lf_w,
		"right_foot_world": rf_w,
		"left_toe_world": lt_w,
		"right_toe_world": rt_w,
		"sole_min_y_m": _last_eff_sole_y_m,
	}


func _record_final_output_pose() -> void:
	var bcount: int = skeleton.get_bone_count()
	if _last_output_rots.size() != bcount:
		_last_output_rots.resize(bcount)
	for bi: int in range(bcount):
		_last_output_rots[bi] = skeleton.get_bone_pose_rotation(bi)
	var b_hips: int = _bidx("Hips")
	if b_hips >= 0:
		_last_output_hips = skeleton.get_bone_pose_position(b_hips)
		_prev_hips_char_q = _char_basis_ortho(b_hips).get_rotation_quaternion()
	var b_ra: int = _bidx("RightArm")
	if b_ra >= 0:
		_prev_arm_char_q = _char_basis_ortho(b_ra).get_rotation_quaternion()
	var b_rh: int = _bidx("RightHand")
	if b_rh >= 0:
		_prev_hand_char_q = _char_basis_ortho(b_rh).get_rotation_quaternion()
		_has_prev_hand_char_q = true


func _apply_decoupled_crossfade(state_key: String, combat_delta: float, anim_clock_in: float = -1.0, clip_is_loop: bool = false) -> void:
	var bcount: int = skeleton.get_bone_count()
	var b_hips: int = _bidx("Hips")
	var raw_hips: Vector3 = skeleton.get_bone_pose_position(b_hips) if b_hips >= 0 else Vector3.ZERO

	if not _pose_initialized or force_instant_pose:
		for bi: int in range(bcount):
			var q: Quaternion = skeleton.get_bone_pose_rotation(bi)
			_last_output_rots[bi] = q
			_from_snapshot_rots[bi] = q
		_last_output_hips = raw_hips
		_from_snapshot_hips = raw_hips
		_prev_clip_id = state_key
		_prev_anim_clock_xfade = anim_clock_in
		_prev_clip_is_loop = clip_is_loop
		if b_hips >= 0:
			_prev_hips_char_q = _char_basis_ortho(b_hips).get_rotation_quaternion()
		_hips_spin_accum_rad = 0.0
		_crossfade_duration = CROSSFADE_WINDOW_SEC
		_crossfade_elapsed = _crossfade_duration
		_pose_initialized = true
		_has_prev_hand_char_q = false
		return

	var wrapped_non_loop: bool = (
		state_key == _prev_clip_id
		and not clip_is_loop
		and anim_clock_in >= 0.0
		and _prev_anim_clock_xfade >= 0.0
		and anim_clock_in < _prev_anim_clock_xfade - 0.08
	)
	if state_key != _prev_clip_id or wrapped_non_loop:
		_hips_spin_accum_rad = 0.0
		var tgt_rh_q: Quaternion = Quaternion.IDENTITY
		var b_rh: int = _bidx("RightHand")
		if b_rh >= 0:
			tgt_rh_q = _char_basis_ortho(b_rh).get_rotation_quaternion()
		var max_bone_ang: float = 0.0
		for bi: int in range(bcount):
			_from_snapshot_rots[bi] = _last_output_rots[bi]
			var ang_b: float = _last_output_rots[bi].angle_to(skeleton.get_bone_pose_rotation(bi))
			if ang_b > max_bone_ang:
				max_bone_ang = ang_b
		var hand_ang: float = _prev_hand_char_q.angle_to(tgt_rh_q) if _has_prev_hand_char_q else 0.0
		var req_dur: float = maxf(max_bone_ang, hand_ang) * 1.55 / deg_to_rad(17.5 * 60.0)
		_crossfade_duration = clampf(maxf(CROSSFADE_WINDOW_SEC, req_dur), CROSSFADE_WINDOW_SEC, 0.34)
		_from_snapshot_hips = _last_output_hips
		_crossfade_elapsed = 0.0
		_prev_clip_id = state_key

	if combat_delta <= 0.000001:
		for bi: int in range(bcount):
			skeleton.set_bone_pose_rotation(bi, _last_output_rots[bi])
		if b_hips >= 0:
			skeleton.set_bone_pose_position(b_hips, _last_output_hips)
		return

	_prev_anim_clock_xfade = anim_clock_in
	_prev_clip_is_loop = clip_is_loop

	if enable_pose_smoothing_filter:
		var alpha_lp: float = 1.0 - exp(-combat_delta * 24.0)
		for bi: int in range(bcount):
			var sm: Quaternion = _last_output_rots[bi].slerp(skeleton.get_bone_pose_rotation(bi), alpha_lp).normalized()
			skeleton.set_bone_pose_rotation(bi, sm)
		if b_hips >= 0:
			skeleton.set_bone_pose_position(b_hips, _last_output_hips.lerp(raw_hips, alpha_lp))
		return

	if _crossfade_elapsed < _crossfade_duration:
		_crossfade_elapsed = minf(_crossfade_duration, _crossfade_elapsed + combat_delta)
		var u: float = clampf(_crossfade_elapsed / _crossfade_duration, 0.0, 1.0)
		var w: float = u * u * (3.0 - 2.0 * u)
		for bi: int in range(bcount):
			var tgt_q: Quaternion = skeleton.get_bone_pose_rotation(bi)
			var out_q: Quaternion = _from_snapshot_rots[bi].slerp(tgt_q, w).normalized()
			skeleton.set_bone_pose_rotation(bi, out_q)
		if b_hips >= 0:
			var out_h: Vector3 = _from_snapshot_hips.lerp(raw_hips, w)
			skeleton.set_bone_pose_position(b_hips, out_h)


func _fk_skel_pose(bi: int) -> Transform3D:
	if bi < 0 or skeleton == null:
		return Transform3D.IDENTITY
	var xf: Transform3D = skeleton.get_bone_pose(bi)
	var p: int = skeleton.get_bone_parent(bi)
	while p >= 0:
		xf = skeleton.get_bone_pose(p) * xf
		p = skeleton.get_bone_parent(p)
	return xf


func _char_pos(bi: int) -> Vector3:
	return (_skel_to_char * _fk_skel_pose(bi)).origin


func _char_basis_ortho(bi: int) -> Basis:
	return (_skel_to_char.basis * _fk_skel_pose(bi).basis).orthonormalized()


func _aim_bone_to_child_char(bi: int, child_bi: int, tgt_dir_char: Vector3) -> void:
	if bi < 0 or child_bi < 0 or tgt_dir_char.length_squared() < 1e-8:
		return
	var cur_d: Vector3 = (_char_pos(child_bi) - _char_pos(bi)).normalized()
	var q_d: Quaternion = Quaternion(cur_d, tgt_dir_char.normalized())
	var p_bi: int = skeleton.get_bone_parent(bi)
	var parent_b: Basis = _char_basis_ortho(p_bi) if p_bi >= 0 else _skel_to_char.basis.orthonormalized()
	var new_b: Basis = (Basis(q_d) * _char_basis_ortho(bi)).orthonormalized()
	skeleton.set_bone_pose_rotation(bi, (parent_b.inverse() * new_b).get_rotation_quaternion())


func _clamp_bone_twist_local(bi: int, child_bi: int, lim_r: float) -> void:
	if not _rest_local_rots.has(bi):
		return
	var rq: Quaternion = _rest_local_rots[bi] as Quaternion
	var cq: Quaternion = skeleton.get_bone_pose_rotation(bi)
	var rel: Quaternion = (rq.inverse() * cq).normalized()
	if rel.w < 0.0:
		rel = -rel
	var shaft_raw: Vector3 = skeleton.get_bone_rest(child_bi).origin
	var shaft: Vector3 = shaft_raw.normalized() if shaft_raw.length_squared() > 1e-8 else Vector3.UP
	var prj: Vector3 = shaft * Vector3(rel.x, rel.y, rel.z).dot(shaft)
	var tw: Quaternion = Quaternion(prj.x, prj.y, prj.z, rel.w)
	tw = Quaternion.IDENTITY if tw.length_squared() < 1e-8 else tw.normalized()
	var sw: Quaternion = (rel * tw.inverse()).normalized()
	var ax_v: Vector3 = Vector3(tw.x, tw.y, tw.z)
	var sang: float = 2.0 * atan2(ax_v.length(), tw.w)
	if ax_v.dot(shaft) < 0.0:
		sang = -sang
	skeleton.set_bone_pose_rotation(bi, (rq * sw * Quaternion(shaft, clampf(sang, -lim_r, lim_r))).normalized())


func _solve_two_bone_limb_ik_char(b_upper: int, b_lower: int, b_end: int, target_end: Vector3, pole_dir: Vector3, max_twist_deg: float, align_hinge: bool = true) -> void:
	var p0: Vector3 = _char_pos(b_upper)
	var p1: Vector3 = _char_pos(b_lower)
	var p2: Vector3 = _char_pos(b_end)
	var l1: float = p0.distance_to(p1)
	var l2: float = p1.distance_to(p2)
	if l1 < 1e-4 or l2 < 1e-4:
		return
	var to_t: Vector3 = target_end - p0
	var dist: float = clampf(to_t.length(), absf(l1 - l2) + 0.005, (l1 + l2) - 0.003)
	var dn: Vector3 = to_t.normalized() if to_t.length_squared() > 1e-8 else Vector3.DOWN
	var cos_a: float = clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var sin_a: float = sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
	var po: Vector3 = pole_dir - dn * pole_dir.dot(dn)
	if po.length_squared() < 1e-6:
		po = Vector3.BACK - dn * Vector3.BACK.dot(dn)
		if po.length_squared() < 1e-6:
			po = Vector3.RIGHT - dn * Vector3.RIGHT.dot(dn)
	po = po.normalized()

	var use_hinge: bool = align_hinge and _limb_hinge_local.has(b_upper)
	var h_loc: Vector3 = (_limb_hinge_local[b_upper] as Vector3) if use_hinge else Vector3.RIGHT
	if use_hinge:
		var orig_q_u: Quaternion = skeleton.get_bone_pose_rotation(b_upper)
		_aim_bone_to_child_char(b_upper, b_lower, dn)
		_clamp_bone_twist_local(b_upper, b_lower, 0.0)
		var h_zero: Vector3 = _char_basis_ortho(b_upper) * h_loc
		h_zero = h_zero - dn * h_zero.dot(dn)
		if h_zero.length_squared() > 1e-6:
			h_zero = h_zero.normalized()
			var n_des: Vector3 = po.cross(dn).normalized()
			var req_tw: float = atan2(h_zero.cross(n_des).dot(dn), h_zero.dot(n_des))
			var lim_r0: float = deg_to_rad(max_twist_deg)
			var cl_tw: float = clampf(req_tw, -lim_r0, lim_r0)
			if absf(cl_tw - req_tw) > 1e-4:
				var n_cl: Vector3 = (Basis(dn, cl_tw) * h_zero).normalized()
				po = dn.cross(n_cl).normalized()
		skeleton.set_bone_pose_rotation(b_upper, orig_q_u)

	var mid_tgt: Vector3 = p0 + dn * (l1 * cos_a) + po * (l1 * sin_a)
	var u_1: Vector3 = (mid_tgt - p0).normalized()
	_aim_bone_to_child_char(b_upper, b_lower, u_1)

	var p_end_tgt: Vector3 = p0 + dn * dist
	var aim_dir_le: Vector3 = p_end_tgt - _char_pos(b_lower)
	if use_hinge:
		var n_geom: Vector3 = po.cross(dn).normalized()
		var h_live: Vector3 = _char_basis_ortho(b_upper) * h_loc
		h_live = h_live - u_1 * h_live.dot(u_1)
		if h_live.length_squared() > 1e-6:
			h_live = h_live.normalized()
			var phi: float = atan2(h_live.cross(n_geom).dot(u_1), h_live.dot(n_geom))
			var p_bi_u: int = skeleton.get_bone_parent(b_upper)
			var par_b_u: Basis = _char_basis_ortho(p_bi_u) if p_bi_u >= 0 else _skel_to_char.basis.orthonormalized()
			var new_b_u: Basis = (Basis(u_1, phi) * _char_basis_ortho(b_upper)).orthonormalized()
			skeleton.set_bone_pose_rotation(b_upper, (par_b_u.inverse() * new_b_u).get_rotation_quaternion())
		_clamp_bone_twist_local(b_upper, b_lower, deg_to_rad(max_twist_deg + 4.0))
		var p_low_now: Vector3 = _char_pos(b_lower)
		var u1_now: Vector3 = (p_low_now - p0).normalized()
		var u2_raw: Vector3 = (p_end_tgt - p_low_now).normalized()
		var flex_r: float = acos(clampf(u1_now.dot(u2_raw), -1.0, 1.0))
		var h_aft: Vector3 = _char_basis_ortho(b_upper) * h_loc
		h_aft = h_aft - u1_now * h_aft.dot(u1_now)
		if h_aft.length_squared() > 1e-6 and flex_r > 1e-4:
			aim_dir_le = (Basis(h_aft.normalized(), flex_r) * u1_now) * l2
	else:
		_clamp_bone_twist_local(b_upper, b_lower, deg_to_rad(max_twist_deg))

	_aim_bone_to_child_char(b_lower, b_end, aim_dir_le)


func _solve_two_bone_arm_ik_char(b_arm: int, b_farm: int, b_hand: int, target_wrist: Vector3, pole_dir: Vector3) -> void:
	_solve_two_bone_limb_ik_char(b_arm, b_farm, b_hand, target_wrist, pole_dir, 28.0, false)


func _clamp_right_wrist_cone_and_twist(max_cone_deg: float, max_twist_deg: float) -> void:
	var b_rf: int = _bidx("RightForeArm")
	var b_rh: int = _bidx("RightHand")
	var b_m1: int = _bidx("RightHandMiddle1")
	if b_rf < 0 or b_rh < 0 or b_m1 < 0:
		return

	# 1. Limit local radiocarpal axial twist relative to rest (distributing excess twist to forearm within +-75 deg)
	if _rest_local_rots.has(b_rh):
		var rq_h: Quaternion = _rest_local_rots[b_rh] as Quaternion
		var cq_h: Quaternion = skeleton.get_bone_pose_rotation(b_rh)
		var rel_h: Quaternion = (rq_h.inverse() * cq_h).normalized()
		if rel_h.w < 0.0:
			rel_h = -rel_h
		var shaft_h_raw: Vector3 = skeleton.get_bone_rest(b_m1).origin
		var shaft_h: Vector3 = shaft_h_raw.normalized() if shaft_h_raw.length_squared() > 1e-8 else Vector3.UP
		var prj_h: Vector3 = shaft_h * Vector3(rel_h.x, rel_h.y, rel_h.z).dot(shaft_h)
		var tw_h: Quaternion = Quaternion(prj_h.x, prj_h.y, prj_h.z, rel_h.w).normalized()
		var sw_h: Quaternion = (rel_h * tw_h.inverse()).normalized()
		var ax_h: Vector3 = Vector3(tw_h.x, tw_h.y, tw_h.z)
		var tw_ang: float = 2.0 * atan2(ax_h.length(), tw_h.w)
		if ax_h.dot(shaft_h) < 0.0:
			tw_ang = -tw_ang
		var max_tw_r: float = deg_to_rad(max_twist_deg)
		if absf(tw_ang) > max_tw_r:
			var excess_tw: float = tw_ang - clampf(tw_ang, -max_tw_r, max_tw_r)
			if _rest_local_rots.has(b_rf):
				var rq_f: Quaternion = _rest_local_rots[b_rf] as Quaternion
				var cq_f: Quaternion = skeleton.get_bone_pose_rotation(b_rf)
				var shaft_f_raw: Vector3 = skeleton.get_bone_rest(b_rh).origin
				var shaft_f: Vector3 = shaft_f_raw.normalized() if shaft_f_raw.length_squared() > 1e-8 else Vector3.UP
				var add_f: Quaternion = Quaternion(shaft_f, clampf(excess_tw * 0.70, deg_to_rad(-45.0), deg_to_rad(45.0)))
				var cand_f: Quaternion = (cq_f * add_f).normalized()
				var rel_f: Quaternion = (rq_f.inverse() * cand_f).normalized()
				if rel_f.w < 0.0:
					rel_f = -rel_f
				var prj_f: Vector3 = shaft_f * Vector3(rel_f.x, rel_f.y, rel_f.z).dot(shaft_f)
				var tw_f: Quaternion = Quaternion(prj_f.x, prj_f.y, prj_f.z, rel_f.w).normalized()
				var sw_f: Quaternion = (rel_f * tw_f.inverse()).normalized()
				var ax_f: Vector3 = Vector3(tw_f.x, tw_f.y, tw_f.z)
				var f_ang: float = 2.0 * atan2(ax_f.length(), tw_f.w)
				if ax_f.dot(shaft_f) < 0.0:
					f_ang = -f_ang
				var lim_f: float = deg_to_rad(75.0)
				skeleton.set_bone_pose_rotation(b_rf, (rq_f * sw_f * Quaternion(shaft_f, clampf(f_ang, -lim_f, lim_f))).normalized())
			var clamped_tw: float = clampf(tw_ang, -max_tw_r, max_tw_r)
			skeleton.set_bone_pose_rotation(b_rh, (rq_h * sw_h * Quaternion(shaft_h, clamped_tw)).normalized())

	# 2. Enforce exact Character-Space forearm-to-palm cone angle <= max_cone_deg for BOTH Middle1 and MCP-average!
	var b_i1: int = _bidx("RightHandIndex1")
	var b_r1: int = _bidx("RightHandRing1")
	var b_p1: int = _bidx("RightHandPinky1")
	for _cone_pass: int in range(2):
		var p_rf: Vector3 = _char_pos(b_rf)
		var p_rh: Vector3 = _char_pos(b_rh)
		var v_forearm: Vector3 = (p_rh - p_rf).normalized()
		if v_forearm.length_squared() < 0.25:
			return
		var p_m1: Vector3 = _char_pos(b_m1)
		var v_mid: Vector3 = (p_m1 - p_rh).normalized()
		var worst_vec: Vector3 = v_mid
		var worst_ang: float = acos(clampf(v_forearm.dot(v_mid), -1.0, 1.0)) if v_mid.length_squared() >= 0.25 else 0.0
		if b_i1 >= 0 and b_r1 >= 0 and b_p1 >= 0:
			var mcp_avg: Vector3 = (_char_pos(b_i1) + p_m1 + _char_pos(b_r1) + _char_pos(b_p1)) * 0.25
			var v_mcp: Vector3 = (mcp_avg - p_rh).normalized()
			if v_mcp.length_squared() >= 0.25:
				var ang_mcp: float = acos(clampf(v_forearm.dot(v_mcp), -1.0, 1.0))
				if ang_mcp > worst_ang:
					worst_ang = ang_mcp
					worst_vec = v_mcp
		var max_cone_r: float = deg_to_rad(max_cone_deg)
		if worst_ang <= max_cone_r:
			break
		var bend_axis: Vector3 = worst_vec.cross(v_forearm)
		if bend_axis.length_squared() < 1e-8:
			bend_axis = _char_basis_ortho(b_rh).x
		bend_axis = bend_axis.normalized()
		var q_fix_char: Quaternion = Quaternion(bend_axis, (worst_ang - max_cone_r) + deg_to_rad(0.4))
		var rf_char_b: Basis = _char_basis_ortho(b_rf)
		var new_rh_char_b: Basis = (Basis(q_fix_char) * _char_basis_ortho(b_rh)).orthonormalized()
		skeleton.set_bone_pose_rotation(b_rh, (rf_char_b.inverse() * new_rh_char_b).get_rotation_quaternion())


func _enforce_post_pose_right_wrist_limits_and_slew(combat_delta: float) -> void:
	var b_ra: int = _bidx("RightArm")
	var b_rf: int = _bidx("RightForeArm")
	var b_rh: int = _bidx("RightHand")
	if b_ra < 0 or b_rf < 0 or b_rh < 0:
		return
	_clamp_right_wrist_cone_and_twist(30.0, 18.0)

	if not force_instant_pose and _has_prev_hand_char_q and combat_delta > 0.00001 and b_ra < _last_output_rots.size() and b_rf < _last_output_rots.size() and b_rh < _last_output_rots.size():
		var rate_mul: float = clampf(combat_delta * 60.0, 0.25, 4.5)
		var max_step_r: float = deg_to_rad(18.0) * rate_mul
		# Compensate full-body Hips spins (e.g. 360 deg root-yaw whirls) so rigid body spin does NOT pin RightArm behind the back!
		var ref_hand_q: Quaternion = _prev_hand_char_q
		var b_hips: int = _bidx("Hips")
		if b_hips >= 0:
			var cur_hips_q: Quaternion = _char_basis_ortho(b_hips).get_rotation_quaternion()
			var prev_hips_q: Quaternion = _prev_hips_char_q
			if prev_hips_q.dot(cur_hips_q) < 0.0:
				cur_hips_q = -cur_hips_q
			var hips_delta_q: Quaternion = (cur_hips_q * prev_hips_q.inverse()).normalized()
			if hips_delta_q.w < 0.0:
				hips_delta_q = -hips_delta_q
			var hips_step_r: float = 2.0 * atan2(Vector3(hips_delta_q.x, hips_delta_q.y, hips_delta_q.z).length(), hips_delta_q.w)
			# Accumulate sustained high-rate root spin (e.g. 360 deg root-yaw whirls) while decaying on normal waist twists
			if hips_step_r >= deg_to_rad(10.0) * rate_mul:
				_hips_spin_accum_rad = minf(TAU, _hips_spin_accum_rad + hips_step_r)
			else:
				_hips_spin_accum_rad = maxf(0.0, _hips_spin_accum_rad - deg_to_rad(28.0) * rate_mul)
			var spin_comp_w: float = (
				smoothstep(deg_to_rad(11.0) * rate_mul, deg_to_rad(16.0) * rate_mul, hips_step_r)
				* smoothstep(deg_to_rad(40.0), deg_to_rad(56.0), _hips_spin_accum_rad)
			)
			if spin_comp_w > 0.001:
				var comp_q: Quaternion = Quaternion.IDENTITY.slerp(hips_delta_q, spin_comp_w).normalized()
				ref_hand_q = (comp_q * _prev_hand_char_q).normalized()

		var tgt_hand_q: Quaternion = _char_basis_ortho(b_rh).get_rotation_quaternion()
		var raw_step: float = ref_hand_q.angle_to(tgt_hand_q)
		if raw_step > max_step_r:
			# Slerp RightArm, RightForeArm, and RightHand strictly in LOCAL bone space inside their [prev, cur] anatomical hull
			# so a rotating chest/shoulder never induces artificial humerus counter-twist or breaks the 1-DOF elbow hinge!
			var prev_ra_loc: Quaternion = _last_output_rots[b_ra]
			var tgt_ra_loc: Quaternion = skeleton.get_bone_pose_rotation(b_ra)
			if prev_ra_loc.dot(tgt_ra_loc) < 0.0:
				tgt_ra_loc = -tgt_ra_loc
			var prev_rf_loc: Quaternion = _last_output_rots[b_rf]
			var tgt_rf_loc: Quaternion = skeleton.get_bone_pose_rotation(b_rf)
			if prev_rf_loc.dot(tgt_rf_loc) < 0.0:
				tgt_rf_loc = -tgt_rf_loc
			var prev_rh_loc: Quaternion = _last_output_rots[b_rh]
			var tgt_rh_loc: Quaternion = skeleton.get_bone_pose_rotation(b_rh)
			if prev_rh_loc.dot(tgt_rh_loc) < 0.0:
				tgt_rh_loc = -tgt_rh_loc

			var t_lo: float = 0.0
			var t_hi: float = 1.0
			var t_cur: float = clampf(max_step_r / maxf(1e-5, raw_step), 0.02, 0.98)
			for _it: int in range(6):
				skeleton.set_bone_pose_rotation(b_ra, prev_ra_loc.slerp(tgt_ra_loc, t_cur).normalized())
				skeleton.set_bone_pose_rotation(b_rf, prev_rf_loc.slerp(tgt_rf_loc, t_cur).normalized())
				skeleton.set_bone_pose_rotation(b_rh, prev_rh_loc.slerp(tgt_rh_loc, t_cur).normalized())
				var step_now: float = ref_hand_q.angle_to(_char_basis_ortho(b_rh).get_rotation_quaternion())
				if absf(step_now - max_step_r) < deg_to_rad(0.35):
					break
				if step_now > max_step_r:
					t_hi = t_cur
				else:
					t_lo = t_cur
				t_cur = 0.5 * (t_lo + t_hi)
			var post_step: float = ref_hand_q.angle_to(_char_basis_ortho(b_rh).get_rotation_quaternion())
			if post_step > deg_to_rad(19.0) * rate_mul:
				skeleton.set_bone_pose_rotation(b_ra, prev_ra_loc.slerp(tgt_ra_loc, t_lo).normalized())
				skeleton.set_bone_pose_rotation(b_rf, prev_rf_loc.slerp(tgt_rf_loc, t_lo).normalized())
				skeleton.set_bone_pose_rotation(b_rh, prev_rh_loc.slerp(tgt_rh_loc, t_lo).normalized())
				post_step = ref_hand_q.angle_to(_char_basis_ortho(b_rh).get_rotation_quaternion())

			# If pure torso/Spine2 rotation alone caused even t=0 local arm pose to exceed max_step_r,
			# apply a small bounded rigid-arm counter-rotation ONLY on the ball-and-socket shoulder (RightArm),
			# leaving RightForeArm (1-DOF hinge) & RightHand untouched and hard-clamping humerus twist <= 80 deg.
			if post_step > deg_to_rad(19.2) * rate_mul:
				var cur_hand_q: Quaternion = _char_basis_ortho(b_rh).get_rotation_quaternion()
				var q_ref_use: Quaternion = ref_hand_q
				if q_ref_use.dot(cur_hand_q) < 0.0:
					cur_hand_q = -cur_hand_q
				var excess_r: float = clampf(post_step - max_step_r, 0.0, deg_to_rad(16.0) * rate_mul)
				var frac_back: float = clampf(excess_r / maxf(1e-5, post_step), 0.0, 0.65)
				var q_back_char: Quaternion = Quaternion.IDENTITY.slerp((q_ref_use * cur_hand_q.inverse()).normalized(), frac_back).normalized()
				var p_ra_idx: int = skeleton.get_bone_parent(b_ra)
				var par_ra_b: Basis = _char_basis_ortho(p_ra_idx) if p_ra_idx >= 0 else _skel_to_char.basis.orthonormalized()
				var new_ra_b: Basis = (Basis(q_back_char) * _char_basis_ortho(b_ra)).orthonormalized()
				skeleton.set_bone_pose_rotation(b_ra, (par_ra_b.inverse() * new_ra_b).orthonormalized().get_rotation_quaternion())
				_clamp_bone_twist_local(b_ra, b_rf, deg_to_rad(80.0))

			_clamp_right_wrist_cone_and_twist(30.5, 18.0)


func _sync_bone_attachments_immediate() -> void:
	if skeleton == null:
		return
	if spine_attach != null and is_instance_valid(spine_attach):
		var b_sp2: int = _bidx("Spine2")
		if b_sp2 >= 0:
			spine_attach.transform = _fk_skel_pose(b_sp2)
	if hand_r_attach != null and is_instance_valid(hand_r_attach):
		var b_rh: int = _bidx("RightHand")
		if b_rh >= 0:
			hand_r_attach.transform = _fk_skel_pose(b_rh)


func _solve_draw_sheathe_ik_and_handover(combat_delta: float) -> bool:
	if scabbard_pivot == null or hand_grip_socket == null or weapon_mesh_node == null:
		return false

	var u: float = clampf(draw_progress_u, 0.0, 1.0)
	if u <= 0.0001:
		scabbard_pivot.transform = Transform3D(_scabbard_rest_basis_m, _scabbard_rest_origin_m)
		if _sword_in_hand_parent:
			_attach_sword_to_parent(false)
		weapon_mesh_node.transform = Transform3D.IDENTITY
		return false

	if u >= 0.9999:
		scabbard_pivot.transform = Transform3D(_scabbard_rest_basis_m, _scabbard_rest_origin_m)
		if not _sword_in_hand_parent:
			_attach_sword_to_parent(true)
		weapon_mesh_node.transform = Transform3D.IDENTITY
		_apply_grip_quats(1.0)
		return false

	var b_spine2: int = _bidx("Spine2")
	var b_rarm: int = _bidx("RightArm")
	var b_rfarm: int = _bidx("RightForeArm")
	var b_rhand: int = _bidx("RightHand")
	var b_larm: int = _bidx("LeftArm")
	var b_lfarm: int = _bidx("LeftForeArm")
	var b_lhand: int = _bidx("LeftHand")

	# Cache authored clip arm rotations (at u=1.0 target) BEFORE Spine2 assist / IK solve
	var base_q_ra: Quaternion = skeleton.get_bone_pose_rotation(b_rarm)
	var base_q_rf: Quaternion = skeleton.get_bone_pose_rotation(b_rfarm)
	var base_q_rh: Quaternion = skeleton.get_bone_pose_rotation(b_rhand)
	var base_q_la: Quaternion = skeleton.get_bone_pose_rotation(b_larm)
	var base_q_lf: Quaternion = skeleton.get_bone_pose_rotation(b_lfarm)

	var sock_xf: Transform3D = hand_grip_socket.transform
	var clip_hand_char: Transform3D = Transform3D(_char_basis_ortho(b_rhand), _char_pos(b_rhand))
	var clip_sword_char: Transform3D = clip_hand_char * sock_xf

	# Baldric hinge of scabbard during extraction/insertion [0.34 .. 0.78] (relaxes back during [0.78 .. 1.00])
	var slide_t: float = 0.0
	if u >= DRAW_CONTACT_U and u <= DRAW_CLEAR_MOUTH_U:
		var su: float = (u - DRAW_CONTACT_U) / (DRAW_CLEAR_MOUTH_U - DRAW_CONTACT_U)
		slide_t = su * su * (3.0 - 2.0 * su)
	elif u > DRAW_CLEAR_MOUTH_U:
		var ru: float = (u - DRAW_CLEAR_MOUTH_U) / (1.0 - DRAW_CLEAR_MOUTH_U)
		slide_t = 1.0 - ru * ru * (3.0 - 2.0 * ru)

	# Gentle anatomical Spine2 yaw/lean assist (zero slope at u=0.34, u=0.78, and u=1.00!)
	var torso_bell: float = slide_t
	_rot_bone_char_axis("Spine2", Vector3.UP, deg_to_rad(-6.5) * torso_bell)
	_rot_bone_char_axis("Spine2", Vector3.RIGHT, deg_to_rad(4.5) * torso_bell)

	# Reachable dorsal-to-front trajectory + wrist-aligned sword Y-axis (forearm-to-palm <= 55 deg at u=0.78!)
	var active_z_scab: Vector3 = Vector3(-0.34, +0.30, +0.891).normalized()
	var active_y_raw: Vector3 = Vector3(-0.24, -0.22, +0.945).normalized()
	var active_x_scab: Vector3 = active_y_raw.cross(active_z_scab).normalized()
	var active_y_scab: Vector3 = active_z_scab.cross(active_x_scab).normalized()
	var active_scab_basis: Basis = Basis(active_x_scab, active_y_scab, active_z_scab).orthonormalized()
	var active_scab_origin: Vector3 = Vector3(+0.035, -0.150, -0.370)

	var cur_scab_q: Quaternion = _scabbard_rest_basis_m.get_rotation_quaternion().slerp(
		active_scab_basis.get_rotation_quaternion(), slide_t
	).normalized()
	var cur_scab_o: Vector3 = _scabbard_rest_origin_m.lerp(active_scab_origin, slide_t)
	scabbard_pivot.transform = Transform3D(Basis(cur_scab_q), cur_scab_o)

	# Switch parent strictly across DRAW_CONTACT_U = 0.34 (< 0.05mm world handover!)
	var should_be_in_hand: bool = (u >= DRAW_CONTACT_U)
	if should_be_in_hand != _sword_in_hand_parent:
		_attach_sword_to_parent(should_be_in_hand)

	var spine2_live_char: Transform3D = _skel_to_char * _fk_skel_pose(b_spine2)
	var back_mount_char: Transform3D = spine2_live_char * back_mount.transform
	var scab_char_xf: Transform3D = back_mount_char * scabbard_pivot.transform

	var pull_dist_m: float = 0.0
	if u > DRAW_CONTACT_U:
		var pu: float = clampf((u - DRAW_CONTACT_U) / (DRAW_CLEAR_MOUTH_U - DRAW_CONTACT_U), 0.0, 1.0)
		var ps: float = pu * pu * (3.0 - 2.0 * pu)
		pull_dist_m = 0.815 * ps

	# Evaluate exact koiguchi-clearance transform at u = 0.78 so u in [0.78, 1.00] is C1-continuous!
	var scab_at_078_char: Transform3D = back_mount_char * Transform3D(active_scab_basis, active_scab_origin)
	var koiguchi_exit_sword_char: Transform3D = Transform3D(
		scab_at_078_char.basis.orthonormalized(),
		scab_at_078_char.origin + scab_at_078_char.basis.z.normalized() * 0.815
	)

	var s_exit: float = 0.0
	var w_exit: float = 1.0
	var desired_sword_char: Transform3D
	if u <= DRAW_CLEAR_MOUTH_U:
		desired_sword_char = Transform3D(
			scab_char_xf.basis.orthonormalized(),
			scab_char_xf.origin + scab_char_xf.basis.z.normalized() * pull_dist_m
		)
	else:
		var xu: float = clampf((u - DRAW_CLEAR_MOUTH_U) / (1.0 - DRAW_CLEAR_MOUTH_U), 0.0, 1.0)
		s_exit = xu * xu * xu * (xu * (xu * 6.0 - 15.0) + 10.0)
		w_exit = 1.0 - s_exit
		var q_sw_exit: Quaternion = koiguchi_exit_sword_char.basis.get_rotation_quaternion().slerp(
			clip_sword_char.basis.orthonormalized().get_rotation_quaternion(), s_exit
		).normalized()
		var o_sw_exit: Vector3 = koiguchi_exit_sword_char.origin.lerp(clip_sword_char.origin, s_exit)
		desired_sword_char = Transform3D(Basis(q_sw_exit), o_sw_exit)

	var desired_hand_char: Transform3D = desired_sword_char * sock_xf.affine_inverse()

	# Smooth elbow pole transition across pull_dist_m (naturally lowered swordsman elbows at u=0.78, zero T-pose flare!)
	var pole_t: float = smoothstep(0.18, 0.56, pull_dist_m)
	var elbow_pole_r: Vector3 = Vector3(-0.68, +0.18, -0.58).normalized().lerp(
		Vector3(-0.46, -0.62, +0.64).normalized(), pole_t
	).normalized()
	_solve_two_bone_arm_ik_char(b_rarm, b_rfarm, b_rhand, desired_hand_char.origin, elbow_pole_r)
	var upd_rf_b: Basis = _char_basis_ortho(b_rfarm)
	skeleton.set_bone_pose_rotation(b_rhand, (upd_rf_b.inverse() * desired_hand_char.basis.orthonormalized()).get_rotation_quaternion())
	_clamp_right_wrist_cone_and_twist(58.0, 28.0)

	# Left hand steadies scabbard Jianzhi slide during active draw/sheathe with relaxed downward elbow
	var jianzhi_char: Vector3 = scab_char_xf.origin - scab_char_xf.basis.z.normalized() * 0.26 + Vector3(+0.03, -0.04, +0.10)
	_solve_two_bone_arm_ik_char(b_larm, b_lfarm, b_lhand, jianzhi_char, Vector3(+0.42, -0.72, +0.55).normalized())

	var ik_q_ra: Quaternion = skeleton.get_bone_pose_rotation(b_rarm)
	var ik_q_rf: Quaternion = skeleton.get_bone_pose_rotation(b_rfarm)
	var ik_q_rh: Quaternion = skeleton.get_bone_pose_rotation(b_rhand)
	var ik_q_la: Quaternion = skeleton.get_bone_pose_rotation(b_larm)
	var ik_q_lf: Quaternion = skeleton.get_bone_pose_rotation(b_lfarm)

	var w_ik: float = 1.0
	if u < DRAW_CONTACT_U:
		var eu: float = u / DRAW_CONTACT_U
		w_ik = eu * eu * (3.0 - 2.0 * eu)
	elif u > DRAW_CLEAR_MOUTH_U:
		w_ik = w_exit

	skeleton.set_bone_pose_rotation(b_rarm, base_q_ra.slerp(ik_q_ra, w_ik).normalized())
	skeleton.set_bone_pose_rotation(b_rfarm, base_q_rf.slerp(ik_q_rf, w_ik).normalized())
	skeleton.set_bone_pose_rotation(b_rhand, base_q_rh.slerp(ik_q_rh, w_ik).normalized())
	_enforce_post_pose_right_wrist_limits_and_slew(combat_delta)

	var w_left: float = w_ik * 0.85
	skeleton.set_bone_pose_rotation(b_larm, base_q_la.slerp(ik_q_la, w_left).normalized())
	skeleton.set_bone_pose_rotation(b_lfarm, base_q_lf.slerp(ik_q_lf, w_left).normalized())

	var w_grip: float = 1.0 if u >= DRAW_CONTACT_U else clampf((u - 0.10) / (DRAW_CONTACT_U - 0.10), 0.0, 1.0)
	_apply_grip_quats(w_grip)

	# C1-continuous residual socket compensation across u=0.34..0.78..1.00 (0.00mm jump at u=0.34 AND u=0.78!)
	if _sword_in_hand_parent:
		var live_hand_char: Transform3D = Transform3D(_char_basis_ortho(b_rhand), _char_pos(b_rhand))
		var live_sock_char: Transform3D = live_hand_char * sock_xf
		var err_xf: Transform3D = live_sock_char.affine_inverse() * desired_sword_char
		if u <= DRAW_CLEAR_MOUTH_U:
			weapon_mesh_node.transform = err_xf
		else:
			var q_err: Quaternion = err_xf.basis.orthonormalized().get_rotation_quaternion()
			var q_blend: Quaternion = Quaternion.IDENTITY.slerp(q_err, w_exit).normalized()
			weapon_mesh_node.transform = Transform3D(Basis(q_blend), err_xf.origin * w_exit)
	else:
		weapon_mesh_node.transform = Transform3D.IDENTITY
	return true


func _apply_grip_quats(weight: float) -> void:
	if weight <= 0.001:
		return
	for bn: String in _grip_quats.keys():
		var bi: int = _bidx(bn)
		if bi >= 0:
			var tgt_q: Quaternion = _grip_quats[bn] as Quaternion
			if weight >= 0.999:
				skeleton.set_bone_pose_rotation(bi, tgt_q)
			else:
				skeleton.set_bone_pose_rotation(bi, skeleton.get_bone_pose_rotation(bi).slerp(tgt_q, weight).normalized())


func _closest_point_on_segment(p: Vector3, a: Vector3, b: Vector3) -> Vector3:
	var ab: Vector3 = b - a
	var len2: float = ab.length_squared()
	if len2 < 1e-8:
		return a
	var t: float = clampf((p - a).dot(ab) / len2, 0.0, 1.0)
	return a + ab * t


func _step_secondary_bone_chains_with_colliders(state: String, combat_delta: float, actor_yaw: float) -> void:
	# Audit #6: Spring-damper Ponytail_1..4 & Hem_*_1..2 with live 3D scabbard + upper-back + thigh capsule projection!
	var cur_w_orig: Vector3 = global_position if is_inside_tree() else Vector3.ZERO
	var b_hips: int = _bidx("Hips")
	var cur_hips_c: Vector3 = _char_pos(b_hips) if b_hips >= 0 else Vector3(0.0, 0.94, 0.0)

	if not _has_motion_hist or force_instant_pose:
		_prev_world_origin = cur_w_orig
		_prev_actor_yaw = actor_yaw
		_prev_hips_char = cur_hips_c
		_vel_char_smooth = Vector3.ZERO
		_yaw_rate_smooth = 0.0
		_has_motion_hist = true

	if combat_delta > 0.00001:
		var dt: float = minf(combat_delta, 0.05)
		var world_v: Vector3 = (cur_w_orig - _prev_world_origin) / dt
		var inv_yaw_b: Basis = Basis(Vector3.UP, -actor_yaw)
		var local_v: Vector3 = inv_yaw_b * world_v + (cur_hips_c - _prev_hips_char) / dt
		if world_v.length_squared() < 0.01:
			if state == "run" or state == "dash":
				local_v.z += 3.6
			elif state == "walk":
				local_v.z += 1.5
		_vel_char_smooth = _vel_char_smooth.lerp(local_v, minf(1.0, dt * 12.0))

		var dyaw: float = wrapf(actor_yaw - _prev_actor_yaw, -PI, PI)
		_yaw_rate_smooth = lerpf(_yaw_rate_smooth, dyaw / dt, minf(1.0, dt * 14.0))
		_prev_world_origin = cur_w_orig
		_prev_actor_yaw = actor_yaw
		_prev_hips_char = cur_hips_c

		var fwd_speed: float = clampf(_vel_char_smooth.z, -4.5, 5.5)
		var lat_speed: float = clampf(_vel_char_smooth.x, -4.0, 4.0)
		var vert_speed: float = clampf(_vel_char_smooth.y, -3.0, 3.0)
		var breeze: float = sin(_life_clock * 2.4) * 0.024

		# Gentle +X (left-shoulder) rest drape bias keeps hair clear of right-slung diagonal scabbard/hilt
		var lateral_scab_bias: float = 0.22 if (scabbard_pivot != null and not _sword_in_hand_parent) else 0.12
		for i: int in range(4):
			var chain_f: float = float(i + 1) / 4.0
			var tgt_pitch: float = clampf(fwd_speed * 0.045 * chain_f - vert_speed * 0.035 * chain_f + absf(_yaw_rate_smooth) * 0.018, -0.02, 0.24)
			var tgt_roll: float = clampf(-lateral_scab_bias * chain_f - _yaw_rate_smooth * 0.050 * chain_f - lat_speed * 0.045 * chain_f + breeze * chain_f, -0.45, 0.28)
			var tgt_v2: Vector2 = Vector2(tgt_pitch, tgt_roll)
			var stiff: float = lerpf(85.0, 48.0, chain_f)
			var damp: float = lerpf(13.5, 8.8, chain_f)
			var acc: Vector2 = (tgt_v2 - _ponytail_angles[i]) * stiff - _ponytail_vels[i] * damp
			_ponytail_vels[i] += acc * dt
			_ponytail_angles[i] += _ponytail_vels[i] * dt
			if _ponytail_angles[i].x < -0.015:
				_ponytail_angles[i].x = -0.015
				if _ponytail_vels[i].x < 0.0:
					_ponytail_vels[i].x = 0.0

		var b_lul: int = _bidx("LeftUpLeg")
		var b_llg: int = _bidx("LeftLeg")
		var b_rul: int = _bidx("RightUpLeg")
		var b_rlg: int = _bidx("RightLeg")
		var l_knee_rel: Vector3 = (_char_pos(b_llg) - _char_pos(b_lul)) if (b_lul >= 0 and b_llg >= 0) else Vector3(0.0, -0.4, 0.0)
		var r_knee_rel: Vector3 = (_char_pos(b_rlg) - _char_pos(b_rul)) if (b_rul >= 0 and b_rlg >= 0) else Vector3(0.0, -0.4, 0.0)

		var fwd_thigh_push: float = maxf(0.0, maxf(l_knee_rel.z, r_knee_rel.z) / 0.38) * 0.52
		var back_thigh_push: float = maxf(0.0, maxf(-l_knee_rel.z, -r_knee_rel.z) / 0.38) * 0.42 + clampf(fwd_speed * 0.045, 0.0, 0.25)
		var side_l_push: float = maxf(0.0, (l_knee_rel.x - 0.04) / 0.32) * 0.48 + clampf(-_yaw_rate_smooth * 0.04, 0.0, 0.22)
		var side_r_push: float = maxf(0.0, (-r_knee_rel.x - 0.04) / 0.32) * 0.48 + clampf(+_yaw_rate_smooth * 0.04, 0.0, 0.22)

		var down_flare: float = 0.56 if state == "down" else 0.0
		var hem_targets: Dictionary = {
			"Hem_Front": Vector2(maxf(down_flare, fwd_thigh_push) + absf(breeze) * 0.3, clampf(-_yaw_rate_smooth * 0.03, -0.18, 0.18)),
			"Hem_Back":  Vector2(maxf(down_flare, back_thigh_push) + absf(breeze) * 0.4, clampf(+_yaw_rate_smooth * 0.03, -0.18, 0.18)),
			"Hem_SideL": Vector2(maxf(down_flare * 0.85, side_l_push) + absf(breeze) * 0.35, clampf(-fwd_speed * 0.035, -0.22, 0.22)),
			"Hem_SideR": Vector2(maxf(down_flare * 0.85, side_r_push) + absf(breeze) * 0.35, clampf(-fwd_speed * 0.035, -0.22, 0.22)),
		}
		for hk: String in hem_targets.keys():
			var cur_a: Vector2 = _hem_angles[hk] as Vector2
			var cur_v: Vector2 = _hem_vels[hk] as Vector2
			var tgt_a: Vector2 = hem_targets[hk] as Vector2
			if force_instant_pose or state == "down":
				_hem_angles[hk] = tgt_a
				_hem_vels[hk] = Vector2.ZERO
				continue
			var h_acc: Vector2 = (tgt_a - cur_a) * 62.0 - cur_v * 10.5
			cur_v += h_acc * dt
			cur_a += cur_v * dt
			var min_out: float = tgt_a.x * 0.85
			if cur_a.x < min_out:
				cur_a.x = min_out
				if cur_v.x < 0.0:
					cur_v.x = 0.0
			_hem_vels[hk] = cur_v
			_hem_angles[hk] = cur_a

	# 1) Apply initial spring-damper rotations to Ponytail_1..4
	for i: int in range(4):
		var b_pt: int = _bidx("Ponytail_%d" % (i + 1))
		if b_pt >= 0:
			var ang: Vector2 = _ponytail_angles[i]
			_rot_bone_char_axis("Ponytail_%d" % (i + 1), Vector3.RIGHT, -ang.x)
			_rot_bone_char_axis("Ponytail_%d" % (i + 1), Vector3.FORWARD, ang.y)

	# 2) Live 3D Capsule Collision Projection on Ponytail_1..4 against Scabbard+Hilt & Upper-Back/Neck!
	var b_sp1: int = _bidx("Spine1")
	var b_sp2: int = _bidx("Spine2")
	var b_nck: int = _bidx("Neck")
	var has_scab_col: bool = (scabbard_pivot != null and back_mount != null and b_sp2 >= 0)
	var scab_a: Vector3 = Vector3.ZERO
	var scab_b: Vector3 = Vector3.ZERO
	if has_scab_col:
		var sp2_char: Transform3D = _skel_to_char * _fk_skel_pose(b_sp2)
		var sc_xf: Transform3D = (sp2_char * back_mount.transform) * scabbard_pivot.transform
		var z_ax: Vector3 = sc_xf.basis.z.normalized()
		var top_ext: float = 0.34 if (not _sword_in_hand_parent or draw_progress_u < DRAW_CLEAR_MOUTH_U) else -0.04
		scab_a = sc_xf.origin + z_ax * top_ext
		scab_b = sc_xf.origin - z_ax * 0.88

	var torso_a: Vector3 = _char_pos(b_sp1) + Vector3(0.0, 0.0, -0.025) if b_sp1 >= 0 else Vector3(0.0, 1.12, -0.02)
	var torso_b: Vector3 = _char_pos(b_nck) + Vector3(0.0, 0.0, -0.025) if b_nck >= 0 else Vector3(0.0, 1.46, -0.02)

	for _col_pass: int in range(2):
		for i_c: int in range(4):
			var b_cur: int = _bidx("Ponytail_%d" % (i_c + 1))
			if b_cur < 0:
				continue
			var b_nxt: int = _bidx("Ponytail_%d" % (i_c + 2)) if i_c < 3 else -1
			var p_root: Vector3 = _char_pos(b_cur)
			var seg_len: float = 0.102
			var p_tip: Vector3
			if b_nxt >= 0:
				p_tip = _char_pos(b_nxt)
				seg_len = maxf(0.04, p_root.distance_to(p_tip))
			else:
				p_tip = p_root + _char_basis_ortho(b_cur).y * seg_len

			var new_tip: Vector3 = p_tip
			# (a) Upper-back / neck capsule prevent forward (+Z) clip into spine/collar
			var cp_t: Vector3 = _closest_point_on_segment(new_tip, torso_a, torso_b)
			var r_torso: float = 0.128 if i_c < 2 else 0.118
			var d_torso_v: Vector3 = new_tip - cp_t
			var d_torso: float = d_torso_v.length()
			if d_torso < r_torso:
				var push_t: Vector3 = d_torso_v / maxf(1e-5, d_torso) if d_torso > 1e-4 else Vector3(0.15, 0.0, -0.98).normalized()
				new_tip = cp_t + push_t * r_torso

			# (b) Diagonal Scabbard + Sword Hilt 3D capsule (single max-penetration horizontal drape deflection!)
			if has_scab_col:
				var wing_half: float = lerpf(0.092, 0.072, float(i_c) / 3.0)
				var r_scab: float = 0.122 if (not _sword_in_hand_parent or draw_progress_u < DRAW_CLEAR_MOUTH_U) else 0.084
				var best_pen: float = 0.0
				var best_push: Vector3 = Vector3.ZERO
				for axial_t: float in [0.25, 0.50, 0.75, 1.0]:
					var seg_pt: Vector3 = p_root.lerp(new_tip, axial_t)
					for wing_s: float in [-1.0, 0.0, 1.0]:
						var probe_p: Vector3 = seg_pt + Vector3(wing_s * wing_half, 0.0, 0.0)
						var cp_s: Vector3 = _closest_point_on_segment(probe_p, scab_a, scab_b)
						var diff_s: Vector3 = probe_p - cp_s
						var dist_s: float = diff_s.length()
						if dist_s < r_scab:
							var pen: float = (r_scab - dist_s) / maxf(0.45, axial_t)
							if pen > best_pen:
								best_pen = pen
								var esc_dir: Vector3 = Vector3(maxf(0.84, diff_s.x), 0.0, clampf(diff_s.z, -0.45, 0.15)).normalized()
								best_push = esc_dir * pen
				if best_pen > 0.0:
					new_tip += best_push

				# Re-check torso capsule after lateral deflection so hair glides smoothly around left-dorsal shoulder
				var cp_t2: Vector3 = _closest_point_on_segment(new_tip, torso_a, torso_b)
				var dt2_v: Vector3 = new_tip - cp_t2
				var dt2: float = dt2_v.length()
				if dt2 < r_torso:
					var push_t2: Vector3 = dt2_v / maxf(1e-5, dt2) if dt2 > 1e-4 else Vector3(0.35, 0.0, -0.93).normalized()
					new_tip = cp_t2 + push_t2 * r_torso

			if new_tip.distance_squared_to(p_tip) > 1e-8:
				var tgt_d: Vector3 = (new_tip - p_root).normalized()
				# Gravity drape guard: keep ponytail flowing naturally downward (never flaring horizontally/upward)
				if tgt_d.y > -0.68:
					var horiz: Vector2 = Vector2(tgt_d.x, tgt_d.z)
					var hlen: float = horiz.length()
					var max_h: float = sqrt(1.0 - 0.68 * 0.68)
					if hlen > 1e-5:
						horiz = horiz * (max_h / hlen)
					tgt_d = Vector3(horiz.x, -0.68, horiz.y).normalized()
				if b_nxt >= 0:
					_aim_bone_to_child_char(b_cur, b_nxt, tgt_d)
				else:
					var cur_b_y: Vector3 = _char_basis_ortho(b_cur).y.normalized()
					var q_aim: Quaternion = Quaternion(cur_b_y, tgt_d)
					var p_bi_c: int = skeleton.get_bone_parent(b_cur)
					var par_b_c: Basis = _char_basis_ortho(p_bi_c) if p_bi_c >= 0 else _skel_to_char.basis.orthonormalized()
					var upd_b_c: Basis = (Basis(q_aim) * _char_basis_ortho(b_cur)).orthonormalized()
					skeleton.set_bone_pose_rotation(b_cur, (par_b_c.inverse() * upd_b_c).get_rotation_quaternion())

	# 3) Apply solved rotations to Hem_*_1..2
	for i_seg: int in [1, 2]:
		var seg_scale: float = 0.45 if i_seg == 1 else 0.65
		var af: Vector2 = (_hem_angles["Hem_Front"] as Vector2) * seg_scale
		var ab: Vector2 = (_hem_angles["Hem_Back"] as Vector2) * seg_scale
		var al: Vector2 = (_hem_angles["Hem_SideL"] as Vector2) * seg_scale
		var ar: Vector2 = (_hem_angles["Hem_SideR"] as Vector2) * seg_scale
		_rot_bone_char_axis("Hem_Front_%d" % i_seg, Vector3.RIGHT, +af.x)
		_rot_bone_char_axis("Hem_Back_%d" % i_seg, Vector3.RIGHT, -ab.x)
		_rot_bone_char_axis("Hem_SideL_%d" % i_seg, Vector3.FORWARD, +al.x)
		_rot_bone_char_axis("Hem_SideR_%d" % i_seg, Vector3.FORWARD, -ar.x)


func _step_facial_morph_targets(state: String, combat_delta: float) -> void:
	var tgt_blink: float = 0.0
	var tgt_squint: float = 0.0
	var tgt_bdown: float = 0.0
	var tgt_bup: float = 0.0
	var tgt_smile: float = 0.0

	if expression_override == "blink_closed":
		tgt_blink = 1.0
	elif expression_override == "blink_half":
		tgt_blink = 0.50
	elif expression_override == "smile":
		tgt_squint = 0.45
		tgt_smile = 0.88
		tgt_bup = 0.24
	elif expression_override == "combat_focus":
		tgt_bdown = 0.82
		tgt_squint = 0.32
	elif expression_override == "neutral":
		pass
	else:
		if combat_delta > 0.0:
			_blink_timer -= combat_delta
			if _blink_timer <= -0.24:
				_blink_timer = 3.4 + fmod(_life_clock * 0.73, 1.8)
		if _blink_timer <= 0.0:
			var bt: float = -_blink_timer
			if bt < 0.10:
				tgt_blink = clampf(bt / 0.10, 0.0, 1.0)
			else:
				tgt_blink = clampf(1.0 - (bt - 0.10) / 0.14, 0.0, 1.0)

		if state == "slash" or state.begins_with("attack") or draw_progress_u > 0.5:
			tgt_bdown = 0.58
			tgt_squint = 0.20
		else:
			tgt_smile = 0.16

	if force_instant_pose or expression_override != "auto":
		var snap_r: float = 1.0 if force_instant_pose else minf(1.0, maxf(0.18, combat_delta * 16.0))
		_cur_blink_w = lerpf(_cur_blink_w, tgt_blink, 1.0 if (expression_override == "blink_closed" or expression_override == "blink_half") else snap_r)
		_cur_squint_w = lerpf(_cur_squint_w, tgt_squint, snap_r)
		_cur_brow_down_w = lerpf(_cur_brow_down_w, tgt_bdown, snap_r)
		_cur_brow_up_w = lerpf(_cur_brow_up_w, tgt_bup, snap_r)
		_cur_smile_w = lerpf(_cur_smile_w, tgt_smile, snap_r)
	elif combat_delta > 0.0:
		var expr_r: float = minf(1.0, combat_delta * 10.0)
		_cur_blink_w = tgt_blink
		_cur_squint_w = lerpf(_cur_squint_w, tgt_squint, expr_r)
		_cur_brow_down_w = lerpf(_cur_brow_down_w, tgt_bdown, expr_r)
		_cur_brow_up_w = lerpf(_cur_brow_up_w, tgt_bup, expr_r)
		_cur_smile_w = lerpf(_cur_smile_w, tgt_smile, expr_r)

	var bw_c: float = clampf(_cur_blink_w, 0.0, 1.0)
	var eff_sq: float = _cur_squint_w * (1.0 - bw_c)

	# Locked 3D Eyelid Bone Translation Contract (TA-08 v0.9.1):
	# All 3 LODs are bone-driven (no BlendShape dependency); at blink in [0, 1]:
	# Upper = (0.0, -0.0070, +0.0010) * blink, Lower = (0.0, +0.0030, +0.0010) * blink!
	var up_delta_char: Vector3 = Vector3(0.0, -0.0070, +0.0010) * bw_c + Vector3(0.0, -0.0012, +0.0002) * eff_sq
	var lo_delta_char: Vector3 = Vector3(0.0, +0.0030, +0.0010) * bw_c + Vector3(0.0, +0.0014, +0.0002) * eff_sq

	_translate_bone_char_offset("Eyelid_Upper_L", up_delta_char)
	_translate_bone_char_offset("Eyelid_Upper_R", up_delta_char)
	_translate_bone_char_offset("Eyelid_Lower_L", lo_delta_char)
	_translate_bone_char_offset("Eyelid_Lower_R", lo_delta_char)

	var brow_dy: float = -0.0032 * _cur_brow_down_w + 0.0028 * _cur_brow_up_w
	var brow_dx: float = 0.0014 * _cur_brow_down_w
	_translate_bone_char_offset("Brow_L", Vector3(-brow_dx, brow_dy, 0.0004 * _cur_brow_down_w))
	_translate_bone_char_offset("Brow_R", Vector3(+brow_dx, brow_dy, 0.0004 * _cur_brow_down_w))
	_rot_bone_char_axis("Brow_L", Vector3.FORWARD, deg_to_rad(-6.5) * _cur_brow_down_w + deg_to_rad(3.5) * _cur_brow_up_w)
	_rot_bone_char_axis("Brow_R", Vector3.FORWARD, deg_to_rad(+6.5) * _cur_brow_down_w - deg_to_rad(3.5) * _cur_brow_up_w)

	if _cur_smile_w > 0.001:
		_translate_bone_char_offset("MouthCorner_L", Vector3(+0.0014, +0.0025, -0.0008) * _cur_smile_w)
		_translate_bone_char_offset("MouthCorner_R", Vector3(-0.0014, +0.0025, -0.0008) * _cur_smile_w)
	else:
		_translate_bone_char_offset("MouthCorner_L", Vector3.ZERO)
		_translate_bone_char_offset("MouthCorner_R", Vector3.ZERO)

	if eyeball_mat != null:
		eyeball_mat.set_shader_parameter("lid_occlusion", clampf(0.20 + 0.55 * maxf(bw_c, eff_sq), 0.15, 0.85))


func _translate_bone_char_offset(bname: String, delta_char_m: Vector3) -> void:
	var bi: int = _bidx(bname)
	if bi < 0:
		return
	if delta_char_m.length_squared() < 1e-12:
		skeleton.set_bone_pose_position(bi, skeleton.get_bone_rest(bi).origin)
		return
	var p_bi: int = skeleton.get_bone_parent(bi)
	# Transform Character-Space meter offset via exact parent global rest basis & _skel_to_char scale
	# so skull-local eyelid seal matches offline Rest-Pose weight calibration to <0.001mm under any Head rotation!
	var parent_rest_char_b: Basis = (_skel_to_char.basis * skeleton.get_bone_global_rest(p_bi).basis) if p_bi >= 0 else _skel_to_char.basis
	var delta_local_skel: Vector3 = parent_rest_char_b.inverse() * delta_char_m
	skeleton.set_bone_pose_position(bi, skeleton.get_bone_rest(bi).origin + delta_local_skel)


func _apply_head_and_eyeball_gaze(state: String, combat_delta: float) -> void:
	var b_neck: int = _bidx("Neck")
	var b_head: int = _bidx("Head")
	if b_neck < 0 or b_head < 0:
		return

	var target_yaw_add: float = 0.0
	var target_pitch_add: float = 0.0
	if has_gaze_target and is_inside_tree() and state != "down" and state != "hit" and state != "slash" and not state.begins_with("attack"):
		var head_w: Transform3D = skeleton.global_transform * _fk_skel_pose(b_head)
		var to_tgt_w: Vector3 = gaze_target_world - head_w.origin
		if to_tgt_w.length_squared() > 0.09:
			var local_dir: Vector3 = (global_transform.basis.orthonormalized().inverse() * to_tgt_w).normalized()
			var raw_yaw: float = atan2(local_dir.x, local_dir.z)
			var raw_pitch: float = asin(clampf(local_dir.y, -0.7, 0.7))
			if absf(raw_yaw) < deg_to_rad(80.0):
				target_yaw_add = clampf(raw_yaw * 0.72, deg_to_rad(-18.0), deg_to_rad(18.0))
				target_pitch_add = clampf(raw_pitch * 0.60, deg_to_rad(-10.0), deg_to_rad(10.0))

	if force_instant_pose:
		_cur_gaze_yaw = target_yaw_add
		_cur_gaze_pitch = target_pitch_add
	elif combat_delta > 0.00001:
		var head_rate: float = 1.0 - exp(-combat_delta * 6.5)
		_cur_gaze_yaw = lerpf(_cur_gaze_yaw, target_yaw_add, head_rate)
		_cur_gaze_pitch = lerpf(_cur_gaze_pitch, target_pitch_add, head_rate)
	elif not has_gaze_target:
		_cur_gaze_yaw = 0.0
		_cur_gaze_pitch = 0.0

	if absf(_cur_gaze_yaw) > 0.0005 or absf(_cur_gaze_pitch) > 0.0005:
		_rot_bone_char_axis("Neck", Vector3.UP, _cur_gaze_yaw * 0.25)
		_rot_bone_char_axis("Neck", Vector3.RIGHT, -_cur_gaze_pitch * 0.25)
		_rot_bone_char_axis("Head", Vector3.UP, _cur_gaze_yaw * 0.42)
		_rot_bone_char_axis("Head", Vector3.RIGHT, -_cur_gaze_pitch * 0.42)

		var eye_yaw: float = clampf(_cur_gaze_yaw * 0.45, deg_to_rad(-10.0), deg_to_rad(10.0))
		var eye_pitch: float = clampf(_cur_gaze_pitch * 0.45, deg_to_rad(-6.0), deg_to_rad(6.0))
		for eb_n: String in ["Eye_L", "Eye_R"]:
			_rot_bone_char_axis(eb_n, Vector3.UP, eye_yaw)
			_rot_bone_char_axis(eb_n, Vector3.RIGHT, -eye_pitch)


func _refresh_active_triangle_count() -> void:
	var tri_sum: int = 0
	if active_lod_level >= 0 and active_lod_level < lod_tri_counts.size() and active_lod_level < lod_meshes.size():
		var bmi: MeshInstance3D = lod_meshes[active_lod_level]
		if is_instance_valid(bmi) and bmi.visible:
			tri_sum += lod_tri_counts[active_lod_level]
	if eyeballs_mesh_inst != null and is_instance_valid(eyeballs_mesh_inst) and eyeballs_mesh_inst.visible:
		tri_sum += _eyeball_tri_count
	for prop_n: Node3D in [weapon_mesh_node, scabbard_mesh_node, dorsal_prop_node]:
		if prop_n is TripoWorldAssetLoader3D and is_instance_valid(prop_n) and prop_n.visible:
			var pl: TripoWorldAssetLoader3D = prop_n as TripoWorldAssetLoader3D
			if pl.active_lod_level >= 0 and pl.active_lod_level < pl.lod_tri_counts.size() and pl.active_lod_level < pl.lod_meshes.size():
				var pmi: MeshInstance3D = pl.lod_meshes[pl.active_lod_level]
				if is_instance_valid(pmi) and pmi.visible:
					tri_sum += pl.lod_tri_counts[pl.active_lod_level]
	active_triangle_count = tri_sum


func _update_active_lod_and_telemetry() -> void:
	# 1. Select active LOD mesh (`Audit #8`) & propagate LOD0/LOD1 to mounted props
	var desired_lod: int = 0
	if lod_override >= 0 and lod_override < lod_meshes.size():
		desired_lod = lod_override
	elif is_inside_tree() and get_viewport() != null:
		var cam: Camera3D = get_viewport().get_camera_3d()
		if cam != null:
			if cam.projection == Camera3D.PROJECTION_ORTHOGONAL:
				if lod_meshes.size() >= 3:
					if cam.size >= 14.5:
						desired_lod = 2
					elif cam.size >= 8.0:
						desired_lod = 1
				else:
					# Non-Gu 2-LOD humanoids dynamically switch LOD0 (focal viewport center < 7.5m) vs LOD1 (peripheral >= 7.5m or wide zoom)
					var cam_fwd: Vector3 = -cam.global_transform.basis.z
					var to_actor: Vector3 = global_position - cam.global_position
					var lateral_dist: float = (to_actor - cam_fwd * to_actor.dot(cam_fwd)).length()
					if cam.size >= 21.0 or (cam.size >= 13.5 and lateral_dist >= 7.5):
						desired_lod = 1
			else:
				var d: float = cam.global_position.distance_to(global_position + Vector3(0.0, 1.0, 0.0))
				if lod_meshes.size() >= 3:
					if d >= 5.2:
						desired_lod = 2
					elif d >= 2.8:
						desired_lod = 1
				else:
					if d >= 8.5:
						desired_lod = 1

	desired_lod = clampi(desired_lod, 0, maxi(0, lod_meshes.size() - 1))
	active_lod_level = desired_lod
	for i: int in range(lod_meshes.size()):
		lod_meshes[i].visible = (i == desired_lod)
	if desired_lod < lod_meshes.size():
		body_mesh_inst = lod_meshes[desired_lod]

	var prop_lod: int = mini(desired_lod, 1)
	for prop_n: Node3D in [weapon_mesh_node, scabbard_mesh_node, dorsal_prop_node]:
		if prop_n is TripoWorldAssetLoader3D and is_instance_valid(prop_n):
			(prop_n as TripoWorldAssetLoader3D).set_lod_level(prop_lod)
	_refresh_active_triangle_count()

	# 2. Update world-space telemetry markers
	if is_inside_tree():
		if skeleton != null:
			var b_lf: int = _bidx("LeftFoot")
			var b_rf: int = _bidx("RightFoot")
			var b_lt: int = _bidx("LeftToeBase")
			var b_rt: int = _bidx("RightToeBase")
			var b_hp: int = _bidx("Hips")
			var b_l_contact: int = b_lt if b_lt >= 0 else b_lf
			var b_r_contact: int = b_rt if b_rt >= 0 else b_rf
			if b_l_contact >= 0:
				var lf_w: Vector3 = (skeleton.global_transform * _fk_skel_pose(b_l_contact)).origin
				left_foot_contact_world = Vector3(lf_w.x, global_position.y + 0.008, lf_w.z)
			if b_r_contact >= 0:
				var rf_w: Vector3 = (skeleton.global_transform * _fk_skel_pose(b_r_contact)).origin
				right_foot_contact_world = Vector3(rf_w.x, global_position.y + 0.008, rf_w.z)
			if b_hp >= 0:
				var hp_w: Vector3 = (skeleton.global_transform * _fk_skel_pose(b_hp)).origin
				pelvis_com_ground_world = Vector3(hp_w.x, global_position.y + 0.006, hp_w.z)
		if weapon_tip_marker != null and weapon_tip_marker.is_inside_tree():
			sword_tip_world = weapon_tip_marker.global_position
		if weapon_mesh_node != null and weapon_mesh_node.is_inside_tree():
			sword_grip_world = weapon_mesh_node.global_position


func _rot_bone_local(bname: String, add_quat: Quaternion) -> void:
	var bi: int = _bidx(bname)
	if bi >= 0:
		skeleton.set_bone_pose_rotation(bi, (skeleton.get_bone_pose_rotation(bi) * add_quat).normalized())


func _rot_bone_char_axis(bname: String, char_axis: Vector3, angle_rad: float) -> void:
	if absf(angle_rad) < 0.0001:
		return
	var bi: int = _bidx(bname)
	if bi < 0:
		return
	var bone_char_b: Basis = _char_basis_ortho(bi)
	var local_axis: Vector3 = (bone_char_b.inverse() * char_axis).normalized()
	if local_axis.length_squared() < 0.01:
		return
	skeleton.set_bone_pose_rotation(bi, (skeleton.get_bone_pose_rotation(bi) * Quaternion(local_axis, angle_rad)).normalized())


func _sync_shader_uniforms(hit_flash_val: float, alpha_val: float, occluded_val: float) -> void:
	var al_c: float = clampf(alpha_val, 0.0, 1.0)
	var shd_on: GeometryInstance3D.ShadowCastingSetting = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if al_c > 0.001
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	for lmi: MeshInstance3D in lod_meshes:
		if is_instance_valid(lmi):
			lmi.cast_shadow = shd_on
	if eyeballs_mesh_inst != null and is_instance_valid(eyeballs_mesh_inst):
		eyeballs_mesh_inst.visible = (al_c > 0.001)
		eyeballs_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_refresh_active_triangle_count()

	var head_pos_w: Vector3 = Vector3(0.0, 1.59, 0.04)
	var head_fwd_w: Vector3 = Vector3(0.0, 0.0, 1.0)
	var head_skin_xf: Transform3D = Transform3D.IDENTITY
	var head_inv_skin_xf: Transform3D = Transform3D.IDENTITY

	var b_head: int = _bidx("Head")
	if b_head >= 0:
		var fk_h: Transform3D = _fk_skel_pose(b_head)
		head_skin_xf = fk_h * skeleton.get_bone_global_rest(b_head).affine_inverse()
		head_inv_skin_xf = head_skin_xf.affine_inverse()
		if is_inside_tree():
			var h_pose_w: Transform3D = skeleton.global_transform * fk_h
			var sym_w_basis: Basis = (skeleton.global_transform.basis * head_skin_xf.basis).orthonormalized()
			head_fwd_w = sym_w_basis.z.normalized()
			var head_up_w: Vector3 = sym_w_basis.y.normalized()
			head_pos_w = h_pose_w.origin + head_up_w * 0.032 + head_fwd_w * 0.035

	var root_z_w: float = global_position.z if is_inside_tree() else 0.0
	if character_mat != null:
		character_mat.set_shader_parameter("actor_root_z_m", root_z_w)
		character_mat.set_shader_parameter("head_center_world", head_pos_w)
		character_mat.set_shader_parameter("head_forward_world", head_fwd_w)
		character_mat.set_shader_parameter("head_inv_skin_mat", Projection(head_inv_skin_xf))
		character_mat.set_shader_parameter("head_skin_basis", head_skin_xf.basis)
		character_mat.set_shader_parameter("hit_flash", hit_flash_val)
		character_mat.set_shader_parameter("hit_flash_tint", hit_flash_tint)
		character_mat.set_shader_parameter("alpha_mul", al_c)
		character_mat.set_shader_parameter("occlusion_tint", occluded_val)

	if outline_mat != null:
		outline_mat.set_shader_parameter("actor_root_z_m", root_z_w)
		outline_mat.set_shader_parameter("head_center_world", head_pos_w)
		outline_mat.set_shader_parameter("head_forward_world", head_fwd_w)
		outline_mat.set_shader_parameter("alpha_mul", al_c)

	if eyeball_mat != null:
		eyeball_mat.set_shader_parameter("actor_root_z_m", root_z_w)
		eyeball_mat.set_shader_parameter("hit_flash", hit_flash_val)
		eyeball_mat.set_shader_parameter("alpha_mul", al_c)
		eyeball_mat.set_shader_parameter("occlusion_tint", occluded_val)

	for prop_n: Node3D in [weapon_mesh_node, scabbard_mesh_node, dorsal_prop_node]:
		if prop_n is TripoWorldAssetLoader3D and is_instance_valid(prop_n):
			(prop_n as TripoWorldAssetLoader3D).set_actor_tint(hit_flash_val, al_c, hit_flash_tint)

	var eq_vis: bool = (al_c > 0.001)
	if _eq_treasure_relic_node != null and is_instance_valid(_eq_treasure_relic_node):
		_eq_treasure_relic_node.visible = eq_vis
	if _eq_pendant_jade_node != null and is_instance_valid(_eq_pendant_jade_node):
		_eq_pendant_jade_node.visible = eq_vis
	if _eq_weapon_accent_node != null and is_instance_valid(_eq_weapon_accent_node):
		_eq_weapon_accent_node.visible = eq_vis and (weapon_mesh_node != null and is_instance_valid(weapon_mesh_node) and weapon_mesh_node.visible)


func apply_equipment_visuals(eq_map: Dictionary) -> void:
	if eq_map.is_empty():
		return
	var wpn_id: String = str(eq_map.get("weapon", ""))
	var tr_id: String = str(eq_map.get("treasure", ""))
	var pend_id: String = str(eq_map.get("pendant", ""))
	var robe_id: String = str(eq_map.get("robe", ""))
	var sig: String = "%s|%s|%s|%s" % [wpn_id, tr_id, pend_id, robe_id]
	if sig == _eq_signature:
		return
	_eq_signature = sig

	# 1. 武器挂点与刃脊灵纹（不同兵刃呈现对应宋明矿物色阶，卸装时收起兵刃）
	if _eq_weapon_accent_node != null and is_instance_valid(_eq_weapon_accent_node):
		_eq_weapon_accent_node.queue_free()
		_eq_weapon_accent_node = null
	if weapon_mesh_node != null and is_instance_valid(weapon_mesh_node):
		var has_wpn_eq: bool = (wpn_id != "" or not eq_map.has("weapon"))
		weapon_mesh_node.visible = has_wpn_eq
		if has_wpn_eq and (wpn_id == "eq_ancient_wood_blade" or wpn_id == "eq_qingyun_frost_blade" or wpn_id == "eq_yaolu_silver_needle"):
			var accent_col: Color = Color(0.46, 0.72, 0.56)
			if wpn_id == "eq_qingyun_frost_blade":
				accent_col = Color(0.54, 0.74, 0.84)
			elif wpn_id == "eq_yaolu_silver_needle":
				accent_col = Color(0.76, 0.82, 0.74)
			var w_acc: MeshInstance3D = MeshInstance3D.new()
			w_acc.name = "EquipWeaponSpiritSpine"
			var spine_box: BoxMesh = BoxMesh.new()
			spine_box.size = Vector3(0.012, 0.016, 0.52)
			w_acc.mesh = spine_box
			var wmat: StandardMaterial3D = StandardMaterial3D.new()
			wmat.albedo_color = accent_col
			wmat.metallic = 0.68
			wmat.roughness = 0.28
			wmat.emission_enabled = true
			wmat.emission = accent_col * 0.42
			wmat.emission_energy_multiplier = 0.55
			w_acc.material_override = wmat
			w_acc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			w_acc.position = Vector3(0.0, 0.0, -0.44)
			weapon_mesh_node.add_child(w_acc)
			_eq_weapon_accent_node = w_acc

	# 2. 法宝本命灵器悬肩微粒（断玉剑匣 / 青囊玉匣 / 惊鸿剑穗 — 克制宋明古玉古金）
	if _eq_treasure_relic_node != null and is_instance_valid(_eq_treasure_relic_node):
		_eq_treasure_relic_node.queue_free()
		_eq_treasure_relic_node = null
	if tr_id != "":
		var relic_root: Node3D = Node3D.new()
		relic_root.name = "EquipTreasureRelic3D"
		var r_col: Color = Color(0.46, 0.74, 0.62) # 青玉
		if tr_id == "tr_jinghong_tassel":
			r_col = Color(0.84, 0.68, 0.36) # 古金
		elif tr_id == "tr_broken_jade_box_1":
			r_col = Color(0.56, 0.78, 0.66) # 断玉青金
		var ring_mi: MeshInstance3D = MeshInstance3D.new()
		var torus: TorusMesh = TorusMesh.new()
		torus.inner_radius = 0.068
		torus.outer_radius = 0.088
		torus.rings = 24
		torus.ring_segments = 12
		ring_mi.mesh = torus
		var rmat: StandardMaterial3D = StandardMaterial3D.new()
		rmat.albedo_color = r_col
		rmat.metallic = 0.55
		rmat.roughness = 0.32
		rmat.emission_enabled = true
		rmat.emission = r_col * 0.38
		rmat.emission_energy_multiplier = 0.48
		ring_mi.material_override = rmat
		ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		relic_root.add_child(ring_mi)

		var core_mi: MeshInstance3D = MeshInstance3D.new()
		var core_mesh: PrismMesh = PrismMesh.new()
		core_mesh.size = Vector3(0.055, 0.11, 0.025)
		core_mi.mesh = core_mesh
		var cmat: StandardMaterial3D = StandardMaterial3D.new()
		cmat.albedo_color = Color(0.86, 0.74, 0.44)
		cmat.metallic = 0.72
		cmat.roughness = 0.24
		cmat.emission_enabled = true
		cmat.emission = Color(0.72, 0.60, 0.34)
		cmat.emission_energy_multiplier = 0.36
		core_mi.material_override = cmat
		core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		relic_root.add_child(core_mi)

		relic_root.position = Vector3(-0.34, standing_height_m * 0.78, -0.24)
		add_child(relic_root)
		_eq_treasure_relic_node = relic_root

	# 3. 蓝字特技玉佩（腰际青玉/霜玉环）
	if _eq_pendant_jade_node != null and is_instance_valid(_eq_pendant_jade_node):
		_eq_pendant_jade_node.queue_free()
		_eq_pendant_jade_node = null
	if pend_id != "":
		var p_col: Color = Color(0.52, 0.76, 0.84) if pend_id == "eq_pendant_poxue" else Color(0.44, 0.76, 0.64)
		var pend_mi: MeshInstance3D = MeshInstance3D.new()
		pend_mi.name = "EquipWaistJadePendant3D"
		var p_torus: TorusMesh = TorusMesh.new()
		p_torus.inner_radius = 0.018
		p_torus.outer_radius = 0.044
		p_torus.rings = 20
		p_torus.ring_segments = 10
		pend_mi.mesh = p_torus
		var pmat: StandardMaterial3D = StandardMaterial3D.new()
		pmat.albedo_color = p_col
		pmat.metallic = 0.32
		pmat.roughness = 0.26
		pmat.emission_enabled = true
		pmat.emission = p_col * 0.30
		pmat.emission_energy_multiplier = 0.40
		pend_mi.material_override = pmat
		pend_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pend_mi.position = Vector3(0.20, standing_height_m * 0.52, 0.14)
		pend_mi.rotation_degrees = Vector3(78.0, 22.0, 0.0)
		add_child(pend_mi)
		_eq_pendant_jade_node = pend_mi


func _step_equipment_visuals(combat_delta: float) -> void:
	if combat_delta <= 0.0:
		return
	_eq_visual_clock += combat_delta
	if _eq_treasure_relic_node != null and is_instance_valid(_eq_treasure_relic_node):
		_eq_treasure_relic_node.position.y = standing_height_m * 0.78 + sin(_eq_visual_clock * 2.4) * 0.045
		_eq_treasure_relic_node.rotation.y = _eq_visual_clock * 0.85
		_eq_treasure_relic_node.rotation.x = sin(_eq_visual_clock * 1.5) * 0.18
	if _eq_pendant_jade_node != null and is_instance_valid(_eq_pendant_jade_node):
		_eq_pendant_jade_node.rotation.z = sin(_eq_visual_clock * 2.1) * 0.10

