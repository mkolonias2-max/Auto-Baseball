extends SceneTree

const Core = preload("res://simulation/match_engine.gd")
const Runner = preload("res://simulation/baserunner.gd")
const Inning = preload("res://simulation/inning_state_machine.gd")

var failures: int
var rules: Dictionary
var data: Dictionary

func _require(check: bool, label: String) -> void:
	if not check:
		failures += 1
		printerr(label)

func _run_game(roster: Dictionary, seed_value: int) -> RefCounted:
	var game := Core.new(roster,rules,seed_value)
	for _pitch: int in range(5000):
		game.step()
		if game.done:
			break
	return game

func _initialize() -> void:
	data = JSON.parse_string(FileAccess.get_file_as_string("res://data/players.json"))
	rules = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
	var bases: Array = ["A","B","C"]
	_require(Runner.force(bases,"D") == 1 and bases == ["D","A","B"],"Bases-loaded walk should force exactly one")
	_require(Runner.hit(bases,"H",4,false) == 4 and bases == ["","",""],"Grand slam should score all four")
	_require(Inning.finished(9,0,3,[1,2],9),"Home lead skips bottom ninth")
	_require(not Inning.finished(9,1,3,[3,3],9),"Tie extends regulation")
	_require(Inning.finished(12,1,0,[4,5],9),"Extra inning walk-off ends immediately")
	var repeat := _run_game(data,771)
	_require(repeat.events == _run_game(data,771).events,"Fixed seed replay identical")
	var alt: Dictionary = data.duplicate(true)
	alt.away[0].eye = 5
	_require(repeat.events != _run_game(alt,771).events,"Eye rating changes traced pitch behavior")
	var extras: int = 0
	var walkoffs: int = 0
	var pitches_per_game: float = 0.0
	for seed_value: int in range(120):
		var game := _run_game(data,seed_value)
		_require(game.done and game.inning >= 9 and game.score[0] != game.score[1],"Game failed at seed %d" % seed_value)
		if game.inning > 9:
			extras += 1
		pitches_per_game += game.pitches[0] + game.pitches[1]
		var finish: Dictionary = game.events.back()
		if finish.side == 1 and finish.runs > 0 and finish.score[1] > finish.score[0]:
			walkoffs += 1
			if finish.outcome != "HOME_RUN":
				_require(finish.score[1] == finish.score[0]+1,"Non-HR walk-off must end on winning run")
	_require(extras > 0 and walkoffs > 0,"No actual extra innings or walk-offs")
	print("Match regression: 120 seeded games; extras=",extras," walk-offs=",walkoffs," mean total pitches=",pitches_per_game/120.0," failures=",failures)
	quit(failures)
