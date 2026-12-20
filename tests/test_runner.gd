extends SceneTree
const Core = preload("res://simulation/match_engine.gd")
const Inning = preload("res://simulation/inning_state_machine.gd")

## Run deterministic smoke tests and exit with a CI-compatible code.
func _initialize() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/players.json"))
	var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
	var a = Core.new(data,rules,12345)
	var b = Core.new(data,rules,12345)
	for i: int in range(100000):
		if a.done and b.done:
			break
		a.step()
		b.step()
	var ok: bool = a.done and b.done and a.events == b.events and a.score[0] != a.score[1] and a.inning >= 9
	ok = ok and Inning.finished(9,1,0,[2,3],9) and not Inning.finished(9,1,3,[2,2],9)
	print("Smoke tests: ",ok)
	quit(0 if ok else 1)
