extends RefCounted

## Apply forced advancement for walks or hit by pitch.
static func force(bases: Array, batter: String) -> int:
	var runs: int = 0
	if bases[0] != "":
		if bases[1] != "":
			if bases[2] != "":
				runs += 1
			bases[2] = bases[1]
		bases[1] = bases[0]
	bases[0] = batter
	return runs

## Advance runners by hit distance; optional extra base on a single.
static func hit(bases: Array, batter: String, distance: int, extra: bool) -> int:
	var runs: int = 0
	for i: int in range(2,-1,-1):
		if bases[i] == "":
			continue
		var target: int = i + distance
		if extra and distance == 1 and i == 1:
			target += 1
		if target >= 3:
			runs += 1
		else:
			bases[target] = bases[i]
		bases[i] = ""
	if distance == 4:
		runs += 1
	else:
		bases[distance-1] = batter
	return runs
