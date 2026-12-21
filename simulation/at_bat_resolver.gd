extends RefCounted

## Resolve one pitch and expose the probability and draw for each decision.
static func pitch(b: Dictionary, p: Dictionary, r: Dictionary, rng: RandomNumberGenerator, count: int) -> Dictionary:
	var trace: Array = []
	var fatigue: float = maxf(0.0, count - float(r.hook) * float(p.stamina) / float(r.reference_stamina)) * float(r.fatigue_weight)
	var zone: bool = roll(float(r.zone) + (float(p.control)-float(r.midpoint))*float(r.control_weight)-fatigue, rng, trace, "zone")
	var swing: bool = false
	var result: String = "ball"
	if not zone and roll(float(r.hbp), rng, trace, "hbp"):
		result = "hbp"
	elif roll(float(r.swing_zone) if zone else float(r.swing_ball)-(float(b.eye)-float(r.midpoint))*float(r.eye_weight), rng, trace, "swing"):
		swing = true
		if roll(float(r.contact_base)+(float(b.contact)-float(r.midpoint))*float(r.contact_weight)-(float(p.movement)-float(r.midpoint))*float(r.movement_weight)-(float(p.velocity)-float(r.midpoint))*float(r.velocity_weight)+fatigue, rng, trace, "contact"):
			result = "foul" if roll(float(r.foul_base)+(float(b.contact)-float(r.midpoint))*float(r.foul_weight), rng, trace, "foul") else "in_play"
		else:
			result = "strike"
	elif zone:
		result = "strike"
	return {"swing":swing,"result":result,"trace":trace}

## Record a bounded probability and its seeded random draw.
static func roll(probability: float, rng: RandomNumberGenerator, trace: Array, label: String) -> bool:
	var chance: float = clampf(probability, 0.001, 0.999)
	var draw: float = rng.randf()
	trace.append({"factor":label,"probability":chance,"draw":draw})
	return draw < chance
