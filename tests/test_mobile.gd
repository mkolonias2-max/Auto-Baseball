extends SceneTree

var fails: int = 0

func _initialize() -> void:
	call_deferred("_exercise")

func _require(ok: bool, message: String) -> void:
	if not ok:
		fails += 1
		printerr(message)

func _button(node: Node, title: String) -> Button:
	if node is Button and (node.text == title or node.text.begins_with(title + " ")):
		return node
	for child: Node in node.get_children():
		var found: Button = _button(child, title)
		if found != null:
			return found
	return null

func _nodes(node: Node, kind: String) -> Array:
	var results: Array = [node] if node.is_class(kind) else []
	for child: Node in node.get_children():
		results.append_array(_nodes(child, kind))
	return results

func _tap(title: String) -> bool:
	var b: Button = _button(root, title)
	_require(b != null and not b.disabled, "Missing action: " + title)
	if b == null or b.disabled:
		return false
	b.pressed.emit()
	return true

func _settle() -> void:
	for frame: int in range(4):
		await process_frame

func _exercise() -> void:
	root.content_scale_size = Vector2i.ZERO
	root.size = Vector2i(1280,720)
	var app: Control = load("res://scenes/clubhouse.tscn").instantiate()
	root.add_child(app)
	_require(app.get("career").state.operators.is_empty(), "Fresh career begins with zero operators")
	if not _tap("Recruit operators") or not _tap("Recruit recommended squad"):
		quit(1)
		return
	if not _tap("Operator roster"):
		quit(1)
		return
	await _settle()
	var roster: ScrollContainer = _nodes(app, "ScrollContainer")[0]
	_require(roster.get_v_scroll_bar().max_value > roster.get_v_scroll_bar().page, "Roster must overflow a scroll region, not the page")
	if not _tap("Mara Vega"):
		quit(1)
		return
	await _settle()
	var overlay: Control = app.get("profile_overlay")
	_require(is_instance_valid(overlay) and _button(overlay,"Close profile") != null, "Operator profile opens")
	var labels: String = ""
	for node: Label in _nodes(overlay, "Label"):
		labels += node.text + "\n"
	_require("POSITION CAPABILITY" in labels and "SP " in labels and "RP " in labels and "Fatigue" in labels, "Operator profile includes distinct roles and details")
	if not _tap("Close profile") or not _tap("Back to clubhouse") or not _tap("Open the draft room"):
		quit(1)
		return
	var draft = app.get("draft")
	while draft.stage == "ban":
		if not _tap("Auto this turn"):
			quit(1)
			return
	_require(draft.active_position() == "SP", "Draft starts at SP")
	await _settle()
	_require(_button(app,"Mara Vega") != null, "SP draft shows an eligible operator")
	if not _tap("Mara Vega") or not _tap("Close profile"):
		quit(1)
		return
	_require(draft.active_position() == "SP", "Profile doesn't advance draft")
	if not _tap("Auto finish draft"):
		quit(1)
		return
	await _settle()
	for dimensions: Vector2i in [Vector2i(1280,720),Vector2i(1600,720),Vector2i(1152,648),Vector2i(1024,576)]:
		root.size = dimensions
		await _settle()
		var rect: Rect2 = root.get_visible_rect()
		var play: Button = _button(app,"Play ball")
		_require(play != null and rect.encloses(play.get_global_rect()) and play.size.y >= 58, "Play ball must remain onscreen at %s: %s vs %s" % [str(dimensions),str(play.get_global_rect()) if play != null else "missing",str(rect)])
		var panels: Array = _nodes(app,"ScrollContainer")
		_require(panels.size() == 2, "Lineup and tactics are scrollable")
		for n: Node in _nodes(app,"Label"):
			if n.text in ["Starter operator","Relief operator","Starter hook"]:
				_require(n.size.x >= 170 and n.size.y < 55, "Broken single-character wrapping at " + n.text)
	if not _tap("Play ball") or not _tap("Sim to final"):
		quit(1)
		return
	for n: int in range(300):
		if app.get("engine").done:
			break
		await process_frame
	_require(app.get("engine").done and _button(app,"Open box score") != null, "Draft-to-live-to-final match works")
	print("Mobile screen bounds, profile, draft and game flow: ",fails," failure(s)")
	quit(0 if fails == 0 else 1)
