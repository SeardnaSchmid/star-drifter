extends Control
# Gravity radar: a wide ring round the ship where bundles of short hatch lines
# show on which side a mass lies. The middle of each bundle points at the mass
# as it sits on the screen seen from the ship; the bundle gets wider, its lines
# longer and brighter as it closes in.
# Bearing and relative strength only; names and ranges stay with the scanner.
#
# Sources: every mass in the sector – stations, gates, beacons, wrecks, ships
# and rocks (rocks within CLUSTER_RADIUS merge into one steady signal by their
# combined mass), and the two carriers of each highway ring (the plasma ring
# itself has no mass). The sky planet never shows.

# Wide ring round the ship: share of the shorter screen side, floor in pixels,
# and the gap kept outside the shield or gun ring.
const VIEW_SHARE := 0.30
const MIN_RADIUS := 120.0
const GAP := 12.0
# Hatch lines: stroke, spacing along the ring, length far / near (pixels).
const STROKE := 2.0
const TICK_PITCH := 5.5
const TICK_SHORT := 7.0
const TICK_LONG := 18.0
# Bundle width from first contact to close by (degrees).
const SPAN_FAR := 3.0
const SPAN_NEAR := 16.0
const COLOR := Color(0.86, 0.93, 1.0)
const FADE_RESPONSE := 4.0
# Signature classes: distance at which a source first shows (metres).
const RANGE_PORT := 5000.0
const RANGE_STATION := 4000.0
const RANGE_WRECK := 3000.0
const RANGE_WRECK_FIELD := 2500.0
const RANGE_GATE := 3000.0
const RANGE_BEACON := 1200.0
const RANGE_FREIGHTER := 1500.0
const RANGE_FIGHTER := 900.0
const RANGE_RING_PYLON := 700.0
const CLUSTER_RADIUS := 450.0

var flight: Node
var enabled := true
var sources: Array[Dictionary] = []  # {nodes:Array[Node3D] or at:Vector3, range, shown}

func setup(owner_flight: Node) -> void:
	flight = owner_flight
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func rebuild() -> void:
	sources.clear()
	for stop in range(flight.STOPS.size()):
		var range_m := RANGE_STATION
		if stop <= 1:
			range_m = RANGE_PORT
		elif String(flight.STOPS[stop]).contains("tor") or stop == flight.TEST_HUB:
			range_m = RANGE_GATE
		add_fixed(flight.stop_position(stop), range_m)
	add_fixed(flight.stop_position(flight.TEST_HUB) + flight.TEST_BUOY_OFFSET, RANGE_BEACON)
	add_fixed(flight.relay_run.approach_point, RANGE_BEACON)
	# Ships move and can be destroyed: tracked live, silent while gone.
	sources.append({"nodes": [flight.escort], "range": RANGE_FIGHTER, "shown": 0.0, "ship": true})
	sources.append({"nodes": [flight.enemy], "range": RANGE_FREIGHTER, "shown": 0.0, "ship": true})
	sources.append({"nodes": [flight.relay_run.traffic], "range": RANGE_FREIGHTER, "shown": 0.0})
	add_fixed(flight.relay_run.waystation, RANGE_STATION)
	add_fixed(flight.relay_run.landmark, RANGE_WRECK)
	add_fixed(flight.wreck_field, RANGE_WRECK_FIELD)
	# Ring carriers: the two blocks at each highway ring, each its own mass.
	for pylon in flight.ring_pylons:
		add_fixed(pylon, RANGE_RING_PYLON)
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
		# Equivalent radius of the group: a 50 m rock shows from ~1.9 km.
		var radius := pow(group.mass, 1.0 / 3.0)
		sources.append({"nodes": group.nodes, "range": clampf(400.0 + radius * 30.0, 600.0, 2600.0), "shown": 0.0})

func add_fixed(at: Vector3, range_m: float) -> void:
	sources.append({"at": at, "range": range_m, "shown": 0.0})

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
	if sources.is_empty():
		rebuild()
	var ship: Vector3 = flight.ship.position
	for source in sources:
		var distance := ship.distance_to(source_position(source))
		var goal := clampf(1.0 - distance / source.range, 0.0, 1.0)
		if not enabled or flight.overview_selected or not present(source):
			goal = 0.0
		source.shown = lerpf(source.shown, goal, 1.0 - exp(-FADE_RESPONSE * dt))
	queue_redraw()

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
	var radius := minf(size.x, size.y) * VIEW_SHARE
	if not flight.mouse_flight:
		radius = maxf(radius, minf(flight.ring.size.x, flight.ring.size.y) * 0.18 / scale_x + GAP)
	# The shield bubble in screen pixels.
	var camera: Camera3D = flight.camera
	var shield: float = flight.shield_radius(flight.hull)
	var edge := camera.unproject_position(flight.ship.position + camera.global_basis.x * shield)
	radius = maxf(radius, edge.distance_to(camera.unproject_position(flight.ship.position)) / scale_x + GAP)
	return maxf(radius, MIN_RADIUS)

func _draw() -> void:
	if flight == null or flight.ship == null:
		return
	var camera: Camera3D = flight.camera
	var scale_x := get_global_transform_with_canvas().get_scale().x
	var center := (camera.unproject_position(flight.ship.position) - get_global_transform_with_canvas().origin) / scale_x
	var radius := ring_radius(center)
	for source in sources:
		var shown: float = source.shown
		if shown < 0.004:
			continue
		var bearing: Vector2 = flight.screen_motion(source_position(source) - flight.ship.position)
		if bearing.length_squared() < 1.0:
			continue
		var strength := smoothstep(0.0, 1.0, shown)
		var span := deg_to_rad(lerpf(SPAN_FAR, SPAN_NEAR, strength))
		var alpha := smoothstep(0.0, 0.15, shown) * lerpf(0.35, 0.95, strength)
		draw_ticks(center, radius, bearing.angle(), span, lerpf(TICK_SHORT, TICK_LONG, strength), alpha)

# Bundle of parallel hatch lines across the ring, centred on the bearing;
# lines near the ends are shorter and fainter.
func draw_ticks(center: Vector2, radius: float, angle: float, span: float, length: float, alpha: float) -> void:
	var count := maxi(2, int(span * radius / TICK_PITCH))
	var middle := Vector2.from_angle(angle)
	var across := middle.orthogonal()
	var lines := PackedVector2Array()
	var colors := PackedColorArray()
	for i in range(count):
		var t := (float(i) / (count - 1)) * 2.0 - 1.0  # -1..1 along the bundle
		var foot := center + Vector2.from_angle(angle + t * span * 0.5) * radius
		var taper := 1.0 - 0.55 * smoothstep(0.55, 1.0, absf(t))
		# All lines run parallel to the bundle's middle (hatched look).
		var half := middle * length * taper * 0.5
		lines.append(foot - half)
		lines.append(foot + half)
		var color := Color(COLOR, alpha * taper)
		colors.append(color)
	draw_multiline_colors(lines, colors, STROKE)
