extends Resource
# One highway link between two stops, referenced by id. Two-way by default:
# each direction rides its own carriageway (right-hand traffic). A one-way
# link gets a single gate; a closed link is out of service — its gates show,
# but no lane runs.

@export var a: String = ""
@export var b: String = ""
@export var one_way: bool = false
@export var closed: bool = false
# Gate distance from each end stop in metres; 0 uses the stop's own
# gate_offset (or the global default). A link can sit its gates farther
# out than the stop default when a neighbouring link's gates would
# otherwise overlap this lane near the stop.
@export var gate_offset: float = 0.0