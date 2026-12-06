extends Control
# Gravity radar: a wide ring round the ship where bundles of short hatch lines
# show on which side a mass lies. The middle of each bundle points at the mass
# as it sits on the screen seen from the ship; the lit stretch widens as it
# closes in and brightens. Overlapping or neighbouring masses merge into one
# stretch (each bar keeps the strongest value), so their number is not
# visible. Red is reserved for a predicted collision course; a safe pass by a
# big rock keeps the normal colour.
# Bearing only; names, ranges and counts stay with the scanner.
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
# Bars: stroke, spacing along the ring, length (pixels), brightness. All bars
# have one shape; closeness shows as a wider, brighter stretch.
const STROKE := 2.0
const TICK_PITCH := 5.5
const TICK_LENGTH := 13.0
const TICK_ALPHA := 0.95
const MIN_BRIGHTNESS := 0.35
# Lit width from first contact to close by (degrees).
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
# Warning: red only for a predicted collision course – closest approach within
# DANGER_TIME seconds and closer than the body's radius + shield + margin.
const DANGER := Color(1.0, 0.33, 0.28)
const DANGER_TIME := 8.0
const DANGER_MARGIN := 25.0
const SHIP_HAZARD_RADIUS := 25.0
const PYLON_HAZARD_RADIUS := 18.0

var flight: Node
var enabled := true
# {nodes:Array[Node3D] or at:Vector3, range, shown, danger, [hazard] radius for fixed}
var sources: Array[Dictionary] = []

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
	sources.append({"nodes": [flight.escort], "range": RANGE_FIGHTER, "shown": 0.0, "danger": 0.0, "ship": true})
	sources.append({"nodes": [flight.enemy], "range": RANGE_FREIGHTER, "shown": 0.0, "danger": 0.0, "ship": true})
	sources.append({"nodes": [flight.relay_run.traffic], "range": RANGE_FREIGHTER, "shown": 0.0, "danger": 0.0})
	add_fixed(flight.relay_run.waystation, RANGE_STATION)
	add_fixed(flight.relay_run.landmark, RANGE_WRECK)
	add_fixed(flight.wreck_field, RANGE_WRECK_FIELD)
	# Ring carriers: the two blocks at each highway ring, each its own mass.
	for pylon in flight.ring_pylons:
		add_fixed(pylon, RANGE_RING_PYLON, PYLON_HAZARD_RADIUS)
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
		sources.append({"nodes": group.nodes, "range": clampf(400.0 + radius * 30.0, 600.0, 2600.0), "shown": 0.0, "danger": 0.0})

# Stations, gates and beacons never warn (docking flies straight at them).
func add_fixed(at: Vector3, range_m: float, hazard := 0.0) -> void:
	sources.append({"at": at, "range": range_m, "shown": 0.0, "danger": 0.0, "hazard": hazard})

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
	for node in source.nodes:
		if not is_instance_valid(node):
			continue
		var moving: Vector3 = node.velocity if node is CharacterBody3D else Vector3.ZERO
		var radius: float = node.get_meta("radius", SHIP_HAZARD_RADIUS)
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
	if sources.is_empty():
		rebuild()
	var ship: Vector3 = flight.ship.position
	for source in sources:
		var distance := ship.distance_to(source_position(source))
		var goal := clampf(1.0 - distance / source.range, 0.0, 1.0)
		var live: bool = enabled and not flight.overview_selected and present(source)
		if not live:
			goal = 0.0
		var blend := 1.0 - exp(-FADE_RESPONSE * dt)
		source.shown = lerpf(source.shown, goal, blend)
		var warn := 1.0 if live and source.shown > 0.004 and threatening(source) else 0.0
		source.danger = lerpf(source.danger, warn, blend)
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
	# Fixed hatch slots round the ring. Every mass lights the slots it covers;
	# where masses overlap a slot just shows the strongest one, so the ring
	# marks occupied directions and never how many masses share them.
	var count := maxi(36, int(TAU * radius / TICK_PITCH))
	var step := TAU / count
	var level := PackedFloat32Array()
	level.resize(count)
	var danger := PackedFloat32Array()
	danger.resize(count)
	for source in sources:
		var shown: float = source.shown
		if shown < 0.004:
			continue
		var bearing: Vector2 = flight.screen_motion(source_position(source) - flight.ship.position)
		if bearing.length_squared() < 1.0:
			continue
		var strength := smoothstep(0.0, 1.0, shown)
		var half := deg_to_rad(lerpf(SPAN_FAR, SPAN_NEAR, strength)) * 0.5
		# Brighter as it closes in; overlaps keep the strongest, never add up.
		var peak := smoothstep(0.0, 0.15, shown) * lerpf(MIN_BRIGHTNESS, 1.0, strength)
		var angle := bearing.angle()
		var reach := int(ceil(half / step))
		var middle := int(round(angle / step))
		for k in range(middle - reach, middle + reach + 1):
			var off := absf(angle_difference(angle, k * step)) / half
			if off > 1.0:
				continue
			var slot := posmod(k, count)
			level[slot] = maxf(level[slot], peak)
			danger[slot] = maxf(danger[slot], source.danger)
	var lines := PackedVector2Array()
	var colors := PackedColorArray()
	for slot in range(count):
		var value := level[slot]
		if value < 0.02:
			continue
		var out := Vector2.from_angle(slot * step)
		var foot := center + out * radius
		var half_length := TICK_LENGTH * 0.5
		lines.append(foot - out * half_length)
		lines.append(foot + out * half_length)
		colors.append(Color(COLOR.lerp(DANGER, danger[slot]), TICK_ALPHA * maxf(value, danger[slot])))
	if not lines.is_empty():
		draw_multiline_colors(lines, colors, STROKE)
