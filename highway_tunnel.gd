extends CanvasLayer
# Screen-space highway tunnel over the 3D view (below the HUD): streaks and a
# violet vortex round the lane's vanishing point while the lane carries the
# ship, a flash on entry and a shock ring for every ring passed.

const FULL_FROM := 0.35
const STREAK_RATE := 1.6
const BURST_SECONDS := 0.7
const PULSE_SECONDS := 0.55

var blur := ColorRect.new()
var blur_material := ShaderMaterial.new()
var material := ShaderMaterial.new()
var overlay := ColorRect.new()
var amount := 0.0
var travel := 0.0
var burst := 0.0
var pulse := 0.0
var leg := -1
var section := -1
var enabled := true

func _init() -> void:
	layer = 0
	blur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	blur_material.shader = preload("res://highway_exterior_blur.gdshader")
	blur.material = blur_material
	add_child(blur)
	blur.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	blur.hide()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	material.shader = preload("res://highway_tunnel.gdshader")
	overlay.material = material
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false

func reset() -> void:
	amount = 0.0
	burst = 0.0
	pulse = 0.0
	leg = -1
	section = -1
	visible = false

func refresh(flight: Node, view_blend: float, dt: float) -> void:
	var camera: Camera3D = flight.camera
	var on_lane: int = flight.active_leg
	blur.visible = enabled and on_lane >= 0
	if blur.visible:
		update_blur_edges(camera, flight, on_lane)
	if on_lane != leg:
		if on_lane >= 0:
			burst = 1.0
		leg = on_lane
		section = -1
	var goal := 0.0
	if on_lane >= 0:
		var heading: Vector3 = flight.lane_heading(on_lane)
		var speed_share: float = flight.velocity.dot(heading) / flight.HIGHWAY_SPEED
		var facing := clampf(-camera.global_basis.z.dot(heading), 0.0, 1.0)
		goal = smoothstep(FULL_FROM, 1.0, speed_share) * smoothstep(0.95, 1.0, view_blend) * facing
		travel += speed_share * STREAK_RATE * dt
		# Shock ring each time the ship crosses into the next ring section.
		var start: Vector3 = flight.lane_entry(on_lane)
		var length: float = start.distance_to(flight.lane_exit(on_lane))
		var intervals := maxi(1, roundi(length / flight.HIGHWAY_RING_SPACING))
		var now := floori((flight.ship.position - start).dot(heading) / length * intervals)
		if section >= 0 and now != section:
			pulse = 1.0
		section = now
		var far: Vector3 = camera.global_position + heading * 10000.0
		if not camera.is_position_behind(far):
			var rect: Rect2 = flight.get_viewport().get_visible_rect()
			material.set_shader_parameter("vanishing", camera.unproject_position(far) / rect.size)
			material.set_shader_parameter("aspect", rect.size.x / rect.size.y)
			material.set_shader_parameter("ship_screen", camera.unproject_position(flight.ship.position) / rect.size)
	if not enabled:
		goal = 0.0
		burst = 0.0
	amount = move_toward(amount, goal, dt * 1.5)
	burst = maxf(0.0, burst - dt / BURST_SECONDS)
	pulse = maxf(0.0, pulse - dt / PULSE_SECONDS)
	overlay.visible = amount > 0.001 or burst > 0.001
	visible = overlay.visible or blur.visible
	material.set_shader_parameter("amount", amount)
	material.set_shader_parameter("travel", travel)
	material.set_shader_parameter("burst", burst * burst * 0.8)
	material.set_shader_parameter("ring_pulse", pulse * amount)

# Express the projected lane boundaries as inward-facing lines in viewport pixels.
func update_blur_edges(camera: Camera3D, flight: Node, on_lane: int) -> void:
	var heading: Vector3 = flight.lane_heading(on_lane)
	var start: Vector3 = flight.lane_entry(on_lane)
	var centre: Vector3 = start + heading * (flight.ship.position - start).dot(heading)
	var across := heading.cross(Vector3.UP) * float(flight.HIGHWAY_LANE_HALF)
	# Project a section ahead of the near plane, including for sideways views.
	var forward := -camera.global_basis.z
	var alignment := forward.dot(heading)
	if absf(alignment) > 0.001:
		var depth := (centre - camera.global_position).dot(forward)
		centre += heading * (maxf(0.0, 100.0 - depth) / alignment)
	var step := heading * (12.0 if alignment >= 0.0 else -12.0)
	var middle := camera.unproject_position(centre)
	for side in [-1, 1]:
		var edge := centre + across * float(side)
		var a := camera.unproject_position(edge)
		var b := camera.unproject_position(edge + step)
		var normal := a.direction_to(b).orthogonal()
		if normal.dot(middle - a) < 0.0:
			normal = -normal
		blur_material.set_shader_parameter("left_edge" if side < 0 else "right_edge",
			Vector3(normal.x, normal.y, -normal.dot(a)))
	blur_material.set_shader_parameter("viewport_size", camera.get_viewport().get_visible_rect().size)
