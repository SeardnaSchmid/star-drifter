extends RefCounted
# Choices from the scene picker that survive scene changes.

static var hull_id := "medium_fighter"
static var enemy_hull_id := "light_fighter"
static var nav_thrusters := false
static var loaded := false
# Zero before the first sector roll, or after explicitly choosing Solar.
static var sector_seed := 0
static var sector_selected_in_menu := false

# Tilt settings (degrees), saved on the device.
const SETTINGS_PATH := "user://settings.cfg"
const TILT_DEFAULTS := {"home_pitch": 15.0, "tilt_forward": 15.0, "tilt_back": 15.0, "tilt_side": 15.0, "deadzone": 5.0}
static var tilt := TILT_DEFAULTS.duplicate()
static var damping_percent := 0.0
static var flight_tuning: Dictionary = {}
static var settings_read := false

static func load_settings() -> void:
	if settings_read:
		return
	settings_read = true
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return
	damping_percent = clampf(float(config.get_value("flight", "damping_percent", 0.0)), 0, 100)
	var saved_tuning: Variant = config.get_value("flight", "tuning", {})
	if saved_tuning is Dictionary:
		flight_tuning = saved_tuning
	for key in TILT_DEFAULTS:
		tilt[key] = float(config.get_value("tilt", key, TILT_DEFAULTS[key]))

static func save_settings() -> Error:
	var config := ConfigFile.new()
	config.set_value("flight", "damping_percent", damping_percent)
	config.set_value("flight", "tuning", flight_tuning)
	for key in tilt:
		config.set_value("tilt", key, tilt[key])
	return config.save(SETTINGS_PATH)
