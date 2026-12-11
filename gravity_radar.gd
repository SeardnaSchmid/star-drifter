extends Control
# Gravity radar: a pulse-laser proximity sensor drawn as a ring in the flight
# plane round the ship. On a pulse heartbeat (scan_hz), `rays` physics casts
# fan out from the hull; wherever one hits anything the ship could touch, a
# thin bar lights at that bearing, standing on the ring and growing outward
# the closer the hit is; a hit inside the ring keeps the full bar, moved in
# to where it is. Because every ray that touches an object lights its
# slots, a big object shows as the arc it actually occupies – a wall ahead
# fills just the facing it presents. Detection dies out at sensor_range, rises
# to knee_strength at knee_at and is full once the hit is in view. Warning
# bars (longer, thicker) come from the course prediction (flight.predicted_path,
# the same as the yellow debug line): red where the hull box would touch a hit
# within danger_red_seconds, yellow within danger_warn_seconds. Empty ring can show faint dots (dot_every). Bearing only; names, ranges and counts stay with the
# scanner.
#
# Sources only feed the landmark icons: named landmarks
# (stations, gates, ships, rocks, wrecks) register themselves, and a universal
# sweep turns EVERY remaining physics body in the world into a source. Soft
# landmarks the ship can fly straight through (gates, beacons, stations,
# wrecks) get a small diamond on the object itself. The pilot's own ship is
# exempt from both the sweep and the rays. The sky planet never shows.

# Every `var` below is live-tunable: tuning.cfg [radar] sets it by name and
# the game picks the change up within half a second (see live_tuning.gd).
#
# Ring: lies in the flight plane round the ship, so the tilted camera draws it
# as a flat ellipse. view_share sizes it (share of the shorter screen side,
# along the ring's widest axis); MIN_SHARE is its floor, GAP the clearance
# kept outside the shield or gun ring.
var view_share := 0.2
const MIN_SHARE := 0.15
const GAP := 12.0
# Bars: thin strokes standing on the ring and growing OUTWARD with closeness –
# a far hit is a short dot, a hit beside the hull a long bar. Pitch is the
# spacing along the ring (pixels), so the bar count follows the ring size.
var stroke := 1.2
var tick_pitch := 3.0
var tick_length_far := 2.0
var tick_length_near := 18.0
# Collision-course bars: longer and thicker on top of the red.
var danger_length_scale := 1.4
# Course warning from the prediction: red if the hull touches a hit within
# this many seconds, yellow within the warn time; margin (m) round the hull box.
var danger_red_seconds := 1.0
var danger_warn_seconds := 2.0
var danger_margin := 2.0
# Prediction step for the warning (s).
const DANGER_STEP := 1.0 / 30.0
var danger_stroke := 2.4
var min_brightness := 0.3
# Faint dots mark the empty ring every `dot_every` slots, so the sensor's
# circle reads even when nothing is near.
var dot_every := 0
var dot_alpha := 0.3
const TICK_ALPHA := 0.95
const COLOR := Color(0.86, 0.93, 1.0)
const FADE_RESPONSE := 4.0
# Landmark icons (gates, beacons, stations, wrecks): a small diamond drawn on
# the object itself instead of a tick on the ring.
var icon_size := 5.0
const ICON_COLOR := Color(0.45, 0.95, 0.62)
# Detection in three stages: nothing beyond sensor_range (metres); from there
# the strength rises linearly to knee_strength at knee_at, then on to full
# strength once the hit is in view. "In view" is full_at_view × half the
# shorter screen side in metres (follows the zoom); full_at_view = 0 uses the
# fixed full_at instead.
var sensor_range := 750.0
var knee_at := 300.0
var knee_strength := 0.6
var full_at_view := 1.0
var full_at := 0.0
# Ring size: ring_metres > 0 fixes the ring to that radius in the world (the
# screen size then follows the zoom); 0 sizes it by view_share of the screen.
var ring_metres := 0.0
# Hits inside the ring keep the full bar length but move inward: the bar
# stands where the object really is (pulled in from the ring), never closer to
# the hull than inner_floor × ring radius.
var inner_floor := 0.3
# Opacity factor for those inner bars, so they don't hide the object itself.
var inner_alpha := 0.35
# Inner bars also get a hard, opaque base (base_length pixels at their foot –
# together a solid floor line where the object begins); only the rest of the
# bar takes inner_alpha.
var base_length := 3.0
# Pulse scan: `rays` physics casts fan out from the hull in the flight plane on
# a heartbeat of scan_hz. Each ray is a real cast against whatever the ship
# could touch, so a hit's distance is already surface distance – a wall lights
# every ray that touches it, nothing needs registering or sizing by hand.
var rays := 256
var scan_hz := 8.0
# Rocks within this distance merge into one source. It used to be large (450 m)
# to keep far fields readable; with the near-sensor cap, rocks only matter when
# you are among them, so each rock now keeps its own identity (only very close
# neighbours still fuse). A source's bearing is its group average.
const CLUSTER_RADIUS := 40.0
# Warning: red only for a predicted collision course – closest approach within
# DANGER_TIME seconds and closer than the body's radius + shield + margin.
const DANGER := Color(1.0, 0.33, 0.28)
const WARN := Color(1.0, 0.82, 0.25)
const DebugOverlay := preload("res://debug_overlay.gd")
const DANGER_TIME := 8.0
const DANGER_MARGIN := 25.0
const SHIP_HAZARD_RADIUS := 25.0

var flight: Node
var enabled := true
# {nodes:Array[Node3D] or at:Vector3, range, shown, danger, [hazard] radius for fixed}
var sources: Array[Dictionary] = []
# flight.gravity_version changes whenever an entity registers a mark.
var marks_version := 0
# Per-direction results of the pulse scan: world bearing, hit distance (INF =
# open space) and a collision-course flag. Filled every _process, read by _draw.
var scan_angle := PackedFloat32Array()
var scan_hit := PackedFloat32Array()
var scan_danger := PackedFloat32Array()
var scan_timer := 0.0
# Half size of the pilot's hull box in its own XZ plane (x = beam, y = length).
var hull_half := Vector2.ZERO
# Metres of "in view" for the full-strength stage, refreshed every frame.
var view_reach := 0.0

func setup(owner_flight: Node) -> void:
	flight = owner_flight
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func rebuild() -> void:
	sources.clear()
	for stop in range(flight.STOPS.size()):
		add_fixed(flight.stop_position(stop), sensor_range)
	add_fixed(flight.test_buoy_position(), sensor_range)
	add_fixed(flight.relay_run.approach_point, sensor_range)
	# Ships move and can be destroyed: tracked live, silent while gone.
	sources.append({"nodes": [flight.escort], "range": sensor_range, "shown": 0.0, "danger": 0.0, "ship": true})
	sources.append({"nodes": [flight.enemy], "range": sensor_range, "shown": 0.0, "danger": 0.0, "ship": true})
	sources.append({"nodes": [flight.relay_run.traffic], "range": sensor_range, "shown": 0.0, "danger": 0.0})
	add_fixed(flight.relay_run.waystation, sensor_range)
	add_fixed(flight.relay_run.landmark, sensor_range)
	add_fixed(flight.wreck_field, sensor_range)
	# Registered marks: each highway gate of either carriageway, and anything
	# placed in the world later that carries its own gravity. Same flat range.
	for mark in flight.gravity_marks:
		sources.append({"nodes": [mark.node], "range": sensor_range, "shown": 0.0, "danger": 0.0, "hazard": mark.hazard, "icon": mark.hazard <= 0.0})
	# Large rocks, grouped once by position so a group never splits mid-flight.
	var groups: Array[Dictionary] = []
	for rock in flight.sensor_asteroids:
		var radius: float = rock.get_meta("radius", 0.0)
		var home: Dictionary = {}
		for group in groups:
			if group.anchor.distance_to(rock.position) < CLUSTER_RADIUS:
				home = group
				break
		if home.is_empty():
			home = {"anchor": rock.position, "nodes": [], "mass": 0.0}
			groups.append(home)
		home.nodes.append(rock)
		home.mass += radius ** 3
	for group in groups:
		sources.append({"nodes": group.nodes, "range": sensor_range, "shown": 0.0, "danger": 0.0})
	# Universal rule: every remaining physics body in the world is a mass and
	# shows on the near sensor – port structures, stop markers, relay pylons,
	# anything any scene adds later. The pilot's own ship, bodies already
	# registered above (ships, rocks, gates, wrecks) and bodies sitting on a
	# fixed landmark (stop blocks, station cores) are skipped, so nothing is
	# counted twice. Swept scenery reports presence only: it carries no hazard,
	# so it never flashes a false red collision warning while docking.
	var fixed_sources: Array[Dictionary] = []
	var covered: Dictionary = {}
	for source in sources:
		if source.has("at"):
			fixed_sources.append(source)
		elif source.has("nodes"):
			for node in source.nodes:
				covered[node] = true
	for body in flight.find_children("*", "PhysicsBody3D", true, false):
		if body == flight.ship or covered.has(body):
			continue
		var extent := body_extent(body)
		var near: Dictionary = {}
		for fixed in fixed_sources:
			if body.global_position.distance_to(fixed.at) < 32.0:
				near = fixed
				break
		if near.is_empty():
			sources.append({"nodes": [body], "range": sensor_range, "shown": 0.0, "danger": 0.0, "hazard": 0.0, "extent": extent})
		else:
			# A landmark absorbs its structure's size: a station lights up as
			# the area it is, never as a dimensionless point.
			near["extent"] = maxf(float(near.get("extent", 0.0)), extent)
	# Every source ends up with a real extent: rocks carry their radius, ships
	# their shield bubble, fixed landmarks whatever their structure contributed.
	for source in sources:
		if float(source.get("extent", 0.0)) <= 0.0:
			source["extent"] = source_extent(source)

# Stations, gates and beacons never warn (docking flies straight at them).
func add_fixed(at: Vector3, range_m: float, hazard := 0.0) -> void:
	sources.append({"at": at, "range": range_m, "shown": 0.0, "danger": 0.0, "hazard": hazard, "icon": true})

# Radius of a collision shape, measured around its own centre.
static func shape_extent(shape: Shape3D) -> float:
	if shape is BoxShape3D:
		return (shape as BoxShape3D).size.length() * 0.5
	if shape is SphereShape3D:
		return (shape as SphereShape3D).radius
	if shape is CylinderShape3D:
		var cylinder := shape as CylinderShape3D
		return Vector2(cylinder.radius, cylinder.height * 0.5).length()
	if shape is ConvexPolygonShape3D:
		var points: PackedVector3Array = (shape as ConvexPolygonShape3D).points
		if points.size() == 0:
			return 0.0
		var center := Vector3.ZERO
		for point in points:
			center += point
		center /= points.size()
		var best := 0.0
		for point in points:
			best = maxf(best, point.distance_to(center))
		return best
	if shape is ConcavePolygonShape3D:
		# create_trimesh_collision() builds these; `data` holds the triangle
		# vertices. Radius around the vertex centroid.
		var vertices: PackedVector3Array = (shape as ConcavePolygonShape3D).data
		if vertices.size() == 0:
			return 0.0
		var center := Vector3.ZERO
		for vertex in vertices:
			center += vertex
		center /= vertices.size()
		var best := 0.0
		for vertex in vertices:
			best = maxf(best, vertex.distance_to(center))
		return best
	return 0.0

# Size of a physics body: the largest half-extent of its collision shapes.
static func body_extent(body: Node3D) -> float:
	var best := 0.0
	for child in body.get_children():
		if child is CollisionShape3D and child.shape != null:
			best = maxf(best, shape_extent(child.shape))
	return best

# Size of a radar source: explicit extent wins; otherwise the biggest radius
# among its members (rock meta radius), their collision shapes, or – for ships –
# the shield bubble that already defines their combat size.
func source_extent(source: Dictionary) -> float:
	var fixed: float = float(source.get("extent", 0.0))
	if fixed > 0.0:
		return fixed
	var best := 0.0
	for node in source.get("nodes", []):
		if not is_instance_valid(node):
			continue
		best = maxf(best, float(node.get_meta("radius", 0.0)))
		best = maxf(best, body_extent(node))
		if node is CharacterBody3D and flight != null \
				and flight.has_method("shield_radius") and flight.has_method("combat_platform"):
			best = maxf(best, flight.shield_radius(flight.combat_platform(node)))
	return best

# True when the ship, holding its course, would pass closer than `radius` to a
# body at `at` moving with `body_velocity` within DANGER_TIME.
func on_collision_course(at: Vector3, body_velocity: Vector3, radius: float) -> bool:
	var offset: Vector3 = at - flight.ship.position
	offset.y = 0.0
	var closing: Vector3 = flight.velocity - body_velocity
	closing.y = 0.0
	var speed_squared := closing.length_squared()
	if speed_squared < 1.0:
		return false
	var when := offset.dot(closing) / speed_squared
	if when <= 0.0 or when > DANGER_TIME:
		return false
	var miss := (offset - closing * when).length()
	return miss < radius + flight.shield_radius(flight.hull) + DANGER_MARGIN

func threatening(source: Dictionary) -> bool:
	if source.has("at"):
		return source.hazard > 0.0 and on_collision_course(source.at, Vector3.ZERO, source.hazard)
	# Registered marks decide by their own hazard radius; 0 or less means the
	# mark never warns (a gate is flown through on purpose). Sources without
	# the key fall back to the node meta (ships and rocks warn).
	var fixed_hazard: float = source.get("hazard", -1.0)
	if fixed_hazard == 0.0:
		return false
	for node in source.nodes:
		if not is_instance_valid(node):
			continue
		var moving: Vector3 = node.velocity if node is CharacterBody3D else Vector3.ZERO
		var radius: float = fixed_hazard if fixed_hazard > 0.0 else node.get_meta("radius", SHIP_HAZARD_RADIUS)
		if on_collision_course(node.global_position, moving, radius):
			return true
	return false

static func source_position(source: Dictionary) -> Vector3:
	if source.has("at"):
		return source.at
	var sum := Vector3.ZERO
	var count := 0
	for node in source.nodes:
		if is_instance_valid(node):
			sum += node.global_position
			count += 1
	return sum / maxf(count, 1)

func _process(dt: float) -> void:
	if flight == null or flight.ship == null:
		return
	if flight.gravity_version != marks_version:
		marks_version = flight.gravity_version
		rebuild()
	if sources.is_empty():
		rebuild()
	var ship: Vector3 = flight.ship.position
	var metres := pixels_per_metre()
	if metres > 0.0001:
		view_reach = minf(size.x, size.y) * 0.5 / metres
	# Pulse scan on a heartbeat: the ray fan only fires at scan_hz; the
	# ring keeps drawing the last pulse in between.
	scan_timer -= dt
	if scan_timer <= 0.0:
		scan_timer += 1.0 / maxf(scan_hz, 0.1)
		run_scan()
	for source in sources:
		# Distance to the object's surface, not its centre: standing against a
		# big station wall, the sensor is at full strength, exactly as it would
		# be next to a small rock.
		var extent: float = float(source.get("extent", 0.0))
		var distance := maxf(0.0, ship.distance_to(source_position(source)) - extent)
		var goal := closeness(distance)
		var live: bool = enabled and not flight.overview_selected and present(source)
		if not live:
			goal = 0.0
		var blend := 1.0 - exp(-FADE_RESPONSE * dt)
		source.shown = lerpf(source.shown, goal, blend)
	queue_redraw()

# One full radar pulse: cast the ray fan and record distance, screen angle and
# collision-course flag per direction. Every collidable object answers,
# wherever it stands; the pilot's own ship never does.
func run_scan() -> void:
	var ship: Vector3 = flight.ship.position
	var space: PhysicsDirectSpaceState3D = flight.get_world_3d().direct_space_state
	var exclude: Array[RID] = [flight.ship.get_rid()]
	var count := maxi(rays, 8)
	scan_angle.resize(count)
	scan_hit.resize(count)
	scan_danger.resize(count)
	var horizon := maxf(danger_red_seconds, danger_warn_seconds)
	var path: PackedVector3Array = flight.predicted_path(horizon, DANGER_STEP)
	var headings := PackedFloat32Array()
	for index in range(path.size()):
		headings.append(flight.ship.rotation.y + flight.yaw_rate * index * DANGER_STEP)
	if hull_half == Vector2.ZERO:
		hull_half = measure_hull()
	# Farther than this from the ship nothing on the path can be touched.
	var reach := 0.0
	for point in path:
		reach = maxf(reach, (point - ship).length())
	reach += hull_half.length() + danger_margin
	for i in range(count):
		var angle := TAU * i / count
		var direction := Vector3(sin(angle), 0.0, -cos(angle))
		var query := PhysicsRayQueryParameters3D.create(ship, ship + direction * sensor_range, 1, exclude)
		var hit: Dictionary = space.intersect_ray(query)
		# World bearing in the flight plane (0 = -Z, clockwise seen from above).
		scan_angle[i] = angle
		if hit.is_empty():
			scan_hit[i] = INF
			scan_danger[i] = 0.0
			continue
		scan_hit[i] = hit.position.distance_to(ship)
		scan_danger[i] = 0.0
		if scan_hit[i] > reach:
			continue
		var when := contact_time(hit.position, path, headings)
		if when <= danger_red_seconds:
			scan_danger[i] = 2.0
		elif when <= danger_warn_seconds:
			scan_danger[i] = 1.0

# First predicted time (s) at which `point` lies inside the hull box (plus
# margin), INF if never along the path.
func contact_time(point: Vector3, path: PackedVector3Array, headings: PackedFloat32Array) -> float:
	var half := hull_half + Vector2(danger_margin, danger_margin)
	for index in range(path.size()):
		var offset := point - path[index]
		var yaw := headings[index]
		# Into the hull frame (inverse yaw): x = beam, z = length.
		var beam := offset.x * cos(yaw) - offset.z * sin(yaw)
		var length := offset.x * sin(yaw) + offset.z * cos(yaw)
		if absf(beam) <= half.x and absf(length) <= half.y:
			return index * DANGER_STEP
	return INF

# Hull box half size from the ship's collision shapes (fallback: 5 × 15 m).
func measure_hull() -> Vector2:
	var box := AABB()
	var first := true
	for child in flight.ship.get_children():
		if not child is CollisionShape3D or child.shape == null:
			continue
		for corner in DebugOverlay.shape_points(child.shape):
			var at: Vector3 = (child as CollisionShape3D).transform * corner
			if first:
				box = AABB(at, Vector3.ZERO)
				first = false
			else:
				box = box.expand(at)
	if first:
		return Vector2(5.0, 15.0)
	return Vector2(maxf(absf(box.position.x), absf(box.end.x)), maxf(absf(box.position.z), absf(box.end.z)))

func present(source: Dictionary) -> bool:
	if not source.has("nodes"):
		return true
	var node: Node3D = source.nodes[0]
	if not is_instance_valid(node) or not node.is_visible_in_tree():
		return false
	return not source.get("ship", false) or flight.targets().has(node)

# Ring radius in local pixels along its widest axis (view_share of the
# shorter screen side), never inside the gun ring or shield bubble.
func ring_radius(center: Vector2) -> float:
	var scale_x := get_global_transform_with_canvas().get_scale().x
	var radius := minf(size.x, size.y) * view_share
	if not flight.mouse_flight:
		radius = maxf(radius, minf(flight.ring.size.x, flight.ring.size.y) * 0.18 / scale_x + GAP)
	# The shield bubble in screen pixels.
	var camera: Camera3D = flight.camera
	var shield: float = flight.shield_radius(flight.hull)
	var edge := camera.unproject_position(flight.ship.position + camera.global_basis.x * shield)
	radius = maxf(radius, edge.distance_to(camera.unproject_position(flight.ship.position)) / scale_x + GAP)
	# Floor so the ring still reads on very small viewports; below this the
	# view_share parameter is free. The shield-bubble and gun-ring constraints
	# above are the real guards against the ring overlapping the hull.
	return maxf(radius, minf(size.x, size.y) * MIN_SHARE)

# Strength 0..1 of something `distance` metres away: 0 at sensor_range,
# knee_strength at knee_at, 1 from the full-strength distance inward.
func closeness(distance: float) -> float:
	if distance >= sensor_range:
		return 0.0
	var full := view_reach * full_at_view if full_at_view > 0.0 else full_at
	var knee := minf(knee_at, sensor_range)
	full = minf(full, knee)
	if distance <= full:
		return 1.0
	if distance >= knee:
		return knee_strength * (sensor_range - distance) / maxf(sensor_range - knee, 1.0)
	return lerpf(1.0, knee_strength, (distance - full) / maxf(knee - full, 1.0))

# Screen pixels per metre in the flight plane, along the camera's flat right axis.
func pixels_per_metre() -> float:
	var ship: Vector3 = flight.ship.position
	var right: Vector3 = flight.camera.global_basis.x
	right.y = 0.0
	return (to_local_px(ship + right.normalized()) - to_local_px(ship)).length()

# World point → this control's local pixels.
func to_local_px(world: Vector3) -> Vector2:
	var canvas := get_global_transform_with_canvas()
	return (flight.camera.unproject_position(world) - canvas.origin) / canvas.get_scale().x

func _draw() -> void:
	if flight == null or flight.ship == null or not enabled or flight.overview_selected:
		return
	draw_icons()
	var count_rays := scan_hit.size()
	if count_rays == 0:
		return
	var ship: Vector3 = flight.ship.position
	var center := to_local_px(ship)
	# Ring in the flight plane: the camera's flat right axis sets the scale, so
	# the ring keeps `radius` pixels across and the tilt squashes it in depth.
	var metres := pixels_per_metre()
	if metres < 0.0001:
		return
	var radius := ring_metres * metres if ring_metres > 0.0 else ring_radius(center)
	var world_radius := radius / metres
	# Orthographic view: the projection is affine, so two axis images span the
	# whole ellipse. Bearing a (direction sin a, 0, -cos a) sits at
	# center + axis_x * sin a + axis_back * cos a.
	var axis_x := to_local_px(ship + Vector3(world_radius, 0, 0)) - center
	var axis_back := to_local_px(ship + Vector3(0, 0, -world_radius)) - center
	# Fixed hatch slots round the ring. Every hit lights the slots it covers;
	# where hits overlap a slot shows the strongest, so the ring marks occupied
	# directions and never how many masses share them.
	var count := maxi(72, int(TAU * radius / maxf(tick_pitch, 0.5)))
	var step := TAU / count
	# Each ray lights the slots up to halfway to its neighbours, so a solid
	# object reads as one closed arc.
	var reach := int(ceil(0.5 * count / count_rays))
	var level := PackedFloat32Array()
	level.resize(count)
	var close := PackedFloat32Array()
	close.resize(count)
	var danger := PackedFloat32Array()
	danger.resize(count)
	# Nearest hit per slot, for hits inside the ring.
	var nearest := PackedFloat32Array()
	nearest.resize(count)
	nearest.fill(INF)
	for i in range(count_rays):
		var strength := closeness(scan_hit[i])
		if strength <= 0.0:
			continue
		var middle := int(round(scan_angle[i] / step))
		var peak := lerpf(min_brightness, 1.0, strength)
		for k in range(middle - reach, middle + reach + 1):
			var slot := posmod(k, count)
			level[slot] = maxf(level[slot], peak)
			close[slot] = maxf(close[slot], strength)
			danger[slot] = maxf(danger[slot], scan_danger[i])
			nearest[slot] = minf(nearest[slot], scan_hit[i])
	var lines := PackedVector2Array()
	var colors := PackedColorArray()
	var red_lines := PackedVector2Array()
	var red_colors := PackedColorArray()
	var dots := PackedVector2Array()
	var dot_colors := PackedColorArray()
	for slot in range(count):
		var angle := slot * step
		var foot := center + axis_x * sin(angle) + axis_back * cos(angle)
		var out := (foot - center).normalized()
		var value := level[slot]
		if value < 0.02:
			if dot_every > 0 and slot % dot_every == 0:
				dots.append(foot)
				dots.append(foot + out * 1.5)
				dot_colors.append(Color(COLOR, dot_alpha))
			continue
		var length := lerpf(tick_length_far, tick_length_near, close[slot])
		var body_alpha := 1.0
		if nearest[slot] < world_radius:
			# Inside the ring: full-length bar, moved in to where the hit is.
			foot = center + (foot - center) * maxf(nearest[slot] / world_radius, inner_floor)
			length = tick_length_near
			body_alpha = inner_alpha
		var tint := Color(COLOR, TICK_ALPHA * value)
		var target_lines := lines
		var target_colors := colors
		if danger[slot] > 0.0:
			length *= danger_length_scale
			tint = Color(DANGER if danger[slot] >= 2.0 else WARN, TICK_ALPHA)
			target_lines = red_lines
			target_colors = red_colors
		# Hard base, then the body (faded only inside the ring).
		var base := minf(base_length, length) if body_alpha < 1.0 else length
		target_lines.append(foot)
		target_lines.append(foot + out * base)
		target_colors.append(tint)
		if length > base:
			target_lines.append(foot + out * base)
			target_lines.append(foot + out * length)
			target_colors.append(Color(tint, tint.a * body_alpha))
	if not dots.is_empty():
		draw_multiline_colors(dots, dot_colors, 1.5)
	if not lines.is_empty():
		draw_multiline_colors(lines, colors, stroke)
	if not red_lines.is_empty():
		draw_multiline_colors(red_lines, red_colors, danger_stroke)

# Landmarks the ship can fly straight through (gates, beacons, stations,
# wrecks) get a small diamond on the object itself, fading with distance.
func draw_icons() -> void:
	var screen := Rect2(Vector2.ZERO, size)
	for source in sources:
		if not source.get("icon", false):
			continue
		var shown: float = source.shown
		if shown < 0.02:
			continue
		var at := to_local_px(source_position(source))
		if not screen.has_point(at):
			continue
		var r := icon_size
		var diamond := PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0), at + Vector2(0, -r)])
		draw_polyline(diamond, Color(ICON_COLOR, 0.9 * shown), 1.5)
		draw_circle(at, 1.2, Color(ICON_COLOR, 0.9 * shown))
