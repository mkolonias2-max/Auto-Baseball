extends RefCounted

## Decide whether a completed play ends the game.
static func finished(inning: int, side: int, outs: int, score: Array, regulation: int) -> bool:
	if inning < regulation:
		return false
	if side == 1 and score[1] > score[0]:
		return true
	if outs < 3:
		return false
	if side == 0:
		return score[1] > score[0]
	return score[0] != score[1]
