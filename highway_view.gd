extends CanvasLayer
# Top-down travel view: on the highway (and in free cruise) the flight camera
# stays as it is, only widens with speed and runs ahead of the ship, so joining
# the lane feels like speeding up inside the same game.
#
# - Zoom: visible width grows by ZOOM_OUT at highway speed, coupled to the
#   real speed and eased in and out.
# - Lead: the picture shifts along the motion, LEAD_SHARE of the view in front
#   of the ship (0.6 = 60 % ahead / 40 % behind).
# - Depth: a sparse layer of near motes drifts NEAR_PARALLAX times faster than
#   the flight plane; the nebula barely moves (sky drift), so speed still reads
#   after zooming out.
# - Optional speed streaks: the near motes and the dust smear slightly along
#   the motion. Ship, rings ahead and stations stay sharp.

const ZOOM_OUT := 0.30
const LEAD_SHARE := 0.60
const NEAR_PARALLAX := 1.7
const RESPONSE := 1.4
const LEAD_RESPONSE := 1.1

var topdown := true
var streaks := false
var share := 0.0  # 0 at normal top speed, 1 at highway speed (eased)
var lead := Vector3.ZERO
var drift := Vector2.ZERO
var overlay := ColorRect.new()
var material := ShaderMaterial.new()

func _init() -> void:
	layer = 0
	material.shader = preload("res://highway_motes.gdshader")
	overlay.material = material
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)

func reset() -> void:
	share = 0.0
	lead = Vector3.ZERO

# Wider view at speed; multiply the flight zoom with this.
func stretch() -> float:
	return 1.0 + ZOOM_OUT * share if topdown else 1.0

func travelling(flight: Node) -> bool:
	return topdown and not flight.overview_selected and not flight.docked

# Before the camera is placed: ease the speed share.
func update_share(flight: Node, dt: float) -> void:
	var speed: float = flight.velocity.length()
	var goal := smoothstep(flight.max_speed_mps, flight.HIGHWAY_SPEED, speed) if travelling(flight) else 0.0
	share = goal if dt <= 0.0 else lerpf(share, goal, 1.0 - exp(-RESPONSE * dt))

# After the orthographic camera is placed: shift it along the motion and feed
# the near-mote layer.
func apply(flight: Node, dt: float) -> void:
	var camera: Camera3D = flight.camera
	var velocity: Vector3 = flight.velocity
	var goal := Vector3.ZERO
	var on := travelling(flight) and camera.projection == Camera3D.PROJECTION_ORTHOGONAL
	if on and velocity.length() > 1.0:
		goal = view_lead(camera, velocity.normalized()) * share
	lead = goal if dt <= 0.0 else lead.lerp(goal, 1.0 - exp(-LEAD_RESPONSE * dt))
	if on:
		camera.position += lead
	# Near motes: screen motion of the flight plane, sped up.
	var screen_speed := Vector2.ZERO
	if on and dt > 0.0:
		var ship: Vector3 = flight.ship.position
		screen_speed = camera.unproject_position(ship + velocity) - camera.unproject_position(ship)
		drift += screen_speed * NEAR_PARALLAX * dt
		drift = Vector2(fmod(drift.x, 1.0e5), fmod(drift.y, 1.0e5))
	overlay.visible = on and share > 0.01
	flight.space_dust.streak_scale = 1.0 + (0.9 * share if streaks and on else 0.0)
	material.set_shader_parameter("drift", drift)
	material.set_shader_parameter("amount", share)
	material.set_shader_parameter("size", overlay.size)
	material.set_shader_parameter("smear", screen_speed * NEAR_PARALLAX * (0.05 if streaks else 0.012))

# Offset on the flight plane that puts LEAD_SHARE of the view ahead of the ship.
static func view_lead(camera: Camera3D, direction: Vector3) -> Vector3:
	var right := camera.global_basis.x
	right.y = 0.0
	right = right.normalized()
	var up := Vector3.UP.cross(right).normalized()  # screen up on the plane
	# Ground footprint of the view: width, and height stretched by the tilt.
	var aspect := camera.get_viewport().get_visible_rect().size.aspect()
	var tilt := maxf(absf(camera.global_basis.z.y), 0.2)
	var width := camera.size * aspect
	var depth := camera.size / tilt
	var along_right := direction.dot(right)
	var along_up := direction.dot(up)
	var share_ahead := LEAD_SHARE - 0.5
	return right * along_right * width * share_ahead + up * along_up * depth * share_ahead
