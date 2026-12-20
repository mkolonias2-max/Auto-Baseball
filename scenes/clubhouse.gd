extends Control

const Core = preload("res://simulation/match_engine.gd")
const Diamond = preload("res://scenes/diamond.gd")
const Draft = preload("res://simulation/draft.gd")
const Career = preload("res://simulation/career.gd")
const BG = Color("#132721")
const PAPER = Color("#f5ead1")
const GOLD = Color("#edb26c")
var shell: VBoxContainer
var top: Label
var view: VBoxContainer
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
var speed: int = 1
var next_play: float = 0.0
var finished: Dictionary
var batting_spots: Array = []
var career: RefCounted
var starter_id: String
var relief_id: String
var relief_avatar_id: String
var draft_notice: Label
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
	shell.add_theme_constant_override("separation",10)
	margin.add_child(shell)
	top = _label(shell,"",29)
	view = VBoxContainer.new()
	view.add_theme_constant_override("separation",8)
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shell.add_child(view)
	_menu()

func _read(name: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/"+name+".json"))

func _reset(title: String) -> void:
	top.text = title
	for child: Node in view.get_children():
		view.remove_child(child)
		child.queue_free()

func _label(parent: Control, value: String, size_px: int = 19) -> Label:
	var label := Label.new()
	label.text = value
	label.modulate = PAPER
	label.add_theme_font_size_override("font_size",size_px)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func _button(parent: Control, value: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size = Vector2(102,46)
	button.add_theme_font_size_override("font_size",18)
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _scroll(parent: Control) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	return content

func _menu() -> void:
	_reset("AUTO BASEBALL   /   CLUBHOUSE")
	_label(view,"You manage the club. Your competitors operate the legends.",25)
	_label(view,"Season %d · Series %d · %d–%d · Cash $%d" % [career.state.season,career.state.series,career.state.wins,career.state.losses,career.state.cash])
	_set_fixture()
	_label(view,"%s at %s · %s" % [club_names[0],club_names[1],"Game "+str(career.state.game) if not career.awaiting_week() else "series complete"])
	if "user" in career.state.rookie_order:
		_button(view,"Rookie draft decision",_rookies)
		return
	if career.awaiting_week():
		_button(view,"Weekly management",_week)
		_button(view,"Operator market",_market)
		return
	_button(view,"Standings",_standings)
	_button(view,"Operator market",_market)
	_label(view,"Scout this game's historical season forms, ban a threat, and draft the batting order and pitching staff. Then watch your decisions play out over nine innings.")
	_button(view,"Open the draft room",_open_draft)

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
	_label(view,"Seed %d  ·  %s  ·  Opposition: %d picked  ·  You: %d picked" % [session_seed,"Ban a legend" if draft.stage == "ban" else "Draft your side",draft.teams[0].picks.size(),draft.teams[1].picks.size()])
	var nav := HBoxContainer.new()
	view.add_child(nav)
	_button(nav,"Auto this turn",func() -> void:
		if draft.auto_pick():
			_render_draft())
	_button(nav,"Auto finish draft",func() -> void:
		var limit: int = 30
		while draft.stage != "complete" and limit > 0 and draft.auto_pick():
			limit -= 1
		_render_draft())
	draft_notice = _label(view,"Opponent picks automatically. The same form is available to both sides.",16)
	var scroll: VBoxContainer = _scroll(view)
	var grid := GridContainer.new()
	grid.columns = 3
	scroll.add_child(grid)
	for f: Dictionary in draft.available():
		var card := _button(grid,"%s · %s\n%s  ·  %s" % [f.name,str(f.year)," / ".join(f.positions),_card_stats(f)],func() -> void:
			if draft.apply(f.id):
				_render_draft()
			else:
				draft_notice.text = draft.last_error)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

func _card_stats(player: Dictionary) -> String:
	if "SP" in player.positions or "RP" in player.positions:
		return "VEL %d / CTL %d" % [player.velocity,player.control]
	return "CON %d / PWR %d" % [player.contact,player.power]

func _choices(parent: Control, title: String, values: Array, current: int, change: Callable) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	_label(row,title)
	var options := OptionButton.new()
	options.custom_minimum_size = Vector2(225,45)
	for item: Variant in values:
		options.add_item(str(item))
	options.select(current)
	options.item_selected.connect(change)
	row.add_child(options)

func _lineup() -> void:
	_reset("AUTO BASEBALL   /   SCOUT & SET THE ORDER")
	var m: Dictionary = draft.matchup()
	if batting_spots.is_empty():
		batting_spots = m.home.duplicate()
	_label(view,"Opposing starter: %s (%s)  ·  Velocity %d  ·  Control %d  ·  Movement %d" % [m.pitchers[0].name,str(m.pitchers[0].year),m.pitchers[0].velocity,m.pitchers[0].control,m.pitchers[0].movement])
	var active_synergies: Array[String] = _synergies()
	_label(view,"Lineup synergies: " + ("none yet" if active_synergies.is_empty() else ", ".join(active_synergies)),17)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.add_child(body)
	var order_box: VBoxContainer = _scroll(body)
	for i: int in range(batting_spots.size()):
		var h: Dictionary = batting_spots[i]
		var row := HBoxContainer.new()
		order_box.add_child(row)
		var title: Label = _label(row,"%d  %-4s  %s" % [i+1,h.get("position",""),h.name],17)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if i > 0:
			_button(row,"Move up",func() -> void:
				var previous: Dictionary = batting_spots[i-1]
				batting_spots[i-1] = batting_spots[i]
				batting_spots[i] = previous
				_lineup())
	var plan := VBoxContainer.new()
	plan.custom_minimum_size.x = 510
	body.add_child(plan)
	_label(plan,"Avatars: %s starts · %s in relief" % [m.pitchers[1].name,m.bullpens[1][0].name])
	var starters: Array = career.starter_options()
	var starter_names: Array = []
	var selected: int = 0
	for i: int in range(starters.size()):
		var op: Dictionary = starters[i]
		starter_names.append("%s (load %.1f)" % [op.name,op.fatigue])
		if op.id == starter_id:
			selected = i
	starter_id = starters[selected].id
	_choices(plan,"Starter operator",starter_names,selected,func(index: int) -> void:
		starter_id = starters[index].id
		_lineup())
	var reliefs: Array = career.bullpen_options(starter_id)
	if not reliefs.is_empty():
		var relief_names: Array = []
		var relief_selected: int = 0
		for i: int in range(reliefs.size()):
			var op: Dictionary = reliefs[i]
			relief_names.append("%s (load %.1f)" % [op.name,op.fatigue])
			if op.id == relief_id:
				relief_selected = i
		relief_id = reliefs[relief_selected].id
		_choices(plan,"Relief operator",relief_names,relief_selected,func(index: int) -> void: relief_id = reliefs[index].id)
	else:
		relief_id = ""
	var keys: Array = ["batting","pitching","running"]
	for i: int in range(keys.size()):
		var choices: Array = tuning[keys[i]].keys()
		_choices(plan,str(keys[i]).capitalize(),choices,choices.find(strategy[i]),func(index: int) -> void: strategy[i] = choices[index])
	var hooks: Array = [60,70,78,90,105]
	_choices(plan,"Starter hook",hooks,hooks.find(hook),func(index: int) -> void: hook = hooks[index])
	_button(plan,"Play ball",_play)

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

func _play() -> void:
	var match_data: Dictionary = draft.matchup()
	match_data.home = []
	for original: Dictionary in batting_spots:
		var operator_id: String = career.field_operator(original.position)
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
	engine = Core.new(match_data,rules,session_seed)
	finished = {}
	speed = 1
	next_play = 0.0
	_reset("AUTO BASEBALL   /   LIVE AT THE PARK")
	var controls := HBoxContainer.new()
	view.add_child(controls)
	_button(controls,"Pause",func() -> void: speed = 0)
	_button(controls,"Live",func() -> void: speed = 1)
	_button(controls,"Fast",func() -> void: speed = 12)
	_button(controls,"Sim to final",func() -> void: speed = 300)
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.add_child(split)
	diamond = Diamond.new()
	diamond.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(diamond)
	log_view = RichTextLabel.new()
	log_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_view.scroll_following = true
	split.add_child(log_view)
	play_detail = _label(view,"Waiting for the first pitch.",16)
	engine.at_bat_resolved.connect(_on_play)
	engine.game_finished.connect(_on_final)

func _process(delta: float) -> void:
	if engine == null or engine.done or speed == 0:
		return
	next_play -= delta
	if next_play > 0.0:
		return
	next_play = 0.38 if speed == 1 else 0.0
	var deadline: int = Time.get_ticks_usec() + 2500
	for i: int in range(speed):
		engine.step()
		if engine.done or Time.get_ticks_usec() >= deadline:
			break

func _on_play(event: Dictionary) -> void:
	top.text = "%s %d   %s %d   /   %s %d · %d out" % [club_names[0],event.score[0],club_names[1],event.score[1],"TOP" if event.side == 0 else "BOT",event.inning,event.outs]
	diamond.show_play(event)
	log_view.add_text("%s vs %s: %s%s\n" % [event.batter,event.pitcher,event.outcome.replace("_"," ").capitalize(),"  ·  %d scored" % event.runs if event.runs else ""])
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
		_save()
	top.text = "FINAL   /   %s %d    %s %d     ·     %d innings" % [club_names[0],result.score[0],club_names[1],result.score[1],result.innings]
	_button(view,"Open box score",_box)

func _box() -> void:
	_reset("FINAL   /   %s %d    %s %d     ·     %d innings" % [club_names[0],finished.score[0],club_names[1],finished.score[1],finished.innings])
	var scroll: VBoxContainer = _scroll(view)
	for side: int in range(2):
		_label(scroll,("%s  ·  R %d  H %d  E %d  ·  " % [club_names[side],finished.score[side],finished.hits[side],finished.errors[side]]) + str(finished.line_score[side]),22)
		for p: Dictionary in finished.individual[side].values():
			if p.PA > 0:
				_label(scroll,"%s   AB %d   H %d   HR %d   BB %d   RBI %d   K %d" % [p.name,p.AB,p.H,p.HR,p.BB,p.RBI,p.K],17)
			if p.pitches > 0:
				_label(scroll,"%s   Pitches %d   Outs recorded %d" % [p.name,p.pitches,p.outs],17)
	_button(view,"Back to clubhouse",func() -> void:
		starter_id = ""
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
	var readout: Label = _label(view,"Allocate all %d attention points." % total)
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

func _operator_names(rows: Array) -> Array:
	var entries: Array = []
	for row: Dictionary in rows:
		entries.append("%s (%s) · $%d" % [row.name,"/".join(row.roles),row.salary])
	return entries

func _market() -> void:
	_reset("AUTO BASEBALL   /   OPERATOR MARKET")
	_label(view,"Cash $%d  ·  Weekly payroll $%d / $%d" % [career.state.cash,career.weekly_payroll(),career.rules.market.salary_cap],22)
	var a: Dictionary = career.state.market_actions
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
	refresh.disabled = a.refresh == 0 or int(career.state.cash) < int(career.rules.market.refresh_cost)
	var scroll: VBoxContainer = _scroll(view)
	for row: Dictionary in career.state.market:
		var slot := HBoxContainer.new()
		scroll.add_child(slot)
		_label(slot,"%s (%s) · Age %d" % [row.name,"/".join(row.roles),row.age],19).size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
	for row: Dictionary in career.state.rookie_pool:
		_button(view,"%s · %s · $%d" % [row.name,"/".join(row.roles),row.salary],func() -> void:
			if career.resolve_rookie(row.id):
				_save()
				_menu()
			else:
				message.text = "This pick is not available or would exceed your payroll cap.")
	_button(view,"Pass on the pick",func() -> void:
		if career.resolve_rookie():
			_save()
			_menu())
