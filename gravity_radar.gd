extends Control
# Gravity radar: a pulse-laser proximity sensor drawn as a ring round the
# ship. On a pulse heartbeat (default ~30 Hz, tunable as "Radar-Puls" in the
# F1 menu), SCAN_DIRECTIONS rays fan out from the hull in the flight plane
# (real physics casts); wherever a ray hits anything the ship could touch, a
# bar lights at that bearing, and the closer the hit the longer and brighter
# it is. Because every ray that touches an object lights its slot, a big
# object shows as the arc it actually occupies – a wall ahead fills just the
# facing it presents, never a bar at its centre. Detection dies out at
# SENSOR_RANGE (the minimap's second ring); the long-range scanner panel owns
# the far picture. Red marks the sector your current course actually runs
# into within DANGER_TIME. Soft landmarks the ship can fly straight through
# (gates, beacons, wrecks) add faint ticks where no pulse hit anything.
# Bearing only; names, ranges and counts stay with the scanner.
#
# Sources only feed those faint landmark ticks: named landmarks (stations,
# gates, ships, rocks, wrecks) register themselves, and a universal sweep
# turns EVERY remaining physics body in the world into a source, so whatever a
# scene adds shows up without registration work. The pilot's own ship is
# exempt from both the sweep and the rays. The sky planet never shows.

# Wide ring round the ship: share of the shorter screen side, floor as a
# share, and the gap kept outside the shield or gun ring. view_share is
# tunable in flight via the F1 menu ("Radar-Ring", percent of the shorter
# screen side); it defaults to 0.27 and can go down to MIN_SHARE.
var view_share := 0.27
const MIN_SHARE := 0.15
const GAP := 12.0
# Bars: stroke, spacing along the ring, length (pixels), brightness. Closeness
# sweeps every bar continuously from the FAR shape at the sensor's edge to the
# NEAR shape right beside the hull.
const STROKE := 2.0
const TICK_PITCH := 5.5
const TICK_LENGTH_FAR := 7.0
const TICK_LENGTH_NEAR := 24.0
const TICK_ALPHA := 0.95
const MIN_BRIGHTNESS := 0.25
# Lit width from the sensor edge to close by (degrees).
const SPAN_FAR := 3.0
const SPAN_NEAR := 16.0
const COLOR := Color(0.86, 0.93, 1.0)
const FADE_RESPONSE := 4.0
# Detection cap in metres, aligned with the minimap's second ring (0.66 of its
# 1.5 km scale). Everything fades out past this; no mass shows beyond it.
const SENSOR_RANGE := 1000.0
# Pulse scan: SCAN_DIRECTIONS rays fan out from the hull every frame. Each ray
# is a real physics cast against whatever the ship could touch, so a hit's
# distance is already surface distance – a wall lights every ray that touches
# it, and nothing needs to be registered or sized by hand.
const SCAN_DIRECTIONS := 128
const SCAN_REACH := 2  # ring slots lit per ray (angular readability)
# Pulse heartbeat in Hz: the ring redraws every frame, but the ray scan ticks
# at this rate. 30 Hz default; tunable in flight via the F1 menu
# ("Radar-Puls"). At 30 Hz a target moving at 100 m/s shifts < 3.5 m between
# pulses – invisible at radar scale, and the cast cost drops to half.
var scan_interval := 1.0 / 30.0
# Rocks within this distance merge into one source. It used to be large (450 m)
# to keep far fields readable; with the near-sensor cap, rocks only matter when
# you are among them, so each rock now keeps its own identity (only very close
# neighbours still fuse). A source's bearing is its group average.
const CLUSTER_RADIUS := 40.0
# Warning: red only for a predicted collision course – closest approach within
# DANGER_TIME seconds and closer than the body's radius + shield + margin.
const DANGER := Color(1.0, 0.33, 0.28)
const DANGER_TIME := 8.0
const DANGER_MARGIN := 25.0
const SHIP_HAZARD_RADIUS := 25.0

var flight: Node
var enabled := true
# {nodes:Array[Node3D] or at:Vector3, range, shown, danger, [hazard] radius for fixed}
var sources: Array[Dictionary] = []
# flight.gravity_version changes whenever an entity registers a mark.
var marks_version := 0
# Per-direction results of the pulse scan: screen angle, hit distance (INF =
# open space) and a collision-course flag. Filled every _process, read by _draw.
var scan_angle := PackedFloat32Array()
var scan_hit := PackedFloat32Array()
var scan_danger := PackedFloat32Array()
var scan_timer := 0.0

func setup(owner_flight: Node) -> void:
	flight = owner_flight
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func rebuild() -> void:
	sources.clear()
	for stop in range(flight.STOPS.size()):
		add_fixed(flight.stop_position(stop), SENSOR_RANGE)
	add_fixed(flight.test_buoy_position(), SENSOR_RANGE)
	add_fixed(flight.relay_run.approach_point, SENSOR_RANGE)
	# Ships move and can be destroyed: tracked live, silent while gone.
	sources.append({"nodes": [flight.escort], "range": SENSOR_RANGE, "shown": 0.0, "danger": 0.0, "ship": true})
	sources.append({"nodes": [flight.enemy], "range": SENSOR_RANGE, "shown": 0.0, "danger": 0.0, "ship": true})
	sources.append({"nodes": [flight.relay_run.traffic], "range": SENSOR_RANGE, "shown": 0.0, "danger": 0.0})
	add_fixed(flight.relay_run.waystation, SENSOR_RANGE)
	add_fixed(flight.relay_run.landmark, SENSOR_RANGE)
	add_fixed(flight.wreck_field, SENSOR_RANGE)
	# Registered marks: each highway gate of either carriageway, and anything
	# placed in the world later that carries its own gravity. Same flat range.
	for mark in flight.gravity_marks:
		sources.append({"nodes": [mark.node], "range": SENSOR_RANGE, "shown": 0.0, "danger": 0.0, "hazard": mark.hazard})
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
		sources.append({"nodes": group.nodes, "range": SENSOR_RANGE, "shown": 0.0, "danger": 0.0})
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
			sources.append({"nodes": [body], "range": SENSOR_RANGE, "shown": 0.0, "danger": 0.0, "hazard": 0.0, "extent": extent})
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
	sources.append({"at": at, "range": range_m, "shown": 0.0, "danger": 0.0, "hazard": hazard})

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
	# Pulse scan on a heartbeat: the ray fan only fires at SCAN_INTERVAL; the
	# ring keeps drawing the last pulse in between.
	scan_timer -= dt
	if scan_timer <= 0.0:
		scan_timer += scan_interval
		run_scan()
	for source in sources:
		# Distance to the object's surface, not its centre: standing against a
		# big station wall, the sensor is at full strength, exactly as it would
		# be next to a small rock.
		var extent: float = float(source.get("extent", 0.0))
		var distance := maxf(0.0, ship.distance_to(source_position(source)) - extent)
		var goal := clampf(1.0 - distance / source.range, 0.0, 1.0)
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
	var speed: float = flight.velocity.length()
	var heading: Vector3 = flight.velocity / maxf(speed, 0.01) if speed > 0.01 else Vector3.ZERO
	var space: PhysicsDirectSpaceState3D = flight.get_world_3d().direct_space_state
	var exclude: Array[RID] = [flight.ship.get_rid()]
	scan_angle.resize(SCAN_DIRECTIONS)
	scan_hit.resize(SCAN_DIRECTIONS)
	scan_danger.resize(SCAN_DIRECTIONS)
	for i in range(SCAN_DIRECTIONS):
		var angle := TAU * i / SCAN_DIRECTIONS
		var direction := Vector3(sin(angle), 0.0, -cos(angle))
		var query := PhysicsRayQueryParameters3D.create(ship, ship + direction * SENSOR_RANGE, 1, exclude)
		var hit: Dictionary = space.intersect_ray(query)
		scan_angle[i] = flight.screen_motion(direction).angle()
		if hit.is_empty():
			scan_hit[i] = INF
			scan_danger[i] = 0.0
			continue
		scan_hit[i] = hit.position.distance_to(ship)
		# Red only where the current course actually runs into something.
		scan_danger[i] = 1.0 if scan_hit[i] < speed * DANGER_TIME and heading.dot(direction) > 0.7 else 0.0

func present(source: Dictionary) -> bool:
	if not source.has("nodes"):
		return true
	var node: Node3D = source.nodes[0]
	if not is_instance_valid(node) or not node.is_visible_in_tree():
		return false
	return not source.get("ship", false) or flight.targets().has(node)

# Ring radius in local pixels: a wide circle round the ship (VIEW_SHARE of the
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

func _draw() -> void:
	if flight == null or flight.ship == null:
		return
	if scan_angle.size() < SCAN_DIRECTIONS:
		return
	var camera: Camera3D = flight.camera
	var scale_x := get_global_transform_with_canvas().get_scale().x
	var center := (camera.unproject_position(flight.ship.position) - get_global_transform_with_canvas().origin) / scale_x
	var radius := ring_radius(center)
	# Fixed hatch slots round the ring. Every mass lights the slots it covers;
	# where masses overlap a slot just shows the strongest one, so the ring
	# marks occupied directions and never how many masses share them.
	var count := maxi(36, int(TAU * radius / TICK_PITCH))
	var step := TAU / count
	var level := PackedFloat32Array()
	level.resize(count)
	var close := PackedFloat32Array()
	close.resize(count)
	var danger := PackedFloat32Array()
	danger.resize(count)
	# Pulse scan: every ray that hit something lights the slots at its bearing,
	# stronger the closer the hit. A large object is lit by every ray touching
	# it, so its whole facing shows on the ring – a wall ahead fills the arc it
	# actually occupies, not a bar at its centre.
	for i in range(SCAN_DIRECTIONS):
		var hit_distance: float = scan_hit[i]
		if hit_distance >= SENSOR_RANGE:
			continue
		var strength := 1.0 - hit_distance / SENSOR_RANGE
		var middle := int(round(scan_angle[i] / step))
		var peak := lerpf(MIN_BRIGHTNESS, 1.0, strength)
		for k in range(middle - SCAN_REACH, middle + SCAN_REACH + 1):
			var slot := posmod(k, count)
			level[slot] = maxf(level[slot], peak)
			close[slot] = maxf(close[slot], strength)
			danger[slot] = maxf(danger[slot], scan_danger[i])
	# Landmark hints: gates, beacons and wrecks the ship can fly straight
	# through never answer a ray, so they stay as faint ticks at their bearing –
	# and only where no pulse hit, so real obstacles always win the slot.
	for source in sources:
		var shown: float = source.shown
		if shown < 0.004:
			continue
		var bearing: Vector2 = flight.screen_motion(source_position(source) - flight.ship.position)
		if bearing.length_squared() < 1.0:
			continue
		var middle := int(round(bearing.angle() / step))
		for k in range(middle - 1, middle + 2):
			var slot := posmod(k, count)
			if level[slot] <= 0.0:
				level[slot] = MIN_BRIGHTNESS * 0.6
				close[slot] = maxf(close[slot], 0.10)
	var lines := PackedVector2Array()
	var colors := PackedColorArray()
	for slot in range(count):
		var value := level[slot]
		if value < 0.02:
			continue
		var out := Vector2.from_angle(slot * step)
		var foot := center + out * radius
		var tick_length := lerpf(TICK_LENGTH_FAR, TICK_LENGTH_NEAR, close[slot])
		var half_length := tick_length * 0.5
		lines.append(foot - out * half_length)
		lines.append(foot + out * half_length)
		colors.append(Color(COLOR.lerp(DANGER, danger[slot]), TICK_ALPHA * maxf(value, danger[slot])))
	if not lines.is_empty():
		draw_multiline_colors(lines, colors, STROKE)
