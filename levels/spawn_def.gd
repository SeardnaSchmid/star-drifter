extends Resource
# A ready-made situation for the dev menu (or `-- --scene=<id>`): where the
# ship drops into the world and with which speed. `kind` names the placement
# the dev scene code performs; `target` is the stop or landmark id the offset
# and heading are measured from.

@export var id: String = ""
@export var label: String = ""
@export var kind: String = ""
@export var target: String = ""
@export var offset: Vector3 = Vector3.ZERO
@export var heading: Vector3 = Vector3.ZERO
@export var speed: float = 0.0