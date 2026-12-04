extends Control

signal primary_action

const ACTIONS := [&"thrust_left", &"thrust_right", &"thrust_forward", &"thrust_reverse"]
var stick: VirtualJoystick
var fire_finger := -1
# Held mouse buttons that keep the guns firing.
var fire_buttons: Dictionary[int, bool] = {}
var drift := Vector2.ZERO
var thrust_arrow := Vector2.ZERO
var thrust_origin := Vector2.ZERO
var fire_position := Vector2.ZERO

func _ready() -> void:
	for action in ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
	clear()

func clear() -> void:
	if stick:
		remove_child(stick)
		stick.queue_free()
	for action in ACTIONS:
		Input.action_release(action)
	stick = VirtualJoystick.new()
	stick.joystick_mode = VirtualJoystick.JOYSTICK_DYNAMIC
	stick.visibility_mode = VirtualJoystick.VISIBILITY_WHEN_TOUCHED
	stick.joystick_size = 126
	stick.tip_size = 48
	stick.deadzone_ratio = 0.08
	stick.action_left = ACTIONS[0]
	stick.action_right = ACTIONS[1]
	stick.action_up = ACTIONS[2]
	stick.action_down = ACTIONS[3]
	add_child(stick)
	stick.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	stick.anchor_right = 0.5
	stick.offset_right = 0
	fire_finger = -1
	fire_buttons.clear()
	queue_redraw()

var firing_enabled := true

func set_firing_enabled(enabled: bool) -> void:
	firing_enabled = enabled
	if not enabled:
		fire_buttons.clear()
		fire_finger = -1
		queue_redraw()

func trigger_held() -> bool:
	return firing_enabled and (fire_finger >= 0 or not fire_buttons.is_empty())

func thrust_input() -> Vector2:
	return Vector2(Input.get_axis(ACTIONS[0], ACTIONS[1]), Input.get_axis(ACTIONS[3], ACTIONS[2]))

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		# Read here, ahead of the GUI: the joystick area would swallow the click.
		# Mouse events emulated from touches must not fire: the left thumb steers.
		if not event.pressed:
			fire_buttons.erase(event.button_index)
		elif firing_enabled and event.device != InputEvent.DEVICE_ID_EMULATION and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_XBUTTON1] \
				and not get_viewport().gui_get_hovered_control() is BaseButton:
			fire_buttons[event.button_index] = true
			primary_action.emit()
	elif event is InputEventScreenTouch:
		if not event.pressed and event.index == fire_finger:
			fire_finger = -1
			queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if firing_enabled and event is InputEventScreenTouch and event.pressed and not event.canceled:
		if fire_finger < 0 and event.position.x >= size.x * 0.5:
			fire_finger = event.index
			fire_position = event.position
			primary_action.emit()
			queue_redraw()
			get_viewport().set_input_as_handled()

func show_drift(value: Vector2) -> void:
	if not drift.is_equal_approx(value):
		drift = value
		queue_redraw()

func show_thrust(value: Vector2, origin: Vector2) -> void:
	if not thrust_arrow.is_equal_approx(value) or not thrust_origin.is_equal_approx(origin):
		thrust_origin = origin
		thrust_arrow = value
		queue_redraw()

enum Calibration { NONE, ALIGN, DONE }
var calibration := Calibration.NONE
var calibration_progress := 0.0
var pose_offset := Vector2.ZERO
var pose_pitch := 0.0
var pose_target := 50.0
const CAL_RADIUS := 70.0
const CAL_TOLERANCE_RADIUS := 22.0
const OK_COLOR := Color("#7fffd4")
const OFF_COLOR := Color("#ffb066")

# ALIGN: progress = hold 0..1, offset = pose error / tolerance (1 = edge, game axes).
# DONE: progress = fade-out 0..1.
func show_calibration(state: Calibration, progress := 0.0, offset := Vector2.ZERO, pitch := 0.0, target := 50.0) -> void:
	if state == Calibration.NONE and calibration == Calibration.NONE:
		return
	calibration = state
	calibration_progress = progress
	pose_offset = offset
	pose_pitch = pitch
	pose_target = target
	queue_redraw()

func draw_calibration() -> void:
	var center := size * 0.5
	var font := ThemeDB.fallback_font
	match calibration:
		Calibration.ALIGN:
			var inside := pose_offset.length() <= 1.0
			var color := OK_COLOR if inside else OFF_COLOR
			# Attitude target: the dot is where the ship would push; bring it to the centre.
			draw_arc(center, CAL_RADIUS, 0, TAU, 64, Color(1, 1, 1, 0.15), 6, true)
			if calibration_progress > 0:
				draw_arc(center, CAL_RADIUS, -PI / 2, -PI / 2 + TAU * clampf(calibration_progress, 0, 1), 64, OK_COLOR, 6, true)
			draw_arc(center, CAL_TOLERANCE_RADIUS, 0, TAU, 40, Color(OK_COLOR, 0.7), 1.5, true)
			var dot := Vector2(pose_offset.x, -pose_offset.y) * CAL_TOLERANCE_RADIUS
			dot = dot.limit_length(CAL_RADIUS - 8)
			draw_line(center, center + dot, Color(color, 0.5), 2, true)
			draw_circle(center + dot, 7, color)
			draw_side_view(center + Vector2(CAL_RADIUS + 70, 20), color)
			var hint := "Grundhaltung: %d° zu dir neigen, seitlich gerade" % roundi(pose_target)
			if inside:
				hint = "Genau so halten …"
			draw_string(font, center + Vector2(-CAL_RADIUS * 3, CAL_RADIUS + 30), hint,
				HORIZONTAL_ALIGNMENT_CENTER, CAL_RADIUS * 6, 16, Color("#c0d3e4"))
			draw_string(font, center + Vector2(-CAL_RADIUS * 3, CAL_RADIUS + 52),
				"Neigung %d° / %d°   ·   seitlich %+d°" % [roundi(pose_pitch), roundi(pose_target), roundi(pose_offset.x * 6.0)],
				HORIZONTAL_ALIGNMENT_CENTER, CAL_RADIUS * 6, 14, Color(color, 0.9))
		Calibration.DONE:
			var t := clampf(calibration_progress, 0, 1)
			var color := Color(0.5, 1, 0.7, 1.0 - t)
			draw_arc(center, CAL_RADIUS * (1.0 + 0.5 * t), 0, TAU, 64, color, 6 * (1.0 - t) + 1, true)
			draw_polyline(PackedVector2Array([center + Vector2(-16, 0), center + Vector2(-4, 12), center + Vector2(18, -14)]), color, 5, true)

# Side view of the phone: table line, target angle (ghost) and the current angle.
func draw_side_view(pivot: Vector2, color: Color) -> void:
	var length := 54.0
	draw_line(pivot + Vector2(-12, 0), pivot + Vector2(length + 12, 0), Color(1, 1, 1, 0.3), 2, true)
	var target := pivot + Vector2(cos(deg_to_rad(pose_target)), -sin(deg_to_rad(pose_target))) * length
	draw_dashed_line(pivot, target, Color(OK_COLOR, 0.6), 2, 5, true)
	var current_angle := deg_to_rad(clampf(pose_pitch, -10, 100))
	var tip := pivot + Vector2(cos(current_angle), -sin(current_angle)) * length
	draw_line(pivot, tip, color, 6, true)
	draw_arc(pivot, 20, -deg_to_rad(pose_target), 0, 16, Color(OK_COLOR, 0.5), 1, true)
	draw_string(ThemeDB.fallback_font, pivot + Vector2(-8, 22), "Seitenansicht", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.45))

func _draw() -> void:
	if calibration != Calibration.NONE:
		draw_calibration()
	if drift.length() > 0.15:
		var direction := drift.normalized()
		var start := thrust_origin + direction * 25
		var end := start + (drift * 11).limit_length(72)
		draw_dashed_line(start, end, Color("#e4e9f5"), 2, 5, true, true)
	if recovery_visible:
		draw_recovery_target()
	if thrust_arrow.length() > 0.06:
		var direction := Vector2(thrust_arrow.x, -thrust_arrow.y).normalized()
		var start := thrust_origin + direction * 24
		var end := start + direction * (10 + thrust_arrow.length() * 36)
		var tail := end - direction * 7
		var wing := direction.orthogonal() * 4
		draw_line(start, end, Color.AQUAMARINE, 2, true)
		draw_polyline(PackedVector2Array([tail + wing, end, tail - wing]), Color.AQUAMARINE, 2, true)
	if fire_finger >= 0:
		draw_arc(fire_position, 34, 0, TAU, 48, Color.SKY_BLUE, 2, true)

var recovery_target := Vector2.ZERO
var relative_motion := Vector2.ZERO
var recovery_color := Color.WHITE
var recovery_visible := false
var show_relative_motion := false

func show_recovery_target(point: Vector2, motion: Vector2, color: Color, show_motion: bool) -> void:
	recovery_target = point
	relative_motion = motion
	recovery_color = color
	recovery_visible = true
	show_relative_motion = show_motion
	queue_redraw()

func hide_recovery_target() -> void:
	recovery_visible = false
	queue_redraw()

func draw_recovery_target() -> void:
	var margin := Vector2(30, 100)
	var marker := recovery_target.clamp(margin, size - margin)
	if marker.distance_squared_to(recovery_target) > 1.0:
		var direction := marker.direction_to(recovery_target)
		var wing := direction.orthogonal() * 7
		draw_polyline(PackedVector2Array([marker - direction * 12 + wing, marker,
			marker - direction * 12 - wing]), recovery_color, 3, true)
		return
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var tip: Vector2 = marker + corner * 27
		draw_polyline(PackedVector2Array([tip - Vector2(corner.x * 9, 0), tip,
			tip - Vector2(0, corner.y * 9)]), recovery_color, 2, true)
	if show_relative_motion and relative_motion.length_squared() > 0.04:
		var delta := (relative_motion * 17).limit_length(75)
		var direction := delta.normalized()
		var start := marker + direction * 30
		var end := start + delta
		draw_line(start, end, recovery_color, 2, true)
		draw_polyline(PackedVector2Array([end - direction.rotated(0.6) * 7, end,
			end - direction.rotated(-0.6) * 7]), recovery_color, 2, true)
