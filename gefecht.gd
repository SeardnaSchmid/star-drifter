extends "res://testgelaende.gd"

const MAX_HP := 100
const FIGHTER_HP := 120
const FREIGHTER_HP := 300
# Damage per hit: own guns are many and fast, enemy guns are slow.
const GUN_DAMAGE := 1
const ENEMY_DAMAGE := 5
# Damage of the shot being resolved right now (the bow gun hits harder).
var hit_damage := GUN_DAMAGE
# Damage taken before an enemy fighter breaks off.
const EVADE_DAMAGE := 30
const SHIELD_HALF_ARC := PI / 3.0
const SHIELD_COLOR := Color("#63e1fc")
const HEAT_COLOR := Color("#ffb366")

class CombatSystems:
	var heat := 0.0
	var shield := false
	var venting := false
	var overload := 0.0
	var shield_flash := 0.0
	var hull_flash := 0.0

	func ready() -> bool:
		return not venting and overload <= 0.0

	func vent() -> void:
		if ready() and heat > 0.0:
			shield = false
			venting = true

	func add_heat(amount: float) -> void:
		heat = minf(100.0, heat + amount)
		if heat >= 100.0:
			shield = false
			overload = 1.6

	func tick(dt: float, cooling: float) -> void:
		shield_flash = maxf(0.0, shield_flash - dt)
		hull_flash = maxf(0.0, hull_flash - dt)
		if overload > 0.0:
			overload = maxf(0.0, overload - dt)
			if overload == 0.0:
				heat = 65.0
			return
		var rate := 52.0 if venting else (0.0 if shield else cooling)
		heat = maxf(0.0, heat - rate * dt)
		if heat == 0.0:
			venting = false

var player_systems := CombatSystems.new()
var enemy_systems := CombatSystems.new()
var vent_button := Button.new()
var combat_zoom := 1.0
var enemy := CharacterBody3D.new()
var opponent: Dictionary
var freighter := false
var escaped := false
var escape_point := Vector3.ZERO
var turret := Node3D.new()
var enemy_turn_rate := 0.0
var enemy_hp := FIGHTER_HP
var player_hp := MAX_HP
enum Maneuver { APPROACH, AIM, BREAK_AWAY }
const ENEMY_SHOT_SPEED := 12.0
var maneuver := Maneuver.APPROACH
var maneuver_timer := 0.0
var observation_timer := 0.0
var observed_position := Vector3.ZERO
var observed_velocity := Vector3.ZERO
var break_direction := Vector3.ZERO
var pass_side := 1.0
var aim_error := 0.0
var observed_hp := MAX_HP
var sight: StandardMaterial3D

func _ready() -> void:
	super()
	var hud := lock_button.get_parent()
	hud.add_child(vent_button)
	vent_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	vent_button.offset_top = -64
	vent_button.offset_bottom = -12
	vent_button.focus_mode = Control.FOCUS_NONE
	vent_button.offset_left = 12
	vent_button.offset_right = 156
	vent_button.pressed.connect(vent_heat)
	refresh_system_buttons()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_V:
		vent_heat()
		return
	if event is InputEventMouseButton and event.pressed and event.device != InputEvent.DEVICE_ID_EMULATION:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				var step := 0.85 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.85
				combat_zoom = clampf(combat_zoom * step, 0.65, 2.0)
	super(event)

func update_camera(dt := 0.0) -> void:
	var size := (32.0 if mouse_flight else 22.0) * zoom * combat_zoom
	camera.size = size if dt == 0.0 else lerpf(camera.size, size, 1.0 - exp(-10.0 * dt))
	super(dt)

func vent_heat() -> void:
	if combat_active() and not standby and not needs_calibration:
		player_systems.vent()
		refresh_system_buttons()

func refresh_system_buttons() -> void:
	vent_button.text = "Entlüften · V" if mouse_flight else "Entlüften"
	var available := combat_active() and player_systems.ready() and not standby and not needs_calibration
	vent_button.disabled = not available or player_systems.heat <= 0.0

func fire() -> void:
	if not player_systems.ready() or fire_cooldown > 0 or not combat_active() or standby or needs_calibration:
		return
	super()
	player_systems.add_heat(bow_gun_heat if has_bow_gun() else 5.5)

func systems_for(body: Node3D) -> CombatSystems:
	return player_systems if body == ship else enemy_systems

func build_level() -> void:
	opponent = encounter_hull()
	freighter = opponent.role == "freighter"
	zoom = maxf(zoom, sqrt(float(opponent.length) / 2.8))
	setup_telemetry()
	build_grid(4.0 * zoom, 40, -1.2 * zoom)
	add_child(enemy)
	enemy.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	enemy.axis_lock_linear_y = true
	ship.axis_lock_linear_y = true
	build_ship_visual(enemy, opponent, true)
	enemy.add_child(turret)
	var height := 0.65 * sqrt(float(opponent.length) / 2.8)
	turret.position.y = height * 0.55
	var mount := block(turret, Vector3.ZERO, Vector3(0.5, 0.3, 0.6), Color.ORANGE)
	sight = mount.material_override
	sight.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if freighter:
		block(turret, Vector3.FORWARD * 0.65, Vector3(0.25, 0.22, 1.3), Color.MAROON)

func encounter_hull() -> Dictionary:
	return Catalog.build(Session.enemy_hull_id, false, Session.enemy_hull_id == "light_freighter")

func reset_level() -> void:
	player_systems = CombatSystems.new()
	enemy_systems = CombatSystems.new()
	player_hp = MAX_HP
	enemy_hp = enemy_max_hp()
	observed_hp = enemy_hp
	observed_position = ship.position
	observed_velocity = Vector3.ZERO
	enemy.velocity = Vector3.ZERO
	enemy_turn_rate = 0.0
	escaped = false
	turret.rotation = Vector3.ZERO
	observation_timer = 0.0
	start_approach()
	enemy.position = START + Vector3.FORWARD * 9.0 * zoom
	escape_point = enemy.position + Vector3.RIGHT * 48.0 * zoom
	enemy.look_at(escape_point if freighter else ship.position)
	enemy.show()
	set_physics_process(true)
	refresh_status()

func enemy_max_hp() -> int:
	return FREIGHTER_HP if freighter else FIGHTER_HP

func targets() -> Array[Node3D]:
	var contacts: Array[Node3D] = []
	if enemy_hp > 0:
		contacts.append(enemy)
	return contacts

func target_name(_target: Node3D) -> String:
	return opponent.name

# Friendly-fire check for HUD cues: in the convoy the escort is an ally.
func is_hostile(target: Node3D) -> bool:
	return target != null

func combat_active() -> bool:
	return player_hp > 0 and enemy_hp > 0 and not escaped

func update_shots(dt: float) -> void:
	if standby or needs_calibration:
		return
	for shot: MeshInstance3D in shots.keys():
		var hostile := shot.is_in_group("enemy_shots")
		var start := shot.position
		shot.position -= shot.basis.z * (ENEMY_SHOT_SPEED if hostile else float(shot.get_meta("speed", SHOT_SPEED))) * zoom * dt
		var target := projectile_target(start, shot.position, hostile)
		var hit := target != null
		shots[shot] -= dt
		if hit or shots[shot] <= 0:
			shots.erase(shot)
			shot.queue_free()
		if hit:
			hit_damage = int(shot.get_meta("damage", GUN_DAMAGE))
			register_hit(target, start, shot.position)
			if player_hp == 0 or enemy_hp == 0:
				break

func register_hit(target: Node3D, start: Vector3, end: Vector3) -> void:
	var systems := systems_for(target)
	if shield_hit_distance(target, combat_platform(target), start, end) < INF:
		systems.shield_flash = 0.2
		systems.add_heat(17.0 if target == ship else 5.0)
	else:
		systems.hull_flash = 0.16
		damage_target(target)

func hit_distance(body: Node3D, platform: Dictionary, start: Vector3, end: Vector3) -> float:
	var shield_distance := shield_hit_distance(body, platform, start, end)
	if shield_distance < INF:
		return shield_distance
	var size := Vector3(platform.beam, 1.0, platform.length)
	var local_start := body.to_local(start)
	var contact = AABB(-size * 0.5, size).intersects_segment(local_start, body.to_local(end))
	return INF if contact == null else local_start.distance_squared_to(contact)

func combat_platform(body: Node3D) -> Dictionary:
	return hull if body == ship else opponent

func shield_radius(platform: Dictionary) -> float:
	return Vector2(platform.beam, platform.length).length() * 0.5 + 0.55

func shield_hit_distance(body: Node3D, platform: Dictionary, start: Vector3, end: Vector3) -> float:
	if not systems_for(body).shield:
		return INF
	var from := body.to_local(start)
	var to := body.to_local(end)
	var radial := Vector2(from.x, from.z)
	var step := Vector2(to.x - from.x, to.z - from.z)
	var a := step.length_squared()
	var b := radial.dot(step)
	var c := radial.length_squared() - shield_radius(platform) ** 2
	var discriminant := b * b - a * c
	# Only the entry of an incoming segment can hit the projected front arc.
	if a <= 0.0 or c < 0.0 or b >= 0.0 or discriminant < 0.0:
		return INF
	var t := (-b - sqrt(discriminant)) / a
	if t > 1.0 or -(radial + step * t).normalized().y < cos(SHIELD_HALF_ARC):
		return INF
	return start.distance_squared_to(end) * t * t

func projectile_target(start: Vector3, end: Vector3, hostile: bool) -> Node3D:
	var body := ship if hostile else enemy
	var platform := hull if hostile else opponent
	return body if hit_distance(body, platform, start, end) < INF else null

func damage_target(target: Node3D) -> void:
	if target == ship:
		player_hp = maxi(0, player_hp - ENEMY_DAMAGE)
	else:
		enemy_hp = maxi(0, enemy_hp - hit_damage)

func update_level(dt: float) -> void:
	refresh_system_buttons()
	if player_hp == 0 or enemy_hp == 0 or escaped:
		enemy.visible = enemy_hp > 0
		set_physics_process(false)
		telemetry.text = ""
		status.text = ("%s zerstört" % opponent.name) if enemy_hp == 0 else "Schiff kampfunfähig"
		if escaped:
			status.text = "Frachter entkommen"
		mission_hint.text = "Neustart für ein weiteres Duell"
		return
	if standby or needs_calibration:
		return
	player_systems.tick(dt, 13.0)
	enemy_systems.tick(dt, 9.0)
	update_pilot(dt)
	refresh_status()

func defend(body: Node3D, systems: CombatSystems, offset: Vector3, disengaging: bool) -> void:
	if not systems.ready():
		return
	if disengaging or systems.heat >= 70.0:
		systems.shield = false
		if systems.heat >= 40.0:
			systems.vent()
		return
	var in_front := (-body.basis.z).dot(offset.normalized()) > cos(SHIELD_HALF_ARC)
	systems.shield = in_front and offset.length() < 15.0 * zoom

func start_approach() -> void:
	maneuver = Maneuver.APPROACH
	maneuver_timer = randf_range(0.8, 1.4)
	pass_side = -1.0 if randf() < 0.5 else 1.0
	sight.albedo_color = Color.ORANGE

func break_away(direction: Vector3) -> void:
	maneuver = Maneuver.BREAK_AWAY
	maneuver_timer = randf_range(1.1, 1.7)
	break_direction = (direction.cross(Vector3.UP) * pass_side - direction * 0.45).normalized()
	sight.albedo_color = Color.ORANGE

func update_pilot(dt: float) -> void:
	observation_timer -= dt
	if observation_timer <= 0:
		observation_timer = randf_range(0.25, 0.45)
		observed_position = ship.position
		observed_velocity = velocity
		if not freighter and observed_hp - enemy_hp >= EVADE_DAMAGE and maneuver != Maneuver.BREAK_AWAY:
			break_away((observed_position - enemy.position).normalized())
			observed_hp = enemy_hp

	var offset := observed_position - enemy.position
	var distance := offset.length() / zoom
	var direction := offset.normalized()
	if not freighter and enemy_systems.heat >= 70.0 and maneuver != Maneuver.BREAK_AWAY:
		break_away(direction)
	defend(enemy, enemy_systems, offset, not freighter and maneuver == Maneuver.BREAK_AWAY)
	if freighter:
		update_freighter(dt, offset)
		return
	var heading := direction
	var desired_velocity := Vector3.ZERO
	maneuver_timer -= dt
	match maneuver:
		Maneuver.APPROACH:
			var closing := clampf(distance - 8.0, -3.0, 8.0)
			desired_velocity = direction * closing + direction.cross(Vector3.UP) * pass_side * 2.2
			if distance < 15.0 and maneuver_timer <= 0:
				maneuver = Maneuver.AIM
				maneuver_timer = randf_range(0.5, 0.85)
				aim_error = randf_range(-0.09, 0.09)
				sight.albedo_color = Color.WHITE
		Maneuver.AIM:
			var lead := observed_velocity * minf(distance / ENEMY_SHOT_SPEED, 0.8)
			heading = (offset + lead).normalized().rotated(Vector3.UP, aim_error)
			if maneuver_timer <= 0:
				if enemy_systems.ready() and distance < 17.0 and -enemy.basis.z.normalized().dot(heading) > 0.99:
					launch(enemy, opponent.length * 0.5, true)
					enemy_systems.add_heat(7.0)
					break_away(direction)
				elif maneuver_timer < -0.7:
					break_away(direction)
		Maneuver.BREAK_AWAY:
			heading = break_direction
			desired_velocity = break_direction * 6.0
			if maneuver_timer <= 0:
				start_approach()
	steer_enemy(dt, heading, desired_velocity)

func update_freighter(dt: float, offset: Vector3) -> void:
	var course := escape_point - enemy.position
	if course.length() < opponent.length:
		escaped = true
		return
	steer_enemy(dt, course.normalized(), course.normalized() * float(opponent.cruise))
	update_freighter_turret(dt, offset)

func update_freighter_turret(dt: float, offset: Vector3) -> void:
	var aim := offset + observed_velocity * 0.35
	turret.global_rotation.y = rotate_toward(turret.global_rotation.y, atan2(-aim.x, -aim.z), 1.8 * dt)
	maneuver_timer -= dt
	sight.albedo_color = Color.WHITE if maneuver_timer < 0.65 else Color.ORANGE
	if enemy_systems.ready() and maneuver_timer <= 0 and offset.length() < 17.0 * zoom and -turret.global_basis.z.dot(aim.normalized()) > 0.99:
		launch(turret, 1.4, true)
		enemy_systems.add_heat(7.0)
		maneuver_timer = randf_range(2.5, 3.5)

func steer_enemy(dt: float, heading: Vector3, desired_velocity: Vector3) -> void:
	enemy_turn_rate = steer_ship(enemy, opponent, enemy_turn_rate, dt, heading, desired_velocity)

func steer_ship(body: CharacterBody3D, platform: Dictionary, turn_rate: float, dt: float, heading: Vector3, desired_velocity: Vector3) -> float:
	var error := angle_difference(body.rotation.y, atan2(-heading.x, -heading.z))
	var max_rate := deg_to_rad(float(platform.max_turn_deg))
	var angular_accel := float(platform.torque) / float(platform.inertia)
	var desired_rate := signf(error) * minf(max_rate, sqrt(2.0 * angular_accel * absf(error)))
	turn_rate = move_toward(turn_rate, desired_rate, angular_accel * dt)
	var before_turn := body.transform
	body.rotation.y += turn_rate * dt
	if yaw_blocked(body, before_turn):
		body.transform = before_turn
		turn_rate = 0.0
	# Visual bank: AI hulls lean into turns like the player's fighter, so the
	# bandit reads as a living ship instead of a sliding tile.
	var bank_limit := deg_to_rad(12.0)
	var ai_bank := clampf(turn_rate / max_rate, -1.0, 1.0) * bank_limit
	body.rotation.z = move_toward(body.rotation.z, ai_bank, bank_limit * 9.0 * dt)
	var delta_v := body.basis.inverse() * (desired_velocity.limit_length(platform.max_speed) - body.velocity)
	var longitudinal := float(platform.thrust if delta_v.z < 0 else platform.reverse) / float(platform.mass)
	var lateral := float(platform.lateral) / float(platform.mass)
	delta_v.x = clampf(delta_v.x, -lateral * dt, lateral * dt)
	delta_v.z = clampf(delta_v.z, -longitudinal * dt, longitudinal * dt)
	body.velocity = body.velocity + body.basis * delta_v
	move_piloted_ship(body, dt, turn_rate)
	return turn_rate

func move_piloted_ship(body: CharacterBody3D, _dt: float, _turn_rate: float) -> void:
	body.move_and_slide()

func refresh_status() -> void:
	telemetry.text = "Zielentfernung %.0f m" % ship.position.distance_to(enemy.position)
	status.text = "Gefecht  ·  Hülle %d/%d  ·  %s %d/%d" % [player_hp, MAX_HP, opponent.name, enemy_hp, enemy_max_hp()]
	mission_hint.text = combat_hint()

func combat_hint() -> String:
	var flight_hint := "  ·  WASD Schub  ·  loslassen bremst" if mouse_flight else ""
	return target_hint() + flight_hint

func draw_ring() -> void:
	super()
	draw_systems(ship, hull, player_systems)
	for contact in targets():
		draw_systems(contact, combat_platform(contact), systems_for(contact))

func draw_systems(body: Node3D, platform: Dictionary, systems: CombatSystems, show_heat := true) -> void:
	var center := camera.unproject_position(body.position)
	var radius := shield_radius(platform)
	if systems.hull_flash > 0.0:
		var edge := camera.unproject_position(body.position + Vector3.RIGHT * radius)
		var opacity := systems.hull_flash * 3.0
		ring.draw_arc(center, center.distance_to(edge), 0.0, TAU, 32, Color(Color.SALMON, opacity), 2.0, true)
	if systems.shield:
		var edge := PackedVector2Array()
		for i in range(25):
			var yaw := lerpf(-SHIELD_HALF_ARC, SHIELD_HALF_ARC, i / 24.0)
			var point := body.to_global(Vector3.FORWARD.rotated(Vector3.UP, yaw) * radius)
			edge.append(camera.unproject_position(point))
		var fill := edge.duplicate()
		fill.append(center)
		var flash := systems.shield_flash / 0.2
		ring.draw_colored_polygon(fill, Color(SHIELD_COLOR, 0.12 + 0.22 * flash))
		ring.draw_polyline(edge, SHIELD_COLOR.lerp(Color.WHITE, flash), 2.5, true)
	if not show_heat or (body != ship and body != locked and not systems.venting and systems.overload <= 0.0):
		return
	var below := camera.unproject_position(body.position + Vector3.BACK * radius)
	var width := 88.0 if body == ship else 60.0
	var bar := Rect2(Vector2(center.x - width * 0.5, below.y + 11.0), Vector2(width, 5))
	var color := HEAT_COLOR if systems.heat < 75.0 else Color.SALMON
	var label := "Hitze %d%%" % roundi(systems.heat)
	if systems.venting:
		label = "Entlüftung"
		color = SHIELD_COLOR
	elif systems.overload > 0.0:
		label = "Überlastet"
	ring.draw_rect(bar.grow(1.0), Color("#152736"))
	ring.draw_rect(Rect2(bar.position, Vector2(width * systems.heat / 100.0, bar.size.y)), color)
	ring.draw_string(ThemeDB.fallback_font, bar.position + Vector2(0, 19), label, HORIZONTAL_ALIGNMENT_CENTER, width, 13, color)
