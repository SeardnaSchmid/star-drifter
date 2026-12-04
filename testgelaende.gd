extends "res://flight.gd"
# Flight test range: no gravity, a reference grid and a fixed sequence of drills
# (straight run, stopping, strafing, slalom, return) with split times.

const GATE_WIDTH := 5.0
const SLALOM_WIDTH := 7.0
const PAD_RADIUS := 2.5
const PAD_SPEED := 0.8
const PAD_HOLD := 0.6
const TRAIL_INTERVAL := 0.15
const TRAIL_LENGTH := 80

static var best_time := INF

# kind, position, gate normal (yaw in degrees, 0 = gate faces -z), drill name, [gate width]
var checkpoints := [
	["gate", Vector3(0, 0, 2), 0.0, "Geradeaus"],
	["gate", Vector3(0, 0, -8), 0.0, "Geradeaus"],
	["gate", Vector3(0, 0, -18), 0.0, "Geradeaus"],
	["pad", Vector3(0, 0, -28), 0.0, "Stopp im Feld"],
	["gate", Vector3(9, 0, -28), 90.0, "Seitwärts, Bug bleibt vorn"],
	["gate", Vector3(18, 0, -28), 90.0, "Seitwärts, Bug bleibt vorn"],
	["pad", Vector3(26, 0, -28), 0.0, "Stopp im Feld"],
	["gate", Vector3(21, 0, -17), 0.0, "Slalom", SLALOM_WIDTH],
	["gate", Vector3(31, 0, -6), 0.0, "Slalom", SLALOM_WIDTH],
	["gate", Vector3(21, 0, 5), 0.0, "Slalom", SLALOM_WIDTH],
	["gate", Vector3(31, 0, 16), 0.0, "Slalom", SLALOM_WIDTH],
	["pad", START, 0.0, "Rückflug & Andocken"],
]
var markers: Array[Node3D] = []
var current := 0
var pad_time := 0.0
var run_time := 0.0
var running := false
var finished := false
var splits: Array[float] = []
var last_position := START
var telemetry := Label.new()
var trail: Array[MeshInstance3D] = []
var trail_timer := 0.0
var was_inside_pad := false

func build_level() -> void:
	# The whole course scales with the ship, so freighters fly it at their size.
	build_grid(4.0 * zoom, 15, -1.2 * zoom)
	for checkpoint in checkpoints:
		checkpoint[1] = START + (checkpoint[1] - START) * zoom
	for i in range(checkpoints.size()):
		var marker := build_pad(checkpoints[i][1]) if checkpoints[i][0] == "pad" else build_gate(checkpoints[i][1], checkpoints[i][2], gate_width(i))
		var label := Label3D.new()
		label.text = str(i + 1)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 64
		label.pixel_size = 0.012
		label.position = Vector3(PAD_RADIUS + 0.6, 1.0, -PAD_RADIUS) if checkpoints[i][0] == "pad" else Vector3(0, 1.6, 0)
		marker.add_child(label)
		marker.scale = Vector3.ONE * zoom
		markers.append(marker)
	setup_telemetry()

func setup_telemetry() -> void:
	status.add_child(telemetry)
	telemetry.position = Vector2(0, 108)
	telemetry.add_theme_font_size_override("font_size", 13)
	telemetry.modulate = Color("#9fb7cc")
	telemetry.mouse_filter = Control.MOUSE_FILTER_IGNORE

func build_grid(spacing: float, cells: int, height: float) -> void:
	var lines := ImmediateMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("#2b4a66")
	lines.surface_begin(Mesh.PRIMITIVE_LINES, material)
	var extent := spacing * cells
	for i in range(-cells, cells + 1):
		var c := i * spacing
		lines.surface_add_vertex(Vector3(c, height, -extent))
		lines.surface_add_vertex(Vector3(c, height, extent))
		lines.surface_add_vertex(Vector3(-extent, height, c))
		lines.surface_add_vertex(Vector3(extent, height, c))
	lines.surface_end()
	var grid := MeshInstance3D.new()
	grid.mesh = lines
	add_child(grid)

func gate_width(index: int) -> float:
	return checkpoints[index][4] if checkpoints[index].size() > 4 else GATE_WIDTH

func pad_radius() -> float:
	return PAD_RADIUS * zoom

func build_gate(pos: Vector3, yaw_degrees: float, width: float) -> Node3D:
	var gate := Node3D.new()
	add_child(gate)
	gate.position = pos
	gate.rotation.y = deg_to_rad(yaw_degrees)
	for side in [-1, 1]:
		var post := StaticBody3D.new()
		gate.add_child(post)
		post.position = Vector3(side * width * 0.5, 0, 0)
		var collider := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.5, 1.6, 0.5)
		collider.shape = shape
		post.add_child(collider)
		block(post, Vector3.ZERO, shape.size, Color.WHITE)
	block(gate, Vector3(0, -1.15, 0), Vector3(width, 0.05, 0.12), Color.WHITE)
	return gate

func build_pad(pos: Vector3) -> Node3D:
	var pad := Node3D.new()
	add_child(pad)
	pad.position = pos
	var disk := MeshInstance3D.new()
	var shape := CylinderMesh.new()
	shape.top_radius = PAD_RADIUS
	shape.bottom_radius = PAD_RADIUS
	shape.height = 0.04
	shape.radial_segments = 40
	disk.mesh = shape
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	disk.material_override = material
	disk.position.y = -1.0
	disk.set_meta("disk", true)
	pad.add_child(disk)
	var r := PAD_RADIUS
	for x in [-r, r]:
		for z in [-r, r]:
			var corner := Vector3(x, -0.9, z)
			block(pad, corner - Vector3(signf(x) * 0.32, 0, 0), Vector3(0.64, 0.1, 0.10), Color.WHITE)
			block(pad, corner - Vector3(0, 0, signf(z) * 0.32), Vector3(0.10, 0.1, 0.64), Color.WHITE)
	return pad

func reset_level() -> void:
	current = 0
	was_inside_pad = false
	pad_time = 0
	run_time = 0
	running = false
	finished = false
	splits.clear()
	last_position = START
	for crumb in trail:
		crumb.queue_free()
	trail.clear()
	paint_markers()

func extra_mass() -> float:
	return 0.0

func paint_markers() -> void:
	for i in range(markers.size()):
		var color := Color("#4d5a68")
		if i < current:
			color = Color("#3f7f5c")
		elif i == current:
			color = Color.AQUAMARINE
		elif i == current + 1:
			color = Color("#9aa7b6")
		for mesh in markers[i].find_children("*", "MeshInstance3D", true, false):
			var tint := color
			if mesh.has_meta("disk"):
				tint.a = 0.3
			(mesh.material_override as StandardMaterial3D).albedo_color = tint
		var label := markers[i].find_children("*", "Label3D", true, false)[0] as Label3D
		label.modulate = color

func update_level(dt: float) -> void:
	if not running and not finished and ship.position.distance_to(START) > 0.6:
		running = true
	if running:
		run_time += dt
	update_trail(dt)
	update_telemetry()
	if finished:
		status.text = "✓ Testgelände  ·  %.1f s" % run_time
		mission_hint.text = "Bestzeit %.1f s  ·  R für neuen Lauf" % best_time
		controls.hide_recovery_target()
		last_position = ship.position
		return
	var checkpoint: Array = checkpoints[current]
	var target: Vector3 = checkpoint[1]
	if checkpoint[0] == "gate":
		if crossed_gate(target, checkpoint[2], gate_width(current) * zoom):
			advance_checkpoint()
		mission_hint.text = "Tor durchfliegen  ·  %.0f m" % ship.position.distance_to(target)
		controls.show_recovery_target(camera.unproject_position(target), Vector2.ZERO, Color.AQUAMARINE, false)
	else:
		var distance := ship.position.distance_to(target)
		var disk := markers[current].get_child(0) as MeshInstance3D
		(disk.material_override as StandardMaterial3D).albedo_color.a = 0.25 + 0.2 * sin(elapsed * 5)
		var inside := distance <= pad_radius()
		if inside != was_inside_pad:
			log_event("pad n=%d %s speed=%.2f" % [current + 1, "enter" if inside else "leave", velocity.length()])
			was_inside_pad = inside
		if inside and velocity.length() <= PAD_SPEED:
			pad_time += dt
			if pad_time >= PAD_HOLD:
				advance_checkpoint()
		else:
			pad_time = 0
		if pad_time > 0:
			mission_hint.text = "Halten  ·  %d %%" % mini(100, roundi(100 * pad_time / PAD_HOLD))
		else:
			mission_hint.text = "Im Feld stoppen  ·  %.0f m  ·  %.1f / ≤ %.1f m/s" % [distance, velocity.length(), PAD_SPEED]
		controls.show_recovery_target(camera.unproject_position(target), screen_motion(-velocity), Color.AQUAMARINE, distance <= 8.0 * zoom)
	if not finished:
		status.text = "%d/%d  %s  ·  %.1f s" % [current + 1, checkpoints.size(), checkpoints[current][3], run_time]
	last_position = ship.position

func crossed_gate(center: Vector3, yaw_degrees: float, width: float) -> bool:
	var normal := Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(yaw_degrees))
	var before := (last_position - center).dot(normal)
	var after := (ship.position - center).dot(normal)
	if signf(before) == signf(after) or is_zero_approx(after - before):
		return false
	var t := before / (before - after)
	var crossing := last_position.lerp(ship.position, t)
	var offset := absf((crossing - center).dot(normal.cross(Vector3.UP)))
	if offset > width * 0.5 and offset < width * 2:
		log_event("gate n=%d miss offset=%.2f" % [current + 1, offset])
	return offset <= width * 0.5

func advance_checkpoint() -> void:
	splits.append(run_time)
	log_event("checkpoint n=%d kind=%s split=%.2f speed=%.2f" % [current + 1, checkpoints[current][0], run_time, velocity.length()])
	pad_time = 0
	was_inside_pad = false
	mission_audio.play()
	current += 1
	if current >= checkpoints.size():
		current = checkpoints.size()
		finished = true
		running = false
		best_time = minf(best_time, run_time)
		log_event("finished time=%.2f" % run_time)
	paint_markers()

func update_trail(dt: float) -> void:
	trail_timer += dt
	if trail_timer < TRAIL_INTERVAL or velocity.length() < 0.05:
		return
	trail_timer = 0
	var crumb := block(self, ship.position + Vector3(0, -1.1 * zoom, 0), Vector3(0.18, 0.02, 0.18) * zoom, Color.WHITE)
	var material := crumb.material_override as StandardMaterial3D
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	# Blue when slow, orange at cruise speed and above.
	material.albedo_color = Color("#4f8fd0").lerp(Color("#ffb066"), clampf(velocity.length() / cruise_speed_mps, 0, 1))
	trail.append(crumb)
	if trail.size() > TRAIL_LENGTH:
		trail.pop_front().queue_free()

func update_telemetry() -> void:
	var heading := fposmod(-rad_to_deg(ship.rotation.y), 360)
	var local := ship.basis.inverse() * velocity
	telemetry.text = hull.name + "  ·  " + Catalog.mass_text(mass_kg) + "\nv %.2f m/s  (vor %+.2f  seit %+.2f)\nKurs %03.0f°  ·  Drehrate %+.0f°/s\nNeigung x %+.2f  y %+.2f%s" % [
		velocity.length(), -local.z, local.x, heading, rad_to_deg(yaw_rate),
		tilt_input.x, tilt_input.y, "  ·  STANDBY" if standby else ""]
	if splits.size() > 0:
		telemetry.text += "\nZwischenzeiten " + "  ".join(PackedStringArray(splits.map(func(t): return "%.1f" % t)))
