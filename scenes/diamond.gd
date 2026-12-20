extends Control

var before: Array = ["","",""]
var after: Array = ["","",""]
var travel: float = 1.0

## Use match snapshots only; the display never decides the play.
func show_play(event: Dictionary) -> void:
	before = event.bases_before
	after = event.bases
	travel = 0.0
	set_process(true)

func _process(delta: float) -> void:
	travel = minf(1.0,travel + delta*4.0)
	queue_redraw()
	if travel >= 1.0:
		set_process(false)

func _draw() -> void:
	var c: Vector2 = size*0.5
	var span: float = minf(size.x*0.37,size.y*0.38)
	var bases_pos: Array[Vector2] = [c+Vector2(span,0),c-Vector2(0,span),c-Vector2(span,0),c+Vector2(0,span)]
	draw_rect(Rect2(Vector2.ZERO,size),Color("#18382f"))
	for i: int in range(7):
		if i % 2 == 0:
			draw_rect(Rect2(0,size.y*i/7.0,size.x,size.y/7.0),Color("#1c4034"))
	draw_colored_polygon(PackedVector2Array(bases_pos),Color("#9a694b"))
	var inside: PackedVector2Array = []
	for b: Vector2 in bases_pos:
		inside.append(c.lerp(b,0.82))
	draw_colored_polygon(inside,Color("#26513e"))
	draw_circle(c,span*0.17,Color("#a56b47"))
	for b: Vector2 in bases_pos:
		draw_rect(Rect2(b-Vector2(5,5),Vector2(10,10)),Color("#f8ecd0"))
	for i: int in range(3):
		if after[i] == "":
			continue
		var origin: int = before.find(after[i])
		var start: Vector2 = bases_pos[origin] if origin >= 0 else bases_pos[3]
		draw_circle(start.lerp(bases_pos[i],travel)-Vector2(0,9),9,Color("#f9bb70"))
