extends RefCounted

const FIRST_NAMES: Array[String] = ["Ari", "Bea", "Cleo", "Ira", "Isla", "Nia", "Sam", "Max", "Mari", "Luca", "Noa", "Pax"]
const LAST_NAMES: Array[String] = ["Hall", "Núñez", "Carver", "Shaw", "Dara", "Ferretti", "Cho", "Pelt", "Mori", "Quill", "Bell", "Ivers"]
const ROLES: Array[String] = ["SP", "RP", "C", "1B", "2B", "3B", "SS", "LF", "CF", "RF", "DH"]

## Generate fully fictional paid operators, not additions to the fixed historical avatar pool.
static func generate(s: Dictionary, q: Dictionary, amount: int, seed_value: int, rookie: bool = false) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var players: Array = []
	for i: int in range(amount):
		s.market_serial += 1
		var seq: int = int(s.market_serial)
		var primary: String = ROLES[rng.randi_range(0, ROLES.size() - 1)]
		var roles: Array = [primary]
		if primary == "SP":
			roles.append("RP")
		var age: int = rng.randi_range(18, 22) if rookie else rng.randi_range(20, 35)
		var aptitude: int = rng.randi_range(38, 90)
		var level: int = 1 if rookie else clampi(roundi((age - 17.0) / 5.0), 1, 4)
		players.append({
			"id": "op_%d" % seq,
			"name": "%s %s" % [FIRST_NAMES[seq % FIRST_NAMES.size()], LAST_NAMES[(seq / FIRST_NAMES.size() + i) % LAST_NAMES.size()]],
			"roles": roles, "age": age, "aptitude": aptitude, "level": level, "fatigue": 0.0,
			"salary": int(q.rookie_salary) if rookie else 5 + floori(aptitude / 10.0),
			"xp": 0 if rookie else 40 * (level - 1) * (level - 1), "contract_years": int(q.rookie_years) if rookie else 1
		})
	return players

## Refresh the per-series transaction limits, retaining half of the market.
static func open_window(s: Dictionary, q: Dictionary, seed_value: int) -> void:
	s.market_actions = {"sign": 2, "trade": 1, "release": 1, "refresh": 1}
	var keep: int = clampi(int(q.size) - int(q.weekly_churn), 0, s.market.size())
	s.market = s.market.slice(0, keep)
	s.market.append_array(generate(s, q, int(q.size) - s.market.size(), seed_value))
	for row: Dictionary in s.cooldown.duplicate(true):
		if int(row.available_day) <= int(s.career_day):
			s.market.push_front(row.operator)
			s.market.resize(mini(s.market.size(), int(q.size)))
			s.cooldown.erase(row)

## Retrieve a copied operator by ID from a market or draft pool.
static func find(pool: Array, id: String) -> Dictionary:
	for op: Dictionary in pool:
		if op.id == id:
			return op.duplicate(true)
	return {}

## Compare operators using role scarcity, skill, experience, age and spend.
static func value(op: Dictionary, q: Dictionary) -> float:
	var age: int = int(op.get("age", 27))
	var age_val: float = maxf(0.0, age - 29.0) * 2.0
	var roles: Array = op.roles
	var scarcity: float = 11.0 if roles[0] in ["SP", "C", "SS", "CF"] else 4.0
	return float(op.get("aptitude", 60)) + float(op.level) * 4.0 + scarcity + roles.size() * 3.0 - age_val - float(op.salary) * float(q.salary_weight)
