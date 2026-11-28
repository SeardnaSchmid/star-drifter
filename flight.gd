extends Node3D

@export_range(100, 10000) var mass_kg := 2000.0
@export_range(1, 8, 0.1) var length_m := 2.8
@export_range(1, 8, 0.1) var beam_m := 2.5
@export_range(100, 20000) var thrust_n := 10000.0
@export_range(100, 20000) var reverse_force_n := 7200.0
@export_range(0, 10000) var lateral_force_n := 5200.0
@export_range(100, 4000) var turning_thruster_n := 1000.0
@export_range(1, 20) var cruise_speed_mps := 6.0
# Hard limit for all motion, including gravity slingshots.
@export_range(1, 30) var max_speed_mps := 8.0
# Passive speed loss per second (~8 %/s): barely noticeable, but drift settles.
@export_range(0, 0.5, 0.005) var passive_damping := 0.08
const REST_SPEED := 0.03
var exhaust: Array[Node3D] = []
var yaw_rate := 0.0
var target_heading := 0.0

var ship := CharacterBody3D.new()
var camera := Camera3D.new()
var space_material := ShaderMaterial.new()
var cargo: Node3D
var cargo_beacon: MeshInstance3D
var carried_cargo: MeshInstance3D
var dock_guides: Node3D
var mission_audio := AudioStreamPlayer.new()
var mission_hint := Label.new()
var status := Label.new()
var velocity := Vector3.ZERO
var controls := preload("res://thumb_controls.gd").new()
# Tilt asks for a force toward that screen direction (full tilt = main engine).
# The ship only turns when its fixed thrusters cannot deliver that force
# without turning (side and reverse thrusters are weaker than the main engine).
const TURN_TRIGGER := 1.1
const FULL_TURN_DONE_DEGREES := 8.0
const MAX_TURN_RATE_DEGREES := 85.0
# Within thruster capacity the nose still eases toward the push direction,
# scaled by tilt strength (deg/s at full tilt).
@export_range(0, 90) var soft_align_deg_per_s := 25.0
var full_turn := false
# Overload must persist this long before the ship turns around.
const TURN_DELAY := 0.3
var overload_time := 0.0
# Counter-tilt against the current drift is braking: never flip for it.
const BRAKE_INTENT_DOT := -0.5
const BRAKE_INTENT_SPEED := 0.5
# Fixed home pose: phone tipped this far toward the player, level sideways.
@export_range(10, 80) var home_pitch_deg := 50.0
var neutral_pitch := deg_to_rad(50)
var tilt_input := Vector2.ZERO
@export_range(0, 0.6, 0.01) var gravity_strength := 0.28
# Effective radii in metres; larger objects exert a stronger pull at a distance.
var gravity_sources: Dictionary[Node3D, float] = {}
var neutral_tilt := 0.0
# Guide into the home pose: within tolerance for this long, then thrust is live.
const ALIGN_TOLERANCE_DEGREES := 6.0
const ALIGN_HOLD_SECONDS := 0.35
const TILT_DEADZONE_DEGREES := 3.0
const FULL_THRUST_TILT_DEGREES := 26.0
# Flight telemetry to logcat (debug builds on Android), read by tools/analyze_flight.py.
var flight_log := OS.is_debug_build() and OS.has_feature("android")
const LOG_INTERVAL := 0.1
var log_timer := 0.0
var tilt_degrees := Vector2.ZERO
var was_colliding := false
var calibration_feedback := 0.0
var sensor_wait := 0.0
var calibration_time := 0.0
var needs_calibration := false
# Offset from the home pose in game terms (deg): x = push right, y = push up.
var pose_offset := Vector2.ZERO
var current_pitch_deg := 0.0
const CALIBRATION_DONE_FLASH := 0.6
# Phone lying flat and still (on a table): ignore tilt and hold position.
const FLAT_ENTER_DEGREES := 6.0
const STILL_DEGREES := 1.2
const STANDBY_DELAY := 0.6
const STANDBY_EXIT_DEGREES := 5.0
var standby := false
var still_reference := Vector3.ZERO
var still_time := 0.0
@export_file("*.tscn") var other_level := "res://testgelaende.tscn"
@export var other_level_label := "Testgelände"
var shots: Dictionary[MeshInstance3D, float] = {}
var elapsed := 0.0
enum Recovery { INTERCEPT, RETURN, DELIVERED }
var recovery := Recovery.INTERCEPT
var capture_time := 0.0
var cargo_velocity := Vector3.ZERO
const START := Vector3(0, 0, 10)
const CARGO_START := Vector3(8, 0, -23)
const CARGO_MASS_KG := 650.0
const CAPTURE_RADIUS := 2.8
const CAPTURE_SPEED := 1.4
const CAPTURE_HOLD := 0.45
const DOCK_RADIUS := 2.5
const DOCK_SPEED := 0.9

func block(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = size
	part.mesh = shape
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	part.material_override = mat
	parent.add_child(part)
	part.position = pos
	return part

func add_exhaust(nozzle: Vector3, direction: Vector3, reach: float) -> void:
	var jet := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.bottom_radius = 0.16
	cone.top_radius = 0
	cone.height = reach
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("#74eeff")
	cone.material = material
	jet.mesh = cone
	var plume := Node3D.new()
	ship.add_child(plume)
	plume.position = nozzle
	plume.quaternion = Quaternion(Vector3.UP, direction)
	plume.add_child(jet)
	jet.position.y = reach * 0.5
	plume.hide()
	exhaust.append(plume)

func build_course() -> void:
	var points := [Vector2(-4.8, 7), Vector2(3, -3), Vector2(-3, -10), Vector2(4, -18),
		Vector2(-5, -26), Vector2(2, -34), Vector2(12, -30), Vector2(17, -22),
		Vector2(14, -5), Vector2(10, 5), Vector2(-21, 5), Vector2(21, 16)]
	for i in range(points.size()):
		var rock := StaticBody3D.new()
		add_child(rock)
		rock.position = Vector3(points[i].x, 0, points[i].y)
		var radius := 2.15 - 0.30 * (i % 3)
		if i >= 10:
			radius = 4.8 if i == 10 else 3.3
		gravity_sources[rock] = radius
		var collider := CollisionShape3D.new()
		var cylinder := CylinderShape3D.new()
		cylinder.radius = radius
		cylinder.height = radius * 2
		collider.shape = cylinder
		rock.add_child(collider)
		var mesh := SphereMesh.new()
		mesh.radial_segments = 7
		mesh.rings = 3
		mesh.radius = radius
		mesh.height = radius * 1.65
		var surface := MeshInstance3D.new()
		surface.mesh = mesh
		var material := StandardMaterial3D.new()
		material.albedo_color = Color("#89909d")
		surface.material_override = material
		surface.rotation.y = i * 0.76
		rock.add_child(surface)
		block(rock, Vector3.UP * radius * 0.8, Vector3(0.38, 0.32, 0.38), Color.AQUAMARINE)

func _ready() -> void:
	var sun := DirectionalLight3D.new()
	add_child(sun)
	sun.rotation_degrees = Vector3(-55, -25, 0)
	add_child(ship)
	ship.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	var body := block(ship, Vector3.ZERO, Vector3(beam_m * 0.44, 0.65, length_m), Color.SKY_BLUE)
	var wings := block(ship, Vector3(0, 0, length_m * 0.25), Vector3(beam_m, 0.24, length_m * 0.286), Color.STEEL_BLUE)
	for part in [body, wings]:
		var hull := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = part.mesh.size
		hull.shape = shape
		hull.position = part.position
		ship.add_child(hull)
	block(ship, Vector3(0, 0.3, -length_m * 0.21), Vector3(beam_m * 0.26, 0.25, length_m * 0.32), Color.WHITE)
	add_exhaust(Vector3.BACK * length_m / 2, Vector3.BACK, 1.2)
	add_exhaust(Vector3.FORWARD * length_m / 2, Vector3.FORWARD, 0.7)
	add_exhaust(Vector3(-beam_m / 2, 0, length_m / 4), Vector3.LEFT, 0.65)
	add_exhaust(Vector3(beam_m / 2, 0, length_m / 4), Vector3.RIGHT, 0.65)
	build_level()
	build_space_background()
	add_child(mission_audio)
	mission_audio.stream = docking_sound()
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 22.0
	var hud := CanvasLayer.new()
	add_child(hud)
	hud.add_child(status)
	status.position = Vector2(20, 10)
	hud.add_child(mission_hint)
	mission_hint.position = Vector2(20, 32)
	mission_hint.add_theme_font_size_override("font_size", 14)
	mission_hint.modulate = Color("#c0d3e4")
	mission_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var reset := Button.new()
	hud.add_child(reset)
	reset.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	reset.offset_left = -120
	reset.offset_right = -12
	reset.offset_top = 12
	reset.offset_bottom = 64
	reset.text = "Neustart  R"
	reset.focus_mode = Control.FOCUS_NONE
	reset.pressed.connect(restart)
	var level := Button.new()
	hud.add_child(level)
	level.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	level.offset_left = -424 if DisplayServer.is_touchscreen_available() else -272
	level.offset_right = level.offset_left + 144
	level.offset_top = 12
	level.offset_bottom = 64
	level.text = other_level_label + "  L"
	level.focus_mode = Control.FOCUS_NONE
	level.pressed.connect(switch_level)
	hud.add_child(controls)
	hud.move_child(controls, 0)
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	controls.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	controls.primary_action.connect(fire)
	get_window().focus_exited.connect(controls.clear)
	if DisplayServer.is_touchscreen_available():
		calibrate_tilt(true)
		get_window().focus_entered.connect(calibrate_tilt.bind(true))
		var calibrate := Button.new()
		hud.add_child(calibrate)
		calibrate.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		calibrate.offset_left = -272
		calibrate.offset_right = -128
		calibrate.offset_top = 12
		calibrate.offset_bottom = 64
		calibrate.text = "Grundhaltung"
		calibrate.focus_mode = Control.FOCUS_NONE
		calibrate.pressed.connect(calibrate_tilt)


	restart()

func restart() -> void:
	ship.position = START
	ship.rotation = Vector3.ZERO
	yaw_rate = 0
	target_heading = 0
	full_turn = false
	overload_time = 0
	ship.velocity = Vector3.ZERO
	velocity = Vector3.ZERO
	elapsed = 0
	log_event("restart level=%s" % scene_file_path.get_file())
	mission_audio.stop()
	controls.clear()
	for shot in shots:
		shot.queue_free()
	shots.clear()
	reset_level()
	update_camera()

# --- Level hooks: overridden by other levels (see testgelaende.gd). ---

func build_level() -> void:
	build_course()
	var station := block(self, Vector3(-6, -0.9, 10), Vector3(7, 1.2, 9), Color.SLATE_GRAY)
	gravity_sources[station] = 3.8
	station.create_trimesh_collision()
	for z in range(7, 14, 2):
		block(self, Vector3(-2.7, -0.25, z), Vector3(0.45, 0.12, 0.75), Color.GOLD)
	for pos in [Vector3(-3, 0, 0), Vector3(4, 0, -8)]:
		var buoy := block(self, pos, Vector3(0.55, 1.6, 0.55), Color.AQUAMARINE)
		gravity_sources[buoy] = 0.45
	build_recovery_objects()

func reset_level() -> void:
	recovery = Recovery.INTERCEPT
	capture_time = 0
	update_cargo_drift()
	carried_cargo.hide()
	dock_guides.hide()
	cargo.show()

func update_level(dt: float) -> void:
	update_recovery(dt)

func extra_mass() -> float:
	return CARGO_MASS_KG if recovery == Recovery.RETURN else 0.0

func switch_level() -> void:
	get_tree().change_scene_to_file(other_level)

func build_recovery_objects() -> void:
	cargo = Node3D.new()
	add_child(cargo)
	block(cargo, Vector3.ZERO, Vector3(1.8, 1, 1.2), Color.CORAL)
	block(cargo, Vector3(0, 0.51, 0), Vector3(1.9, 0.12, 0.24), Color("#ffd794"))
	cargo_beacon = block(cargo, Vector3(0, 0.66, 0), Vector3(0.42, 0.20, 0.42), Color.WHITE)
	var beacon_material := cargo_beacon.material_override as StandardMaterial3D
	beacon_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beacon_material.albedo_color = Color("#ffdd89")
	gravity_sources[cargo] = 0.9
	carried_cargo = block(ship, Vector3(0, 0.58, 0.65), Vector3(0.9, 0.45, 0.75), Color.CORAL)

	dock_guides = Node3D.new()
	add_child(dock_guides)
	dock_guides.position = START
	for x in [-1.75, 1.75]:
		for z in [-1.75, 1.75]:
			var corner := Vector3(x, -0.24, z)
			block(dock_guides, corner - Vector3(signf(x) * 0.32, 0, 0), Vector3(0.64, 0.1, 0.10), Color.AQUAMARINE)
			block(dock_guides, corner - Vector3(0, 0, signf(z) * 0.32), Vector3(0.10, 0.1, 0.64), Color.AQUAMARINE)

func docking_sound() -> AudioStreamWAV:
	var pcm := PackedByteArray()
	var sample_rate := 22050
	pcm.resize(2 * sample_rate / 4)
	for i in range(pcm.size() / 2):
		var t := float(i) / sample_rate
		var note_time := fmod(t, 0.125)
		var envelope := sin(PI * note_time / 0.125)
		var frequency := 520.0 if t < 0.125 else 780.0
		pcm.encode_s16(i * 2, roundi(sin(TAU * frequency * note_time) * envelope * 6000))
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = sample_rate
	sound.data = pcm
	return sound

func update_cargo_drift() -> void:
	var phase := elapsed * 0.32
	cargo.position = CARGO_START + Vector3(3.4 * sin(phase), 0, 2.2 * sin(phase * 0.5))
	cargo_velocity = Vector3(1.088 * cos(phase), 0, 0.352 * cos(phase * 0.5))
	cargo_beacon.visible = fmod(elapsed, 0.9) < 0.42

func update_recovery(dt: float) -> void:
	match recovery:
		Recovery.INTERCEPT:
			update_cargo_drift()
			var distance := ship.position.distance_to(cargo.position)
			var relative_velocity := cargo_velocity - velocity
			if distance <= CAPTURE_RADIUS and relative_velocity.length() <= CAPTURE_SPEED:
				capture_time += dt
				if capture_time >= CAPTURE_HOLD:
					recovery = Recovery.RETURN
					velocity = (velocity * mass_kg + cargo_velocity * CARGO_MASS_KG) / (mass_kg + CARGO_MASS_KG)
					cargo.hide()
					carried_cargo.show()
					dock_guides.show()
					mission_audio.play()
			else:
				capture_time = 0
			status.text = "Fracht abfangen  ·  %.0f m" % distance
			mission_hint.text = "Schlepper: Container verloren. Gleich seinen Drift an." if distance > 9.0 else "Relativtempo %.1f m/s  ·  Ziel ≤ %.1f m/s" % [relative_velocity.length(), CAPTURE_SPEED]
			if capture_time > 0:
				mission_hint.text = "Greifer koppelt  ·  %d %%" % mini(100, roundi(100 * capture_time / CAPTURE_HOLD))
			controls.show_recovery_target(camera.unproject_position(cargo.position), screen_motion(relative_velocity), Color("#ffd794"), distance <= 9.0)
		Recovery.RETURN:
			var distance := ship.position.distance_to(START)
			status.text = "Fracht zum Dock bringen  ·  %.0f m" % distance
			mission_hint.text = "Fracht an Bord  ·  +%.0f kg" % CARGO_MASS_KG if distance > 9.0 else "Tempo %.1f m/s  ·  Dock ≤ %.1f m/s" % [velocity.length(), DOCK_SPEED]
			controls.show_recovery_target(camera.unproject_position(START), Vector2.ZERO, Color.AQUAMARINE, false)
			if distance <= DOCK_RADIUS and velocity.length() <= DOCK_SPEED:
				recovery = Recovery.DELIVERED
				carried_cargo.hide()
				mission_audio.play()
		Recovery.DELIVERED:
			status.text = "✓ Bergung abgeschlossen"
			mission_hint.text = "Station: Fracht übernommen. Gute Arbeit."
			controls.hide_recovery_target()

func screen_motion(motion: Vector3) -> Vector2:
	return Vector2(motion.dot(camera.basis.x), -motion.dot(camera.basis.y))

func build_space_background() -> void:
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_CANVAS
	environment.environment.background_canvas_max_layer = -1
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("#9babca")
	environment.environment.ambient_light_energy = 0.35
	add_child(environment)

	var background := CanvasLayer.new()
	background.layer = -1
	add_child(background)
	var sky := ColorRect.new()
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	space_material.shader = preload("res://space_background.gdshader")
	sky.material = space_material
	background.add_child(sky)
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func update_camera() -> void:
	camera.position = ship.position + Vector3(0, 33, 19)
	camera.look_at(ship.position, Vector3.UP)
	var travel := ship.position - START
	var screen_offset := Vector2(travel.dot(camera.basis.x), -travel.dot(camera.basis.y))
	space_material.set_shader_parameter("flight_offset", screen_offset)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_R:
			restart()
		elif event.physical_keycode == KEY_SPACE:
			fire()
		elif event.physical_keycode == KEY_L:
			switch_level()

func fire() -> void:
	var shot := block(self, ship.position - ship.basis.z * 2, Vector3(0.25, 0.25, 1.4), Color.GOLD)
	shot.basis = ship.basis
	shots[shot] = 0.9

func update_shots(dt: float) -> void:
	for shot: MeshInstance3D in shots.keys():
		shot.position -= shot.basis.z * 65 * dt
		shots[shot] -= dt
		if shots[shot] <= 0:
			shots.erase(shot)
			shot.queue_free()

# Show the home-pose guide; tilt control resumes once the phone is in it.
func calibrate_tilt(_automatic := false) -> void:
	calibration_feedback = 0
	sensor_wait = 0
	calibration_time = 0
	needs_calibration = true
	tilt_input = Vector2.ZERO
	standby = false
	still_time = 0

func pitch_angle(direction: Vector3) -> float:
	return atan2(-direction.y, -direction.z)

func tilt_axis(angle: float) -> float:
	var degrees := rad_to_deg(absf(angle))
	var response := clampf(inverse_lerp(TILT_DEADZONE_DEGREES, FULL_THRUST_TILT_DEGREES, degrees), 0, 1)
	return signf(angle) * pow(response, 1.7)

func update_steering(dt: float, gravity: Vector3) -> void:
	calibration_feedback = maxf(0, calibration_feedback - dt)
	if gravity.length_squared() < 1:
		if needs_calibration:
			sensor_wait += dt
		return
	sensor_wait = 0
	var direction := gravity.normalized()
	if update_standby(dt, direction):
		return
	if needs_calibration:
		current_pitch_deg = rad_to_deg(pitch_angle(direction))
		pose_offset = Vector2(rad_to_deg(roll_angle(direction)), home_pitch_deg - current_pitch_deg)
		if pose_offset.length() <= ALIGN_TOLERANCE_DEGREES:
			calibration_time += dt
			if calibration_time >= ALIGN_HOLD_SECONDS:
				neutral_tilt = 0
				neutral_pitch = deg_to_rad(home_pitch_deg)
				needs_calibration = false
				calibration_feedback = 2.5
				log_event("home pose reached roll=%.1f pitch=%.1f" % [pose_offset.x, current_pitch_deg])
		else:
			calibration_time = 0
		return
	var offset := roll_angle(direction) - neutral_tilt
	var blend := 1 - exp(-16 * dt)
	var pitch := wrapf(neutral_pitch - pitch_angle(direction), -PI, PI)
	tilt_input = tilt_input.lerp(Vector2(tilt_axis(offset), tilt_axis(pitch)).limit_length(), blend)
	tilt_degrees = Vector2(rad_to_deg(offset), rad_to_deg(pitch))

# True while the phone rests flat: tilt input is zeroed and the ship holds position.
func update_standby(dt: float, direction: Vector3) -> bool:
	if standby:
		if direction.angle_to(still_reference) > deg_to_rad(STANDBY_EXIT_DEGREES):
			# Picked up again: re-zero in the new hand pose before thrusting.
			log_event("standby off")
			calibrate_tilt(true)
		return true
	var flat := absf(direction.z) > cos(deg_to_rad(FLAT_ENTER_DEGREES))
	if not flat or still_time == 0 or direction.angle_to(still_reference) > deg_to_rad(STILL_DEGREES):
		still_reference = direction
		still_time = dt if flat else 0.0
		return false
	still_time += dt
	if still_time < STANDBY_DELAY:
		return false
	standby = true
	tilt_input = Vector2.ZERO
	log_event("standby on")
	return true

func log_event(text: String) -> void:
	if flight_log:
		print("SDEV t=%.2f %s" % [elapsed, text])

func log_frame(dt: float, translation: Vector2, braking: bool) -> void:
	if not flight_log:
		return
	log_timer += dt
	if log_timer < LOG_INTERVAL:
		return
	log_timer = 0
	var nozzles := nozzle_commands(screen_force(translation))
	print("SDLOG t=%.2f x=%.2f z=%.2f vx=%.2f vz=%.2f head=%.1f yaw=%.1f tx=%.2f ty=%.2f roll=%.1f pitch=%.1f load=%.2f full=%d brake=%d standby=%d cal=%d" % [
		elapsed, ship.position.x, ship.position.z, velocity.x, velocity.z,
		rad_to_deg(ship.rotation.y), rad_to_deg(yaw_rate), translation.x, translation.y,
		tilt_degrees.x, tilt_degrees.y, maxf(absf(nozzles.x), absf(nozzles.y)),
		int(full_turn), int(braking), int(standby), int(needs_calibration)])

func roll_angle(direction: Vector3) -> float:
	# A shallow pitch makes screen-plane roll noisy. Limit gain near flat.
	return atan2(direction.x, maxf(absf(direction.y), 0.45))

func _physics_process(dt: float) -> void:
	var left := Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)
	var right := Input.is_physical_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)
	var accelerate := Input.is_physical_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)
	var reverse := Input.is_physical_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)
	update_steering(dt, Input.get_gravity())
	update_shots(dt)
	var stick := controls.thrust_input()
	var keys := Vector2(int(right) - int(left), int(accelerate) - int(reverse))
	var translation := (tilt_input + keys).limit_length()
	# Only standby holds position; there is no manual brake.
	var braking := standby
	var turn_limit := deg_to_rad(MAX_TURN_RATE_DEGREES)
	if stick.length_squared() > 0.18 * 0.18:
		target_heading = atan2(-stick.x, stick.y)
		full_turn = false
	elif not braking and not translation.is_zero_approx():
		# Track the push direction continuously; how fast depends on whether
		# the thrusters can deliver it without turning.
		var push := Vector3(translation.x, 0, -translation.y).normalized()
		var braking_intent := velocity.length() > BRAKE_INTENT_SPEED and push.dot(velocity.normalized()) < BRAKE_INTENT_DOT
		var nozzles := nozzle_commands(screen_force(translation))
		var overloaded := maxf(absf(nozzles.x), absf(nozzles.y)) > TURN_TRIGGER
		overload_time = overload_time + dt if overloaded and not braking_intent else 0.0
		if braking_intent and not full_turn:
			# Brake with whatever the thrusters give; keep the nose where it is.
			target_heading = ship.rotation.y
		else:
			target_heading = atan2(-translation.x, translation.y)
			if overload_time >= TURN_DELAY:
				full_turn = true
			elif absf(angle_difference(ship.rotation.y, target_heading)) < deg_to_rad(FULL_TURN_DONE_DEGREES):
				full_turn = false
			if not full_turn:
				turn_limit = deg_to_rad(soft_align_deg_per_s) * translation.length()
	elif not full_turn:
		overload_time = 0
		target_heading = ship.rotation.y
	if full_turn and absf(angle_difference(ship.rotation.y, target_heading)) < deg_to_rad(1.0):
		full_turn = false

	advance_flight(dt, translation, braking, turn_limit)
	log_frame(dt, translation, braking)
	var thrust_indicator := Vector2.ZERO if braking else translation
	controls.show_thrust(thrust_indicator.limit_length())
	controls.show_drift(screen_motion(velocity))

	var pull := gravity_at(ship.position)
	velocity += pull * dt
	velocity *= exp(-passive_damping * dt)
	velocity = velocity.limit_length(max_speed_mps)
	# Settle tiny leftover drift, but never fight a gravity well.
	if velocity.length() < REST_SPEED and translation.is_zero_approx() and pull.length() < 0.01:
		velocity = Vector3.ZERO
	ship.velocity = velocity
	var impact_speed := velocity.length()
	ship.move_and_slide()
	var colliding := ship.get_slide_collision_count() > 0
	if colliding and not was_colliding:
		log_event("collision speed=%.2f x=%.2f z=%.2f" % [impact_speed, ship.position.x, ship.position.z])
	was_colliding = colliding
	for i in range(ship.get_slide_collision_count()):
		var normal := ship.get_slide_collision(i).get_normal()
		if velocity.dot(normal) < 0:
			velocity = velocity.slide(normal)
	velocity.y = 0
	elapsed += dt
	update_camera()
	update_level(dt)
	if standby:
		status.text = "Standby  ·  Handy liegt flach, Schiff hält Position"
	elif needs_calibration:
		status.text = "Warte auf den Lagesensor …" if sensor_wait >= 1 else "Grundhaltung einnehmen"
	update_calibration_overlay()

func update_calibration_overlay() -> void:
	if standby:
		controls.show_calibration(controls.Calibration.NONE)
	elif needs_calibration:
		controls.show_calibration(controls.Calibration.ALIGN, calibration_time / ALIGN_HOLD_SECONDS,
			pose_offset / ALIGN_TOLERANCE_DEGREES, current_pitch_deg, home_pitch_deg)
	elif calibration_feedback > 2.5 - CALIBRATION_DONE_FLASH:
		controls.show_calibration(controls.Calibration.DONE, 1.0 - (calibration_feedback - (2.5 - CALIBRATION_DONE_FLASH)) / CALIBRATION_DONE_FLASH)
	else:
		controls.show_calibration(controls.Calibration.NONE)

func gravity_at(point: Vector3) -> Vector3:
	var pull := Vector3.ZERO
	for source in gravity_sources:
		if not source.visible:
			continue
		var delta := source.position - point
		delta.y = 0
		var radius: float = gravity_sources[source]
		var softened_distance_sq := delta.length_squared() + radius * radius
		pull += delta * radius * radius / pow(softened_distance_sq, 1.5)
	return pull.limit_length() * gravity_strength

func screen_force(translation: Vector2) -> Vector3:
	return Vector3(translation.x, 0, -translation.y) * thrust_n

func advance_flight(dt: float, translation: Vector2, braking := false, turn_limit := deg_to_rad(MAX_TURN_RATE_DEGREES)) -> void:
	# Uniform rectangular hull, with an opposing thruster pair at the wing tips.
	var flight_mass := mass_kg + extra_mass()
	var inertia := flight_mass * (length_m * length_m + beam_m * beam_m) / 12.0
	var angular_accel := 2.2 * turning_thruster_n * beam_m / inertia
	var remaining := angle_difference(ship.rotation.y, target_heading)
	# Start counter-steering early enough to settle on the selected heading.
	var stopping_rate := sqrt(2.0 * angular_accel * absf(remaining))
	var desired_rate := signf(remaining) * minf(turn_limit, stopping_rate)
	yaw_rate = move_toward(yaw_rate, desired_rate, angular_accel * dt)
	var step := yaw_rate * dt
	if signf(step) == signf(remaining) and absf(step) >= absf(remaining):
		ship.rotation.y = target_heading
		yaw_rate = 0
	else:
		ship.rotate_y(step)

	if braking:
		# Request only enough counterthrust to reach zero, including this tick's gravity.
		var stop_force := -(velocity / dt + gravity_at(ship.position)) * flight_mass
		var nozzles := nozzle_commands(stop_force)
		translation = nozzles / maxf(1.0, maxf(absf(nozzles.x), absf(nozzles.y)))
	elif not translation.is_zero_approx():
		# Deliver the requested force with the thrusters as they point now, capped per nozzle.
		var nozzles := nozzle_commands(screen_force(translation))
		translation = nozzles / maxf(1.0, maxf(absf(nozzles.x), absf(nozzles.y)))
	var longitudinal_force := thrust_n if translation.y >= 0 else reverse_force_n
	var force := ship.basis.x * translation.x * lateral_force_n - ship.basis.z * translation.y * longitudinal_force
	velocity = (velocity + force * dt / flight_mass).limit_length(maxf(cruise_speed_mps, velocity.length()))

	var nozzle_power := [translation.y, -translation.y, translation.x, -translation.x]
	for index in range(exhaust.size()):
		var power: float = nozzle_power[index]
		var plume := exhaust[index]
		plume.visible = power > 0.01
		plume.scale.y = maxf(0.01, power)

func nozzle_commands(world_force: Vector3) -> Vector2:
	var local := ship.basis.inverse() * world_force
	var axial_force := thrust_n if local.z <= 0 else reverse_force_n
	return Vector2(local.x / maxf(lateral_force_n, 0.01), -local.z / axial_force)
