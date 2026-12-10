extends RefCounted
# Ready-made test situations on the Solarhafen → Relaisstation route (F4 menu,
# or `-- --scene=<id>` on the command line). Each one drops the ship straight
# into the moment worth checking instead of flying there first.

const SCENES := [
	{"id": "hafen", "label": "Hafen · angedockt"},
	{"id": "ablegen", "label": "Ablegen · Frachter quert"},
	{"id": "einfahrt", "label": "Highway · vor dem Startring"},
	{"id": "highway", "label": "Highway · Fahrt bei 420 m/s"},
	{"id": "wegstation", "label": "Cruise · an Wegstation vorbei"},
	{"id": "relais", "label": "Relais · Ausfahrt und Anflug"},
	{"id": "station", "label": "Wegstation · Vorbeiflug 225 m/s gerade, 7 km"},
	{"id": "radar", "label": "Gravitationsradar · Station rechts, Stand"},
	{"id": "asteroiden", "label": "Asteroidenfeld · Vorbeiflug 120 m/s"},
	{"id": "abnahme", "label": "Radar-Abnahme · Feld, Kurs auf Fels, Karte (Tab)"},
	{"id": "wrack", "label": "Kreuzerwrack · Anflug"},
	{"id": "testbucht", "label": "Testbucht · Testflug"},
]

static func index_of(id: String) -> int:
	for index in range(SCENES.size()):
		if SCENES[index].id == id:
			return index
	return -1

static func load_scene(flight: Node, id: String) -> bool:
	if index_of(id) < 0:
		return false
	if id == "testbucht":
		flight.start_test_flight()
		return true
	flight.restart()
	flight.dev_menu.hold_velocity = Vector3.ZERO
	flight.dev_menu.course.clear()
	flight.dev_menu.course_clock = 0.0
	if id == "hafen":
		return true
	var departure: int = flight.departure_leg(flight.level.stops[flight.port_index].id)
	var lane: Vector3 = flight.lane_heading(departure)
	var side := lane.cross(Vector3.UP)
	var run = flight.relay_run
	match id:
		"ablegen":
			place(flight, flight.port_position() + Vector3(0, 0, -30), Vector3.FORWARD, 20.0)
		"einfahrt":
			place(flight, flight.lane_entry(departure) - lane * 60.0, lane, 100.0)
		"highway":
			place(flight, flight.lane_entry(departure) + lane * 1500.0, lane, flight.HIGHWAY_SPEED)
			flight.active_leg = departure
			flight.lane_speed = flight.HIGHWAY_SPEED
			flight.highway_sync_remaining = 0.0
			settle_travel_view(flight)
		"wegstation":
			# Free line west of the rings, 2.5 km before the station is abeam.
			var along: float = run.waystation_along - 2500.0
			place(flight, flight.lane_entry(departure) + lane * along - side * 200.0, lane, flight.cruise_travel_speed)
			flight.cruise_enabled = true
			flight.cruise_braking = false
			settle_travel_view(flight)
		"station":
			# Sight check: straight past Mira at 250 m, from 7 km out on the
			# open side away from the lane, no cruise.
			var station: Vector3 = run.waystation
			var from: Vector3 = station + side * 7000.0 + lane * 250.0
			place(flight, from, -side, 225.0)
			# Hold 225 m/s dead straight (no assist braking, no cruise steering).
			flight.dev_menu.hold_velocity = -side * 225.0
			flight.cruise_enabled = true  # travel camera
			flight.cruise_braking = false
			settle_travel_view(flight)
		"radar":
			# Standing 520 m left of Mira, nose along the lane: station on the right.
			var station: Vector3 = run.waystation
			place(flight, station - side * 520.0, lane, 0.0)
		"asteroiden":
			# Eastward past the rock field by the asteroid station, 250 m north of it.
			var field: Vector3 = flight.asteroid_station + Vector3(720, 0, 260)
			place(flight, field + Vector3(-1500, 0, -250), Vector3.RIGHT, 120.0)
			flight.dev_menu.hold_velocity = Vector3.RIGHT * 120.0
		"abnahme":
			# Radar acceptance: safe pass with the field on the right (south),
			# at 9 s straight at a rock ahead (red warning), at 11.5 s away
			# north-east and out of range; open the map with Tab afterwards.
			var field: Vector3 = flight.asteroid_station + Vector3(720, 0, 260)
			var start: Vector3 = field + Vector3(-1500, 0, -250)
			place(flight, start, Vector3.RIGHT, 120.0)
			flight.dev_menu.hold_velocity = Vector3.RIGHT * 120.0
			var turn_at: Vector3 = start + Vector3.RIGHT * 120.0 * 9.0
			var aim := Vector3.ZERO
			var best := INF
			for rock in flight.sensor_asteroids:
				var ahead: float = rock.position.x - turn_at.x
				var distance: float = rock.position.distance_to(turn_at)
				if ahead > 250.0 and ahead < 700.0 and distance < best:
					best = distance
					aim = rock.position
			if best < INF:
				flight.dev_menu.course.append({"at": 9.0, "velocity": turn_at.direction_to(aim) * 120.0})
			flight.dev_menu.course.append({"at": 11.5, "velocity": Vector3(1, 0, -1).normalized() * 320.0})
		"relais":
			var exit: Vector3 = flight.lane_exit(departure)
			place(flight, exit - lane * 2200.0, lane, flight.HIGHWAY_SPEED)
			flight.active_leg = departure
			flight.lane_speed = flight.HIGHWAY_SPEED
			flight.highway_sync_remaining = 0.0
			settle_travel_view(flight)
		"wrack":
			var wreck: Vector3 = run.landmark
			var from := wreck + Vector3(-300, 0, 1200)
			place(flight, from, from.direction_to(wreck), 100.0)
	flight.refresh_mode_button()
	flight.update_camera()
	return true

static func place(flight: Node, at: Vector3, heading: Vector3, speed: float) -> void:
	flight.controls.clear()
	flight.docked = false
	flight.impacts.bodies[flight.ship].anchored = false
	flight.ship.position = at
	flight.target_heading = atan2(-heading.x, -heading.z)
	flight.ship.rotation = Vector3(0, flight.target_heading, 0)
	flight.velocity = heading * speed
	flight.ship.velocity = flight.velocity
	if flight.mouse_flight:
		flight.launch_pointer = flight.get_viewport().get_mouse_position()
	if flight.overview_selected:
		flight.toggle_overview()

static func settle_travel_view(flight: Node) -> void:
	if flight.highway_view.topdown:
		flight.highway_view.update_share(flight, 0.0)
		return
	flight.travel_camera.blend = 1.0
	flight.travel_camera.yaw = atan2(-flight.velocity.x, -flight.velocity.z)
