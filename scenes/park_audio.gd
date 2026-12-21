extends AudioStreamPlayer

const RATE := 22050
static var effects: Dictionary={}

func _ready() -> void:
	if effects.is_empty():
		effects.crack=_impact(965,0.12,35,0.37)
		effects.mitt=_impact(170,0.15,30,0.28)
		effects.foul=_impact(1370,0.1,43,0.22)
		effects.score=_impact(740,0.95,6,0.25)

## Play a locally synthesized cue at contact, independent of the match RNG.
func cue(kind: String) -> void:
	stream=effects[kind]
	play()

func _impact(hz: float,duration: float,decay: float,level: float) -> AudioStreamWAV:
	var wave:=AudioStreamWAV.new()
	wave.format=AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate=RATE
	var data:=PackedByteArray()
	var samples: int=int(RATE*duration)
	data.resize(samples*2)
	var noise:=RandomNumberGenerator.new()
	noise.seed=177
	var filtered:=0.0
	for i: int in range(samples):
		var t: float=float(i)/RATE
		var phase: float=TAU*t*hz
		filtered=lerpf(filtered,noise.randf_range(-1,1),0.46)
		var sample: float=(0.6*sin(phase)+0.4*sin(phase*2.7)+filtered)*exp(-t*decay)
		if duration>0.5:
			sample=(sin(phase)+0.75*sin(phase*1.25)+0.6*sin(phase*1.5))*exp(-t*decay)+filtered*sin(PI*t/duration)
		data.encode_s16(2*i,int(clampf(level*sample,-1,1)*32767))
	wave.data=data
	return wave
