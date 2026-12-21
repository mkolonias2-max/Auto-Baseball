extends SubViewportContainer

const BASES := [Vector3(5,0,0),Vector3(0,0,-5),Vector3(-5,0,0),Vector3(0,0,5)]
const SPOTS := {"C":Vector3(0,0,6),"1B":Vector3(5.5,0,-1),"2B":Vector3(2.6,0,-4.5),"SS":Vector3(-2.6,0,-4.5),"3B":Vector3(-5.5,0,-1),"LF":Vector3(-8,0,-7),"CF":Vector3(0,0,-11),"RF":Vector3(8,0,-7)}
const TEAMS := [Color("f75644"),Color("1276cc")]
const WHITE := Color("fff4d9")
const INK := Color("10213b")
const DIRT := Color("c57949")
var world := SubViewport.new()
var cam := Camera3D.new()
var mats: Dictionary = {}
var pitcher: Node3D
var hitter: Node3D
var runners: Array[Node3D] = []
var gloves: Dictionary = {}
var ball: Node3D
var elapsed := 0.0
var clock := 0.0
var play: Dictionary = {}
var target := Vector3.ZERO
var showcase := false
var wide := false
var field_side := 1
var muted := false
var audio := preload("res://scenes/park_audio.gd").new()
var played := false
var cheered := false

func _piece(parent: Node, pos: Vector3, dims: Vector3, paint: Color, shape: int = 0) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	if shape == 1:
		var globe := SphereMesh.new()
		globe.radial_segments = 12
		globe.rings = 6
		part.mesh = globe
	elif shape == 2:
		var disc := CylinderMesh.new()
		disc.radial_segments = 32
		part.mesh = disc
	else:
		part.mesh = BoxMesh.new()
	if not mats.has(paint):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = paint
		mat.roughness = 0.78
		mats[paint] = mat
	part.material_override = mats[paint]
	part.scale = dims if shape == 0 else dims * Vector3(1,0.5,1)
	part.position = pos
	parent.add_child(part)
	return part

func _figure(at: Vector3, side: int, role: String) -> Node3D:
	var pawn := Node3D.new()
	world.add_child(pawn)
	pawn.position = at
	var shirt: Color = TEAMS[side]
	var skin := Color("dc925c")
	_piece(pawn,Vector3(0,0.02,0),Vector3(0.87,0.025,0.55),Color("194438"),2)
	for d: int in [-1,1]:
		_piece(pawn,Vector3(d*0.13,0.22,0),Vector3(0.21,0.37,0.22),WHITE,1)
		_piece(pawn,Vector3(d*0.14,0.09,0.07),Vector3(0.24,0.16,0.36),INK,1)
		_piece(pawn,Vector3(d*0.28,0.52,0.06),Vector3(0.19,0.32,0.2),shirt,1).name = "Sleeve"+str(d)
		_piece(pawn,Vector3(d*0.3,0.42,0.13),Vector3.ONE*0.19,skin,1)
	_piece(pawn,Vector3(0,0.49,0),Vector3(0.52,0.53,0.46),shirt,1).name = "Jersey"
	_piece(pawn,Vector3(0,0.35,0),Vector3(0.5,0.07,0.42),INK,2)
	_piece(pawn,Vector3(0,0.51,0.228),Vector3(0.032,0.24,0.022),WHITE)
	var head := Node3D.new()
	head.name = "Head"
	pawn.add_child(head)
	head.position.y = 1.0
	_piece(head,Vector3.ZERO,Vector3(0.9,0.84,0.84),skin,1).name = "Face"
	_piece(head,Vector3(0,0.03,-0.12),Vector3(0.93,0.82,0.72),Color("42262a"),1).name="Hair"
	for d: int in [-1,1]:
		_piece(head,Vector3(d*0.165,-0.01,0.39),Vector3(0.085,0.135,0.058),INK,1)
		_piece(head,Vector3(d*0.165,0.018,0.416),Vector3.ONE*0.031,WHITE,1)
		_piece(head,Vector3(d*0.17,0.083,0.39),Vector3(0.132,0.034,0.029),INK).rotation.z = d*0.21
		_piece(head,Vector3(d*0.43,-0.035,0),Vector3(0.12,0.2,0.14),skin,1)
	_piece(head,Vector3(0,-0.15,0.39),Vector3(0.13,0.021,0.025),INK)
	_piece(head,Vector3(0,0.255,0),Vector3(1,0.55,0.98),shirt,1).name = "Cap"
	_piece(head,Vector3(0,0.16,0.36),Vector3(0.89,0.09,0.68),INK,1)
	_piece(head,Vector3(0,0.32,0.48),Vector3(0.15,0.15,0.038),WHITE).rotation.z = PI/4
	if role == "bat":
		var bat := Node3D.new()
		pawn.add_child(bat)
		bat.name = "Bat"
		bat.position = Vector3(0.3,0.54,0.25)
		_piece(bat,Vector3(0,0.58,0),Vector3(0.106,1.35,0.106),Color("ffc377"),2)
		bat.rotation.z = 0.4
	elif role == "field":
		_piece(pawn,Vector3(0.32,0.54,0.25),Vector3(0.36,0.36,0.25),Color("843e20"),1)
	return pawn

func _ready() -> void:
	if not showcase:
		add_child(audio)
	else:
		audio.free()
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	world.own_world_3d = true
	add_child(world)
	var sun := DirectionalLight3D.new()
	world.add_child(sun)
	sun.rotation_degrees = Vector3(-48,-35,0)
	sun.light_energy = 1.05
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("719ec8")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("fff7eb")
	env.ambient_light_energy = 0.68
	cam.environment = env
	world.add_child(cam)
	cam.current = true
	_crowd()
	_piece(world,Vector3(0,-0.36,-6),Vector3(100,0.2,70),Color("286850"))
	for i: int in range(22):
		_piece(world,Vector3(0,-0.12,11-i*1.35),Vector3(52,0.16,1.36),Color("339266") if i%2 else Color("2a855e"))
	for s: float in [7.95,6.1]:
		_piece(world,Vector3(0,-0.023 if s>7 else -0.01,0),Vector3(s,0.04,s),DIRT if s>7 else Color("36a167")).rotation.y=PI/4
	for b: Vector3 in BASES:
		_piece(world,b,Vector3(1.7,0.05,1.7),DIRT,2)
		_piece(world,b+Vector3.UP*0.05,Vector3(0.43,0.055,0.43),WHITE).rotation.y=PI/4
	_piece(world,Vector3.ZERO,Vector3(1.9,0.09,1.9),DIRT,2)
	for d: int in [-1,1]:
		_piece(world,Vector3(d*6,0.026,-0.75),Vector3(0.044,0.02,17),WHITE).rotation.y=-d*PI/4
		_piece(world,Vector3(d*12,2,-7),Vector3(0.095,5,0.095),Color("ffcd43"))
	for i: int in range(-12,13):
		var pivot := Node3D.new()
		world.add_child(pivot)
		pivot.rotation.y=i*0.115
		pivot.position.z=5
		_piece(pivot,Vector3(0,0.68,-17),Vector3(2.05,1.45,0.3),Color("163357"))
		_piece(pivot,Vector3(0,1.45,-17),Vector3(2.05,0.1,0.35),Color("ffbc42"))
		for j: int in range(4):
			_piece(pivot,Vector3(0,1.4+j*0.43,-17.8-j*0.6),Vector3(2.4,0.5,0.7),Color("395474") if (j+i)%2 else Color("587594"))
		if i%6==0:
			_piece(pivot,Vector3(0,4,-21),Vector3(0.16,8,0.16),INK)
			_piece(pivot,Vector3(0,8,-21),Vector3(2.5,1.1,0.3),WHITE)
	pitcher = _figure(Vector3.ZERO,1,"field")
	hitter = _figure(Vector3(-0.74,0,5),0,"bat")
	hitter.rotation.y=1.35
	for key: String in SPOTS:
		gloves[key]=_figure(SPOTS[key],1,"field")
	gloves.C.rotation.y=PI
	for i: int in range(4):
		var runner := _figure(BASES[3],0,"run")
		runner.visible=false
		runners.append(runner)
	ball=_piece(world,Vector3.ZERO,Vector3.ONE*0.185,WHITE,1)
	ball.visible=false
	_process(0.0)

## Begin a visual pitch from simulation data.
func deliver(event: Dictionary) -> void:
	elapsed=0
	played=false
	cheered=false
	play=event
	if field_side != 1-int(event.side):
		field_side=1-int(event.side)
		for pawn: Node3D in [pitcher,hitter]+gloves.values()+runners:
			var defending: bool = pawn == pitcher or pawn in gloves.values()
			for path: String in ["Jersey","Head/Cap","Sleeve1","Sleeve-1"]:
				pawn.get_node(path).material_override=mats[TEAMS[field_side if defending else 1-field_side]]
	for pawn: Node3D in [pitcher,hitter]:
		var id: String = event.pitcher_id if pawn==pitcher else event.batter_id
		pawn.scale.y=1.18 if id=="randy_johnson" else 1.0
		pawn.get_node("Head/Hair").scale.y=0.69 if id in ["tim_lincecum","randy_johnson"] else 0.41

## Use resolved snapshots to animate each occupied base in order.
func show_play(event: Dictionary) -> void:
	play=event
	target=SPOTS.get(event.fielder,SPOTS.CF)
	if event.outcome=="HOME_RUN":
		target=BASES[3].lerp(target,22.0/BASES[3].distance_to(target))

func _process(delta: float) -> void:
	clock+=delta
	elapsed+=delta
	if showcase:
		cam.position=Vector3(0.52+sin(clock*0.4)*0.15,1.12,1.83)
		cam.look_at(Vector3(-0.28,0.79,0))
		pitcher.get_node("Head").rotation.z=sin(clock*3)*0.12
		return
	var t: float = clampf((elapsed-0.44)/1.07,0,1)
	var pitch_t: float = clampf((elapsed-0.13)/0.31,0,1)
	var result: String = play.get("outcome","")
	var fair: bool = result!="" and result not in ["WALK","HIT_BY_PITCH","STRIKEOUT"]
	if not muted and not play.is_empty():
		if not played and elapsed>=0.44:
			played=true
			audio.cue("crack" if fair else "foul" if play.result=="foul" else "mitt")
		if not cheered and elapsed>=1.12 and play.get("runs",0)>0:
			cheered=true
			audio.cue("score")
	var zoom: float = 1.0 if wide else smoothstep(0.0,0.34,t) if fair or result=="WALK" or result=="HIT_BY_PITCH" else 0.0
	cam.position=Vector3(1.33,1.61,7.6).lerp(Vector3(0,11.3,10.4),zoom)
	cam.look_at(Vector3(-0.55,0.84,3.8).lerp(Vector3(0,0,-1.2),zoom))
	gloves.C.visible=zoom>0.6
	pitcher.rotation.x=sin(pitch_t*PI)*0.42
	var wind: float=sin(PI*smoothstep(0.0,0.39,elapsed))
	pitcher.get_node("Sleeve-1").position.y=0.52+wind*0.32
	pitcher.rotation.y=-wind*0.74
	pitcher.position.z=wind*0.32
	pitcher.get_node("Head").rotation.z=sin(clock*5)*0.08
	hitter.get_node("Head").rotation.z=sin(clock*6)*0.11
	var swing: float = smoothstep(0.33,0.51,elapsed) if fair or play.get("swing",false) else 0.0
	hitter.rotation.y=2.2-swing*1.35
	hitter.get_node("Bat").rotation.z=0.4-2.0*swing
	hitter.get_node("Bat").rotation.y=-1.52
	hitter.visible=t<0.08 or not play.has("bases") or not play.batter_id in play.bases and result!="HOME_RUN"
	ball.visible=not play.is_empty() and elapsed>=0.13 and (pitch_t<1 or (fair and t<0.92))
	var contact := Vector3(0,0.67,5)
	ball.position=Vector3(-0.3,1.21,0).lerp(contact,pitch_t)
	if fair and t>0:
		var u: float = minf(1,t*1.2)
		ball.position=contact.lerp(target+Vector3.UP*0.55,u)+Vector3.UP*sin(PI*u)*(0.18 if play.ground else 4.5)
	for key: String in gloves:
		var f: Node3D=gloves[key]
		f.position=SPOTS[key]
		if fair and key==play.fielder:
			f.position.z+=sin(t*PI)*0.6
			f.position.y=sin(t*PI)*0.22
	if play.is_empty():
		return
	var old: Array=play.bases_before
	var new_bases: Array=play.get("bases",old)
	for i: int in range(4):
		var pawn: Node3D=runners[i]
		var id: String=old[i] if i<3 else play.batter_id
		var end: int=new_bases.find(id)
		var start: int=i if i<3 else -1
		if end<0 and id in play.get("scorers",[]):
			end=3
		pawn.visible=id!="" and end>=0 and (i<3 or t>=0.08) and not (end==3 and t>=1)
		if pawn.visible:
			var progress: float=lerpf(start,end,t)
			var n: int=floori(progress)
			pawn.position=BASES[posmod(n,4)].lerp(BASES[(n+1)%4],progress-n)
			pawn.rotation.y=PI*0.75+(n+1)*PI*0.5
			pawn.get_node("Head").rotation.z=0.17*sin(clock*16)
			if start!=end and t<1:
				pawn.position.y=absf(sin(clock*15))*0.11

func _crowd() -> void:
	var stands:=MultiMeshInstance3D.new()
	var fans:=MultiMesh.new()
	fans.transform_format=MultiMesh.TRANSFORM_3D
	fans.use_colors=true
	var mesh:=BoxMesh.new()
	var cloth:=StandardMaterial3D.new()
	cloth.vertex_color_use_as_albedo=true
	mesh.material=cloth
	fans.mesh=mesh
	fans.instance_count=25*4*9
	var palette: Array[Color]=[WHITE,TEAMS[0],INK,TEAMS[1],Color("ffaa34"),Color("94bece")]
	var n:=0
	for section: int in range(-12,13):
		for tier: int in range(4):
			for seat: int in range(9):
				var angle: float=section*0.115+(seat-4)*0.012
				var loc:=Vector3(0,1.81+tier*0.43,-17.8-tier*0.6).rotated(Vector3.UP,angle)
				loc.z+=5
				var dims:=Vector3(0.16,0.26+sin(n*3.8)*0.075,0.15)
				fans.set_instance_transform(n,Transform3D(Basis.from_scale(dims),loc))
				fans.set_instance_color(n,palette[posmod(n*17+section*tier+n*n,6)])
				n+=1
	stands.multimesh=fans
	world.add_child(stands)
	for i: int in range(-15,16):
		var height: float=5.0+absf(sin(i*3.7))*6
		_piece(world,Vector3(i*2.7,height/2,-24-absf(i%4)),Vector3(2.62,height,2.4),Color("4b6688") if i%2 else Color("506288"))
