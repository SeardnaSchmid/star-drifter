extends RefCounted
# Travel view: on the highway (and in free cruise) the top-down camera sinks
# behind the ship. The swap from orthographic to perspective is a dolly zoom:
# a perspective camera with a tiny field of view far up the old view axis looks
# the same as the orthographic one, then flies in while the lens widens.

# Chase poses: camera `back` metres behind and `height` above the ship, nose
# pitched `pitch` down, `fov` vertical. The ship ends up in the lower third.
const HIGHWAY_POSE := {"back": 58.0, "height": 22.0, "pitch": 7.0, "fov": 62.0}
const CRUISE_POSE := {"back": 100.0, "height": 45.0, "pitch": 14.0, "fov": 58.0}
const ORTHO_FOV := 1.0
const SWITCH_FOV := 1.5
const BLEND_SECONDS := 1.6
const POSE_RESPONSE := 1.5
const YAW_RESPONSE := 1.1
# Free look on the highway: mouse sideways or A/D, up to this far round.
const LOOK_LIMIT := 135.0
const LOOK_KEY_RATE := 70.0
const LOOK_DEADZONE := 0.18
const FOCUS_DISTANCE := 150.0

var blend := 0.0
var travel := HIGHWAY_POSE.duplicate()
var yaw := 0.0
var look_yaw := 0.0
var key_look := 0.0
var active := false

func target_blend(flight: Node) -> float:
	if flight.overview_selected or flight.docked or flight.highway_view.topdown:
		return 0.0
	if flight.active_leg >= 0 or flight.cruise_enabled:
		return 1.0
	return 0.0

func reset() -> void:
	blend = 0.0
	look_yaw = 0.0
	key_look = 0.0
	active = false

# Desired highway look angle (rad, + = left) from mouse and keys.
func look_input(flight: Node, dt: float) -> float:
	var keys := 0.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		keys += 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		keys -= 1.0
	if keys == 0.0:
		key_look = move_toward(key_look, 0.0, LOOK_KEY_RATE * 1.6 * dt)
	else:
		key_look = clampf(key_look + keys * LOOK_KEY_RATE * dt, -LOOK_LIMIT, LOOK_LIMIT)
	var pointer: float = flight.look_pointer()
	var reach := clampf((absf(pointer) - LOOK_DEADZONE) / (1.0 - LOOK_DEADZONE), 0.0, 1.0)
	var mouse := -signf(pointer) * smoothstep(0.0, 1.0, reach) * LOOK_LIMIT
	return deg_to_rad(clampf(mouse + key_look, -LOOK_LIMIT, LOOK_LIMIT))

func apply(flight: Node, dt: float) -> void:
	var camera: Camera3D = flight.camera
	var goal := target_blend(flight)
	if dt <= 0.0:
		blend = goal
	else:
		blend = move_toward(blend, goal, dt / BLEND_SECONDS)
	var on_highway: bool = flight.active_leg >= 0
	var wanted: Dictionary = HIGHWAY_POSE if on_highway else CRUISE_POSE
	var pose_step := 1.0 - exp(-POSE_RESPONSE * dt) if dt > 0.0 else 1.0
	for key in wanted:
		travel[key] = lerpf(travel[key], wanted[key], pose_step)
	var look_goal := look_input(flight, dt) if on_highway and blend > 0.95 else 0.0
	look_yaw = lerp_angle(look_yaw, look_goal, 1.0 - exp(-5.0 * dt) if dt > 0.0 else 1.0)
	# Travel heading: the lane on the highway, otherwise where the ship goes.
	var heading: Vector3 = flight.lane_heading(flight.active_leg) if on_highway else -flight.ship.basis.z
	if not on_highway and flight.velocity.length() > 30.0:
		heading = flight.velocity
	var heading_yaw := atan2(-heading.x, -heading.z)
	if blend <= 0.0:
		yaw = heading_yaw
	else:
		yaw = lerp_angle(yaw, heading_yaw, 1.0 - exp(-YAW_RESPONSE * dt) if dt > 0.0 else 1.0)
	active = blend > 0.0
	flight.sky_material.set_shader_parameter("vista", 0.0)
	if not active:
		if camera.projection != Camera3D.PROJECTION_ORTHOGONAL:
			camera.projection = Camera3D.PROJECTION_ORTHOGONAL
			camera.near = 0.05
		return
	var mix := smoothstep(0.0, 1.0, blend)
	# Orthographic pose as the current camera shows it.
	var ortho_dir := -camera.global_transform.basis.z
	var ortho_focus: Vector3 = camera.position + ortho_dir * ((flight.ship.position.y - camera.position.y) / ortho_dir.y)
	var ortho_pitch := asin(clampf(-ortho_dir.y, -1.0, 1.0))
	var ortho_yaw := atan2(-ortho_dir.x, -ortho_dir.z)
	var ortho_height: float = camera.size
	# Chase pose.
	var view_yaw := yaw + look_yaw
	var pitch := deg_to_rad(travel.pitch)
	var fov := deg_to_rad(travel.fov)
	var back := Vector3(-sin(view_yaw), 0.0, -cos(view_yaw))
	var chase_camera: Vector3 = flight.ship.position - back * travel.back + Vector3.UP * travel.height
	var chase_dir := back * cos(pitch) + Vector3.DOWN * sin(pitch)
	var chase_focus := chase_camera + chase_dir * FOCUS_DISTANCE
	var chase_height := 2.0 * FOCUS_DISTANCE * tan(fov * 0.5)
	# Blend: angles and focus linearly, lens and framing in log space.
	var lens := exp(lerpf(log(deg_to_rad(ORTHO_FOV)), log(fov), mix))
	var framed := exp(lerpf(log(ortho_height), log(chase_height), mix))
	var blend_pitch := lerpf(ortho_pitch, pitch, mix)
	var blend_yaw := lerp_angle(ortho_yaw, view_yaw, mix)
	var focus := ortho_focus.lerp(chase_focus, mix)
	var direction := Vector3(-sin(blend_yaw) * cos(blend_pitch), -sin(blend_pitch), -cos(blend_yaw) * cos(blend_pitch))
	var distance := framed / (2.0 * tan(lens * 0.5))
	if rad_to_deg(lens) < SWITCH_FOV and goal == 0.0:
		blend = 0.0
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.near = 0.05
		return
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = maxf(rad_to_deg(lens), 1.0)
	camera.near = clampf(distance - 2000.0, 0.5, INF)
	camera.far = distance + 26000.0
	camera.position = focus - direction * distance
	camera.look_at(focus, Vector3.UP)
	# Far sky: world-fixed vista (nebula ahead on the relay route, planet).
	var vertical_half := lens * 0.5
	flight.sky_material.set_shader_parameter("vista", smoothstep(0.45, 1.0, mix))
	flight.sky_material.set_shader_parameter("view_yaw", blend_yaw)
	flight.sky_material.set_shader_parameter("view_pitch", blend_pitch)
	flight.sky_material.set_shader_parameter("tan_half_fov", tan(vertical_half))

# Pixel on the flight plane under a screen point; rays above the horizon are
# bent down so the pointer still names a far point straight that way.
static func plane_point(camera: Camera3D, pixel: Vector2, plane_y: float) -> Vector3:
	var origin := camera.project_ray_origin(pixel)
	var ray := camera.project_ray_normal(pixel)
	if camera.projection == Camera3D.PROJECTION_PERSPECTIVE and ray.y > -0.04:
		ray.y = -0.04
		ray = ray.normalized()
	return origin + ray * ((plane_y - origin.y) / ray.y)
