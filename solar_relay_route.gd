extends Node3D
# Solarhafen → Relaisstation: the three decisions of a first flight.
# Port traffic crosses the departure line, a free line leads past the launch
# ring, a cruiser wreck sits halfway off the direct line, and an approach
# beacon marks the end of the run in front of the relay.

const Catalog := preload("res://ship_catalog.gd")

const TRAFFIC_HULL := "medium_freighter"
const TRAFFIC_SPEED := 25.0
# Offsets from the Solarhafen berth. The freighter clears the outer pier,
# crosses the departure line 115 m out (77 m short of the launch ring) and
# leaves to the west without touching the ring corridor.
const TRAFFIC_FROM := Vector3(600, 0, -290)
const TRAFFIC_CROSSING := Vector3(0, 0, -115)
const TRAFFIC_END_X := -760.0
# After a reset the freighter is this far (in seconds) from the departure line:
# it enters the flight view while the pilot is still docked.
const TRAFFIC_LEAD_SECONDS := 13.2

# The free line leaves the launch marks at the dock mouth and passes the
# launch ring on its west side.
const FREE_LINE := [Vector3(-25, 0, -45), Vector3(-170, 0, -175), Vector3(-170, 0, -470)]

# Halfway landmark, 700 m to the side of the direct connection.
const LANDMARK_OFFSET := Vector3(700, 0, -1700)
const LANDMARK_SENSOR_RANGE := 1500.0
const LANDMARK_VISIT_RANGE := 220.0

# Approach point 150 m in front of the relay centre, 240 m past the last ring.
const APPROACH_OFFSET := Vector3(0, 0, 150)
# Way station beside the long highway: 6 km past the entry ring, 850 m to the
# east, so it shows up ahead right, slides past and stays behind.
const WAYSTATION_NAME := "Wegstation Mira"
const WAYSTATION_ALONG := 6000.0
const WAYSTATION_SIDE := 850.0
const WAYSTATION_SENSOR_RANGE := 3500.0
const WAYSTATION_VISIT_RANGE := 350.0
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
var traffic := CharacterBody3D.new()
var traffic_hull: Dictionary
var traffic_heading := Vector3.ZERO
var traffic_origin := Vector3.ZERO
var crossing := Vector3.ZERO
var landmark := Vector3.ZERO
var approach_point := Vector3.ZERO
var waystation := Vector3.ZERO
var emitters: Array[SignalEmitter] = []
var blinkers: Array[StandardMaterial3D] = []
var clock := 0.0

func build(scene) -> void:
	flight = scene
	var start: Vector3 = flight.START
	crossing = start + TRAFFIC_CROSSING
	traffic_origin = start + TRAFFIC_FROM
	traffic_heading = traffic_origin.direction_to(crossing)
	landmark = start + LANDMARK_OFFSET
	approach_point = flight.stop_position(1) + APPROACH_OFFSET
	build_traffic()
	build_free_line()
	build_ring_arrows()
	build_landmark()
	build_relay_approach()
	var entry: Vector3 = flight.lane_entry(0)
	var lane: Vector3 = entry.direction_to(flight.lane_entry(1))
	waystation = entry + lane * WAYSTATION_ALONG + lane.cross(Vector3.UP) * WAYSTATION_SIDE
	build_waystation()
	emitters.append(add_emitter(landmark, 1100.0, 4.0, Color("#ffb45c")))
	emitters.append(add_emitter(flight.stop_position(1), 2300.0, 6.0, Color("#6fe3ef")))

func reset() -> void:
	clock = 0.0
	place_traffic(crossing - traffic_heading * TRAFFIC_SPEED * TRAFFIC_LEAD_SECONDS)

func tick(dt: float) -> void:
	clock += dt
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
	return position.distance_to(waystation) <= WAYSTATION_SENSOR_RANGE

func landmark_on_sensor(position: Vector3) -> bool:
	return position.distance_to(landmark) <= LANDMARK_SENSOR_RANGE

# --- Port traffic -------------------------------------------------------------

func build_traffic() -> void:
	traffic_hull = Catalog.build(TRAFFIC_HULL, false, true)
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
	traffic.velocity = traffic_heading * TRAFFIC_SPEED
	flight.impacts.move(traffic, dt)
	# The freighter runs on rails: a bump moves the frigate, not the lane.
	var along := (traffic.position - traffic_origin).dot(traffic_heading)
	traffic.position = traffic_origin + traffic_heading * along
	traffic.rotation = Vector3(0, atan2(-traffic_heading.x, -traffic_heading.z), 0)
	flight.impacts.bodies[traffic].spin = 0.0
	if traffic.position.x < flight.START.x + TRAFFIC_END_X:
		place_traffic(traffic_origin)

# Signed distance of a point to the freighter lane (positive on the port side).
func traffic_lane_side(position: Vector3) -> float:
	return (position - traffic_origin).dot(traffic_heading.cross(Vector3.UP))

# --- Launch area ----------------------------------------------------------------

func build_free_line() -> void:
	var start: Vector3 = flight.START
	for leg in range(FREE_LINE.size() - 1):
		var from: Vector3 = start + FREE_LINE[leg]
		var to: Vector3 = start + FREE_LINE[leg + 1]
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
		var post: Vector3 = start + Vector3(-170 + side * 32, -4, -192)
		flight.block(flight, post, Vector3(8, 7, 14), Color("#5a4a37"))
		lamp(flight, post + Vector3.UP * 4.5, Vector3(9, 3, 15), Color("#ffc46b"))

func build_ring_arrows() -> void:
	# Chevrons through the launch ring show which way the highway carries you.
	var ring: Vector3 = flight.lane_entry(0)
	for index in range(4):
		var tip := ring + Vector3(0, -3, -24.0 - 30.0 * index)
		for side in [-1, 1]:
			var arm := lamp(flight, tip + Vector3(side * 13.0, 0, 9.0), Vector3(30, 0.8, 4), Color("#58f2d6"))
			arm.rotation.y = side * 0.62

# --- Halfway landmark ----------------------------------------------------------

func build_landmark() -> void:
	var wreck := Node3D.new()
	flight.add_child(wreck)
	wreck.position = landmark
	wreck.rotation.y = 0.55
	var rust := Color("#8b5b41")
	var dark := Color("#3d3330")
	# A broken cruiser: long forward half, a stern section knocked askew, a
	# standing mast. The gap between the halves is the readable silhouette.
	var bow: MeshInstance3D = flight.block(wreck, Vector3(0, 0, -62), Vector3(34, 16, 120), rust)
	bow.create_trimesh_collision()
	flight.block(wreck, Vector3(0, 9, -78), Vector3(18, 8, 46), dark)
	var stern: MeshInstance3D = flight.block(wreck, Vector3(26, -2, 62), Vector3(40, 18, 78), rust)
	stern.rotation.y = 0.6
	stern.create_trimesh_collision()
	flight.block(wreck, Vector3(48, 5, 92), Vector3(30, 10, 22), dark).rotation.y = 0.6
	flight.block(wreck, Vector3(-4, 20, -20), Vector3(5, 40, 5), dark)
	flight.block(wreck, Vector3(-4, 38, -20), Vector3(36, 3, 3), dark)
	lamp(wreck, Vector3(-4, 42, -20), Vector3(9, 4, 9), Color("#ffb45c"))
	blinkers.append(lamp(wreck, Vector3(0, 10, -122), Vector3(12, 3, 6), Color("#ffb45c")).material_override)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1700
	for index in range(14):
		var drift := Vector3(rng.randf_range(-130, 130), rng.randf_range(-3, 3), rng.randf_range(-150, 160))
		var size := rng.randf_range(4, 13)
		var piece: MeshInstance3D = flight.block(wreck, drift, Vector3(size, size * 0.4, size * 1.7), rust.darkened(rng.randf_range(0.0, 0.35)))
		piece.rotation.y = rng.randf_range(0, TAU)
	flight.sight_ranges.register(wreck, flight.sight_ranges.WRECK_DETAIL)
	for form in [bow, stern]:
		flight.sight_ranges.register(form, flight.sight_ranges.WRECK_FORM)

# --- Way station ---------------------------------------------------------------

func build_waystation() -> void:
	# Tall enough to stand above the horizon from the chase camera: a spine
	# tower, a vertical habitat wheel, long solar wings and a lit dock arm
	# reaching towards the highway. Warm windows against the violet sky.
	var station := Node3D.new()
	flight.add_child(station)
	station.position = waystation
	var hull := Color("#56677c")
	var dark := Color("#2f3a49")
	var warm := Color("#ffc677")
	var spine: MeshInstance3D = flight.block(station, Vector3(0, 70, 0), Vector3(36, 170, 36), hull)
	spine.create_trimesh_collision()
	flight.block(station, Vector3(0, 165, 0), Vector3(14, 40, 14), dark)
	flight.block(station, Vector3(0, 190, 0), Vector3(70, 3, 3), dark)
	blinkers.append(lamp(station, Vector3(0, 194, 0), Vector3(10, 6, 10), Color("#ff6a5c")).material_override)
	var wheel := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 92.0
	torus.outer_radius = 108.0
	torus.rings = 64
	torus.ring_segments = 10
	wheel.mesh = torus
	var wheel_material := StandardMaterial3D.new()
	wheel_material.albedo_color = hull.lightened(0.1)
	wheel.material_override = wheel_material
	wheel.position = Vector3(0, 95, 0)
	wheel.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	station.add_child(wheel)
	for spoke in range(4):
		var arm: MeshInstance3D = flight.block(station, Vector3(0, 95, 0), Vector3(6, 190, 6), dark)
		arm.rotation.z = spoke * PI * 0.25
	for window in range(18):
		var angle := TAU * window / 18.0
		lamp(station, Vector3(cos(angle) * 100.0, 95.0 + sin(angle) * 100.0, 9.0), Vector3(7, 4, 2), warm)
	var wings: Array = []
	for side in [-1, 1]:
		wings.append(flight.block(station, Vector3(side * 190, 40, 0), Vector3(300, 4, 46), Color("#2a3f6a")))
		flight.block(station, Vector3(side * 45, 40, 0), Vector3(60, 6, 6), dark)
	# Dock arm towards the lane, with a green lead light at its end.
	var arm: MeshInstance3D = flight.block(station, Vector3(-150, 8, 0), Vector3(260, 10, 16), hull)
	arm.create_trimesh_collision()
	flight.block(station, Vector3(-285, 12, 0), Vector3(20, 26, 40), dark).create_trimesh_collision()
	lamp(station, Vector3(-296, 22, 0), Vector3(4, 4, 30), Color("#7dffb0"))
	for step in range(6):
		lamp(station, Vector3(-60 - step * 40, 14, 9), Vector3(10, 2, 2), warm)
	# Sight: small parts and single lamps close in, the outline from 3.4 km,
	# and beyond that only a few light points.
	flight.sight_ranges.register(station, flight.sight_ranges.STATION_DETAIL)
	for form in [spine, wheel, arm] + wings:
		flight.sight_ranges.register(form, flight.sight_ranges.STATION_FORM)
	flight.sight_ranges.add_proxy(station, Vector3.ZERO, [
		{"at": Vector3(0, 95, 0), "size": 0.018, "color": Color(1.0, 0.8, 0.5, 0.9)},
		{"at": Vector3(0, 194, 0), "size": 0.011, "color": Color(1.0, 0.42, 0.36, 0.9)},
		{"at": Vector3(-290, 22, 0), "size": 0.009, "color": Color(0.5, 1.0, 0.7, 0.8)},
		{"at": Vector3(-190, 40, 0), "size": 0.007, "color": Color(0.6, 0.7, 1.0, 0.5)},
		{"at": Vector3(190, 40, 0), "size": 0.007, "color": Color(0.6, 0.7, 1.0, 0.5)},
	], flight.sight_ranges.STATION_LIGHTS)
	emitters.append(add_emitter(waystation, 1800.0, 5.0, Color("#ffc677")))

# --- Relay arrival ---------------------------------------------------------------

func build_relay_approach() -> void:
	var relay: Vector3 = flight.stop_position(1)
	var lead := Color("#7dffb0")
	# Approach beacon: two lit posts the pilot flies between.
	for side in [-1, 1]:
		var post := approach_point + Vector3(side * 26, -5, 0)
		flight.block(flight, post, Vector3(9, 8, 16), Color("#42576d"))
		lamp(flight, post + Vector3.UP * 5, Vector3(10, 4, 17), lead)
		blinkers.append(lamp(flight, post + Vector3(0, 8, 0), Vector3(5, 3, 5), Color.WHITE).material_override)
	# A broad bracket behind the beacon reads as "stop here" from the last ring.
	lamp(flight, approach_point + Vector3(0, -4, -18), Vector3(70, 0.8, 3), lead)
	for distance in range(36, 120, 22):
		lamp(flight, approach_point + Vector3(0, -4, -distance), Vector3(6, 0.8, 9), Color("#7dffb070"))
	# Docking collar on the relay's south face and a tall antenna: the part of
	# the station the pilot steers for after leaving the highway.
	var collar := relay + Vector3(0, 0, 27)
	for side in [-1, 1]:
		flight.block(flight, collar + Vector3(side * 34, 0, 0), Vector3(10, 22, 22), Color("#4e687f"))
		lamp(flight, collar + Vector3(side * 28, 12, 0), Vector3(3, 2, 22), Color("#6fe3ef"))
	flight.block(flight, collar + Vector3(0, 12, 6), Vector3(78, 4, 10), Color("#4e687f"))
	lamp(flight, collar + Vector3(0, 15, 2), Vector3(60, 1.5, 3), Color("#6fe3ef"))
	flight.block(flight, relay + Vector3(0, 24, -6), Vector3(6, 48, 6), Color("#5f7890"))
	flight.block(flight, relay + Vector3(0, 46, -6), Vector3(64, 3, 3), Color("#5f7890"))
	blinkers.append(lamp(flight, relay + Vector3(0, 50, -6), Vector3(8, 4, 8), Color("#6fe3ef")).material_override)
	# From the chase camera the relay must rise above the horizon: twin pylons
	# and a cyan-lit arch over the docking face.
	for side in [-1, 1]:
		flight.block(flight, relay + Vector3(side * 70, 60, -10), Vector3(14, 120, 14), Color("#4e687f"))
		lamp(flight, relay + Vector3(side * 70, 122, -10), Vector3(8, 5, 8), Color("#6fe3ef"))
	flight.block(flight, relay + Vector3(0, 112, -10), Vector3(154, 10, 12), Color("#4e687f"))
	lamp(flight, relay + Vector3(0, 106, -3), Vector3(120, 3, 2), Color("#6fe3ef"))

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
