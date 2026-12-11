extends Resource
# A level: the stops, highway links and world furniture of one sector.
#
# Units: stop positions are in map units (one unit = metres_per_map_unit
# metres); everything else — offsets, ranges, speeds — is in metres and
# seconds. World position = map_origin + pos * metres_per_map_unit.
#
# The stop order in `stops` is deterministic for iteration and serialization;
# callers resolve positions by id. Definitions for fields, landmarks, traffic
# and dev spawns are consumed by the builders in `builders/`.

const StopDef := preload("res://levels/stop_def.gd")
const LinkDef := preload("res://levels/link_def.gd")
const FieldDef := preload("res://levels/field_def.gd")
const LandmarkDef := preload("res://levels/landmark_def.gd")
const TrafficDef := preload("res://levels/traffic_def.gd")
const SpawnDef := preload("res://levels/spawn_def.gd")

@export var display_name: String = ""
@export var metres_per_map_unit: float = 1000.0
@export var map_origin: Vector3 = Vector3.ZERO
# Sky/background parameters; empty until the background becomes data.
@export var background: Dictionary = {}

@export var stops: Array[StopDef] = []
@export var links: Array[LinkDef] = []
# Survey routes join named sites reached in free flight. They have no highway rings.
@export var survey_routes: Array[PackedStringArray] = []
@export var fields: Array[FieldDef] = []
@export var landmarks: Array[LandmarkDef] = []
@export var traffic: Array[TrafficDef] = []
@export var spawns: Array[SpawnDef] = []

func stop_index(id: String) -> int:
	for index in range(stops.size()):
		if stops[index].id == id:
			return index
	return -1

func stop_names() -> Array[String]:
	var names: Array[String] = []
	for stop in stops:
		names.append(stop.id)
	return names

# The links a highway can run on: everything not closed, in data order.
func open_links() -> Array[LinkDef]:
	var open: Array[LinkDef] = []
	for link in links:
		if not link.closed:
			open.append(link)
	return open

# Open links as stop-index pairs — the shape the leg arithmetic works on.
func open_link_indices() -> Array[Vector2i]:
	var pairs: Array[Vector2i] = []
	for link in open_links():
		pairs.append(Vector2i(stop_index(link.a), stop_index(link.b)))
	return pairs

# World positions of the stops in metres. `node_transform` lets a scene node
# place the sector (the editor map node carries it today).
func world_positions(node_transform := Transform3D()) -> PackedVector3Array:
	var points := PackedVector3Array()
	for stop in stops:
		points.append(map_origin + node_transform * stop.pos * metres_per_map_unit)
	return points