extends Node3D
# Solarhafen → Relaisstation: the three decisions of a first flight.
# Port traffic crosses the departure line, a free line leads past the launch
# ring, a cruiser wreck sits halfway off the direct line, and an approach
# beacon marks the end of the run in front of the relay.
#
# The furniture comes from the level data: the freighter from a TrafficDef,
# the wreck and the way station from LandmarkDefs, built by builders/. The
# free line and the approach trigger stay in code; their tuning stays here.

const Catalog := preload("res://ship_catalog.gd")
const LandmarkDef := preload("res://levels/landmark_def.gd")
const WreckBuilder := preload("res://builders/wreck_builder.gd")
const StationBuilder := preload("res://builders/station_builder.gd")

# The free line leaves the launch marks at the dock mouth and passes the
# launch ring on its west side.
const FREE_LINE := [Vector3(-25, 0, -45), Vector3(-170, 0, -175), Vector3(-170, 0, -470)]

# Approach trigger: close enough and slow enough counts as arrived.
const APPROACH_RADIUS := 30.0
const APPROACH_SPEED := 40.0

class SignalEmitter:
	var center: Vector3
	var reach: float
	var period: float
	var rings: Array[MeshInstance3D] = []
	var materials: Array[StandardMaterial3D] = []

	func radius(index: int, clock: float) -> float:
		return fposmod(clock / period + float(index) / rings.size(), 1.0) * reach

var flight
# Departure-lane frame (port -> relay): offsets authored with x east of the
# lane and -z ahead of it are placed by frame_offset, so the free line keeps
# its shape on a rotated lane.
var departure_axis := Vector3(0, 0, -1)
var departure_right := Vector3(1, 0, 0)
var traffic := CharacterBody3D.new()
var traffic_def
var traffic_speed := 0.0
var traffic_hull: Dictionary
var traffic_heading := Vector3.ZERO
var traffic_origin := Vector3.ZERO
var crossing := Vector3.ZERO
var landmark := Vector3.ZERO
var landmark_sensor_range := 0.0
var landmark_visit_range := 0.0
var approach_point := Vector3.ZERO
var waystation := Vector3.ZERO
var waystation_sensor_range := 0.0
var waystation_visit_range := 0.0
var waystation_along := 0.0
var wreck_name := ""
var waystation_name := ""
var emitters: Array[SignalEmitter] = []
var blinkers: Array[StandardMaterial3D] = []
var clock := 0.0

func frame_offset(offset: Vector3) -> Vector3:
	return departure_right * offset.x - departure_axis * offset.z

func free_line_point(index: int) -> Vector3:
	return flight.port_position() + frame_offset(FREE_LINE[index])

func build(scene) -> void:
	flight = scene
	departure_axis = flight.lane_axis(flight.departure_leg(flight.level.stops[flight.port_index].id))
	departure_right = departure_axis.cross(Vector3.UP)
	build_traffic()
	build_free_line()
	build_wreck()
	resolve_approach_point()
	build_relay_approach()
	build_waystation()
	emitters.append(add_emitter(landmark, 1100.0, 4.0, Color("#ffb45c")))
	emitters.append(add_emitter(flight.relay_position(), 2300.0, 6.0, Color("#6fe3ef")))

func reset() -> void:
	clock = 0.0
	if traffic_def != null:
		place_traffic(crossing - traffic_heading * traffic_speed * traffic_def.lead_seconds)

func tick(dt: float) -> void:
	clock += dt
	if traffic_def != null:
		move_traffic(dt)
	for emitter in emitters:
		for index in range(emitter.rings.size()):
			var radius := emitter.radius(index, clock)
			var fade := 1.0 - radius / emitter.reach
			emitter.rings[index].scale = Vector3(radius, 1.0, radius)
			emitter.materials[index].albedo_color.a = 0.55 * fade * smoothstep(0.0, 60.0, radius)
	var blink := 1.0 if fmod(clock, 1.2) < 0.35 else 0.15
	for lamp in blinkers:
		lamp.albedo_color.a = blink

func approach_reached(position: Vector3, speed: float) -> bool:
	return position.distance_to(approach_point) <= APPROACH_RADIUS and speed <= APPROACH_SPEED

func waystation_on_sensor(position: Vector3) -> bool:
	return position.distance_to(waystation) <= waystation_sensor_range

func landmark_on_sensor(position: Vector3) -> bool:
	return position.distance_to(landmark) <= landmark_sensor_range

# --- Level furniture -------------------------------------------------------------

# The harbour freighter runs on rails from its TrafficDef: it clears the
# outer pier, crosses the departure line and leaves without touching the
# ring corridor; the lead places it mid-run at a reset.
func build_traffic() -> void:
	if flight.level.traffic.is_empty():
		return
	traffic_def = flight.level.traffic[0]
	traffic_speed = traffic_def.speed
	var anchor: Vector3 = flight.stop(traffic_def.anchor)
	crossing = anchor + traffic_def.crossing
	traffic_origin = anchor + traffic_def.from_pos
	traffic_heading = traffic_origin.direction_to(crossing)
	traffic_hull = Catalog.build(traffic_def.hull, false, true)
	flight.add_child(traffic)
	traffic.name = "Hafenverkehr"
	traffic.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	traffic.axis_lock_linear_y = true
	flight.build_ship_visual(traffic, traffic_hull, false)
	flight.impacts.add_ship(traffic, traffic_hull)
	var half := float(traffic_hull.length) * 0.5
	var beam := float(traffic_hull.beam)
	# Running lights: white at the bow, a long orange drive glow at the stern,
	# so the direction of travel reads at a glance from above.
	lamp(traffic, Vector3(0, 6, -half + 4), Vector3(5, 2, 5), Color.WHITE)
	lamp(traffic, Vector3(0, 3, half + 6), Vector3(beam * 0.45, 1.5, 12), Color("#ff9f4a"))
	lamp(traffic, Vector3(0, 2, half + 22), Vector3(beam * 0.25, 1.0, 18), Color("#ff9f4a60"))
	for side in [-1, 1]:
		lamp(traffic, Vector3(side * beam * 0.48, 5, -half * 0.3), Vector3(2, 1.5, 4),
			Color("#ff5a52") if side < 0 else Color("#5aff8c"))
	flight.sight_ranges.register(traffic, flight.sight_ranges.FREIGHTER)

func place_traffic(position: Vector3) -> void:
	traffic.position = position
	traffic.rotation = Vector3(0, atan2(-traffic_heading.x, -traffic_heading.z), 0)
	flight.impacts.clear_motion(traffic)

func move_traffic(dt: float) -> void:
	traffic.velocity = traffic_heading * traffic_speed
	flight.impacts.move(traffic, dt)
	# The freighter runs on rails: a bump moves the frigate, not the lane.
	var along := (traffic.position - traffic_origin).dot(traffic_heading)
	traffic.position = traffic_origin + traffic_heading * along
	traffic.rotation = Vector3(0, atan2(-traffic_heading.x, -traffic_heading.z), 0)
	flight.impacts.bodies[traffic].spin = 0.0
	if traffic.position.x < flight.stop(traffic_def.anchor).x + traffic_def.end_x:
		place_traffic(traffic_origin)

# Signed distance of a point to the freighter lane (positive on the port side).
func traffic_lane_side(position: Vector3) -> float:
	return (position - traffic_origin).dot(traffic_heading.cross(Vector3.UP))

# --- Launch area ----------------------------------------------------------------

func build_free_line() -> void:
	var start: Vector3 = flight.port_position()
	for leg in range(FREE_LINE.size() - 1):
		var from: Vector3 = start + frame_offset(FREE_LINE[leg])
		var to: Vector3 = start + frame_offset(FREE_LINE[leg + 1])
		var steps := int(from.distance_to(to) / 26.0)
		var heading := from.direction_to(to)
		for step in range(steps + 1):
			if leg > 0 and step == 0:
				continue
			var mark := lamp(flight, from.lerp(to, float(step) / steps) + Vector3.DOWN * 2.0,
				Vector3(9, 0.7, 2.2), Color("#ffc46b"))
			mark.rotation.y = atan2(-heading.x, -heading.z) + PI / 4.0
			var twin := lamp(flight, mark.position, Vector3(9, 0.7, 2.2), Color("#ffc46b"))
			twin.rotation.y = atan2(-heading.x, -heading.z) - PI / 4.0
	# A pair of amber posts frames the free lane where it passes the ring.
	for side in [-1, 1]:
		var post: Vector3 = start + frame_offset(Vector3(-170 + side * 32, 0, -192)) + Vector3.DOWN * 4.0
		flight.block(flight, post, Vector3(8, 7, 14), Color("#5a4a37"))
		lamp(flight, post + Vector3.UP * 4.5, Vector3(9, 3, 15), Color("#ffc46b"))

# --- Halfway landmark ----------------------------------------------------------

func build_wreck() -> void:
	for def in flight.level.landmarks:
		if def.kind != LandmarkDef.Kind.WRECK:
			continue
		var result := WreckBuilder.build(flight, def)
		landmark = result.node.position
		landmark_sensor_range = def.sensor_range
		landmark_visit_range = def.visit_range
		wreck_name = def.id
		blinkers.append_array(result.blinkers)

# The approach point comes from the level's beacon; without one the run ends
# at the relay itself.
func resolve_approach_point() -> void:
	approach_point = flight.relay_position()
	for def in flight.level.landmarks:
		if def.kind == LandmarkDef.Kind.BEACON:
			approach_point = flight.landmark_position(def)

func build_relay_approach() -> void:
	blinkers.append_array(StationBuilder.build_relay_approach(flight, flight.relay_position(), approach_point))

# --- Way station ---------------------------------------------------------------

func build_waystation() -> void:
	for def in flight.level.landmarks:
		if def.kind != LandmarkDef.Kind.WAYSTATION:
			continue
		var result := StationBuilder.build_waystation(flight, def)
		if result.is_empty():
			continue
		waystation = result.node.position
		waystation_sensor_range = def.sensor_range
		waystation_visit_range = def.visit_range
		waystation_along = def.along
		waystation_name = def.id
		blinkers.append_array(result.blinkers)
		emitters.append(add_emitter(waystation, 1800.0, 5.0, Color("#ffc677")))

# --- Helpers ---------------------------------------------------------------------

func lamp(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var light: MeshInstance3D = flight.block(parent, at, size, color)
	var material := light.material_override as StandardMaterial3D
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return light

func add_emitter(center: Vector3, reach: float, period: float, color: Color) -> SignalEmitter:
	# Expanding signal rings sweep through the flight view long before the
	# source itself comes into sight; their curvature points at it.
	var emitter := SignalEmitter.new()
	emitter.center = center
	emitter.reach = reach
	emitter.period = period
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.985
	mesh.outer_radius = 1.0
	mesh.rings = 160
	mesh.ring_segments = 3
	for index in range(2):
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_color = color
		material.no_depth_test = true
		var ring := MeshInstance3D.new()
		ring.mesh = mesh
		ring.material_override = material
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.position = center + Vector3.DOWN * 6.0
		flight.add_child(ring)
		emitter.rings.append(ring)
		emitter.materials.append(material)
	return emitter