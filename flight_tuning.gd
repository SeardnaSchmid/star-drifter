extends PanelContainer

signal values_changed(values: Dictionary)
signal editing_changed(editing: bool)

const Session := preload("res://game_session.gd")
const PARAMETERS := [
	{"id": "speed", "key": 0, "label": "Manövertempo", "unit": "m/s", "min": 2.0, "max": 400.0, "step": 5.0},
	{"id": "turn", "key": 0, "label": "Wendigkeit", "unit": "°/s", "min": 5.0, "max": 240.0, "step": 5.0},
	{"id": "thrust", "key": 0, "label": "Vorwärtsschub", "unit": "m/s²", "min": 0.3, "max": 80.0, "step": 1.0},
	{"id": "brake", "key": 0, "label": "Bremskraft", "unit": "%", "min": 25.0, "max": 250.0, "step": 10.0},
	{"id": "cruise", "key": 0, "label": "Cruise-Tempo", "unit": "m/s", "min": 5.0, "max": 390.0, "step": 5.0},
	{"id": "lateral", "key": 0, "label": "Seitenschub", "unit": "m/s²", "min": 0.1, "max": 60.0, "step": 0.5},
	{"id": "reverse", "key": 0, "label": "Rückschub", "unit": "m/s²", "min": 0.3, "max": 80.0, "step": 1.0},
	{"id": "boost", "key": 0, "label": "Nachbrenner-Bezugstempo", "unit": "m/s", "min": 2.0, "max": 410.0, "step": 5.0},
	{"id": "zoom_near", "key": 0, "label": "Flugzoom · Nahgrenze", "unit": "m", "min": 60.0, "max": 4000.0, "step": 25.0},
	{"id": "zoom_far", "key": 0, "label": "Flugzoom · Ferngrenze", "unit": "m", "min": 60.0, "max": 4000.0, "step": 25.0},
	{"id": "zoom_default", "key": 0, "label": "Flugzoom · Start", "unit": "m", "min": 60.0, "max": 4000.0, "step": 25.0},
	{"id": "radar", "key": 0, "label": "Radar-Ring", "unit": "%", "min": 15.0, "max": 50.0, "step": 1.0},
	{"id": "scan", "key": 0, "label": "Radar-Puls", "unit": "Hz", "min": 0.25, "max": 60.0, "step": 0.25},
	{"id": "thrust_view", "key": 0, "label": "Düsenanzeige", "unit": "", "min": 0.0, "max": 1.0, "step": 1.0,
		"choices": ["Eingabe", "Echter Schub"]},
]

var values: Dictionary
var defaults: Dictionary
var saved_values: Dictionary
var profile: String
var selected := 0
var selector := OptionButton.new()
var readout := Label.new()
var hint := Label.new()
var subtract := Button.new()
var add := Button.new()

func configure(profile_id: String, stock: Dictionary) -> void:
	profile = profile_id
	defaults = stock.duplicate()
	values = stock.duplicate()
	var saved: Variant = Session.flight_tuning.get(profile)
	if saved is Dictionary:
		for parameter in PARAMETERS:
			var id: String = parameter.id
			var value: Variant = saved.get(id)
			if (value is float or value is int) and is_finite(float(value)):
				values[id] = clampf(float(value), parameter.min, parameter.max)
	values["boost"] = maxf(values["speed"], values["boost"])
	values["zoom_far"] = maxf(values["zoom_near"], values["zoom_far"])
	saved_values = values.duplicate()

func _ready() -> void:
	hide()
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color("#142337f5")
	frame.border_color = Color("#446278")
	frame.set_border_width_all(1)
	frame.set_corner_radius_all(8)
	frame.content_margin_left = 14
	frame.content_margin_right = 14
	frame.content_margin_top = 12
	frame.content_margin_bottom = 12
	add_theme_stylebox_override("panel", frame)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 7)
	add_child(layout)
	var title := Label.new()
	title.text = "Flugabstimmung"
	title.add_theme_color_override("font_color", Color.AQUAMARINE)
	layout.add_child(title)
	for parameter in PARAMETERS:
		selector.add_item(parameter.label)
	selector.item_selected.connect(select_parameter)
	layout.add_child(selector)
	var adjustment := HBoxContainer.new()
	layout.add_child(adjustment)
	subtract.text = "−"
	subtract.custom_minimum_size = Vector2(44, 38)
	subtract.pressed.connect(func(): adjust(-1))
	adjustment.add_child(subtract)
	readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	readout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	readout.add_theme_font_size_override("font_size", 23)
	adjustment.add_child(readout)
	add.text = "+"
	add.custom_minimum_size = Vector2(44, 38)
	add.pressed.connect(func(): adjust(1))
	adjustment.add_child(add)
	var actions := HBoxContainer.new()
	layout.add_child(actions)
	for action in [["Standard", reset_parameter], ["Kopieren", copy_values], ["Verwerfen", func(): finish(false)], ["Speichern", func(): finish(true)]]:
		var button := Button.new()
		button.text = action[0]
		button.custom_minimum_size.y = 36
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(action[1])
		actions.add_child(button)
	hint.add_theme_font_size_override("font_size", 13)
	hint.modulate = Color("#a9c2d5")
	layout.add_child(hint)

func select_parameter(index: int) -> void:
	selected = index
	selector.select(index)
	refresh()

func open(index := 0) -> void:
	if not visible:
		show()
		editing_changed.emit(true)
	select_parameter(index)

func handle_key(key: Key) -> bool:
	for index in range(PARAMETERS.size()):
		if PARAMETERS[index].key != 0 and key == PARAMETERS[index].key:
			open(index)
			return true
	if visible and key in [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER]:
		finish(key != KEY_ESCAPE)
		return true
	return false

func handle_mouse(event: InputEventMouseButton) -> bool:
	if not visible or event.device == InputEvent.DEVICE_ID_EMULATION or selector.get_popup().visible:
		return false
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if event.pressed:
			adjust(1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
		return true
	if event.button_index == MOUSE_BUTTON_LEFT and event.pressed and not get_global_rect().has_point(event.position):
		finish.call_deferred(true)
		return true
	return false

func minimum(parameter: Dictionary) -> float:
	if parameter.id == "zoom_far":
		return values["zoom_near"]
	return values["speed"] if parameter.id == "boost" else parameter.min

func maximum(parameter: Dictionary) -> float:
	if parameter.id == "zoom_near":
		return values["zoom_far"]
	return values["boost"] if parameter.id == "speed" else parameter.max

func adjust(direction: int) -> void:
	var parameter: Dictionary = PARAMETERS[selected]
	set_value(clampf(values[parameter.id] + direction * parameter.step, minimum(parameter), maximum(parameter)))

func reset_parameter() -> void:
	var parameter: Dictionary = PARAMETERS[selected]
	set_value(defaults[parameter.id])

func set_value(value: float) -> void:
	var parameter: Dictionary = PARAMETERS[selected]
	values[parameter.id] = value
	# A stock reset can cross a limit set by the other speed control.
	if values["speed"] > values["boost"]:
		values["boost" if parameter.id == "speed" else "speed"] = value
	if values["zoom_near"] > values["zoom_far"]:
		values["zoom_far" if parameter.id == "zoom_near" else "zoom_near"] = value
	values_changed.emit(values)
	refresh()

func copy_values() -> void:
	var lines := PackedStringArray(["Star Drifter · %s" % profile])
	for parameter in PARAMETERS:
		lines.append("%s: %s %s" % [parameter.label, str(snappedf(values[parameter.id], 0.01)), parameter.unit])
	DisplayServer.clipboard_set("\n".join(lines))
	hint.text = "Flugwerte kopiert."

func refresh() -> void:
	var parameter: Dictionary = PARAMETERS[selected]
	var value: float = values[parameter.id]
	var amount := "%.0f" % value if is_equal_approx(value, roundf(value)) else "%.1f" % value
	if parameter.has("choices"):
		amount = parameter.choices[clampi(roundi(value), 0, parameter.choices.size() - 1)]
	readout.text = ("%s %s" % [amount, parameter.unit]).strip_edges()
	subtract.disabled = value <= minimum(parameter)
	add.disabled = value >= maximum(parameter)
	hint.text = "Werte werden im Flug sofort wirksam. F1 · Menü"

func finish(save: bool) -> void:
	if not visible:
		return
	if save and values != saved_values:
		var previous: Variant = Session.flight_tuning.get(profile)
		Session.flight_tuning[profile] = values.duplicate()
		var error := Session.save_settings()
		if error != OK:
			if previous == null:
				Session.flight_tuning.erase(profile)
			else:
				Session.flight_tuning[profile] = previous
			hint.text = "Speichern fehlgeschlagen · %s" % error_string(error)
			return
		saved_values = values.duplicate()
	elif not save:
		values = saved_values.duplicate()
		values_changed.emit(values)
	hide()
	editing_changed.emit(false)
