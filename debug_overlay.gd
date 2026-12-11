extends Control
# Debug overlay, live-tunable via tuning.cfg [debug]:
#
# trajectory – a yellow line showing where the ship will be over the next
#   `seconds`, extrapolated from its velocity, its measured acceleration
#   (taken in the ship's own frame, so thrust keeps pointing along the nose)
#   and its current turn rate. A dot marks every full second. Approximation
#   only – it knows nothing about future input, gravity wells or collisions.
# hitboxes – outlines of the real collision shapes: the pilot's ship in cyan,
#   every other physics body within hitbox_range in orange. Each shape is drawn
#   as the 2D hull of its projected corners (a concave mesh shows its hull).
# contacts – every resolved collision as a red dot with its normal, fading out
#   over contact_seconds.
# stats – small panel top right: the chosen flight values (F1 / tuning.cfg),
#   zoom, radar and collision settings, plus live speed, turn rate and mode.

var trajectory := true
var seconds := 2.0
var width := 2.0
var step := 1.0 / 30.0
var hitboxes := false
var hitbox_range := 400.0
var contacts := true
var contact_seconds := 1.5
var stats := true
var stats_size := 8.0
var stats_alpha := 0.45
const STATS_INK := Color(0.86, 0.94, 1.0, 0.85)
const STATS_HEAD := Color(0.45, 0.85, 1.0, 0.85)
const COLOR := Color(1.0, 0.86, 0.2, 0.9)
const SHIP_BOX := Color(0.35, 0.95, 1.0, 0.9)
const BODY_BOX := Color(1.0, 0.6, 0.25, 0.8)
const CONTACT := Color(1.0, 0.25, 0.25)
# Bodies are collected once per second, not every frame.
const BODY_REFRESH := 1.0
# Concave meshes with more vertices than this draw their bounding box.
const MAX_VERTICES := 600

var flight: Node
var bodies: Array[Node] = []
var body_clock := 0.0

func setup(owner_flight: Node) -> void:
	flight = owner_flight
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _process(dt: float) -> void:
	body_clock -= dt
	if hitboxes and body_clock <= 0.0 and flight != null:
		body_clock = BODY_REFRESH
		bodies = flight.find_children("*", "PhysicsBody3D", true, false)
	queue_redraw()

func to_px(world: Vector3) -> Vector2:
	var canvas := get_global_transform_with_canvas()
	return (flight.camera.unproject_position(world) - canvas.origin) / canvas.get_scale().x

func _draw() -> void:
	if flight == null or flight.ship == null or flight.overview_selected:
		return
	if hitboxes:
		draw_hitboxes()
	if contacts:
		draw_contacts()
	if trajectory:
		draw_trajectory()
	if stats:
		draw_stats()

func draw_trajectory() -> void:
	var line := PackedVector2Array()
	for point in flight.predicted_path(seconds, step):
		line.append(to_px(point))
	if line.size() < 2:
		return
	draw_polyline(line, COLOR, width, true)
	var per_second := int(round(1.0 / maxf(step, 0.005)))
	for index in range(per_second, line.size(), per_second):
		draw_circle(line[index], width + 1.5, COLOR)

func draw_hitboxes() -> void:
	var ship: Vector3 = flight.ship.global_position
	for body in bodies:
		if not is_instance_valid(body) or not body.is_visible_in_tree():
			continue
		var own: bool = body == flight.ship
		if not own and body.global_position.distance_to(ship) > hitbox_range:
			continue
		for child in body.get_children():
			if child is CollisionShape3D and not child.disabled and child.shape != null:
				draw_shape_outline(child, SHIP_BOX if own else BODY_BOX)

func draw_shape_outline(holder: CollisionShape3D, color: Color) -> void:
	var corners := shape_points(holder.shape)
	if corners.is_empty():
		return
	var to_world := holder.global_transform
	var projected := PackedVector2Array()
	for corner in corners:
		projected.append(to_px(to_world * corner))
	var hull := Geometry2D.convex_hull(projected)
	if hull.size() >= 3:
		draw_polyline(hull, color, 1.5, true)

# Local points that span a shape (box corners, hull points, ring samples).
static func shape_points(shape: Shape3D) -> PackedVector3Array:
	var points := PackedVector3Array()
	if shape is BoxShape3D:
		var half: Vector3 = (shape as BoxShape3D).size * 0.5
		for x in [-1.0, 1.0]:
			for y in [-1.0, 1.0]:
				for z in [-1.0, 1.0]:
					points.append(Vector3(half.x * x, half.y * y, half.z * z))
	elif shape is ConvexPolygonShape3D:
		points = (shape as ConvexPolygonShape3D).points
	elif shape is ConcavePolygonShape3D:
		var data: PackedVector3Array = (shape as ConcavePolygonShape3D).get_faces()
		if data.size() <= MAX_VERTICES:
			points = data
		elif data.size() > 0:
			var box := AABB(data[0], Vector3.ZERO)
			for vertex in data:
				box = box.expand(vertex)
			for i in range(8):
				points.append(box.get_endpoint(i))
	elif shape is SphereShape3D or shape is CylinderShape3D or shape is CapsuleShape3D:
		var radius: float = shape.radius
		for i in range(16):
			var a := TAU * i / 16.0
			points.append(Vector3(cos(a) * radius, 0.0, sin(a) * radius))
	return points

func draw_contacts() -> void:
	var now := Time.get_ticks_msec()
	for contact in flight.impacts.contacts:
		var age := (now - int(contact.msec)) / 1000.0
		if age > contact_seconds:
			continue
		var fade := 1.0 - age / maxf(contact_seconds, 0.01)
		var at := to_px(contact.point)
		var tip := to_px(contact.point + contact.normal * 12.0)
		draw_line(at, tip, Color(CONTACT, fade), 2.0, true)
		draw_circle(at, 4.0, Color(CONTACT, fade))

func stat_lines() -> Array:
	var lines := []
	var values: Dictionary = flight.tuning_panel.values if "tuning_panel" in flight else {}
	if not values.is_empty():
		lines.append(["FLUG", "Tempo %d · Boost %d · Cruise %d m/s" % [values.speed, values.boost, values.cruise]])
		lines.append(["", "Wende %d °/s · Schub %.0f · Seite %.1f m/s²" % [values.turn, values.thrust, values.lateral]])
		lines.append(["", "Bremse %d %%" % values.brake])
		lines.append(["ZOOM", "%d–%d m · jetzt %d m" % [values.zoom_near, values.zoom_far, flight.camera.size]])
	var radar = flight.get("gravity_radar")
	if radar != null:
		lines.append(["RADAR", "%.1f Hz · Ring %d %% · %d m" % [radar.scan_hz, roundi(radar.view_share * 100.0), radar.sensor_range]])
		lines.append(["", "Warnung rot %.1f s · gelb %.1f s" % [radar.danger_red_seconds, radar.danger_warn_seconds]])
	var impacts = flight.get("impacts")
	if impacts != null:
		lines.append(["STOSS", "Abprall %.2f · Reibung %.2f" % [impacts.bounce, impacts.friction]])
	var mode := "Cruise" if flight.get("cruise_enabled") else "Manöver"
	if flight.get("active_leg") != null and flight.active_leg >= 0:
		mode = "Highway"
	var assist := "an" if flight.get("maneuver_assist") else "aus (Newton)"
	lines.append(["LIVE", "%.1f m/s · Gier %d °/s" % [flight.velocity.length(), roundi(rad_to_deg(flight.yaw_rate))]])
	lines.append(["", "%s · Assistenz %s · %s" % [mode, assist, "Pad" if flight.pad_active else "Maus/Tastatur"]])
	return lines

func draw_stats() -> void:
	var font := ThemeDB.fallback_font
	var size_px := int(stats_size)
	var line_height := stats_size + 3.0
	var lines := stat_lines()
	var label_width := font.get_string_size("RADAR  ", HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
	var widest := 0.0
	for line in lines:
		widest = maxf(widest, font.get_string_size(line[1], HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x)
	var box := Rect2(Vector2(size.x - label_width - widest - 24.0, 12.0),
		Vector2(label_width + widest + 12.0, lines.size() * line_height + 8.0))
	draw_rect(box, Color(0.03, 0.05, 0.09, 0.35 * stats_alpha))
	for index in range(lines.size()):
		var baseline := box.position + Vector2(6.0, 4.0 + (index + 1) * line_height - 4.0)
		draw_string(font, baseline, lines[index][0], HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, Color(STATS_HEAD, STATS_HEAD.a * stats_alpha))
		draw_string(font, baseline + Vector2(label_width, 0.0), lines[index][1], HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, Color(STATS_INK, STATS_INK.a * stats_alpha))
