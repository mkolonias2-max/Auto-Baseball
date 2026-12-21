extends "res://tests/test_mobile.gd"

func _snap(tag: String) -> void:
	await _settle()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("/tmp/ballpark-"+tag+".png")

func _exercise() -> void:
	var game: Control=load("res://scenes/clubhouse.tscn").instantiate()
	root.add_child(game)
	await _snap("menu")
	_tap("Recruit operators")
	await _snap("market")
	_tap("Recruit recommended squad")
	_tap("Open the draft room")
	await _snap("draft")
	_tap("Auto finish draft")
	await _snap("order")
	_tap("Play ball")
	_tap("Pause")
	var field: Control=game.get("diamond")
	var simulation: RefCounted=game.get("engine")
	simulation.step()
	field.set_process(false)
	field.call("_process",0.24)
	await _snap("pitch")
	while simulation.events.is_empty() or simulation.events.back().outcome not in ["SINGLE","DOUBLE","HOME_RUN"]:
		simulation.step()
	field.call("_process",1.01)
	await _snap("hit")
	quit(fails)
