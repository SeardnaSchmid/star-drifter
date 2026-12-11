extends RefCounted
const Flight := preload("res://flight.gd")
# The highway's physical vocabulary: gate rings, truss bridges, energy
# couplings and lane bands (docs/design/highway-tor.md). Geometry arrives
# from the level's links; the global tuning defaults (ring radius, plate
# count, lane width) are passed in, so a level may override them.

# Shared per-build state: the gate paint palette and the ring meshes every
# gate shares.
class Ctx:
	var palette: Dictionary = {}
	var groove_mesh: TorusMesh
	var plasma_halo: TorusMesh
	var arch_mesh: TorusMesh

# Inner classes cannot reach the outer script's statics, so the ctx setup
# lives here.
static func setup_ctx(ctx: Ctx, tuning: Dictionary) -> void:
	var ring_radius: float = tuning["ring_radius"]
	ctx.groove_mesh = ring_mesh(ring_radius - 0.4, ring_radius + 1.0)
	ctx.plasma_halo = ring_mesh(ring_radius - 3.0, ring_radius + 6.0)
	ctx.arch_mesh = ring_mesh(ring_radius, ring_radius + 4.0)

static func ring_mesh(inner: float, outer: float) -> TorusMesh:
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner
	mesh.outer_radius = outer
	mesh.rings = 48
	mesh.ring_segments = 8
	return mesh

# Shared gate materials: one sight-range entry per colour instead of one per
# part, so a whole gate fades with a handful of materials.
static func paint(ctx: Ctx, color: Color, unshaded := false) -> StandardMaterial3D:
	var key := color.to_html() + ("u" if unshaded else "")
	if not ctx.palette.has(key):
		var material: StandardMaterial3D
		if unshaded:
			material = StandardMaterial3D.new()
			material.albedo_color = color
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		else:
			material = Flight.hull_material(color)
		ctx.palette[key] = material
	return ctx.palette[key]

static func block(parent: Node3D, pos: Vector3, size: Vector3, material: StandardMaterial3D) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = size
	part.mesh = shape
	part.material_override = material
	parent.add_child(part)
	part.position = pos
	return part

# Glowing lane band of one carriageway, just below the flight plane: shows
# where this direction runs before the ship is in it. Additive, no collision.
static func build_lane(flight, ctx: Ctx, tuning: Dictionary, leg: int, from: Vector3, to: Vector3,
		lane_materials: Dictionary, active_leg: int) -> void:
	var lane_half: float = tuning["lane_half"]
	var length := from.distance_to(to)
	var mesh := PlaneMesh.new()
	mesh.size = Vector2((lane_half + 16.0) * 2.0, length)
	var material := ShaderMaterial.new()
	material.shader = preload("res://highway_lane.gdshader")
	lane_materials[leg] = material
	material.set_shader_parameter("strength", float(tuning["lane_idle"]) * (float(tuning["lane_gain"]) if leg == active_leg else 1.0))
	material.set_shader_parameter("half_width", lane_half)
	material.set_shader_parameter("half_length", length * 0.5)
	var band := MeshInstance3D.new()
	band.name = "HighwayLane"
	band.mesh = mesh
	band.material_override = material
	band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flight.add_child(band)
	band.basis = Basis.looking_at(from.direction_to(to))
	band.position = from.lerp(to, 0.5) + Vector3.DOWN * 8.0

static func ring_plasma(gate: Node3D, mesh: TorusMesh, color: Color, glow: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://highway_plasma.gdshader")
	material.set_shader_parameter("plasma_color", color)
	material.set_shader_parameter("glow", glow)
	var ring := MeshInstance3D.new()
	ring.mesh = mesh
	ring.material_override = material
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gate.add_child(ring)
	# The torus' hole is its local Y; rotation.z stands the hoop up across
	# the lane with the hole along the gate's local X (the lane heading), so
	# the light ring rides the arch the ship flies through.
	ring.rotation.z = PI / 2.0
	return material

# Double gate of a two-way link (docs/design/highway-tor.md): one ring over
# each carriageway on the same cross line, joined by a truss bridge between
# the facing shoulders, an orange energy coupling at each bridge end.
static func build_gate_pair(flight, ctx: Ctx, tuning: Dictionary, at_a: Vector3, heading_a: Vector3,
		at_b: Vector3, heading_b: Vector3, color_a: Color, color_b: Color,
		caption_a: String, caption_b: String, entry_a, entry_b) -> void:
	var yaw := atan2(-heading_a.z, heading_a.x)
	var z_hat := Vector3(sin(yaw), 0.0, cos(yaw))
	# Which local side of ring A the partner rides (anti-parallel lanes: the
	# same sign places the inner shoulder in both rings' own frames).
	var side := signf((at_b - at_a).dot(z_hat))
	var ring_a := build_ring(flight, ctx, tuning, at_a, heading_a, color_a, caption_a, entry_a)
	var ring_b := build_ring(flight, ctx, tuning, at_b, heading_b, color_b, caption_b, entry_b)
	build_bridge(flight, ctx, tuning, ring_a, at_b, side)
	build_coupling(flight, ctx, tuning, ring_a, entry_a, side)
	build_coupling(flight, ctx, tuning, ring_b, entry_b, side)

# One-way link: a single full ring over its carriageway. The energy coupling
# is integrated into one side shoulder with a closed housing that follows
# the ring curvature; the opposite shoulder stays a plain metal arch.
static func build_single_gate(flight, ctx: Ctx, tuning: Dictionary, at: Vector3, heading: Vector3,
		color: Color, caption: String, entry) -> void:
	var gate := build_ring(flight, ctx, tuning, at, heading, color, caption, entry)
	build_coupling(flight, ctx, tuning, gate, entry, 1.0, true)

# One ring of a highway gate: a vertical hoop across its carriageway whose
# opening shows along the lane. A slim base ring runs all the way round (the
# lower arch and the shoulders); the upper arch is wedge-shaped graphite
# plates with narrow titanium chamfers and amber maintenance lights at the
# joints, thinning toward the shoulders into the slim lower arch. The
# ice-blue light groove rides the inner edge and carries the far contour and
# the entry flash.
static func build_ring(flight, ctx: Ctx, tuning: Dictionary, at: Vector3, heading: Vector3,
		color: Color, caption: String, entry) -> Node3D:
	var ring_radius: float = tuning["ring_radius"]
	var upper_plates: int = tuning["upper_plates"]
	var gate := Node3D.new()
	flight.add_child(gate)
	gate.position = at
	gate.rotation.y = atan2(-heading.z, heading.x)
	# A fixed gate is a mass of its own: the radar marks it without a list.
	flight.add_gravity_mark(gate, tuning["gravity_mark_range"])
	if entry != null:
		entry.plasma.append(ring_plasma(gate, ctx.plasma_halo, color, 0.08))
		entry.plasma.append(ring_plasma(gate, ctx.groove_mesh, color, 0.55))
	# Slim base ring all the way round: lower arch, shoulders, and the metal
	# the bridge seats on. The torus' hole is its local Y; rotation.z stands
	# the hoop up across the lane with the hole along the gate's local X –
	# the lane heading – so the ship flies through the opening.
	var base := MeshInstance3D.new()
	base.mesh = ctx.arch_mesh
	base.material_override = paint(ctx, Color("#1c242e"))
	gate.add_child(base)
	base.rotation.z = PI / 2.0
	# Physical gate: the hoop is a real body, the opening (84 m) clears the
	# lane (68 m); an off-course approach thumps into the arch.
	base.create_trimesh_collision()
	# Upper arch: wedge-shaped graphite plates from shoulder to shoulder,
	# slimmer toward the shoulders, each with a narrow titanium chamfer on
	# its outer face at every joint and amber maintenance lights at every
	# other joint, all much smaller than the orange couplings.
	var span := PI / float(upper_plates)
	for plate in range(upper_plates):
		var middle := (float(plate) + 0.5) * span
		var thick: float = 5.4 + 1.6 * sin(middle)
		var middle_r: float = ring_radius + thick * 0.5
		var slab := block(gate, Vector3(0.0, middle_r * sin(middle), middle_r * cos(middle)),
			Vector3(7.5 + 2.5 * sin(middle), thick, 2.0 * middle_r * sin(span * 0.5) + 2.0),
			paint(ctx, Color("#232b36")))
		# Radial spin: the plate's local Y turns onto the ring's radial axis.
		slab.rotation.x = PI / 2.0 - middle
		slab.create_trimesh_collision()
		if entry != null and plate == (upper_plates >> 1):
			# Flush silver-blue inlay on the crown, pointing along gate-local +X.
			var tip := Vector3(3.6, thick * 0.5 + 0.08, 0)
			for flank in [-1.0, 1.0]:
				var tail := Vector3(-3.3, tip.y, flank * 7.3)
				var inlay := block(slab, (tail + tip) * 0.5,
					Vector3(1.7, 0.14, tip.distance_to(tail)), paint(ctx, Color("#b0c6d1"), true))
				inlay.basis = Basis.looking_at(tip.direction_to(tail))
				inlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for joint in range(1, upper_plates):
		var angle := float(joint) * span
		var face_r: float = ring_radius + (10.8 + 1.6 * sin(angle - span * 0.5)
			+ 1.6 * sin(angle + span * 0.5)) * 0.5 + 0.3
		block(gate, Vector3(0.0, face_r * sin(angle), face_r * cos(angle)),
			Vector3(7.9, 1.2, 2.4), paint(ctx, Color("#8a93a0"))).rotation.x = PI / 2.0 - angle
		if joint % 2 == 1:
			block(gate, Vector3(0.0, (ring_radius - 0.6) * sin(angle), (ring_radius - 0.6) * cos(angle)),
				Vector3(2.2, 1.2, 1.0), paint(ctx, Color("#ffb648"), true)).rotation.x = PI / 2.0 - angle
	# Frame and lamps only up close; the light groove reads from far out.
	flight.sight_ranges.register(gate, flight.sight_ranges.RING_DETAIL)
	if entry != null:
		for part in gate.get_children():
			if part is MeshInstance3D and part.material_override == entry.plasma[1]:
				flight.sight_ranges.register(part, flight.sight_ranges.RING_CONTOUR)
	if caption.is_empty():
		return gate
	var signpost := Label3D.new()
	gate.add_child(signpost)
	# Above the arch, over the approach side; the billboard stays legible
	# from whichever direction the lane is flown.
	signpost.position = Vector3(-20.0, ring_radius + 18.0, 0.0)
	signpost.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	signpost.pixel_size = 0.32
	signpost.font_size = 36
	signpost.modulate = color
	signpost.no_depth_test = true
	signpost.text = caption
	signpost.visible = not flight.mouse_flight
	return gate

# Truss bridge between the facing shoulders of a gate pair: two parallel
# titanium chords across the median with diagonal struts between them
# leaving open triangles; the chord ends seat in dark mounts on the rings.
static func build_bridge(flight, ctx: Ctx, tuning: Dictionary, gate: Node3D, at_partner: Vector3, side: float) -> void:
	var ring_radius: float = tuning["ring_radius"]
	var span := gate.position.distance_to(at_partner) - ring_radius * 2.0
	for top in [-1.0, 1.0]:
		var chord := block(gate, Vector3(0.0, top * 5.2, side * (ring_radius + span * 0.5)),
			Vector3(4.6, 4.6, span + 2.0), paint(ctx, Color("#79828e")))
		chord.create_trimesh_collision()
	var bays := maxi(1, roundi(span / 8.0))
	var bay := span / float(bays)
	for step in range(bays):
		var forward := step % 2 == 0
		var z_near := side * (ring_radius + float(step) * bay)
		var z_far := side * (ring_radius + float(step + 1) * bay)
		var upper := Vector3(0.0, 5.2, z_near if forward else z_far)
		var lower := Vector3(0.0, -5.2, z_far if forward else z_near)
		var strut := block(gate, (upper + lower) * 0.5, Vector3(2.4, 2.4, upper.distance_to(lower)),
			paint(ctx, Color("#79828e")))
		strut.basis = Basis.looking_at((lower - upper).normalized())
		strut.create_trimesh_collision()
	for top in [-1.0, 1.0]:
		for end in [-1.0, 1.0]:
			block(gate, Vector3(0.0, top * 2.2,
				side * (ring_radius + 1.5 + (span - 3.0) * (0.5 * (float(end) + 1.0)))),
				Vector3(5.5, 9.5, 7.0), paint(ctx, Color("#171e28")))

# Energy coupling on the bridge-facing shoulder of a ring (design §2.3): a
# hexagonal orange deck plate on a dark mount, proud of the arch's inner
# face. The visible plate centre is the ring's damage target for later.
static func build_coupling(flight, ctx: Ctx, tuning: Dictionary, gate: Node3D, entry, side: float, curved := false) -> void:
	var ring_radius: float = tuning["ring_radius"]
	if curved:
		# Closed housing following the ring curvature: five graphite boxes
		# arched over the shoulder, fully outside the usable opening.
		for step in range(-2, 3):
			var angle := float(step) * 0.1
			var shell := block(gate, Vector3(0.0, (ring_radius + 2.6) * sin(angle),
				side * (ring_radius + 2.6) * cos(angle)), Vector3(12.5, 5.6, 7.0),
				paint(ctx, Color("#232b36")))
			shell.rotation.x = PI / 2.0 - angle
	else:
		block(gate, Vector3(0.0, 0.0, side * (ring_radius + 2.4)), Vector3(13.0, 13.0, 6.4),
			paint(ctx, Color("#171e28")))
	var plate := MeshInstance3D.new()
	var hex := CylinderMesh.new()
	hex.top_radius = 7.2
	hex.bottom_radius = 7.2
	hex.height = 2.0
	hex.radial_segments = 6
	plate.mesh = hex
	plate.material_override = paint(ctx, Color("#ff9a30"), true)
	gate.add_child(plate)
	plate.position = Vector3(0.0, 0.0, side * (ring_radius - 0.8))
	# The hex axis onto the ring's radial-across axis: the plate faces the
	# bridge and reads from the median side.
	plate.rotation.x = PI / 2.0
	if entry != null:
		entry.coupling = plate