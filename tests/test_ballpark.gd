extends "res://tests/test_mobile.gd"

func _exercise() -> void:
	var game: Control=load("res://scenes/clubhouse.tscn").instantiate()
	root.add_child(game)
	_tap("Recruit operators")
	_tap("Recruit recommended squad")
	_tap("Fixtures")
	_tap("Back to clubhouse")
	_tap("Open the draft room")
	_tap("Draft board")
	_tap("Back to picks")
	var draft: RefCounted=game.get("draft")
	while draft.stage=="ban":
		var options: Array=draft.available()
		draft.apply(options.back().id)
		if draft.current_team==0:
			draft.apply(draft.available().back().id)
	if draft.current_team==0:
		draft.apply("tim_lincecum")
	_require(draft.apply("charlie_ferguson"),"Starter eligibility")
	_require(draft.finish_automatically(),"Legal reserve DH")
	game.call("_lineup")
	_tap("Hit with starter")
	var snapshot: Dictionary=game.get("career").state.duplicate(true)
	_tap("Project matchup")
	for i: int in range(500):
		if _nodes(game,"Label").any(func(label: Label) -> bool: return label.text.begins_with("Small sample.")):
			break
		await process_frame
	_require(_nodes(game,"Label").any(func(label: Label) -> bool: return label.text.begins_with("Small sample.")),"Projection finished")
	_require(snapshot==game.get("career").state,"Scouting did not spend the real game")
	_tap("Back to lineup")
	_tap("Play ball")
	_tap("Camera")
	_tap("Full field")
	_tap("Sim to final")
	var sim: RefCounted=game.get("engine")
	while not sim.done:
		await process_frame
	var side: int=game.get("managed_side")
	var row: Dictionary=sim.individual[side]["charlie_ferguson"]
	_require(row.pitches>0 and row.PA>=3,"Combined pitcher and DH row")
	var career: RefCounted=game.get("career")
	var op: Dictionary=career.state.operators[game.get("starter_id")]
	_require(op.reps.has("charlie_ferguson/P") and op.reps.has("charlie_ferguson/B"),"Dual mastery")
	_tap("Open box score")
	game.call("_review",sim.events.back())
	_tap("Back to box score")
	_tap("Back to clubhouse")
	_tap("Club records")
	_require(career.state.diary.size()==1,"History")
	print("Ballpark: dual duty, review, mastery and history failures ",fails)
	quit(fails)
