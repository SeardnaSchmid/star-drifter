extends Resource
# World furniture with its own silhouette: a wreck, a way station, a beacon.
# The offset is measured from the anchor stop (or anchor_pos when the anchor
# id is empty), in metres; rot turns the landmark around Y in radians.
# A way station rides a link instead: anchor_link names the link as "a>b",
# `along` runs metres from the link's entry ring and `side` metres sideways
# from the lane.

enum Kind { WRECK, WAYSTATION, BEACON }

@export var id: String = ""
@export var kind: Kind = Kind.WRECK
@export var anchor: String = ""
@export var anchor_pos: Vector3 = Vector3.ZERO
@export var anchor_link: String = ""
@export var along: float = 0.0
@export var side: float = 0.0
@export var offset: Vector3 = Vector3.ZERO
@export var rot: float = 0.0
# Radar/sensor mark range in metres; 0 leaves the consumer default in charge.
@export var sensor_range: float = 0.0
# "Close enough to stop and look" range in metres; 0 disables the visit check.
@export var visit_range: float = 0.0
# Seed of the landmark's scatter (debris field around a wreck).
@export var seed: int = 0
# Part name -> Colour; empty lets the builder use its stock palette.
@export var palette: Dictionary = {}
@export var hidden := false
