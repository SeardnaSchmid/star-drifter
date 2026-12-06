extends "res://gefecht.gd"

enum Order { GUARD, CHASE, RETURN }
var escort := CharacterBody3D.new()
var fighter := Catalog.build("light_fighter")
var order := Order.GUARD
var escort_hp := FIGHTER_HP
var escort_turn := 0.0
var escort_gun: Node3D
var cooldown := 2.0
var under_fire := false
var pursuit_time := 0.0
var escort_systems := CombatSystems.new()

var dock := Node3D.new()
const STOPS := ["Solarhafen", "Relaisstation", "Asteroidenstation", "Sprungtor Nord", "Kühlmitteldepot", "Sperrtor Ost", "Testbucht"]
const TEST_HUB := 6
const STOP_OFFSETS: Array[Vector3] = [
	# Relay 12 km of highway north of the port (192 m launch gate + 12 000 m + 390 m);
	# the asteroid station and the north gate moved with it to keep their lanes.
	Vector3.ZERO, Vector3(0, 0, -12582), Vector3(4100, 0, -13432),
	Vector3(-2000, 0, -15482), Vector3(2450, 0, -2300), Vector3(4800, 0, -2120), Vector3(-1550, 0, -650),
]
const HIGHWAYS: Array[Vector2i] = [
	Vector2i(0, 1), Vector2i(1, 2), Vector2i(1, 3), Vector2i(0, 4), Vector2i(TEST_HUB, 1),
]
const HIGHWAY_SPEED := 420.0
const HIGHWAY_ACCELERATION := 155.0
const HIGHWAY_LAUNCH_ACCELERATION := 310.0
const HIGHWAY_SYNC_SECONDS := 0.20
const HIGHWAY_FLASH_SECONDS := 0.60
const HIGHWAY_ENTRY_ALIGNMENT := 0.72
const HIGHWAY_HALF_WIDTH := 92.0
# Leaving a highway hands the ship back at a manoeuvring speed, not at cruise.
const HIGHWAY_EXIT_SPEED := 80.0
const HIGHWAY_RING_SPACING := 1680.0
const GATE_OFFSET := 390.0
const LAUNCH_GATE_OFFSET := 192.0
const TEST_GATE_OFFSET := 670.0
const TEST_BUOY_OFFSET := Vector3(327, 0, -495)
const GATE_ACTIVATION_DISTANCE := 85.0
const FLIGHT_VIEW_METRES := 430.0
const FLIGHT_ZOOM_NEAR := 200.0
const FLIGHT_ZOOM_FAR := 850.0
const INNER_DOCK_SIZE := Vector2(70.0, 95.0)
const INNER_SHIP_LIMIT := Vector2(62.0, 65.0)
const OUTER_DOCK_SIZE := Vector2(132.0, 410.0)
const OUTER_SHIP_LIMIT := Vector2(108.0, 320.0)
const OUTER_BERTH_OFFSET := Vector3(410.0, 0.0, 20.0)
var active_leg := -1
var lane_speed := 0.0
var lane_request := false
var highway_sync_remaining := 0.0
class HighwayRing:
	var position: Vector3
	var lane: int
	var progress: float
	var plasma: Array[ShaderMaterial] = []

	func _init(at: Vector3, route_index: int, fraction: float) -> void:
		position = at
		lane = route_index
		progress = fraction

	func set_pulse(strength: float) -> void:
		for material in plasma:
			material.set_shader_parameter("entry_pulse", strength)

var highway_rings: Array[HighwayRing] = []
var ring_pylons: Array[Vector3] = []  # both carriers of every highway ring (gravity radar)
var flashing_ring: HighwayRing
var highway_flash: Tween
var plasma_core: TorusMesh
var plasma_halo: TorusMesh
var pilot_hud := preload("res://pilot_hud.gd").new()
var convoy_leg := 0
var nav_button := Button.new()
var overview_button := Button.new()
var collision_lab_button := Button.new()
var tuning_panel := preload("res://flight_tuning.gd").new()
var tuning_base_torque := 0.0
var tuning_base_turn := 0.0
var cruise_travel_speed := CRUISE_SPEED
var test_bay := preload("res://collision_test_bay.gd").new()
var relay_run := preload("res://solar_relay_route.gd").new()
var travel_camera := preload("res://travel_camera.gd").new()
var highway_tunnel := preload("res://highway_tunnel.gd").new()
var dev_menu := preload("res://dev_menu.gd").new()
var sight_ranges := preload("res://sight_ranges.gd").new()
var highway_view := preload("res://highway_view.gd").new()
var gravity_radar := preload("res://gravity_radar.gd").new()
var sector_survey := preload("res://sector_survey.gd").new()
const MIN_VIEW_METRES := 46.0
const OVERVIEW_METRES := 17600.0
const SECTOR_FOCUS := Vector3(1400, 0, -7700)
const SCANNER_RANGE := 1000.0
const SCANNER_IDENTIFY_RANGE := 95.0
var view_before_overview := 1.0
var overview_selected := false
var map_waypoint_name := ""
var map_waypoint_position := Vector3.ZERO
var map_waypoint_body: Node3D
var brake_button := Button.new()
var boost_button := Button.new()
const BOOST_SECONDS := 2.0
# Flight values the pilot tuned in for the patrol frigate; F4 starts from these.
const FRIGATE_TUNING := {
	"speed": 100.0, "turn": 93.0, "thrust": 50.0, "brake": 70.0, "cruise": 225.0,
	"lateral": 15.1, "boost": 150.0, "zoom_near": 60.0, "zoom_far": 300.0, "thrust_view": 1.0,
}
const RECHARGE_SECONDS := 5.0
var boost_charge := BOOST_SECONDS
var boost_active := false
var boost_empty := false
enum Route { HIGHWAY, PORT, ASTEROID_STATION, WRECK_FIELD, RELAY, DEPOT, NORTH_GATE, EAST_GATE, CONVOY, TEST_BUOY }
const CRUISE_SPEED := 360.0
const CRUISE_THRUST := 2.2
const CRUISE_TURN := 0.30
const CRUISE_BRAKE := 2.5
const CRUISE_CHARGE_SECONDS := 2.0
const CRUISE_STRAFE := 0.12
const MANEUVER_RESPONSE := 3.0
var cruise_charge_remaining := 0.0
var cruise_enabled := false
var cruise_braking := false
var maneuver_assist := false
var launch_pointer := Vector2.INF
var docked := true
var mode_button := Button.new()
var asteroid_station := Vector3.ZERO
var wreck_field := Vector3.ZERO
var sensor_asteroids: Array[PhysicsBody3D] = []
var route := Route.HIGHWAY
var convoy_attacked := false
var encounter_finished := false
var repair_credit := 0.0
var impacts := preload("res://sandbox_impacts.gd").new()
var movable_rocks: Array[CharacterBody3D] = []
var rock_origins: Array[Transform3D] = []
const ASTEROID_DENSITY := 140000.0 / (4.0 / 3.0 * PI * 7.0 ** 3)
var foreground_meshes: Array[MeshInstance3D] = []
var faded_meshes: Dictionary[MeshInstance3D, StandardMaterial3D] = {}

func apply_hull() -> void:
	Session.hull_id = Catalog.PLAYER_FRIGATE
	Session.nav_thrusters = false
	Session.loaded = false
	super()
	passive_damping = 0.0
	zoom = 2.4
	combat_zoom = FLIGHT_VIEW_METRES / camera_scale()
	tuning_base_torque = hull_torque
	tuning_base_turn = max_turn_deg
	var profile := "%s:%d:%d" % [hull.id, int(Session.nav_thrusters), int(Session.loaded)]
	var stock := {
		"speed": cruise_speed_mps, "turn": max_turn_deg, "thrust": thrust_n / mass_kg,
		"brake": 100.0, "cruise": CRUISE_SPEED,
		"lateral": lateral_force_n / mass_kg, "boost": max_speed_mps,
		"zoom_near": maxf(FLIGHT_ZOOM_NEAR, minimum_view()), "zoom_far": FLIGHT_ZOOM_FAR,
		"thrust_view": 1.0,
	}
	if hull.id == Catalog.PLAYER_FRIGATE:
		stock.merge(FRIGATE_TUNING, true)
	tuning_panel.configure(profile, stock)
	apply_flight_tuning(tuning_panel.values)

func apply_flight_tuning(values: Dictionary) -> void:
	cruise_speed_mps = values["speed"]
	max_speed_mps = values["boost"]
	max_turn_deg = values["turn"]
	hull_torque = tuning_base_torque * max_turn_deg / tuning_base_turn
	thrust_n = float(values["thrust"]) * mass_kg
	lateral_force_n = float(values["lateral"]) * mass_kg
	brake_thrust_multiplier = 1.25 * float(values["brake"]) / 100.0
	cruise_travel_speed = values["cruise"]
	nozzles_show_real_thrust = values["thrust_view"] >= 0.5
	if not overview_selected:
		combat_zoom = clamped_flight_zoom(combat_zoom)

func camera_scale() -> float:
	return (32.0 if mouse_flight else 22.0) * zoom

func minimum_view() -> float:
	return maxf(MIN_VIEW_METRES, length_m * 1.3)

func clamped_flight_zoom(value: float) -> float:
	var near_view := maxf(minimum_view(), tuning_panel.values["zoom_near"])
	var far_view := maxf(near_view, tuning_panel.values["zoom_far"])
	return clampf(value, near_view / camera_scale(), far_view / camera_scale())

func camera_offset() -> Vector3:
	# A wider orthographic picture also needs extra height above the flight plane.
	return super() * maxf(1.0, camera.size / 115.0)

func camera_look_ahead() -> Vector3:
	return super().limit_length(48.0)

func update_camera(dt := 0.0) -> void:
	combat_zoom = OVERVIEW_METRES / camera_scale() if overview_selected else clamped_flight_zoom(combat_zoom)
	# Top-down travel: the view widens with speed (highway_view.gd).
	highway_view.update_share(self, dt)
	var chosen_zoom := combat_zoom
	combat_zoom *= highway_view.stretch()
	# Keep the entire view inside the clip volume when looking across the sector.
	camera.far = maxf(480.0, maxf(camera.size, combat_zoom * camera_scale()) * 3.0)
	super(dt)
	combat_zoom = chosen_zoom
	if overview_selected:
		var focus := START + SECTOR_FOCUS
		camera.position = focus + camera_offset()
		camera.look_at(focus, Vector3.UP)
	else:
		var launch_framing := 1.0 - smoothstep(40.0, 170.0, ship.position.distance_to(dock.position))
		camera.position += Vector3.FORWARD * 49.0 * launch_framing
	highway_view.apply(self, dt)
	travel_camera.apply(self, dt)
	highway_tunnel.refresh(self, travel_camera.blend, dt)
	sight_ranges.refresh(camera, ship.position)
	update_foreground_visibility()

# Pointer sideways from screen centre, -1 (left edge) .. 1 (right edge).
func look_pointer() -> float:
	if not pointer_in_view():
		return 0.0
	var rect := get_viewport().get_visible_rect()
	return clampf((get_viewport().get_mouse_position().x - rect.get_center().x) / (rect.size.x * 0.5), -1.0, 1.0)

func flight_plane_point(pixel: Vector2) -> Vector3:
	return travel_camera.plane_point(camera, pixel, ship.position.y)

func toggle_overview() -> void:
	if overview_selected:
		combat_zoom = view_before_overview
	else:
		view_before_overview = combat_zoom
		combat_zoom = OVERVIEW_METRES / camera_scale()
	overview_selected = not overview_selected
	pilot_hud.help_visible = false
	update_desktop_input_mode()
	update_camera()
	refresh_overview_button()

func refresh_overview_button() -> void:
	var text := "Flug" if overview_selected else "Karte"
	overview_button.text = text + (" · Tab" if mouse_flight else "")

func _ready() -> void:
	super()
	var hud := lock_button.get_parent()
	hud.add_child(nav_button)
	nav_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	nav_button.offset_left = -258
	nav_button.offset_right = -128
	nav_button.offset_top = 72
	nav_button.offset_bottom = 124
	nav_button.text = "Route · N" if mouse_flight else "Route"
	nav_button.focus_mode = Control.FOCUS_NONE
	nav_button.pressed.connect(cycle_route)
	hud.add_child(overview_button)
	overview_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	overview_button.offset_left = -158
	overview_button.offset_right = -12
	overview_button.offset_top = 132
	overview_button.offset_bottom = 180
	overview_button.focus_mode = Control.FOCUS_NONE
	overview_button.pressed.connect(toggle_overview)
	refresh_overview_button()
	controls.draw.connect(draw_overview_markers)
	var test_button := Button.new()
	hud.add_child(test_button)
	test_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	test_button.offset_left = -158
	test_button.offset_right = -12
	test_button.offset_top = 188
	test_button.offset_bottom = 236
	test_button.text = "Testbucht · T" if mouse_flight else "Testbucht"
	test_button.focus_mode = Control.FOCUS_NONE
	test_button.pressed.connect(start_test_flight)
	hud.add_child(collision_lab_button)
	collision_lab_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	collision_lab_button.offset_left = -158
	collision_lab_button.offset_right = -12
	collision_lab_button.offset_top = 244
	collision_lab_button.offset_bottom = 292
	collision_lab_button.text = "Kollisionstest"
	collision_lab_button.focus_mode = Control.FOCUS_NONE
	collision_lab_button.pressed.connect(open_test_bay)
	collision_lab_button.hide()
	var tuning_button := Button.new()
	hud.add_child(tuning_button)
	tuning_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	tuning_button.offset_left = -158
	tuning_button.offset_right = -12
	tuning_button.offset_top = 300
	tuning_button.offset_bottom = 348
	tuning_button.text = "Flugwerte · F1" if mouse_flight else "Flugwerte"
	tuning_button.focus_mode = Control.FOCUS_NONE
	tuning_button.pressed.connect(func(): tuning_panel.open())
	tuning_panel.values_changed.connect(apply_flight_tuning)
	tuning_panel.editing_changed.connect(func(_editing: bool): update_desktop_input_mode())
	hud.add_child(tuning_panel)
	tuning_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	tuning_panel.offset_left = 18
	tuning_panel.offset_right = 387
	tuning_panel.offset_top = -285
	tuning_panel.offset_bottom = -78
	hud.add_child(brake_button)
	brake_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	brake_button.offset_left = -156
	brake_button.offset_right = -12
	brake_button.offset_top = -64
	brake_button.offset_bottom = -12
	brake_button.text = "Bremsen"
	brake_button.focus_mode = Control.FOCUS_NONE
	brake_button.visible = DisplayServer.is_touchscreen_available()

	hud.add_child(boost_button)
	boost_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	boost_button.offset_left = -228
	boost_button.offset_right = -12
	boost_button.offset_bottom = -72 if brake_button.visible else -12
	boost_button.offset_top = boost_button.offset_bottom - 52
	boost_button.focus_mode = Control.FOCUS_NONE
	update_boost_display()
	hud.add_child(mode_button)
	mode_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	mode_button.offset_left = -228
	mode_button.offset_right = -12
	mode_button.offset_bottom = boost_button.offset_top - 8
	mode_button.offset_top = mode_button.offset_bottom - 46
	mode_button.focus_mode = Control.FOCUS_NONE
	mode_button.pressed.connect(func():
		if not mouse_flight and not docked and active_leg < 0 and highway_entry_ring() != null:
			lane_request = true
		else:
			toggle_flight_mode())
	refresh_mode_button()
	if mouse_flight:
		mount_desktop_hud(hud, test_button, tuning_button)
		update_navigation(0.0)
	else:
		hud.add_child(pilot_hud)
		pilot_hud.hide()
		pilot_hud.set_process(false)
	add_child(dev_menu)
	dev_menu.setup(self)
	dev_menu.start_from_command_line()

func mount_desktop_hud(hud: CanvasLayer, test_button: Button, tuning_button: Button) -> void:
	pilot_hud.flight = self
	hud.add_child(pilot_hud)
	hud.move_child(pilot_hud, 1)
	pilot_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.add_child(gravity_radar)
	hud.move_child(gravity_radar, 1)
	gravity_radar.setup(self)
	hud.add_child(sector_survey)
	hud.move_child(sector_survey, 0)
	sector_survey.setup(self)
	for widget in [telemetry, status, mission_hint, test_button, tuning_button, overview_button,
		hangar_button, restart_button, collision_lab_button, lock_button, nav_button,
		vent_button, boost_button, mode_button, brake_button]:
		widget.hide()

func update_desktop_input_mode() -> void:
	controls.set_firing_enabled(not tuning_panel.visible and not dev_menu.visible and not (mouse_flight and (overview_selected or pilot_hud.help_visible)))

func update_boost_display() -> void:
	var label := "Nachbrenner"
	if boost_empty:
		label = "Loslassen" if boost_charge >= BOOST_SECONDS else "Lädt"
	var shortcut := " · Shift" if mouse_flight else ""
	boost_button.text = "%s %d%%%s" % [label, roundi(100.0 * boost_charge / BOOST_SECONDS), shortcut]
	boost_button.modulate = Color.AQUAMARINE if boost_active else Color.WHITE

func afterburner_power(dt: float, braking: bool) -> float:
	var held := boost_button.button_pressed or (mouse_flight and Input.is_key_pressed(KEY_SHIFT)) or pad_held(JOY_BUTTON_LEFT_SHOULDER)
	boost_active = held and not cruise_enabled and cruise_charge_remaining <= 0.0 and active_leg < 0 and not docked and not boost_empty and not braking and not needs_calibration and player_hp > 0
	var power := 0.0
	if boost_active:
		power = minf(1.0, boost_charge / dt)
		boost_charge = maxf(0.0, boost_charge - dt)
		boost_empty = boost_charge <= 0.00001
	else:
		boost_charge = minf(BOOST_SECONDS, boost_charge + dt * BOOST_SECONDS / RECHARGE_SECONDS)
		if boost_charge >= BOOST_SECONDS and not held:
			boost_empty = false
	update_boost_display()
	return power

# The afterburner is a short burst: once released, the hull counter-thrusts
# back down to maneuver speed instead of keeping the extra speed.
func settle_after_boost(dt: float) -> void:
	if boost_active or cruise_enabled or cruise_braking or cruise_charge_remaining > 0.0 or active_leg >= 0:
		return
	var speed := velocity.length()
	if speed <= cruise_speed_mps:
		return
	var decel := reverse_force_n * brake_thrust_multiplier / (mass_kg + extra_mass())
	velocity = velocity / speed * maxf(cruise_speed_mps, speed - decel * dt)

func brake_requested() -> bool:
	return super() or brake_button.button_pressed or (mouse_flight and Input.is_physical_key_pressed(KEY_C)) \
		or (pad_active and pad_trigger(JOY_AXIS_TRIGGER_LEFT))

func cycle_route() -> void:
	if not map_waypoint_name.is_empty():
		clear_map_waypoint()
		return
	route = (route + 1) % Route.size()
	if route == Route.CONVOY and enemy_hp <= 0:
		route = Route.TEST_BUOY

func toggle_flight_mode() -> void:
	if needs_calibration or standby or active_leg >= 0 or player_hp <= 0:
		return
	if docked:
		docked = false
		impacts.bodies[ship].anchored = false
		if mouse_flight:
			launch_pointer = get_viewport().get_mouse_position()
	elif can_dock() and not mouse_flight:
		dock_ship()
	elif cruise_charge_remaining > 0.0:
		cruise_charge_remaining = 0.0
	elif cruise_enabled:
		cruise_enabled = false
		cruise_braking = true
	elif mouse_flight:
		cruise_charge_remaining = CRUISE_CHARGE_SECONDS
	else:
		cruise_enabled = true
		cruise_braking = false
	refresh_mode_button()

func pointer_in_view() -> bool:
	if overview_selected:
		return false
	if launch_pointer != Vector2.INF and not pad_active:
		if get_viewport().get_mouse_position().distance_squared_to(launch_pointer) < 64.0:
			return false
		launch_pointer = Vector2.INF
	return super()

func refresh_mode_button() -> void:
	var hint := " · X" if mouse_flight else ""
	var action := "Manöverflug" if cruise_enabled else "Cruise einschalten"
	if docked:
		action = "Abdocken"
	elif not mouse_flight and active_leg < 0 and highway_entry_ring() != null:
		action = "Highway einfädeln"
	elif cruise_charge_remaining > 0.0:
		action = "Cruise lädt %.1f s" % cruise_charge_remaining
	elif can_dock() and not mouse_flight:
		action = "Andocken"
	mode_button.text = action + hint

func fits_berth(limit: Vector2) -> bool:
	return beam_m <= limit.x and length_m <= limit.y

func assigned_berth() -> Vector3:
	return dock.position if fits_berth(INNER_SHIP_LIMIT) else dock.position + OUTER_BERTH_OFFSET

func can_dock() -> bool:
	if docked or active_leg >= 0 or needs_calibration or standby:
		return false
	var berth := assigned_berth()
	return fits_berth(OUTER_SHIP_LIMIT) and ship.position.distance_to(berth) <= maxf(10.0, length_m * 0.09) and velocity.length() <= 2.0

func dock_ship() -> void:
	impacts.clear_motion(ship)
	impacts.bodies[ship].anchored = true
	docked = true
	cruise_charge_remaining = 0.0
	cruise_enabled = false
	cruise_braking = false
	active_leg = -1
	lane_request = false
	highway_sync_remaining = 0.0
	clear_highway_flash()
	ship.position = assigned_berth()
	ship.rotation.y = 0.0
	target_heading = 0.0
	yaw_rate = 0.0
	velocity = Vector3.ZERO
	ship.velocity = Vector3.ZERO
	refresh_mode_button()

func start_test_flight() -> void:
	if test_bay.active:
		return
	if player_hp <= 0:
		restart()
	else:
		dock_ship()
	controls.clear()
	docked = false
	impacts.bodies[ship].anchored = false
	ship.position = stop_position(TEST_HUB)
	var heading := ship.position.direction_to(stop_position(1))
	target_heading = atan2(-heading.x, -heading.z)
	ship.rotation.y = target_heading
	launch_pointer = get_viewport().get_mouse_position() if mouse_flight else Vector2.INF
	clear_map_waypoint()
	route = Route.TEST_BUOY
	if overview_selected:
		toggle_overview()
	combat_zoom = FLIGHT_VIEW_METRES / camera_scale()
	update_camera()
	refresh_dock_buttons()
	update_navigation(0.0)

func open_test_bay() -> void:
	if test_bay.active:
		return
	controls.clear()
	lock_button.get_parent().hide()
	test_bay.open()

func close_test_bay() -> void:
	camera.make_current()
	update_camera()
	lock_button.get_parent().show()

func _physics_process(dt: float) -> void:
	if not test_bay.active:
		super(dt)

func move_player(dt: float) -> void:
	ship.velocity = velocity
	var state := impacts.bodies[ship]
	state.player_speed_after_hit = minf(state.player_speed_after_hit, velocity.length())
	var speed := velocity.length()
	var collided := impacts.move(ship, dt, yaw_rate)
	velocity = ship.velocity
	if collided and active_leg >= 0:
		active_leg = -1
		highway_sync_remaining = 0.0
	log_player_collision(collided, speed)

func move_piloted_ship(body: CharacterBody3D, dt: float, turn_rate: float) -> void:
	impacts.move(body, dt, turn_rate)
	velocity = ship.velocity

func _input(event: InputEvent) -> void:
	if test_bay.active or not event is InputEventMouseButton:
		return
	if tuning_panel.handle_mouse(event):
		get_viewport().set_input_as_handled()
	elif mouse_flight and overview_selected:
		if event.pressed and not pilot_hud.help_visible:
			if event.button_index == MOUSE_BUTTON_LEFT:
				select_map_site(event.position)
			elif event.button_index == MOUSE_BUTTON_RIGHT:
				set_map_waypoint("Temporärer Wegpunkt", flight_plane_point(event.position))
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if test_bay.active:
		if event is InputEventKey and event.pressed and not event.echo:
			test_bay.handle_key(event.physical_keycode)
		return
	if event is InputEventKey and event.pressed and not event.echo and tuning_panel.handle_key(event.physical_keycode):
		get_viewport().set_input_as_handled()
		return
	if mouse_flight and event is InputEventKey and event.pressed and not event.echo and dev_menu.handle_key(event.physical_keycode):
		get_viewport().set_input_as_handled()
		return
	if mouse_flight and event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE and pilot_hud.help_visible:
			pilot_hud.help_visible = not pilot_hud.help_visible
			update_desktop_input_mode()
			return
		if event.physical_keycode == KEY_ESCAPE and overview_selected:
			toggle_overview()
			return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_T:
		if event.shift_pressed:
			open_test_bay()
		else:
			start_test_flight()
		return
	if event is InputEventJoypadButton and event.pressed and handle_pad_button(event):
		pad_device = event.device
		pad_active = true
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			zoom_step(event.button_index == MOUSE_BUTTON_WHEEL_UP)
			return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_TAB:
		toggle_overview()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_X:
		toggle_flight_mode()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_Z and mouse_flight:
		maneuver_assist = not maneuver_assist
		return
	if event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode == KEY_F3 or (mouse_flight and event.physical_keycode == KEY_F)):
		if can_dock():
			dock_ship()
		else:
			lane_request = not docked
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_N:
		cycle_route()
		return
	super(event)

func zoom_step(closer: bool) -> void:
	var factor := 0.75 if closer else 1.0 / 0.75
	var target := (view_before_overview if overview_selected else combat_zoom) * factor
	combat_zoom = clamped_flight_zoom(target)
	overview_selected = false
	update_desktop_input_mode()
	refresh_overview_button()

# Xbox layout. Sticks, triggers and bumpers are polled (flight.gd, afterburner, brake);
# Y (target lock) falls through to flight.gd.
func handle_pad_button(event: InputEventJoypadButton) -> bool:
	match event.button_index:
		JOY_BUTTON_START:
			pilot_hud.help_visible = not pilot_hud.help_visible
			update_desktop_input_mode()
		JOY_BUTTON_BACK:
			toggle_overview()
		JOY_BUTTON_A:
			if can_dock():
				dock_ship()
			else:
				lane_request = not docked
		JOY_BUTTON_B:
			if pilot_hud.help_visible:
				pilot_hud.help_visible = false
				update_desktop_input_mode()
			elif overview_selected:
				toggle_overview()
			else:
				maneuver_assist = not maneuver_assist
		JOY_BUTTON_X:
			toggle_flight_mode()
		JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN:
			zoom_step(event.button_index == JOY_BUTTON_DPAD_UP)
		JOY_BUTTON_DPAD_LEFT:
			vent_heat()
		JOY_BUTTON_DPAD_RIGHT:
			cycle_route()
		_:
			return false
	return true

func combat_hint() -> String:
	if mouse_flight:
		if pad_active:
			return "L-Stick drehen · RT Schub · LT Bremse · RB Feuer · X Cruise · Start Hilfe"
		return "Maus · WASD    Loslassen bremst    X Cruise    Z Assistenz"
	return "Neigen für Schub · Stick für den Bug · Bremsen halten"

func encounter_hull() -> Dictionary:
	return Catalog.build("light_freighter", false, true)

func build_grid(_spacing: float, _cells: int, _height: float) -> void:
	pass

func build_level() -> void:
	super()
	zoom = 2.4
	add_child(escort)
	escort.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	escort.axis_lock_linear_y = true
	build_ship_visual(escort, fighter, true)
	impacts.add_ship(ship, hull)
	impacts.add_ship(enemy, opponent)
	impacts.add_ship(escort, fighter)
	escort_gun = build_weapon_mounts(escort, fighter)[0]
	add_child(dock)
	dock.position = START
	build_port()
	add_child(test_bay)
	test_bay.position = stop_position(TEST_HUB) + Vector3(-270, 0, 235)
	test_bay.closed.connect(close_test_bay)
	build_sandbox_landmarks()
	add_child(relay_run)
	relay_run.build(self)
	add_child(highway_tunnel)
	add_child(highway_view)
	sight_ranges.register(enemy, sight_ranges.FREIGHTER)
	sight_ranges.register(escort, sight_ranges.SMALL_SHIP)
	plasma_core =ring_mesh(HIGHWAY_HALF_WIDTH + 1.5, HIGHWAY_HALF_WIDTH + 5.5)
	plasma_halo = ring_mesh(HIGHWAY_HALF_WIDTH - 3.5, HIGHWAY_HALF_WIDTH + 11.0)
	for lane in range(HIGHWAYS.size()):
		var forward_leg := lane * 2
		var from := lane_entry(forward_leg)
		var to := lane_entry(forward_leg ^ 1)
		var heading := from.direction_to(to)
		var intervals := maxi(1, roundi(from.distance_to(to) / HIGHWAY_RING_SPACING))
		for ring in range(intervals + 1):
			var progress := float(ring) / intervals
			var position := from.lerp(to, progress)
			var entry := HighwayRing.new(position, lane, progress)
			highway_rings.append(entry)
			var caption: String = ""
			if ring == 0:
				caption = STOPS[lane_stop(forward_leg ^ 1)]
			elif ring == intervals:
				caption = STOPS[lane_stop(forward_leg)]
			var accent := Color.AQUAMARINE if lane == 0 and ring == 0 else Color("#58bcff")
			build_highway_ring(position, heading, caption, accent, entry)
	build_launch_guides()
	var failed_leg := stop_position(4).direction_to(stop_position(5))
	build_highway_ring(stop_position(4) + failed_leg * GATE_OFFSET, failed_leg, "Highway außer Betrieb", Color.ORANGE)
	build_highway_ring(stop_position(5) - failed_leg * GATE_OFFSET, -failed_leg, "Highway außer Betrieb", Color.ORANGE)
	for child in get_children():
		if child is MeshInstance3D:
			foreground_meshes.append(child)
	for child in dock.get_children():
		if child is MeshInstance3D:
			foreground_meshes.append(child)

func ring_mesh(inner: float, outer: float) -> TorusMesh:
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner
	mesh.outer_radius = outer
	mesh.rings = 48
	mesh.ring_segments = 8
	return mesh

func build_highway_ring(at: Vector3, heading: Vector3, caption: String, color: Color, entry: HighwayRing = null) -> void:
	var gate := Node3D.new()
	add_child(gate)
	gate.position = at
	gate.rotation.y = atan2(-heading.z, heading.x)
	if entry != null:
		entry.plasma.append(add_ring_plasma(gate, plasma_halo, color, 0.21))
		entry.plasma.append(add_ring_plasma(gate, plasma_core, color, 1.0))
	for side in [-1, 1]:
		var edge: float = side * (HIGHWAY_HALF_WIDTH + 13.0)
		block(gate, Vector3(0, 0, edge), Vector3(26, 19, 25), Color("#3d5367"))
		block(gate, Vector3(0, 10, edge + side * 2.0), Vector3(18, 5, 15), Color("#647e8e"))
		ring_pylons.append(gate.to_global(Vector3(0, 0, edge)))
		ship_light(gate, Vector3(0, 11, side * (HIGHWAY_HALF_WIDTH + 4.0)), Vector3(16, 3, 3), color)
	# Frame and lamps only up close; the plasma contour reads from far out.
	sight_ranges.register(gate, sight_ranges.RING_DETAIL)
	if entry != null:
		for part in gate.get_children():
			if part is MeshInstance3D and part.material_override == entry.plasma[1]:
				sight_ranges.register(part, sight_ranges.RING_CONTOUR)
	if caption.is_empty():
		return
	var signpost := Label3D.new()
	gate.add_child(signpost)
	signpost.position = Vector3(6, 14, 0)
	signpost.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	signpost.pixel_size = 0.32
	signpost.font_size = 36
	signpost.modulate = color
	signpost.no_depth_test = true
	signpost.text = caption
	signpost.visible = not mouse_flight

func add_ring_plasma(gate: Node3D, mesh: TorusMesh, color: Color, glow: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://highway_plasma.gdshader")
	material.set_shader_parameter("plasma_color", color)
	material.set_shader_parameter("glow", glow)
	var ring := MeshInstance3D.new()
	ring.mesh = mesh
	ring.material_override = material
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gate.add_child(ring)
	ring.rotation.z = PI / 2.0
	return material

func clear_highway_flash() -> void:
	if highway_flash != null and highway_flash.is_valid():
		highway_flash.kill()
	if flashing_ring != null:
		flashing_ring.set_pulse(0.0)
	flashing_ring = null

func flash_highway_ring(ring: HighwayRing) -> void:
	clear_highway_flash()
	flashing_ring = ring
	ring.set_pulse(1.0)
	highway_flash = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	highway_flash.tween_method(ring.set_pulse, 1.0, 0.0, HIGHWAY_FLASH_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

func build_launch_guides() -> void:
	# World-space marks give the pilot a fixed reference from the berth to the first gate.
	for distance in range(18, int(LAUNCH_GATE_OFFSET), 18):
		for side in [-1, 1]:
			var tip := block(self, START + Vector3(side * 20.0, -2.0, -distance),
				Vector3(14, 0.7, 2.4), Color("#62dfc6"))
			(tip.material_override as StandardMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			tip.rotation.y = -side * 0.62

func update_foreground_visibility() -> void:
	var probe := ship.global_position + Vector3.UP * 0.45
	var samples := PackedVector3Array([
		probe, probe + ship.global_basis.x * beam_m * 0.32,
		probe - ship.global_basis.x * beam_m * 0.32,
		probe + ship.global_basis.z * length_m * 0.36,
		probe - ship.global_basis.z * length_m * 0.36,
	])
	var ray_starts := PackedVector3Array()
	for target in samples:
		ray_starts.append(camera.project_ray_origin(camera.unproject_position(target)))

	var reach := camera.global_position.distance_to(probe) + maxf(length_m, beam_m) * 0.5
	for piece in foreground_meshes:
		var material := piece.material_override as StandardMaterial3D
		if material == null:
			continue
		var bounds := piece.get_aabb()
		var max_distance := reach + bounds.size.length() * 0.5
		var near_ship := piece.global_position.distance_squared_to(probe) <= max_distance * max_distance
		var blocking := near_ship and blocks_ship_view(piece, bounds, ray_starts, samples)
		if blocking and not faded_meshes.has(piece):
			var translucent := material.duplicate() as StandardMaterial3D
			translucent.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			var color := translucent.albedo_color
			color.a *= 0.13
			translucent.albedo_color = color
			faded_meshes[piece] = material
			piece.material_override = translucent
		elif not blocking and faded_meshes.has(piece):
			piece.material_override = faded_meshes[piece]
			faded_meshes.erase(piece)

func blocks_ship_view(piece: MeshInstance3D, bounds: AABB, ray_starts: PackedVector3Array, samples: PackedVector3Array) -> bool:
	var to_local_space := piece.global_transform.affine_inverse()
	for index in range(samples.size()):
		var start := to_local_space * ray_starts[index]
		var finish := to_local_space * samples[index]
		if bounds.has_point(start) or bounds.intersects_segment(start, finish) != null:
			return true
	return false

func build_port() -> void:
	block(dock, Vector3(80, 7, 455), Vector3(1550, 190, 160), Color("#394e60")).create_trimesh_collision()
	block(dock, Vector3(0, 6, 248), Vector3(105, 54, 350), Color("#62768a")).create_trimesh_collision()
	for side in [-1, 1]:
		var x: float = side * (INNER_DOCK_SIZE.x * 0.5 + 6.0)
		var wall := block(dock, Vector3(x, 0, 0), Vector3(12, 16, INNER_DOCK_SIZE.y), Color("#495e71"))
		wall.create_trimesh_collision()
		ship_light(dock, Vector3(side * (INNER_DOCK_SIZE.x * 0.5 - 1.0), 2, 0),
			Vector3(1.0, 0.4, INNER_DOCK_SIZE.y - 6.0), Color.AQUAMARINE)
	var back_wall := block(dock, Vector3(0, 0, INNER_DOCK_SIZE.y * 0.5 + 5.0),
		Vector3(INNER_DOCK_SIZE.x + 24.0, 17, 10), Color("#43566a"))
	back_wall.create_trimesh_collision()
	block(dock, Vector3(0, -7, 0), Vector3(INNER_DOCK_SIZE.x, 3, INNER_DOCK_SIZE.y), Color("#26374b"))
	var outer := OUTER_BERTH_OFFSET
	block(dock, Vector3(182, -11, 45), Vector3(356, 16, 38), Color("#536b80")).create_trimesh_collision()
	block(dock, outer + Vector3(-77, -5, 0), Vector3(26, 18, OUTER_DOCK_SIZE.y), Color("#354958")).create_trimesh_collision()
	for index in range(5):
		var tug_point := outer + Vector3(-59, -6, -150.0 + 75.0 * index)
		block(dock, tug_point, Vector3(15, 11, 18), Color.STEEL_BLUE)
		ship_light(dock, tug_point + Vector3(6, 5.6, 0), Vector3(2, 0.4, 14), Color.GOLD)

func build_sandbox_landmarks() -> void:
	asteroid_station = stop_position(2)
	wreck_field = asteroid_station + Vector3(610, 0, 820)
	build_test_range()
	for stop in [1, 3, 4, 5]:
		var position := stop_position(stop)
		block(self, position, Vector3(76, 25, 30), Color("#42576d")).create_trimesh_collision()
		var beacon := Color.AQUAMARINE if stop < 5 else Color.ORANGE
		ship_light(self, position + Vector3.UP * 14, Vector3(60, 2, 6), beacon)
		var signpost := Label3D.new()
		add_child(signpost)
		signpost.position = position + Vector3(0, 20, 38)
		signpost.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		signpost.pixel_size = 0.08
		signpost.text = STOPS[stop]
		signpost.visible = not mouse_flight
	var rng := RandomNumberGenerator.new()
	rng.seed = 541
	build_asteroid(asteroid_station + Vector3(150, 0, 305), 50.0, false, 1.6)
	build_asteroid(asteroid_station + Vector3(380, 0, -260), 34.0, false, 0.4)
	for row in range(4):
		for column in range(6):
			var scatter := Vector3((column - 2.5) * 53.0, 0, 160.0 + row * 55.0)
			scatter += Vector3(rng.randf_range(-4, 4), 0, rng.randf_range(-4, 4))
			build_asteroid(asteroid_station + Vector3(720, 0, 100) + scatter,
				rng.randf_range(3.0, 8.0), true, rng.randf_range(0, TAU))
	for index in range(3):
		build_asteroid(dock.position + Vector3(-480 - index * 36, 0, -105.0 - 20.0 * index),
			5.0 + index * 1.5, true, 0.7 * index)
	block(self, asteroid_station + Vector3.UP * 1.1 * zoom, Vector3(8, 3, 5) * zoom, Color.STEEL_BLUE).create_trimesh_collision()
	block(self, asteroid_station + Vector3(0, 3.0, 0) * zoom, Vector3(2, 1, 4) * zoom, Color.AQUAMARINE)
	for index in range(12):
		var scatter := Vector3(rng.randf_range(-11, 11), rng.randf_range(-1, 1), rng.randf_range(-12, 12))
		var size := rng.randf_range(0.65, 3)
		var wreck := block(self, wreck_field + scatter * zoom, Vector3(size * 0.65, 0.35, size * 1.6) * zoom, Color("#94684e"))
		wreck.rotate_y(rng.randf_range(0.0, TAU))

func build_test_range() -> void:
	var start := stop_position(TEST_HUB)
	build_test_buoy(start, "A · Start")
	build_test_buoy(start + TEST_BUOY_OFFSET, "B · Wendepunkt")
	var across := TEST_BUOY_OFFSET.normalized().cross(Vector3.UP)
	for fraction in [0.20, 0.46, 0.73]:
		var center: Vector3 = start + TEST_BUOY_OFFSET * fraction
		for side in [-1, 1]:
			ship_light(self, center + across * (85.0 * side) + Vector3.DOWN * 5.0,
				Vector3(6, 2, 6), Color("#579991"))

func build_test_buoy(at: Vector3, caption: String) -> void:
	# The gap between the lights is the fly-through reference point.
	for side in [-1, 1]:
		var post := at + Vector3(side * 28, -5, 0)
		block(self, post, Vector3(9, 8, 18), Color("#42576d"))
		ship_light(self, post + Vector3.UP * 5, Vector3(10, 4, 19), Color.AQUAMARINE)
	var signpost := Label3D.new()
	add_child(signpost)
	signpost.position = at + Vector3(0, 7, -15)
	signpost.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	signpost.pixel_size = 0.30
	signpost.font_size = 34
	signpost.modulate = Color.AQUAMARINE
	signpost.text = caption
	signpost.visible = not mouse_flight

func build_asteroid(at: Vector3, radius: float, moving: bool, bearing: float) -> void:
	var body: PhysicsBody3D
	if moving:
		var asteroid := CharacterBody3D.new()
		asteroid.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
		asteroid.axis_lock_linear_y = true
		body = asteroid
		movable_rocks.append(asteroid)
		var mass := ASTEROID_DENSITY * 4.0 / 3.0 * PI * radius ** 3
		impacts.add_asteroid(asteroid, mass, radius)
	else:
		body = StaticBody3D.new()
	add_child(body)
	body.position = at
	body.rotation.y = bearing
	sensor_asteroids.append(body)
	body.set_meta("radius", radius)
	if moving:
		rock_origins.append(body.transform)

	var collider := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = radius
	collider.shape = shape
	body.add_child(collider)
	var mesh := MeshInstance3D.new()
	var stone := SphereMesh.new()
	stone.radius = radius
	stone.height = radius * 2.0
	stone.radial_segments = 10
	stone.rings = 5
	mesh.mesh = stone
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#936a50") if moving else Color("#67564e")
	mesh.material_override = material
	body.add_child(mesh)
	foreground_meshes.append(mesh)
	if moving:
		var facet := block(body, Vector3(radius * 0.24, radius * 0.92, radius * 0.12),
			Vector3(radius * 0.42, radius * 0.07, radius * 0.22), Color("#543e34"))
		foreground_meshes.append(facet)

func stop_position(stop: int) -> Vector3:
	return START + STOP_OFFSETS[stop]

func lane_stop(entry: int) -> int:
	# Each link has two numbered entries, one at either end.
	var link := HIGHWAYS[entry >> 1]
	return link.x if entry % 2 == 0 else link.y

func lane_entry(entry: int) -> Vector3:
	var stop := lane_stop(entry)
	var position := stop_position(stop)
	var gate_offset := LAUNCH_GATE_OFFSET if entry == 0 else GATE_OFFSET
	if stop == TEST_HUB:
		gate_offset = TEST_GATE_OFFSET
	return position + position.direction_to(stop_position(lane_stop(entry ^ 1))) * gate_offset

func lane_heading(leg: int) -> Vector3:
	return lane_entry(leg).direction_to(lane_entry(leg ^ 1))

func inside_highway_ring(ring: HighwayRing) -> bool:
	var heading := lane_heading(ring.lane * 2)
	var approach := ship.position - ring.position
	var along := approach.dot(heading)
	var across := approach - heading * along
	return absf(along) <= GATE_ACTIVATION_DISTANCE and across.length() + beam_m * 0.5 <= HIGHWAY_HALF_WIDTH

func ring_leg(ring: HighwayRing, direction: Vector3) -> int:
	var forward_leg := ring.lane * 2
	var dot := direction.dot(lane_heading(forward_leg))
	if absf(dot) < HIGHWAY_ENTRY_ALIGNMENT:
		return -1
	if dot >= 0.0:
		return forward_leg if ring.progress < 1.0 else -1
	return forward_leg ^ 1 if ring.progress > 0.0 else -1

func nearest_ring() -> int:
	var closest := -1
	var distance_squared := INF
	for index in range(highway_rings.size()):
		var distance := ship.position.distance_squared_to(highway_rings[index].position)
		if distance < distance_squared:
			closest = index
			distance_squared = distance
	return closest

func highway_entry_ring() -> HighwayRing:
	var closest_distance := INF
	var result: HighwayRing
	for ring in highway_rings:
		if not inside_highway_ring(ring) or ring_leg(ring, -ship.basis.z) < 0:
			continue
		var distance := ship.position.distance_squared_to(ring.position)
		if distance < closest_distance:
			closest_distance = distance
			result = ring
	return result

func flight_speed_limit() -> float:
	if active_leg >= 0:
		return HIGHWAY_SPEED
	var powered_limit := travel_speed() if cruise_enabled or cruise_braking else super()
	return maxf(powered_limit, impacts.bodies[ship].player_speed_after_hit)

func thrust_is_ship_relative() -> bool:
	return cruise_enabled or super()

func powered_speed_limit(boost: float) -> float:
	return travel_speed() if cruise_enabled else super(boost)

# Dust brightness anchored to the tuned speeds, so each flight mode has its
# own look: maneuver 40 %, boost 60 %, cruise 70 %, full on the highway.
const DUST_GLOW_MANEUVER := 0.4
const DUST_GLOW_BOOST := 0.6
const DUST_GLOW_CRUISE := 0.7

func dust_glow(speed: float) -> float:
	var anchors := [Vector2(0.0, 0.0), Vector2(cruise_speed_mps, DUST_GLOW_MANEUVER),
		Vector2(max_speed_mps, DUST_GLOW_BOOST), Vector2(cruise_travel_speed, DUST_GLOW_CRUISE),
		Vector2(HIGHWAY_SPEED, 1.0)]
	anchors.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var previous: Vector2 = anchors[0]
	for anchor: Vector2 in anchors:
		if speed <= anchor.x:
			if anchor.x <= previous.x:
				return anchor.y
			return lerpf(previous.y, anchor.y, (speed - previous.x) / (anchor.x - previous.x))
		previous = anchor
	return 1.0

func travel_speed() -> float:
	return cruise_travel_speed

func assisted_translation(translation: Vector2, dt: float) -> Vector2:
	if not mouse_flight or not maneuver_assist or cruise_enabled or active_leg >= 0 or player_hp <= 0:
		return translation
	# Each axis aims for its own speed. Releasing it requests counterthrust;
	# the hull's mass and available nozzles still determine the stopping distance.
	var local_velocity := ship.basis.inverse() * velocity
	var desired := translation.limit_length() * cruise_speed_mps
	desired.x *= 0.65
	if desired.y < 0.0:
		desired.y *= 0.65
	var error := desired - Vector2(local_velocity.x, -local_velocity.z)
	var response := 1.0 / dt if error.length_squared() < 0.01 else MANEUVER_RESPONSE
	var acceleration := error * response
	var flight_mass := mass_kg + extra_mass()
	var axial_force := thrust_n if acceleration.y >= 0.0 else reverse_force_n
	return Vector2(
		clampf(acceleration.x * flight_mass / lateral_force_n, -1.0, 1.0),
		clampf(acceleration.y * flight_mass / axial_force, -1.0, 1.0))

func advance_flight(dt: float, translation: Vector2, braking := false, turn_limit := deg_to_rad(max_turn_deg)) -> Vector3:
	if docked:
		return Vector3.ZERO
	if cruise_charge_remaining > 0.0:
		if braking or translation.y < -0.15 or needs_calibration or player_hp <= 0:
			cruise_charge_remaining = 0.0
		else:
			cruise_charge_remaining = maxf(0.0, cruise_charge_remaining - dt)
			if cruise_charge_remaining <= 0.0:
				cruise_enabled = true
				cruise_braking = false
	if cruise_enabled and (braking or translation.y < -0.15):
		cruise_enabled = false
		cruise_braking = true
		refresh_mode_button()
	if cruise_braking and velocity.length() <= cruise_speed_mps:
		cruise_braking = false
	if cruise_enabled:
		translation = Vector2(translation.x * CRUISE_STRAFE, CRUISE_THRUST)
		turn_limit *= CRUISE_TURN
	if active_leg >= 0 and not braking:
		var heading := lane_heading(active_leg)
		target_heading = atan2(-heading.x, -heading.z)
		translation = Vector2.ZERO
	var normal_braking := brake_thrust_multiplier
	if cruise_braking:
		brake_thrust_multiplier *= CRUISE_BRAKE / 1.25
	# Without any thrust input the ship holds still: the nozzles brake it to a stop.
	var idle_brake := mouse_flight and translation.is_zero_approx() and not cruise_enabled \
		and cruise_charge_remaining <= 0.0 and active_leg < 0 and player_hp > 0
	var force := super(dt, translation, braking or cruise_braking or idle_brake, turn_limit)
	brake_thrust_multiplier = normal_braking
	settle_after_boost(dt)
	var requested := lane_request
	lane_request = false
	if braking or needs_calibration or player_hp <= 0:
		active_leg = -1
		highway_sync_remaining = 0.0
		return force
	if active_leg < 0:
		if not requested:
			return force
		var ring := highway_entry_ring()
		if ring == null:
			return force
		active_leg = ring_leg(ring, -ship.basis.z)
		highway_sync_remaining = HIGHWAY_SYNC_SECONDS
		flash_highway_ring(ring)
		if route == Route.TEST_BUOY:
			route = Route.HIGHWAY
		cruise_charge_remaining = 0.0
		cruise_enabled = false
		cruise_braking = false
		refresh_mode_button()
		lane_speed = maxf(velocity.dot(lane_heading(active_leg)), 0.0)
	var exit := lane_entry(active_leg ^ 1)
	var forward := lane_heading(active_leg)
	var remaining := (exit - ship.position).dot(forward)
	var lateral_offset := ship.position - (exit - forward * remaining)
	if remaining <= 0.0 or lateral_offset.length() > HIGHWAY_HALF_WIDTH:
		active_leg = -1
		highway_sync_remaining = 0.0
		velocity = velocity.limit_length(highway_exit_speed())
		return force
	var slow_down_speed := sqrt(highway_exit_speed() ** 2 + 2.0 * HIGHWAY_ACCELERATION * remaining)
	var target_speed := minf(HIGHWAY_SPEED, slow_down_speed)
	var sync_time := minf(dt, highway_sync_remaining)
	highway_sync_remaining -= sync_time
	var speed_step := HIGHWAY_LAUNCH_ACCELERATION * (dt - sync_time) if lane_speed < target_speed else HIGHWAY_ACCELERATION * dt
	lane_speed = move_toward(lane_speed, target_speed, speed_step)
	# Ease toward the route centre so a ship near the edge is not jerked sideways.
	var correction := velocity.slide(forward).move_toward((-lateral_offset * 3.0).limit_length(52.0), HIGHWAY_ACCELERATION * dt)
	velocity = (forward * lane_speed + correction).limit_length(HIGHWAY_SPEED)
	return force

func highway_exit_speed() -> float:
	return minf(HIGHWAY_EXIT_SPEED, cruise_speed_mps)

func draw_overview_markers() -> void:
	if camera.size < 720.0 or (mouse_flight and not overview_selected):
		return
	var screen := sector_map_bounds()
	var font := ThemeDB.fallback_font
	var color := Color("#acf0ff")
	var player_pixel := camera.unproject_position(ship.position)
	var nose := screen_motion(-ship.basis.z).normalized()
	var wing := nose.orthogonal() * 6.0
	controls.draw_colored_polygon(PackedVector2Array([player_pixel + nose * 10.0,
		player_pixel - nose * 6.0 + wing, player_pixel - nose * 6.0 - wing]), Color.WHITE)
	if overview_selected:
		for lane in range(HIGHWAYS.size()):
			var start := camera.unproject_position(lane_entry(lane * 2))
			var finish := camera.unproject_position(lane_entry(lane * 2 + 1))
			var highlighted := active_leg >= 0 and (active_leg >> 1) == lane
			var lane_color := Color(0.30, 0.88, 0.85, 0.95 if highlighted else 0.62)
			controls.draw_line(start, finish, lane_color, 2.0, true)
		for ring in highway_rings:
			var point := camera.unproject_position(ring.position)
			if screen.has_point(point):
				controls.draw_arc(point, 3.2, 0.0, TAU, 12, Color.SKY_BLUE, 1.3, true)
		var depot := camera.unproject_position(stop_position(4))
		var east_gate := camera.unproject_position(stop_position(5))
		controls.draw_dashed_line(depot, east_gate, Color.SANDY_BROWN, 1.6, 8.0, true, true)
		var wreck := camera.unproject_position(wreck_field)
		controls.draw_circle(wreck, 22.0, Color(0.8, 0.53, 0.22, 0.15), true, -1.0, true)
	if overview_selected and not pilot_hud.destination_name.is_empty():
		var marker := camera.unproject_position(pilot_hud.destination)
		controls.draw_dashed_line(player_pixel, marker, Color("#6ed0df78"), 1.0, 7.0, true, true)
		controls.draw_arc(marker, 8.0, 0.0, TAU, 24, Color("#abf4ff"), 1.6, true)
	for site in sector_map_sites():
		var point: Vector2 = site.pixel
		var text_at: Vector2 = site.label_at
		controls.draw_circle(point, 4.0, color)
		controls.draw_string_outline(font, text_at, site.name, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, 4, Color("#0c1726"))
		controls.draw_string(font, text_at, site.name, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, color)

func sector_map_bounds() -> Rect2:
	return Rect2(Vector2(22, 38), controls.size - Vector2(44, 118))

func sector_map_sites() -> Array[Dictionary]:
	var screen := sector_map_bounds()
	var sites: Array[Dictionary] = []
	var points: Array[Vector3] = []
	for stop in range(STOPS.size()):
		points.append(stop_position(stop))
	points.append_array([wreck_field, relay_run.landmark, relay_run.waystation, stop_position(TEST_HUB) + TEST_BUOY_OFFSET, enemy.position])
	var labels := STOPS + ["Wrackfeld", "Kreuzerwrack", relay_run.WAYSTATION_NAME, "Boje B", "Konvoi"]
	var drawn_labels: Array[Vector2] = []
	for index in range(points.size()):
		if index == points.size() - 1 and not combat_active():
			continue
		var point := camera.unproject_position(points[index])
		if not screen.has_point(point):
			continue
		var text_at := point + Vector2(10.0, 5.0)
		for used in drawn_labels:
			if absf(used.x - text_at.x) < 112.0 and absf(used.y - text_at.y) < 16.0:
				text_at.y = used.y + 16.0
		drawn_labels.append(text_at)
		sites.append({"name": labels[index], "position": points[index], "pixel": point,
			"label_at": text_at, "body": enemy if index == points.size() - 1 else null})
	return sites

func select_map_site(click: Vector2) -> void:
	var best := {}
	var best_score := INF
	for site in sector_map_sites():
		var label_size := ThemeDB.fallback_font.get_string_size(site.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
		var label_rect := Rect2(site.label_at - Vector2(0, 13), Vector2(label_size.x, 18))
		var distance := click.distance_squared_to(site.pixel)
		var score := 0.0 if label_rect.has_point(click) else distance
		if score <= 14.0 ** 2 and score < best_score:
			best = site
			best_score = score
	if not best.is_empty():
		set_map_waypoint(best.name, best.position, best.body)
		return
	var closest: HighwayRing
	var radius_squared := 10.0 ** 2
	for ring in highway_rings:
		var distance := camera.unproject_position(ring.position).distance_squared_to(click)
		if distance < radius_squared:
			radius_squared = distance
			closest = ring
	if closest != null:
		set_map_waypoint("Plasmaring", closest.position)

func set_map_waypoint(title: String, position: Vector3, body: Node3D = null) -> void:
	map_waypoint_name = title
	map_waypoint_position = position
	map_waypoint_body = body
	update_map_readout()
	controls.queue_redraw()

func update_map_readout() -> void:
	if map_waypoint_name.is_empty():
		return
	if is_instance_valid(map_waypoint_body) and map_waypoint_body.visible:
		map_waypoint_position = map_waypoint_body.position
	pilot_hud.destination = map_waypoint_position
	pilot_hud.destination_name = map_waypoint_name

func clear_map_waypoint() -> void:
	map_waypoint_name = ""
	map_waypoint_body = null

func update_freighter(dt: float, offset: Vector3) -> void:
	var convoy_track := [stop_position(1) + Vector3(150, 0, 145),
		stop_position(2) + Vector3(-175, 0, -150), stop_position(1) + Vector3(-145, 0, 155),
		dock.position + Vector3(145, 0, -420)]
	if enemy.position.distance_to(convoy_track[convoy_leg]) < 22.0:
		convoy_leg = (convoy_leg + 1) % convoy_track.size()
	escape_point = convoy_track[convoy_leg]
	var course := enemy.position.direction_to(escape_point)
	steer_enemy(dt, course, course * float(opponent.cruise))
	if convoy_attacked:
		update_freighter_turret(dt, offset)

func formation_point() -> Vector3:
	return enemy.to_global(Vector3(opponent.beam * 0.9, 0, opponent.length * 0.6))

func reset_level() -> void:
	clear_map_waypoint()
	for body in [ship, enemy, escort]:
		impacts.clear_motion(body)
	for index in range(movable_rocks.size()):
		var rock := movable_rocks[index]
		rock.transform = rock_origins[index]
		impacts.clear_motion(rock)
	boost_charge = BOOST_SECONDS
	boost_empty = false
	boost_active = false
	update_boost_display()
	encounter_finished = false
	repair_credit = 0.0
	route = Route.HIGHWAY
	dock_ship()
	convoy_attacked = false
	active_leg = -1
	lane_request = false
	convoy_leg = 0
	relay_run.reset()
	travel_camera.reset()
	highway_tunnel.reset()
	highway_view.reset()
	gravity_radar.sources.clear()
	enemy.collision_layer = 1
	enemy.collision_mask = 1
	escort_systems = CombatSystems.new()
	order = Order.GUARD
	escort_hp = FIGHTER_HP
	escort_turn = 0
	cooldown = 2
	under_fire = false
	pursuit_time = 0
	super()
	maneuver_timer = 5.0
	enemy.position = dock.position + Vector3(145, 0, -570)
	escape_point = stop_position(1) + Vector3(150, 0, 145)
	enemy.look_at(escape_point)
	escort.position = formation_point()
	escort.rotation = enemy.rotation
	escort.velocity = Vector3.ZERO
	escort.collision_layer = 1
	escort.collision_mask = 1
	escort.show()
	refresh_status()

func projectile_target(start: Vector3, end: Vector3, hostile: bool) -> Node3D:
	var target := super(start, end, hostile)
	if hostile or escort_hp <= 0:
		return target
	var distance := hit_distance(escort, fighter, start, end)
	if distance < INF and (target == null or distance < hit_distance(enemy, opponent, start, end)):
		return escort
	return target

func combat_platform(body: Node3D) -> Dictionary:
	return fighter if body == escort else super(body)

func systems_for(body: Node3D) -> CombatSystems:
	return escort_systems if body == escort else super(body)

func register_hit(target: Node3D, start: Vector3, end: Vector3) -> void:
	if target != ship:
		under_fire = true
		convoy_attacked = true
	super(target, start, end)

func damage_target(target: Node3D) -> void:
	if target != escort:
		super(target)
		return
	escort_hp = maxi(0, escort_hp - GUN_DAMAGE)
	if escort_hp == 0:
		escort.hide()
		escort.collision_layer = 0
		escort.collision_mask = 0

func update_pilot(dt: float) -> void:
	super(dt)
	if escort_hp <= 0 or escaped:
		return
	escort_systems.tick(dt, 10.0)
	var from_freighter := observed_position - enemy.position
	var to_player := observed_position - escort.position
	var station := formation_point() - escort.position
	var gap := escort.position.distance_to(enemy.position)
	cooldown -= dt
	match order:
		Order.GUARD:
			if convoy_attacked and (from_freighter.length() < 7 * zoom or under_fire):
				order = Order.CHASE
				pursuit_time = 0
				cooldown = 3.0
		Order.CHASE:
			pursuit_time += dt
			if escort_systems.heat >= 70.0 or gap > 12 * zoom or (pursuit_time > 3 and from_freighter.length() > 22 * zoom):
				order = Order.RETURN
		Order.RETURN:
			if station.length() < 2.5 * zoom and escort_systems.ready() and escort_systems.heat < 40.0:
				order = Order.GUARD
	defend(escort, escort_systems, to_player, order == Order.RETURN)
	under_fire = false
	var desired := enemy.velocity + station
	var heading := desired.normalized()
	if order == Order.CHASE:
		var aim := to_player + observed_velocity * minf(0.65, to_player.length() / (ENEMY_SHOT_SPEED * zoom))
		heading = aim.normalized()
		desired = to_player.normalized() * clampf(to_player.length() - 4 * zoom, -3, fighter.max_speed)
		if escort_systems.ready() and cooldown <= 0 and to_player.length() < 13 * zoom and (-escort.basis.z).dot(heading) > 0.98:
			launch(escort_gun, escort_gun.get_meta("muzzle"), true)
			escort_systems.add_heat(7.0)
			cooldown = 2.6
	escort_turn = steer_ship(escort, fighter, escort_turn, dt, heading, desired)

func update_turrets(dt: float) -> void:
	if docked:
		ring.hide()
		return
	super(dt)

func draw_ring() -> void:
	if not mouse_flight:
		super()
		return
	if overview_selected:
		return
	draw_systems(ship, hull, player_systems, false)
	for contact in targets():
		draw_systems(contact, combat_platform(contact), systems_for(contact), false)

func fire() -> void:
	if tuning_panel.visible or (mouse_flight and (overview_selected or pilot_hud.help_visible)):
		return
	if not docked and not test_bay.active:
		if mouse_flight and (cruise_enabled or cruise_charge_remaining > 0.0):
			return
		super()

func update_level(dt: float) -> void:
	if not standby and not needs_calibration:
		for rock in movable_rocks:
			impacts.move(rock, dt)
		relay_run.tick(dt)
		velocity = ship.velocity
	lock_button.visible = not mouse_flight and not docked and combat_active()
	refresh_dock_buttons()
	if player_hp == 0:
		controls.hide_recovery_target()
		super(dt)
		mission_hint.text = "Neustart für einen neuen Flug am Frachthafen"
		return
	if standby or needs_calibration:
		refresh_system_buttons()
		controls.hide_recovery_target()
		return
	if combat_active():
		super(dt)
	else:
		if not encounter_finished:
			encounter_finished = true
			enemy.hide()
			enemy.collision_layer = 0
			enemy.collision_mask = 0
			locked = null
			lock_button.hide()
			for shot in shots:
				shot.queue_free()
			shots.clear()
			refresh_system_buttons()
		if escort.visible:
			var course := escape_point - escort.position
			if course.length() <= fighter.length:
				escort.hide()
				escort.collision_layer = 0
				escort.collision_mask = 0
			else:
				escort_turn = steer_ship(escort, fighter, escort_turn, dt, course.normalized(), course.normalized() * float(fighter.cruise))
		status.text = "Freier Flug  ·  %s  ·  Hülle %d/%d" % ["Konvoi entkommen" if escaped else "Frachter zerstört", player_hp, MAX_HP]
		mission_hint.text = combat_hint()
		telemetry.text = ""
	update_navigation(dt)

func refresh_dock_buttons() -> void:
	if mouse_flight:
		return
	nav_button.visible = not docked
	vent_button.visible = not docked
	mode_button.visible = active_leg < 0
	boost_button.visible = not docked and active_leg < 0
	collision_lab_button.visible = not docked and active_leg < 0 and ship.position.distance_squared_to(stop_position(TEST_HUB)) <= 850.0 ** 2

func update_navigation(dt: float) -> void:
	controls.queue_redraw()
	if docked:
		status.text = "%s  ·  %s  ·  %.0f m" % ["Solarhafen · Innendock" if fits_berth(INNER_SHIP_LIMIT) else "Solarhafen · Außenanleger", hull.name, hull.length]
		repair_credit += 18.0 * dt
		player_hp = mini(MAX_HP, player_hp + floori(repair_credit))
		repair_credit = fmod(repair_credit, 1.0)
		mission_hint.text = "X Abdocken · W zum grünen Ring · F einfädeln" if mouse_flight else "Abdocken und den grünen Baken zum Highway folgen"
		pilot_hud.destination = lane_entry(0)
		pilot_hud.destination_name = "Ring zur Relaisstation"
		pilot_hud.navigation_note = "Abdocken · X" if mouse_flight else "Abdocken"
		pilot_hud.mode = "ANGEDOCKT"
		update_map_readout()
		telemetry.text = ""
		controls.hide_recovery_target()
		return
	if route == Route.CONVOY and enemy_hp <= 0:
		route = Route.HIGHWAY
	var ready_ring := highway_entry_ring() if active_leg < 0 else null
	var ring := ready_ring if ready_ring != null else highway_rings[nearest_ring()]
	var aimed_leg := ring_leg(ring, -ship.basis.z)
	var fallback_leg := ring.lane * 2 + (1 if ring.progress >= 1.0 else 0)
	var leg := active_leg if active_leg >= 0 else (aimed_leg if aimed_leg >= 0 else fallback_leg)
	var next := lane_stop(leg ^ 1)
	var waypoint := ring.position if active_leg < 0 else lane_entry(leg ^ 1)
	var destination: Vector3 = [waypoint, assigned_berth(), asteroid_station, wreck_field,
		relay_run.approach_point, stop_position(4), stop_position(3), stop_position(5), enemy.position,
		stop_position(TEST_HUB) + TEST_BUOY_OFFSET][route]
	var label: String = ["Plasmaring · Richtung %s" % STOPS[next],
		"Solarhafen · Innendock" if fits_berth(INNER_SHIP_LIMIT) else "Solarhafen · Außenanleger",
		"Asteroidenstation", "Scannerkontakt · Wrackfeld", "Relaisstation · Anflugbake", "Kühlmitteldepot",
		"Sprungtor Nord", "Sperrtor Ost · Cruise", "Konvoi", "Testbucht · Boje B"][route]
	pilot_hud.destination = waypoint if active_leg >= 0 else destination
	pilot_hud.destination_name = "Ausfahrt · %s" % STOPS[next] if active_leg >= 0 else label
	pilot_hud.navigation_note = "F einfädeln" if ready_ring != null and mouse_flight else ""
	update_map_readout()
	var distance := ship.position.distance_to(destination)
	if mouse_flight:
		controls.hide_recovery_target()
	else:
		controls.show_recovery_target(camera.unproject_position(destination), Vector2.ZERO, Color.AQUAMARINE, false)
	var range_text := "%.1f km" % (distance / 1000.0) if distance >= 1000.0 else "%.0f m" % distance
	var nav_status := "%s  %s" % [label, range_text]
	refresh_mode_button()
	if route == Route.TEST_BUOY:
		status.text = "Testbucht · Freiflug"
		telemetry.text = ""
		if distance <= 65.0:
			nav_status = "Boje B erreicht"
		mission_hint.text = "Maus und WASD · N Highway als Ziel · X Cruise" if mouse_flight else "Freiflug · Route zum Highway wählen"
	if can_dock():
		nav_status = "Andocken · F" if mouse_flight else "Andocken · X"
	elif route == Route.PORT and ship.position.distance_to(dock.position) < 70.0 and not fits_berth(INNER_SHIP_LIMIT):
		nav_status = "Rumpf zu groß fürs Innendock · Außenanleger %.0f m" % distance
	elif active_leg >= 0:
		status.text = "HIGHWAY  ·  %s" % STOPS[next] if mouse_flight else "HIGHWAY  ·  %s  ·  %.0f m/s" % [STOPS[next], velocity.length()]
		if highway_sync_remaining > 0.0:
			mission_hint.text = "Ring koppelt an"
		else:
			mission_hint.text = "C · Highway verlassen" if mouse_flight else "Bremsen · Highway verlassen"
		nav_status = "%.1f km bis zur Ausfahrt" % (ship.position.distance_to(waypoint) / 1000.0)
		telemetry.text = ""
	if active_leg < 0 and mouse_flight:
		if ready_ring != null:
			mission_hint.text = "F einfädeln · Richtung %s" % STOPS[next]
		elif route == Route.HIGHWAY:
			if inside_highway_ring(ring):
				mission_hint.text = "Bug entlang des Highways ausrichten"
			elif ring.lane == 0 and ring.progress == 0.0:
				mission_hint.text = "W bis zum Plasmaring · Ausrichten · F"
	if not telemetry.text.is_empty():
		telemetry.text += "\n"
	var mode := "Manöverflug"
	if cruise_enabled:
		mode = "Cruise"
	elif cruise_charge_remaining > 0.0:
		mode = "Cruise lädt"
	elif cruise_braking:
		mode = "Cruise wird abgebremst"
	elif mouse_flight:
		mode = "Assistenz an" if maneuver_assist else "Direktschub"
	if active_leg >= 0:
		telemetry.text = nav_status
	else:
		telemetry.text += "%s  ·  %s  ·  %.1f m/s" % [nav_status, mode, velocity.length()]
	var scanner_distance := ship.position.distance_to(wreck_field)
	if scanner_distance <= SCANNER_IDENTIFY_RANGE:
		telemetry.text += "\nScanner · Trümmerfeld identifiziert"
		pilot_hud.navigation_note = "Trümmerfeld identifiziert"
	elif scanner_distance <= SCANNER_RANGE and route != Route.WRECK_FIELD:
		var shortcut := " · Route mit N wechseln" if mouse_flight else " · Ziel über Route wählen"
		telemetry.text += "\nScannerkontakt · %.0f m%s" % [scanner_distance, shortcut]
		if pilot_hud.navigation_note.is_empty():
			pilot_hud.navigation_note = "Scannerkontakt · %.0f m" % scanner_distance
	if relay_run.landmark_on_sensor(ship.position):
		var wreck_range := ship.position.distance_to(relay_run.landmark)
		telemetry.text += "\nSensorkontakt · Kreuzerwrack %.1f km" % (wreck_range / 1000.0)
		if pilot_hud.navigation_note.is_empty():
			pilot_hud.navigation_note = "Sensorkontakt · Kreuzerwrack %.1f km" % (wreck_range / 1000.0)
	# Off the highway only: the quiet highway stretch gets no new text.
	if active_leg < 0 and relay_run.waystation_on_sensor(ship.position):
		var station_range := ship.position.distance_to(relay_run.waystation)
		telemetry.text += "\nSensorkontakt · %s %.1f km" % [relay_run.WAYSTATION_NAME, station_range / 1000.0]
		if pilot_hud.navigation_note.is_empty():
			pilot_hud.navigation_note = "%s · %.1f km" % [relay_run.WAYSTATION_NAME, station_range / 1000.0]
	pilot_hud.mode ="HIGHWAY" if active_leg >= 0 else mode.to_upper()
	if mouse_flight and active_leg < 0 and route != Route.TEST_BUOY:
		status.text = "SONNENSAUM · %s" % ("FREIFLUG" if not convoy_attacked else "GEFECHT")

func refresh_status() -> void:
	var orders := ["in Formation", "verfolgt dich", "kehrt zum Frachter zurück"]
	var label := "ausgeschaltet" if escort_hp == 0 else String(orders[order])
	status.text = "Offene Welt  ·  Hülle %d/%d  ·  Frachter %d/%d  ·  Eskorte %d/%d" % [player_hp, MAX_HP, enemy_hp, enemy_max_hp(), escort_hp, FIGHTER_HP]
	mission_hint.text = combat_hint()
	telemetry.text = "Begleitjäger %s  ·  Ziel %s  ·  M1 / F Feuer\n" % [label, target_name(locked) if locked != null else "keins"]
	telemetry.text += "Frachter %.0f m  ·  Nächster Knoten in %.0f m" % [ship.position.distance_to(enemy.position), enemy.position.distance_to(escape_point)]

func targets() -> Array[Node3D]:
	var contacts: Array[Node3D] = []
	if escort_hp > 0:
		contacts.append(escort)
	contacts.append_array(super())
	return contacts

func target_name(target: Node3D) -> String:
	return "Begleitjäger" if target == escort else "Frachter"
