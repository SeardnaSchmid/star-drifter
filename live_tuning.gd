extends Node
# Live tuning: res://tuning.cfg next to the project, hot-reloaded. Each
# [section] is bound to an object; every key sets that object's property of
# the same name. Save the file in any editor and the game applies it within
# POLL seconds – no restart. Unknown keys only warn.
#
# Values written from inside the game (e.g. the F1 menu) go back into the file
# line by line, so comments and layout survive.

signal reloaded

const PATH := "res://tuning.cfg"
const POLL := 0.5

var targets: Dictionary = {}  # section → Object
var config := ConfigFile.new()
var modified := 0
var clock := 0.0

func file_path() -> String:
	return ProjectSettings.globalize_path(PATH)

func bind(section: String, target: Object) -> void:
	targets[section] = target
	apply_section(section)

func _ready() -> void:
	reload()

func _process(dt: float) -> void:
	clock += dt
	if clock < POLL:
		return
	clock = 0.0
	if FileAccess.get_modified_time(file_path()) != modified:
		reload()

func reload() -> void:
	var path := file_path()
	if not FileAccess.file_exists(path):
		return
	modified = FileAccess.get_modified_time(path)
	var fresh := ConfigFile.new()
	var error := fresh.load(path)
	if error != OK:
		push_warning("tuning.cfg: parse error %d – keeping previous values" % error)
		return
	config = fresh
	for section in targets:
		apply_section(section)
	print("TUNING reloaded ", path)
	reloaded.emit()

func apply_section(section: String) -> void:
	var target: Object = targets.get(section)
	if target == null or not config.has_section(section):
		return
	for key in config.get_section_keys(section):
		var current: Variant = target.get(key)
		if current == null:
			push_warning("tuning.cfg: [%s] %s is not a property" % [section, key])
			continue
		var value: Variant = config.get_value(section, key)
		match typeof(current):
			TYPE_FLOAT: value = float(value)
			TYPE_INT: value = int(value)
			TYPE_BOOL: value = bool(value)
		target.set(key, value)

# Writes one value back into the file, keeping every other line as it is.
# No-op when the file already holds that value.
func store(section: String, key: String, value: Variant) -> void:
	if config.has_section_key(section, key) and config.get_value(section, key) == value:
		return
	var path := file_path()
	var lines := FileAccess.get_file_as_string(path).split("\n") if FileAccess.file_exists(path) else PackedStringArray()
	var entry := "%s=%s" % [key, var_to_str(value)]
	var in_section := false
	var section_end := -1
	var done := false
	for index in range(lines.size()):
		var line := lines[index].strip_edges()
		if line.begins_with("["):
			in_section = line == "[%s]" % section
			if in_section:
				section_end = index + 1
			continue
		if not in_section:
			continue
		if not line.is_empty() and not line.begins_with(";"):
			section_end = index + 1
		if line.get_slice("=", 0).strip_edges() == key:
			lines[index] = entry
			done = true
			break
	if not done:
		if section_end < 0:
			while not lines.is_empty() and lines[-1].strip_edges().is_empty():
				lines.remove_at(lines.size() - 1)
			lines.append("")
			lines.append("[%s]" % section)
			lines.append(entry)
		else:
			lines.insert(section_end, entry)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("tuning.cfg: cannot write %s" % path)
		return
	var text := "\n".join(lines)
	file.store_string(text if text.ends_with("\n") else text + "\n")
	file.close()
	config.set_value(section, key, value)
	modified = FileAccess.get_modified_time(path)
