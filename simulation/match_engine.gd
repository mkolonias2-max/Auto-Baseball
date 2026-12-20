extends RefCounted
const Resolver = preload("res://simulation/at_bat_resolver.gd")
const Runner = preload("res://simulation/baserunner.gd")
const Inning = preload("res://simulation/inning_state_machine.gd")
signal at_bat_resolved(event: Dictionary)
signal game_finished(box_score: Dictionary)
var rng := RandomNumberGenerator.new()
var rules: Dictionary
var roster: Dictionary
var inning: int = 1
var side: int = 0
var outs: int = 0
var balls: int = 0
var strikes: int = 0
var score: Array = [0,0]
var bases: Array = ["","",""]
var order: Array = [0,0]
var pitches: Array = [0,0]
var hits: Array = [0,0]
var errors: Array = [0,0]
var done: bool = false
var events: Array = []
var pitch_trace: Array = []

## Initialize a fresh deterministic match.
func _init(data: Dictionary, config: Dictionary, seed_value: int) -> void:
	roster = data
	rules = config
	rng.seed = seed_value

## Advance exactly one pitch, independent of any scene tree.
func step() -> void:
	if done:
		return
	var batting: Array = roster.away if side == 0 else roster.home
	var defense: Array = roster.home if side == 0 else roster.away
	var b: Dictionary = batting[order[side]]
	var p: Dictionary = roster.pitchers[1-side]
	pitches[1-side] += 1
	var pitch: Dictionary = Resolver.pitch(b,p,rules,rng,pitches[1-side])
	pitch_trace.append(pitch)
	var outcome: String = ""
	var runs: int = 0
	match pitch.result:
		"ball":
			balls += 1
			if balls == 4:
				outcome = "WALK"
		"strike":
			strikes += 1
			if strikes == 3:
				outcome = "STRIKEOUT"
		"foul":
			strikes = mini(2,strikes+1)
		"hbp":
			outcome = "HIT_BY_PITCH"
		"in_play":
			var trace: Array = []
			var f: Dictionary = defense[rng.randi_range(0,8)]
			var error_chance: float = float(rules.error_base)+(float(b.speed)-70.0)*float(rules.speed_weight)-(float(f.fielding)-70.0)*float(rules.fielding_weight)
			if Resolver.roll(error_chance,rng,trace,"error"):
				outcome = "ERROR"
				errors[1-side] += 1
				runs = Runner.hit(bases,b.id,1,false)
			elif Resolver.roll(float(rules.hit_base)+(float(b.contact)-70.0)*float(rules.contact_weight)-(float(p.movement)-70.0)*float(rules.movement_weight),rng,trace,"hit"):
				var distance: int = 1
				if Resolver.roll(float(rules.hr_base)+(float(b.power)-70.0)*float(rules.power_weight),rng,trace,"home_run"):
					distance = 4
				elif Resolver.roll(0.25,rng,trace,"extra_base"):
					distance = 3 if Resolver.roll(float(b.speed)/500.0,rng,trace,"triple") else 2
				outcome = ["SINGLE","DOUBLE","TRIPLE","HOME_RUN"][distance-1]
				hits[side] += 1
				var extra: bool = Resolver.roll(float(rules.advance_base)+(float(b.speed)-70.0)*float(rules.speed_weight)-(float(f.arm)-70.0)*float(rules.arm_weight),rng,trace,"advance")
				runs = Runner.hit(bases,b.id,distance,extra)
			else:
				outcome = "OUT"
			pitch_trace.append({"fielding":trace})
	if outcome == "":
		return
	if outcome in ["WALK","HIT_BY_PITCH"]:
		runs = Runner.force(bases,b.id)
	elif outcome in ["OUT","STRIKEOUT"]:
		outs += 1
	if side == 1 and inning >= int(rules.innings) and outcome != "HOME_RUN":
		runs = mini(runs,maxi(0,score[0]-score[1]+1))
	score[side] += runs
	var event: Dictionary = {"inning":inning,"side":side,"batter":b.name,"pitcher":p.name,"outcome":outcome,"runs":runs,"outs":outs,"score":score.duplicate(),"trace":pitch_trace.duplicate(true)}
	events.append(event)
	at_bat_resolved.emit(event)
	pitch_trace.clear()
	balls = 0
	strikes = 0
	order[side] = (order[side]+1)%9
	if Inning.finished(inning,side,outs,score,int(rules.innings)):
		done = true
		game_finished.emit(summary())
	elif outs == 3:
		outs = 0
		bases = ["","",""]
		if side == 1:
			inning += 1
		side = 1-side

## Return the current team totals.
func summary() -> Dictionary:
	return {"score":score.duplicate(),"hits":hits.duplicate(),"errors":errors.duplicate(),"pitches":pitches.duplicate(),"innings":inning}
