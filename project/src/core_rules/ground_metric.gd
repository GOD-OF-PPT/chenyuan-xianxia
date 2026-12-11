class_name GroundMetric
extends RefCounted
## 3D 表现层地面等速运动与朝向度量工具（TA-09 / CB-09 / C1 / C2）
##
## 35° 正交相机建立 2D 逻辑像素与 3D 地面坐标的固定双射：
##   x_m = p2.x * METERS_PER_PX
##   z_m = (p2.y * METERS_PER_PX) / SIN_PITCH
##
## 本工具保证：
## 1. 任意方向（含 WASD 八向、右键路径点、AI 追击/跟随/巡逻）在 3D 地面上均保持完全等速（1.000x 各向同性）；
## 2. 任意 2D 朝向向量转换到 3D Yaw 时严格匹配 3D 真实前进方向（斜向 0.00° 偏差）。

const METERS_PER_PX: float = 1.0 / 62.0
const SIN_PITCH: float = 0.573576436
const COS_PITCH: float = 0.819152044


## 将归一化 2D 键盘输入方向（WASD）映射为 3D 地面等速位移对应的 2D 逻辑增量。
## 纵向输入自动乘以 SIN_PITCH，使横/纵/斜 360° 在 3D 地面上均严格以 speed_px * METERS_PER_PX (m/s) 移动。
static func step_input_2d(dir_2d: Vector2, speed_px: float, dt: float) -> Vector2:
	if dir_2d.length_squared() < 1e-8 or speed_px <= 0.0 or dt <= 0.0:
		return Vector2.ZERO
	var dn: Vector2 = dir_2d.normalized()
	return Vector2(dn.x, dn.y * SIN_PITCH) * speed_px * dt


## 沿 2D 目标向量 delta_2d 走直线，且在 3D 地面上严格以 speed_px * METERS_PER_PX (m/s) 前进（不越过目标点）。
static func step_toward_2d(delta_2d: Vector2, speed_px: float, dt: float) -> Vector2:
	if delta_2d.length_squared() < 1e-8 or speed_px <= 0.0 or dt <= 0.0:
		return Vector2.ZERO
	var g: Vector2 = Vector2(delta_2d.x, delta_2d.y / SIN_PITCH)
	var g_len: float = g.length()
	if g_len < 1e-6:
		return Vector2.ZERO
	var step_g: float = minf(g_len, speed_px * dt)
	var dg: Vector2 = g * (step_g / g_len)
	return Vector2(dg.x, dg.y * SIN_PITCH)


## 将 2D 逻辑位移转换为 3D 地面 XZ 平面位移（米）。
static func world_delta_xz_m(delta_2d: Vector2) -> Vector2:
	return Vector2(delta_2d.x * METERS_PER_PX, (delta_2d.y * METERS_PER_PX) / SIN_PITCH)


## 计算 2D 逻辑位移对应的 3D 地面瞬时速度（m/s）。
static func world_speed_mps(delta_2d: Vector2, dt: float) -> float:
	if dt <= 1e-6:
		return 0.0
	return world_delta_xz_m(delta_2d).length() / dt


## 将 2D 逻辑朝向向量转换为 3D 绕 +Y 旋转角（+Z 为 0 rad，+X 为 +PI/2），消除斜向 15.2° 投影偏差。
static func yaw_from_2d(facing_2d: Vector2) -> float:
	if facing_2d.length_squared() < 1e-8:
		return 0.0
	return atan2(facing_2d.x, facing_2d.y / SIN_PITCH)


## 计算两点在 3D 真实地面圆度量下的等效像素距离（与 3D 贴地圆环/危招预警半径 100% 一致，彻底消除 1.743x 南北错位）。
static func ground_dist_px(a: Vector2, b: Vector2) -> float:
	var d: Vector2 = b - a
	return Vector2(d.x, d.y / SIN_PITCH).length()


## 将 2D 逻辑方向映射到 3D 地面 XZ 平面归一化方向（与 3D 扇形预警角轴线严格一致）。
static func ground_dir_2d(delta_2d: Vector2) -> Vector2:
	var g: Vector2 = Vector2(delta_2d.x, delta_2d.y / SIN_PITCH)
	if g.length_squared() < 1e-8:
		return Vector2.RIGHT
	return g.normalized()

