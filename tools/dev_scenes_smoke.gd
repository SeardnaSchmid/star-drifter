extends SceneTree

func _init() -> void:
	var scene = load("res://konvoi.tscn").instantiate()
	scene.ready.connect(func():
		var scenes = preload("res://dev_scenes.gd")
		for def in scenes.SCENES:
			var ok: bool = scenes.load_scene(scene, def.id)
			print("scene ", def.id, ": ", ok, " pos=", scene.ship.position)
		print("dev scenes ok")
		quit())
	root.add_child(scene)