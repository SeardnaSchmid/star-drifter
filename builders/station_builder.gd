extends RefCounted
# Stations with a silhouette of their own: the way station beside a highway
# and the relay arrival furniture — approach beacon, docking collar, antenna
# and the pylons that make the relay rise above the horizon.

static func build_waystation(flight, def) -> Dictionary:
	var position: Vector3 = flight.landmark_position(def)
	if not def.anchor_link.is_empty():
		var lane_data: Array = flight.link_lane(def.anchor_link)
		if lane_data.is_empty():
			push_warning("station_builder: link not found: ", def.anchor_link)
			return {}
		var entry: Vector3 = lane_data[0]
		var lane: Vector3 = lane_data[1]
		position = entry + lane * def.along + lane.cross(Vector3.UP) * def.side
	# Tall enough to stand above the horizon from the chase camera: a spine
	# tower, a vertical habitat wheel, long solar wings and a lit dock arm
	# reaching towards the highway. Warm windows against the violet sky.
	var station := Node3D.new()
	flight.add_child(station)
	station.name = def.id
	station.position = position
	var hull: Color = def.palette.get("hull", Color("#56677c"))
	var dark: Color = def.palette.get("dark", Color("#2f3a49"))
	var warm: Color = def.palette.get("warm", Color("#ffc677"))
	var wing_color: Color = def.palette.get("wing", Color("#2a3f6a"))
	var blinkers: Array[StandardMaterial3D] = []
	var spine: MeshInstance3D = flight.block(station, Vector3(0, 70, 0), Vector3(36, 170, 36), hull)
	spine.create_trimesh_collision()
	flight.block(station, Vector3(0, 165, 0), Vector3(14, 40, 14), dark)
	flight.block(station, Vector3(0, 190, 0), Vector3(70, 3, 3), dark)
	blinkers.append(lamp(flight, station, Vector3(0, 194, 0), Vector3(10, 6, 10), def.palette.get("beacon", Color("#ff6a5c"))).material_override)
	var wheel := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 92.0
	torus.outer_radius = 108.0
	torus.rings = 64
	torus.ring_segments = 10
	wheel.mesh = torus
	wheel.material_override = flight.hull_material(hull.lightened(0.1))
	wheel.position = Vector3(0, 95, 0)
	wheel.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	station.add_child(wheel)
	for spoke in range(4):
		var arm: MeshInstance3D = flight.block(station, Vector3(0, 95, 0), Vector3(6, 190, 6), dark)
		arm.rotation.z = spoke * PI * 0.25
	for window in range(18):
		var angle := TAU * window / 18.0
		lamp(flight, station, Vector3(cos(angle) * 100.0, 95.0 + sin(angle) * 100.0, 9.0), Vector3(7, 4, 2), warm)
	var wings: Array = []
	for side in [-1, 1]:
		wings.append(flight.block(station, Vector3(side * 190, 40, 0), Vector3(300, 4, 46), wing_color))
		flight.block(station, Vector3(side * 45, 40, 0), Vector3(60, 6, 6), dark)
	# Dock arm towards the lane, with a green lead light at its end.
	var arm: MeshInstance3D = flight.block(station, Vector3(-150, 8, 0), Vector3(260, 10, 16), hull)
	arm.create_trimesh_collision()
	flight.block(station, Vector3(-285, 12, 0), Vector3(20, 26, 40), dark).create_trimesh_collision()
	lamp(flight, station, Vector3(-296, 22, 0), Vector3(4, 4, 30), def.palette.get("lead", Color("#7dffb0")))
	for step in range(6):
		lamp(flight, station, Vector3(-60 - step * 40, 14, 9), Vector3(10, 2, 2), warm)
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
	return {"node": station, "blinkers": blinkers}

# The relay arrival: approach beacon the pilot flies between, the docking
# collar and antenna on the relay's face, and the pylon arch that keeps the
# relay above the horizon from the chase camera. Returns the blinking lamps.
static func build_relay_approach(flight, relay: Vector3, approach_point: Vector3) -> Array[StandardMaterial3D]:
	var lead := Color("#7dffb0")
	var blinkers: Array[StandardMaterial3D] = []
	# Arrival frame: axis points from the beacon toward the relay (the way
	# ships come in), right is its starboard side. Offsets below read as
	# (across, up, back) in that frame, so the furniture faces the lane on
	# any bearing, not just due north.
	var axis := relay - approach_point
	axis.y = 0.0
	axis = axis.normalized() if axis.length() > 0.01 else Vector3(0, 0, -1)
	var right := axis.cross(Vector3.UP)
	var yaw := atan2(-axis.x, -axis.z)
	var at := func(origin: Vector3, across: float, up: float, back: float) -> Vector3:
		return origin + right * across + Vector3.UP * up - axis * back
	# Approach beacon: two lit posts the pilot flies between.
	for side in [-1, 1]:
		var post: Vector3 = at.call(approach_point, side * 26.0, -5.0, 0.0)
		flight.block(flight, post, Vector3(9, 8, 16), Color("#42576d")).rotation.y = yaw
		lamp(flight, flight, post + Vector3.UP * 5, Vector3(10, 4, 17), lead).rotation.y = yaw
		blinkers.append(lamp(flight, flight, post + Vector3(0, 8, 0), Vector3(5, 3, 5), Color.WHITE).material_override)
	# A broad bracket behind the beacon reads as "stop here" from the last ring.
	lamp(flight, flight, at.call(approach_point, 0.0, -4.0, -18.0), Vector3(70, 0.8, 3), lead).rotation.y = yaw
	for distance in range(36, 120, 22):
		lamp(flight, flight, at.call(approach_point, 0.0, -4.0, -float(distance)), Vector3(6, 0.8, 9), Color("#7dffb070")).rotation.y = yaw
	# Docking collar on the relay's arrival face and a tall antenna: the part of
	# the station the pilot steers for after leaving the highway.
	var collar: Vector3 = at.call(relay, 0.0, 0.0, 27.0)
	for side in [-1, 1]:
		flight.block(flight, at.call(collar, side * 34.0, 0.0, 0.0), Vector3(10, 22, 22), Color("#4e687f")).rotation.y = yaw
		lamp(flight, flight, at.call(collar, side * 28.0, 12.0, 0.0), Vector3(3, 2, 22), Color("#6fe3ef")).rotation.y = yaw
	flight.block(flight, at.call(collar, 0.0, 12.0, 6.0), Vector3(78, 4, 10), Color("#4e687f")).rotation.y = yaw
	lamp(flight, flight, at.call(collar, 0.0, 15.0, 2.0), Vector3(60, 1.5, 3), Color("#6fe3ef")).rotation.y = yaw
	flight.block(flight, at.call(relay, 0.0, 24.0, -6.0), Vector3(6, 48, 6), Color("#5f7890"))
	flight.block(flight, at.call(relay, 0.0, 46.0, -6.0), Vector3(64, 3, 3), Color("#5f7890")).rotation.y = yaw
	blinkers.append(lamp(flight, flight, at.call(relay, 0.0, 50.0, -6.0), Vector3(8, 4, 8), Color("#6fe3ef")).material_override)
	# From the chase camera the relay must rise above the horizon: twin pylons
	# and a cyan-lit arch over the docking face.
	for side in [-1, 1]:
		flight.block(flight, at.call(relay, side * 70.0, 60.0, -10.0), Vector3(14, 120, 14), Color("#4e687f"))
		lamp(flight, flight, at.call(relay, side * 70.0, 122.0, -10.0), Vector3(8, 5, 8), Color("#6fe3ef"))
	flight.block(flight, at.call(relay, 0.0, 112.0, -10.0), Vector3(154, 10, 12), Color("#4e687f")).rotation.y = yaw
	lamp(flight, flight, at.call(relay, 0.0, 106.0, -3.0), Vector3(120, 3, 2), Color("#6fe3ef")).rotation.y = yaw
	return blinkers

static func lamp(flight, parent: Node3D, at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var light: MeshInstance3D = flight.block(parent, at, size, color)
	var material := light.material_override as StandardMaterial3D
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return light