extends Node
const EngineCore = preload("res://simulation/match_engine.gd")
var match_engine: RefCounted

## Load fixture data and start the console simulation.
func _ready() -> void:
	var players: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/players.json"))
	var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
	match_engine = EngineCore.new(players,rules,12345)
	match_engine.at_bat_resolved.connect(func(event: Dictionary) -> void: print(event.inning," ",event.batter," ",event.outcome," ",event.score))
	match_engine.game_finished.connect(func(result: Dictionary) -> void: print("FINAL ",result))

## Budget simulation work across frames.
func _process(_delta: float) -> void:
	if not match_engine.done:
		match_engine.step()
