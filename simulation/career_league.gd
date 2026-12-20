extends RefCounted

## Reset standings and assign a double round robin without same-team or repeat-round collisions.
static func reset(s: Dictionary, r: Dictionary) -> void:
	var teams: Array = r.league.map(func(team: Dictionary) -> String: return team.id)
	s["standings"] = {}
	s["schedule"] = []
	for id: Variant in teams:
		s.standings[id] = {"wins": 0, "losses": 0}
	var ring: Array = teams.duplicate()
	for double_round: int in range(2):
		for _round: int in range(teams.size() - 1):
			var pairs: Array = []
			for i: int in range(teams.size() / 2):
				var pair: Array = [ring[i], ring[ring.size() - i - 1]]
				if double_round == 1:
					pair.reverse()
				pairs.append(pair)
			s.schedule.append(pairs)
			ring.insert(1, ring.pop_back())

## Return the club the player faces in the current series.
static func opponent_id(s: Dictionary) -> String:
	for pair: Array in s.schedule[int(s.series) - 1]:
		if "user" in pair:
			return str(pair[1] if pair[0] == "user" else pair[0])
	return ""

## Update all clubs once for the current scheduled game.
static func record_day(s: Dictionary, r: Dictionary, won: bool, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for pair: Array in s.schedule[int(s.series) - 1]:
		var winner: String = ""
		if "user" in pair:
			winner = "user" if won else opponent_id(s)
		else:
			var probability: float = 0.5 + _strength(pair[0], r) - _strength(pair[1], r)
			winner = pair[0] if rng.randf() < probability else pair[1]
		var loser: String = pair[1] if winner == pair[0] else pair[0]
		s.standings[winner].wins += 1
		s.standings[loser].losses += 1

## Return standings from best to worst, with stable alphabetical ties.
static func ranked(s: Dictionary) -> Array:
	var entries: Array = s.standings.keys()
	entries.sort_custom(func(a: String, b: String) -> bool:
		return s.standings[a].wins > s.standings[b].wins if s.standings[a].wins != s.standings[b].wins else a < b)
	return entries

static func _strength(id: String, r: Dictionary) -> float:
	for team: Dictionary in r.league:
		if team.id == id:
			return float(team.strength)
	return 0.5
