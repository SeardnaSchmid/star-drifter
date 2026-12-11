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

# Live-tunable via tuning.cfg [collision].
# Restitution along the contact normal, and the closing speed (m/s) below
# which a contact is treated as resting (no bounce at all).
var bounce := 0.18
var bounce_min_speed := 0.5
# Coulomb friction along the wall, as a share of the normal impulse.
var friction := 0.25
# Contacts resolved per move: after a hit the rest of the frame's motion
# carries on with the post-impact velocity, so the hull slides along a wall
# instead of stopping dead for that frame.
var slide_iterations := 4
# Turning (pilot or impact spin) that would push the hull deeper into
# something than turn_tolerance (m) first shoves the hull back out – it pivots
# off the wall like a real hull would. Only when that takes more than
# turn_push_max metres is the turn refused.
var turn_tolerance := 0.05
var turn_push_max := 3.0
# Contact points per hit: a hull lying flat against a wall touches along a
# whole edge; averaging them keeps a flat hit from spinning the ship.
const MAX_CONTACTS := 6
# Impact spin hitting a wall while turning: share of the spin that bounces back.
var spin_bounce := 0.3

var bodies: Dictionary[CharacterBody3D, BodyState] = {}
# Diagnostics: what the latest move() ran into, for trial reports.
var last_hit := ""
# Recent contacts for the debug overlay: {point, normal, msec}.
var contacts: Array[Dictionary] = []
const CONTACT_MEMORY := 24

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
		var before := body.transform
		var old_offset := body.basis * state.center
		body.rotate_y(state.spin * dt)
		body.position += old_offset - body.basis * state.center
		if rotation_blocked(body, before):
			body.transform = before
			state.spin = -state.spin * spin_bounce
		state.spin = move_toward(state.spin, 0.0, state.countersteer * dt)
	if body.velocity.is_zero_approx():
		return false
	var motion := body.velocity * dt
	var full := motion.length()
	var hit := false
	for i in range(maxi(slide_iterations, 1)):
		var collision := body.move_and_collide(motion, false, 0.001, false, MAX_CONTACTS)
		if collision == null:
			break
		hit = true
		var collider := collision.get_collider()
		if collider is Node:
			last_hit = "%s @ %s" % [collider.get_path(), (collider as Node3D).global_position if collider is Node3D else Vector3.ZERO]
		var normal := collision.get_normal()
		normal.y = 0.0
		if normal.is_zero_approx():
			break
		normal = normal.normalized()
		# One contact patch: every point on the same collider facing the same
		# way, averaged – a flat face hit pushes through the middle of the edge.
		var point := Vector3.ZERO
		var count := 0
		for index in range(collision.get_collision_count()):
			var other_normal := collision.get_normal(index)
			other_normal.y = 0.0
			if collision.get_collider(index) == collider and other_normal.normalized().dot(normal) > 0.9:
				point += collision.get_position(index)
				count += 1
		point = point / count if count > 0 else collision.get_position()
		remember(point, normal)
		resolve(body, collider as CharacterBody3D, point, normal)
		# Carry on with what is left of this frame at the post-impact velocity,
		# never back into the surface just hit.
		var left := collision.get_remainder().length() / maxf(full, 0.0001)
		motion = body.velocity * dt * left
		motion.y = 0.0
		if motion.dot(normal) < 0.0:
			motion = motion.slide(normal)
		if motion.length() < 0.0001:
			break
	return hit

func remember(point: Vector3, normal: Vector3) -> void:
	contacts.append({"point": point, "normal": normal, "msec": Time.get_ticks_msec()})
	if contacts.size() > CONTACT_MEMORY:
		contacts.pop_front()

# Deepest overlap (m) of the body's collision shapes with anything else, were
# it placed at `at`.
func overlap_depth(body: CharacterBody3D, at: Transform3D) -> float:
	var space := body.get_world_3d().direct_space_state
	var depth := 0.0
	for child in body.get_children():
		if not child is CollisionShape3D or child.disabled or child.shape == null:
			continue
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = child.shape
		query.transform = at * (child as CollisionShape3D).transform
		query.collision_mask = body.collision_mask
		query.exclude = [body.get_rid()]
		var pairs := space.collide_shape(query, 8)
		for index in range(0, pairs.size() - 1, 2):
			depth = maxf(depth, pairs[index].distance_to(pairs[index + 1]))
	return depth

# Flat push (m) that takes the body at `at` out of its deepest overlap.
func separation(body: CharacterBody3D, at: Transform3D) -> Vector3:
	var space := body.get_world_3d().direct_space_state
	var best := Vector3.ZERO
	for child in body.get_children():
		if not child is CollisionShape3D or child.disabled or child.shape == null:
			continue
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = child.shape
		query.transform = at * (child as CollisionShape3D).transform
		query.collision_mask = body.collision_mask
		query.exclude = [body.get_rid()]
		var pairs := space.collide_shape(query, 8)
		for index in range(0, pairs.size() - 1, 2):
			# Pairs alternate: point on our shape, point on the other body.
			var push: Vector3 = pairs[index + 1] - pairs[index]
			push.y = 0.0
			if push.length() > best.length():
				best = push
	return best

# Called after a body turned from `before` to its current pose. A turn that
# grinds the hull into something pivots it back out (small shove away from the
# wall); true only when that is impossible and the turn must be undone.
func rotation_blocked(body: CharacterBody3D, before: Transform3D) -> bool:
	if not bodies.has(body):
		return false
	var allowed := overlap_depth(body, before) + turn_tolerance
	var depth := overlap_depth(body, body.transform)
	if depth <= allowed:
		return false
	var start := body.position
	for attempt in range(4):
		var push := separation(body, body.transform)
		if push.is_zero_approx():
			break
		body.position += push + push.normalized() * 0.01
		depth = overlap_depth(body, body.transform)
		if depth <= allowed:
			break
	if depth <= allowed and body.position.distance_to(start) <= turn_push_max:
		return false
	body.position = start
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
	var rebound := bounce if closing < -bounce_min_speed else 0.0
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
	var drag := clampf(-relative.dot(tangent) / denominator, -friction * impulse, friction * impulse)
	push(body, a, arm_a, tangent * drag)
	if b != null:
		push(other, b, arm_b, -tangent * drag)

func effective_inverse_mass(state: BodyState, arm: Vector3, axis: Vector3) -> float:
	var lever := arm.cross(axis).y
	return state.inverse_mass + lever * lever * state.inverse_inertia

func contact_velocity(body: CharacterBody3D, state: BodyState, arm: Vector3) -> Vector3:
	return body.velocity + (Vector3.UP * (state.pilot_rate + state.spin)).cross(arm)

func push(body: CharacterBody3D, state: BodyState, arm: Vector3, impulse: Vector3) -> void:
	body.velocity += impulse * state.inverse_mass
	state.spin += arm.cross(impulse).y * state.inverse_inertia
	state.player_speed_after_hit = body.velocity.length()
