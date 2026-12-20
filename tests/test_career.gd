extends SceneTree

const Career = preload("res://simulation/career.gd")
const SAVE_PATH: String = "user://career-test.json"
var failures: int = 0

func _initialize() -> void:
	var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/career_rules.json"))
	var career = Career.new(rules, 9223372036854, false)
	test_opening_recruitment(rules)
	test_market_and_schedule(rules)
	test_default_economy(rules)
	var seed: int = career.next_game_seed()
	var avatar: Dictionary = {"id":"historical", "velocity": 95, "movement": 93}
	var same_operator: Dictionary = career.state.operators.p1
	var starter_form: Dictionary = {"id":"first", "position":"SP", "velocity":70}
	var relief_form: Dictionary = {"id":"second", "position":"RP", "velocity":70}
	var rated_sp: Dictionary = career.bind_avatar(starter_form,"p1",true)
	var rated_rp: Dictionary = career.bind_avatar(relief_form,"p1",true)
	check(career.position_rating(same_operator,"SS") == 0, "unqualified positions have no rating")
	check(rated_sp.operator_position_rating == career.position_rating(same_operator,"SP"), "SP rating drives starter skills")
	check(rated_rp.operator_position_rating == career.position_rating(same_operator,"RP") and rated_sp.velocity != rated_rp.velocity, "the same operator can perform differently across positions")
	starter_form.id = "different_legend"
	check(career.bind_avatar(starter_form,"p1",true).velocity == rated_sp.velocity, "legend ID does not change operator positional contribution")
	var pairing: Array[String] = career.preferred_pitching_pair()
	check(pairing[0] != pairing[1] and "SP" in career.state.operators[pairing[0]].roles and "RP" in career.state.operators[pairing[1]].roles, "auto pick assigns distinct qualified pitchers")
	var optimal: Dictionary = career.field_assignments()
	check(optimal.size() == 9, "auto pick fills nine field jobs")
	var distinct: Dictionary = {}
	for position: String in optimal:
		var operator: Dictionary = career.state.operators[optimal[position]]
		check(position in operator.roles and not distinct.has(operator.id), "auto pick only uses operators once in qualified roles")
		distinct[operator.id] = true
	check(career.starter_options().size() == 3, "three fictional starters")
	check(not career.record_game("p4", false), "reliever cannot start")
	check(not career.record_game("p1", true, {"p1": 15}), "starter cannot count twice as reliever")
	check(career.record_game("p1", true, {"p4": 42}), "first legal result")
	check(career.next_game_seed() != seed and career.starter_options().size() == 2, "seed advanced and starter locked")
	check(not career.record_game("p1", true), "cannot repeat a starter in series")
	check(career.state.operators.p4.fatigue > 35, "relief fatigue carries")
	var input: Dictionary = career.bind_avatar(avatar, "p4", true)
	check(input.velocity < avatar.velocity and input.operator_id == "p4" and not avatar.has("operator_id"), "fatigue alters input without mutating avatar")
	check(career.buy_facility("training") and not career.buy_facility("training"), "queue exactly one upgrade")
	check(career.record_game("p2", false) and career.record_game("p3", true), "finish legal rotation")
	check(career.awaiting_week() and not career.record_game("p1", true), "week cannot be skipped")
	check(not career.allocate_week(5, 5, 1), "exact attention budget")
	check(career.allocate_week(5, 3, 2), "valid week advances")
	check(int(career.state.game) == 1 and int(career.state.series) == 2 and career.starter_options().size() == 3, "fresh series rotation")
	check(career.state.operators.p4.fatigue == 0 and career.state.operators.p4.xp > 9, "rest and development applied")
	check(career.state.facilities.training.weeks_left == 1, "construction takes multiple weeks")
	check(career.save_to(SAVE_PATH) == OK and career.save_to(SAVE_PATH) == OK, "save replaces existing")
	var restored = Career.new(rules, 2, false)
	check(restored.load_from(SAVE_PATH) == OK and restored.next_game_seed() == career.next_game_seed() and restored.state == career.state and JSON.stringify(restored.state, "", false, true) == JSON.stringify(career.state, "", false, true), "career restores exactly including seed")
	for week: int in range(int(rules.series_per_season) - 1):
		for id: String in ["p1", "p2", "p3"]:
			check(restored.record_game(id, true), "legal repeated series")
		check(restored.allocate_week(2, 8, 0), "apply simulated week")
	check(restored.state.season == 2 and restored.state.season_history[0].wins == 29 and restored.state.wins == 0, "season history and turnover")
	check(restored.state.rookie_order[0] == "user" and restored.resolve_rookie(), "rookie draft arrives in reverse order and explicitly allows passing")
	check(restored.state.rookie_pool.is_empty(), "passing completes remaining AI picks")
	check(restored.state.facilities.training.level == 1, "construction eventually completes")
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	file.store_string("{}")
	file.close()
	check(restored.load_from(SAVE_PATH) == ERR_FILE_CORRUPT and restored.state.season == 2, "bad save leaves state intact")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	print("Career tests: ", "PASS" if failures == 0 else str(failures) + " failure(s)")
	quit(0 if failures == 0 else 1)

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", message)

func test_market_and_schedule(rules: Dictionary) -> void:
	var career = Career.new(rules, 47, false)
	var repeats: Dictionary = {}
	for round: Array in career.state.schedule:
		var team_seen: Dictionary = {}
		for pair: Array in round:
			check(pair[0] != pair[1] and not team_seen.has(pair[0]) and not team_seen.has(pair[1]), "one game per club per round")
			team_seen[pair[0]] = true
			team_seen[pair[1]] = true
			var key: String = "%s-%s" % pair
			repeats[key] = int(repeats.get(key, 0)) + 1
		check(team_seen.size() == 6, "all clubs scheduled")
	check(repeats.size() == 30, "double round robin has distinct venues")
	var market_snapshot: Array = career.state.market.duplicate(true)
	var same = Career.new(rules, 47, false)
	check(same.state.market == market_snapshot, "repeatable seeded market")
	var pick: Dictionary = career.state.market[0]
	check(career.negotiate_sign(pick.id, 0).status == "countered", "low salary prompts a counter")
	var signed: Dictionary = career.negotiate_sign(pick.id, int(pick.salary), 2)
	check(signed.status == "accepted" and career.state.operators.has(pick.id), "signed operator actually joins")
	check(career.refresh_market() and not career.refresh_market(), "market refresh budget")
	var target: Dictionary = career.state.rivals.mon[0]
	check(career.negotiate_trade("mon", "missing", target.id).status == "rejected", "unknown outgoing player cannot be traded")
	var cash_before: int = career.state.cash
	var result: Dictionary = career.negotiate_trade("mon", "p5", target.id)
	if result.status == "countered":
		result = career.negotiate_trade("mon", "p5", target.id, int(result.detail.cash))
	check(result.status == "accepted" and career.state.operators.has(target.id) and not career.state.operators.has("p5"), "countered or accepted transaction transfers both operators")
	check(career.state.cash <= cash_before and career.state.market_actions.trade == 0, "completed deal settles cash and consumes proposal")
	check(career.release_operator("b1").status == "rejected", "cannot release your only catcher")
	check(career.release_operator(pick.id).status == "accepted" and not career.state.operators.has(pick.id), "independent release")
	check(career.state.dead_salary.size() == 1 and career.state.cooldown.size() == 1, "release dead salary and market cooldown")
	check(career.record_game("p1", true) and career.state.standings.user.wins == 1, "game advances every club's standings and career")
	var total_results: int = 0
	for team: Dictionary in career.state.standings.values():
		total_results += team.wins + team.losses
	check(total_results == 6, "result counted once for each of six clubs")
	check(career.state.dead_salary.is_empty() or career.state.dead_salary[0].games == 2, "salary owed paid over specified games")

func test_default_economy(rules: Dictionary) -> void:
	var career = Career.new(rules, 12041, false)
	var opening: int = career.state.cash
	for week: int in range(int(rules.series_per_season) * 20):
		for starter: String in ["p1", "p2", "p3"]:
			check(career.record_game(starter, false), "budget test records three losses")
		check(career.allocate_week(3, 3, 4), "default allocation survives winless seasons")
		if not career.state.rookie_order.is_empty():
			check(career.resolve_rookie(), "budget test can pass on a rookie")
		check(career.state.debt == 0, "default spending/service must not create debt on the original payroll")
		for pool: Array in career.state.rivals.values():
			check(pool.size() <= int(rules.market.rival_trade_roster_limit), "rival trade rosters cannot grow without bound")
	check(career.state.cash > opening and career.state.season == 21, "20 default seasons without buying upgrades or expanding payroll")
	var reckless = Career.new(rules, 1024, false)
	for week: int in range(int(rules.series_per_season)):
		for starter: String in ["p1", "p2", "p3"]:
			check(reckless.record_game(starter, false), "zero-marketing fixture records three losses")
		check(reckless.allocate_week(6, 0, 4), "zero-marketing allocation remains legal")
	check(reckless.state.cash < opening, "neglecting marketing still has a cost")

func test_opening_recruitment(rules: Dictionary) -> void:
	var start = Career.new(rules, 12041)
	check(start.state.operators.is_empty() and not start.opening_blockers().is_empty(), "zero operators and a blocked opening")
	check(not start.record_game("p1", true) and not start.refresh_market(), "no game before recruiting; preserve starting pool")
	check(start.state.market.size() == 28, "opening pool has alternatives for every role")
	var path: String = "user://recruitment-test.json"
	check(start.negotiate_sign("p1",13).status == "accepted", "manual recruitment")
	check(start.release_operator("p1").status == "accepted" and start.state.operators.is_empty(), "undo a partial squad signing")
	check(start.negotiate_sign("p1",13).status == "accepted", "released candidate can be rehired")
	check(start.save_to(path) == OK, "save partial onboarding")
	var reload = Career.new(rules, 11)
	check(reload.load_from(path) == OK and reload.state == start.state, "partial onboarding reload")
	for row: Dictionary in rules.operators:
		if row.id != "p1":
			check(reload.negotiate_sign(row.id, int(row.salary)).status == "accepted", "all positions can be signed before a game")
	check(reload.opening_blockers().is_empty() and reload.weekly_payroll() == 143, "complete affordable opening squad")
	check(reload.record_game("p1",true) and not reload.recruitment_open(), "Opening Day reverts to normal market limits")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
