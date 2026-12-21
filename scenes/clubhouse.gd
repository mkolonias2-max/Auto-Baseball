extends Control

const Core = preload("res://simulation/match_engine.gd")
const Diamond = preload("res://scenes/diamond.gd")
const Draft = preload("res://simulation/draft.gd")
const Career = preload("res://simulation/career.gd")
const BG = Color("#081323")
const PANEL = Color("#132b46")
const MINT = Color("#72dcdb")
const PAPER = Color("#f4f4ed")
const GOLD = Color("#ffba54")
var shell: VBoxContainer
var top: Label
var view: VBoxContainer
var profile_overlay: Control
var draft: RefCounted
var engine: RefCounted
var catalog: Dictionary
var tuning: Dictionary
var rules: Dictionary
var session_seed: int = 12041
var strategy: Array = ["Balanced","Balanced","Normal"]
var hook: int = 78
var log_view: RichTextLabel
var diamond: Control
var projection_id := 0
var dual := false
var silence := false
var coverage: Label
var speed: int = 1
var next_play: float = 0.0
var finished: Dictionary
var batting_spots: Array = []
var career: RefCounted
var starter_id: String
var relief_id: String
var relief_avatar_id: String
var draft_notice: Label
const POSITION_NAMES: Dictionary = {"SP":"Starting pitcher","RP":"Relief pitcher","1B":"First base","2B":"Second base","3B":"Third base","SS":"Shortstop","C":"Catcher","LF":"Left field","CF":"Center field","RF":"Right field","DH":"Designated hitter"}
var play_detail: Label
var offer_message: String = ""
var managed_side: int = 1
var club_names: Array[String] = ["Visitors","Home"]

func _ready() -> void:
	catalog = _read("avatars")
	tuning = _read("strategy_modifiers")
	rules = _read("rules")
	career = Career.new(_read("career_rules"),session_seed)
	career.load_from()
	theme = _club_theme()
	var background := ColorRect.new()
	background.color = BG
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge: String in ["left","right","top","bottom"]:
		margin.add_theme_constant_override("margin_"+edge,20)
	add_child(margin)
	shell = VBoxContainer.new()
	shell.add_theme_constant_override("separation",14)
	margin.add_child(shell)
	top = _label(shell,"",32)
	view = VBoxContainer.new()
	view.add_theme_constant_override("separation",8)
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shell.add_child(view)
	_menu()

func _surface(fill: Color, edge: Color, radius: int = 12) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style

func _club_theme() -> Theme:
	var skin := Theme.new()
	skin.default_font_size = 22
	for type: String in ["Button","OptionButton"]:
		skin.set_stylebox("normal",type,_surface(PANEL,Color("#285070")))
		skin.set_stylebox("hover",type,_surface(Color("#214568"),Color("#4983a9")))
		skin.set_stylebox("pressed",type,_surface(Color("#35618d"),GOLD))
		skin.set_stylebox("disabled",type,_surface(Color("#132923"),Color("#234035")))
		skin.set_color("font_color",type,PAPER)
		skin.set_color("font_pressed_color",type,PAPER)
	skin.set_stylebox("panel","PanelContainer",_surface(PANEL,Color("#285070"),18))
	skin.set_constant("separation","VBoxContainer",10)
	skin.set_constant("separation","HBoxContainer",12)
	skin.set_constant("h_separation","GridContainer",10)
	skin.set_constant("v_separation","GridContainer",10)
	return skin

func _highlight(button: Button) -> Button:
	button.add_theme_stylebox_override("normal",_surface(GOLD,GOLD))
	button.add_theme_stylebox_override("hover",_surface(Color("#ffdb8d"),GOLD))
	button.add_theme_stylebox_override("pressed",_surface(Color("#d09851"),GOLD))
	for key: String in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		button.add_theme_color_override(key,BG)
	button.custom_minimum_size.y = 62
	return button

func _read(name: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/"+name+".json"))

func _reset(title: String) -> void:
	projection_id+=1
	top.text = title
	for child: Node in view.get_children():
		view.remove_child(child)
		child.queue_free()

func _label(parent: Control, value: String, size_px: int = 19) -> Label:
	var label := Label.new()
	label.text = value
	label.modulate = PAPER
	label.add_theme_font_size_override("font_size",maxi(size_px,21))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func _button(parent: Control, value: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size = Vector2(112,54)
	button.add_theme_font_size_override("font_size",22)
	button.clip_text = true
	if parent is HBoxContainer:
		if value=="Move up" or value.begins_with("Offer "):
			button.custom_minimum_size.x=152
		elif value!="Profile":
			button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			button.add_theme_font_size_override("font_size",20)
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _scroll(parent: Control) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.scroll_deadzone = 14
	scroll.follow_focus = true
	parent.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	return content

func _menu() -> void:
	_reset("AUTO BASEBALL   /   CLUBHOUSE")
	var content: VBoxContainer = _scroll(view)
	var hero := PanelContainer.new()
	content.add_child(hero)
	var header := HBoxContainer.new()
	hero.add_child(header)
	var portrait := Diamond.new()
	portrait.showcase=true
	portrait.custom_minimum_size=Vector2(350,204)
	header.add_child(portrait)
	var summary := VBoxContainer.new()
	summary.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	header.add_child(summary)
	_label(summary,"BALLPARK    /    02     •     "+str(career.state.meta).to_upper()+" LEAGUE",18).modulate=MINT
	_label(summary,"HARBOUR ACES",34)
	_label(summary,"Season %d   /   Series %d       %d W  ·  %d L       CASH  $%d" % [career.state.season,career.state.series,career.state.wins,career.state.losses,career.state.cash],22).modulate = MINT
	_set_fixture()
	_label(summary,"%s at %s · %s" % [club_names[0],club_names[1],"Game "+str(int(career.state.game)) if not career.awaiting_week() else "Series complete"],26)
	var rank: int=1
	for entry: Dictionary in career.standings():
		if entry.id=="user":
			break
		rank+=1
	_label(summary,"#%d of %d     •     Payroll $%d / $%d     •     %d operators" % [rank,career.rules.league.size(),career.weekly_payroll(),career.rules.market.salary_cap,career.state.operators.size()],19).modulate=GOLD
	var nav := HBoxContainer.new()
	content.add_child(nav)
	for item: Array in [["Standings",_standings],["Operator roster",_roster],["Operator market",_market],["Club records",_records],["Fixtures",_schedule]]:
		var nav_btn: Button = _button(nav,item[0],item[1])
		nav_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if "user" in career.state.rookie_order:
		_highlight(_button(view,"Rookie draft decision",_rookies))
	elif career.awaiting_week():
		_highlight(_button(view,"Weekly management",_week))
	elif career.recruitment_open() and not career.opening_blockers().is_empty():
		_label(content,"Build your squad before Opening Day. Still needed: " + "; ".join(career.opening_blockers()) + ".",22)
		_highlight(_button(view,"Recruit operators",_market))
	else:
		_label(content,"Scout the opponent, draft a legend for each position, then send your lineup out to play.",22)
		_highlight(_button(view,"Open the draft room",_open_draft))

	if not career.state.get("diary",[]).is_empty():
		_label(content,"RECENT GAMES",19).modulate=MINT
		for entry: String in career.state.diary.slice(0,3):
			_label(content,entry,19)
	else:
		var guide:=HBoxContainer.new()
		content.add_child(guide)
		for item: Array in [["01   RECRUIT","Your operators keep their skills and fatigue between games."],["02   DRAFT","Ban two legends. Pick a fresh season form for each position."],["03   COMPETE","Plan three starts. Watch the game or jump to the final score."]]:
			var pane:=PanelContainer.new()
			pane.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			guide.add_child(pane)
			var col:=VBoxContainer.new()
			pane.add_child(col)
			_label(col,item[0],21).modulate=GOLD
			_label(col,item[1],19)

func _set_fixture() -> void:
	var away_id: String = ""
	for pair: Array in career.state.schedule[int(career.state.series)-1]:
		if "user" in pair:
			away_id = pair[0]
			break
	managed_side = 0 if away_id == "user" else 1
	club_names[managed_side] = "Harbour Aces"
	club_names[1-managed_side] = str(career.opponent().get("name","Visitors"))

func _open_draft() -> void:
	if career.recruitment_open() and not career.opening_blockers().is_empty():
		_market()
		return
	dual=false
	session_seed = career.next_game_seed()
	draft = Draft.new(catalog,session_seed,career.rules.get("meta_weights",{}).get(career.state.meta,{}))
	_render_draft()

func _render_draft() -> void:
	while draft.stage != "complete" and draft.current_team == 0:
		if not draft.auto_pick():
			break
	if draft.stage == "complete":
		_lineup()
		return
	_reset("AUTO BASEBALL   /   DRAFT ROOM")
	var position: String = draft.active_position()
	var stage_title: String = "Pool-wide bans" if position == "" else "%02d / 11   %s · %s" % [Draft.PICK_ORDER.find(position)+1, position, POSITION_NAMES[position]]
	_label(view,stage_title,30)
	var picks: Array=draft.teams[0].picks
	var recent: String="No picks yet" if picks.is_empty() else str(draft.index[picks.back()].name)
	_label(view,"You %d / 11    ·    Opposition %d / 11     /     Last opposing pick     %s" % [draft.teams[1].picks.size(),picks.size(),recent],21).modulate = MINT
	var nav := HBoxContainer.new()
	view.add_child(nav)
	_button(nav,"Draft board",_board)
	_button(nav,"Auto this turn",func() -> void:
		if draft.auto_pick():
			_render_draft())
	_highlight(_button(nav,"Auto finish draft",func() -> void:
		if draft.finish_automatically():
			_render_draft()
		else:
			draft_notice.text = "The draft could not finish. Choose a player for the current position."))
	draft_notice = _label(view,"Auto finish considers every open position and keeps your manual choices." if position == "" else "V / C / M / S = velocity, control, movement, stamina.    C / P / E / S = contact, power, eye, speed.",21)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.add_child(body)
	var scroll: VBoxContainer = _scroll(body)
	var grid := GridContainer.new()
	grid.columns = 2 if position != "" else 3
	scroll.add_child(grid)
	for f: Dictionary in draft.available():
		var card := _button(grid,"%s   %d   ·   %s\n%s    %s" % [f.name,f.year,f.hand,"/".join(f.positions),_card_stats(f)],func() -> void:
			if draft.apply(f.id):
				_render_draft()
			else:
				draft_notice.text = draft.last_error)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size.y = 88
		card.add_theme_font_size_override("font_size",18)
		var bar:=ColorRect.new()
		bar.mouse_filter=Control.MOUSE_FILTER_IGNORE
		bar.color=GOLD if f.has("velocity") else MINT
		bar.position=Vector2(3,14)
		bar.size=Vector2(4,60)
		card.add_child(bar)
	if position != "":
		var operator_panel: VBoxContainer = _scroll(body)
		operator_panel.get_parent().size_flags_stretch_ratio = 0.62
		_label(operator_panel,"OPERATORS · " + position,26).modulate = MINT
		_label(operator_panel,"Position rating / fatigue. Tap for full profile.",21)
		var ratings: Array = career.state.operators.values().filter(func(op: Dictionary) -> bool:
			return position in op.roles and (position != "SP" or not op.id in career.state.started_this_series))
		ratings.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
			return career.position_rating(a,position) - float(a.fatigue) * 0.12 > career.position_rating(b,position) - float(b.fatigue) * 0.12)
		for op: Dictionary in ratings:
			var card: Button = _button(operator_panel,"%s   ·   %d   /   %.0f" % [op.name,career.position_rating(op,position),op.fatigue],func() -> void: _show_operator(op))
			card.alignment = HORIZONTAL_ALIGNMENT_LEFT

func _card_stats(player: Dictionary) -> String:
	if "SP" in player.positions or "RP" in player.positions:
		return "V%d  C%d  M%d  S%d" % [player.velocity,player.control,player.movement,player.stamina]
	return "C%d  P%d  E%d  S%d" % [player.contact,player.power,player.eye,player.speed]

func _choices(parent: Control, title: String, values: Array, current: int, change: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var caption: Label = _label(row,title,20)
	caption.autowrap_mode = TextServer.AUTOWRAP_OFF
	caption.custom_minimum_size.x = 174
	var options := OptionButton.new()
	options.fit_to_longest_item = false
	options.clip_text = true
	options.add_theme_font_size_override("font_size",18)
	options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	options.custom_minimum_size = Vector2(150,54)
	for item: Variant in values:
		options.add_item(str(item))
	options.select(current)
	options.item_selected.connect(change)
	row.add_child(options)
	return row

func _lineup() -> void:
	_reset("AUTO BASEBALL   /   SCOUT & SET THE ORDER")
	var m: Dictionary = draft.matchup()
	if batting_spots.is_empty():
		batting_spots = m.home.duplicate()
	_label(view,"Opposing starter: %s (%s)  ·  Velocity %d  ·  Control %d  ·  Movement %d" % [m.pitchers[0].name,str(int(m.pitchers[0].year)),m.pitchers[0].velocity,m.pitchers[0].control,m.pitchers[0].movement])
	var active_synergies: Array[String] = _synergies()
	_label(view,"Lineup synergies: " + ("none yet" if active_synergies.is_empty() else ", ".join(active_synergies)),17)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.add_child(body)
	var order_box: VBoxContainer = _scroll(body)
	_label(order_box,"BATTING ORDER",25).modulate = MINT
	for i: int in range(batting_spots.size()):
		var h: Dictionary = batting_spots[i]
		var row := HBoxContainer.new()
		order_box.add_child(row)
		var controller: String=starter_id if dual and h.position=="DH" else career.field_operator(h.position)
		var person: Dictionary=career.state.operators.get(controller,{})
		var bonus: float=career.familiarity(person,h.id,false)
		var title: Button = _button(row,"%d   %s   %s   %d\n%s   •   mastery +%.2f" % [i+1,h.position,h.name,h.year,person.get("name",""),bonus],func() -> void:
			var id: String = starter_id if dual and h.position=="DH" else career.field_operator(str(h.position))
			if career.state.operators.has(id):
				_show_operator(career.state.operators[id]))
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.alignment = HORIZONTAL_ALIGNMENT_LEFT
		title.add_theme_font_size_override("font_size",18)
		if i > 0:
			_button(row,"Move up",func() -> void:
				var previous: Dictionary = batting_spots[i-1]
				batting_spots[i-1] = batting_spots[i]
				batting_spots[i] = previous
				_lineup())
	var plan: VBoxContainer = _scroll(body)
	_label(plan,"PITCHING & TACTICS",25).modulate = MINT
	_label(plan,"Avatars: %s starts · %s in relief" % [m.pitchers[1].name,m.bullpens[1][0].name])
	if "DH" in m.pitchers[1].positions:
		_button(plan,"Restore drafted DH" if dual else "Hit with starter • +%d load" % career.rules.mastery.two_way_load,func() -> void:
			dual=not dual
			for i: int in range(batting_spots.size()):
				if batting_spots[i].position=="DH":
					var replacement: Dictionary=m.pitchers[1].duplicate() if dual else m.home.filter(func(h: Dictionary) -> bool: return h.position=="DH")[0].duplicate()
					replacement.position="DH"
					batting_spots[i]=replacement
			_lineup())
	var starters: Array = career.starter_options()
	var starter_names: Array = []
	var default_pair: Array[String] = career.preferred_pitching_pair(starter_id)
	var selected: int = 0
	for i: int in range(starters.size()):
		var op: Dictionary = starters[i]
		starter_names.append("%s   %d" % [op.name,career.position_rating(op,"SP")])
		if op.id == starter_id or (starter_id.is_empty() and op.id == default_pair[0]):
			selected = i
	starter_id = starters[selected].id
	var starter_row: HBoxContainer = _choices(plan,"Starter operator",starter_names,selected,func(index: int) -> void:
		starter_id = starters[index].id
		_lineup())
	_button(starter_row,"Profile",func() -> void: _show_operator(career.state.operators[starter_id]))
	var reliefs: Array = career.bullpen_options(starter_id)
	if not reliefs.is_empty():
		var relief_names: Array = []
		var relief_selected: int = 0
		var preferred_relief: String = career.preferred_pitching_pair(starter_id)[1]
		var current_relief: String = relief_id if reliefs.any(func(op: Dictionary) -> bool: return op.id == relief_id) else preferred_relief
		for i: int in range(reliefs.size()):
			var op: Dictionary = reliefs[i]
			relief_names.append("%s   %d   /   %.0f" % [op.name,career.position_rating(op,"RP"),op.fatigue])
			if op.id == current_relief:
				relief_selected = i
		relief_id = reliefs[relief_selected].id
		var relief_row: HBoxContainer = _choices(plan,"Relief operator",relief_names,relief_selected,func(index: int) -> void: relief_id = reliefs[index].id)
		_button(relief_row,"Profile",func() -> void: _show_operator(career.state.operators[relief_id]))
	else:
		relief_id = ""
	var starter: Dictionary=career.state.operators[starter_id]
	_label(plan,"%s   /   +%.2f mound mastery   ·   %.0f fatigue" % [starter.name,career.familiarity(starter,m.pitchers[1].id,true),starter.fatigue],19).modulate=GOLD
	var forecast: Label=_label(plan,"",19)
	forecast.modulate=MINT
	_forecast(forecast,m.pitchers[0])
	var keys: Array = ["batting","pitching","running"]
	for i: int in range(keys.size()):
		var choices: Array = tuning[keys[i]].keys()
		_choices(plan,str(keys[i]).capitalize(),choices,choices.find(strategy[i]),func(index: int) -> void:
			strategy[i] = choices[index]
			_forecast(forecast,m.pitchers[0]))
	var hooks: Array = [60,70,78,90,105]
	_choices(plan,"Starter hook",hooks,hooks.find(hook),func(index: int) -> void: hook = hooks[index])
	var submit:=HBoxContainer.new()
	view.add_child(submit)
	_button(submit,"Project matchup",_project)
	_highlight(_button(submit,"Play ball",_play))

func _synergies() -> Array[String]:
	var active: Array[String] = []
	for name: String in tuning.synergy:
		var card: Dictionary = tuning.synergy[name]
		var qualifying: int = 0
		for h: Dictionary in batting_spots:
			if h[card.stat] >= card.minimum:
				qualifying += 1
		if qualifying >= int(card.count):
			active.append(name)
	return active

func _match_input() -> Dictionary:
	var match_data: Dictionary = draft.matchup()
	var operator_lineup: Dictionary = career.field_assignments()
	match_data.home = []
	for original: Dictionary in batting_spots:
		var operator_id: String = str(operator_lineup.get(original.position, ""))
		if dual and original.position=="DH":
			operator_id=starter_id
		var merged: Dictionary = career.bind_avatar(original,operator_id)
		match_data.home.append(original if merged.is_empty() else merged)
	match_data.pitchers[1] = career.bind_avatar(match_data.pitchers[1],starter_id,true)
	relief_avatar_id = match_data.bullpens[1][0].id
	if relief_id != "":
		match_data.bullpens[1][0] = career.bind_avatar(match_data.bullpens[1][0],relief_id,true)
	else:
		match_data.bullpens[1].clear()
	var home_plan: Dictionary = {"hook":hook}
	for i: int in range(strategy.size()):
		home_plan.merge(tuning[["batting","pitching","running"][i]][strategy[i]],true)
	for name: String in _synergies():
		var card: Dictionary = tuning.synergy[name]
		for stat: Variant in card.modifiers:
			home_plan[stat] = float(home_plan.get(stat,0.0)) + float(card.modifiers[stat])
	match_data["strategy"] = [{},home_plan]
	if managed_side == 0:
		var old_away: Array = match_data.away
		match_data.away = match_data.home
		match_data.home = old_away
		for key: String in ["pitchers","bullpens","strategy"]:
			match_data[key].reverse()
	return match_data

func _play() -> void:
	var match_data: Dictionary = _match_input()
	engine = Core.new(match_data,rules,session_seed)
	finished = {}
	speed = 1
	next_play = 0.0
	_reset("AUTO BASEBALL   /   LIVE AT THE PARK")
	var controls := HBoxContainer.new()
	view.add_child(controls)
	_button(controls,"Pause",func() -> void: speed = 0; diamond.set_process(false))
	_button(controls,"Live",func() -> void: speed = 1; diamond.set_process(true))
	_button(controls,"Fast",func() -> void: speed = 12; next_play=0; diamond.set_process(true))
	_button(controls,"Sim to final",func() -> void: speed = 300; next_play=0; diamond.set_process(true))
	_button(controls,"Camera",func() -> void: diamond.wide=not diamond.wide)
	_button(controls,"Full field",func() -> void: log_view.visible=not log_view.visible)
	var sound:=_button(controls,"Unmute" if silence else "Mute",func() -> void: silence=not silence)
	sound.pressed.connect(func() -> void:
		diamond.muted=silence
		sound.text="Unmute" if silence else "Mute")
	coverage=_label(view,"First pitch",20)
	coverage.modulate=MINT
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.add_child(split)
	diamond = Diamond.new()
	diamond.muted=silence
	diamond.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	diamond.size_flags_stretch_ratio=2.25
	split.add_child(diamond)
	log_view = RichTextLabel.new()
	log_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_view.scroll_following = true
	split.add_child(log_view)
	play_detail = _label(view,"Waiting for the first pitch.",16)
	top.text="%s  0    /    %s  0     ·     TOP 1" % club_names
	engine.pitch_thrown.connect(_pitch)
	engine.at_bat_resolved.connect(_on_play)
	engine.game_finished.connect(_on_final)

func _process(delta: float) -> void:
	if engine == null or engine.done or speed == 0:
		return
	next_play -= delta
	if next_play > 0.0:
		return
	next_play = 0.65 if speed == 1 else 0.0
	var deadline: int = Time.get_ticks_usec() + 2500
	for i: int in range(speed):
		engine.step()
		if engine.done or Time.get_ticks_usec() >= deadline:
			break

func _on_play(event: Dictionary) -> void:
	top.text = "%s %d   %s %d   /   %s %d · %d out" % [club_names[0],event.score[0],club_names[1],event.score[1],"TOP" if event.side == 0 else "BOT",event.inning,event.outs]
	if speed==1:
		next_play=1.64
	diamond.show_play(event)
	log_view.add_text("%s vs %s\n%s%s\n\n" % [event.batter,event.pitcher,event.outcome.replace("_"," ").capitalize(),"  ·  %d scored" % event.runs if event.runs else ""])
	var causes: Array[String] = []
	var last: Dictionary = event.trace.back()
	for factor: Dictionary in last.get("fielding",last.get("trace",[])):
		causes.append("%s %.0f%%" % [str(factor.factor).replace("_"," "),float(factor.probability)*100.0])
	play_detail.text = "Last play: %s  ·  pitchers' count %d  ·  %s" % [event.outcome.replace("_"," ").capitalize(),event.pitch_count," / ".join(causes)]


func _on_final(result: Dictionary) -> void:
	finished = result
	var relief: Dictionary = {}
	if result.individual[managed_side].has(relief_avatar_id) and relief_id != "":
		relief[relief_id] = result.individual[managed_side][relief_avatar_id].pitches
	var home_stats: Array = result.individual[managed_side].values()
	var plate_apps: int = 0
	var home_runs: int = 0
	var strikeouts: int = 0
	for player: Dictionary in home_stats:
		plate_apps += int(player.PA)
		home_runs += int(player.HR)
		strikeouts += int(player.K)
	var totals: Dictionary = {"plate_appearances":plate_apps,"home_runs":home_runs,"strikeouts":strikeouts}
	if career.record_game(starter_id,result.score[managed_side] > result.score[1-managed_side],relief,totals):
		career.archive(engine.roster,managed_side,result,club_names[1-managed_side])
		_save()
	top.text = "FINAL   /   %s %d    %s %d     ·     %d innings" % [club_names[0],result.score[0],club_names[1],result.score[1],result.innings]
	_button(view,"Open box score",_box)

func _box() -> void:
	_reset("FINAL   /   %s %d    %s %d     ·     %d innings" % [club_names[0],finished.score[0],club_names[1],finished.score[1],finished.innings])
	var scroll: VBoxContainer = _scroll(view)
	_label(scroll,"SCORING PLAYS   /   PITCH LOG",26).modulate=GOLD
	for e: Dictionary in engine.events:
		if e.runs>0 or e.outcome=="DOUBLE_PLAY":
			_button(scroll,"%s %d   ·   %s    %s    %d – %d    /    Review" % ["T" if e.side==0 else "B",e.inning,e.batter,e.outcome.replace("_"," "),e.score[0],e.score[1]],func() -> void: _review(e))
	for side: int in range(2):
		_label(scroll,("%s  ·  R %d  H %d  E %d  ·  " % [club_names[side],finished.score[side],finished.hits[side],finished.errors[side]]) + str(finished.line_score[side]),22)
		for p: Dictionary in finished.individual[side].values():
			if p.PA > 0:
				_label(scroll,"%s   AB %d   H %d   HR %d   BB %d   RBI %d   K %d" % [p.name,p.AB,p.H,p.HR,p.BB,p.RBI,p.K],17)
			if p.pitches > 0:
				_label(scroll,"%s   Pitches %d   Outs recorded %d" % [p.name,p.pitches,p.outs],17)
	_button(view,"Back to clubhouse",func() -> void:
		starter_id = ""
		relief_id = ""
		batting_spots = []
		_menu())

func _save() -> void:
	var result: Error = career.save_to()
	if result != OK:
		_label(view,"Could not save this career: error %d" % result)

func _week() -> void:
	_reset("AUTO BASEBALL   /   WEEKLY MANAGEMENT")
	_label(view,"Cash $%d · Payroll $%d · Debt $%d" % [career.state.cash,career.weekly_payroll(),career.state.debt],23)
	var total: int = int(career.rules.weekly_attention)
	var choices: Array[int] = [total/3,total/3,total-2*(total/3)]
	_label(view,"League distribution $%d/week · Marketing $%d/point" % [career.rules.weekly_league_distribution, career.rules.marketing_revenue_each],17)
	var readout: Label = _label(view,"Training %d · Marketing %d · Rest %d  /  %d points" % [choices[0],choices[1],choices[2],total])
	var sliders: Array[HSlider] = []
	var action := Button.new()
	for i: int in range(3):
		var row := HBoxContainer.new()
		view.add_child(row)
		_label(row,["Training (development)","Marketing (cash)","Rest (recovery)"][i],19).custom_minimum_size.x = 242
		var slider := HSlider.new()
		slider.max_value = total
		slider.value = choices[i]
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.custom_minimum_size.y = 34
		sliders.append(slider)
		row.add_child(slider)
		slider.value_changed.connect(func(value: float) -> void:
			choices[i] = int(value)
			readout.text = "Training %d · Marketing %d · Rest %d  /  %d points" % [choices[0],choices[1],choices[2],total]
			action.disabled = choices[0]+choices[1]+choices[2] != total)
	var facilities := HBoxContainer.new()
	view.add_child(facilities)
	for key: String in ["training","analytics","medical","academy"]:
		if not career.state.facilities.has(key):
			continue
		var facility: Dictionary = career.state.facilities[key]
		var cost: int = career.facility_cost(key)
		var button: Button = _button(facilities,"%s L%d · $%d" % [key.capitalize(),facility.level,cost],func() -> void:
			if career.buy_facility(key):
				_save()
				_week())
		button.disabled = facility.weeks_left > 0 or int(facility.level) >= int(career.rules.facility_max_level) or cost > int(career.state.cash)
		if facility.weeks_left > 0:
			button.text = "%s · %d weeks left" % [key.capitalize(),facility.weeks_left]
	_label(view,"Training accelerates growth. Analytics expands scouting. Medical restores condition. Academy improves rookie quality.",19).modulate=MINT
	action.text = "Finish the week"
	action.custom_minimum_size.y = 46
	view.add_child(action)
	action.pressed.connect(func() -> void:
		if career.allocate_week(choices[0],choices[1],choices[2]):
			_save()
			_menu())

func _standings() -> void:
	_reset("AUTO BASEBALL   /   LEAGUE STANDINGS")
	var names: Dictionary = {}
	for club: Dictionary in career.rules.league:
		names[club.id] = club.name
	for entry: Dictionary in career.standings():
		_label(view,"%s   %d–%d" % [names[entry.id],entry.wins,entry.losses],22)
	if not career.state.season_history.is_empty():
		var previous: Dictionary = career.state.season_history.back()
		_label(view,"Previous champion: %s" % names.get(previous.get("champion",""),"—"))
	_button(view,"Back to clubhouse",_menu)

func _roster() -> void:
	_reset("AUTO BASEBALL   /   OPERATOR ROSTER")
	_label(view,"Select an operator to see their position ratings.",22)
	var content: VBoxContainer = _scroll(view)
	for op: Dictionary in career.state.operators.values():
		var tags: Array[String] = []
		for role: String in op.roles:
			tags.append("%s %d" % [role,career.position_rating(op, role)])
		var row: Button = _button(content,"%s    ·    %s    ·    L%d" % [op.name,"  /  ".join(tags),int(op.level)],func() -> void: _show_operator(op))
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_button(view,"Back to clubhouse",_menu)

func _show_operator(op: Dictionary) -> void:
	if is_instance_valid(profile_overlay):
		return
	var shade := ColorRect.new()
	shade.color = Color(0.03,0.07,0.05,0.90)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	profile_overlay = shade
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(690,410)
	center.add_child(panel)
	var sheet := VBoxContainer.new()
	panel.add_child(sheet)
	_label(sheet,"OPERATOR PROFILE",22).modulate = MINT
	_label(sheet,op.name,34)
	_label(sheet,"Age %d    ·    Level %d    ·    %d XP    ·    Aptitude %d" % [int(op.age),int(op.level),int(op.xp),int(op.aptitude)],22)
	_label(sheet,"Fatigue %.1f / 100    ·    Weekly wage $%d    ·    Deal term %d yr" % [float(op.fatigue),int(op.salary),int(op.contract_years)],21)
	_label(sheet,"POSITION CAPABILITY",23).modulate = MINT
	var ratings: Array[String] = []
	for role: String in op.roles:
		ratings.append("%s %d" % [role,career.position_rating(op,role)])
	_label(sheet,"    ·    ".join(ratings),30)
	_label(sheet,"Position skill follows the operator, regardless of drafted legend.",21).modulate = MINT
	_highlight(_button(sheet,"Close profile",func() -> void:
		profile_overlay.queue_free()
		profile_overlay = null))

func _operator_names(rows: Array) -> Array:
	var entries: Array = []
	for row: Dictionary in rows:
		entries.append("%s (%s) · $%d" % [row.name,"/".join(row.roles),row.salary])
	return entries

func _market() -> void:
	_reset("AUTO BASEBALL   /   OPERATOR MARKET")
	_label(view,"Cash $%d  ·  Weekly payroll $%d / $%d" % [career.state.cash,career.weekly_payroll(),career.rules.market.salary_cap],22)
	var a: Dictionary = career.state.market_actions
	if career.recruitment_open():
		var blockers: Array = career.opening_blockers()
		_label(view,"OPENING RECRUITMENT   /   " + ("Eligible for Opening Day" if blockers.is_empty() else "; ".join(blockers)),22)
	else:
		_label(view,"Actions left this series: %d sign · %d trade · %d release · %d refresh" % [a.sign,a.trade,a.release,a.refresh],17)
	_label(view,offer_message if offer_message != "" else "Sign, trade or release fictional operators. Historical avatars are always drafted at the park.",17)
	var nav := HBoxContainer.new()
	view.add_child(nav)
	_button(nav,"Back to clubhouse",_menu)
	_button(nav,"Trade proposal",_trade)
	_button(nav,"Release operator",_releases)
	var refresh: Button = _button(nav,"Refresh · $%d" % career.rules.market.refresh_cost,func() -> void:
		offer_message = "Market refreshed." if career.refresh_market() else "Refresh not available."
		_market())
	refresh.disabled = career.recruitment_open() or a.refresh == 0 or int(career.state.cash) < int(career.rules.market.refresh_cost)
	if career.recruitment_open() and career.state.operators.is_empty():
		_highlight(_button(view,"Recruit recommended squad · $143/week",func() -> void:
			if career.recruit_recommended_squad():
				_save()
				_menu()))
	var scroll: VBoxContainer = _scroll(view)
	for row: Dictionary in career.state.market:
		var slot := HBoxContainer.new()
		scroll.add_child(slot)
		var profile: Button = _button(slot,"%s  ·  %s  ·  Age %d" % [row.name,"/".join(row.roles),row.age],func() -> void: _show_operator(row))
		profile.alignment = HORIZONTAL_ALIGNMENT_LEFT
		profile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_button(slot,"Offer $%d" % row.salary,func() -> void: _sign_offer(row,0))

func _sign_offer(operator: Dictionary, playing: int) -> void:
	_reset("AUTO BASEBALL   /   CONTRACT TALKS")
	_label(view,"%s (%s) · Age %d" % [operator.name,"/".join(operator.roles),operator.age],24)
	var wage := SpinBox.new()
	wage.max_value = int(career.rules.market.salary_cap)
	wage.value = int(operator.salary)
	view.add_child(wage)
	_label(view,"Above: weekly wage in game dollars. Below: promised appearances per series.",18)
	var promise := SpinBox.new()
	promise.max_value = 3
	promise.value = playing
	view.add_child(promise)
	var outcome: Label = _label(view,"",19)
	_button(view,"Send contract offer",func() -> void:
		var result: Dictionary = career.negotiate_sign(operator.id,int(wage.value),int(promise.value))
		if result.status == "accepted":
			offer_message = result.reason
			_save()
			_market()
		else:
			outcome.text = str(result.status).capitalize()+": "+result.reason)
	_button(view,"Back to market",_market)

func _trade() -> void:
	_reset("AUTO BASEBALL   /   TRADE TALKS")
	_label(view,"Choose a club and swap operators. A rival may ask for cash on top.",20)
	var rival_ids: Array = career.state.rivals.keys()
	if rival_ids.is_empty():
		_button(view,"Back to market",_market)
		return
	var teams: Array = []
	for id: Variant in rival_ids:
		for club: Dictionary in career.rules.league:
			if club.id == id:
				teams.append(club.name)
	var pick: Array[int] = [0,0,0]
	var content := VBoxContainer.new()
	_choices(view,"Other club",teams,0,func(i: int) -> void:
		pick[0] = i
		pick[1] = 0
		_trade_list(content,rival_ids,pick))
	view.add_child(content)
	_trade_list(content,rival_ids,pick)
	_button(view,"Back to market",_market)

func _trade_list(content: Control, rival_ids: Array, pick: Array[int]) -> void:
	for child: Node in content.get_children():
		content.remove_child(child)
		child.queue_free()
	var outgoing: Array = career.state.operators.values()
	var rival: String = rival_ids[pick[0]]
	var incoming: Array = career.state.rivals[rival]
	if incoming.is_empty() or outgoing.is_empty():
		_label(content,"No operators available for this trade.")
		return
	_choices(content,"Incoming",_operator_names(incoming),pick[1],func(i: int) -> void: pick[1] = i)
	_choices(content,"Outgoing",_operator_names(outgoing),pick[2],func(i: int) -> void: pick[2] = i)
	_label(content,"Cash offered:")
	var cash := SpinBox.new()
	cash.max_value = int(career.state.cash)
	content.add_child(cash)
	var outcome: Label = _label(content,"")
	_button(content,"Send trade proposal",func() -> void:
		var result: Dictionary = career.negotiate_trade(rival,outgoing[pick[2]].id,incoming[pick[1]].id,int(cash.value))
		if result.status == "accepted":
			offer_message = result.reason
			_save()
			_market()
		else:
			outcome.text = str(result.status).capitalize()+": "+result.reason)

func _releases() -> void:
	_reset("AUTO BASEBALL   /   RELEASE OPERATOR")
	_label(view,"A release does not trigger a replacement. It can leave dead salary.",20)
	_button(view,"Back to market",_market)
	var scroll: VBoxContainer = _scroll(view)
	for row: Dictionary in career.state.operators.values():
		var op: Dictionary = row
		_button(scroll,"%s (%s) · $%d" % [op.name,"/".join(op.roles),op.salary],func() -> void:
			_reset("AUTO BASEBALL   /   CONFIRM RELEASE")
			_label(view,"Release %s? The league checks roster coverage and pitching rotation before completing it." % op.name,22)
			_button(view,"Confirm release",func() -> void:
				var result: Dictionary = career.release_operator(op.id)
				offer_message = str(result.status).capitalize()+": "+result.reason
				if result.status == "accepted":
					_save()
				_market())
			_button(view,"Cancel",_releases))

func _rookies() -> void:
	_reset("AUTO BASEBALL   /   ANNUAL ROOKIE DRAFT")
	_label(view,"The draft runs in reverse standings order. Draft one fictional operator, or pass.",20)
	var message: Label = _label(view,"")
	var offers: VBoxContainer = _scroll(view)
	for row: Dictionary in career.state.rookie_pool:
		_button(offers,"%s · %s · $%d" % [row.name,"/".join(row.roles),row.salary],func() -> void:
			if career.resolve_rookie(row.id):
				_save()
				_menu()
			else:
				message.text = "This pick is not available or would exceed your payroll cap.")
	_button(view,"Pass on the pick",func() -> void:
		if career.resolve_rookie():
			_save()
			_menu())

func _pitch(e: Dictionary) -> void:
	diamond.muted=silence or speed>1
	diamond.deliver(e)
	coverage.text="%s   •   P%d     /     %s     •     %d B   %d S     /     %s" % [e.pitcher,e.count,e.batter,e.balls,e.strikes,str(e.result).replace("_"," ").to_upper()]
	if e.result!="in_play":
		play_detail.text="Pitch %d    /    %s    •    %s" % [e.count,"Swing" if e.swing else "Taken","Foul ball" if e.result=="foul" else str(e.result).capitalize()]

func _review(e: Dictionary) -> void:
	_reset("%s   /   %s   ·   %s" % [e.batter,e.pitcher,e.outcome.replace("_"," ")])
	var body:=HBoxContainer.new()
	body.size_flags_vertical=Control.SIZE_EXPAND_FILL
	view.add_child(body)
	var replay:=Diamond.new()
	replay.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	body.add_child(replay)
	replay.muted=silence
	replay.deliver(e)
	replay.show_play(e)
	var panel:=_scroll(body)
	_label(panel,"CHANCE   /   SEEDED DRAW",22).modulate=GOLD
	for i: int in range(e.trace.size()):
		var item: Dictionary=e.trace[i]
		_label(panel,"Pitch %d    %s" % [i+1,str(item.result).to_upper()] if item.has("result") else "Defense    "+e.fielder).modulate=MINT
		for factor: Dictionary in item.get("trace",item.get("fielding",[])):
			_label(panel,"%s     %.1f%%   /   %.1f%%    %s" % [factor.factor,100*factor.probability,100*factor.draw,"YES" if factor.draw<factor.probability else "NO"])
	_button(view,"Replay",func() -> void: _review(e))
	_button(view,"Back to box score",_box)

func _board() -> void:
	_reset("DRAFT BOARD    /    Shared season forms")
	var scroll:=_scroll(view)
	for side: int in [1,0]:
		_label(scroll,"HARBOUR ACES" if side==1 else club_names[1-managed_side],26).modulate=GOLD
		for id: String in draft.teams[side].bans+draft.teams[side].picks:
			var f: Dictionary=draft.index[id]
			_label(scroll,"%s     %s  %d   ·   %s" % [draft.assigned_positions.get(id,"BAN"),f.name,f.year,_card_stats(f)])
	_label(scroll,"AVAILABLE    /    Contact • Power • Eye • Speed     |     Velocity • Control • Movement • Stamina",21).modulate=MINT
	for f: Dictionary in draft.forms:
		if not draft.unavailable.has(f.id):
			_label(scroll,"%d  %s   ·   %s   %s    %s" % [f.year,f.name,"/".join(f.positions),_card_stats(f),"Bat %d / %d" % [f.contact,f.power] if f.has("velocity") and f.has("contact") else ""])
	_button(view,"Back to picks",_render_draft)

func _records() -> void:
	_reset("CLUB RECORDS   /   All seasons")
	var scroll:=_scroll(view)
	_label(scroll,"LEGENDS   •   Batting & pitching",24).modulate=GOLD
	if not career.state.has("records"):
		_label(scroll,"Your first game will open the record book.")
	for row: Dictionary in career.state.get("records",{}).values():
		_label(scroll,"%s    %d PA   %d H   %d HR   %d RBI    /    %d outs    %d pitches" % [row.name,row.PA,row.H,row.HR,row.RBI,row.outs,row.pitches])
	_label(scroll,"OPERATOR MASTERY   •   Bonus across season forms",24).modulate=GOLD
	for op: Dictionary in career.state.operators.values():
		for key: String in op.get("reps",{}):
			_label(scroll,"%s   /   %s    +%.2f" % [op.name,key.replace("_"," ").capitalize(),career.familiarity(op,key.get_slice("/",0),key.ends_with("/P"))])
	_label(scroll,"RESULTS",24).modulate=GOLD
	for entry: String in career.state.get("diary",[]):
		_label(scroll,entry)
	_button(view,"Back to clubhouse",_menu)

func _forecast(label: Label,p: Dictionary) -> void:
	var rate: float=0
	var edge: int=0
	for h: Dictionary in batting_spots:
		var sign_value: int=1 if h.hand!=p.get("throws",p.hand) else -1
		edge+=int(sign_value>0)
		rate+=rules.contact_base+(h.contact-rules.midpoint)*rules.contact_weight-(p.movement-rules.midpoint)*rules.movement_weight-(p.velocity-rules.midpoint)*rules.velocity_weight+sign_value*rules.platoon
	var delta: float=tuning.batting[strategy[0]].get("hit_base",0.0)
	for name: String in _synergies():
		delta+=tuning.synergy[name].modifiers.get("hit_base",0.0)
	label.text="%s-handed   •   %d favorable bats   •   %.1f%% raw contact per swing   •   %.1f pp hit adjustment" % [p.get("throws",p.hand),edge,100*rate/batting_spots.size(),100*delta]

func _schedule() -> void:
	_reset("SEASON %d    /    FIXTURES" % career.state.season)
	var scroll:=_scroll(view)
	var names: Dictionary={}
	for club: Dictionary in career.rules.league:
		names[club.id]=club.name
	for i: int in range(career.state.schedule.size()):
		_label(scroll,"SERIES %02d    •    %d GAMES" % [i+1,career.rules.games_per_series],23).modulate=GOLD if i+1==career.state.series else MINT
		for pair: Array in career.state.schedule[i]:
			var line:=_label(scroll,"%s    at    %s" % [names[pair[0]],names[pair[1]]])
			if "user" in pair:
				line.modulate=GOLD
	_button(view,"Back to clubhouse",_menu)

func _project() -> void:
	var data: Dictionary=_match_input()
	var baseline: Dictionary=data.duplicate(true)
	baseline.strategy[managed_side]={"hook":hook}
	_reset("SCOUTING   /   PROJECTED MATCHUP")
	var request: int=projection_id
	var analytics: Dictionary=career.rules.facilities.analytics
	var samples: int=int(analytics.base_samples)+int(analytics.scouting_sample_bonus)*int(career.state.facilities.analytics.level)
	var scroll:=_scroll(view)
	_label(scroll,"%s   /   %s   /   %s    •    Hook %d" % [strategy[0],strategy[1],strategy[2],hook],25).modulate=GOLD
	_label(scroll,"Same lineup and hook in both groups. The baseline uses neutral tactics without synergy bonuses. Your actual game uses a separate seed.")
	var status:=_label(scroll,"Sampling games…",24)
	status.modulate=MINT
	var tally:=_label(scroll,"",24)
	_button(view,"Back to lineup",_lineup)
	var totals: Array=[0,0]
	var allowed: Array=[0,0]
	var wins: Array=[0,0]
	var deadline: int=Time.get_ticks_usec()+2500
	for i: int in range(samples):
		for group: int in [0,1]:
			var sample:=Core.new(baseline if group==0 else data,rules,session_seed ^ (0x4BCD+i))
			while not sample.done:
				sample.step()
				if Time.get_ticks_usec()>=deadline:
					await get_tree().process_frame
					if request!=projection_id:
						return
					deadline=Time.get_ticks_usec()+2500
			totals[group]+=sample.score[managed_side]
			allowed[group]+=sample.score[1-managed_side]
			wins[group]+=int(sample.score[managed_side]>sample.score[1-managed_side])
		status.text="%d / %d paired games    •    Analytics L%d" % [i+1,samples,career.state.facilities.analytics.level]
		tally.text="Baseline    %.2f runs for     %.2f against     %d wins\nYour plan    %.2f runs for     %.2f against     %d wins" % [float(totals[0])/(i+1),float(allowed[0])/(i+1),wins[0],float(totals[1])/(i+1),float(allowed[1])/(i+1),wins[1]]
	_label(scroll,"Small sample. Upgrading analytics adds %d pairs per level." % analytics.scouting_sample_bonus)
