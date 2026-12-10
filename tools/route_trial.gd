extends "res://konvoi.gd"
# Reproducible reference flights Solarhafen → Relaisstation (tests A–D).
# Drives the normal flight code with synthetic keys and a scripted aim point,
# measures in the normal flight view and prints one ROUTE line per event.
#
#   godot --path . --resolution 1280x720 --fixed-fps 60 res://tools/route_trial.tscn -- --trial=B
#   trials: A_front, A_behind, B, C, C_look, D, L (all highway legs + convoy loop)  (add --write-movie out.avi before the scene for a recording)

var undock_at := 3.4
var TIMEOUT := 200.0
const FRONT_SPEED := 32.0
const BEHIND_SPEED := 30.0

var trial := "B"
var clock := 0.0
var aim := Vector3.INF
var held: Dictionary[Key, bool] = {}
var taps: Array[Key] = []
var events: Dictionary = {}
var undocked := false
var phase := 0
var was_on_highway := false
var lane_side := 0.0
var min_traffic_gap := INF
var collisions := 0
var rings_passed: Array[float] = []
var landmark_closest := INF
var finish_at := INF
var view_logged := false
var look_command := 0.0
var look_started := INF
var highway_samples := 0
var nebula_samples := 0
var planet_samples := 0
var deep_ring_samples := 0
var nebula_run := 0.0
var nebula_best := 0.0
var ship_screen_y: Array[float] = []
var lane_leg := -1
var lane_started := 0.0
var start_lane := -1
# Departure-lane frame: axis runs port -> relay, right is its starboard side.
# The pilot flies in this frame; nothing assumes a due-north lane any more.
var dep_axis := Vector3(0, 0, -1)
var dep_right := Vector3(1, 0, 0)
var lane_entered := INF
var convoy_reached: Array[int] = []

func _init() -> void:
	# Headless runs keep the desktop control scheme; the cursor then follows
	# the pushed motion events instead of the desktop pointer.
	mouse_flight = true

func _enter_tree() -> void:
	# Same 16:9 picture as the desktop window, without canvas stretch, so pushed
	# cursor positions and projected points share one pixel space.
	get_tree().root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	get_tree().root.size = Vector2i(1280, 720)

func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--trial="):
			trial = argument.trim_prefix("--trial=")
		if argument.begins_with("--undock="):
			undock_at = float(argument.trim_prefix("--undock="))
		if argument.begins_with("--lane="):
			start_lane = int(argument.trim_prefix("--lane="))
	if trial == "L":
		TIMEOUT = 2700.0
	super()
	var profile := "%s:%d:%d" % [hull.id, int(Session.nav_thrusters), int(Session.loaded)]
	report("tuning_saved", {"profile": profile, "values": Session.flight_tuning.get(profile, {})})
	report("tuning_loaded", {"values": tuning_panel.values})
	# Reference flights always use the stock patrol-frigate profile; nothing is saved.
	tuning_panel.values = tuning_panel.defaults.duplicate()
	apply_flight_tuning(tuning_panel.values)
	report("tuning_reference", {"values": tuning_panel.values,
		"brake_decel": brake_decel(), "thrust_accel": thrust_n / mass_kg})
	restart()
	# Reference flights measure the travel camera; a saved profile with the
	# top-down view on would silently disable it (blend stays 0).
	highway_view.topdown = false
	dep_axis = lane_axis(departure_leg(level.stops[port_index].id))
	dep_right = dep_axis.cross(Vector3.UP)
	clock = 0.0
	lane_leg = start_lane
	lane_side = relay_run.traffic_lane_side(ship.position)

# Offset authored in the old due-north frame (x east of the lane, -z ahead
# of it) placed into the departure-lane frame.
func frame_offset(offset: Vector3) -> Vector3:
	return dep_right * offset.x - dep_axis * offset.z

func brake_decel() -> float:
	return reverse_force_n * brake_thrust_multiplier / (mass_kg + extra_mass())

func report(name: String, data := {}) -> void:
	if not events.has(name):
		events[name] = clock
	data["t"] = snappedf(clock, 0.001)
	data["event"] = name
	print("ROUTE ", JSON.stringify(data))

# --- Scripted pilot -----------------------------------------------------------------

# The trial runs inside a SubViewport (route_trial_host.gd), whose mouse
# position follows pushed motion events instead of the desktop cursor.
func point_mouse_at_aim() -> void:
	if aim == Vector3.INF or not steering_by_pointer():
		return
	# A near point in the aim direction: far points sit on the chase camera's horizon.
	var near_aim := ship.position + (aim - ship.position).limit_length(450.0)
	if camera.is_position_behind(near_aim):
		return
	var motion := InputEventMouseMotion.new()
	motion.position = camera.unproject_position(near_aim)
	motion.global_position = motion.position
	Input.parse_input_event(motion)

# In a rendered window the real desktop cursor wins over injected motion, so
# windowed recordings fly the A trials with the nose held (pointer "away").
func steering_by_pointer() -> bool:
	return DisplayServer.get_name() == "headless" or not (trial.begins_with("A_") or trial.begins_with("C"))

# Scripted free look: pointer offset that makes the travel camera turn `yaw_deg`
# (+ = left), inverted from its deadzone/smoothstep mapping.
func look_pointer() -> float:
	return look_command

func pointer_for_look(yaw_deg: float) -> float:
	var share := clampf(absf(yaw_deg) / travel_camera.LOOK_LIMIT, 0.0, 1.0)
	var low := 0.0
	var high := 1.0
	for i in range(30):
		var middle := (low + high) * 0.5
		if smoothstep(0.0, 1.0, middle) < share:
			low = middle
		else:
			high = middle
	var reach := (low + high) * 0.5
	var dead: float = travel_camera.LOOK_DEADZONE
	return -signf(yaw_deg) * (dead + reach * (1.0 - dead)) if share > 0.0 else 0.0

func pointer_in_view() -> bool:
	if not steering_by_pointer():
		return false
	return aim != Vector3.INF and not overview_selected

func key_event(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)

func hold(code: Key, pressed: bool) -> void:
	if held.get(code, false) != pressed or Input.is_physical_key_pressed(code) != pressed:
		key_event(code, pressed)
	held[code] = pressed

func tap(code: Key) -> void:
	key_event(code, true)
	taps.append(code)

func hold_speed(target: float) -> void:
	# Mouse flight brakes by itself when W is released.
	hold(KEY_W, velocity.length() < target - 0.5)
	hold(KEY_C, false)

# Pilot habit: point the nose past the target by the sideways drift, so the
# velocity (not just the nose) swings onto the line.
func lead(target: Vector3) -> Vector3:
	var to_target := target - ship.position
	to_target.y = 0.0
	if velocity.length() < 20.0 or to_target.length() < 1.0:
		return target
	var want := to_target.normalized()
	var have := Vector3(velocity.x, 0.0, velocity.z).normalized()
	var steer := (want + (want - have) * 0.6).normalized()
	if steer.angle_to(want) > deg_to_rad(35.0):
		steer = want.slerp(steer, deg_to_rad(35.0) / steer.angle_to(want))
	return ship.position + steer * maxf(300.0, to_target.length())

func approach_relay() -> void:
	# Pursue a carrot ahead on the approach line so the final metres stay a
	# straight run instead of circling the beacon. The gates are solid twin
	# rings now: while gate planes still lie ahead (the exit gate's plane is
	# 240 m before the beacon), track the west carriageway centre line so
	# every plane is crossed inside its opening; past the exit gate, switch
	# to the beacon line for the final sidestep onto the median.
	var beacon: Vector3 = relay_run.approach_point
	var rel := ship.position - beacon
	var to_go := -rel.dot(dep_axis)
	var across := rel.dot(dep_right)
	var distance := maxf(to_go, absf(across) * 0.5)
	if to_go < -20.0:
		aim = beacon
		distance = 0.0
	elif to_go > 230.0:
		aim = beacon - dep_axis * (to_go - 400.0) - dep_right * HIGHWAY_LANE_OFFSET
	else:
		aim = beacon
	aim = lead(aim)
	var allowed := sqrt(36.0 ** 2 + 2.0 * brake_decel() * 0.85 * maxf(0.0, distance - 14.0))
	var speed := velocity.length()
	# Drifting the wrong way (e.g. after the wreck detour): kill speed first.
	var to_beacon := beacon - ship.position
	to_beacon.y = 0.0
	if speed > 45.0 and Vector3(velocity.x, 0.0, velocity.z).angle_to(to_beacon) > deg_to_rad(55.0):
		allowed = 0.0
	if not cruise_enabled and cruise_charge_remaining <= 0.0 and distance > 1100.0 \
			and speed > 60.0 and Vector3(velocity.x, 0.0, velocity.z).angle_to(to_beacon) < deg_to_rad(15.0):
		tap(KEY_X)
	if cruise_enabled or cruise_charge_remaining > 0.0:
		if speed > allowed:
			hold(KEY_W, false)
			hold(KEY_C, true)
		return
	if speed > allowed:
		hold(KEY_W, false)
		hold(KEY_C, true)
	else:
		hold(KEY_C, false)
		hold(KEY_W, speed < minf(allowed, cruise_speed_mps) - 1.0)

func fly(_dt: float) -> void:
	for code in taps:
		key_event(code, false)
	taps.clear()
	if clock < undock_at:
		return
	if docked and not undocked:
		undocked = true
		aim = port_position() + dep_axis * 900.0
		tap(KEY_X)
		return
	match trial:
		"A_front":
			aim = port_position() + Vector3(0, 0, -900)
			hold_speed(FRONT_SPEED)
		"A_behind":
			aim = port_position() + Vector3(0, 0, -900)
			var along := (relay_run.traffic.position - ship.position).dot(relay_run.traffic_heading)
			var stern_clear := along - float(relay_run.traffic_hull.length) * 0.5 > beam_m * 0.5 + 25.0
			var hold_back := length_m * 0.5 + float(relay_run.traffic_hull.beam) * 0.5 + 45.0
			var near_lane := absf(relay_run.traffic_lane_side(ship.position)) < hold_back and not events.has("A_lane_crossed")
			hold_speed(0.0 if near_lane and not stern_clear else BEHIND_SPEED)
		"B", "D":
			free_flight()
		"C", "C_look":
			highway_flight()

func free_flight() -> void:
	var dep := departure_leg(level.stops[port_index].id)
	var port := port_position()
	if phase == 0:
		# The dock exit heading is due north, the lane axis runs 16 deg west
		# of north: holding the natural exit velocity carries the ship
		# across the launch plane inside the departure opening (+55 m),
		# where no lateral swing is achievable within the 190 m to the gate.
		aim = port + Vector3(0, 0, -900)
		hold(KEY_W, true)
		if (ship.position - port).dot(dep_axis) > 25.0:
			phase = 1
	if phase == 1:
		aim = port + Vector3(0, 0, -900)
		hold(KEY_W, true)
		if (ship.position - lane_entry(dep)).dot(dep_axis) > 0.0:
			tap(KEY_X)
			phase = 2
	if phase == 2:
		aim = lead(port + frame_offset(Vector3(-170, 0, -900)))
		hold(KEY_W, true)
		if cruise_enabled:
			phase = 3
	if phase == 3:
		if trial == "D" and events.has("D_noticed") and not events.has("D_visited"):
			aim = lead(relay_run.landmark + frame_offset(Vector3(-170, 0, -60)))
			hold(KEY_W, true)
			if not cruise_enabled and cruise_charge_remaining <= 0.0:
				tap(KEY_X)
			return
		approach_relay()

func highway_flight() -> void:
	if phase == 0:
		# Twin lanes: thread the gate-plane crossing north of the port on
		# the same course as the free flight (inside the carriageway lane
		# tolerance, so the capture still applies), then hold the axis.
		if (ship.position - lane_entry(departure_leg(level.stops[port_index].id))).dot(dep_axis) < 0.0:
			aim = port_position() + Vector3(160, 0, -900)
		else:
			aim = ship.position + lane_axis(departure_leg(level.stops[port_index].id)) * 900.0
		hold(KEY_W, true)
		if highway_entry_ring() != null:
			tap(KEY_F)
		if active_leg >= 0:
			phase = 1
	if phase == 1:
		hold(KEY_W, false)
		hold(KEY_C, false)
		aim = Vector3.INF
		if trial == "C_look":
			script_side_look()
		if active_leg < 0:
			look_command = 0.0
			phase = 2
	if phase == 2:
		approach_relay()

# Side look: once the way station has been in the forward view for 1.5 s,
# follow it for 5 s, then look ahead again.
func script_side_look() -> void:
	if not events.has("station_in_view") or clock < events["station_in_view"] + 1.5:
		look_command = 0.0
		return
	if look_started == INF:
		look_started = clock
		report("look_start", {"distance": ship.position.distance_to(relay_run.waystation)})
	if clock < look_started + 5.0:
		var lane := lane_heading(active_leg)
		var to_station := relay_run.waystation + Vector3.UP * 90.0 - ship.position
		var bearing := rad_to_deg(atan2(-to_station.x, -to_station.z) - atan2(-lane.x, -lane.z))
		look_command = pointer_for_look(wrapf(bearing, -180.0, 180.0))
	else:
		if look_command != 0.0:
			report("look_back", {"distance_to_exit": ship.position.distance_to(lane_exit(departure_leg(level.stops[port_index].id)))})
		look_command = 0.0

# --- Measurements ---------------------------------------------------------------------

func in_view(point: Vector3) -> bool:
	# Mid dolly zoom the lens is a telescope; only settled views count.
	if travel_camera.blend > 0.0 and travel_camera.blend < 1.0:
		return false
	if camera.is_position_behind(point):
		return false
	return get_viewport().get_visible_rect().has_point(camera.unproject_position(point))

func signal_in_view(emitter) -> bool:
	for index in range(emitter.rings.size()):
		if emitter.materials[index].albedo_color.a < 0.12:
			continue
		var radius: float = emitter.radius(index, relay_run.clock)
		for step in range(72):
			var angle := TAU * step / 72.0
			if in_view(emitter.center + Vector3(cos(angle), 0, sin(angle)) * radius):
				return true
	return false

func log_player_collision(colliding: bool, impact_speed: float) -> void:
	if colliding and not was_colliding:
		collisions += 1
		report("collision_%d" % collisions, {"speed": impact_speed, "x": ship.position.x, "z": ship.position.z, "hit": impacts.last_hit})
	super(colliding, impact_speed)

func measure() -> void:
	var speed := velocity.length()
	if not view_logged:
		view_logged = true
		var rect := get_viewport().get_visible_rect()
		var corners := []
		for corner in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
			var point := flight_plane_point(corner) - ship.position
			corners.append([snappedf(point.x, 1), snappedf(point.z, 1)])
		report("view_corners_rel_ship", {"corners": corners, "camera_size": camera.size})
	if undocked and not events.has("first_thrust") and not docked and Input.is_physical_key_pressed(KEY_W):
		report("first_thrust")
	var traffic := relay_run.traffic
	if not events.has("traffic_in_view") and in_view(traffic.position):
		report("traffic_in_view", {"traffic_x": traffic.position.x})
	# Ship relative to the freighter lane and to the freighter hull.
	var side := relay_run.traffic_lane_side(ship.position)
	if undocked and signf(side) != signf(lane_side) and not events.has("A_lane_crossed"):
		var along := (traffic.position - ship.position).dot(relay_run.traffic_heading)
		report("A_lane_crossed", {"speed": speed, "freighter_centre_along": along,
			"passed": "vor dem Frachter" if along < 0.0 else "hinter dem Frachter"})
	lane_side = side
	var half: float = float(relay_run.traffic_hull.length) * 0.5
	var axis := relay_run.traffic_heading
	var offset := ship.position - traffic.position
	var along_hull := clampf(offset.dot(axis), -half, half)
	var gap := offset.distance_to(axis * along_hull) - float(relay_run.traffic_hull.beam) * 0.5 - beam_m * 0.5
	min_traffic_gap = minf(min_traffic_gap, gap)
	# Launch ring plane.
	var dep := departure_leg(level.stops[port_index].id)
	if undocked and not events.has("start_ring_passed") and (ship.position - lane_entry(dep)).dot(dep_axis) > 0.0:
		report("start_ring_passed", {"x": ship.position.x, "speed": speed, "on_highway": active_leg >= 0})
	if undocked and not events.has("exit_gate_passed") and (ship.position - lane_entry(legs[dep].opposite)).dot(dep_axis) > 0.0:
		report("exit_gate_passed", {"x": ship.position.x, "speed": speed})
	if active_leg >= 0 and not was_on_highway:
		report("highway_entry", {"speed": speed})
	if active_leg < 0 and was_on_highway:
		report("highway_exit", {"speed": speed, "z": ship.position.z})
	was_on_highway = active_leg >= 0
	if active_leg >= 0:
		var heading := lane_heading(active_leg)
		var step := speed * get_physics_process_delta_time() + 0.01
		for ring in highway_rings:
			if ring.leg == active_leg:
				var along := (ring.position - ship.position).dot(heading)
				if along <= 0.0 and along > -step:
					rings_passed.append(clock)
					report("ring_%d" % rings_passed.size(), {"progress": ring.progress, "speed": speed})
	# Landmark.
	var to_landmark := ship.position.distance_to(relay_run.landmark)
	landmark_closest = minf(landmark_closest, to_landmark)
	if not events.has("landmark_sensor") and relay_run.landmark_on_sensor(ship.position):
		report("landmark_sensor", {"distance": to_landmark, "z": ship.position.z, "speed": speed})
	if not events.has("landmark_signal_in_view") and undocked and signal_in_view(relay_run.emitters[0]):
		report("landmark_signal_in_view", {"distance": to_landmark, "z": ship.position.z, "speed": speed})
	if not events.has("landmark_in_view") and in_view(relay_run.landmark):
		report("landmark_in_view", {"distance": to_landmark})
	if trial == "D" and not events.has("D_noticed") and (events.has("landmark_sensor") or events.has("landmark_signal_in_view")):
		report("D_noticed", {"distance": to_landmark, "z": ship.position.z, "x": ship.position.x})
	if trial == "D" and events.has("D_noticed") and not events.has("D_visited") and to_landmark < relay_run.landmark_visit_range:
		report("D_visited", {"distance": to_landmark})
	if not events.has("relay_in_view") and in_view(relay_position()):
		report("relay_in_view", {"distance": ship.position.distance_to(relay_position())})
	if not events.has("approach_in_view") and in_view(relay_run.approach_point):
		report("approach_in_view", {"distance": ship.position.distance_to(relay_run.approach_point)})
	measure_travel_view(speed)
	if not events.has("arrived") and relay_run.approach_reached(ship.position, speed):
		report("arrived", {"speed": speed, "distance": ship.position.distance_to(relay_run.approach_point)})
		finish_at = clock + 1.0
	if trial.begins_with("A") and events.has("A_lane_crossed") and finish_at == INF:
		finish_at = events["A_lane_crossed"] + 4.0

func _physics_process(dt: float) -> void:
	if trial == "L":
		lanes_trial()
	else:
		fly(dt)
	point_mouse_at_aim()
	super(dt)
	if OS.get_cmdline_user_args().has("--trace") and fmod(clock, 0.5) < dt:
		print("TRACE t=%.1f pos=%s v=%.1f head=%.0f aim=%s mouse=%s pix=%s cruise=%s leg=%d phase=%d" % [clock, ship.position.snappedf(1), velocity.length(), rad_to_deg(ship.rotation.y), aim.snappedf(1) if aim != Vector3.INF else aim, get_viewport().get_mouse_position(), camera.unproject_position(aim) if aim != Vector3.INF else Vector2.ZERO, cruise_enabled, active_leg, phase])
	clock += dt
	if trial == "L":
		watch_convoy()
	else:
		measure()
	if clock >= finish_at or clock >= TIMEOUT:
		summarize()
		get_tree().quit()
		set_physics_process(false)

func sky_point(yaw: float, elevation: float) -> Vector3:
	return camera.global_position + Vector3(-sin(yaw) * cos(elevation), sin(elevation), -cos(yaw) * cos(elevation)) * 20000.0

# Apparent height of a structure (screen share), 0 when off screen.
func screen_share(base: Vector3, top: Vector3) -> float:
	if travel_camera.blend > 0.0 and travel_camera.blend < 1.0:
		return 0.0
	if camera.is_position_behind(base) or camera.is_position_behind(top):
		return 0.0
	var rect := get_viewport().get_visible_rect()
	var a := camera.unproject_position(base)
	if not rect.grow(rect.size.y * 0.1).has_point(a):
		return 0.0
	return absf(a.y - camera.unproject_position(top).y) / rect.size.y

func measure_travel_view(speed: float) -> void:
	var travel: bool = travel_camera.blend >= 1.0
	if travel and not events.has("travel_view"):
		report("travel_view", {"on_highway": active_leg >= 0, "speed": speed})
	if not travel and events.has("travel_view") and not events.has("travel_view_end"):
		report("travel_view_end", {"speed": speed})
	var station: Vector3 = relay_run.waystation
	var station_share := screen_share(station, station + Vector3.UP * 190.0)
	var to_station := station - ship.position
	if not events.has("station_in_view") and station_share > 0.0:
		report("station_in_view", {"distance": ship.position.distance_to(station), "share": station_share,
			"metres_before_abeam": to_station.dot(dep_axis), "lateral": to_station.dot(dep_right)})
	if events.has("station_in_view") and not events.has("station_abeam") and to_station.dot(dep_axis) < 0.0:
		report("station_abeam", {"lateral": absf(to_station.dot(dep_right))})
	if events.has("station_in_view") and not events.has("station_left_view") and station_share == 0.0 and travel_camera.blend >= 1.0:
		report("station_left_view", {"distance": ship.position.distance_to(station)})
	if not events.has("station_sensor") and relay_run.waystation_on_sensor(ship.position):
		report("station_sensor", {"distance": ship.position.distance_to(station), "speed": speed})
	var relay := relay_position()
	var relay_share := screen_share(relay, relay + Vector3.UP * 125.0)
	if relay_share > 0.0 and not events.has("relay_on_horizon"):
		report("relay_on_horizon", {"distance": ship.position.distance_to(relay), "share": relay_share})
	if relay_share >= 0.08 and not events.has("relay_dominates"):
		report("relay_dominates", {"distance": ship.position.distance_to(relay), "share": relay_share, "speed": speed})
	if active_leg >= 0 and travel:
		highway_samples += 1
		var nebula := in_view(sky_point(0.0, 0.11))
		nebula_samples += int(nebula)
		planet_samples += int(in_view(sky_point(0.28, 0.15)))
		nebula_run = nebula_run + 1.0 / 60.0 if nebula else 0.0
		nebula_best = maxf(nebula_best, nebula_run)
		var deep := 0
		for ring in highway_rings:
			if ring.lane == 0 and (ring.position - ship.position).dot(lane_heading(active_leg)) > 50.0 and in_view(ring.position + Vector3.UP * 40.0):
				deep += 1
		deep_ring_samples += deep
		if look_command == 0.0:
			ship_screen_y.append(camera.unproject_position(ship.position).y / get_viewport().get_visible_rect().size.y)

func summarize() -> void:
	var t0: float = events.get("first_thrust", NAN)
	var summary := {"trial": trial, "timeout": clock >= TIMEOUT, "collisions": collisions,
		"min_freighter_gap_m": snappedf(min_traffic_gap, 0.1), "landmark_closest_m": snappedf(landmark_closest, 1)}
	for name in events:
		summary["since_thrust_" + name] = snappedf(events[name] - t0, 0.01)
	if highway_samples > 0:
		summary["highway_nebula_in_view_share"] = snappedf(float(nebula_samples) / highway_samples, 0.01)
		summary["highway_nebula_longest_s"] = snappedf(nebula_best, 0.1)
		summary["highway_planet_in_view_share"] = snappedf(float(planet_samples) / highway_samples, 0.01)
		summary["highway_rings_ahead_in_view_avg"] = snappedf(float(deep_ring_samples) / highway_samples, 0.1)
	if not ship_screen_y.is_empty():
		ship_screen_y.sort()
		summary["ship_screen_y_median"] = snappedf(ship_screen_y[ship_screen_y.size() / 2], 0.01)
	if events.has("start_ring_passed") and events.has("exit_gate_passed"):
		summary["gate_to_gate_s"] = snappedf(events["exit_gate_passed"] - events["start_ring_passed"], 0.01)
	if events.has("arrived") and events.has("start_ring_passed"):
		summary["ring_to_approach_s"] = snappedf(events["arrived"] - events["start_ring_passed"], 0.01)
	if events.has("A_lane_crossed") and events.has("traffic_in_view"):
		summary["decision_time_s"] = snappedf(events["A_lane_crossed"] - events["traffic_in_view"], 0.01)
	var gaps := []
	for index in range(1, rings_passed.size()):
		gaps.append(snappedf(rings_passed[index] - rings_passed[index - 1], 0.01))
	summary["ring_gaps_s"] = gaps
	print("ROUTE_SUMMARY ", JSON.stringify(summary))

# Trial L: every highway in both directions from 150 m before its entry ring,
# then keep the scene running until the convoy freighter reaches the relay.
func lanes_trial() -> void:
	for code in taps:
		key_event(code, false)
	taps.clear()
	if clock < undock_at:
		return
	if docked and not undocked:
		undocked = true
		tap(KEY_X)
		return
	if lane_leg >= legs.size():
		hold(KEY_W, false)
		aim = Vector3.INF
		return
	if lane_leg < 0 or (lane_entered < INF and active_leg < 0) or (lane_entered == INF and clock - lane_started > 15.0):
		if lane_leg >= 0:
			var exit := lane_exit(lane_leg)
			report("lane_done", {"leg": lane_leg, "from": legs[lane_leg].from, "to": legs[lane_leg].to,
				"entered": lane_entered < INF, "ride_s": snappedf(clock - lane_entered, 0.01) if lane_entered < INF else -1,
				"exit_miss_m": snappedf(ship.position.distance_to(exit), 0.1), "speed": snappedf(velocity.length(), 0.1)})
		lane_leg += 1
		lane_entered = INF
		if lane_leg >= legs.size():
			report("lanes_finished")
			return
		var heading := lane_heading(lane_leg)
		ship.position = lane_entry(lane_leg) - heading * 150.0
		ship.rotation = Vector3(0, atan2(-heading.x, -heading.z), 0)
		velocity = heading * 100.0
		lane_started = clock
	var heading := lane_heading(lane_leg)
	aim = ship.position + heading * 900.0 if active_leg < 0 else Vector3.INF
	hold(KEY_W, active_leg < 0)
	if active_leg < 0 and highway_entry_ring() != null:
		tap(KEY_F)
	if active_leg == lane_leg and lane_entered == INF:
		lane_entered = clock

func watch_convoy() -> void:
	if fmod(clock, 60.0) < get_physics_process_delta_time():
		report("convoy_trace", {"leg": convoy_leg, "pos": [snappedf(enemy.position.x, 1), snappedf(enemy.position.z, 1)],
			"speed": snappedf(enemy.velocity.length() if "velocity" in enemy else 0.0, 0.1)})
	if convoy_reached.is_empty() or convoy_reached[-1] != convoy_leg:
		if not (convoy_reached.is_empty() and convoy_leg == 0):
			report("convoy_waypoint", {"reached": (convoy_leg + 3) % 4, "next": convoy_leg})
		convoy_reached.append(convoy_leg)
	if convoy_reached.size() >= 2 and lane_leg >= legs.size() and finish_at == INF:
		finish_at = clock
