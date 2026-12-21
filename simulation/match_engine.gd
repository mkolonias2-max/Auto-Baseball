extends RefCounted
const Resolver = preload("res://simulation/at_bat_resolver.gd")
const Runner = preload("res://simulation/baserunner.gd")
const Inning = preload("res://simulation/inning_state_machine.gd")
signal pitch_thrown(event: Dictionary)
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
var individual: Array = [{}, {}]
var lines: Array = [[0], [0]]
var bullpen_used: Array[bool] = [false, false]

## Lazily initialize a player's box score on their first action.
func _row(team: int, player: Dictionary) -> Dictionary:
	if not individual[team].has(player.id):
		individual[team][player.id] = {"name":player.name,"PA":0,"AB":0,"H":0,"HR":0,"BB":0,"HBP":0,"K":0,"RBI":0,"pitches":0,"outs":0,"run_plays":0}
	return individual[team][player.id]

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
	var fielding_side: int = 1-side
	var p: Dictionary = roster.pitchers[fielding_side]
	var strategy: Dictionary = roster.get("strategy",[{},{}])[fielding_side]
	var relief: Array = roster.get("bullpens",[[],[]])[fielding_side]
	var limit: int = int(strategy.get("hook",rules.hook))
	if not relief.is_empty() and pitches[fielding_side] >= limit and balls == 0 and strikes == 0 and pitch_trace.is_empty():
		bullpen_used[fielding_side] = true
	if bullpen_used[fielding_side]:
		p = relief[0]
	var prow: Dictionary = _row(fielding_side,p)
	pitches[fielding_side] += 1
	prow.pitches += 1
	var effective_rules: Dictionary = rules.duplicate()
	var batting_strategy: Dictionary = roster.get("strategy",[{},{}])[side]
	effective_rules.swing_zone += float(batting_strategy.get("swing_zone",0.0))
	effective_rules.swing_ball += float(batting_strategy.get("swing_ball",0.0))
	effective_rules.hr_base += float(batting_strategy.get("hr_base",0.0))
	effective_rules.hit_base += float(batting_strategy.get("hit_base",0.0))
	effective_rules.zone += float(strategy.get("zone",0.0))
	var platoon: float = 0.0
	if b.has("hand") and p.has("hand"):
		platoon = float(rules.platoon) * (-1 if b.hand==p.get("throws",p.hand) else 1)
	effective_rules.contact_base += platoon
	if inning>=int(rules.late_inning) and absi(score[0]-score[1])<=int(rules.close_margin) and bases.count("")<3:
		effective_rules.zone -= float(rules.pressure)
	var pitch: Dictionary = Resolver.pitch(b,p,effective_rules,rng,prow.pitches)
	var bases_before: Array = bases.duplicate()
	pitch_trace.append(pitch)
	var outcome: String = ""
	var runs: int = 0
	var ground: bool = false
	var fielder: String = ""
	var removed: String = ""
	var saved_outs: int = outs
	var context: Dictionary = {"side":side,"batter_id":b.id,"pitcher_id":p.id,"bases_before":bases_before,"swing":pitch.swing,"result":pitch.result,"pitcher":p.name,"batter":b.name,"platoon":platoon}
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
			defense = defense.filter(func(h: Dictionary) -> bool: return h.get("position","") != "DH")
			var mid: float = rules.midpoint
			ground = Resolver.roll(rules.ground_base+(p.movement-mid)*rules.ground_movement-(b.power-mid)*rules.fly_power,rng,trace,"ground")
			var cover: Array = defense.filter(func(h: Dictionary) -> bool: return (h.get("position","") in ["SS","2B","3B","1B","C"])==ground)
			if cover.is_empty():
				cover=defense
			var f: Dictionary = cover[rng.randi_range(0,cover.size()-1)]
			fielder=f.get("position","SS" if ground else "CF")
			var error_chance: float = rules.error_base+(b.speed-mid)*rules.speed_weight-(f.fielding-mid)*rules.fielding_weight
			var hit_chance: float = effective_rules.hit_base+(b.contact-mid)*rules.contact_weight-(p.movement-mid)*rules.movement_weight-(f.fielding-mid)*rules.fielding_weight
			hit_chance += rules.ground_hit if ground else rules.air_hit
			if Resolver.roll(error_chance,rng,trace,"error"):
				outcome = "ERROR"
				errors[1-side] += 1
				runs = Runner.hit(bases,b.id,1,false)
			elif Resolver.roll(hit_chance,rng,trace,"hit"):
				var distance: int = 1
				if not ground and Resolver.roll(rules.fly_hr+effective_rules.hr_base-rules.hr_base+(b.power-mid)*rules.power_weight,rng,trace,"home_run"):
					distance = 4
				elif Resolver.roll(rules.extra_hit,rng,trace,"extra_base"):
					distance = 3 if Resolver.roll(b.speed/rules.triple_divisor,rng,trace,"triple") else 2
				outcome = ["SINGLE","DOUBLE","TRIPLE","HOME_RUN"][distance-1]
				hits[side] += 1
				var extra: bool = false
				if distance==1 and bases[1]!="":
					var chance: float = rules.advance_base+batting_strategy.get("advance",0.0)+(_speed(batting,bases[1])-mid)*rules.advance_speed-(f.arm-mid)*rules.arm_weight
					extra=Resolver.roll(chance+(rules.two_out_bonus if outs==2 else 0.0),rng,trace,"advance")
				runs = Runner.hit(bases,b.id,distance,extra)
			elif ground and outs<2 and bases[0]!="" and Resolver.roll(rules.dp+(f.arm+f.fielding-b.speed-_speed(batting,bases[0]))*rules.dp_weight,rng,trace,"turn_two"):
				outcome="DOUBLE_PLAY"
				removed=bases[0]
				bases[0]=""
				outs+=2
			elif not ground and outs<2 and bases[2]!="" and Resolver.roll(rules.sac+(_speed(batting,bases[2])-f.arm)*rules.tag_weight+batting_strategy.get("advance",0.0),rng,trace,"tag_up"):
				outcome="SAC_FLY"
				outs+=1
				bases[2]=""
				runs=1
			else:
				outcome = "OUT"
			pitch_trace.append({"fielding":trace})
	context.merge({"balls":balls,"strikes":strikes,"count":prow.pitches})
	pitch_thrown.emit(context)
	if outcome == "":
		return
	if outcome in ["WALK","HIT_BY_PITCH"]:
		runs = Runner.force(bases,b.id)
	elif outcome in ["OUT","STRIKEOUT"]:
		outs += 1
	if side == 1 and inning >= int(rules.innings) and outcome != "HOME_RUN":
		runs = mini(runs,maxi(0,score[0]-score[1]+1))
	score[side] += runs
	lines[side][inning-1] += runs
	var brow: Dictionary = _row(side,b)
	brow.PA += 1
	if outcome not in ["WALK","HIT_BY_PITCH","SAC_FLY"]:
		brow.AB += 1
	if outcome in ["SINGLE","DOUBLE","TRIPLE","HOME_RUN"]:
		brow.H += 1
	if outcome != "ERROR":
		brow.RBI += runs
	match outcome:
		"HOME_RUN": brow.HR += 1
		"WALK": brow.BB += 1
		"HIT_BY_PITCH": brow.HBP += 1
		"STRIKEOUT": brow.K += 1
	prow.outs += outs-saved_outs
	prow.run_plays += runs
	var event: Dictionary = {"inning":inning,"side":side,"batter":b.name,"pitcher":p.name,"outcome":outcome,"runs":runs,"outs":outs,"score":score.duplicate(),"trace":pitch_trace.duplicate(true),"bases_before":bases_before,"bases":bases.duplicate(),"batter_id":b.id,"pitcher_id":p.id,"pitch_count":prow.pitches}
	var scorers: Array[String]=[]
	for i: int in [2,1,0]:
		var id: String=bases_before[i]
		if id!="" and id!=removed and id not in bases and scorers.size()<runs:
			scorers.append(id)
	if outcome=="HOME_RUN":
		scorers.append(b.id)
	event.merge(context)
	event.merge({"ground":ground,"fielder":fielder,"scorers":scorers})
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
			lines[0].append(0)
		side = 1-side
		if side == 1:
			lines[1].append(0)

## Return the current team totals.
func summary() -> Dictionary:
	return {"score":score.duplicate(),"hits":hits.duplicate(),"errors":errors.duplicate(),"pitches":pitches.duplicate(),"innings":inning,"line_score":lines.duplicate(true),"individual":individual.duplicate(true)}

func _speed(batting: Array, id: String) -> float:
	for runner: Dictionary in batting:
		if runner.id==id:
			return runner.speed
	return rules.midpoint
