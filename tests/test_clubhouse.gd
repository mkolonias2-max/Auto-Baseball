extends SceneTree

var failures: int
var app: Control

func _initialize() -> void:
	call_deferred("_exercise")

func _require(check: bool, message: String) -> void:
	if not check:
		failures += 1
		printerr(message)

func _find_button(node: Node, title: String) -> Button:
	if node is Button and node.text == title:
		return node
	for child: Node in node.get_children():
		var found: Button = _find_button(child,title)
		if found != null:
			return found
	return null

func _press(title: String) -> bool:
	var button: Button = _find_button(root,title)
	_require(button != null,"Missing button "+title)
	if button == null:
		return false
	_require(not button.disabled,"Disabled button "+title)
	button.pressed.emit()
	return true

func _exercise() -> void:
	app = load("res://scenes/clubhouse.tscn").instantiate()
	var seed_override: String = OS.get_environment("AB_TEST_SEED")
	if not seed_override.is_empty():
		app.set("session_seed", int(seed_override))
	root.add_child(app)
	_require(app.get("career").state.operators.is_empty(), "Fresh career begins with zero operators")
	if not _press("Recruit operators") or not _press("Recruit recommended squad · $143/week"):
		quit(1)
		return
	for label: String in ["Standings","Back to clubhouse","Operator market","Trade proposal","Back to market","Release operator","Back to market","Back to clubhouse"]:
		if not _press(label):
			quit(1)
			return
	var starters: Dictionary = {}
	var career = app.get("career")
	var games_per_series: int = int(career.rules.games_per_series)
	var season_games: int = int(career.rules.series_per_season) * games_per_series
	var season_count: int = 20 if "--long" in OS.get_cmdline_user_args() else 1
	var extra: int = 0
	var total_runs: int = 0
	var total_pitches: int = 0
	for i: int in range(season_games * season_count + 1):
		if not _press("Open the draft room") or not _press("Auto finish draft") or not _press("Play ball") or not _press("Sim to final"):
			quit(1)
			return
		var engine = app.get("engine")
		for _frame: int in range(240):
			if engine.done:
				break
			await process_frame
		_require(engine.done,"Match did not finish")
		_require(engine.summary().innings >= 9,"Regulation was too short")
		_require(engine.summary().score[0] != engine.summary().score[1],"Match tied")
		var result: Dictionary = engine.summary()
		extra += int(result.innings > 9)
		for side: int in range(2):
			total_runs += int(result.score[side])
			total_pitches += int(result.pitches[side])
			var runs: int = 0
			for r: int in result.line_score[side]:
				runs += r
			_require(runs == result.score[side],"Line score did not reconcile")
			var pitch_sum: int = 0
			for player: Dictionary in result.individual[side].values():
				pitch_sum += int(player.pitches)
			_require(pitch_sum == result.pitches[side],"Individual pitches did not reconcile")
		var starter: String = app.get("starter_id")
		_require(not starters.has(starter),"Rotation repeated a pitcher")
		starters[starter] = true
		if not _press("Open box score") or not _press("Back to clubhouse"):
			quit(1)
			return
		if (i+1) % games_per_series == 0:
			starters.clear()
			if not _press("Weekly management") or not _press("Finish the week"):
				quit(1)
				return
		if (i+1) % season_games == 0:
			_require(career.state.season == (i+1) / season_games + 1,"Season did not roll")
			_require(_find_button(root,"Open the draft room") == null,"Season allowed bypassing the rookie decision")
			if not _press("Rookie draft decision") or not _press("Pass on the pick"):
				quit(1)
				return
	_require(career.state.debt == 0,"Default weekly allocation incurred debt")
	var before: Dictionary = career.state.duplicate(true)
	print("LONG total_games=",season_games*season_count+1," extras=",extra," runs=",total_runs," pitches=",total_pitches," cash=",before.cash," debt=",before.debt," rivals=",before.rivals.values().map(func(x):return x.size())," season_wins=",before.season_history.map(func(x):return x.wins)," champs=",before.season_history.map(func(x):return x.champion))
	root.remove_child(app)
	app.queue_free()
	app = load("res://scenes/clubhouse.tscn").instantiate()
	root.add_child(app)
	_require(app.get("career").state == before,"Saved season/series failed to re-open")
	print("Clubhouse: ",season_games * season_count + 1," games through UI; seasons=",season_count,"; exact reload and no default debt; failures=",failures)
	quit(failures)
