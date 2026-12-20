extends RefCounted

const Assignment = preload("res://simulation/maximum_assignment.gd")

const HITTER_SLOTS: Array[String] = ["C", "1B", "2B", "3B", "SS", "LF", "CF", "RF", "DH"]
const POSITIONS: Array[String] = ["C", "1B", "2B", "3B", "SS", "LF", "CF", "RF", "DH", "SP", "RP"]
const PICK_ORDER: Array[String] = ["SP", "RP", "1B", "2B", "3B", "SS", "C", "LF", "CF", "RF", "DH"]
const SIDES: int = 2
const BANS_PER_SIDE: int = 2

var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var forms: Array[Dictionary] = []
var teams: Array[Dictionary] = [{"picks": [], "bans": []}, {"picks": [], "bans": []}]
var stage: String = "ban"
var current_team: int = 0
var first_team: int = 0
var last_error: String = ""
var index: Dictionary = {}
var unavailable: Dictionary = {}
var assigned_positions: Dictionary = {}
var turns: int = 0
var rival_meta: Dictionary = {}

## Load the fixed historical pool, drawing exactly one public form per avatar.
func _init(catalog: Dictionary, match_seed: int, opponent_priorities: Dictionary = {}) -> void:
	rival_meta = opponent_priorities
	rng.seed = match_seed
	first_team = rng.randi_range(0, 1)
	current_team = first_team
	for raw: Dictionary in catalog.get("players", []):
		var player: Dictionary = raw.duplicate(true)
		var choices: Array = player.forms
		player.erase("forms")
		player.merge(choices[rng.randi_range(0, choices.size() - 1)], true)
		forms.append(player)
		index[player.id] = player

## Position currently being filled by both teams. The bans remain pool-wide.
func active_position() -> String:
	return PICK_ORDER[turns / SIDES] if stage == "pick" else ""

## Only list cards that fit this slot and still leave a legal finish.
func available() -> Array[Dictionary]:
	var pool: Array[Dictionary] = []
	if stage == "complete":
		return pool
	var position: String = active_position()
	for player: Dictionary in forms:
		var id: String = player.id
		if unavailable.has(id) or (position != "" and not position in player.positions):
			continue
		_put_move(id, position)
		var feasible: bool = not _assign().is_empty()
		_undo_move(id, position)
		if feasible:
			pool.append(player)
	return pool

## Apply the active side's ban or position pick. Failed decisions are atomic.
func apply(id: String) -> bool:
	last_error = ""
	if stage == "complete" or not index.has(id) or unavailable.has(id):
		last_error = "That avatar is no longer available."
		return false
	var position: String = active_position()
	if position != "" and not position in index[id].positions:
		last_error = "Choose a player eligible at %s." % position
		return false
	_put_move(id, position)
	if _assign().is_empty():
		_undo_move(id, position)
		last_error = "That move would leave one side without a legal lineup."
		return false
	turns += 1
	_next()
	return true

func _put_move(id: String, position: String) -> void:
	var kind: String = "bans" if position == "" else "picks"
	teams[current_team][kind].append(id)
	unavailable[id] = true
	if position != "":
		assigned_positions[id] = position

func _undo_move(id: String, position: String) -> void:
	var kind: String = "bans" if position == "" else "picks"
	teams[current_team][kind].pop_back()
	unavailable.erase(id)
	assigned_positions.erase(id)

## Play a deterministic AI turn. Draft picks optimize the full unfilled lineup.
func auto_pick() -> bool:
	if stage == "pick":
		var player_id: String = recommended_pick()
		if not player_id.is_empty() and apply(player_id):
			return true
	var graded: Array[Dictionary] = []
	for player: Dictionary in available():
		var preference: float = 0.0
		if current_team == 0:
			for stat: String in rival_meta:
				preference += (float(player.get(stat,70))-70.0) * float(rival_meta[stat])
		graded.append({"id": player.id, "score": _grade(player) + preference + rng.randf_range(0.0, 3.0)})
	graded.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.score) > float(b.score))
	for choice: Dictionary in graded:
		if apply(choice.id):
			return true
	return false

## Complete only remaining turns. Manual bans and locked position picks remain untouched.
func finish_automatically() -> bool:
	var steps_left: int = SIDES * (POSITIONS.size() + BANS_PER_SIDE)
	while stage != "complete" and steps_left > 0:
		if not auto_pick():
			return false
		steps_left -= 1
	return stage == "complete"

## Optimize all vacant positions together. Include both clubs to reserve enough
## unique eligible legends for every position and recalculate after each pick.
func recommended_pick() -> String:
	if stage != "pick":
		return ""
	var locked: Array = [{}, {}]
	for side: int in range(SIDES):
		for id: String in teams[side].picks:
			locked[side][assigned_positions[id]] = true
	var available_forms: Array[Dictionary] = []
	for player: Dictionary in forms:
		if not unavailable.has(player.id):
			available_forms.append(player)
	var scores: Array = []
	var active_row: int = -1
	for side: int in range(SIDES):
		for position: String in PICK_ORDER:
			if locked[side].has(position):
				continue
			if side == current_team and position == active_position():
				active_row = scores.size()
			var row: Array[float] = []
			for player: Dictionary in available_forms:
				if not position in player.positions:
					row.append(Assignment.UNQUALIFIED)
					continue
				var value: float = position_value(player, position)
				if side == 0:
					for stat: String in rival_meta:
						value += (float(player.get(stat,70))-70.0) * float(rival_meta[stat])
				row.append(value * (1.3 if side == current_team else 1.0))
			scores.append(row)
	var plan: PackedInt32Array = Assignment.solve(scores)
	if plan.is_empty() or active_row < 0:
		return ""
	return str(available_forms[plan[active_row]].id)

## Grade what the position actually does. A strong bat is not automatically
## the best catcher and an elite short reliever is not automatically a starter.
func position_value(player: Dictionary, position: String) -> float:
	var natural: float = 1.0 if position == player.positions[0] else 0.0
	if position == "SP":
		return natural + float(player.velocity)*0.20 + float(player.control)*0.24 + float(player.movement)*0.25 + float(player.stamina)*0.31
	if position == "RP":
		return natural + float(player.velocity)*0.31 + float(player.control)*0.27 + float(player.movement)*0.41 + float(player.stamina)*0.01
	var bat: float = _batting_value(player)
	var glove: float = float(player.fielding)
	var arm: float = float(player.arm)
	var range_grade: float = float(player.speed)
	match position:
		"DH": return natural + bat
		"C": return natural + bat*0.52 + glove*0.27 + arm*0.21
		"SS": return natural + bat*0.59 + glove*0.24 + arm*0.10 + range_grade*0.07
		"CF": return natural + bat*0.58 + glove*0.23 + arm*0.04 + range_grade*0.15
		"3B", "RF": return natural + bat*0.68 + glove*0.17 + arm*0.11 + range_grade*0.04
		"2B", "LF": return natural + bat*0.67 + glove*0.22 + arm*0.03 + range_grade*0.08
		_: return natural + bat*0.79 + glove*0.17 + arm*0.03 + range_grade*0.01

## Produce legal batting orders and pitching staffs in match-engine format.
func matchup() -> Dictionary:
	if stage != "complete":
		return {}
	var assignment: Array = _assign()
	var result: Dictionary = {"away": [], "home": [], "pitchers": [], "bullpens": [[], []]}
	for side: int in range(SIDES):
		var batters: Array = result.away if side == 0 else result.home
		for i: int in range(HITTER_SLOTS.size()):
			var f: Dictionary = index[assignment[side * POSITIONS.size() + i]].duplicate(true)
			f["position"] = POSITIONS[i]
			batters.append(f)
		# Use batting quality for the initial order; fielding positions stay attached.
		batters.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _batting_value(a) > _batting_value(b))
		var starter: Dictionary = index[assignment[side * POSITIONS.size() + 9]].duplicate(true)
		var reliever: Dictionary = index[assignment[side * POSITIONS.size() + 10]].duplicate(true)
		starter["position"] = "SP"
		reliever["position"] = "RP"
		result.pitchers.append(starter)
		result.bullpens[side].append(reliever)
	return result

func _next() -> void:
	if stage == "ban":
		if turns == SIDES * BANS_PER_SIDE:
			stage = "pick"
			turns = 0
			current_team = first_team
		else:
			current_team = (first_team + turns) % SIDES
	elif turns == SIDES * POSITIONS.size():
		stage = "complete"
		current_team = -1
	else:
		current_team = (first_team + int(turns / 2.0) + turns % 2) % SIDES

func _batting_value(player: Dictionary) -> float:
	return float(player.contact) * 0.45 + float(player.eye) * 0.32 + float(player.power) * 0.23

func _grade(player: Dictionary) -> float:
	var positions: Array = player.positions
	if player.has("velocity"):
		return float(player.velocity) * 0.22 + float(player.control) * 0.25 + float(player.movement) * 0.31 + float(player.stamina) * 0.22 + 1.0 / positions.size()
	return _batting_value(player) * 0.72 + float(player.fielding) * 0.14 + float(player.arm) * 0.07 + float(player.speed) * 0.07 + 2.0 / positions.size()

# Construct a matching across both clubs so the draft cannot deadlock.
# Picked cards must fit slots on their owner's side. Other cards can fill
# either side's remaining slots. An augmenting path preserves earlier picks.
func _assign() -> Array:
	var slot_owner: Array = []
	slot_owner.resize(POSITIONS.size() * SIDES)
	slot_owner.fill("")
	var pick_owner: Dictionary = {}
	for side: int in range(SIDES):
		for id: String in teams[side].picks:
			pick_owner[id] = side
	for id: String in pick_owner:
		if not _augment(id, pick_owner, slot_owner, {}):
			return []
	var placed: int = pick_owner.size()
	for player: Dictionary in forms:
		if placed == slot_owner.size():
			break
		var id: String = player.id
		if not unavailable.has(id) and _augment(id, pick_owner, slot_owner, {}):
			placed += 1
	for holder: String in slot_owner:
		if holder == "":
			return []
	return slot_owner

func _augment(id: String, pick_owner: Dictionary, slots: Array, seen: Dictionary) -> bool:
	var allowed: Array = index[id].positions
	for slot: int in range(slots.size()):
		if seen.has(slot) or not POSITIONS[slot % POSITIONS.size()] in allowed:
			continue
		if pick_owner.has(id):
			if int(slot / float(POSITIONS.size())) != int(pick_owner[id]) or assigned_positions[id] != POSITIONS[slot % POSITIONS.size()]:
				continue
		seen[slot] = true
		var previous: String = slots[slot]
		if previous == "" or _augment(previous, pick_owner, slots, seen):
			slots[slot] = id
			return true
	return false
