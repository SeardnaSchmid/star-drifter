extends Resource
# One stop of a level: a station, gate or test hub. The id is the stable name
# every other definition references; `LevelData.stops` preserves a deterministic
# order for iteration, while callers resolve positions through `stop(id)` and
# `stops_by_id` rather than treating indices as meaning.

enum Kind { PORT, RELAY, ASTEROID_STATION, TEST_HUB, GATE, JUMP_HOLE }

@export var id: String = ""
# Map units: world position = LevelData.map_origin + pos * metres_per_map_unit.
@export var pos: Vector3 = Vector3.ZERO
@export var kind: Kind = Kind.PORT
# Gate distance from this stop in metres along a highway; 0 uses the global
# highway default (GATE_OFFSET in konvoi.gd).
@export var gate_offset: float = 0.0
# Radar/sensor mark range in metres; 0 leaves the consumer default in charge.
@export var sensor_range: float = 0.0
# "Close enough to stop and look" range in metres; 0 disables the visit check.
@export var visit_range: float = 0.0