extends RefCounted

# Rows are jobs, columns are people. One person can fill at most one job.
# A rectangular Hungarian assignment gives the strongest complete legal lineup.
const UNQUALIFIED: float = -1000000.0

static func solve(weights: Array) -> PackedInt32Array:
	var jobs: int = weights.size()
	if jobs == 0:
		return PackedInt32Array()
	var people: int = weights[0].size()
	if people < jobs:
		return PackedInt32Array()
	for row: Array in weights:
		if row.size() != people:
			return PackedInt32Array()
	var u := PackedFloat64Array()
	var v := PackedFloat64Array()
	var assigned := PackedInt32Array()
	var previous := PackedInt32Array()
	u.resize(jobs + 1)
	v.resize(people + 1)
	assigned.resize(people + 1)
	previous.resize(people + 1)
	for job: int in range(1, jobs + 1):
		assigned[0] = job
		var column: int = 0
		var least := PackedFloat64Array()
		var used := PackedByteArray()
		least.resize(people + 1)
		least.fill(INF)
		used.resize(people + 1)
		while true:
			used[column] = 1
			var current: int = assigned[column]
			var delta: float = INF
			var next: int = 0
			for c: int in range(1, people + 1):
				if used[c] != 0:
					continue
				var score: float = float(weights[current - 1][c - 1])
				if score > UNQUALIFIED:
					var slack: float = -score - u[current] - v[c]
					if slack < least[c]:
						least[c] = slack
						previous[c] = column
				if least[c] < delta:
					delta = least[c]
					next = c
			if next == 0:
				return PackedInt32Array()
			for c: int in range(people + 1):
				if used[c] != 0:
					u[assigned[c]] += delta
					v[c] -= delta
				else:
					least[c] -= delta
			column = next
			if assigned[column] == 0:
				break
		while column != 0:
			var prior: int = previous[column]
			assigned[column] = assigned[prior]
			column = prior
	var result := PackedInt32Array()
	result.resize(jobs)
	result.fill(-1)
	for c: int in range(1, people + 1):
		if assigned[c] != 0:
			result[assigned[c] - 1] = c - 1
	return result
