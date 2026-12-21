extends RefCounted

const Assignment = preload("res://simulation/maximum_assignment.gd")

## Owns fictional operator progression; historical avatars never change in the catalog.
const SCHEMA: int = 2
const League = preload("res://simulation/career_league.gd")
const Market = preload("res://simulation/career_market.gd")
const FIELD_ROLES: Array[String] = ["C", "1B", "2B", "3B", "SS", "LF", "CF", "RF", "DH"]
const BAT_SKILLS: Array[String] = ["contact", "power", "eye", "speed", "fielding", "arm"]
const PITCH_SKILLS: Array[String] = ["velocity", "control", "movement", "stamina"]

var rules: Dictionary
var state: Dictionary

## Create a standalone serializable career with a fixed seed and a fictional operator roster.
func _init(config: Dictionary, seed_value: int, empty_start: bool = true) -> void:
	rules = config.duplicate(true)
	var ops: Dictionary = {}
	for row: Dictionary in rules.operators:
		var operator: Dictionary = row.duplicate(true)
		operator.salary = int(operator.salary)
		operator.merge({"fatigue": 0.0, "xp": 0, "level": 1, "age": 25, "aptitude": 61, "contract_years": 2})
		ops[operator.id] = operator
	var facilities: Dictionary = {}
	for key: String in rules.facilities:
		facilities[key] = {"level": 0, "weeks_left": 0}
	state = {
		"schema": SCHEMA, "seed": str(seed_value), "season": 1, "series": 1, "game": 1,
		"wins": 0, "losses": 0, "cash": int(rules.starting_cash), "debt": 0, "operators": {} if empty_start else ops, "opening_recruitment": empty_start,
		"started_this_series": [], "facilities": facilities, "season_history": [], "results": [],
		"career_day": 0, "market": [], "market_serial": 0, "market_actions": {}, "cooldown": [],
		"dead_salary": [], "rivals": {}, "rookie_pool": [], "rookie_order": [], "meta": "balanced",
		"league_totals": {"runs": 0, "home_runs": 0, "strikeouts": 0, "plate_appearances": 0},
		"standings": {}, "schedule": []
	}
	League.reset(state, rules)
	Market.open_window(state, rules.market, next_game_seed())
	for team: Dictionary in rules.league:
		if team.id != "user":
			state.rivals[team.id] = Market.generate(state, rules.market, 4, next_game_seed() + int(state.market_serial))
	if empty_start:
		var alternates: Array = Market.generate(state, rules.market, ops.size(), seed_value + 991)
		state.market = ops.values().duplicate(true)
		var count: int = 0
		for recommended: Dictionary in ops.values():
			var alt: Dictionary = alternates[count]
			alt.roles = recommended.roles.duplicate()
			alt.salary = maxi(4, int(recommended.salary) + (count % 3) - 2)
			alt.age = maxi(25, int(alt.age))
			state.market.append(alt)
			count += 1


## Deterministically derive the next game seed from the committed career position.
func next_game_seed() -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(state.seed) + int(state.season) * 1000003 + int(state.series) * 1009 + int(state.game)
	return rng.randi()

## Return available starting pitchers without exposing mutable player state.
func starter_options() -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	if awaiting_week():
		return options
	for op: Dictionary in state.operators.values():
		if "SP" in op.roles and not op.id in state.started_this_series:
			options.append(op.duplicate(true))
	return options

## Return bullpen operators available for the game; fatigued pitchers remain legal but less effective.
func bullpen_options(starter_id: String) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	for op: Dictionary in state.operators.values():
		if op.id != starter_id and "RP" in op.roles:
			options.append(op.duplicate(true))
	options.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.fatigue) < float(b.fatigue) if a.fatigue != b.fatigue else str(a.id) < str(b.id))
	return options

## Choose distinct pitchers for their jobs, respecting starts already used in this series.
func preferred_pitching_pair(starter_lock: String = "") -> Array[String]:
	var best: float = -INF
	var pair: Array[String] = ["",""]
	for starter: Dictionary in starter_options():
		if not starter_lock.is_empty() and starter.id != starter_lock:
			continue
		var strength: float = float(position_rating(starter,"SP")) - float(starter.fatigue) * 0.22
		var reliefs: Array[Dictionary] = bullpen_options(str(starter.id))
		if reliefs.is_empty() and strength > best:
			pair = [str(starter.id),""]
			best = strength
		for relief: Dictionary in reliefs:
			var relief_strength: float = float(position_rating(relief,"RP")) - float(relief.fatigue) * 0.22
			if strength + 0.65 * relief_strength > best:
				best = strength + 0.65 * relief_strength
				pair = [str(starter.id),str(relief.id)]
	return pair

## Opening recruitment offers a legal roster without requiring a first-game result.
func recruitment_open() -> bool:
	return bool(state.get("opening_recruitment", false))

func opening_blockers() -> Array[String]:
	var blockers: Array[String] = []
	var starters: int = 0
	var relievers: int = 0
	var relief_only: bool = false
	for op: Dictionary in state.operators.values():
		if "SP" in op.roles:
			starters += 1
		if "RP" in op.roles:
			relievers += 1
			relief_only = relief_only or not "SP" in op.roles
	if starters < int(rules.games_per_series):
		blockers.append("%d more SP" % (int(rules.games_per_series) - starters))
	if not (relief_only or relievers >= 2):
		blockers.append("an available RP")
	var open_roles: Array[String] = []
	for role: String in FIELD_ROLES:
		var found: bool = false
		for op: Dictionary in state.operators.values():
			if role in op.roles:
				found = true
				break
		if not found:
			open_roles.append(role)
	if not open_roles.is_empty():
		blockers.append("coverage at " + ", ".join(open_roles))
	elif not _match_roles(state.operators.values(), FIELD_ROLES, 0, {}):
		blockers.append("nine distinct lineup operators")
	return blockers

func recruit_recommended_squad() -> bool:
	if not recruitment_open() or not state.operators.is_empty():
		return false
	var before: Dictionary = state.duplicate(true)
	for row: Dictionary in rules.operators:
		if negotiate_sign(str(row.id), int(row.salary)).status != "accepted":
			state = before
			return false
	if not opening_blockers().is_empty():
		state = before
		return false
	return true

## Return whether the player must allocate the weekly activity budget before playing again.
func awaiting_week() -> bool:
	return int(state.game) > int(rules.games_per_series)

## Maximize total effective position skill rather than filling slots greedily.
func field_assignments() -> Dictionary:
	var operators: Array = state.operators.values()
	var weights: Array = []
	for position: String in FIELD_ROLES:
		var row: Array[float] = []
		for op: Dictionary in operators:
			row.append(float(position_rating(op,position)) - float(op.fatigue)*0.12 if position in op.roles else Assignment.UNQUALIFIED)
		weights.append(row)
	var chosen: PackedInt32Array = Assignment.solve(weights)
	var positions: Dictionary = {}
	for i: int in range(chosen.size()):
		positions[FIELD_ROLES[i]] = str(operators[chosen[i]].id)
	return positions

func field_operator(position: String) -> String:
	return str(field_assignments().get(position, ""))

## Position-specific ability; independent of the historical avatar assigned.
func position_rating(op: Dictionary, position: String) -> int:
	var role_index: int = op.roles.find(position)
	if role_index < 0:
		return 0
	var authored: Dictionary = op.get("position_ratings", {})
	var variation: int = int(("%s:%s" % [op.id, position]).hash() % 13) - 6
	var base: int = int(authored.get(position, int(op.get("aptitude", 60)) + 8 + variation - 10 * role_index))
	return clampi(base + int(op.get("level", 1)) - 1, 25, 100)

## Combine avatar and operator into a disposable match input, never altering either source record.
func bind_avatar(avatar: Dictionary, operator_id: String, pitching: bool = false) -> Dictionary:
	if not state.operators.has(operator_id):
		return {}
	var op: Dictionary = state.operators[operator_id]
	var result: Dictionary = avatar.duplicate(true)
	var names: Array[String] = PITCH_SKILLS if pitching else BAT_SKILLS
	var position: String = str(avatar.get("position", "SP" if pitching and "SP" in op.roles else op.roles[0]))
	var capacity: int = position_rating(op, position)
	if position=="DH" and capacity==0 and "SP" in op.roles:
		capacity=int(op.aptitude)
	var mastery: float = (float(capacity) - 66.0) * 0.26
	mastery += familiarity(op,str(avatar.get("id","")),pitching)
	var fatigue: float = float(op.fatigue) * float(rules.fatigue_stat_penalty)
	for skill: String in names:
		if result.has(skill):
			result[skill] = clampf(float(result[skill]) + mastery - fatigue, 1.0, 100.0)
	result["operator_id"] = operator_id
	result["operator_name"] = op.name
	result["operator_fatigue"] = op.fatigue
	result["operator_mastery_bonus"] = mastery
	result["operator_position_rating"] = capacity
	return result

## Advance the result only when the starter and every reported relief appearance are legal.
func record_game(starter_id: String, won: bool, relief_usage: Dictionary = {}, game_totals: Dictionary = {}) -> bool:
	if awaiting_week() or not state.operators.has(starter_id) or (recruitment_open() and not opening_blockers().is_empty()):
		return false
	if starter_id in state.started_this_series or not "SP" in state.operators[starter_id].roles:
		return false
	for id: Variant in relief_usage:
		var amount: Variant = relief_usage[id]
		if not state.operators.has(id) or id == starter_id or not "RP" in state.operators[id].roles:
			return false
		if not (amount is int or amount is float) or not is_finite(float(amount)) or float(amount) < 0.0:
			return false
	League.record_day(state, rules, won, next_game_seed() + 917)
	state.career_day += 1
	if recruitment_open():
		state.opening_recruitment = false
		state.market.clear()
		Market.open_window(state, rules.market, next_game_seed() + 811)
	for key: String in state.league_totals:
		state.league_totals[key] += maxi(0, int(game_totals.get(key, 0)))
	_service_dead_salary()
	state.started_this_series.append(starter_id)
	for op: Dictionary in state.operators.values():
		op.fatigue = maxf(0.0, float(op.fatigue) - float(rules.between_game_recovery))
		if op.id == starter_id:
			op.fatigue = minf(float(rules.fatigue_max), float(op.fatigue) + float(rules.starter_fatigue))
		elif relief_usage.has(op.id):
			op.fatigue = minf(float(rules.fatigue_max), float(op.fatigue) + float(relief_usage[op.id]) * float(rules.relief_fatigue_per_pitch))
		op.fatigue = _quantize_fatigue(float(op.fatigue))
		if op.id == starter_id or not "SP" in op.roles and not "RP" in op.roles or float(relief_usage.get(op.id, 0)) > 0.0:
			_grant_xp(op, int(rules.xp_per_appearance))
	if won:
		state.wins += 1
	else:
		state.losses += 1
	_earn(int(rules.win_revenue) if won else int(rules.loss_revenue))
	var logged_relief: Dictionary = {}
	for id: Variant in relief_usage:
		logged_relief[id] = float(relief_usage[id])
	state.results.append({"series": int(state.series), "game": int(state.game), "won": won, "starter_id": starter_id, "relief_usage": logged_relief})
	state.game += 1
	return true

## Queue an upgrade; only one project can occupy a facility at a time.
func buy_facility(key: String) -> bool:
	if not state.facilities.has(key):
		return false
	var facility: Dictionary = state.facilities[key]
	var cost: int = facility_cost(key)
	if int(facility.weeks_left) > 0 or int(facility.level) >= int(rules.facility_max_level) or int(state.cash) < cost:
		return false
	state.cash -= cost
	facility.weeks_left = int(rules.facilities[key].weeks)
	return true

## Return the current price to upgrade the specified facility.
func facility_cost(key: String) -> int:
	if not state.facilities.has(key):
		return 0
	return int(rules.facilities[key].cost) * (int(state.facilities[key].level) + 1)

## Return operator payroll per management week.
func weekly_payroll() -> int:
	var total: int = 0
	for op: Dictionary in state.operators.values():
		total += int(op.salary)
	return total

## Spend exactly the attention budget; settle payroll, progress upgrades and roll the series or season.
func allocate_week(training: int, marketing: int, rest: int) -> bool:
	if not awaiting_week() or mini(training, mini(marketing, rest)) < 0 or training + marketing + rest != int(rules.weekly_attention):
		return false
	var training_bonus: int = int(state.facilities.training.level) * int(rules.facilities.training.xp_per_training)
	var medical_bonus: int = int(state.facilities.medical.level) * int(rules.facilities.medical.recovery_per_week)
	for op: Dictionary in state.operators.values():
		_grant_xp(op, int(rules.xp_per_training + training_bonus) * training)
		op.fatigue = _quantize_fatigue(maxf(0.0, float(op.fatigue) - int(rules.weekly_recovery_base) - rest * int(rules.recovery_per_rest) - medical_bonus))
	_earn(int(rules.weekly_league_distribution) + marketing * int(rules.marketing_revenue_each))
	var wage: int = weekly_payroll()
	state.debt += maxi(0, wage - int(state.cash))
	state.cash = maxi(0, int(state.cash) - wage)
	for facility: Dictionary in state.facilities.values():
		if int(facility.weeks_left) > 0:
			facility.weeks_left -= 1
			if int(facility.weeks_left) == 0:
				facility.level += 1
	state.game = 1
	state.series += 1
	state.started_this_series.clear()
	if int(state.series) > int(rules.series_per_season):
		var rank: Array = League.ranked(state)
		state.season_history.append({"season": int(state.season), "wins": int(state.wins), "losses": int(state.losses), "champion": rank[0]})
		_prepare_rookie_draft(rank)
		state.season += 1
		state.series = 1
		state.wins = 0
		state.losses = 0
		state.results.clear()
		League.reset(state, rules)
	Market.open_window(state, rules.market, next_game_seed())
	return true

## Return the actual current scheduled opponent, not a cosmetic label.
func opponent() -> Dictionary:
	var id: String = League.opponent_id(state)
	for team: Dictionary in rules.league:
		if team.id == id:
			return team.duplicate(true)
	return {}

## Return wins/losses snapshots in standings order.
func standings() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for id: Variant in League.ranked(state):
		rows.append({"id": id, "wins": int(state.standings[id].wins), "losses": int(state.standings[id].losses)})
	return rows

## Pay for a single full reroll per series, using the same deterministic career seed.
func refresh_market() -> bool:
	var price: int = int(rules.market.refresh_cost)
	if recruitment_open() or int(state.market_actions.get("refresh", 0)) < 1 or int(state.cash) < price:
		return false
	state.market_actions.refresh -= 1
	state.cash -= price
	state.market = Market.generate(state, rules.market, int(rules.market.size), next_game_seed() + int(state.market_serial))
	return true

## Evaluate an offered salary and playing-time promise, charging cash only when accepted.
func negotiate_sign(id: String, salary: int, promised_games: int = 0) -> Dictionary:
	var op: Dictionary = Market.find(state.market, id)
	if op.is_empty() or (not recruitment_open() and int(state.market_actions.sign) < 1):
		return _offer("rejected", "Player not available or signing limit reached.")
	if salary < int(op.salary):
		return _offer("countered", "The operator wants at least %d salary." % int(op.salary), {"salary": int(op.salary)})
	var min_games: int = int(rules.market.minimum_promise_games)
	if int(op.age) <= int(rules.market.youth_promise_age) and promised_games < min_games:
		return _offer("countered", "This young operator wants at least %d appearances in a series." % min_games, {"promised_games": min_games})
	var charge: int = ceili(salary * float(rules.market.signing_fee))
	if weekly_payroll() + salary > int(rules.market.salary_cap) or int(state.cash) < charge:
		return _offer("rejected", "Cannot pay signing fee or fit weekly payroll cap.")
	op.salary = salary
	op["promised_games"] = promised_games
	state.cash -= charge
	if not recruitment_open():
		state.market_actions.sign -= 1
	state.operators[id] = op
	state.market = state.market.filter(func(row: Dictionary) -> bool: return row.id != id)
	return _offer("accepted", "Agreed; signing fee %d." % charge)

## Evaluate an operator-for-operator proposal using one deterministic same-input roll per series.
func negotiate_trade(rival_id: String, outgoing_id: String, incoming_id: String, cash_add: int = 0) -> Dictionary:
	if int(state.market_actions.trade) < 1 or not state.rivals.has(rival_id) or not state.operators.has(outgoing_id):
		return _offer("rejected", "Trade unavailable or proposal limit reached.")
	var incoming: Dictionary = Market.find(state.rivals[rival_id], incoming_id)
	if incoming.is_empty() or cash_add < 0 or int(state.cash) < cash_add:
		return _offer("rejected", "The incoming operator or offered cash is unavailable.")
	var outgoing: Dictionary = state.operators[outgoing_id]
	if not _safe_departure(outgoing_id, incoming) or weekly_payroll() - int(outgoing.salary) + int(incoming.salary) > int(rules.market.salary_cap):
		return _offer("rejected", "Would break squad coverage, the active rotation, or the payroll cap.")
	var rng := RandomNumberGenerator.new()
	rng.seed = next_game_seed() + rival_id.hash() + outgoing_id.hash() + incoming_id.hash()
	var threshold: float = float(rules.market.trade_threshold)
	var margin: float = Market.value(outgoing, rules.market) - Market.value(incoming, rules.market)
	margin *= 1.0 + rng.randf_range(-float(rules.market.trade_variance), float(rules.market.trade_variance))
	margin += cash_add * 0.35
	if margin <= threshold:
		var ask: int = 1 + floori((threshold - margin) / 0.35) + cash_add
		if ask > mini(75, int(state.cash)):
			state.market_actions.trade -= 1
			return _offer("rejected", "The other club values their operator more and won't negotiate on this offer.")
		return _offer("countered", "The other club would accept with %d total cash." % ask, {"cash": ask})
	state.market_actions.trade -= 1
	state.cash -= cash_add
	state.operators.erase(outgoing_id)
	state.operators[incoming_id] = incoming
	state.rivals[rival_id] = state.rivals[rival_id].filter(func(row: Dictionary) -> bool: return row.id != incoming_id)
	state.rivals[rival_id].append(outgoing)
	return _offer("accepted", "Both clubs agreed. Paid %d cash." % cash_add)

## Release an operator only if remaining legal positions and starting opportunities are intact.
func release_operator(id: String) -> Dictionary:
	if recruitment_open() and state.operators.has(id):
		var released: Dictionary = state.operators[id].duplicate(true)
		# Return candidates to the opening pool so an incomplete roster can always
		# undo a bad signing. The original signing fee is not refunded.
		state.operators.erase(id)
		state.market.push_front(released)
		return _offer("accepted", "Released and returned to the opening recruiting pool.")
	if int(state.market_actions.release) < 1 or not state.operators.has(id):
		return _offer("rejected", "Release unavailable this series.")
	if not _safe_departure(id, {}):
		return _offer("rejected", "Releasing this operator would leave no legal lineup or rotation.")
	var op: Dictionary = state.operators[id].duplicate(true)
	var penalty: int = ceili(int(op.salary) * maxi(1, int(op.get("contract_years", 1))) * float(rules.market.release_penalty))
	state.dead_salary.append({"amount": penalty, "games": int(rules.market.release_installments)})
	state.cooldown.append({"operator": op, "available_day": int(state.career_day) + 1})
	state.operators.erase(id)
	state.market_actions.release -= 1
	return _offer("accepted", "Released. %d cash will be paid in installments." % penalty, {"penalty": penalty})

## Take a rookie on a discounted deal, or pass explicitly; AI clubs pick on either side of the player's turn.
func resolve_rookie(id: String = "") -> bool:
	if not "user" in state.rookie_order:
		return false
	var op: Dictionary = Market.find(state.rookie_pool, id)
	if id != "" and (op.is_empty() or weekly_payroll() + int(op.salary) > int(rules.market.salary_cap)):
		return false
	if not op.is_empty():
		_grant_xp(op, int(state.facilities.academy.level) * int(rules.facilities.academy.rookie_xp))
		state.operators[id] = op
		state.rookie_pool = state.rookie_pool.filter(func(row: Dictionary) -> bool: return row.id != id)
	state.rookie_order.pop_front()
	while not state.rookie_order.is_empty():
		_ai_draft_one(str(state.rookie_order.pop_front()))
	state.rookie_pool.clear()
	return true

func _prepare_rookie_draft(rank: Array) -> void:
	state.rookie_order = rank.duplicate()
	state.rookie_order.reverse()
	state.rookie_pool = Market.generate(state, rules.market, int(rules.market.rookie_pool_size), next_game_seed() + int(state.market_serial), true)
	while state.rookie_order[0] != "user":
		_ai_draft_one(str(state.rookie_order.pop_front()))
	var pa: int = int(state.league_totals.plate_appearances)
	state.meta = "balanced"
	if pa > 0:
		if float(state.league_totals.home_runs) / pa > float(rules.market.power_meta_threshold):
			state.meta = "power"
		elif float(state.league_totals.strikeouts) / pa > float(rules.market.pitching_meta_threshold):
			state.meta = "pitching"
	for key: String in state.league_totals:
		state.league_totals[key] = 0

func _ai_draft_one(club: String) -> void:
	if state.rookie_pool.is_empty() or not state.rivals.has(club):
		return
	# Rival squads are trade/development pools; limit them without discarding the
	# sole representative of a role to make room for a different position.
	var roster: Array = state.rivals[club]
	var pick: Dictionary = {}
	var cut_index: int = -1
	var best: float = -INF
	var role_counts: Dictionary = {}
	for current: Dictionary in roster:
		for role: String in current.roles:
			role_counts[role] = int(role_counts.get(role, 0)) + 1
	for rookie: Dictionary in state.rookie_pool:
		var candidate_cut: int = -1
		var candidate_value: float = Market.value(rookie, rules.market)
		if roster.size() >= int(rules.market.rival_trade_roster_limit):
			var lowest: float = INF
			for i: int in range(roster.size()):
				var removable: bool = true
				for role: String in roster[i].roles:
					if role_counts[role] == 1 and not role in rookie.roles:
						removable = false
						break
				var incumbent_value: float = Market.value(roster[i], rules.market)
				if removable and incumbent_value < lowest:
					lowest = incumbent_value
					candidate_cut = i
			if candidate_cut < 0 or candidate_value <= lowest:
				continue
			candidate_value -= lowest
		if candidate_value > best:
			best = candidate_value
			pick = rookie
			cut_index = candidate_cut
	if pick.is_empty():
		return
	if cut_index >= 0:
		roster.remove_at(cut_index)
	roster.append(pick)
	state.rookie_pool.erase(pick)


func _safe_departure(id: String, replacement: Dictionary) -> bool:
	if id in state.started_this_series:
		return false
	var ops: Dictionary = state.operators.duplicate()
	ops.erase(id)
	if not replacement.is_empty():
		ops[replacement.id] = replacement
	var available_starters: int = 0
	var all_starters: int = 0
	var covered: Dictionary = {}
	for op: Dictionary in ops.values():
		if "SP" in op.roles:
			all_starters += 1
			if not op.id in state.started_this_series:
				available_starters += 1
		for role: Variant in op.roles:
			covered[role] = true
	for role: String in FIELD_ROLES:
		if not covered.has(role):
			return false
	# Do not leave a single operator filling two simultaneous positions.
	if not _match_roles(ops.values(), FIELD_ROLES, 0, {}):
		return false
	return all_starters >= int(rules.games_per_series) and available_starters >= maxi(0, int(rules.games_per_series) + 1 - int(state.game))

func _match_roles(ops: Array, positions: Array[String], index: int, used: Dictionary, assignments: Dictionary = {}) -> bool:
	if index == positions.size():
		return true
	var position: String = positions[index]
	var ranked: Array = ops.filter(func(op: Dictionary) -> bool: return not used.has(op.id) and position in op.roles)
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var left: float = float(position_rating(a, position)) - float(a.fatigue) * 0.12
		var right: float = float(position_rating(b, position)) - float(b.fatigue) * 0.12
		return left > right if left != right else str(a.id) < str(b.id))
	for op: Dictionary in ranked:
		if not used.has(op.id):
			used[op.id] = true
			assignments[positions[index]] = op.id
			if _match_roles(ops, positions, index + 1, used, assignments):
				return true
			used.erase(op.id)
			assignments.erase(positions[index])
	return false

func _service_dead_salary() -> void:
	for owed: Dictionary in state.dead_salary:
		var payment: int = ceili(float(owed.amount) / float(owed.games))
		owed.amount -= payment
		owed.games -= 1
		state.debt += maxi(0, payment - int(state.cash))
		state.cash = maxi(0, int(state.cash) - payment)
	state.dead_salary = state.dead_salary.filter(func(entry: Dictionary) -> bool: return entry.games > 0)

func _offer(status: String, reason: String, detail: Dictionary = {}) -> Dictionary:
	return {"status": status, "reason": reason, "detail": detail}

## Write a complete save through a sibling temporary file and replace the old save on success.
func save_to(path: String = "user://save.json") -> Error:
	var temporary: String = path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(state, "", false, true))
	file.flush()
	var result: Error = file.get_error()
	file.close()
	if result != OK:
		return result
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary), ProjectSettings.globalize_path(path))

## Validate a save without changing the open career if decoding or structural checks fail.
func load_from(path: String = "user://save.json") -> Error:
	if not FileAccess.file_exists(path):
		return ERR_FILE_NOT_FOUND
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary or not _valid_save(parsed):
		return ERR_FILE_CORRUPT
	state = _normalize_save(parsed)
	return OK

# JSON decodes numbers as float. Reconstruct the domain types while retaining roster iteration order.
func _normalize_save(value: Variant, key: String = "") -> Variant:
	if value is Dictionary:
		var object: Dictionary = {}
		for field: String in value:
			object[field] = _normalize_save(value[field], "relief_pitch_value" if key == "relief_usage" else field)
		return object
	if value is Array:
		var list: Array = []
		for item: Variant in value:
			list.append(_normalize_save(item))
		return list
	if (value is float or value is int) and key == "fatigue":
		return _quantize_fatigue(float(value))
	if value is float and key not in ["fatigue", "relief_pitch_value"] and floorf(value) == value:
		return int(value)
	return value

func _valid_save(candidate: Dictionary) -> bool:
	for key: String in state:
		if key != "opening_recruitment" and not candidate.has(key):
			return false
	for key: String in ["schema", "season", "series", "game", "wins", "losses", "debt", "cash", "career_day", "market_serial"]:
		if not _valid_int(candidate[key], 0):
			return false
	if candidate.schema != SCHEMA or candidate.season < 1:
		return false
	if not candidate.seed is String or not candidate.seed.is_valid_int():
		return false
	if candidate.series < 1 or candidate.series > int(rules.series_per_season) or candidate.game < 1 or candidate.game > int(rules.games_per_series) + 1:
		return false
	if not candidate.operators is Dictionary or not candidate.facilities is Dictionary:
		return false
	if not candidate.started_this_series is Array or not candidate.results is Array or not candidate.season_history is Array:
		return false
	if candidate.started_this_series.size() != int(candidate.game) - 1:
		return false
	for key: String in state.facilities:
		var facility: Variant = candidate.facilities.get(key)
		if not facility is Dictionary or not _valid_int(facility.get("level"), 0) or not _valid_int(facility.get("weeks_left"), 0):
			return false
		if int(facility.level) > int(rules.facility_max_level) or int(facility.weeks_left) > int(rules.facilities[key].weeks):
			return false
	var active_starters: int = 0
	for key: Variant in candidate.operators:
		var op: Variant = candidate.operators[key]
		if not op is Dictionary or op.get("id") != key or not op.get("name") is String or not op.get("roles") is Array:
			return false
		if not _valid_int(op.get("salary"), 0) or not _valid_int(op.get("xp"), 0) or not _valid_int(op.get("level"), 1):
			return false
		var fatigue: Variant = op.get("fatigue")
		if not (fatigue is int or fatigue is float) or not is_finite(float(fatigue)) or float(fatigue) < 0.0 or float(fatigue) > float(rules.fatigue_max):
			return false
		if "SP" in op.roles:
			active_starters += 1
	for key: String in ["market", "cooldown", "dead_salary", "rookie_pool", "rookie_order", "schedule"]:
		if not candidate[key] is Array:
			return false
	for key: String in ["market_actions", "rivals", "league_totals", "standings"]:
		if not candidate[key] is Dictionary:
			return false
	if candidate.schedule.size() != int(rules.series_per_season):
		return false
	for club: Dictionary in rules.league:
		var club_result: Variant = candidate.standings.get(club.id)
		if not club_result is Dictionary or not _valid_int(club_result.get("wins"), 0) or not _valid_int(club_result.get("losses"), 0):
			return false
	for item: Variant in candidate.season_history:
		if not item is Dictionary or not _valid_int(item.get("season"), 1) or not _valid_int(item.get("wins"), 0) or not _valid_int(item.get("losses"), 0):
			return false
	for item: Variant in candidate.results:
		if not item is Dictionary or not _valid_int(item.get("series"), 1) or not _valid_int(item.get("game"), 1):
			return false
		if not item.get("won") is bool or not item.get("starter_id") is String or not item.get("relief_usage") is Dictionary:
			return false
	var seen: Dictionary = {}
	for id: Variant in candidate.started_this_series:
		if not candidate.operators.has(id) or seen.has(id) or not "SP" in candidate.operators[id].roles:
			return false
		seen[id] = true
	if bool(candidate.get("opening_recruitment", false)):
		return int(candidate.career_day) == 0 and candidate.started_this_series.is_empty()
	return active_starters >= int(rules.games_per_series)

func _quantize_fatigue(value: float) -> float:
	return float(roundi(value*100.0))/100.0

func _valid_int(value: Variant, lower: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= lower and floorf(float(value)) == float(value)

func _grant_xp(op: Dictionary, xp: int) -> void:
	op.xp += xp
	op.level = mini(int(rules.level_cap), 1 + floori(sqrt(float(op.xp) / float(rules.xp_curve))))

func _earn(amount: int) -> void:
	var service: int = mini(int(state.debt), amount)
	state.debt -= service
	state.cash += amount - service

## Familiarity is shared across seasons, with separate pitching and batting records.
func familiarity(op: Dictionary, avatar_id: String, pitching: bool) -> float:
	var key: String = avatar_id+("/P" if pitching else "/B")
	return minf(rules.mastery.max_bonus,float(op.get("reps",{}).get(key,0))*rules.mastery.per_game)

## Count only actual appearances and retain each club legend's career totals.
func archive(roster: Dictionary, side: int, box: Dictionary, opponent_name: String) -> void:
	var hitters: Array=roster.away if side==0 else roster.home
	var participants: Array=hitters+[roster.pitchers[side]]+roster.bullpens[side]
	if not state.has("records"):
		state.records={}
		state.diary=[]
	for i: int in range(participants.size()):
		var avatar: Dictionary=participants[i]
		var pitching: bool=i>=hitters.size()
		var row: Dictionary=box.individual[side].get(avatar.id,{})
		if row.is_empty() or int(row.pitches if pitching else row.PA)==0:
			continue
		var op: Dictionary=state.operators.get(avatar.get("operator_id",""),{})
		if not op.is_empty():
			if not op.has("reps"):
				op.reps={}
			var key: String=avatar.id+("/P" if pitching else "/B")
			op.reps[key]=op.reps.get(key,0)+1
			if not pitching and avatar.id==roster.pitchers[side].id:
				op.fatigue=_quantize_fatigue(minf(rules.fatigue_max,op.fatigue+rules.mastery.two_way_load))
		if not state.records.has(avatar.id):
			state.records[avatar.id]={"name":avatar.name,"PA":0,"H":0,"HR":0,"RBI":0,"outs":0,"pitches":0}
		for stat: String in (["outs","pitches"] if pitching else ["PA","H","HR","RBI"]):
			state.records[avatar.id][stat]+=row[stat]
	state.diary.push_front("S%d   ·   %s   %d – %d   /   %d inn.   ·   %s" % [state.season,"W" if box.score[side]>box.score[1-side] else "L",box.score[side],box.score[1-side],box.innings,opponent_name])
