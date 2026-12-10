extends Resource
# A ship on rails near a stop: it runs a straight lane past the anchor and
# resets to its start once it passes the far end. Offsets are metres from the
# anchor stop; the lead places the ship that far (in seconds of travel) along
# the lane before the first frame, so it is already in view at a reset.

@export var anchor: String = ""
# Ship catalog id (ship_catalog.gd).
@export var hull: String = ""
@export var from_pos: Vector3 = Vector3.ZERO
@export var crossing: Vector3 = Vector3.ZERO
# Metres past the anchor's x where the ship loops back to its start.
@export var end_x: float = 0.0
@export var speed: float = 0.0
@export var lead_seconds: float = 0.0