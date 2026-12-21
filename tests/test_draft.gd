extends SceneTree

const Draft = preload("res://simulation/draft.gd")
const Assignment = preload("res://simulation/maximum_assignment.gd")
const Core = preload("res://simulation/match_engine.gd")

func _initialize() -> void:
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/avatars.json"))
	if not _check(catalog) or not _check_auto_finish(catalog):
		quit(1)
		return
	print("Draft checks passed: 50 unique historical avatars, 250 dated forms, Lincecum peak, 20 legal and reproducible position-by-position drafts, and one complete draft-to-match simulation.")
	quit(0)

func _check(catalog: Dictionary) -> bool:
	var seen: Dictionary = {}
	var forms_count: int = 0
	for player: Dictionary in catalog.players:
		if seen.has(player.id) or player.forms.size() != {"charlie_ferguson":4,"shohei_ohtani":6}.get(player.id,5):
			return false
		seen[player.id] = true
		forms_count += player.forms.size()
	if seen.size() != 50 or forms_count != 250 or not seen.has("tim_lincecum"):
		return false
	var saw_prime: bool = false
	for seed_value: int in range(20):
		var a = Draft.new(catalog, seed_value)
		var b = Draft.new(catalog, seed_value)
		if a.forms != b.forms or a.current_team != b.current_team:
			return false
		for player: Dictionary in a.forms:
			if player.id == "tim_lincecum" and int(player.year) in [2008, 2009, 2010]:
				saw_prime = true
		if a.apply("unknown"):
			return false
		var moves: int = 0
		while a.stage != "complete" and moves < 26:
			if a.stage == "pick":
				var slot: String = Draft.PICK_ORDER[(moves-4)/2]
				if a.active_position() != slot or a.available().is_empty():
					return false
				for option: Dictionary in a.available():
					if not slot in option.positions:
						return false
				for outsider: Dictionary in a.forms:
					if not slot in outsider.positions and not a.unavailable.has(outsider.id):
						var snapshot: Array = a.teams.duplicate(true)
						if a.apply(outsider.id) or a.teams != snapshot:
							return false
						break
			if not a.auto_pick() or not b.auto_pick() or a.teams != b.teams:
				return false
			moves += 1
		if a.stage != "complete" or moves != 26:
			return false
		var rosters: Dictionary = a.matchup()
		var drafted: Dictionary = {}
		for side: int in range(2):
			if a.teams[side].bans.size() != 2 or a.teams[side].picks.size() != 11:
				return false
			var lineup: Array = rosters.away.duplicate() if side == 0 else rosters.home.duplicate()
			lineup.append(rosters.pitchers[side])
			lineup.append(rosters.bullpens[side][0])
			for player: Dictionary in lineup:
				if drafted.has(player.id) or not player.id in a.teams[side].picks or not player.position in player.positions or a.assigned_positions.get(player.id) != player.position:
					return false
				drafted[player.id] = true
		if seed_value == 0:
			var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
			var game = Core.new(rosters, rules, seed_value)
			for i: int in range(20000):
				if game.done:
					break
				game.step()
			if not game.done or game.inning < 9 or game.score[0] == game.score[1]:
				return false
	return saw_prime

func _check_auto_finish(catalog: Dictionary) -> bool:
	# Greedy would spend the flexible player on the first role. The global plan
	# uses a slightly weaker first option to cover the otherwise empty next role.
	var blocking: float = Assignment.UNQUALIFIED
	if Assignment.solve([[99.0,98.0,77.0],[95.0,blocking,75.0]]) != PackedInt32Array([1,0]):
		push_error("The planner chose the highest local rating instead of the strongest roster.")
		return false
	if not Assignment.solve([[81.0,blocking],[79.0,blocking]]).is_empty():
		push_error("The planner returned an illegal assignment.")
		return false
	for seed_value: int in range(10,30):
		var d = Draft.new(catalog, seed_value)
		while d.stage == "ban":
			if not d.auto_pick():
				return false
		var side: int = d.current_team
		var options: Array = d.available()
		if options.is_empty():
			return false
		# Deliberately use a manual choice before Auto finish.
		var manual: String = options.back().id
		if not d.apply(manual) or not d.finish_automatically():
			return false
		if d.teams[side].picks[0] != manual or d.assigned_positions.get(manual) != "SP":
			return false
		if d.matchup().pitchers[side].id != manual:
			return false
	print("Auto finish: tested global fit, impossible assignments and 20 manual-to-auto drafts.")
	return true
