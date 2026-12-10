extends RefCounted

class BodyState:
	var center: Vector3
	var inverse_mass: float
	var inverse_inertia: float
	var spin := 0.0
	var anchored := false
	var pilot_rate := 0.0
	var countersteer: float
	var player_speed_after_hit := 0.0

	func _init(mass: float, inertia: float, local_center: Vector3, recovery: float) -> void:
		center = local_center
		inverse_mass = 1.0 / mass
		inverse_inertia = 1.0 / inertia
		countersteer = recovery

const BOUNCE := 0.18
const FRICTION := 0.25

var bodies: Dictionary[CharacterBody3D, BodyState] = {}
# Diagnostics: what the latest move() ran into, for trial reports.
var last_hit := ""

func add_ship(body: CharacterBody3D, platform: Dictionary) -> void:
	var recovery := float(platform.torque) / float(platform.inertia) * 0.22
	bodies[body] = BodyState.new(platform.mass, platform.inertia, platform.center_of_mass, recovery)

func add_asteroid(body: CharacterBody3D, mass: float, radius: float) -> void:
	bodies[body] = BodyState.new(mass, 0.4 * mass * radius * radius, Vector3.ZERO, 0.0)

func clear_motion(body: CharacterBody3D) -> void:
	var state := bodies[body]
	state.spin = 0.0
	state.pilot_rate = 0.0
	state.player_speed_after_hit = 0.0
	body.velocity = Vector3.ZERO

func move(body: CharacterBody3D, dt: float, pilot_rate := 0.0) -> bool:
	var state := bodies[body]
	if state.anchored:
		return false
	state.pilot_rate = pilot_rate
	if not is_zero_approx(state.spin):
		# Keep the visual origin on its arc around the centre of mass during the spin.
		var old_offset := body.basis * state.center
		body.rotate_y(state.spin * dt)
		body.position += old_offset - body.basis * state.center
		state.spin = move_toward(state.spin, 0.0, state.countersteer * dt)
	if body.velocity.is_zero_approx():
		return false
	var collision := body.move_and_collide(body.velocity * dt)
	if collision == null:
		return false
	var collider := collision.get_collider()
	if collider is Node:
		last_hit = "%s @ %s" % [collider.get_path(), (collider as Node3D).global_position if collider is Node3D else Vector3.ZERO]
	var normal := collision.get_normal()
	normal.y = 0.0
	if not normal.is_zero_approx():
		resolve(body, collision.get_collider() as CharacterBody3D, collision.get_position(), normal.normalized())
	return true

func resolve(body: CharacterBody3D, other: CharacterBody3D, point: Vector3, normal: Vector3) -> void:
	var a := bodies[body]
	var b: BodyState = bodies.get(other)
	if b != null and b.anchored:
		b = null
	var arm_a := point - body.to_global(a.center)
	var arm_b := point - other.to_global(b.center) if b != null else Vector3.ZERO
	var relative := contact_velocity(body, a, arm_a)
	if b != null:
		relative -= contact_velocity(other, b, arm_b)
	var closing := relative.dot(normal)
	if closing >= 0.0:
		return
	var denominator := effective_inverse_mass(a, arm_a, normal)
	if b != null:
		denominator += effective_inverse_mass(b, arm_b, normal)
	var rebound := BOUNCE if closing < -0.5 else 0.0
	var impulse := -(1.0 + rebound) * closing / denominator
	push(body, a, arm_a, normal * impulse)
	if b != null:
		push(other, b, arm_b, -normal * impulse)

	relative = contact_velocity(body, a, arm_a)
	if b != null:
		relative -= contact_velocity(other, b, arm_b)
	var tangent := normal.cross(Vector3.UP)
	denominator = effective_inverse_mass(a, arm_a, tangent)
	if b != null:
		denominator += effective_inverse_mass(b, arm_b, tangent)
	var friction := clampf(-relative.dot(tangent) / denominator, -FRICTION * impulse, FRICTION * impulse)
	push(body, a, arm_a, tangent * friction)
	if b != null:
		push(other, b, arm_b, -tangent * friction)

func effective_inverse_mass(state: BodyState, arm: Vector3, axis: Vector3) -> float:
	var lever := arm.cross(axis).y
	return state.inverse_mass + lever * lever * state.inverse_inertia

func contact_velocity(body: CharacterBody3D, state: BodyState, arm: Vector3) -> Vector3:
	return body.velocity + (Vector3.UP * (state.pilot_rate + state.spin)).cross(arm)

func push(body: CharacterBody3D, state: BodyState, arm: Vector3, impulse: Vector3) -> void:
	body.velocity += impulse * state.inverse_mass
	state.spin += arm.cross(impulse).y * state.inverse_inertia
	state.player_speed_after_hit = body.velocity.length()
